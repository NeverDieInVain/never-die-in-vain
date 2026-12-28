"""Shell repair: small dark spots GPT left in its paint (round 3: the two faint dots on the central floor where the mess
table's shadow was). Each spot is inpainted from the floor round it in src/shell_gpt.png; with the props in place the
table's shadow decal (k = painting / bare room) then carries that darkness, so the composite is unchanged.
usage: python tools/hub3d/shell_spots.py"""
import os, sys
import numpy as np
import cv2
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

SPOTS = [(685, 607, 13), (847, 607, 13)]  # (x, y, radius) picture px

p = os.path.join(C.SRC, "shell_gpt.png")
G = np.asarray(Image.open(p).convert("RGB")).copy()
m = np.zeros(G.shape[:2], np.uint8)
for x, y, r in SPOTS:
    cv2.circle(m, (x, y), r, 255, -1)
G = cv2.inpaint(G, m, 5, cv2.INPAINT_TELEA)
Image.fromarray(G).save(p)
Image.fromarray(m).save(os.path.join(C.SRC, "shell_spots_mask.png"))  # (shadows.py treats these as painted holes)
print("spots cleaned:", len(SPOTS))
