# Development

## Structure

| Folder | Content |
|---|---|
| `qml/Main.qml` | the window |
| `qml/calibrator/Instrument.qml` | connection to the instrument, over USB, the network, or simulated |
| `qml/calibrator/Calibration.qml` | bridge to the object **IMU Calibration** of [score-addon-puara](https://github.com/ossia/score-addon-puara), which runs the C++ code of puara-gestures |
| `qml/calibrator/Recorder.qml`, `Replay.qml` | recordings |
| `qml/calibrator/Scripts` | functions without interface: OSC, files, ranges, simulator |
| `qml/calibrator/Views`, `Components` | what the performer sees |
| `qml/ca/qc/sat/qmlcomponents` | shared components of the SAT applications (submodule) |
| `firmware` | example for an instrument |

The document of score is empty at the start. `Calibration.qml` creates the object and a device whose addresses carry the results to the interface.

## Run from the sources

The application needs an ossia score 3.9.1 or later that contains the object **IMU Calibration**. The build of the workflow in `.github/workflows/build.yml` has the options.

```sh
git submodule update --init
source environment
QML2_IMPORT_PATH=$PWD/qml ossia-score --no-restore --ui qml/Main.qml
```

With `--ui-debug`, score also opens its editor.

## Test

- `tests/run.sh` tests the scripts. It only needs Qt Quick Test.
- `tests/end_to_end.sh <path to ossia-score>` runs the application with an instrument on a virtual serial port. It connects, calibrates, saves, connects again, and analyzes the recording. It works on Linux and macOS.

## Known limits

- Neither ossia score 3.9.1 nor Qt Quick lists the serial ports. The application uses the shell on Linux and macOS. On Windows, the name has to be typed.
- Without certificates, macOS and Windows show a security warning when the application opens for the first time.
