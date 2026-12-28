// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import ca.qc.sat.qmlcomponents

// The 26 sides of the chip on a sphere. A side fills when it has pointed up, and
// a ring shows the side that points up now.
Item {
    id: root

    // One bit per side: x + 3 * y + 9 * z, with 0, 1, and 2 for the negative side,
    // the middle, and the positive side of an axis.
    property int directions: 0
    property var up: [0, 0, 0]
    readonly property int seen: {
        let count = 0;
        for (let i = 0; i < 27; ++i)
            count += (directions >> i) & 1;
        return count;
    }

    onDirectionsChanged: canvas.refresh()
    onUpChanged: canvas.refresh()

    PacedCanvas {
        id: canvas
        anchors.fill: parent

        readonly property real radius: Math.min(width, height) / 2 - 14

        // The sphere is seen from a little above and from the side, so that no
        // side hides exactly behind another one.
        function project(v) {
            const length = Math.hypot(v[0], v[1], v[2]) || 1;
            const x = v[0] / length, y = v[1] / length, z = v[2] / length;
            const turn = 0.45, lean = 0.35;
            const right = x * Math.sin(turn) + y * Math.cos(turn);
            const near = x * Math.cos(turn) - y * Math.sin(turn);
            return {
                x: width / 2 + radius * right,
                y: height / 2 - radius * (z * Math.cos(lean) - near * Math.sin(lean)),
                near: near * Math.cos(lean) + z * Math.sin(lean)
            };
        }

        function dot(ctx, p, size, color, filled) {
            ctx.beginPath();
            ctx.arc(p.x, p.y, size, 0, 2 * Math.PI);
            if (filled) {
                ctx.fillStyle = color;
                ctx.fill();
            } else {
                ctx.strokeStyle = color;
                ctx.lineWidth = 2;
                ctx.stroke();
            }
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.beginPath();
            ctx.arc(width / 2, height / 2, radius, 0, 2 * Math.PI);
            ctx.strokeStyle = Theme.borderColor;
            ctx.lineWidth = 1;
            ctx.stroke();

            const sides = [];
            for (let i = 0; i < 27; ++i) {
                if (i === 13)
                    continue;
                const p = project([i % 3 - 1, Math.floor(i / 3) % 3 - 1, Math.floor(i / 9) - 1]);
                p.seen = (root.directions >> i) & 1;
                sides.push(p);
            }
            sides.sort((a, b) => a.near - b.near);
            for (const p of sides) {
                ctx.globalAlpha = p.near > 0 ? 1 : 0.35;
                dot(ctx, p, p.near > 0 ? 9 : 6, p.seen ? Theme.primaryColor : Theme.borderColor, p.seen);
            }
            if (Math.hypot(root.up[0], root.up[1], root.up[2]) > 0) {
                const p = project(root.up);
                ctx.globalAlpha = p.near > 0 ? 1 : 0.5;
                dot(ctx, p, 14, Theme.textColor, false);
            }
            ctx.globalAlpha = 1;
        }
    }
}
