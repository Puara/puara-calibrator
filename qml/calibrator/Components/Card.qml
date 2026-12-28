// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents

// A titled group of controls.
Rectangle {
    id: root

    property alias title: title.text
    default property alias content: column.data

    color: Theme.backgroundColorSecondary
    radius: Theme.borderRadius
    implicitHeight: column.implicitHeight + 2 * Theme.padding
    implicitWidth: column.implicitWidth + 2 * Theme.padding

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Theme.padding
        spacing: Theme.spacing

        CustomLabel {
            id: title
            font.bold: true
            font.pixelSize: Theme.fontSizeSubtitle
            visible: text !== ""
        }
    }
}
