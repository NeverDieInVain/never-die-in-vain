"""THE SEAWALL's industrial skins on GPT's surfaces (the Developer 2026-11-09: "crude"): tools/blender/industry_tex.py's layouts
(its plate courses, door ends, soot and bands) with the base kit's GPT tiles (assets/base/src/gpt/) as their surface, 1024 px.

  python tools/industry_tex_gpt.py        (runs industry_tex.py first, so it can be run again)

Plain tiling skins are replaced by the tile, in the old skin's average colour; skins with a layout keep it, the tile a gain over it.
tex_wire.png is left alone (its alpha is the wire).
"""
import os
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "industry")
GPT = os.path.join(ROOT, "assets", "base", "src", "gpt")
S = 1024
EDGE = 32

subprocess.run([sys.executable, os.path.join(ROOT, "tools", "blender", "industry_tex.py")], check=True)


def seamless(a):
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        d = b[0] - b[-1]
        for i in range(EDGE):
            w = 0.5 * (1.0 - i / EDGE) ** 2
            b[i] -= d * w
            b[-1 - i] += d * w
    return a


def tile(name):
    im = Image.open(os.path.join(GPT, name + ".png")).convert("RGB").resize((S, S), Image.LANCZOS)
    return seamless(np.asarray(im).astype(np.float32) / 255.0)


def old(name):
    im = Image.open(os.path.join(OUT, name)).convert("RGB").resize((S, S), Image.BICUBIC)
    return np.asarray(im).astype(np.float32) / 255.0


def gain(t, k):
    lum = t.mean(-1, keepdims=True)
    return (lum / lum.mean()) ** k


def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, name), optimize=True)
    print("gpt", name)


def replace(name, t):
    a = old(name)
    save(t * (a.reshape(-1, 3).mean(0) / t.reshape(-1, 3).mean(0)), name)


def over(name, t, k):
    save(old(name) * gain(t, k), name)


replace("tex_steel.png", tile("base-dark-steel"))
replace("tex_concrete.png", tile("base-concrete-wall"))
replace("tex_fence.png", tile("base-corr-wall"))
rust, charred = tile("base-rust"), tile("base-charred")
n = np.asarray(Image.fromarray((tile("base-concrete-wall").mean(-1) * 255).astype(np.uint8)).resize((16, 16), Image.BILINEAR).resize((S, S), Image.BICUBIC)).astype(np.float32) / 255.0
m = np.clip((n - n.mean()) * 8.0 + 0.5, 0.0, 1.0)[..., None]
replace("tex_scrap.png", rust * m + charred * (1.0 - m))
over("tex_crane.png", tile("base-tank-plate"), 0.45)
over("tex_tank.png", tile("base-tank-plate"), 0.9)
over("tex_container.png", tile("base-tank-plate"), 0.6)
over("tex_stack.png", tile("base-concrete-wall"), 1.0)
over("tex_car.png", tile("base-dark-steel"), 0.5)
