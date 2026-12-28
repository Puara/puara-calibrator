# Messages between the application and an instrument

An instrument with [puara-module](https://github.com/Puara/puara-module) 2.1.0 or later already understands most of these messages (see "Control over USB" in its book). They are OSC messages in SLIP frames, on a serial port at 115200 baud. `<name>` is the name of the instrument, such as `Puara_001`. The instrument also answers to the name `*`.

The firmware can print text on the same port between the frames. The application shows it on the **Log** page.

| Message of the application | Answer of the instrument |
|---|---|
| `/*/ping` | `/<name>/ping "<name>"` |
| `/<name>/settings/imu_calibration` | the same address, with the calibration that is saved, or an empty text |
| `/<name>/settings/imu_stream 1.0` | the same address and value. The instrument sends its raw readings from then on |
| `/<name>/settings/imu_stream 0.0` | the same. The raw readings stop |
| `/<name>/settings/imu_calibration "<37 numbers>"` | the same address and text |
| `/<name>/writesettings` | the same address, once the settings are in the flash memory |

When a request fails, the instrument answers `/<name>/error "<address>" "<reason>"`.

## Raw readings

`/<name>/imu/raw`, with the type tags `,ifffffffff`:

1. the time of the instrument in microseconds, on 32 bits. It can start again from the lowest number, after 71 minutes.
2. x, y, and z of the accelerometer, the gyroscope, and the magnetometer, without any correction. The unit does not matter. A sensor that is missing sends zeros.

The time has to be the one of the reading. A message can wait on its way to the computer, and the calibration of the gyroscope depends on this time. At 115200 baud, the port carries about 130 readings per second.

## Calibration

The 37 numbers of `ImuCalibration::save()` in puara-gestures, as text separated by spaces: the offset (3) and the matrix (9, row after row) of the accelerometer, the gyroscope, and the magnetometer, then the inclination of the magnetic field. A corrected reading is `matrix * (reading - offset)`. The accelerometer is then in g, the gyroscope in radians per second, and the magnetometer relative to the strength of the field.

## Over the network

The instrument sends `/<name>/imu/raw` in UDP packets, without SLIP frames, to the port 8000 of the computer. The application changes the settings with a form (`POST /settings.html`), as the web page of puara-module does.
