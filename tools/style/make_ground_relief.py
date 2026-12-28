"""GROUND PAINTERLY's relief (graphics layer 1, the painted ground's fake 3D): one relief tile per
painted swatch, baked from the swatches themselves (assets/terrain/painterly_swatches.png, from
tools/style/make_ground_textures.py), so every bump sits exactly on the brushwork it belongs to.

  assets/terrain/painterly_relief.png: the same vertical strip of 9 seamless 512 px tiles (imported as
      a Texture2DArray, mipmapped: the relief flattens on its own as it shrinks, nothing shimmers):
        R, G  the surface normal's x and z (0.5 + 0.5 n; y is rebuilt in the shader), tangent space =
              the tile's own u (world x) and v (world z), as swg() samples it
        B     height (0.5 = the tile's mean; tufts' tops, clods and furrow ridges high)
        A     cavity / AO about the tile's mean (0.5; lower in the hollows between tufts, in furrow
              troughs, under clods: the occlusion the sun's own light doesn't give)

The height is the painting's light and dark (a painted tuft, clod or crown is lit on top, shaded at its
foot: brighter is higher), band-passed per layer: a small blur takes out the brush grain (no noise to
shimmer), a large one the broad light and dark (no tilted tiles). Each layer gets its own scale
(grass tufts, the plough's furrow ridges, the canopy's crowns, rock) and its slopes are normalised to a
set steepness, so the shader's one strength reads alike on all of them.

python tools/style/make_ground_relief.py   (numpy, Pillow)
"""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "assets", "terrain", "painterly_swatches.png")
OUT = os.path.join(ROOT, "assets", "terrain", "painterly_relief.png")
T = 512

# Per layer: (fine blur px: the bumps' smallest size, coarse blur px: the largest, steepness (rms
# tan of the slope), cavity strength, height source: "lum" the painting's luminance, "a" the swatch's
# alpha (its light / dark detail; the paddy's A is water: inverted, seedlings up)).
LAYERS = [
    (4.5, 40.0, 0.42, 1.1, "lum"),   # 0 lush grass: thick tufts
    (4.0, 36.0, 0.42, 1.0, "lum"),    # 1 dry straw grass
    (1.6, 10.0, 0.25, 0.6, "paddy"),  # 2 paddy: seedlings over flat water
    (3.0, 30.0, 0.6, 1.2, "a"),      # 3 ploughed earth: furrow ridges, clods
    (2.0, 14.0, 0.45, 0.9, "lum"),   # 4 golden crop rows
    (4.0, 40.0, 0.6, 1.2, "lum"),    # 5 cedar canopy: crowns
    (3.0, 40.0, 0.6, 1.1, "lum"),    # 6 mossy rock / scree
    (2.5, 20.0, 0.45, 1.0, "lum"),   # 7 packed dirt: pebbles, ruts' clods
    (4.5, 40.0, 0.4, 1.0, "lum"),    # 8 wildflower meadow (the grass's tufts)
]


def blur(a, sigma):
    """A periodic Gaussian blur (the tiles are seamless: so is their relief)."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def grad(h):
    """Central differences, wrapping."""
    gx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    gy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    return gx, gy


def relief(tile, spec):
    fine, coarse, steep, cav_k, src = spec
    rgb = tile[..., :3]
    lum = rgb @ np.array([0.3, 0.59, 0.11])
    if src == "a":
        h = tile[..., 3]
    elif src == "paddy":
        h = 1.0 - tile[..., 3]
    else:
        h = lum
    h = blur(h, fine) - blur(h, coarse)
    # soft-clip the extremes (a stray bright fleck is not a spike)
    s = h.std() + 1e-6
    h = np.tanh(h / (2.2 * s)) * 2.2 * s
    gx, gy = grad(h)
    rms = np.sqrt((gx * gx + gy * gy).mean()) + 1e-9
    k = steep / rms  # (height units -> slope: the layer's set steepness)
    nx, nz = -gx * k, -gy * k
    ny = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, nz = nx / ln, nz / ln
    hn = np.clip(0.5 + h / (4.0 * s), 0.0, 1.0)
    # cavity: below the neighbourhood's mean height (a few bumps across) is in its hollow
    loc = blur(h, fine * 4.0)
    ao = np.clip(1.0 - np.maximum(loc - h, 0.0) / (1.5 * s) * 0.55 * cav_k, 0.35, 1.0)
    # (stored about the tile's mean, 0.5: the ground's average light is unchanged, and as the mips
    # average it out nothing bands)
    ao = np.clip(0.5 + (ao - ao.mean()), 0.0, 1.0)
    return np.dstack([0.5 + 0.5 * nx, 0.5 + 0.5 * nz, hn, ao])


def main():
    im = np.asarray(Image.open(SRC).convert("RGBA")).astype(np.float64) / 255.0
    n = im.shape[0] // T
    assert n == len(LAYERS), (n, len(LAYERS))
    out = []
    for k in range(n):
        out.append(relief(im[k * T:(k + 1) * T], LAYERS[k]))
    strip = np.concatenate(out, axis=0)
    Image.fromarray(np.clip(strip * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(OUT)
    # a preview: each tile's swatch, its height and its normals lit from the upper left
    W = 192
    sheet = Image.new("RGB", (n * W, 3 * W), (16, 17, 22))
    L = np.array([-0.5, 0.6, -0.5])
    L /= np.linalg.norm(L)
    for k in range(n):
        r = out[k]
        sheet.paste(Image.fromarray((im[k * T:(k + 1) * T, :, :3] * 255).astype(np.uint8)).resize((W, W)), (k * W, 0))
        sheet.paste(Image.fromarray((r[..., 2] * 255).astype(np.uint8)).resize((W, W)).convert("RGB"), (k * W, W))
        nx, nz = r[..., 0] * 2 - 1, r[..., 1] * 2 - 1
        ny = np.sqrt(np.clip(1 - nx * nx - nz * nz, 0, 1))
        sh = np.clip(nx * L[0] + ny * L[1] + nz * L[2], 0, 1) * (0.5 + r[..., 3])
        sheet.paste(Image.fromarray((sh * 255).astype(np.uint8)).resize((W, W)).convert("RGB"), (k * W, 2 * W))
    os.makedirs(os.path.join(ROOT, "builds", "trailer", "ground_detail"), exist_ok=True)
    sheet.save(os.path.join(ROOT, "builds", "trailer", "ground_detail", "relief_tiles_swatch_height_lit.png"))
    print(OUT, strip.shape)


if __name__ == "__main__":
    main()
