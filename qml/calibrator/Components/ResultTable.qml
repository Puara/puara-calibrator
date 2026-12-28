// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents
import "../Scripts/Quality.js" as Quality

// What the numbers of a calibration mean.
ColumnLayout {
    id: root

    property var quality: [0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool showNumbers: false

    readonly property var words: ({
        good: qsTr("good"), fair: qsTr("fair"), bad: qsTr("not good enough")
    })
    spacing: 6

    Repeater {
        model: Quality.describe(root.quality)

        ColumnLayout {
            id: part
            required property var modelData
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                CustomLabel { text: part.modelData.name; Layout.fillWidth: true }
                CustomLabel {
                    text: root.words[part.modelData.grade]
                    font.bold: true
                    color: part.modelData.grade === "good" ? Theme.primaryColor
                         : part.modelData.grade === "fair" ? Theme.textColor : Theme.errorColor
                }
            }
            CustomLabel {
                visible: root.showNumbers
                text: qsTr("error %1, uncertainty %2").arg(part.modelData.error.toFixed(3)).arg(part.modelData.uncertainty.toFixed(4))
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.textColorSecondary
            }
            CustomLabel {
                visible: text !== ""
                text: part.modelData.detail
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.textColorSecondary
            }
        }
    }

    RowLayout {
        visible: root.quality[8] !== 0
        CustomLabel { text: qsTr("Inclination of the field"); Layout.fillWidth: true }
        CustomLabel { text: qsTr("%1 degrees").arg(root.quality[8].toFixed(1)); font.bold: true }
    }
    CustomLabel {
        visible: root.quality[8] !== 0
        text: qsTr("Compare it with the value of your city (about 70 in Montreal). A difference of more than 5 degrees means that metal is near.")
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.textColorSecondary
    }
}
