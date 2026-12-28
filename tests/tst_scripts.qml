// SPDX-License-Identifier: AGPL-3.0-or-later
// Run with tests/run.sh
import QtQuick
import QtTest
import "../qml/calibrator/Scripts/Osc.js" as Osc
import "../qml/calibrator/Scripts/Quality.js" as Quality
import "../qml/calibrator/Scripts/Ranges.js" as Ranges
import "../qml/calibrator/Scripts/Recording.js" as Recording
import "../qml/calibrator/Scripts/Simulator.js" as Simulator

TestCase {
    name: "Scripts"

    function test_osc_keeps_a_message() {
        const bytes = Osc.encode("/Puara_001/imu/raw", "ifs", [-2147483648, 0.25, "é \"x\""]);
        compare(bytes.length % 4, 0);
        const message = Osc.decode(bytes);
        compare(message.address, "/Puara_001/imu/raw");
        compare(message.args, [-2147483648, 0.25, "é \"x\""]);
    }

    // The bytes that puara-module sends for a message without arguments, and the
    // example of the OSC specification.
    function test_osc_matches_the_specification() {
        compare(Osc.encode("/a", "", []), [47, 97, 0, 0, 44, 0, 0, 0]);
        compare(Osc.encode("/oscillator/4/frequency", "f", [440]),
                [0x2f, 0x6f, 0x73, 0x63, 0x69, 0x6c, 0x6c, 0x61, 0x74, 0x6f, 0x72, 0x2f, 0x34, 0x2f,
                 0x66, 0x72, 0x65, 0x71, 0x75, 0x65, 0x6e, 0x63, 0x79, 0x00, 0x2c, 0x66, 0x00, 0x00,
                 0x43, 0xdc, 0x00, 0x00]);
    }

    function test_osc_refuses_other_bytes() {
        for (const bytes of [[], [47], [47, 97, 98, 99], Osc.toBytes("ESP-ROM:"),
                             Osc.toBytes("/ab\0,f\0\0"), Osc.toBytes("/ab\0,z\0\0")])
            compare(Osc.decode(bytes), null);
        // A tag without its value.
        compare(Osc.decode([47, 97, 0, 0, 44, 105, 0, 0]), null);
    }

    function decodeAll(chunks) {
        const messages = [], lines = [];
        const decoder = new Osc.Decoder((address, args) => messages.push([address].concat(args)),
                                        line => lines.push(line));
        chunks.forEach(chunk => decoder.receive(chunk));
        return { messages: messages, lines: lines };
    }

    function test_decoder_separates_frames_and_text() {
        // The number holds the bytes of END, ESC, a new line, and "/".
        const special = new DataView(new ArrayBuffer(4));
        [0xC0, 0xDB, 0x0A, 0x2F].forEach((b, i) => special.setUint8(i, b));
        const value = special.getInt32(0);
        const stream = Osc.toBytes("I (123) wifi: started\r\n")
            .concat(Osc.frame(Osc.encode("/a/b", "i", [value])), Osc.toBytes("no end of line"),
                    Osc.frame(Osc.encode("/c", "", [])), Osc.frame(Osc.encode("/d", "s", ["x"])),
                    Osc.toBytes("last\n"));
        const all = decodeAll([stream]);
        compare(all.messages, [["/a/b", value], ["/c"], ["/d", "x"]]);
        compare(all.lines, ["I (123) wifi: started", "no end of line", "last"]);
        // One byte at a time gives the same result.
        compare(decodeAll(stream.map(b => [b])), all);
    }

    function test_decoder_starts_in_the_middle_of_a_frame() {
        const frame = Osc.frame(Osc.encode("/imu", "f", [1.5]));
        for (let cut = 1; cut < frame.length; ++cut) {
            const all = decodeAll([frame.slice(cut), frame, frame]);
            compare(all.messages.slice(-2), [["/imu", 1.5], ["/imu", 1.5]], "cut at " + cut);
        }
    }

    function test_decoder_gives_up_on_an_endless_message() {
        const all = decodeAll([[0x2F].concat(new Array(9000).fill(65)), [Osc.END],
                               Osc.frame(Osc.encode("/a", "", []))]);
        compare(all.messages, [["/a"]]);
    }

    function test_time_wraps_after_71_minutes() {
        compare(Recording.secondsBetween(1000, 11000), 0.01);
        compare(Recording.secondsBetween(2147483647, -2147483648), 1e-6);
        compare(Recording.secondsBetween(-5000, 5000), 0.01);
    }

    function test_a_take_comes_back() {
        const messages = [
            { t: 10.0, address: "/calibrator/start", args: [], micros: null },
            { t: 10.1, address: "/x/imu/raw", args: [2000000, 1, 2, 3, 4, 5, 6, 7, 8, 9], micros: 2000000 },
            { t: 10.2, address: "/x/imu/raw", args: [2010000, 9, 8, 7, 6, 5, 4, 3, 2, 1], micros: 2010000 },
            { t: 10.3, address: "/calibrator/confirm", args: [], micros: null }
        ];
        const text = Recording.takeFile(messages);
        compare(JSON.parse(text.split("\n")[1]),
                { t: 10.1, q: 1, a: "/x/imu/raw", v: [2000000, 1, 2, 3, 4, 5, 6, 7, 8, 9], dt: 2000000 });
        const steps = Recording.parseTake(text);
        compare(steps.length, 4);
        compare(steps[0], { command: "start" });
        compare(steps[1].seconds, 0);
        fuzzyCompare(steps[2].seconds, 0.01, 1e-9);
        compare(steps[2].sensors, [9, 8, 7, 6, 5, 4, 3, 2, 1]);
        compare(steps[3], { command: "confirm" });
        // A recording that stopped in the middle of its last line.
        compare(Recording.parseTake(text.slice(0, -30)).length, 3);
    }

    function test_a_table_can_miss_a_sensor() {
        const steps = Recording.parseTable(
            "timestamp,accl_x,accl_y,accl_z,mag_x,mag_y,mag_z\r\n0,1,2,3,7,8,9\r\n\r\n99,1,2,4,7,8,8\r\n");
        compare(steps.length, 2);
        compare(steps[0].sensors, [1, 2, 3, 0, 0, 0, 7, 8, 9]);
        fuzzyCompare(steps[1].seconds, 0.099, 1e-9);
    }

    function test_a_wrong_file_is_refused() {
        for (const read of [() => Recording.parseTake("{\"a\":\"/x\",\"v\":[]}\n"),
                            () => Recording.parseTake("not json\n{}\n"),
                            () => Recording.parseTable("a,b\n1,2\n")]) {
            let refused = false;
            try { read(); } catch (e) { refused = e.message !== ""; }
            verify(refused);
        }
    }

    function test_a_session_name_has_no_special_character() {
        compare(Recording.sessionId(new Date(2026, 11, 7, 9, 5, 3), "T-Stick 5/2"),
                "20261207-090503_calibration_T-Stick-5-2");
    }

    function test_ranges_find_a_sensor_at_its_limit() {
        const clipped = new Ranges.Sensors(), free = new Ranges.Sensors(), rest = new Ranges.Sensors();
        for (let i = 0; i < 400; ++i) {
            const swing = 30 * Math.sin(0.1 * i) * Math.sin(0.013 * i);
            const cut = Math.max(-19.6, Math.min(19.6, swing));
            clipped.add([cut, 1, 9.8, 0, 0, 0, 0, 0, 0]);
            free.add([swing, 1, 9.8, 0, 0, 0, 0, 0, 0]);
            rest.add([0.01 * (i % 2), 0, 9.8, 0.1, 0, 0, 20, 0, -40]);
        }
        fuzzyCompare(clipped.limit(0), 19.6, 1e-6);
        compare(free.limit(0), 0);
        [0, 1, 2].forEach(sensor => compare(rest.limit(sensor), 0));
    }

    function test_quality_in_words() {
        const good = Quality.describe([0.01, 0.001, 0.02, 0.002, 0.01, 0.001, 0.1, 0.02, 70]);
        compare(good.map(p => p.grade), ["good", "good", "good", "good"]);
        const poor = Quality.describe([0.06, 0.001, 0.02, 0.008, 0.01, 0.001, 0.1, 0.02, 70]);
        compare(poor.map(p => p.grade), ["bad", "fair", "good", "good"]);
        compare(poor[0].detail, "Turn more slowly.");
        verify(poor[1].detail.includes("more sides"));
    }

    function test_simulator_measures_gravity() {
        const instrument = new Simulator.Instrument();
        for (let i = 0; i < 100; ++i) {
            const r = instrument.read("turning", 0.01);
            compare(r.length, 9);
            fuzzyCompare(Math.hypot(r[0], r[1], r[2]), 9.81, 1.2);
        }
    }
}
