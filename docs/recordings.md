# Files of a recording

Each calibration writes one folder in `Documents/Puara Calibrator`:

```
20261227-203000_calibration_Puara-001/
  meta.json                   the instrument, the date, and the rate
  events.jsonl                beginning and end of the recording
  takes/take_0001.jsonl       the raw readings and the commands
  takes/take_0001.meta.json   duration and number of messages
  calibration.json            the result, when the calibration has succeeded
```

The first four files follow the [corpus format of puara-creator](https://github.com/Puara/puara-creator/blob/main/docs/FORMAT.md), so the recordings can also serve to design gestures. A line of the take is one OSC message:

```json
{"t":884213.445,"q":12,"a":"/Puara_001/imu/raw","v":[1203456,0.12,-9.71,0.33,0.1,-0.4,0.2,17.1,0.3,-47.0],"dt":1203456}
```

| Key | Meaning |
|---|---|
| `t` | time of arrival, in seconds |
| `q` | number of the message |
| `a` | OSC address |
| `v` | time of the instrument in microseconds, then x, y, and z of the accelerometer, the gyroscope, and the magnetometer |
| `dt` | time of the instrument, repeated for the tools of puara-creator |

The application adds its own messages between the readings: `/calibrator/start` and `/calibrator/confirm` (the performer has pressed the button). A recording can then be calibrated again with the same steps.

`calibration.json` holds the 37 numbers of `ImuCalibration::save()` in puara-gestures, the inclination of the magnetic field, and the quality (error and uncertainty of the accelerometer, of the magnetometer, of both together, and of the gyroscope).
