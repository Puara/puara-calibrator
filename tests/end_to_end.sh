#!/bin/bash
# Tests the application in ossia score, with a fake instrument on a virtual serial
# port. It takes about one minute and a half.
#
#   tests/end_to_end.sh <path to ossia-score> [folder for the pictures]
#
# ossia score needs the object "IMU Calibration" of the Puara addon. The test uses
# its own settings and its own home folder. Set DISPLAY to a private display to
# keep the windows away.
set -u
here=$(cd "$(dirname "$0")" && pwd)
score=${1:?usage: end_to_end.sh <path to ossia-score> [folder for the pictures]}
work=$(mktemp -d)
pictures=${2:-$work}
mkdir -p "$pictures" "$work/home"

python3 "$here/fake_instrument.py" "$work/port" "$work/step" > "$work/instrument.log" &
instrument=$!
trap 'kill $instrument 2>/dev/null' EXIT
sleep 1

# shellcheck source=../environment
source "$here/../environment"
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DOCUMENTS_DIR=$work/home/Documents
export QML2_IMPORT_PATH=$here/../qml
export CALIBRATOR_PORT=$work/port CALIBRATOR_STEP=$work/step CALIBRATOR_PICTURES=$pictures
timeout 240 "$score" --no-restore --ui "$here/Drive.qml" > "$work/score.log" 2>&1
result=$?
grep -E "PASS|FAIL|RESULT" "$work/score.log" | sed 's/^.*\(PASS\|FAIL\|RESULT\)/\1/'
echo "logs in $work"
exit $result
