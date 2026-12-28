// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick

// Gives a recording to the calibration, as fast as possible.
Item {
    id: root

    required property Calibration calibration
    property bool running: false
    property real progress: 0

    // `complete` is false when the recording ends before the last step.
    signal finished(bool complete)

    function play(steps) {
        d.steps = steps;
        if (!steps.some(s => s.command === "start"))
            d.steps = [{ command: "start" }].concat(steps); // any other recording
        d.next = 0;
        d.sent = 0;
        running = true;
        timer.start();
    }

    QtObject {
        id: d
        property var steps: []
        property int next: 0
        // Readings since the last start.
        property int sent: 0
        property bool afterCommand: false
        readonly property int batch: 100

        function command(name) {
            if (name === "start") {
                d.sent = 0;
                root.calibration.start();
            } else if (name === "confirm") {
                root.calibration.confirm();
            }
        }
    }

    // The object takes readings before commands, so a command waits until it has
    // counted all the readings, and the next readings wait for the next tick.
    Timer {
        id: timer
        interval: d.afterCommand ? 150 : 10
        repeat: true
        onTriggered: {
            if (d.afterCommand) {
                d.afterCommand = false;
                return;
            }
            if (root.calibration.readings < d.sent)
                return;
            root.progress = d.next / d.steps.length;
            if (d.next >= d.steps.length) {
                stop();
                root.running = false;
                root.finished(root.calibration.step === "done");
                return;
            }
            if (d.steps[d.next].command) {
                d.command(d.steps[d.next++].command);
                d.afterCommand = true;
                return;
            }
            const readings = [];
            while (d.next < d.steps.length && d.steps[d.next].sensors
                   && readings.length < 10 * d.batch) {
                readings.push(d.steps[d.next].seconds, ...d.steps[d.next].sensors);
                ++d.next;
            }
            d.sent += readings.length / 10;
            root.calibration.add(readings);
        }
    }
}
