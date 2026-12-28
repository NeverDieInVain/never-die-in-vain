"""Fit the GPT title art (the old key art with the real F-4J painted in, the Developer 2026-12-09) to its uses:
the game menu (assets/ui/title_bg.png, 1672x941), the Shorts end card (deliverables/youtube/shared/title_art_vertical.png,
1080x1920) and the YouTube channel banner (deliverables/youtube/shared/yt_banner.png, 2560x1440: title + faces inside the
1546x423 middle strip). GPT renders 1536x1024 / 1024x1536, so each is cropped to its shape, then scaled."""
import os
from PIL import Image
P = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
A = os.path.join(P, "art-inbox")
S = os.path.join(P, "deliverables", "youtube", "shared")
jobs = [
    ("title-key-art-real-f4-20261209232000.png", (0, 70, 1536, 934), (1672, 941), os.path.join(P, "assets", "ui", "title_bg.png")),
    ("title-key-art-real-f4-20261209232000.png", (0, 70, 1536, 934), (1920, 1080), os.path.join(S, "title_real", "title_screen_1920x1080.png")),
    ("title-key-art-real-f4-vertical-20261209232711.png", (72, 0, 936, 1536), (1080, 1920), os.path.join(S, "title_art_vertical.png")),
]
for src, box, size, out in jobs:
    Image.open(os.path.join(A, src)).convert("RGB").crop(box).resize(size, Image.LANCZOS).save(out, optimize=True)
    print("saved", out)


# The banner: the title (y ~368) to the frog's chin (y ~708) must fit the 423 px middle strip, so the picture is scaled
# smaller than the 2560x1440 canvas; round it, the same picture scaled to cover, blurred and darkened, the edges feathered.
from PIL import ImageFilter, ImageEnhance
b = Image.open(os.path.join(A, "title-key-art-real-f4-banner-20261209232930.png")).convert("RGB")
k = 423 / (708 - 368)
fg = b.resize((int(b.width * k), int(b.height * k)), Image.LANCZOS)
cover = b.resize((2560, int(b.height * 2560 / b.width)), Image.LANCZOS)
cover = cover.crop((0, (cover.height - 1440) // 2, 2560, (cover.height - 1440) // 2 + 1440)).filter(ImageFilter.GaussianBlur(28))
out = ImageEnhance.Brightness(cover).enhance(0.6)
x0 = (2560 - fg.width) // 2
y0 = int(720 - (368 + 708) / 2 * k)
feather = 90
m = Image.new("L", fg.size, 0)
from PIL import ImageDraw
ImageDraw.Draw(m).rectangle((feather, feather, fg.width - feather, fg.height - feather), fill=255)
m = m.filter(ImageFilter.GaussianBlur(feather / 2))
out.paste(fg, (x0, y0), m)
out.save(os.path.join(S, "yt_banner.png"), optimize=True)
print("saved banner", round(k, 3), x0, y0)
