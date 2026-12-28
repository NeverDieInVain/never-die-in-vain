"""Hub floor seam response (dark tile-grid lines). Exploration helper for the camera solve."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = sys.argv[2] if len(sys.argv) > 2 else "."
im = np.asarray(Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")).astype(float)
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 3.0) - g
np.save(OUT + "/seam_r.npy", r)
Image.fromarray(np.clip(r * 8 + 128, 0, 255).astype(np.uint8)).save(OUT + "/seam_r.png")
