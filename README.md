# Puara Calibrator

An application that calibrates the motion sensors of a digital musical instrument (an accelerometer, a gyroscope, and a magnetometer, together called an IMU). It shows the raw readings, leads the performer through a calibration of less than a minute, tells in plain words if the result is good, and saves it on the instrument.

It works with any IMU. The order, the signs, and the units of the axes do not matter, because the calibration finds them. The mathematics are those of [puara-gestures](https://github.com/Puara/puara-gestures/blob/development/docs/imu-calibration.md), which also runs on the instrument. An instrument can therefore calibrate itself with a button, without this application, and give the same result.

> **State of the project.** Version 0.1.0 was tested with a simulated instrument on Linux. We have not tested it with a real one yet.
>
> The application and the firmware example need two changes that are still under review: the calibration in [puara-gestures #177](https://github.com/Puara/puara-gestures/pull/177), and the process "IMU Calibration" in [score-addon-puara #95](https://github.com/ossia/score-addon-puara/pull/95). There are no packages to download until both are merged.

## Calibrate an instrument

1. Connect the instrument with a USB cable, choose its port, and press **Connect**. On Linux and macOS, **List** finds the ports. On Windows, type the name that the Device Manager shows (such as `COM3`).
2. Look at the raw readings, and shake the instrument. A message appears when a sensor reaches the end of its range, which a calibration cannot repair.
3. Go away from metal furniture and speakers, press **Start**, and turn the instrument slowly in every direction for 30 seconds. The dots of the sphere show the sides that are missing.
4. Lay the instrument level and press **It is level**. Raise its front by about 30 degrees and press **Its front is raised**.
5. Check that the box on the right follows the instrument, and press **Save on the instrument**.

To try the application without an instrument, choose **Simulated instrument**.

### Over the network

The instrument can send its readings over the WiFi. In its settings page, set `oscIP` to the address of your computer. Then choose **Network** in the application, and give the address of the instrument. The application saves the calibration through the web page of the instrument, so this page has to work without a password.

## Recordings

Every calibration keeps its raw readings in `Documents/Puara Calibrator`. The **Recordings** page can calibrate again from any of them, and send an earlier calibration back to the instrument. Someone without the instrument can analyze a recording that you send them. The page also opens tables (`.csv`) with the columns `timestamp` (in milliseconds), `accl_x`, `accl_y`, `accl_z`, and the same for `gyro` and `magn`.

[docs/recordings.md](docs/recordings.md) describes the files.

## Prepare an instrument

The folder [`firmware`](firmware) holds a complete example for the ESP32, with [puara-module](https://github.com/Puara/puara-module) 2.1.0 or later. Write the function `read_imu()` for your sensor, and copy the parts that you need in your own firmware. [docs/protocol.md](docs/protocol.md) describes the messages, for an instrument that does not use puara-module.

## How it is made

The application is an [ossia score](https://ossia.io) document with its own interface, like [LivePose](https://github.com/sat-mtl/LivePose) and [Koaia](https://github.com/sat-mtl/koaia). [docs/development.md](docs/development.md) explains how to run it from the sources and how to test it.

## Licence

GNU AGPL 3.0 or later, as the shared SAT components that it uses. The firmware is under the MIT licence.
