// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents

// The last seconds of one sensor, with one curve per axis.
Item {
    id: root

    property alias title: title.text
    // Shown in place of the current values, for a sensor that has a problem.
    property string warning: ""
    // The curves use the same colours in the three graphs.
    readonly property var colors: ["#E4572E", "#3BA55D", "#4C8DFF"]
    readonly property int length: 400

    function add(x, y, z) {
        d.points.push([x, y, z]);
        if (d.points.length > length)
            d.points.shift();
        canvas.refresh();
    }

    function clear() {
        d.points = [];
        d.values = "";
        canvas.refresh();
    }

    QtObject {
        id: d
        property var points: []
        property string values: ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 2

        RowLayout {
            CustomLabel { id: title; font.pixelSize: Theme.fontSizeSmall }
            Item { Layout.fillWidth: true }
            CustomLabel {
                text: root.warning !== "" ? root.warning : d.values
                color: root.warning !== "" ? Theme.errorColor : Theme.textColorSecondary
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        PacedCanvas {
            id: canvas
            Layout.fillWidth: true
            Layout.fillHeight: true

            onPaint: {
                const last = d.points[d.points.length - 1];
                d.values = last ? last.map(v => v.toFixed(Math.abs(v) < 10 ? 2 : 0)).join("   ") : "";
                const ctx = getContext("2d");
                ctx.reset();
                ctx.strokeStyle = Theme.separatorColor;
                ctx.lineWidth = 1;
                ctx.beginPath();
                ctx.moveTo(0, height / 2);
                ctx.lineTo(width, height / 2);
                ctx.stroke();
                let largest = 1e-6;
                for (const p of d.points)
                    largest = Math.max(largest, Math.abs(p[0]), Math.abs(p[1]), Math.abs(p[2]));
                for (let axis = 0; axis < 3; ++axis) {
                    ctx.beginPath();
                    d.points.forEach((p, i) => {
                        const x = width * i / (root.length - 1);
                        const y = height / 2 * (1 - 0.95 * p[axis] / largest);
                        if (i === 0)
                            ctx.moveTo(x, y);
                        else
                            ctx.lineTo(x, y);
                    });
                    ctx.strokeStyle = root.colors[axis];
                    ctx.lineWidth = 1.5;
                    ctx.stroke();
                }
            }
        }
    }
}
