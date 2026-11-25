"""Generates the synthetic invoice used by "Try a sample".

All names, numbers and addresses are fictitious test fixtures.
Run: python3 tool/generate_sample_image.py
"""
from PIL import Image, ImageDraw, ImageFont

W, H = 1240, 1640
img = Image.new("RGB", (W, H), "white")
d = ImageDraw.Draw(img)
F = "assets/fonts/Inter-%s.ttf"
reg = ImageFont.truetype(F % "Regular", 30)
med = ImageFont.truetype(F % "Medium", 30)
bold = ImageFont.truetype(F % "Bold", 34)
big = ImageFont.truetype(F % "ExtraBold", 56)
small = ImageFont.truetype(F % "Regular", 26)
purple = (103, 58, 183)
navy = (48, 32, 80)
grey = (90, 90, 110)

# Header band
d.rectangle([0, 0, W, 16], fill=purple)
d.polygon([(80, 170), (120, 110), (150, 150), (175, 120), (215, 170)], fill=purple)
d.text((235, 118), "RoadGear Motors", font=bold, fill=navy)
d.text((235, 162), "12 Service Lane, Pune 411001", font=small, fill=grey)
d.text((W - 80, 110), "INVOICE", font=big, fill=navy, anchor="ra")
d.text((W - 80, 185), "Invoice No: INV-2026-0342", font=reg, fill=grey, anchor="ra")

y = 300
d.text((80, y), "Bill To:", font=bold, fill=navy)
d.text((W - 80, y), "Date: 25 Nov 2026", font=reg, fill=navy, anchor="ra")
d.text((W - 80, y + 50), "Due: 02 Dec 2026", font=reg, fill=navy, anchor="ra")
lines = [
    "Rahul Sharma",
    "rahul.sharma@example.com",
    "Mobile: +91 98765 43210",
    "Bengaluru, Karnataka - 560076",
    "PAN: ABCPS1234K",
]
for i, t in enumerate(lines):
    d.text((80, y + 60 + i * 52), t, font=reg, fill=navy)

y = 700
d.rounded_rectangle([60, y, W - 60, y + 64], radius=10, fill=(237, 231, 252))
d.text((90, y + 16), "Description", font=med, fill=navy)
d.text((800, y + 16), "Qty", font=med, fill=navy)
d.text((W - 90, y + 16), "Amount", font=med, fill=navy, anchor="ra")
rows = [("Motorcycle Service", "1", "Rs 8,500"), ("Oil & Filter", "1", "Rs 2,000"), ("Consumables", "1", "Rs 2,000")]
for i, (a, q, amt) in enumerate(rows):
    yy = y + 90 + i * 62
    d.text((90, yy), a, font=reg, fill=navy)
    d.text((812, yy), q, font=reg, fill=navy)
    d.text((W - 90, yy), amt, font=reg, fill=navy, anchor="ra")
    d.line([80, yy + 50, W - 80, yy + 50], fill=(225, 220, 240), width=2)

yy = y + 300
d.rounded_rectangle([700, yy, W - 60, yy + 76], radius=12, fill=(237, 231, 252))
d.text((730, yy + 20), "Total", font=bold, fill=navy)
d.text((W - 90, yy + 20), "Rs 12,500", font=bold, fill=purple, anchor="ra")

y = 1160
d.text((80, y), "Payment details", font=bold, fill=navy)
pay = [
    "Pay via UPI: rahul.sharma@okaxis",
    "A/c No: 50100123456789   IFSC: HDFC0001234",
    "Please pay the total by 02 Dec 2026.",
]
for i, t in enumerate(pay):
    d.text((80, y + 60 + i * 52), t, font=reg, fill=navy)

d.text((W // 2, H - 90), "SYNTHETIC SAMPLE - NOT A REAL DOCUMENT", font=small, fill=(160, 160, 175), anchor="ma")
img.save("assets/samples/sample_invoice.png", optimize=True)
print("wrote assets/samples/sample_invoice.png", img.size)
