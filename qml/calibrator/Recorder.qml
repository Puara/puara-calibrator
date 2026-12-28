// SPDX-License-Identifier: AGPL-3.0-or-later
import QtQuick
import QtCore
import "Scripts/Recording.js" as Recording

// Keeps the raw readings and the commands of a calibration, and writes them in a
// folder. The files are described in docs/recordings.md.
QtObject {
    id: root

    required property string appVersion

    property bool recording: false
    // Folder that holds one folder per recording.
    property string library: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
                                 .toString().replace(/^file:\/\/(\/[A-Za-z]:)?/, (all, drive) => drive ? drive.substring(1) : "")
                             + "/Puara Calibrator"
    // Folder of the last recording that was written.
    property string lastFolder: ""

    property var _messages: []
    property date _started
    property string _device: ""

    function begin(device) {
        _messages = [];
        _started = new Date();
        _device = device;
        recording = true;
    }

    function addReading(micros, sensors) {
        if (recording)
            _add(_device + "/imu/raw", [micros].concat(sensors), micros);
    }

    // `name` is a command of the calibration: start or confirm.
    function addCommand(name) {
        if (recording)
            _add(Recording.commandPrefix.substring(1) + name, [], null);
    }

    function discard() {
        recording = false;
        _messages = [];
    }

    // Writes the recording, with the calibration when there is one.
    function finish(rate, values, quality) {
        recording = false;
        if (_messages.length === 0)
            return;
        const id = Recording.sessionId(_started, _device);
        const folder = library + "/" + id;
        if (!Util.makeDir(folder + "/takes")) {
            console.warn("cannot create the folder", folder);
            return;
        }
        Util.writeFile(folder + "/meta.json",
                       Recording.metaFile(id, _started, _device, rate, appVersion, _messages));
        Util.writeFile(folder + "/events.jsonl", Recording.eventsFile(_messages));
        Util.writeFile(folder + "/takes/take_0001.jsonl", Recording.takeFile(_messages));
        Util.writeFile(folder + "/takes/take_0001.meta.json", Recording.takeMetaFile(_messages));
        if (values.length > 0)
            Util.writeFile(folder + "/calibration.json",
                           Recording.calibrationFile(_device, _started, values, quality));
        _messages = [];
        lastFolder = folder;
    }

    // The recordings of the library, the latest first.
    function list() {
        return Util.listDirectories(library).map(folder => {
            const name = folder.substring(folder.lastIndexOf("/") + 1);
            const file = folder + "/calibration.json";
            let calibration = null;
            try {
                if (Util.fileExists(file))
                    calibration = JSON.parse(_read(file));
            } catch (e) {
                console.warn("cannot read", file, e);
            }
            return {
                folder: folder,
                name: name,
                take: folder + "/takes/take_0001.jsonl",
                calibration: calibration
            };
        }).filter(r => Util.fileExists(r.take)).reverse();
    }

    // The steps of a file: a take of a recording, or a table (.csv).
    function open(path) {
        const text = _read(path);
        return /\.csv$/i.test(path) ? Recording.parseTable(text) : Recording.parseTake(text);
    }

    function _read(path) {
        return Score.readFile(path);
    }

    function _add(address, args, micros) {
        _messages.push({ t: Util.timestamp(), address: "/" + address, args: args, micros: micros });
    }
}
