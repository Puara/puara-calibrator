#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""An instrument on a virtual serial port, to test the application without hardware.

It answers like puara-module 2.1.0 with the firmware of this repository, debug text
included. Its chip has left-handed axes for the accelerometer and the gyroscope, and it
is mounted at an angle.

    fake_instrument.py <link to the port> <file with the step of the performer>

The second file holds turning, level, front, or anything else for a free movement.
Works on Linux and macOS.
"""

import math
import os
import pty
import random
import select
import struct
import sys
import time
import tty

NAME = "Puara_007"
END, ESC, ESC_END, ESC_ESC = 0xC0, 0xDB, 0xDC, 0xDD
RATE = 100


def text(value):
    data = value.encode()
    return data + b"\0" * (4 - len(data) % 4)


def encode(address, *arguments):
    tags, data = ",", b""
    for a in arguments:
        if isinstance(a, str):
            tags, data = tags + "s", data + text(a)
        elif isinstance(a, int):
            tags, data = tags + "i", data + struct.pack(">i", a)
        else:
            tags, data = tags + "f", data + struct.pack(">f", a)
    return text(address) + text(tags) + data


def decode(packet):
    def read_text(at):
        end = packet.index(0, at)
        return packet[at:end].decode(), end + 4 - end % 4

    address, at = read_text(0)
    tags, at = read_text(at)
    arguments = []
    for tag in tags[1:]:
        if tag == "s":
            value, at = read_text(at)
        else:
            value, at = struct.unpack_from(">" + tag, packet, at)[0], at + 4
        arguments.append(value)
    return address, arguments


def frame(packet):
    escaped = packet.replace(b"\xdb", b"\xdb\xdd").replace(b"\xc0", b"\xdb\xdc")
    return b"\xc0" + escaped + b"\xc0"


def multiply(a, b):
    return (
        a[0] * b[0] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
        a[0] * b[1] + a[1] * b[0] + a[2] * b[3] - a[3] * b[2],
        a[0] * b[2] - a[1] * b[3] + a[2] * b[0] + a[3] * b[1],
        a[0] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[0],
    )


def conjugate(q):
    return (q[0], -q[1], -q[2], -q[3])


def rotate(q, v):
    return multiply(multiply(q, (0, *v)), conjugate(q))[1:]


def turn(axis, radians):
    s = math.sin(radians / 2) / (math.hypot(*axis) or 1)
    return (math.cos(radians / 2), *(s * a for a in axis))


class Imu:
    """The performer turns the instrument, and the chip reads it with errors."""

    mount = multiply(turn((0, 0, 1), 2.0), turn((1, 0, 0), 0.7))

    def __init__(self):
        self.pose = (1, 0, 0, 0)
        self.heading = 0.0

    def read(self, step, t, seconds):
        rate = (0, 0, 0)
        if step == "turning":
            rate = (math.sin(0.9 * t), math.cos(0.7 * t), math.sin(0.4 * t + 1))
            self.pose = multiply(self.pose, turn(rate, math.hypot(*rate) * seconds))
        elif step == "front":
            self.pose = turn((0, 1, 0), -0.5)
        elif step == "left":
            # Level, it turns to the left by 90 degrees.
            speed = 0.8 if self.heading < math.pi / 2 else 0.0
            self.heading += speed * seconds
            rate = (0, 0, speed)
            self.pose = turn((0, 0, 1), self.heading)
        else:
            self.pose = (1, 0, 0, 0)
        chip = conjugate(multiply(self.pose, self.mount))
        a = rotate(chip, (0, 0, 1))
        m = rotate(chip, (17.1, 0, -47.0))
        g = rotate(conjugate(self.mount), rate)
        r = random.gauss
        return (
            9.81 * (-1.01 * a[0] + 0.04) + r(0, 0.03),
            9.81 * (0.98 * a[1] - 0.03) + r(0, 0.03),
            9.81 * (1.02 * a[2] + 0.05) + r(0, 0.03),
            -58.4 * g[0] + 1.5 + r(0, 0.05),
            55.6 * g[1] - 2.0 + r(0, 0.05),
            57.9 * g[2] + 0.7 + r(0, 0.05),
            1.15 * m[0] + 0.08 * m[1] - 0.05 * m[2] + 65 + r(0, 0.3),
            0.08 * m[0] + 0.90 * m[1] + 0.10 * m[2] - 35 + r(0, 0.3),
            -0.05 * m[0] + 0.10 * m[1] + 1.02 * m[2] + 30 + r(0, 0.3),
        )


def main(link, step_file):
    master, slave = pty.openpty()
    tty.setraw(slave)
    if os.path.islink(link):
        os.unlink(link)
    os.symlink(os.ttyname(slave), link)

    settings = {"imu_stream": 0.0, "imu_calibration": ""}
    imu, buffer = Imu(), b""
    start = next_reading = time.monotonic()
    # Close to the largest number, so the time starts again from the smallest one.
    first_micros = 0x7FFFFFFF - 20_000_000

    def send(data):
        os.write(master, data)

    def reply(address, *arguments):
        send(frame(encode(f"/{NAME}/{address}", *arguments)))

    send(b"ESP-ROM:esp32-20200220\r\nI (312) PUARA: started\r\n")
    while True:
        ready, _, _ = select.select([master], [], [], max(0, next_reading - time.monotonic()))
        if ready:
            buffer += os.read(master, 4096)
            *pieces, buffer = buffer.split(b"\xc0")
            for piece in pieces:
                if not piece:
                    continue
                packet = piece.replace(b"\xdb\xdc", b"\xc0").replace(b"\xdb\xdd", b"\xdb")
                address, arguments = decode(packet)
                _, name, command = address.split("/", 2)
                if name not in (NAME, "*"):
                    continue
                print("received", address, str(arguments)[:60], flush=True)
                setting = command.removeprefix("settings/")
                if command == "ping":
                    reply("ping", NAME)
                elif command == "writesettings":
                    reply("writesettings")
                    send(b"I (999) PUARA: saved\r\n")
                    print("SAVED", settings["imu_calibration"], flush=True)
                elif setting in settings:
                    if arguments:
                        settings[setting] = arguments[0]
                    reply(command, settings[setting])
                else:
                    reply("error", address, "unknown command")
        now = time.monotonic()
        if now >= next_reading:
            next_reading += 1 / RATE
            if settings["imu_stream"] > 0:
                try:
                    with open(step_file) as f:
                        step = f.read().strip()
                except OSError:
                    step = ""
                micros = first_micros + round((now - start) * 1e6)
                micros = (micros + 0x80000000) % 0x100000000 - 0x80000000
                reply("imu/raw", micros, *(float(v) for v in imu.read(step, now - start, 1 / RATE)))


if __name__ == "__main__":
    main(*sys.argv[1:])
