"""layout.json + shadows.json -> mesh_spec.json: the hub's objects as quads with their UV layout and textures.

Objects (what the .blend / glb / Godot scene hold, each separately movable where it should be):
  shell_<group>_a<k>   the room's fixed shell (walls, floor, stairs ...), atlas pages shell_atlas_<k> (painted from
                       src/shell.png: the hub with the furniture painted out)
  shell_void           the void round the building (texel for pixel)
  prop_<name>          each loose prop, its own texture prop_<name> (from the painting, with alpha), its origin at
                       the middle of its footprint on the floor; parented to set_<set> (an empty: the group it moves
                       with, e.g. the mess table and its chairs)
  shadow_<name>        that prop's soft shadow: quads 3 mm over the floor / wall under it, its own texture
                       shadow_<name> (a light multiplier), parented to the prop
Every quad gets its own rectangle of texels, sized from its projection so a nearest-filtered render from the solved
camera always lands on a texel baked from that very pixel (see texels()). Props' faces turned away from the camera
get full-size rectangles too (painted plausibly by the bake), so a moved or turned prop shows nothing missing.

UVs are glTF convention (0,0 = the image's top-left). Corner order p0 p1 p2 p3 -> local (u, v) (0,0) (1,0) (1,1)
(0,1); triangles (p0 p1 p2) and (p0 p2 p3).
"""
import json, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C
import quads as Q

OUTDIR = C.SRC
TEXEL_PX = 0.7
PAD = 2
ATLAS = 4096
CAMPOS = np.array([0.0, C.H, C.D])


def facing(q):
    """Turned toward the camera, or edge-on to it."""
    n = np.cross(q[1] - q[0], q[2] - q[0]) + np.cross(q[2] - q[0], q[3] - q[0])
    v = CAMPOS - q.mean(0)
    return np.linalg.norm(n) > 1e-12 and np.dot(n, v) > -1e-6 * np.linalg.norm(n) * np.linalg.norm(v)


def texels(q):
    """Texels along u and v such that the nearest texel centre is < 0.45 px off any pixel centre (projected
    0.5 (|dx/du| + |dx/dv|) <= 0.45 in x and in y, checked on a 7 x 7 grid over both triangles)."""
    P = C.project(q)
    lu = max(np.linalg.norm(P[1] - P[0]), np.linalg.norm(P[2] - P[3]))
    lv = max(np.linalg.norm(P[3] - P[0]), np.linalg.norm(P[2] - P[1]))
    nu, nv = max(2, int(np.ceil(lu / TEXEL_PX)) + 1), max(2, int(np.ceil(lv / TEXEL_PX)) + 1)
    worst = 0.0
    for u in np.linspace(0.02, 0.98, 7):
        for v in np.linspace(0.02, 0.98, 7):
            if v <= u:
                du, dv = q[1] - q[0], q[2] - q[1]
                X = q[0] + u * du + v * dv
            else:
                du, dv = q[2] - q[3], q[3] - q[0]
                X = q[0] + u * du + v * dv
            e = 1e-4
            J = np.c_[(C.project(X + e * du) - C.project(X - e * du))[0] / (2 * e),
                      (C.project(X + e * dv) - C.project(X - e * dv))[0] / (2 * e)]
            worst = max(worst, abs(J[0, 0]) / nu + abs(J[0, 1]) / nv, abs(J[1, 0]) / nu + abs(J[1, 1]) / nv)
    if worst > 0.9:
        k = worst / 0.9 * 1.02
        nu, nv = int(np.ceil(nu * k)), int(np.ceil(nv * k))
    return nu, nv


class Packer:
    """Shelf packing into width x height pages (height grows to `maxh`, then a new page)."""

    def __init__(self, width, maxh=ATLAS):
        self.w, self.maxh = width, maxh
        self.pages = [[0, 0, 0]]

    def place(self, w, h):
        w2, h2 = w + 2 * PAD, h + 2 * PAD
        assert w2 <= self.w and h2 <= self.maxh, (w, h)
        pg = self.pages[-1]
        if pg[0] + w2 > self.w:
            pg[1] += pg[2]
            pg[0], pg[2] = 0, 0
        if pg[1] + h2 > self.maxh:
            self.pages.append([0, 0, 0])
            pg = self.pages[-1]
        x, y = pg[0] + PAD, pg[1] + PAD
        pg[0] += w2
        pg[2] = max(pg[2], h2)
        return len(self.pages) - 1, x, y

    def heights(self):
        return [int(np.ceil((pg[1] + pg[2]) / 4.0) * 4) for pg in self.pages]


def pack(faces, width, prefix):
    """Assign rects in pages named prefix (one page) or prefix_<k>; returns [(name, (w, h))]."""
    order = sorted(range(len(faces)), key=lambda i: -faces[i]["size"][1])
    pk = Packer(width)
    for i in order:
        nu, nv = faces[i]["size"]
        page, x, y = pk.place(nu, nv)
        faces[i]["page"] = page
        faces[i]["rect"] = [x, y, nu, nv]
    hs = pk.heights()
    names = [prefix if len(hs) == 1 else "%s_%d" % (prefix, k) for k in range(len(hs))]
    for f in faces:
        x, y, nu, nv = f["rect"]
        W, Hh = width, hs[f["page"]]
        f["atlas"] = names[f.pop("page")]
        f["uv"] = [[x / W, y / Hh], [(x + nu) / W, y / Hh], [(x + nu) / W, (y + nv) / Hh], [x / W, (y + nv) / Hh]]
    return [(n, (width, h)) for n, h in zip(names, hs)]


def main():
    lay = Q.load_layout()
    sh = json.load(open(os.path.join(OUTDIR, "shadows.json")))
    qs = Q.quads(lay)
    shell, props, decals = [], {}, {}
    void = None
    for q in qs:
        c = q["corners"]
        f = {"name": "%s/%s" % (q["solid"], q["face"]), "corners": c.tolist(), "facing": bool(facing(c)),
             "prop": q["prop"], "set": q["set"], "face": q["face"]}
        if q["kind"] == "void":
            void = f
        elif q["kind"] == "prop":
            f["size"] = list(texels(c))  # (every face, even those turned away: painted plausibly by the bake)
            f["kind"] = "prop"
            props.setdefault(q["prop"], []).append(f)
        else:
            f["size"] = list(texels(c)) if f["facing"] else [2, 2]
            f["kind"] = "shell"
            f["group"] = q["group"]
            shell.append(f)
    for di, d in enumerate(sh["decals"]):
        c = np.array(d["corners"])
        decals.setdefault(d["prop"], []).append({"name": "shadow/%s/%s%.3f" % (d["prop"], d["plane"], d["offset"]), "corners": c.tolist(),
                                                 "facing": True, "prop": d["prop"], "kind": "shadow", "size": list(texels(c)),
                                                 "decal": di + 1})
    glows = {}  # (opt-in glow decals: shadows.py "glows", additive light on the floor, parented to their prop)
    for gi, g in enumerate(sh.get("glows", [])):
        c = np.array(g["corners"])
        glows.setdefault(g["prop"], []).append({"name": "glow/%s/%s%.3f" % (g["prop"], g["plane"], g["offset"]), "corners": c.tolist(),
                                                "facing": True, "prop": g["prop"], "kind": "glow", "size": list(texels(c)),
                                                "glow": gi + 1})
    atlases = []
    for n, s in pack(shell, ATLAS, "shell_atlas"):
        atlases.append({"name": n, "size": list(s), "kind": "shell"})
    for f in shell:
        f["object"] = "shell_%s_a%s" % (f["group"], f["atlas"].rsplit("_", 1)[-1] if f["atlas"] != "shell_atlas" else "0")
    origins, sets = {}, {}
    for p, fs in sorted(props.items()):
        allc = np.concatenate([np.array(f["corners"]) for f in fs])
        origins[p] = [float((allc[:, 0].min() + allc[:, 0].max()) / 2), float(allc[:, 1].min()), float((allc[:, 2].min() + allc[:, 2].max()) / 2)]
        sets.setdefault(fs[0]["set"], []).append(p)
        need = max(f["size"][0] for f in fs) + 2 * PAD
        width = int(2 ** np.ceil(np.log2(max(need, 64))))
        area = sum((f["size"][0] + 2 * PAD) * (f["size"][1] + 2 * PAD) for f in fs)
        width = max(width, int(2 ** np.ceil(np.log2(np.sqrt(area)))))
        for n, s in pack(fs, width, "prop_" + p):
            atlases.append({"name": n, "size": list(s), "kind": "prop"})
        for f in fs:
            f["object"] = "prop_" + p
    for p, fs in sorted(decals.items()):
        need = max(f["size"][0] for f in fs) + 2 * PAD
        area = sum((f["size"][0] + 2 * PAD) * (f["size"][1] + 2 * PAD) for f in fs)
        width = max(int(2 ** np.ceil(np.log2(max(need, 64)))), int(2 ** np.ceil(np.log2(np.sqrt(area)))))
        for n, s in pack(fs, width, "shadow_" + p):
            atlases.append({"name": n, "size": list(s), "kind": "shadow"})
        for f in fs:
            f["object"] = "shadow_" + p
    for p, fs in sorted(glows.items()):
        need = max(f["size"][0] for f in fs) + 2 * PAD
        area = sum((f["size"][0] + 2 * PAD) * (f["size"][1] + 2 * PAD) for f in fs)
        width = max(int(2 ** np.ceil(np.log2(max(need, 64)))), int(2 ** np.ceil(np.log2(np.sqrt(area)))))
        for n, s in pack(fs, width, "glow_" + p):
            atlases.append({"name": n, "size": list(s), "kind": "glow"})
        for f in fs:
            f["object"] = "glow_" + p
    void.update({"object": "shell_void", "kind": "void", "atlas": "void", "rect": [0, 0] + list(C.CAM["image"]), "size": list(C.CAM["image"]),
                 "uv": [[0, 1], [1, 1], [1, 0], [0, 0]]})  # corners: bottom-left, bottom-right, top-right, top-left
    atlases.append({"name": "void", "size": list(C.CAM["image"]), "kind": "void"})
    faces = shell + [f for p in sorted(props) for f in props[p]] + [f for p in sorted(decals) for f in decals[p]] + \
        [f for p in sorted(glows) for f in glows[p]] + [void]
    set_origin = {}
    for s, ps in sets.items():
        o = np.array([origins[p] for p in ps])
        set_origin[s] = [float(o[:, 0].mean()), float(o[:, 1].min()), float(o[:, 2].mean())]
    spec = {"atlases": atlases, "faces": faces, "texel_px": TEXEL_PX, "pad": PAD,
            "props": {p: {"origin": origins[p], "set": props[p][0]["set"]} for p in sorted(props)},
            "sets": set_origin, "shadows": sorted(decals)}
    if glows:
        spec["glows"] = sorted(glows)
    json.dump(spec, open(os.path.join(OUTDIR, "mesh_spec.json"), "w"))
    tot = sum(f["size"][0] * f["size"][1] for f in faces)
    print("faces %d, %d props, %d shadows, %d textures, texels %.2f M" % (len(faces), len(props), len(decals), len(atlases), tot / 1e6))


if __name__ == "__main__":
    main()
