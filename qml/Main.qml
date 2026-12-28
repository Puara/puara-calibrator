// SPDX-License-Identifier: AGPL-3.0-or-later
import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ca.qc.sat.qmlcomponents
import calibrator

ApplicationWindow {
    id: window

    readonly property string version: "0.1.0"

    width: 1280
    height: 800
    minimumWidth: 1080
    minimumHeight: 700
    visible: true
    title: "Puara Calibrator"
    color: Theme.backgroundColor

    palette {
        text: Theme.textColor
        windowText: Theme.textColor
        buttonText: Theme.textColor
        placeholderText: Theme.textColorSecondary
        window: Theme.backgroundColor
        base: Theme.backgroundColorSecondary
        alternateBase: Theme.backgroundColorTertiary
        light: Theme.backgroundColorSecondary
        midlight: Theme.backgroundColorTertiary
        mid: Theme.borderColor
        dark: Theme.borderColor
        button: Theme.buttonBgInactive
        highlight: Theme.primaryColor
        highlightedText: Theme.textColorOnAccent
    }

    Settings {
        id: settings
        category: "PuaraCalibrator"
        property int source: 0
        property string port: ""
        property string host: ""
        property int networkPort: 8000
        property bool southern: false
    }

    Instrument {
        id: instrument
        onLog: line => logView.log(line)
        onNameChanged: if (name !== "") logView.log(qsTr("Connected to %1").arg(name))
        onFailed: reason => logView.log(reason)
    }

    Calibration {
        id: calibration
        southernHemisphere: settings.southern
    }

    Recorder {
        id: recorder
        appVersion: window.version
        onLastFolderChanged: logView.log(qsTr("Recording written in %1").arg(lastFolder))
    }

    Replay {
        id: replay
        calibration: calibration
    }

    AboutDialog {
        id: about
        parentWindow: window
        appName: "Puara Calibrator"
        appDetails: qsTr("This tool calibrates the motion sensors (IMU) of a digital musical instrument, records their readings, and saves the calibration on the instrument.")
        appWebsite: "https://github.com/Puara"
        logoPath: Qt.resolvedUrl("calibrator/resources/icon.png")
        partnerLogos: [{ source: Theme.satLogoSource, website: "https://www.sat.qc.ca" }]
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.preferredWidth: 120
            Layout.fillHeight: true
            color: Theme.sidebarBackgroundColor

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: Theme.padding
                spacing: Theme.spacing

                Image {
                    Layout.preferredWidth: 60
                    Layout.preferredHeight: 60
                    Layout.alignment: Qt.AlignHCenter
                    source: "calibrator/resources/icon.png"
                    fillMode: Image.PreserveAspectFit
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: about.open()
                    }
                }
                Repeater {
                    model: [qsTr("CALIBRATE"), qsTr("RECORDINGS"), qsTr("LOG")]
                    CustomButton {
                        required property string modelData
                        required property int index
                        text: modelData
                        Layout.fillWidth: true
                        isActive: views.currentIndex === index
                        onClicked: views.currentIndex = index
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        StackLayout {
            id: views
            Layout.fillWidth: true
            Layout.fillHeight: true

            CalibrateView {
                id: calibrateView
                instrument: instrument
                calibration: calibration
                recorder: recorder
                replay: replay
                settings: settings
            }
            RecordingsView {
                recorder: recorder
                onAnalyzed: (name, steps) => {
                    views.currentIndex = 0;
                    calibrateView.analyze(name, steps);
                }
                onRestored: (name, values) => {
                    views.currentIndex = 0;
                    calibrateView.restore(name, values);
                }
            }
            LogView { id: logView }
        }
    }

    onClosing: instrument.disconnect()
}
