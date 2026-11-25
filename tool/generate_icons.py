"""Generates SafeShare AI launcher icons for Android, iOS and web.

Run: python3 tool/generate_icons.py   (needs Pillow)
"""
import json
import os
from PIL import Image, ImageDraw, ImageFilter

S = 1024


def gradient(size, c1=(124, 77, 255), c2=(91, 47, 176)):
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * size)
            px[x, y] = tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
    return img


def shield(draw, cx, cy, w, h, fill):
    top = cy - h / 2
    pts = [
        (cx, top),
        (cx + w / 2, top + h * 0.16),
        (cx + w / 2, top + h * 0.48),
    ]
    # curved bottom via polygon approximation
    steps = 24
    for i in range(steps + 1):
        t = i / steps
        x = cx + w / 2 * (1 - t)
        y = top + h * (0.48 + 0.52 * (t ** 0.8))
        pts.append((x, y))
    for i in range(steps + 1):
        t = i / steps
        x = cx - w / 2 * t
        y = top + h * (1.0 - 0.52 * (t ** 1.25))
        pts.append((x, y))
    pts += [(cx - w / 2, top + h * 0.48), (cx - w / 2, top + h * 0.16)]
    draw.polygon(pts, fill=fill)


def master(full_bleed=True):
    base = gradient(S)
    d = ImageDraw.Draw(base)
    shield(d, S / 2, S / 2 + 10, S * 0.50, S * 0.58, (255, 255, 255))
    shield(d, S / 2, S / 2 + 18, S * 0.30, S * 0.36, (179, 157, 255))
    # check mark
    d.line([(S * 0.43, S * 0.53), (S * 0.49, S * 0.59), (S * 0.59, S * 0.46)], fill=(91, 47, 176), width=34, joint="curve")
    if full_bleed:
        return base
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.23), fill=255)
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
