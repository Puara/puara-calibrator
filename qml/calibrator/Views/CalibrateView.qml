// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents
import calibrator
import "../Scripts/Ranges.js" as Ranges

// Connects an instrument, leads the performer through the calibration, and shows
// the result.
Item {
    id: root

    required property Instrument instrument
    required property Calibration calibration
    required property Recorder recorder
    required property Replay replay
    required property var settings

    readonly property bool busy: ["turning", "level", "front"].includes(calibration.step)

    // Uses a recording in place of an instrument.
    function analyze(name, steps) {
        d.recordingName = name;
        d.message = "";
        d.finished = false;
        d.hasQuality = false;
        instrument.step = "idle";
        replay.play(steps);
    }

    // Uses an earlier calibration, which can then be saved on the instrument.
    function restore(name, values) {
        d.recordingName = "";
        d.finished = false;
        d.hasQuality = false;
        calibration.restore(values);
        d.message = qsTr("The calibration %1 is in use. It is not on the instrument yet.").arg(name);
    }

    QtObject {
        id: d

        property string recordingName: ""
        property string message: ""
        property bool isProblem: false
        // The last calibration has reached its last step.
        property bool finished: false
        // The numbers of the quality are those of the last movement.
        property bool hasQuality: false
        property var ranges: new Ranges.Sensors()
        property var limits: [0, 0, 0]
        property var up: [0, 0, 0]

        readonly property var titles: ({
            idle: qsTr("Ready"),
            turning: qsTr("Turn the instrument in every direction"),
            level: qsTr("Lay the instrument level"),
            front: qsTr("Raise the front of the instrument"),
            done: qsTr("Calibrated")
        })
        readonly property var instructions: ({
            idle: qsTr("Hold the instrument in your hand, away from metal furniture and speakers."),
            turning: qsTr("Turn it slowly, upside down included. Half a turn takes 3 seconds or more. Fill the dots of the sphere: the ring shows the side that points up now."),
            level: qsTr("Put it down in its normal position, leave it still, and press the button."),
            front: qsTr("Lift only its front, by about 30 degrees. Hold it still and press the button."),
            done: qsTr("Move the instrument and check that the box on the right follows it.")
        })
        readonly property var problems: ({
            "too fast": qsTr("The movement is too fast. Turn the instrument more slowly."),
            "metal": qsTr("The magnetic field changes. Move away from metal and speakers."),
            "missing directions": qsTr("Some directions are missing. Show every side to the ceiling."),
            "moving": qsTr("The instrument moves. Leave it still."),
            "not raised": qsTr("Raise only the front, by about 30 degrees.")
        })

        function show(text, isProblem) {
            message = text;
            d.isProblem = isProblem;
        }

        function start(mountingOnly) {
            show("", false);
            recordingName = "";
            finished = false;
            if (mountingOnly) {
                calibration.startMounting();
                return;
            }
            hasQuality = false;
            recorder.begin(instrument.name);
            recorder.addCommand("start");
            calibration.start();
        }

        function confirm() {
            recorder.addCommand("confirm");
            calibration.confirm();
        }

        function cancel() {
            calibration.cancel();
            recorder.discard();
        }

        function save() {
            show(qsTr("Saving..."), false);
            instrument.saveCalibration(calibration.values, problem => {
                show(problem === "" ? qsTr("The calibration is saved on the instrument.") : problem,
                     problem !== "");
            });
        }

        function toggleConnection() {
            show("", false);
            if (instrument.source !== Instrument.Source.None) {
                if (root.busy)
                    cancel();
                instrument.disconnect();
                return;
            }
            ranges = new Ranges.Sensors();
            limits = [0, 0, 0];
            [accelerometer, gyroscope, magnetometer].forEach(curves => curves.clear());
            if (source.currentIndex === 0) {
                settings.port = port.editText;
                instrument.connectUsb(port.editText);
            } else if (source.currentIndex === 1) {
                settings.host = host.text;
                settings.networkPort = Number(networkPort.text);
                instrument.connectNetwork(settings.networkPort, host.text);
            } else {
                instrument.connectSimulation();
            }
        }

        // Neither score nor Qt Quick lists the serial ports.
        function listPorts() {
            if (Qt.platform.os === "windows")
                return;
            Util.shell("ls /dev/serial/by-id/* /dev/ttyUSB* /dev/ttyACM* /dev/cu.* 2>/dev/null",
                       (code, out, error) => {
                const typed = port.editText;
                const found = out.trim().split("\n").filter(p => p !== "" && !/Bluetooth/.test(p));
                port.model = found;
                port.editText = typed !== "" ? typed : found.length > 0 ? found[0] : "";
            });
        }
    }

    Connections {
        target: root.instrument

        function onReading(micros, seconds, sensors) {
            if (root.replay.running)
                return;
            root.recorder.addReading(micros, sensors);
            root.calibration.add([seconds].concat(sensors));
            d.ranges.add(sensors);
            d.up = sensors.slice(0, 3);
            accelerometer.add(sensors[0], sensors[1], sensors[2]);
            gyroscope.add(sensors[3], sensors[4], sensors[5]);
            magnetometer.add(sensors[6], sensors[7], sensors[8]);
        }

        function onFailed(reason) {
            if (root.busy)
                d.cancel();
            d.show(reason, true);
        }

        function onSavedCalibrationChanged() {
            // The instrument sends its calibration when it connects.
            if (root.instrument.savedCalibration.length > 0 && !root.busy && !d.finished
                    && !root.replay.running) {
                root.calibration.restore(root.instrument.savedCalibration);
                if (d.message === "")
                    d.show(qsTr("The instrument has a calibration, which is in use."), false);
            }
        }
    }

    Connections {
        target: root.calibration

        function onStepChanged() {
            const step = root.calibration.step;
            if (!root.replay.running)
                root.instrument.step = step;
            if (step === "level")
                d.hasQuality = true;
            if (step === "done") {
                d.finished = true;
                orientation.faceForward();
            }
            if ((step === "done" || step === "idle") && root.recorder.recording)
                finishRecording.restart();
        }
    }

    // The numbers of the calibration arrive with the last step, in any order.
    Timer {
        id: finishRecording
        interval: 200
        onTriggered: root.recorder.finish(root.instrument.rate,
                                          d.finished ? root.calibration.values : [],
                                          root.calibration.quality)
    }

    Connections {
        target: root.replay

        function onFinished(complete) {
            if (complete) {
                d.show(qsTr("The recording gives this calibration."), false);
                return;
            }
            // The movement was good enough when the step after it has started.
            const good = d.hasQuality;
            const reason = d.problems[root.calibration.problem]
                         || qsTr("It needs 30 seconds or more of slow movement in every direction.");
            d.show(good ? qsTr("The movement of this recording is good enough. The recording has no level pose, so its calibration is not kept.")
                        : qsTr("This recording does not give a calibration. %1").arg(reason), !good);
            root.calibration.cancel();
        }
    }

    Timer {
        interval: 500
        repeat: true
        running: root.visible
        onTriggered: d.limits = [0, 1, 2].map(i => d.ranges.limit(i))
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Theme.padding
        spacing: Theme.padding

        // ---- The instrument and its sensors ----
        ColumnLayout {
            Layout.minimumWidth: 300
            Layout.maximumWidth: 300
            Layout.fillHeight: true
            spacing: Theme.padding

            Card {
                title: qsTr("Instrument")
                Layout.fillWidth: true

                CustomComboBox {
                    id: source
                    objectName: "source"
                    Layout.fillWidth: true
                    model: [qsTr("USB"), qsTr("Network"), qsTr("Simulated instrument")]
                    enabled: root.instrument.source === Instrument.Source.None
                    currentIndex: root.settings.source
                    onActivated: root.settings.source = currentIndex
                }
                RowLayout {
                    visible: source.currentIndex === 0
                    EditableComboBox {
                        id: port
                        objectName: "port"
                        Layout.fillWidth: true
                        editText: root.settings.port
                        enabled: source.enabled
                    }
                    ActionButton {
                        text: qsTr("List")
                        visible: Qt.platform.os !== "windows"
                        enabled: source.enabled
                        onClicked: d.listPorts()
                    }
                }
                GridLayout {
                    visible: source.currentIndex === 1
                    columns: 2
                    CustomLabel { text: qsTr("Its address") }
                    CustomTextField {
                        id: host
                        Layout.fillWidth: true
                        text: root.settings.host
                        placeholderText: "192.168.1.20"
                        enabled: source.enabled
                    }
                    CustomLabel { text: qsTr("Port here") }
                    CustomTextField {
                        id: networkPort
                        Layout.fillWidth: true
                        text: root.settings.networkPort
                        inputMethodHints: Qt.ImhDigitsOnly
                        enabled: source.enabled
                    }
                }
                ActionButton {
                    Layout.fillWidth: true
                    text: source.enabled ? qsTr("Connect") : qsTr("Disconnect")
                    highlighted: source.enabled
                    enabled: !source.enabled || (root.calibration.ready
                             && (source.currentIndex !== 0 || port.editText !== ""))
                    onClicked: d.toggleConnection()
                }
                CustomLabel {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textColorSecondary
                    text: source.enabled ? qsTr("Not connected")
                        : !root.instrument.answers ? qsTr("Waiting for the instrument...")
                        : qsTr("%1, %2 readings per second").arg(root.instrument.name).arg(root.instrument.rate)
                          + (root.instrument.missing > 0
                             ? qsTr(", %1 missing").arg(root.instrument.missing) : "")
                }
            }

            Card {
                title: qsTr("Raw readings")
                Layout.fillWidth: true
                Layout.fillHeight: true

                SensorCurves {
                    id: accelerometer
                    title: qsTr("Accelerometer")
                    warning: d.limits[0] > 0 ? qsTr("stops at %1").arg(d.limits[0].toFixed(1)) : ""
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
                SensorCurves {
                    id: gyroscope
                    title: qsTr("Gyroscope")
                    warning: d.limits[1] > 0 ? qsTr("stops at %1").arg(d.limits[1].toFixed(1)) : ""
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
                SensorCurves {
                    id: magnetometer
                    title: qsTr("Magnetometer")
                    warning: d.limits[2] > 0 ? qsTr("stops at %1").arg(d.limits[2].toFixed(1)) : ""
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
                CustomLabel {
                    visible: d.limits[0] > 0 || d.limits[1] > 0
                    text: qsTr("A sensor reaches the end of its range. Set a larger range in the driver of the instrument, because a calibration cannot repair it.")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.errorColor
                }
            }
        }

        // ---- The guide ----
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true

            CustomLabel {
                text: root.replay.running ? qsTr("Reading %1").arg(d.recordingName)
                                          : d.titles[root.calibration.step] || ""
                font.pixelSize: 28
                font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
            CustomLabel {
                text: d.instructions[root.calibration.step] || ""
                visible: !root.replay.running
                font.pixelSize: Theme.fontSizeSubtitle
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                Layout.minimumHeight: 2 * Theme.fontSizeSubtitle * 1.5
            }

            DirectionSphere {
                Layout.fillWidth: true
                Layout.fillHeight: true
                directions: root.calibration.directions
                up: d.up
                opacity: root.calibration.step === "turning" || root.replay.running ? 1 : 0.35
            }

            ProgressBar {
                id: bar
                Layout.fillWidth: true
                value: root.replay.running ? root.replay.progress : root.calibration.progress
                visible: root.busy || root.replay.running
                background: Rectangle {
                    implicitHeight: 8
                    radius: 4
                    color: Theme.backgroundColorTertiary
                }
                contentItem: Item {
                    Rectangle {
                        width: bar.visualPosition * parent.width
                        height: parent.height
                        radius: 4
                        color: Theme.primaryColor
                    }
                }
            }

            CustomLabel {
                readonly property string problem: root.replay.running ? ""
                                                  : d.problems[root.calibration.problem] || ""
                text: problem !== "" ? problem : d.message
                color: problem !== "" || d.isProblem ? Theme.errorColor : Theme.textColor
                Layout.fillWidth: true
                Layout.minimumHeight: Theme.fontSizeBody * 3
                wrapMode: Text.WordWrap
            }

            RowLayout {
                spacing: Theme.spacing

                ActionButton {
                    text: qsTr("Start")
                    visible: !root.busy
                    highlighted: root.instrument.rate > 0 && !d.finished
                    enabled: root.instrument.rate > 0 && !root.replay.running
                    onClicked: d.start(false)
                }
                ActionButton {
                    text: qsTr("Only level and front")
                    visible: !root.busy && root.calibration.values.length > 0
                    enabled: root.instrument.rate > 0 && !root.replay.running
                    onClicked: d.start(true)
                }
                ActionButton {
                    text: root.calibration.step === "level" ? qsTr("It is level") : qsTr("Its front is raised")
                    visible: !root.replay.running
                             && (root.calibration.step === "level" || root.calibration.step === "front")
                    highlighted: true
                    onClicked: d.confirm()
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    text: qsTr("Cancel")
                    visible: root.busy && !root.replay.running
                    onClicked: d.cancel()
                }
                ActionButton {
                    text: qsTr("Save on the instrument")
                    visible: !root.busy && root.calibration.values.length > 0
                    enabled: root.instrument.answers && !root.replay.running
                    highlighted: d.finished
                    onClicked: d.save()
                }
            }
        }

        // ---- The result ----
        ColumnLayout {
            Layout.minimumWidth: 300
            Layout.maximumWidth: 300
            Layout.fillHeight: true
            spacing: Theme.padding

            Card {
                title: qsTr("Orientation")
                Layout.fillWidth: true
                Layout.fillHeight: true

                OrientationView {
                    id: orientation
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: root.calibration.orientation
                    // Before the last step, the axes are those of the chip.
                    active: root.calibration.values.length > 0 && !root.busy
                }
                CustomLabel {
                    text: !orientation.active ? qsTr("Needs a calibration")
                        : root.calibration.disturbed ? qsTr("A magnet or steel is near") : qsTr("The field is clear")
                    color: root.calibration.disturbed ? Theme.errorColor : Theme.textColorSecondary
                }
                ActionButton {
                    text: qsTr("This is the front")
                    enabled: orientation.active
                    onClicked: orientation.faceForward()
                }
            }

            Card {
                title: qsTr("Result")
                Layout.fillWidth: true

                ResultTable {
                    Layout.fillWidth: true
                    visible: d.hasQuality
                    quality: root.calibration.quality
                    showNumbers: numbers.checked
                }
                CustomLabel {
                    visible: !d.hasQuality
                    text: qsTr("The quality of the calibration appears here.")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textColorSecondary
                }
                CustomSwitch {
                    id: numbers
                    visible: d.hasQuality
                    text: qsTr("Numbers")
                }
                CustomSwitch {
                    text: qsTr("Southern hemisphere")
                    checked: root.settings.southern
                    enabled: !root.busy
                    onToggled: root.settings.southern = checked
                }
            }
        }
    }

    Component.onCompleted: d.listPorts()
}
