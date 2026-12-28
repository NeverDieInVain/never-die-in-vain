"""The Reaver's shell and muscle grain: assets/beta/reaver/shell.png, 512 x 512, tiles both ways.
R horn / bone height: long fine growth lines, pits, a few cracks. G the same surface's stain (1 clean). B muscle height: fibres along V.
Read by shaders/reaver.gdshader. Run it, then import.   python tools/reaver_shell_tex.py"""
import numpy as np
from PIL import Image
N = 512
rng = np.random.default_rng(1223)


def noise(fx, fy, seed):
    """Tiling value noise, fx by fy cells."""
    g = np.random.default_rng(seed).random((fy, fx))
    x = np.arange(N) / N * fx
    y = np.arange(N) / N * fy
    xi, yi = x.astype(int), y.astype(int)
    u, v = x - xi, y - yi
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    a = g[yi % fy][:, xi % fx]; b = g[yi % fy][:, (xi + 1) % fx]
    c = g[(yi + 1) % fy][:, xi % fx]; d = g[(yi + 1) % fy][:, (xi + 1) % fx]
    return (a * (1 - u) + b * u) * (1 - v)[:, None] + (c * (1 - u) + d * u) * v[:, None]


def warp(img, dx):
    ix = (np.arange(N)[None, :] + dx).astype(int) % N
    return np.take_along_axis(img, ix, 1)


def cells(n, seed):
    """Distance to the nearest of n points, and to the second (tiling), in pixels."""
    p = np.random.default_rng(seed).random((n, 2)) * N
    yy, xx = np.mgrid[0:N, 0:N]
    d1 = np.full((N, N), 1e9); d2 = d1.copy()
    for q in p:
        dx = np.abs(xx - q[0]); dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - q[1]); dy = np.minimum(dy, N - dy)
        d = np.hypot(dx, dy)
        d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    return d1, d2


sway = (noise(4, 5, 1) - 0.5) * 34
lines = warp(noise(64, 4, 2) * 0.55 + noise(128, 6, 3) * 0.3 + noise(24, 3, 4) * 0.5, sway)
lines = (lines - lines.min()) / np.ptp(lines)
pd, _ = cells(420, 5)
size = 2.2 + 3.2 * noise(16, 16, 6)
pits = np.clip(1 - pd / size, 0, 1) ** 0.7 * (noise(5, 5, 7) > 0.4)
c1, c2 = cells(16, 8)
crack = np.clip(1 - (c2 - c1 + (noise(40, 40, 9) - 0.5) * 9) / 3.0, 0, 1) * np.clip((noise(5, 5, 10) - 0.45) * 5, 0, 1)
h = 0.35 + 0.5 * lines + 0.12 * noise(20, 20, 11) - 0.45 * pits - 0.55 * crack
stain = 1 - 0.55 * pits - 0.75 * crack - 0.3 * np.clip(noise(6, 6, 12) * 0.6 + noise(17, 13, 13) * 0.4 - 0.45, 0, 1) * 2
sw2 = (noise(3, 4, 14) - 0.5) * 60
fib = warp(noise(30, 3, 15) * 0.6 + noise(76, 5, 16) * 0.4, sw2)
fib = (fib - fib.min()) / np.ptp(fib)
fib = 1 - np.abs(fib * 2 - 1) ** 1.4
out = np.stack([np.clip(h, 0, 1), np.clip(stain, 0, 1), np.clip(fib, 0, 1)], -1)
Image.fromarray((out * 255).astype(np.uint8)).save("assets/beta/reaver/shell.png")
print("shell.png", [round(float(out[..., i].mean()), 2) for i in range(3)])
