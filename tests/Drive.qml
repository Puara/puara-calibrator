// SPDX-License-Identifier: AGPL-3.0-or-later
// Presses the buttons of the application, with the instrument of
// fake_instrument.py. Started by tests/end_to_end.sh.
import QtQuick
import "../qml" as Application

Item {
    id: root

    readonly property string port: Util.environmentVariable("CALIBRATOR_PORT")
    readonly property string stepFile: Util.environmentVariable("CALIBRATOR_STEP")
    readonly property string pictures: Util.environmentVariable("CALIBRATOR_PICTURES")
    property var checks: []
    property int next: 0
    property real started: 0

    Application.Main { id: app }

    function everyItem(item, visit) {
        visit(item);
        for (const child of item.children || [])
            everyItem(child, visit);
    }

    function find(matches) {
        let found = null;
        everyItem(app.contentItem, item => { if (!found && matches(item)) found = item; });
        return found;
    }

    function button(text) {
        return find(item => item.text === text && item.clicked !== undefined && item.visible);
    }

    function press(text) {
        const b = button(text);
        check(b !== null && b.enabled !== false, "the button \"" + text + "\" can be pressed");
        if (b)
            b.clicked();
    }

    function perform(step) {
        Util.writeFile(stepFile, step);
    }

    function check(ok, what) {
        checks.push(ok);
        console.log((ok ? "PASS " : "FAIL ") + what);
    }

    function near(a, b, tolerance) {
        return a.every((v, i) => Math.abs(v - b[i]) <= tolerance);
    }

    // The same orientation has two opposite quaternions.
    function orientationIs(w, x, y, z, tolerance) {
        const q = calibration.orientation;
        return near(q, [w, x, y, z], tolerance) || near(q, [-w, -x, -y, -z], tolerance);
    }

    readonly property var view: find(item => item.calibration !== undefined && item.instrument !== undefined)
    readonly property var calibration: view ? view.calibration : null
    readonly property var instrument: view ? view.instrument : null

    function picture(name) {
        View.grabScreen(pictures + "/" + name + ".png");
    }

    // Each step waits for `until`, for `seconds` at most, then calls `then`.
    readonly property var steps: [
        { what: "the score object is ready", seconds: 20, until: () => calibration && calibration.ready, then: () => {
            find(item => item.objectName === "source").currentIndex = 0;
            const field = find(item => item.objectName === "port");
            field.editText = port;
            // A real instrument can be connected to this computer. The test must not
            // open its port.
            if (port === "" || field.editText !== port) {
                check(false, "the application uses the virtual port");
                next = steps.length;
                return;
            }
            press("Connect");
        } },
        { what: "the instrument gives its name", seconds: 10, until: () => instrument.name === "Puara_007" },
        { what: "100 readings per second arrive", seconds: 5, until: () => Math.abs(instrument.rate - 100) < 8, then: () => {
            check(calibration.values.length === 0, "an instrument without calibration has none");
            picture("1-connected");
            press("Start");
            perform("turning");
        } },
        { what: "the first step starts", seconds: 2, until: () => calibration.step === "turning" },
        { what: "the sides fill", seconds: 25, until: () => calibration.progress > 0.5, then: () => picture("2-turning") },
        { what: "the movement is enough", seconds: 60, until: () => calibration.step === "level", then: () => {
            perform("level");
            wait(1, () => press("It is level"));
        } },
        { what: "the level pose is learned", seconds: 8, until: () => calibration.step === "front", then: () => {
            // Without raising the front, the calibration complains.
            press("Its front is raised");
        } },
        { what: "a front that is not raised is refused", seconds: 5, until: () => calibration.problem === "not raised", then: () => {
            picture("3-front");
            perform("front");
            wait(1, () => press("Its front is raised"));
        } },
        { what: "the calibration is done", seconds: 8, until: () => calibration.step === "done", then: () => perform("level") },
        { what: "the instrument lies level, to the north", seconds: 5, until: () => orientationIs(1, 0, 0, 0, 0.04), then: () => {
            check(near(calibration.accl, [0, 0, 1], 0.04), "gravity is on Z: " + calibration.accl);
            check(near(calibration.gyro, [0, 0, 0], 0.01), "the gyroscope is at rest: " + calibration.gyro);
            check(Math.abs(calibration.quality[8] - 70) < 2, "the inclination is " + calibration.quality[8]);
            check(calibration.values.length === 37, "the calibration has 37 numbers");
            perform("left");
        } },
        { what: "it turns to the left by 90 degrees", seconds: 8, until: () => orientationIs(Math.SQRT1_2, 0, 0, Math.SQRT1_2, 0.06), then: () => {
            picture("4-done");
            press("Save on the instrument");
        } },
        { what: "the instrument has saved the calibration", seconds: 5, until: () => near(instrument.savedCalibration, calibration.values, 1e-4) && instrument.savedCalibration.length === 37, then: () => {
            check(view.recorder.lastFolder !== "", "a recording is written in " + view.recorder.lastFolder);
            root.first = calibration.values.slice();
            press("Disconnect");
            check(find(item => item.objectName === "port").editText === port, "the port stays the same");
            wait(0.5, () => press("Connect"));
        } },
        { what: "after a new connection, the calibration of the instrument is in use", seconds: 10, until: () => instrument.savedCalibration.length === 37 && button("Start") && button("Start").enabled, then: () => {
            press("RECORDINGS");
            wait(0.5, () => { picture("5-recordings"); press("Analyze"); });
        } },
        { what: "the recording is read", seconds: 5, until: () => view.replay.running },
        { what: "the recording is finished", seconds: 60, until: () => !view.replay.running, then: () => {
            check(calibration.step === "done", "the recording gives a calibration: " + calibration.step);
            check(near(calibration.values, root.first, 2e-3), "it is the one of the instrument");
            picture("6-analyzed");
        } }
    ]
    property var first: []

    property var later: null
    property real laterAt: 0

    function wait(seconds, action) {
        later = action;
        laterAt = Util.timestamp() + seconds;
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            const now = Util.timestamp();
            if (root.later) {
                if (now >= root.laterAt) {
                    const action = root.later;
                    root.later = null;
                    action();
                }
                return;
            }
            if (root.next >= root.steps.length) {
                root.finish();
                return;
            }
            const step = root.steps[root.next];
            if (root.started === 0)
                root.started = now;
            const done = step.until();
            if (!done && now - root.started < step.seconds)
                return;
            root.check(done, step.what + (done ? " (" + (now - root.started).toFixed(1) + " s)" : ""));
            if (!done) {
                root.picture("failure");
                root.next = root.steps.length;
                root.wait(1, () => {});
                return;
            }
            root.started = 0;
            ++root.next;
            if (step.then)
                step.then();
        }
    }

    function finish() {
        const failed = checks.filter(ok => !ok).length;
        console.log("RESULT " + (checks.length - failed) + " passed, " + failed + " failed");
        app.close();
        Qt.exit(failed === 0 ? 0 : 1);
    }
}
