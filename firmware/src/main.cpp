// SPDX-License-Identifier: MIT
//
// Firmware of an instrument that can be calibrated in two ways, with the same
// result:
//  - with Puara Calibrator, over USB or over the WiFi
//  - by the instrument alone, with a button (see button_pin)
//
// Both save the calibration in the setting imu_calibration of puara-module, so it
// survives a restart, and the web page of the instrument shows it too.
//
// To use it with your instrument, write read_imu() for your sensor. Your gestures
// go at the end of loop(), where `imu` holds the calibrated readings.

#include <Arduino.h>
#include <ArduinoEigen.h>
#include <WiFiUdp.h>

#include <puara.h>
#include <puara/gestures.h>
#include <puara/utils/calibration.h>
#include <puara/utils/mahonyQuaternion.h>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <string>

#include "osc_reading.h"

using namespace puara_gestures;
using Step = utils::ImuCalibrationGuide::Step;

// The button that starts a calibration without a computer, and that confirms each
// pose. It connects this pin to the ground. -1 for an instrument without a button.
constexpr int button_pin = -1;

// 100 readings per second. The serial port cannot carry more than about 130.
constexpr uint32_t period_ms = 10;

constexpr const char* default_config = R"json({
    "device": "Puara",
    "id": 1,
    "author": "",
    "institution": "",
    "APpasswd": "mappings",
    "wifiSSID": "networkSSID",
    "wifiPSK": "mappings",
    "persistentAP": 1
})json";

// imu_stream: 1 to send the raw readings, 0 to stop
// imu_calibration: the 37 numbers of ImuCalibration::save()
// oscIP: address of the computer that receives the readings over the WiFi
constexpr const char* default_settings = R"json({
    "settings": [
        {"name": "imu_stream", "value": 0},
        {"name": "imu_calibration", "value": ""},
        {"name": "oscIP", "value": "0.0.0.0"},
        {"name": "oscPORT", "value": 8000}
    ]
})json";

Puara puara;
WiFiUDP udp;
utils::ImuCalibrationGuide guide; // a global variable, too large for the stack
MahonyQuaternionFilter filter;

std::string raw_address;
std::string osc_ip;
int osc_port = 0;
// The settings change in another task.
std::atomic<bool> settings_changed{true};

// Replace this simulation with your IMU driver, for example:
//
//   sensor.read();
//   return {{sensor.ax, sensor.ay, sensor.az},   // accelerometer
//           {sensor.gx, sensor.gy, sensor.gz},   // gyroscope
//           {sensor.mx, sensor.my, sensor.mz}};  // magnetometer, or {}
//
// The order, the signs, and the units of the axes do not matter.
Imu9Axis read_imu()
{
  static Quaternion pose;
  const double t = millis() / 1000.0;
  const Coord3D rate{sin(0.9 * t), cos(0.7 * t), sin(0.4 * t + 1.0)}; // radians per second
  pose = rotation_math::integrate(pose, rate, period_ms / 1000.0);
  const Quaternion to_device = rotation_math::conjugate(pose);
  const Coord3D up = rotation_math::rotate(to_device, {0.0, 0.0, 1.0});
  const Coord3D field = rotation_math::rotate(to_device, {0.171, 0.0, -0.470});
  return {{-up.x + 0.03, up.y - 0.02, up.z + 0.04},
          {-57.3 * rate.x + 1.5, 57.3 * rate.y - 0.8, 57.3 * rate.z + 0.3},
          {1.15 * field.x + 0.30, 0.90 * field.y - 0.20, 1.05 * field.z + 0.10}};
}

std::string to_text(const utils::ImuCalibration::Values& values)
{
  std::string text;
  for(const double value : values)
  {
    char number[24];
    snprintf(number, sizeof(number), "%.8g", value);
    text += text.empty() ? "" : " ";
    text += number;
  }
  return text;
}

// A text that is not a calibration gives false.
bool from_text(const std::string& text, utils::ImuCalibration::Values& values)
{
  const char* next = text.c_str();
  for(double& value : values)
  {
    char* end = nullptr;
    value = strtod(next, &end);
    if(end == next)
    {
      return false;
    }
    next = end;
  }
  return true;
}

void apply_settings()
{
  osc_ip = puara.getVarText("oscIP");
  osc_port = static_cast<int>(puara.getVarNumber("oscPORT"));

  utils::ImuCalibration::Values values;
  if(from_text(puara.getVarText("imu_calibration"), values)
     && guide.calibration.restore(values))
  {
    filter.reset(); // the axes can be other ones
  }
}

void send_raw(const Imu9Axis& raw, uint32_t now)
{
  const std::string packet = osc_reading(raw_address, now, raw);
  puara.send_serial_osc(packet.data(), packet.size());
  if(puara.get_StaIsConnected() && !osc_ip.empty() && osc_ip != "0.0.0.0")
  {
    udp.beginPacket(osc_ip.c_str(), osc_port);
    udp.write(reinterpret_cast<const uint8_t*>(packet.data()), packet.size());
    udp.endPacket();
  }
}

// The calibration without a computer.
void follow_button()
{
  static bool was_pressed = false;
  const bool pressed = button_pin >= 0 && digitalRead(button_pin) == LOW;
  if(pressed && !was_pressed)
  {
    if(guide.step == Step::idle || guide.step == Step::done)
    {
      guide.start();
      printf("%s\n", guide.instruction());
    }
    else
    {
      guide.confirm();
    }
  }
  was_pressed = pressed;
}

void setup()
{
  Serial.begin(115200);
  if(button_pin >= 0)
  {
    pinMode(button_pin, INPUT_PULLUP);
  }

  puara.set_default_config_json(default_config);
  puara.set_default_settings_json(default_settings);
  puara.set_settings_changed_handler([] { settings_changed = true; });
  puara.start();
  // The application asks for the readings each time it connects.
  puara.setVarNumber("imu_stream", 0);
  raw_address = "/" + puara.dmi_name() + "/imu/raw";
}

void loop()
{
  static uint32_t last = micros();
  const Imu9Axis raw = read_imu();
  const uint32_t now = micros();
  const double seconds = (now - last) * 1e-6;
  last = now;

  if(settings_changed.exchange(false))
  {
    apply_settings();
  }
  if(puara.getVarNumber("imu_stream") > 0)
  {
    send_raw(raw, now);
  }

  follow_button();
  if(guide.update(raw, seconds))
  {
    // Turn this into lights or sounds for an instrument without a screen.
    printf("%s\n%s\n", guide.advice(), guide.instruction());
    if(guide.step == Step::done)
    {
      puara.setVarText("imu_calibration", to_text(guide.calibration.save()));
      puara.write_settings_json();
    }
  }

  if(guide.calibration.calibrated)
  {
    Imu9Axis imu = guide.calibration.apply(raw);
    if(guide.calibration.disturbed(imu.magn, filter.quaternion))
    {
      imu.magn = {}; // follow the gyroscope while a magnet is near
    }
    filter.startOrUpdate(imu, seconds);

    // Your gestures go here, with `imu` and `filter`.
  }

  static TickType_t wake = xTaskGetTickCount();
  vTaskDelayUntil(&wake, pdMS_TO_TICKS(period_ms));
}
