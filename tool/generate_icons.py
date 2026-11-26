"""Generates ShareLess launcher icons for Android, iOS and web.

Run: python3 tool/generate_icons.py   (needs Pillow)
"""
import json
import os
from PIL import Image, ImageDraw

S = 1024


INK = (21, 21, 19)
PAPER = (246, 245, 241)
MARKER = (255, 216, 77)


def master(full_bleed=True):
    """Ink page with three lines: text, a highlighted line, short text."""
    base = Image.new("RGB", (S, S), INK)
    d = ImageDraw.Draw(base)
    x = S * 0.22
    h = S * 0.12
    r = int(h * 0.2)
    for top, width, color in ((0.25, 0.56, PAPER), (0.44, 0.56, MARKER), (0.63, 0.36, PAPER)):
        y = S * top
        d.rounded_rectangle([x, y, x + S * width, y + h], radius=r, fill=color)
    if full_bleed:
        return base
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(base, (0, 0), mask)
    return out


full = master(True)
rounded = master(False)
full.save("assets/icons/app_icon_1024.png")

# Android legacy launcher icons.
android = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
for k, px in android.items():
    rounded.resize((px, px), Image.LANCZOS).save(f"android/app/src/main/res/mipmap-{k}/ic_launcher.png")

# iOS (opaque, square; iOS applies its own mask).
ios_dir = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
contents = json.load(open(os.path.join(ios_dir, "Contents.json")))
for img in contents["images"]:
    name = img.get("filename")
    if not name:
        continue
    size = float(img["size"].split("x")[0]) * int(img["scale"].replace("x", ""))
    full.resize((int(round(size)), int(round(size))), Image.LANCZOS).save(os.path.join(ios_dir, name))

# Web.
rounded.resize((192, 192), Image.LANCZOS).save("web/icons/Icon-192.png")
rounded.resize((512, 512), Image.LANCZOS).save("web/icons/Icon-512.png")
full.resize((192, 192), Image.LANCZOS).save("web/icons/Icon-maskable-192.png")
full.resize((512, 512), Image.LANCZOS).save("web/icons/Icon-maskable-512.png")
rounded.resize((64, 64), Image.LANCZOS).save("web/favicon.png")
print("icons generated")
