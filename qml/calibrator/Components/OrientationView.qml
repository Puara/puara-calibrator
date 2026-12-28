// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import ca.qc.sat.qmlcomponents

// The instrument as a box, seen from behind and above. Its front carries a dot.
Item {
    id: root

    // w, x, y, z, from the axes of the instrument (X front, Y left, Z up) to those
    // of the room.
    property var orientation: [1, 0, 0, 0]
    // Heading that points away from the viewer, in radians.
    property real front: 0
    property bool active: false

    onOrientationChanged: canvas.refresh()
    onActiveChanged: canvas.refresh()

    // The front of the instrument points away from the viewer from now on.
    function faceForward() {
        const x = canvas.rotate([1, 0, 0]);
        front = Math.atan2(x[1], x[0]);
        canvas.refresh();
    }

    PacedCanvas {
        id: canvas
        anchors.fill: parent

        readonly property var size: [1.0, 0.45, 0.16] // half of its length, width, and height

        function rotate(v) {
            const w = root.orientation[0], x = root.orientation[1];
            const y = root.orientation[2], z = root.orientation[3];
            const tx = 2 * (y * v[2] - z * v[1]);
            const ty = 2 * (z * v[0] - x * v[2]);
            const tz = 2 * (x * v[1] - y * v[0]);
            return [v[0] + w * tx + y * tz - z * ty,
                    v[1] + w * ty + z * tx - x * tz,
                    v[2] + w * tz + x * ty - y * tx];
        }

        function project(v) {
            const r = rotate(v);
            const c = Math.cos(root.front), s = Math.sin(root.front);
            const ahead = c * r[0] + s * r[1], left = c * r[1] - s * r[0];
            const lean = 0.5;
            const depth = ahead * Math.cos(lean) - r[2] * Math.sin(lean);
            const scale = 0.32 * Math.min(width, height) * 4 / (4 + depth);
            return {
                x: width / 2 - scale * left,
                y: height / 2 - scale * (r[2] * Math.cos(lean) + ahead * Math.sin(lean)),
                depth: depth
            };
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.globalAlpha = root.active ? 1 : 0.3;
            // Each face is an axis and a side, with a brightness.
            const faces = [];
            for (let axis = 0; axis < 3; ++axis) {
                for (const side of [-1, 1]) {
                    const a = (axis + 1) % 3, b = (axis + 2) % 3;
                    const corners = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(c => {
                        const v = [0, 0, 0];
                        v[axis] = side * size[axis];
                        v[a] = c[0] * size[a];
                        v[b] = c[1] * size[b];
                        return project(v);
                    });
                    faces.push({
                        axis: axis,
                        side: side,
                        corners: corners,
                        depth: corners.reduce((sum, c) => sum + c.depth, 0)
                    });
                }
            }
            faces.sort((f, g) => g.depth - f.depth);
            for (const face of faces) {
                ctx.beginPath();
                face.corners.forEach((c, i) => i === 0 ? ctx.moveTo(c.x, c.y) : ctx.lineTo(c.x, c.y));
                ctx.closePath();
                const top = face.axis === 2 && face.side > 0;
                const front = face.axis === 0 && face.side > 0;
                ctx.fillStyle = front ? Theme.primaryColor
                              : top ? Theme.buttonBgHover : Theme.backgroundColorTertiary;
                ctx.fill();
                ctx.strokeStyle = Theme.textColorSecondary;
                ctx.lineWidth = 1;
                ctx.stroke();
                if (top) {
                    const p = project([0.75 * size[0], 0, size[2]]);
                    ctx.beginPath();
                    ctx.arc(p.x, p.y, 5, 0, 2 * Math.PI);
                    ctx.fillStyle = Theme.primaryColor;
                    ctx.fill();
                }
            }
        }
    }
}
