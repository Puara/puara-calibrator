// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import Score.UI as UI

// The calibration itself. It is the object "IMU Calibration" of the Puara addon
// of ossia score, which contains the same C++ code as the instruments.
//
// Readings and commands go straight to the running object. Its results come back
// through the addresses of a device that only exists in this document.
Item {
    id: root

    readonly property bool ready: d.ready

    // idle, turning, level, front, or done
    property string step: "idle"
    property string problem: ""
    property real progress: 0
    // One bit per side of the chip that has pointed up.
    property int directions: 0
    // How many readings the object has received since start().
    property int readings: 0
    // The corrected readings, and the orientation (w, x, y, z).
    readonly property var accl: d.list(d.accl)
    readonly property var gyro: d.list(d.gyro)
    readonly property var magn: d.list(d.magn)
    readonly property var orientation: d.list(d.orientation)
    property bool disturbed: false
    // Error and uncertainty of the accelerometer, the magnetometer, both together,
    // and the gyroscope, then the inclination.
    property var quality: [0, 0, 0, 0, 0, 0, 0, 0, 0]
    // The 37 numbers of the calibration, empty before the first one.
    property var values: []

    property bool southernHemisphere: false
    onSouthernHemisphereChanged: d.applyHemisphere()

    // `list` holds one or several readings: the seconds since the previous one,
    // then the 9 numbers of the sensors.
    function add(list) { d.push("Reading", list); }
    function start() { d.push("Start", true); }
    function confirm() { d.push("Confirm", true); }
    function startMounting() { d.push("Mounting", true); }
    function cancel() { d.push("Cancel", true); }
    function restore(numbers) { d.push("Restore", numbers); }

    Component.onCompleted: d.build()

    QtObject {
        id: d

        readonly property string deviceName: "calibration"
        readonly property string scriptedDevice: "910e2d87-a087-430d-b725-c988fe2bea01"
        readonly property string calibrationObject: "4155be2c-9f07-4bbd-a5c1-2bf57f13f250"
        // The outlets of the object, and the type of their value.
        readonly property var outlets: ({
            "Step": "String", "Problem": "String", "Progress": "Float", "Directions": "Int",
            "Readings": "Int", "Accelerometer": "Vec3f", "Gyroscope": "Vec3f",
            "Magnetometer": "Vec3f", "Orientation": "Vec4f", "Disturbed": "Bool",
            "Quality": "List", "Calibration": "List"
        })

        property var process: null
        property bool ready: false

        // Small groups of numbers arrive as vectors of Qt.
        property var accl: Qt.vector3d(0, 0, 0)
        property var gyro: Qt.vector3d(0, 0, 0)
        property var magn: Qt.vector3d(0, 0, 0)
        property var orientation: Qt.vector4d(1, 0, 0, 0)

        UI.AddressSource on accl { address: d.address("Accelerometer"); sendUpdates: false }
        UI.AddressSource on gyro { address: d.address("Gyroscope"); sendUpdates: false }
        UI.AddressSource on magn { address: d.address("Magnetometer"); sendUpdates: false }
        UI.AddressSource on orientation { address: d.address("Orientation"); sendUpdates: false }

        function list(vector) {
            const numbers = [vector.x, vector.y, vector.z];
            return vector.w === undefined ? numbers : numbers.concat(vector.w);
        }

        function address(outlet) {
            return ready ? deviceName + ":/" + outlet.toLowerCase() : "";
        }

        function build() {
            const nodes = Object.keys(outlets).map(
                name => `{ name: "${name.toLowerCase()}", type: Ossia.Type.${outlets[name]} }`);
            Score.createDevice(deviceName, scriptedDevice, {
                Text: `import Ossia 1.0 as Ossia
                       Ossia.Mapper { function createTree() { return [${nodes.join(", ")}]; } }`
            });
            waitForDevice.start();
        }

        function connectObject() {
            process = Score.createProcess(Score.rootInterval(), calibrationObject, "");
            for (const name of Object.keys(outlets))
                Score.setAddress(Score.outlet(process, name), deviceName + ":/" + name.toLowerCase());
            applyHemisphere();
            Score.play();
            ready = true;
        }

        function push(inlet, value) {
            if (ready)
                Score.pushExecutionValue(Score.inlet(process, inlet), value);
        }

        function applyHemisphere() {
            if (process)
                Score.setValue(Score.inlet(process, "Southern hemisphere"), root.southernHemisphere);
        }
    }

    // The device builds its addresses in another thread.
    Timer {
        id: waitForDevice
        interval: 50
        repeat: true
        onTriggered: {
            if (Device.read("calibration:/readings") === undefined)
                return;
            stop();
            d.connectObject();
        }
    }

    UI.AddressSource on step { address: d.address("Step"); sendUpdates: false }
    UI.AddressSource on problem { address: d.address("Problem"); sendUpdates: false }
    UI.AddressSource on progress { address: d.address("Progress"); sendUpdates: false }
    UI.AddressSource on directions { address: d.address("Directions"); sendUpdates: false }
    UI.AddressSource on readings { address: d.address("Readings"); sendUpdates: false }
    UI.AddressSource on disturbed { address: d.address("Disturbed"); sendUpdates: false }
    UI.AddressSource on quality { address: d.address("Quality"); sendUpdates: false }
    UI.AddressSource on values { address: d.address("Calibration"); sendUpdates: false }
}
