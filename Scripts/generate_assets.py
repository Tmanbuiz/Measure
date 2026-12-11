#!/usr/bin/env python3
"""Draw the app icon (a mint tape-measure ruler with a measured line) and the accent colour."""
import json
import math
import pathlib

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
assets = ROOT / "Sources/App/Assets.xcassets"
icon_dir = assets / "AppIcon.appiconset"
accent_dir = assets / "AccentColor.colorset"
for directory in [assets, icon_dir, accent_dir]:
    directory.mkdir(parents=True, exist_ok=True)

SIZE = 1024
MINT = (104, 239, 199)
DEEP = (9, 30, 38)

icon = Image.new("RGB", (SIZE, SIZE))
draw = ImageDraw.Draw(icon)
for y in range(SIZE):
    f = y / (SIZE - 1)
    draw.line((0, y, SIZE, y), fill=(int(10 + f * 10), int(38 + f * 30), int(48 + f * 24)))

# The ruler, drawn flat on its own layer and then turned.
ruler = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
r = ImageDraw.Draw(ruler)
left, top, right, bottom = 120, 452, 904, 652
r.rounded_rectangle((left, top, right, bottom), radius=40, fill=MINT + (255,))
for index in range(1, 24):
    x = left + index * (right - left) / 24
    tall = index % 4 == 0
    r.line((x, top + 6, x, top + (92 if tall else 54)), fill=DEEP + (255,), width=10 if tall else 7)
ruler = ruler.rotate(30, resample=Image.BICUBIC, center=(SIZE / 2, SIZE / 2))
# Nudge the ruler down so the ruler and the line above it sit in the middle together.
SHIFT = (20, 36)
shadow = ruler.split()[3].filter(ImageFilter.GaussianBlur(18))
icon.paste((4, 14, 18), (SHIFT[0], SHIFT[1] + 22), shadow.point(lambda a: int(a * 0.55)))
icon.paste(ruler, SHIFT, ruler)

# The measured line above the ruler, with its two end points.
angle = math.radians(-30)
def along(t, offset):
    cx, cy = SIZE / 2 + SHIFT[0], SIZE / 2 + SHIFT[1]
    dx, dy = math.cos(angle), math.sin(angle)
    nx, ny = dy, -dx  # left of the direction, which is "above" the ruler here
    return (cx + dx * t + nx * offset, cy + dy * t + ny * offset)

a = along(-330, 205)
b = along(330, 205)
draw.line((a, b), fill=(255, 255, 255), width=14)
for point in (a, b):
    x, y = point
    draw.ellipse((x - 34, y - 34, x + 34, y + 34), fill=(255, 255, 255))
    draw.ellipse((x - 16, y - 16, x + 16, y + 16), fill=(255, 214, 10))

icon.save(icon_dir / "AppIcon.png")
metadata = {"info": {"author": "xcode", "version": 1}}
(assets / "Contents.json").write_text(json.dumps(metadata, indent=2) + "\n")
(icon_dir / "Contents.json").write_text(json.dumps({"images": [
    {"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}], **metadata}, indent=2) + "\n")
(accent_dir / "Contents.json").write_text(json.dumps({"colors": [{"idiom": "universal", "color": {
    "color-space": "srgb", "components": {"red": "0.251", "green": "0.780", "blue": "0.643", "alpha": "1.000"}}}],
    **metadata}, indent=2) + "\n")
print("Generated app icon and accent colour")
