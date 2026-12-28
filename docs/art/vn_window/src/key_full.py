# Mock-up only: key the green out of the full-body Kurenai sprite.
import numpy as np
from PIL import Image
from scipy import ndimage as ni
a = np.asarray(Image.open("docs/gpt/images/kurenai-vn-fullbody-mock-20261106204625.png").convert("RGB")).astype(float)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
excess = g - np.maximum(r, b)
alpha = 1 - np.clip((excess - 25) / 70, 0, 1)
lab, n = ni.label(alpha > 0.5)
alpha[lab != 1 + np.argmax(ni.sum(alpha > 0.5, lab, range(1, n + 1)))] = 0
a[..., 1] = np.minimum(g, np.maximum(r, b) + 6)  # despill
out = np.dstack([a, alpha * 255]).astype("uint8")
Image.fromarray(out).save("docs/art/vn_window/src/kurenai_full.png")
