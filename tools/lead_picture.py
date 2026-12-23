#!/usr/bin/env python3
"""article/img/phone-same-moment.png: the middle of the phone screen at scene seconds 44 (day) and 28 (night), all five engines."""
import pathlib
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
COLS = [("Defold", "defold-shadows"), ("three.js", "threejs-webgl2-shadows"), ("Bevy", "bevy-gles-shadows"),
        ("Godot, OpenGL", "godot-gles-shadows"), ("Flutter", "flutter-vulkan-shadows")]
W, H, GAP, TOP, CROP = 420, 440, 8, 52, (450, 90, 1055, 720)
out = Image.new("RGB", (len(COLS) * (W + GAP) - GAP, TOP + 2 * H + GAP), "white")
font = ImageFont.truetype("/System/Library/Fonts/HelveticaNeue.ttc", 30)
draw = ImageDraw.Draw(out)
for i, (name, build) in enumerate(COLS):
    x = i * (W + GAP)
    draw.text((x + 4, 8), name, font=font, fill="#191919")
    for row, second in enumerate((44, 28)):
        shot = Image.open(ROOT / f"results/v2/shots/{build}_{second}.png").convert("RGB").crop(CROP)
        out.paste(shot.resize((W, H), Image.LANCZOS), (x, TOP + row * (H + GAP)))
out.save(ROOT / "article/img/phone-same-moment.png", optimize=True)
