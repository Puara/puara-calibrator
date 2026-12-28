#!/bin/bash
# Tests the scripts of the application. They do not need ossia score.
cd "$(dirname "$0")" || exit 1
runner=$(command -v qmltestrunner6 || command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)
QT_QPA_PLATFORM=offscreen "$runner" -input tst_scripts.qml
