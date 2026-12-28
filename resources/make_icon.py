#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Draws the icon of the application in every format. Needs Pillow."""

import math
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
here = Path(__file__).parent

image = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw = ImageDraw.Draw(image)
draw.rounded_rectangle((32, 32, SIZE - 32, SIZE - 32), 200, fill="#1E2430")
centre, radius = SIZE / 2, 330
draw.ellipse([centre - radius, centre - radius, centre + radius, centre + radius], outline="#5B6577", width=10)

# The 26 sides of the sphere of the application, most of them filled.
sides = []
for i in range(27):
    if i == 13:
        continue
    v = (i % 3 - 1, i // 3 % 3 - 1, i // 9 - 1)
    x, y, z = (c / math.hypot(*v) for c in v)
    turn, lean = 0.45, 0.35
    right = x * math.sin(turn) + y * math.cos(turn)
    near = x * math.cos(turn) - y * math.sin(turn)
    up = z * math.cos(lean) - near * math.sin(lean)
    sides.append((near * math.cos(lean) + z * math.sin(lean), right, up, i not in (2, 5, 11)))
for depth, right, up, seen in sorted(sides):
    if depth < 0:
        continue
    x, y, r = centre + radius * right, centre - radius * up, 38 + 16 * depth
    box = (x - r, y - r, x + r, y + r)
    if seen:
        draw.ellipse(box, fill="#2EC4B6")
    else:
        draw.ellipse(box, outline="#2EC4B6", width=10)

small = image.resize((256, 256), Image.LANCZOS)
image.resize((512, 512), Image.LANCZOS).save(here / "icon.png")
image.save(here / "icon.icns")
small.save(here / "icon.ico", sizes=[(16, 16), (32, 32), (48, 48), (256, 256)])
small.save(here.parent / "qml/calibrator/resources/icon.png")
