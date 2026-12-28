// SPDX-License-Identifier: AGPL-3.0-or-later
// Finds a sensor that reaches the limit of its range.
.pragma library

// A sensor at its limit repeats its largest value while the movement goes on. At
// rest a value can repeat too, so the largest one has to be far from the usual
// ones.
function Axis() {
    var top = 0;
    var repeats = 0;
    var mean = 0;
    var count = 0;

    this.limit = 0; // the largest value, once the sensor has stopped there

    this.add = function (value) {
        var size = Math.abs(value);
        ++count;
        mean += (size - mean) / count;
        if (size > top * 1.0001) {
            top = size;
            repeats = 1;
            this.limit = 0;
        } else if (size > top * 0.9999) {
            ++repeats;
            if (repeats >= 3 && count > 50 && top > 1.7 * mean)
                this.limit = top;
        } else if (this.limit === 0) {
            repeats = 0;
        }
    };
}

function Sensors() {
    var axes = [];
    for (var i = 0; i < 9; ++i)
        axes.push(new Axis());

    this.add = function (values) {
        for (var i = 0; i < 9; ++i)
            axes[i].add(values[i]);
    };

    // The limit that a sensor has reached (0 for the accelerometer, 1 for the
    // gyroscope, 2 for the magnetometer), or 0.
    this.limit = function (sensor) {
        return Math.max(axes[3 * sensor].limit, axes[3 * sensor + 1].limit,
                        axes[3 * sensor + 2].limit);
    };
}
