// SPDX-License-Identifier: AGPL-3.0-or-later
// OSC messages in SLIP frames, as puara-module sends them on a serial port.
.pragma library

var END = 0xC0;
var ESC = 0xDB;
var ESC_END = 0xDC;
var ESC_ESC = 0xDD;
var longest = 8192;

function toBytes(text) {
    var utf8 = unescape(encodeURIComponent(text));
    var bytes = [];
    for (var i = 0; i < utf8.length; ++i)
        bytes.push(utf8.charCodeAt(i));
    return bytes;
}

function toText(bytes) {
    var text = "";
    for (var i = 0; i < bytes.length; ++i)
        text += String.fromCharCode(bytes[i]);
    try {
        return decodeURIComponent(escape(text));
    } catch (e) {
        return text; // not UTF-8
    }
}

function paddedText(text) {
    var bytes = toBytes(text);
    do {
        bytes.push(0);
    } while (bytes.length % 4 !== 0);
    return bytes;
}

// The bytes of a message. `tags` holds one letter per argument: i (integer),
// f (float), or s (text).
function encode(address, tags, args) {
    var bytes = paddedText(address).concat(paddedText("," + tags));
    var number = new DataView(new ArrayBuffer(4));
    for (var i = 0; i < tags.length; ++i) {
        if (tags[i] === "s") {
            bytes = bytes.concat(paddedText(String(args[i])));
            continue;
        }
        if (tags[i] === "i")
            number.setInt32(0, args[i]);
        else
            number.setFloat32(0, args[i]);
        for (var j = 0; j < 4; ++j)
            bytes.push(number.getUint8(j));
    }
    return bytes;
}

// Returns { address, args }, or null when the bytes are not an OSC message.
function decode(bytes) {
    var length = bytes.length;
    if (length < 4 || length % 4 !== 0 || bytes[0] !== 0x2F)
        return null;

    var view = new DataView(new Uint8Array(bytes).buffer);
    var at = 0;
    function readText() {
        var end = at;
        while (end < length && bytes[end] !== 0)
            ++end;
        if (end === length)
            return null;
        var text = toText(bytes.slice(at, end));
        at = end + 4 - end % 4;
        return text;
    }

    var address = readText();
    if (address === null)
        return null;
    if (at >= length)
        return { address: address, args: [] };
    var tags = readText();
    if (tags === null || tags[0] !== ",")
        return null;

    var sizes = { i: 4, f: 4, d: 8, T: 0, F: 0 };
    var args = [];
    for (var i = 1; i < tags.length; ++i) {
        var tag = tags[i];
        if (tag === "s") {
            var text = readText();
            if (text === null)
                return null;
            args.push(text);
            continue;
        }
        if (!(tag in sizes) || at + sizes[tag] > length)
            return null;
        if (tag === "i")
            args.push(view.getInt32(at));
        else if (tag === "f")
            args.push(view.getFloat32(at));
        else if (tag === "d")
            args.push(view.getFloat64(at));
        else
            args.push(tag === "T");
        at += sizes[tag];
    }
    return { address: address, args: args };
}

function frame(bytes) {
    var framed = [END];
    for (var i = 0; i < bytes.length; ++i) {
        if (bytes[i] === END)
            framed.push(ESC, ESC_END);
        else if (bytes[i] === ESC)
            framed.push(ESC, ESC_ESC);
        else
            framed.push(bytes[i]);
    }
    framed.push(END);
    return framed;
}

// Reads what comes from the serial port, where the text that the firmware prints
// is mixed with the frames. Every END byte separates two pieces, so the decoder
// finds the frames again when it starts in the middle of one.
function Decoder(onMessage, onLine) {
    var piece = [];
    var escaped = false;

    function flush() {
        var message = decode(piece);
        if (message) {
            onMessage(message.address, message.args);
        } else {
            var lines = toText(piece).split(/[\r\n]+/);
            for (var i = 0; i < lines.length; ++i)
                if (lines[i].trim().length > 0)
                    onLine(lines[i]);
        }
        piece = [];
        escaped = false;
    }

    this.receive = function (bytes) {
        for (var i = 0; i < bytes.length; ++i) {
            var b = bytes[i];
            if (b === END) {
                if (piece.length > 0)
                    flush();
            } else if (escaped) {
                piece.push(b === ESC_END ? END : b === ESC_ESC ? ESC : b);
                escaped = false;
            } else if (b === ESC) {
                escaped = true;
            } else {
                piece.push(b);
                // A message starts with "/", and can hold the byte of a new line.
                if ((b === 0x0A && piece[0] !== 0x2F) || piece.length > longest)
                    flush();
            }
        }
    };
}
