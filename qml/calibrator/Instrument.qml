// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import "Scripts/Osc.js" as Osc
import "Scripts/Recording.js" as Recording
import "Scripts/Simulator.js" as Simulator

// The connection to an instrument, over USB, over the network, or simulated.
//
// The instrument runs puara-module, which gives access to its settings with OSC
// messages (see "Control over USB" in its book). The firmware of this repository
// adds two settings:
//   imu_stream       1 to send the raw readings, 0 to stop
//   imu_calibration  the 37 numbers of a calibration, separated by spaces
// and one message, /<name>/imu/raw, with the time in microseconds, then x, y, and z
// of the accelerometer, the gyroscope, and the magnetometer.
Item {
    id: root

    enum Source { None, Usb, Network, Simulation }

    property int source: Instrument.Source.None
    // The name that the instrument has given. Empty before its first answer.
    property string name: ""
    readonly property bool answers: name !== ""
    // Readings per second, 0 when nothing arrives.
    property real rate: 0
    // Readings that did not arrive, since the connection.
    property int missing: 0
    // The calibration that the instrument has saved, as a list of numbers.
    property var savedCalibration: []
    // The step of the calibration, which the simulated performer follows.
    property string step: "idle"

    // `micros` is the time of the instrument, `seconds` the time since the
    // previous reading, and `sensors` the 9 numbers.
    signal reading(var micros, real seconds, var sensors)
    signal log(string line)
    signal failed(string reason)

    function connectUsb(port) {
        disconnect();
        source = Instrument.Source.Usb;
        const decoder = new Osc.Decoder(d.receive, line => root.log(line));
        const connection = ++d.connection;
        d.socket = Protocols.serial({
            Transport: { Port: port, Baud: 115200 },
            onBytes: bytes => {
                if (connection === d.connection)
                    decoder.receive(new Uint8Array(bytes));
            },
            onError: () => d.fail(connection, qsTr("The port %1 does not open. Is another program using it?").arg(port)),
            onClose: () => d.fail(connection, qsTr("The instrument is disconnected."))
        });
    }

    // Readings arrive on `port`. `host` is the address of the instrument, for its
    // settings.
    function connectNetwork(port, host) {
        disconnect();
        source = Instrument.Source.Network;
        d.host = host;
        const connection = ++d.connection;
        d.socket = Protocols.inboundUDP({
            Transport: { Bind: "0.0.0.0", Port: port },
            onMessage: bytes => {
                if (connection !== d.connection)
                    return;
                const message = Osc.decode(new Uint8Array(bytes));
                if (message)
                    d.receive(message.address, message.args);
            },
            onError: () => d.fail(connection, qsTr("The network port %1 does not open. Is another program using it?").arg(port))
        });
    }

    function connectSimulation() {
        disconnect();
        source = Instrument.Source.Simulation;
        d.simulated = new Simulator.Instrument();
        d.simulatedStart = Util.timestamp();
        d.simulatedReadings = 0;
        name = "Simulated";
    }

    function disconnect() {
        if (answers)
            d.set("imu_stream", 0);
        ++d.connection; // what still arrives from the old connection is ignored
        if (d.socket && d.socket.close)
            d.socket.close();
        d.socket = null;
        d.simulated = null;
        d.lastMicros = null;
        d.saving = null;
        source = Instrument.Source.None;
        name = "";
        rate = 0;
        missing = 0;
        savedCalibration = [];
    }

    // Calls `done` with an empty text, or with the reason of the failure.
    function saveCalibration(values, done) {
        if (!answers) {
            done(qsTr("No instrument is connected."));
            return;
        }
        d.saving = { text: values.map(v => Number(v).toPrecision(8)).join(" "), done: done };
        saveTimeout.restart();
        d.set("imu_calibration", d.saving.text);
        if (source === Instrument.Source.Simulation) {
            savedCalibration = values;
            d.endSaving("");
        }
    }

    QtObject {
        id: d

        // A number for each connection, so that late messages are recognized.
        property int connection: 0
        property var socket: null
        property string host: ""
        property var simulated: null
        property real simulatedStart: 0
        property int simulatedReadings: 0

        property var lastMicros: null
        property real period: 0
        property int received: 0
        property var saving: null

        function fail(connection, reason) {
            if (connection !== d.connection)
                return;
            root.disconnect();
            root.failed(reason);
        }

        function receive(address, args) {
            const parts = address.split("/"); // the first one is empty
            const command = parts.slice(2).join("/");
            if (command === "imu/raw" && args.length === 10) {
                d.addReading(parts[1], args);
            } else if (command === "ping") {
                d.meet(parts[1]);
            } else if (command === "settings/imu_calibration") {
                root.savedCalibration = d.numbers(args[0]);
                if (d.saving && args[0] === d.saving.text)
                    d.send("writesettings", "", []);
            } else if (command === "writesettings") {
                d.endSaving("");
            } else if (command === "error") {
                root.log(args.join(": "));
                if (/imu_stream$/.test(args[0])) {
                    const name = root.name;
                    root.disconnect();
                    root.failed(qsTr("%1 answers, but its firmware does not send raw readings. The folder firmware of Puara Calibrator has an example.").arg(name));
                    return;
                }
                d.endSaving(args[1] || qsTr("The instrument refused the calibration."));
            }
        }

        function meet(name) {
            if (root.name === name)
                return;
            root.name = name;
            d.send("settings/imu_calibration", "", []);
            d.set("imu_stream", 1);
        }

        function addReading(name, args) {
            if (root.source === Instrument.Source.Network && root.name !== name)
                d.meet(name);
            const micros = args[0];
            let seconds = 0;
            if (d.lastMicros !== null)
                seconds = Recording.secondsBetween(d.lastMicros, micros);
            if (seconds > 60) {
                d.lastMicros = null; // the instrument has started again, or the message is late
                seconds = 0;
            }
            d.lastMicros = micros;
            ++d.received;
            if (seconds > 0) {
                if (d.period > 0 && seconds > 1.7 * d.period)
                    root.missing += Math.round(seconds / d.period) - 1;
                else
                    d.period += (d.period > 0 ? 0.05 : 1) * (seconds - d.period);
            }
            root.reading(micros, seconds, args.slice(1));
        }

        function numbers(text) {
            const values = String(text).trim().split(/\s+/).map(Number);
            return values.length === 37 && !values.some(isNaN) ? values : [];
        }

        function endSaving(problem) {
            if (!d.saving)
                return;
            const done = d.saving.done;
            d.saving = null;
            saveTimeout.stop();
            done(problem);
        }

        function set(setting, value) {
            const text = typeof value === "string";
            if (root.source === Instrument.Source.Network)
                d.post(setting, value);
            else
                d.send("settings/" + setting, text ? "s" : "f", [value]);
        }

        // Every instrument answers to the name "*".
        function send(command, tags, args) {
            if (root.source !== Instrument.Source.Usb || !d.socket)
                return;
            const address = "/" + (root.name || "*") + "/" + command;
            d.socket.write(new Uint8Array(Osc.frame(Osc.encode(address, tags, args))).buffer);
        }

        // Over the network, the settings go through the web page of the module.
        function post(setting, value) {
            if (d.host === "")
                return;
            const request = new XMLHttpRequest();
            request.onreadystatechange = () => {
                if (request.readyState !== XMLHttpRequest.DONE || setting !== "imu_calibration")
                    return;
                if (request.status === 200)
                    root.savedCalibration = d.numbers(value);
                d.endSaving(request.status === 200
                            ? "" : qsTr("The instrument does not answer at %1.").arg(d.host));
            };
            request.open("POST", "http://" + d.host + "/settings.html");
            request.setRequestHeader("Content-Type", "application/x-www-form-urlencoded");
            request.send(setting + "=" + encodeURIComponent(value));
        }
    }

    // An ESP32 can restart when the port opens, so the first messages may be lost.
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.source === Instrument.Source.Usb && !root.answers
        onTriggered: d.send("ping", "", [])
    }

    Timer {
        id: saveTimeout
        interval: 5000
        onTriggered: d.endSaving(qsTr("The instrument does not answer."))
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.source !== Instrument.Source.None
        onTriggered: {
            root.rate = d.received;
            d.received = 0;
        }
    }

    Timer {
        interval: 20
        repeat: true
        running: root.source === Instrument.Source.Simulation
        onTriggered: {
            const due = 100 * (Util.timestamp() - d.simulatedStart);
            while (d.simulatedReadings < due) {
                ++d.simulatedReadings;
                d.addReading(root.name, [10000 * d.simulatedReadings].concat(d.simulated.read(root.step, 0.01)));
            }
        }
    }
}
