# The intro's review sheet: every chapter screenshot (docs/media/intro/*.png, from --intro-demo --intro-shots) tiled with
# its name, in story order, into docs/media/intro/contact_sheet.jpg.  python tools/intro/contact_sheet.py
import os
from PIL import Image, ImageDraw, ImageFont

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
D = "docs/media/intro"
ORDER = ["wake", "breakfast", "bus_bus_stop", "bus_bus_town", "bus_bus_convoy", "bus_bus_gate", "arrival", "papers", "arrival_cadets",
         "tour_lobby", "tour_hangar", "tour_room", "class", "evening", "evening_bed", "briefing", "ex_bout_1", "ex_bout_2", "ex_bout_3"]
names = [n for n in ORDER if os.path.exists(f"{D}/{n}.png")]
W, H, C = 480, 270, 3
rows = (len(names) + C - 1) // C
sheet = Image.new("RGB", (W * C, (H + 24) * rows), (12, 12, 16))
dr = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("arial.ttf", 16)
except OSError:
    font = ImageFont.load_default()
for i, n in enumerate(names):
    im = Image.open(f"{D}/{n}.png").convert("RGB")
    im.thumbnail((W, H))
    x, y = (i % C) * W, (i // C) * (H + 24)
    sheet.paste(im, (x + (W - im.width) // 2, y))
    dr.text((x + 6, y + H + 3), f"{i + 1}. {n.replace('bus_bus_', 'bus: ').replace('_', ' ')}", fill=(230, 210, 150), font=font)
sheet.save(f"{D}/contact_sheet.jpg", quality=88)
print(len(names), "shots ->", f"{D}/contact_sheet.jpg")
