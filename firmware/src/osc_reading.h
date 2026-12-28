// SPDX-License-Identifier: MIT
#pragma once

#include <puara/structs.h>

#include <cstdint>
#include <cstring>
#include <string>

// The OSC message with one raw reading: the time in microseconds, then x, y, and z
// of the accelerometer, the gyroscope, and the magnetometer. The time comes from
// the instrument, because a message can wait on its way to the computer.
inline std::string osc_reading(
    const std::string& address, uint32_t micros, const puara_gestures::Imu9Axis& imu)
{
  std::string packet = address;
  packet.append(4 - packet.size() % 4, '\0');
  packet.append(",ifffffffff", 12); // with the null character that ends it

  const auto append = [&packet](uint32_t bits) {
    for(int shift = 24; shift >= 0; shift -= 8)
    {
      packet.push_back(static_cast<char>((bits >> shift) & 0xFF));
    }
  };
  append(micros);
  for(const puara_gestures::Coord3D& sensor : {imu.accl, imu.gyro, imu.magn})
  {
    for(const double value : {sensor.x, sensor.y, sensor.z})
    {
      const float number = static_cast<float>(value);
      uint32_t bits;
      std::memcpy(&bits, &number, sizeof(bits));
      append(bits);
    }
  }
  return packet;
}
