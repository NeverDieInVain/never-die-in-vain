"""Bake one BoZo Anime Pack preset's colours into plain albedo PNGs, plus a parts.json for build_preset.py.

The pack's Unity shader (BSMC_ClothesCustom) colours each piece at runtime:
  set1 = D.r*C1 + D.g*C2 + D.b*C3, set2 = same with C4..C6, set3 = C7..C9
  the ID mask then picks a set: green -> set2, blue -> set3, otherwise set1.
Here that is done once, offline, with the preset's colours.

usage: python -I tools/bozo/bake_preset.py <PresetName>   (e.g. Jackal)
out:   models-inbox/bozo_anime_pack/_baked/<preset>/  (gitignored; build_preset.py reads it)
"""
import json, os, re, sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, "models-inbox", "bozo_anime_pack", "BoZo_StylizedModularCharacters")
O = os.path.join(PACK, "Outfits")

# preset outfit id -> (fbx, diffuse, id mask or None). Pieces not listed (pupils, eye shine,
# socks, spats, make-up, freckles) are texture layers in Unity, not meshes, and are skipped.
PIECES = {
    "Head/Head_AnimeYoung": ("Common/BSMC_Head/Head_AnimeYoung/Head_AnimeYoung.fbx", "Common/BSMC_Head/Head_AnimeYoung/Head_AnimeYoung_D.png", "Common/BSMC_Head/Head_AnimeYoung/Head_AnimeYoung_ID.png"),
    "Body/Body_BasicBody": ("Common/Body/Body_BasicBodyV2/Body_BasicBodyV2.fbx", "Common/Body/Body_BasicBodyV2/Body_NewBasicBody_D.png", "Common/Body/Body_BasicBodyV2/BasicBody_ID.png"),
    "Body/Body_AnimeBasic": ("Common/Body/Body_BasicBodyV2/Body_BasicBodyV2.fbx", "Common/Body/Body_BasicBodyV2/Body_NewBasicBody_D.png", "Common/Body/Body_BasicBodyV2/BasicBody_ID.png"),
    "Eyes/Eyes_AnimeBasic": ("Common/Eyes/Eyes_AnimeBasic/Eyes_AnimeBasic.fbx", "Common/Eyes/Eyes_AnimeBasic/Eyes_01.png", None),
    "EyeLashes/EyeLashes_ShortLashes": ("Common/EyeLashes/EyeLashes_ShortLashes/EyeLashes_ShortLashes.fbx", "Common/EyeLashes/EyeLashes_ShortLashes/Eyelashes_ShortEyelashes.png", None),
    "EyeBrows/Brows_ThickBrows": ("Anime/Brows/EyeBrows_ThickBrow.fbx", "Anime/Brows/EyeBrows_ThickBrows.png", None),
}
COVER = {  # prefab cover tag -> body mesh it hides
    "CoverBack": "back", "CoverShoulders": "shoulders", "CoverUpperArms": "upperarms",
    "CoverLowerArms": "lowerarms", "CoverStomach": "waist", "CoverChest": "chest", "CoverHips": "hips",
    "CoverFeet": "feet", "CoverAnkles": "ankles", "CoverNeck": "neck", "CoverWrists": "wrists",
    "CoverHands": "hands", "CoverUpperLegs": "upperlegs", "CoverLowerLegs": "lowerlegs",
}


def find_piece(outfit):
    if outfit in PIECES:
        return PIECES[outfit]
    kind, name = outfit.split("/")
    folder = os.path.join(O, "Anime", {"EyeBrows": "Brows"}.get(kind, kind), name)
    if not os.path.isdir(folder):
        return None
    files = os.listdir(folder)
    fbx = [f for f in files if f.endswith(".fbx")]
    d = [f for f in files if f.endswith("_D.png")]
    idm = [f for f in files if f.endswith("_ID.png")]
    if not fbx or not d:
        return None
    pick = lambda fs: next((f for f in fs if f.lower().startswith(name.lower().split("_", 1)[1].lower()[:4])), fs[0])
    rel = lambda f: os.path.relpath(os.path.join(folder, f), O).replace("\\", "/")
    fbx_f = next((f for f in fbx if f[:-4] == name), fbx[0])
    return rel(fbx_f), rel(d[0]), rel(idm[0]) if idm else None


def cover_tags(outfit):
    p = os.path.join(PACK, "Prefabs", "Anime", "Resources", outfit + ".prefab")
    if not os.path.exists(p):
        return []
    txt = open(p, encoding="utf-8").read()
    m = re.search(r"\n  tags:\n((?:  - .*\n)*)", txt)
    return re.findall(r"  - (\S+)", m.group(1)) if m else []


def read_preset(name):
    txt = open(os.path.join(PACK, "CustomCharacters", "Resources", "Anime", name + ".asset"), encoding="utf-8").read()
    out = []
    for block in txt.split("    - outfit: ")[1:]:
        outfit = block.split("\n", 1)[0].strip()
        cols = re.findall(r"\{r: ([-\d.e]+), g: ([-\d.e]+), b: ([-\d.e]+), a: [-\d.e]+\}", block.split("decal:", 1)[0])
        out.append((outfit, [tuple(float(c) for c in rgb) for rgb in cols[:9]]))
    return out


def bake(d_path, id_path, colors):
    d = np.asarray(Image.open(os.path.join(O, d_path)).convert("RGBA"), dtype=np.float32) / 255.0
    c = np.array((colors + [(1, 1, 1)] * 9)[:9], dtype=np.float32)  # Unity serialises colours as sRGB
    d = d.copy()
    d[..., :3] /= np.maximum(d[..., :3].sum(-1, keepdims=True), 1.0)  # skin maps' weights overlap past 100%
    sets = [d[..., 0:1] * c[i] + d[..., 1:2] * c[i + 1] + d[..., 2:3] * c[i + 2] for i in (0, 3, 6)]
    rgb = sets[0]
    if id_path:
        idm = np.asarray(Image.open(os.path.join(O, id_path)).convert("RGBA").resize(d.shape[1::-1]), dtype=np.float32) / 255.0
        rgb = rgb + (sets[1] - rgb) * idm[..., 1:2]
        rgb = rgb + (sets[2] - rgb) * idm[..., 2:3]
    a = d[..., 3:4]
    if "Eyes" in d_path:  # the eye shader: iris over white sclera, then pupil and shine overlays
        rgb = rgb * a + (1 - a)
        yy, xx = np.mgrid[0:d.shape[0], 0:d.shape[1]] * (2048.0 / d.shape[0])
        pupil = np.clip(1.5 - np.hypot((xx - 1115) / 26, (yy - 895) / 48) * 1.5, 0, 1)[..., None]
        rgb = rgb * (1 - pupil)
        rgb[xx > 1205] = 1.0  # the texture's spare sample dot beside the iris
        # double-round shine (the pack's overlay is offset in-shader, so drawn here)
        shine = np.maximum(np.clip(1.5 - np.hypot((xx - 1080) / 17, (yy - 835) / 22) * 1.5, 0, 1),
                           np.clip(1.5 - np.hypot((xx - 1150) / 8, (yy - 955) / 9) * 1.5, 0, 1))[..., None]
        rgb = rgb * (1 - shine) + shine
        a = np.ones_like(a)
    return Image.fromarray((np.clip(np.concatenate([rgb, a], -1), 0, 1) * 255).astype(np.uint8), "RGBA")


def main():
    preset = sys.argv[1]
    out = os.path.join(ROOT, "models-inbox", "bozo_anime_pack", "_baked", preset.lower())
    os.makedirs(out, exist_ok=True)
    parts, hidden, skipped = [], set(), []
    for outfit, colors in read_preset(preset):
        piece = find_piece(outfit)
        if not piece:
            skipped.append(outfit)
            continue
        fbx, d, idm = piece
        tex = os.path.join(out, outfit.replace("/", "__") + ".png")
        bake(d, idm, colors).save(tex)
        hidden.update(COVER[t] for t in cover_tags(outfit) if t in COVER)
        parts.append({"outfit": outfit, "fbx": os.path.join(O, fbx), "texture": tex,
                      "body": outfit.startswith("Body/")})
    json.dump({"preset": preset, "parts": parts, "hide_body": sorted(hidden)},
              open(os.path.join(out, "parts.json"), "w"), indent=1)
    print("baked", len(parts), "pieces; hides", sorted(hidden), "; skipped", skipped)


if __name__ == "__main__":
    main()
