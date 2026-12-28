"""Evidence for the modular hub: the edit demo's before / after (2x crops, changed pixels) and the decomposition
(clean shell, props' own pixels, shadow multipliers). usage: edit_evidence.py EDIT_RUN_DIR OUTDIR"""
import json, os, shutil, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

run, out = sys.argv[1], sys.argv[2]
ed = os.path.join(out, "edit_demo")
mod = os.path.join(out, "modular")
os.makedirs(ed, exist_ok=True)
os.makedirs(mod, exist_ok=True)
for f in ("before.png", "after.png", "edits.json"):
    shutil.copy(os.path.join(run, f), ed)
b = Image.open(os.path.join(run, "before.png")).convert("RGB")
a = Image.open(os.path.join(run, "after.png")).convert("RGB")


def pair(box, sc, name):
    w, h = box[2] - box[0], box[3] - box[1]
    c = Image.new("RGB", (w * sc * 2 + 8, h * sc), (255, 0, 255))
    c.paste(b.crop(box).resize((w * sc, h * sc), Image.NEAREST), (0, 0))
    c.paste(a.crop(box).resize((w * sc, h * sc), Image.NEAREST), (w * sc + 8, 0))
    c.save(os.path.join(ed, name))


pair((160, 520, 560, 800), 2, "sofa_corner_2x.png")
pair((1020, 540, 1300, 720), 2, "pool_table_2x.png")
pair((330, 300, 620, 560), 2, "plant_copy_2x.png")
d = np.abs(np.asarray(a).astype(int) - np.asarray(b).astype(int)).max(2) > 0
v = (np.asarray(a) * 0.45).astype(np.uint8)
v[d] = (255, 60, 60)
Image.fromarray(v).save(os.path.join(ed, "changed_pixels.png"))
shutil.copy(os.path.join(C.SRC, "shell.png"), os.path.join(mod, "clean_shell.png"))
T = np.asarray(Image.open(os.path.join(C.SRC, "target.png")).convert("RGB"))
A = np.asarray(Image.open(os.path.join(C.SRC, "prop_alpha.png"))) > 0
v = (T * 0.35).astype(np.uint8)
v[A] = T[A]
Image.fromarray(v).save(os.path.join(mod, "props_own_pixels.png"))
shutil.copy(os.path.join(C.SRC, "shadow_k.png"), os.path.join(mod, "shadow_multipliers.png"))
print("ok")
