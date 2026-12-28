// SPDX-License-Identifier: AGPL-3.0-or-later
// An instrument that does not exist, to try the application and to test it.
//
// Its chip is upright and turned to a side. The X axis of its accelerometer and
// of its gyroscope is reversed, as in the LSM9DS1. Every sensor has errors.
.pragma library

function multiply(a, b) {
    return [
        a[0] * b[0] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
        a[0] * b[1] + a[1] * b[0] + a[2] * b[3] - a[3] * b[2],
        a[0] * b[2] - a[1] * b[3] + a[2] * b[0] + a[3] * b[1],
        a[0] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[0]
    ];
}

function conjugate(q) {
    return [q[0], -q[1], -q[2], -q[3]];
}

function rotate(q, v) {
    var r = multiply(multiply(q, [0, v[0], v[1], v[2]]), conjugate(q));
    return [r[1], r[2], r[3]];
}

function turn(axis, radians) {
    var length = Math.sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2]);
    if (length === 0)
        return [1, 0, 0, 0];
    var s = Math.sin(radians / 2) / length;
    return [Math.cos(radians / 2), axis[0] * s, axis[1] * s, axis[2] * s];
}

function noise(size) {
    // The sum of three random numbers is close to a normal distribution.
    return size * 2 * (Math.random() + Math.random() + Math.random() - 1.5);
}

function Instrument() {
    var mount = multiply(turn([0, 1, 0], 1.4), turn([1, 0, 0], 0.6));
    var pose = [1, 0, 0, 0]; // of the instrument, in the room
    var time = 0;
    // 50 microtesla, to the north and down by 70 degrees, as in Montreal.
    var field = [17.1, 0, -47.0];

    // `step` is the one of the calibration. The simulated performer follows it.
    this.read = function (step, seconds) {
        time += seconds;
        var rate = [0, 0, 0];
        if (step === "turning") {
            rate = [Math.sin(0.9 * time), Math.cos(0.7 * time), Math.sin(0.4 * time + 1)];
            var speed = Math.sqrt(rate[0] * rate[0] + rate[1] * rate[1] + rate[2] * rate[2]);
            pose = multiply(pose, turn(rate, speed * seconds));
        } else if (step === "level") {
            pose = [1, 0, 0, 0];
        } else if (step === "front") {
            pose = turn([0, 1, 0], -0.5);
        } else {
            // It leans slowly, and turns to the left.
            pose = multiply(turn([0, 0, 1], 0.4 * time),
                            turn([0, 1, 0], -0.4 * Math.sin(0.8 * time)));
        }

        var chip = conjugate(multiply(pose, mount));
        var up = rotate(chip, [0, 0, 1]);
        var north = rotate(chip, field);
        var w = rotate(conjugate(mount), rate);
        return [
            9.81 * (-1.01 * up[0] + 0.04) + noise(0.03),
            9.81 * (0.98 * up[1] - 0.03) + noise(0.03),
            9.81 * (1.02 * up[2] + 0.05) + noise(0.03),
            -58.4 * w[0] + 1.5 + noise(0.05),
            55.6 * w[1] - 2.0 + noise(0.05),
            57.9 * w[2] + 0.7 + noise(0.05),
            1.15 * north[0] + 0.08 * north[1] - 0.05 * north[2] + 65 + noise(0.3),
            0.08 * north[0] + 0.90 * north[1] + 0.10 * north[2] - 35 + noise(0.3),
            -0.05 * north[0] + 0.10 * north[1] + 1.02 * north[2] + 30 + noise(0.3)
        ];
    };
}
