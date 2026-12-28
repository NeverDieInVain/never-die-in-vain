"""The refined base's fabric tiles (the Developer 2026-10-29: "apply suitable textures"): 16 x 16 greyscale, 128 =
no change (shaders/suit_gloss.gdshader multiplies the cloth's colour by value * 2, scaled by its strength).
  cloth_denim.png  a 3/1 twill: diagonal wales rising to the right, a few lighter slub flecks
  cloth_knit.png   a rib knit: vertical ribs two texels wide, each rib's loops a little lighter at the top
  cloth_leather.png  pebbled leather: soft grain blobs, a couple of faint creases
Usage: python tools/pixel_heads/cloth_tiles.py"""
import random
from PIL import Image

random.seed(29)
N = 16
d = Image.new("L", (N, N))
for y in range(N):
    for x in range(N):
        k = (x + y) % 4  # (the twill's diagonal, 4 texels a repeat)
        v = [140, 133, 123, 116][k]  # (round 2: softer, it read as a checker)
        if random.random() < 0.05:
            v += 14  # a slub
        d.putpixel((x, y), max(0, min(255, v + random.randint(-4, 4))))
d.save("assets/sprites/cloth_denim.png")
k = Image.new("L", (N, N))
for y in range(N):
    for x in range(N):
        rib = x % 4  # (two texels up, two in the groove)
        v = [146, 136, 108, 112][rib]
        if y % 2 == 0 and rib < 2:
            v += 6  # (each loop's top catches the light)
        k.putpixel((x, y), max(0, min(255, v + random.randint(-3, 3))))
k.save("assets/sprites/cloth_knit.png")
print("saved assets/sprites/cloth_denim.png, cloth_knit.png")
lt = Image.new("L", (N, N), 128)
for _ in range(26):  # the pebble grain: soft 2 x 2 bumps, lighter on top, darker below
    x, y = random.randrange(N), random.randrange(N)
    for dx, dy, dv in [(0, 0, 9), (1, 0, 7), (0, 1, -6), (1, 1, -8)]:
        px, py = (x + dx) % N, (y + dy) % N
        lt.putpixel((px, py), max(0, min(255, lt.getpixel((px, py)) + dv)))
for (x0, y0, n) in [(2, 5, 6), (9, 12, 5)]:  # two faint creases
    for k in range(n):
        lt.putpixel(((x0 + k) % N, (y0 + k // 2) % N), 112)
for y in range(N):
    for x in range(N):
        lt.putpixel((x, y), max(0, min(255, lt.getpixel((x, y)) + random.randint(-3, 3))))
lt.save("assets/sprites/cloth_leather.png")
print("saved assets/sprites/cloth_leather.png")
