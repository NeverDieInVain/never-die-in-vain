"""After `HUB3D_ROOM=office python tools/hub3d/dress.py finish`: the removed bookcase's top end, which the cabinets'
texture carried (they stood in front of it in the painting), back to the bare wall (the undressed build's clean shell)
in the dressed picture. Then build_all.py.
usage: python tools/hub3d/rooms/office_dress_fix.py"""
import numpy as np
from PIL import Image

p = "assets/lounge/office_dressed.png"
A = np.asarray(Image.open(p).convert("RGB")).copy()
S = np.asarray(Image.open("assets/lounge/rooms3d/office/src/dress/orig/shell.png").convert("RGB"))
A[388:462, 186:215] = S[388:462, 186:215]
Image.fromarray(A).save(p)
print("office_dressed.png: the bookcase's remnant by the cabinets cleaned")
