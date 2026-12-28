// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents
import calibrator

// The recordings of the library, and any other file.
Item {
    id: root

    required property Recorder recorder

    signal analyzed(string name, var steps)
    signal restored(string name, var values)

    function refresh() {
        list.model = recorder.list();
    }

    onVisibleChanged: if (visible) refresh()

    function analyze(name, path) {
        problem.text = "";
        try {
            root.analyzed(name, recorder.open(path));
        } catch (e) {
            problem.text = qsTr("%1 cannot be read: %2").arg(name).arg(e.message);
        }
    }

    FileDialog {
        id: fileDialog
        title: qsTr("Open a recording")
        nameFilters: [qsTr("Recordings (*.jsonl *.csv)")]
        onAccepted: {
            const path = Util.urlToLocalFile(selectedFile.toString());
            root.analyze(path.substring(path.lastIndexOf("/") + 1), path);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.padding
        spacing: Theme.spacing

        CustomLabel {
            text: qsTr("Recordings")
            font.pixelSize: Theme.fontSizeTitle
            font.bold: true
        }
        CustomLabel {
            text: qsTr("Each calibration keeps its raw readings in %1. Send the folder of a recording to someone, and they can analyze it here without the instrument.").arg(root.recorder.library)
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.textColorSecondary
        }
        RowLayout {
            ActionButton { text: qsTr("Open another file..."); onClicked: fileDialog.open() }
            ActionButton {
                text: qsTr("Show the folder")
                onClicked: Qt.openUrlExternally("file://" + (/^\//.test(root.recorder.library) ? "" : "/") + root.recorder.library)
            }
            CustomLabel {
                id: problem
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Theme.errorColor
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            ScrollBar.vertical: ScrollBar {}

            delegate: Rectangle {
                id: entry
                required property var modelData
                width: ListView.view.width - 12
                height: 56
                radius: Theme.borderRadius
                color: Theme.backgroundColorSecondary

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.spacing

                    ColumnLayout {
                        spacing: 0
                        CustomLabel { text: entry.modelData.name }
                        CustomLabel {
                            text: entry.modelData.calibration
                                  ? qsTr("calibrated, inclination %1 degrees").arg(entry.modelData.calibration.inclination.toFixed(1))
                                  : qsTr("no calibration")
                            color: Theme.textColorSecondary
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ActionButton {
                        text: qsTr("Analyze")
                        onClicked: root.analyze(entry.modelData.name, entry.modelData.take)
                    }
                    ActionButton {
                        text: qsTr("Use this calibration")
                        enabled: entry.modelData.calibration !== null
                        onClicked: root.restored(entry.modelData.name, entry.modelData.calibration.values)
                    }
                }
            }

            CustomLabel {
                anchors.centerIn: parent
                visible: list.count === 0
                text: qsTr("No recording yet")
                color: Theme.textColorSecondary
            }
        }
    }
}
