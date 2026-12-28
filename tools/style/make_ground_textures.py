"""GROUND PAINTERLY's painted ground tiles (graphics layer 1; ported from the paused MISSION STYLE
PAINTERLY branch), from GPT's source art (docs/art/style/painterly_src/):

  ground_swatches.png (3 x 3 top-down tiles) -> assets/terrain/painterly_swatches.png: a vertical strip
      of 9 seamless 512 px tiles, imported as a Texture2DArray (no bleeding between tiles at the low
      mips), sampled by terrain.gdshader painterly() with mipmaps and anisotropic filtering. Layers:
        0 lush grass  1 dry straw grass  2 young rice paddy (rows in sky-blue water)  3 ploughed earth
        4 golden crop rows  5 cedar canopy  6 mossy rock / scree  7 packed dirt (tracks, dikes)
        8 wildflower meadow  9 painted earth (layer 3's clods, its furrow rows taken out)
      Each cell is made seamless: offset by half a tile and cross-faded over a band round the seams
      with a histogram-preserving blend (the contrast doesn't wash out where the two copies mix), x
      then y. The paddy's water is keyed out to grey in the alpha channel (A: 1 water, 0 seedling) so
      the shader can put the real sky's reflection in it; every other layer has A = its luminance
      detail (for the shader's light on the canopy's crowns).
python tools/style/make_ground_textures.py   (numpy, Pillow)
"""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "docs", "art", "style", "painterly_src")
T = 512
CHROMA = 1.15  # (a touch above the reference boxes: they carry some haze)
REF = os.path.join(ROOT, "docs", "art", "style", "painterly_concept_option3.png")
# The calibration (the Developer: GPT's swatches run ultra vibrant, the reference is neither vibrant
# nor muted): each swatch's colour statistics (OKLab mean and spread) moved onto the matching region(s)
# of the reference, its brush detail kept. Boxes (x0, y0, x1, y1) in the reference; None: keep the
# swatch's own, only its chroma eased (rock: none in the reference). `chroma`: the target's chroma x.
CAL = [
    [(0, 560, 100, 620), (1000, 720, 1060, 800), (380, 600, 470, 650)],  # 0 lush grass: the near bank, the verge, the bushes
    [(240, 730, 330, 790)],  # 1 dry straw grass
    [(0, 640, 200, 700), (100, 520, 250, 545)],  # 2 paddy (water and seedlings)
    [(420, 760, 700, 900)],  # 3 ploughed earth
    ([(0, 440, 300, 500), (1000, 450, 1300, 490)], 0.15, 1.45),  # 4 golden crop: the mid fields' yellow-greens
    None,  # 5 cedar canopy (the reference's cedars are hazed: the swatch's own, its chroma eased)
    None,  # 6 rock
    [(330, 690, 420, 730), (430, 770, 520, 820)],  # 7 packed dirt: the bank and the ploughed land's lighter earth
    [(0, 560, 100, 620), (1000, 720, 1060, 800), (380, 600, 470, 650)],  # 8 wildflower meadow (the grass's)
]


def srgb_to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def to_oklab(rgb):
    l = srgb_to_lin(rgb)
    lms = l @ np.array([[0.4122214708, 0.2119034982, 0.0883024619], [0.5363325363, 0.6806995451, 0.2817188376], [0.0514459929, 0.1073969566, 0.6299787005]])
    lms = np.cbrt(lms)
    return lms @ np.array([[0.2104542553, 1.9779984951, 0.0259040371], [0.7936177850, -2.4285922050, 0.7827717662], [-0.0040720468, 0.4505937099, -0.8086757660]])


def from_oklab(lab):
    lms = lab @ np.array([[1.0, 1.0, 1.0], [0.3963377774, -0.1055613458, -0.0894841775], [0.2158037573, -0.0638541728, -1.2914855480]])
    lms = lms ** 3
    l = lms @ np.array([[4.0767416621, -1.2684380046, -0.0041960863], [-3.3077115913, 2.6097574011, -0.7034186147], [0.2309699292, -0.3413193965, 1.7076254393]])
    return lin_to_srgb(l)


def calibrate(c, boxes, ref):
    hw, ck = 0.3, 1.0  # (per tile: how far toward the reference's hue, x its chroma)
    if isinstance(boxes, tuple):
        boxes, hw, ck = boxes
    """Move the tile's OKLab mean and spread onto the reference boxes' (the spread's ratio clamped,
    so the brush detail stays readable)."""
    lab = to_oklab(c)
    if boxes is None:
        m = lab.reshape(-1, 3).mean(0)
        lab[..., 1:] = m[1:] + (lab[..., 1:] - m[1:]) * 0.9
        lab[..., 1:] *= 0.85
        return np.clip(from_oklab(lab), 0.0, 1.0)
    samp = np.concatenate([to_oklab(ref[y0:y1, x0:x1]).reshape(-1, 3) for (x0, y0, x1, y1) in boxes])
    tm, ts = samp.mean(0), samp.std(0)
    sm, ss = lab.reshape(-1, 3).mean(0), lab.reshape(-1, 3).std(0)
    k = np.clip(ts / np.maximum(ss, 1e-4), [0.7, 0.5, 0.5], [1.3, 1.2, 1.2])
    # The target: the reference's lightness and chroma, but the swatch's own hue mostly (the boxes
    # carry haze and mixed ground: their hue alone turns grass khaki and cedars blue), 30% toward theirs.
    c_t, c_s = np.hypot(tm[1], tm[2]), np.hypot(sm[1], sm[2])
    hue = np.array(sm[1:]) / max(c_s, 1e-4) * (1.0 - hw) + np.array(tm[1:]) / max(c_t, 1e-4) * hw
    hue /= max(np.hypot(hue[0], hue[1]), 1e-4)
    tgt = np.array([tm[0], hue[0] * c_t * CHROMA * ck, hue[1] * c_t * CHROMA * ck])
    lab = (lab - sm) * k + tgt
    return np.clip(from_oklab(lab), 0.0, 1.0)


def seamless_axis(a, axis, band=0.3):
    """Seamless along one axis: blend with a half-shifted copy over a band round the tile's edge."""
    n = a.shape[axis]
    b = np.roll(a, n // 2, axis=axis)
    x = np.arange(n) + 0.5
    d = np.minimum(x, n - x) / n  # 0 at the edges .. 0.5 in the middle
    w = np.clip(d / band, 0.0, 1.0)  # 0 at the edge (all shifted copy), 1 inside (all original)
    w = w * w * (3 - 2 * w)
    shape = [1, 1, 1]
    shape[axis] = n
    w = w.reshape(shape)
    mean = a.mean(axis=(0, 1), keepdims=True)
    # histogram-preserving blend (variance kept where the two mix)
    o = (w * (a - mean) + (1 - w) * (b - mean)) / np.sqrt(w * w + (1 - w) ** 2) + mean
    return o


def flatten(a, sigma=34.0):
    """Take out the tile's own large-scale light and dark (anything broader than ~1/8 of the tile,
    periodic, by FFT), keeping the brush detail: a darker corner repeated every tile is what reads as
    a grid from the air. The big variation comes from the shader's painted wash instead."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    low = np.stack([np.real(np.fft.ifft2(np.fft.fft2(a[..., k]) * g)) for k in range(3)], axis=-1)
    return np.clip(a - low + a.reshape(-1, 3).mean(0), 0.0, 1.0)


def seamless(a):
    a = seamless_axis(a, 1)
    a = seamless_axis(a, 0)
    return a


def ground():
    im = np.asarray(Image.open(os.path.join(SRC, "ground_swatches.png")).convert("RGB")).astype(np.float64) / 255.0
    h, w, _ = im.shape
    cw, ch = w // 3, h // 3
    tiles = []
    ref = np.asarray(Image.open(REF).convert("RGB")).astype(np.float64) / 255.0
    before = []
    for j in range(3):
        for i in range(3):
            c = im[j * ch + 6:(j + 1) * ch - 6, i * cw + 6:(i + 1) * cw - 6]  # (trim the grid's seams)
            c = np.asarray(Image.fromarray((c * 255).astype(np.uint8)).resize((T, T), Image.LANCZOS)).astype(np.float64) / 255.0
            c = np.clip(seamless(c), 0.0, 1.0)
            if len(tiles) != 2:
                c = flatten(c)
            before.append(c.copy())
            c = calibrate(c, CAL[len(tiles)], ref)
            lum = c @ np.array([0.3, 0.59, 0.11])
            if len(tiles) == 2:
                # the paddy: water = bluish, bright, low saturation of green
                water = np.clip((c[..., 2] - c[..., 1]) * 6.0 + 0.3, 0.0, 1.0)
                alpha = water
            else:
                # detail: luminance relative to the tile's own mean (0.5 = average)
                alpha = np.clip(0.5 + (lum - lum.mean()) * 1.6, 0.0, 1.0)
            tiles.append(np.dstack([c, alpha]))
    # 9 painted earth (GROUND layer 1's warm bare earth: no furrow rows, they're a later layer's): the
    # ploughed tile's clods and brushwork with its rows taken out (a high-pass across them), calibrated
    # to the reference's ploughed foreground.
    e = before[3]
    n = e.shape[1]
    f = np.fft.fftfreq(n)
    g = np.exp(-2.0 * (np.pi * 9.0) ** 2 * f * f)[None, :]
    low = np.stack([np.real(np.fft.ifft(np.fft.fft(e[..., k], axis=1) * g, axis=1)) for k in range(3)], axis=-1)
    e = np.clip(e - low + e.reshape(-1, 3).mean(0), 0.0, 1.0)
    before.append(e.copy())
    e = calibrate(e, CAL[3], ref)
    lum = e @ np.array([0.3, 0.59, 0.11])
    tiles.append(np.dstack([e, np.clip(0.5 + (lum - lum.mean()) * 1.6, 0.0, 1.0)]))
    strip = np.concatenate(tiles, axis=0)
    # the calibration's before / after, for the sheets
    W = 192
    sheet = Image.new("RGB", (len(tiles) * W, 2 * W + 24), (16, 17, 22))
    for k in range(len(tiles)):
        sheet.paste(Image.fromarray((before[k] * 255).astype(np.uint8)).resize((W, W)), (k * W, 24))
        sheet.paste(Image.fromarray((tiles[k][..., :3] * 255).astype(np.uint8)).resize((W, W)), (k * W, W + 24))
    os.makedirs(os.path.join(ROOT, "builds", "trailer", "layer1_ground"), exist_ok=True)
    sheet.save(os.path.join(ROOT, "builds", "trailer", "layer1_ground", "swatch_calibration_gpt_top_calibrated_bottom.png"))
    out = os.path.join(ROOT, "assets", "terrain", "painterly_swatches.png")
    Image.fromarray(np.clip(strip * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(out)
    print(out, strip.shape)


if __name__ == "__main__":
    ground()
