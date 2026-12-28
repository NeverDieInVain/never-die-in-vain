"""The picture the 3D hub has to reproduce: hub.png with the hub's two free-standing prop sprites drawn over it
where the game draws them (assets/lounge/hub/lobby.json "sprites": the JUKEBOX and the PEEPMASTER; feet at
`at`, h px tall, Sprite2D centred, offset up by half the texture: its bottom edge on the feet).
The hub_fronts.png overlay is a cut-out of hub.png itself (the table over seated laps): nothing to add.
Out: assets/lounge/hub3d/src/target.png
"""
import json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C


def build():
    base = Image.open(C.PICTURE).convert("RGBA")
    lay = json.load(open(C.LAYOUT_FILE)) if C.CFG.get("target_sprites") else {}
    for sp in lay.get("sprites", []):
        tex = Image.open(os.path.join(C.ROOT, sp["tex"].replace("res://", ""))).convert("RGBA")
        w, h = tex.size
        assert abs(sp["h"] - h) < 1e-6, "scaled sprite: not handled"
        # a centred Sprite2D at x: its left edge at x - w/2; a pixel shows the texel under its centre, so the
        # first column is ceil(x - w/2 - 0.5) (the PEEPMASTER, 99 wide at 1282: columns 1232..1330)
        left = int(np.ceil(sp["at"][0] - w / 2 - 0.5))
        top = int(round(sp["at"][1] - h))
        base.alpha_composite(tex, (left, top))
    out = base.convert("RGB")
    os.makedirs(C.SRC, exist_ok=True)
    out.save(os.path.join(C.SRC, "target.png"))
    return out


if __name__ == "__main__":
    build()
    print("target.png written")
