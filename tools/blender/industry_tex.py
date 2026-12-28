"""THE SEAWALL's industrial zones (2026-11-04): the skins of the industry kit (tools/blender/industry_kit.py, drawn by
scripts/industry.gd). Plain Python + numpy + Pillow, procedural and seeded (the same files every run):

  python tools/blender/industry_tex.py      -> assets/industry/tex_*.png

Every skin tiles (wrapped noise) and is laid out for its part's UVs (see industry_kit.py):
  steel      weathered grey steel, rust blooms, run-off streaks (pipe racks, crane ballast, truck chassis)
  crane      worn safety-yellow paint over steel, rust at the edges, grime streaks (gantries, the scrap crane)
  container  neutral pale paint (tinted per instance in game): corrugated sides v 0..0.5 (u the length), the door end
             v 0.5..0.75, the roof v 0.75..1; rust and dirt run-off
  tank       off-white tank paint: u round the shell, v 0..0.78 the shell (plate courses, rust drips under the roof,
             grime at the foot), v 0.78..1 the grey roof
  stack      a concrete smokestack, v up its height: form-work rings, soot at the top, red/white aviation bands
  concrete   cast concrete with stains (the tank farms' bund walls)
  fence      galvanised corrugated sheet on its rails, rust runs
  scrap      a heap of mixed scrap: rust, bare steel, faded paint chips, dark voids
  car        crushed car bodies (paint neutral: vertex colours give each car its colour), glass, tyres, rust
  wire       RGBA, in bands down the image (each tiles in u): v 0..0.08 solid galvanised steel (posts, rails), v 0.10..0.40
             three barbed-wire strands, v 0.42..1 chain-link diamonds (the perimeter fences; alpha-hashed in game)
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "industry")


def vnoise(rng, h, w, cy, cx):
	"""Tileable value noise: a cy x cx random grid, bilinear, wrapped."""
	g = rng.random((cy, cx))
	ys = np.arange(h) * cy / h
	xs = np.arange(w) * cx / w
	y0 = np.floor(ys).astype(int)
	x0 = np.floor(xs).astype(int)
	fy = (ys - y0)[:, None]
	fx = (xs - x0)[None, :]
	fy = fy * fy * (3 - 2 * fy)
	fx = fx * fx * (3 - 2 * fx)
	y1 = (y0 + 1) % cy
	x1 = (x0 + 1) % cx
	a = g[y0][:, x0]
	b = g[y0][:, x1]
	c = g[y1][:, x0]
	d = g[y1][:, x1]
	return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(rng, h, w, cy, cx, octaves=4):
	t = np.zeros((h, w))
	amp = 1.0
	tot = 0.0
	for o in range(octaves):
		t += vnoise(rng, h, w, cy * 2 ** o, cx * 2 ** o) * amp
		tot += amp
		amp *= 0.5
	return t / tot


def streaks(rng, h, w, n=64, length=8):
	"""Vertical run-off streaks: noise stretched down the image (wraps)."""
	return fbm(rng, h, w, max(2, h // (length * 16)), n, 3)


def col(*c):
	return np.array(c, dtype=float) / 255.0


def mix(a, b, t):
	t = np.clip(t, 0, 1)[..., None]
	return a * (1 - t) + b * t


def smooth(e0, e1, x):
	t = np.clip((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)


def save(img, name):
	os.makedirs(OUT, exist_ok=True)
	a = (np.clip(img, 0, 1) * 255).astype(np.uint8)
	Image.fromarray(a, "RGB").save(os.path.join(OUT, name))
	print("wrote", name, a.shape[1], "x", a.shape[0])


def rusty(rng, base, h, w, rust_amt=0.35, streak=0.25, grain=0.12):
	"""A painted / bare steel surface: mottled base, rust blooms, run-off streaks."""
	m = fbm(rng, h, w, 4, 4, 5)
	img = base[None, None, :] * (1.0 - grain + grain * 2.0 * m[..., None])
	rust = smooth(1.0 - rust_amt, 1.0 - rust_amt + 0.12, fbm(rng, h, w, 6, 6, 5))
	rc = mix(col(118, 62, 34) + np.zeros((h, w, 3)), col(70, 40, 26), fbm(rng, h, w, 16, 16, 3))
	img = mix(img, rc, rust * 0.9)
	s = streaks(rng, h, w, 20)
	img = img * (1.0 - streak * smooth(0.6, 0.85, s))[..., None]
	return img


def steel():
	rng = np.random.default_rng(11)
	save(rusty(rng, col(112, 116, 118), 256, 256, 0.30, 0.16), "tex_steel.png")


def crane():
	rng = np.random.default_rng(12)
	h, w = 256, 256
	img = rusty(rng, col(196, 158, 48), h, w, 0.22, 0.12, 0.08)
	chip = smooth(0.70, 0.74, fbm(rng, h, w, 24, 24, 3))
	img = mix(img, col(88, 86, 82) + np.zeros((h, w, 3)), chip * 0.8)
	save(img, "tex_crane.png")


def container():
	rng = np.random.default_rng(13)
	h, w = 512, 512
	img = np.zeros((h, w, 3))
	base = col(214, 212, 204)
	# sides v 0..0.5: corrugation, ~ 64 ribs along 12 m
	y = np.arange(h)[:, None]
	x = np.arange(w)[None, :]
	rib = 0.5 + 0.5 * np.sin(x / w * 2 * np.pi * 64)
	shade = 0.82 + 0.18 * rib
	m = fbm(rng, h, w, 4, 8, 5)
	img[:] = base * (0.9 + 0.1 * m)[..., None]
	side = (y < h * 0.5)
	img = np.where(side[..., None], img * shade[..., None], img)
	# the door end v 0.5..0.75: two doors, four locking bars, hinges
	door = (y >= h * 0.5) & (y < h * 0.75)
	bars = np.zeros((h, w))
	for bx in (0.18, 0.36, 0.64, 0.82):
		bars = np.maximum(bars, (np.abs(x / w - bx) < 0.008) * 1.0)
	seam = (np.abs(x / w - 0.5) < 0.004) * 1.0
	dribs = 0.88 + 0.12 * (0.5 + 0.5 * np.sin(x / w * 2 * np.pi * 10))
	dimg = img * dribs[..., None]
	dimg = mix(dimg, col(70, 70, 68) + np.zeros((h, w, 3)), np.maximum(bars, seam) * 0.85)
	img = np.where(door[..., None], dimg, img)
	# the roof v 0.75..1: shallow dents, darker grime
	roof = y >= h * 0.75
	img = np.where(roof[..., None], img * (0.78 + 0.1 * m)[..., None], img)
	# frame rails top and bottom of the side band
	rail = side & ((y < 10) | ((y > h * 0.5 - 12) & (y < h * 0.5)))
	img = np.where(rail[..., None], img * 0.72, img)
	# rust (dark brown: tints darker under any paint colour) and dirt streaks
	rust = smooth(0.70, 0.80, fbm(rng, h, w, 6, 12, 5)) + 0.6 * rail * smooth(0.5, 0.7, fbm(rng, h, w, 8, 32, 3))
	img = mix(img, col(96, 58, 36) + np.zeros((h, w, 3)), np.clip(rust, 0, 1) * 0.85)
	s = streaks(rng, h, w, 96)
	img = img * (1 - 0.3 * smooth(0.55, 0.85, s))[..., None]
	save(img, "tex_container.png")


def tank():
	rng = np.random.default_rng(14)
	h, w = 512, 512
	y = np.arange(h)[:, None] / h
	x = np.arange(w)[None, :] / w
	shell = y < 0.78
	vs = np.clip(y / 0.78, 0, 1)  # 0 the foot, 1 the rim (image v from the top: v 0 = top row; flipped below)
	img = np.zeros((h, w, 3))
	m = fbm(rng, h, w, 4, 8, 5)
	paint = col(206, 204, 194)[None, None, :] * (0.93 + 0.07 * m[..., None])
	# plate courses (~2.4 m: 6 rings) and plate seams (16 round)
	course = (np.abs(((vs * 6.0) % 1.0) - 0.0) < 0.012) | (np.abs(((vs * 6.0) % 1.0) - 1.0) < 0.012)
	seam = np.abs(((x * 16.0 + (np.floor(vs * 6.0) % 2) * 0.5) % 1.0) - 0.5) > 0.494
	paint = paint * (1 - 0.18 * (course | seam))[..., None]
	# rust drips from the rim down, grime up from the foot
	drip = smooth(0.5, 0.85, streaks(rng, h, w, 64, 4)) * smooth(0.45, 1.0, vs)
	paint = mix(paint, col(120, 74, 44) + np.zeros((h, w, 3)), drip * 0.75)
	grime = smooth(0.25, 0.0, vs) * (0.6 + 0.4 * m)
	paint = mix(paint, col(92, 88, 78) + np.zeros((h, w, 3)), grime * 0.7)
	roof = rusty(rng, col(128, 130, 128), h, w, 0.3, 0.15)
	img = np.where(shell[..., None], paint, roof)
	# v in Blender UV is up: the image's top row is v = 1. The shell band is v 0..0.78 -> rows from the bottom.
	img = img[::-1]
	save(img, "tex_tank.png")


def stack():
	rng = np.random.default_rng(15)
	h, w = 1024, 128
	v = 1.0 - np.arange(h)[:, None] / h  # 0 the foot .. 1 the top (row 0 is the top)
	m = fbm(rng, h, w, 32, 4, 5)
	img = col(150, 146, 136)[None, None, :] * (0.85 + 0.2 * m[..., None])
	rings = np.abs(((v * 30.0) % 1.0) - 0.5) > 0.47
	img = img * (1 - 0.12 * rings)[..., None]
	img = img * (1 - 0.25 * smooth(0.6, 0.85, streaks(rng, h, w, 24)) * (0.3 + v))[..., None]
	# red / white aviation bands: the top fifth in 5 bands, red first from the top
	band = np.floor((1.0 - v) / 0.04)
	in_bands = v > 0.80
	red = (band % 2 == 0) & in_bands
	white = (band % 2 == 1) & in_bands
	img = np.where(red[..., None], col(170, 52, 40) * (0.85 + 0.2 * m[..., None]), img)
	img = np.where(white[..., None], col(222, 218, 208) * (0.88 + 0.15 * m[..., None]), img)
	soot = smooth(0.82, 1.0, v) * (0.6 + 0.4 * fbm(rng, h, w, 16, 8, 3))
	img = mix(img, col(34, 32, 30) + np.zeros((h, w, 3)), soot * 0.85)
	save(img, "tex_stack.png")


def concrete():
	rng = np.random.default_rng(16)
	h, w = 256, 256
	m = fbm(rng, h, w, 4, 4, 6)
	img = col(160, 158, 150)[None, None, :] * (0.8 + 0.3 * m[..., None])
	img = img * (1 - 0.2 * smooth(0.6, 0.85, streaks(rng, h, w, 32)))[..., None]
	stain = smooth(0.62, 0.75, fbm(rng, h, w, 4, 4, 4))
	img = mix(img, col(104, 102, 92) + np.zeros((h, w, 3)), stain * 0.5)
	save(img, "tex_concrete.png")


def fence():
	rng = np.random.default_rng(17)
	h, w = 256, 256
	x = np.arange(w)[None, :] / w
	y = np.arange(h)[:, None] / h
	rib = 0.5 + 0.5 * np.sin(x * 2 * np.pi * 24)
	img = rusty(rng, col(150, 154, 152), h, w, 0.25, 0.3) * (0.8 + 0.2 * rib)[..., None]
	rails = (np.abs(y - 0.12) < 0.015) | (np.abs(y - 0.88) < 0.015)
	img = np.where(rails[..., None], img * 0.6, img)
	save(img, "tex_fence.png")


def wire():
	rng = np.random.default_rng(19)
	h, w = 256, 256
	x = np.arange(w)[None, :].astype(float)
	y = np.arange(h)[:, None].astype(float)
	steel = rusty(rng, col(150, 154, 156), h, w, 0.12, 0.1)
	alpha = np.zeros((h, w))
	# solid band (posts, rails)
	alpha[y[:, 0] < 0.08 * h] = 1.0
	# barbed strands: three lines, a twisted barb every 32 px
	b0, b1 = 0.10 * h, 0.40 * h
	for k in (0.2, 0.5, 0.8):
		yc = b0 + (b1 - b0) * k
		line = np.abs(y - yc - 0.6 * np.sin(x * 2 * np.pi / 8)) < 1.1
		bx = (x % 32) - 16
		barb = (np.abs(bx) < 4) & (np.abs(np.abs(y - yc) - np.abs(bx) * 0.9) < 1.0)
		alpha = np.maximum(alpha, (line | barb).astype(float))
	# chain link: 16 px diamonds, 2 px wire
	c0 = 0.42 * h
	dd = 16.0
	a1 = np.abs(((x + y) % dd) - dd / 2) > dd / 2 - 1.2
	a2 = np.abs(((x - y) % dd) - dd / 2) > dd / 2 - 1.2
	link = (a1 | a2) & (y >= c0)
	alpha = np.maximum(alpha, link.astype(float))
	img = np.concatenate([np.clip(steel, 0, 1), alpha[..., None]], axis=2)
	a = (img * 255).astype(np.uint8)
	os.makedirs(OUT, exist_ok=True)
	Image.fromarray(a, "RGBA").save(os.path.join(OUT, "tex_wire.png"))
	print("wrote tex_wire.png", w, "x", h)


def scrap():
	"""Muted: rust and grey steel in chunks, a few dull paint chips, dark voids (bright confetti read as cartoon)."""
	rng = np.random.default_rng(18)
	h, w = 512, 512
	base = mix(col(104, 62, 38) + np.zeros((h, w, 3)), col(78, 58, 46), fbm(rng, h, w, 8, 8, 5))
	img = base * (0.8 + 0.35 * fbm(rng, h, w, 32, 32, 3))[..., None]
	pal = [col(96, 98, 100), col(70, 72, 74), col(120, 74, 44), col(64, 44, 34), col(84, 92, 104), col(118, 62, 52),
		col(150, 146, 136), col(90, 96, 80)]
	wts = np.array([5, 4, 4, 4, 1, 1, 1, 1], dtype=float)
	wts /= wts.sum()
	for cs, keep_k in ((32, 0.45), (16, 0.35)):
		gy, gx = h // cs, w // cs
		pick = rng.choice(len(pal), size=(gy, gx), p=wts)
		blk = np.array(pal)[pick] * (0.75 + 0.35 * rng.random((gy, gx, 1)))
		up = np.repeat(np.repeat(blk, cs, 0), cs, 1)
		# each chunk shaded top-lit (a plate edge-on), roughened by grain
		yy = (np.arange(h) % cs)[:, None] / cs
		up = up * (1.05 - 0.3 * yy)[..., None]
		keep = np.repeat(np.repeat(rng.random((gy, gx)) < keep_k, cs, 0), cs, 1)
		img = np.where(keep[..., None], mix(up, img, 0.25), img)
	img = mix(img, col(100, 56, 32) + np.zeros((h, w, 3)), smooth(0.5, 0.75, fbm(rng, h, w, 8, 8, 4)) * 0.5)
	void = smooth(0.66, 0.78, fbm(rng, h, w, 20, 20, 3))
	img = mix(img, col(26, 22, 20) + np.zeros((h, w, 3)), void * 0.85)
	img = img * (0.85 + 0.25 * fbm(rng, h, w, 64, 64, 2))[..., None]
	save(img, "tex_scrap.png")


def car():
	rng = np.random.default_rng(19)
	h, w = 256, 256
	y = np.arange(h)[:, None] / h
	x = np.arange(w)[None, :] / w
	# v (from the bottom) 0..0.5 the body sides, 0.5..0.62 glass / crumpled roof band, 0.62..0.75 tyres, 0.75..1 rusted underside
	v = 1.0 - y
	m = fbm(rng, h, w, 8, 8, 5)
	paint = col(220, 220, 220)[None, None, :] * (0.75 + 0.3 * m[..., None])
	dent = fbm(rng, h, w, 16, 16, 3)
	paint = paint * (0.8 + 0.3 * dent)[..., None]
	paint = mix(paint, col(110, 62, 36) + np.zeros((h, w, 3)), smooth(0.70, 0.80, fbm(rng, h, w, 12, 12, 4)) * 0.7)
	img = paint
	glass = (v > 0.5) & (v < 0.62)
	img = np.where(glass[..., None], col(40, 46, 52) * (0.7 + 0.6 * m[..., None]), img)
	tyre = (v >= 0.62) & (v < 0.75)
	img = np.where(tyre[..., None], col(30, 30, 30) * (0.8 + 0.4 * m[..., None]), img)
	under = v >= 0.75
	img = np.where(under[..., None], rusty(rng, col(90, 70, 56), h, w, 0.5, 0.2), img)
	save(img, "tex_car.png")


if __name__ == "__main__":
	steel()
	crane()
	container()
	tank()
	stack()
	concrete()
	fence()
	wire()
	scrap()
	car()
