// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import ca.qc.sat.qmlcomponents

// A canvas that draws 25 times per second at most, because the readings arrive
// much faster. Call refresh() when something has changed.
Canvas {
    id: root

    function refresh() {
        timer.changed = true;
    }

    Timer {
        id: timer
        property bool changed: true
        interval: 40
        repeat: true
        running: root.visible
        onTriggered: {
            if (changed) {
                changed = false;
                root.requestPaint();
            }
        }
    }

    Connections {
        target: Theme
        function onDarkChanged() { root.refresh(); }
    }
}
