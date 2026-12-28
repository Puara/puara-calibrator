// SPDX-License-Identifier: AGPL-3.0-or-later
// Puts the numbers of a calibration into words.
.pragma library

// The limits of puara-gestures for the error and the uncertainty of each part.
// The advice is what the performer can do when a value is close to its limit.
var parts = [
    { name: "Accelerometer", error: 0.05, uncertainty: 0.01, advice: "Turn more slowly." },
    { name: "Magnetometer", error: 0.05, uncertainty: 0.01, advice: "Move away from metal." },
    { name: "Both together", error: 0.05, uncertainty: 0.01, advice: "Move away from metal, and turn more slowly." },
    { name: "Gyroscope", error: 0.25, uncertainty: 0.05, advice: "Turn more slowly." }
];

// `quality` holds the error and the uncertainty of each part, then the inclination.
// Returns { name, grade, detail } for each part, where grade is good, fair, or bad.
function describe(quality) {
    return parts.map(function (part, i) {
        var error = quality[2 * i], uncertainty = quality[2 * i + 1];
        var missing = uncertainty > part.uncertainty;
        var worst = Math.max(error / part.error, uncertainty / part.uncertainty);
        return {
            name: part.name,
            grade: worst > 1 ? "bad" : worst > 0.6 ? "fair" : "good",
            detail: worst <= 0.6 ? ""
                : missing || uncertainty / part.uncertainty > error / part.error
                    ? "Show more sides to the ceiling, for a longer time." : part.advice,
            error: error,
            uncertainty: uncertainty
        };
    });
}
