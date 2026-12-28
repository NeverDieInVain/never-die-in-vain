#!/usr/bin/env python
"""assets/hive/tex/hive_rock_n.png, the voxel hive's relief (shaders/hive_voxel.gdshader), five 1024 px slices one under another: 0-3
tunnel_detail.png's grains, 4 the Meshy rock (hive_trunk_kit_Image_0.jpg, its light and dark taken for height). R, G: how the surface falls along u
and v (0.5 flat, SLOPE either way); B: the height, so the one read gives the grain and its relief. Baked, because the shader used to work the relief out
from the screen's own pixels, which speckled black and white up close. python tools/gen_hive_rock_normals.py"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
N = 1024
SLOPE = 1.5  # the steepest fall kept (the shader's SLOPE)
RMS = (0.24, 0.26, 0.24, 0.22, 0.34)  # how steep each slice is on the whole


def slice_of(h, rms, soft):
    h = ndimage.gaussian_filter(h, soft, mode="wrap")
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    k = rms / max(float(np.sqrt((gx * gx + gy * gy).mean())), 1e-9)
    enc = lambda g: np.clip(0.5 - 0.5 * g * k / SLOPE, 0.0, 1.0)
    return np.stack([enc(gx), enc(gy), np.clip(h, 0.0, 1.0)], axis=2)


def main():
    d = Image.open(os.path.join(ROOT, "assets", "hive", "tex", "tunnel_detail.png")).convert("RGB")
    w = d.size[0]
    out = []
    for i in range(4):
        h = np.asarray(d.crop((0, i * w, w, (i + 1) * w)).getchannel("R").resize((N, N), Image.BICUBIC), np.float32) / 255.0
        out.append(slice_of(h, RMS[i], 1.4))
    c = np.asarray(Image.open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_kit_Image_0.jpg")).convert("RGB").resize((N, N), Image.LANCZOS), np.float32) / 255.0
    lum = c @ np.array([0.3, 0.55, 0.15], np.float32)
    lum -= ndimage.gaussian_filter(lum, 70.0, mode="wrap")  # (its big light and dark patches aren't hills)
    lum = 0.5 + 0.17 * lum / max(float(lum.std()), 1e-6)
    out.append(slice_of(0.65 * ndimage.gaussian_filter(lum, 5.0, mode="wrap") + 0.35 * lum, RMS[4], 1.6))
    a = np.round(np.vstack(out) * 255.0).astype(np.uint8)
    p = os.path.join(ROOT, "assets", "hive", "tex", "hive_rock_n.png")
    Image.fromarray(a).save(p, optimize=True)
    print("%s %s %.1f MB" % (p, a.shape, os.path.getsize(p) / 1e6))


if __name__ == "__main__":
    main()
