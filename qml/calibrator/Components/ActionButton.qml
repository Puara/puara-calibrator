// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic
import ca.qc.sat.qmlcomponents

// A button. `highlighted` marks the action that the performer needs next.
Button {
    id: control

    implicitHeight: Theme.buttonHeight
    leftPadding: Theme.padding
    rightPadding: Theme.padding
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeBody
    opacity: enabled ? 1 : 0.4

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.highlighted ? Theme.textColorOnAccent : Theme.textColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: Theme.borderRadius
        color: control.highlighted ? Theme.primaryColor
             : control.hovered ? Theme.buttonBgHover : Theme.buttonBgInactive
        border.color: control.visualFocus ? Theme.textColor : Theme.borderColor
    }
}
