// SPDX-License-Identifier: AGPL-3.0-or-later
// The files of a recording. They follow the corpus format of puara-creator
// (docs/FORMAT.md in https://github.com/Puara/puara-creator), so its tools can
// read them.
.pragma library

// The commands of a calibration are stored in the recording, next to the
// readings, so that a file can be calibrated again step by step.
var commandPrefix = "/calibrator/";

function twoDigits(n) {
    return (n < 10 ? "0" : "") + n;
}

function sessionId(date, device) {
    return date.getFullYear() + twoDigits(date.getMonth() + 1) + twoDigits(date.getDate())
        + "-" + twoDigits(date.getHours()) + twoDigits(date.getMinutes())
        + twoDigits(date.getSeconds())
        + "_calibration_" + device.replace(/[^A-Za-z0-9-]+/g, "-");
}

// `micros` is the time of the instrument, and `null` for a command.
function line(message, index) {
    var fields = { t: message.t, q: index, a: message.address, v: message.args };
    if (message.micros !== null)
        fields.dt = message.micros;
    return JSON.stringify(fields);
}

function takeFile(messages) {
    return messages.map(line).join("\n") + "\n";
}

function round(value, digits) {
    var scale = Math.pow(10, digits);
    return Math.round(value * scale) / scale;
}

function duration(messages) {
    return messages.length > 1 ? messages[messages.length - 1].t - messages[0].t : 0;
}

function takeMetaFile(messages) {
    var start = messages.length > 0 ? messages[0].t : 0;
    return JSON.stringify({
        schema_version: 1,
        take: 1,
        kind: "ambient",
        status: "complete",
        t_start: start,
        t_end: start + duration(messages),
        duration_s: round(duration(messages), 3),
        message_count: messages.length
    }, null, 2) + "\n";
}

function eventsFile(messages) {
    var start = messages.length > 0 ? messages[0].t : 0;
    var end = start + duration(messages);
    return [
        { t: start, kind: "session_start" },
        { t: start, kind: "take_start", take: 1, take_kind: "ambient" },
        { t: end, kind: "take_end", take: 1, reps_completed: 0 },
        { t: end, kind: "session_end" }
    ].map(function (e) { return JSON.stringify(e); }).join("\n") + "\n";
}

function metaFile(id, date, device, rate, appVersion, messages) {
    var start = messages.length > 0 ? messages[0].t : 0;
    return JSON.stringify({
        schema_version: 1,
        session_id: id,
        created_utc: date.toISOString(),
        split: "train",
        subject: { id: "calibration" },
        device: { id: device, nominal_rate_hz: Math.round(rate) },
        clock: {
            source: "CLOCK_MONOTONIC",
            unit: "microsecond",
            monotonic_at_start_us: Math.round(start * 1e6),
            wall_at_start_utc: date.toISOString()
        },
        namespace: [{
            address: "/" + device + "/imu/raw",
            role: "unknown",
            frame: "device",
            arity: 10,
            rate_hz: Math.round(rate),
            gravity_included: true
        }],
        namespace_inferred: false,
        software: { tool: "puara-calibrator", version: appVersion }
    }, null, 2) + "\n";
}

function calibrationFile(device, date, values, quality) {
    return JSON.stringify({
        device: device,
        created_utc: date.toISOString(),
        inclination: quality[8],
        quality: quality,
        values: values
    }, null, 2) + "\n";
}

// The seconds between two times of the instrument. It counts microseconds on 32
// bits, and starts again from 0 after 71 minutes.
function secondsBetween(previous, micros) {
    return ((micros - previous) >>> 0) * 1e-6;
}

// Reads a take. Returns a list of { command } and { seconds, sensors }, or throws
// an error that explains the problem.
function parseTake(text) {
    var steps = [];
    var previous = null;
    var lines = text.split("\n");
    for (var i = 0; i < lines.length; ++i) {
        if (lines[i].trim() === "")
            continue;
        var message;
        try {
            message = JSON.parse(lines[i]);
        } catch (e) {
            if (i === lines.length - 1)
                break; // the recording stopped in the middle of a line
            throw new Error("line " + (i + 1) + " is not JSON");
        }
        if (message.a.indexOf(commandPrefix) === 0) {
            steps.push({ command: message.a.substring(commandPrefix.length) });
        } else if (/\/imu\/raw$/.test(message.a) && message.v.length === 10) {
            var micros = message.v[0];
            steps.push({
                seconds: previous === null ? 0 : secondsBetween(previous, micros),
                sensors: message.v.slice(1)
            });
            previous = micros;
        }
    }
    return check(steps);
}

// Reads a table with a header. The times are in milliseconds.
function parseTable(text) {
    var lines = text.split(/\r?\n/);
    var header = lines[0].split(",").map(function (name) { return name.trim(); });
    function columnsOf(names) {
        for (var i = 0; i < names.length; ++i) {
            var found = ["x", "y", "z"].map(function (axis) {
                return header.indexOf(names[i] + "_" + axis);
            });
            if (found.indexOf(-1) < 0)
                return found;
        }
        return null;
    }
    var time = header.indexOf("timestamp");
    var sensors = [columnsOf(["accl", "accel", "acc"]), columnsOf(["gyro", "gyr"]),
                   columnsOf(["magn", "mag"])];
    if (time < 0 || !sensors[0])
        throw new Error("the table needs the columns timestamp, accl_x, accl_y, and accl_z");

    var steps = [];
    var previous = null;
    for (var i = 1; i < lines.length; ++i) {
        var cells = lines[i].split(",").map(Number);
        if (cells.length < header.length || cells.some(isNaN))
            continue;
        var values = [];
        sensors.forEach(function (columns) {
            for (var j = 0; j < 3; ++j)
                values.push(columns ? cells[columns[j]] : 0);
        });
        steps.push({
            seconds: previous === null ? 0 : Math.max(0, cells[time] - previous) / 1000,
            sensors: values
        });
        previous = cells[time];
    }
    return check(steps);
}

function check(steps) {
    if (!steps.some(function (step) { return step.sensors; }))
        throw new Error("the file has no reading of an IMU");
    return steps;
}
