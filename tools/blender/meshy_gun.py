"""The hand guns from the Developer's Meshy models (2026-11-05, GUNS below): the AMWS-21, the American assault rifle
(art-inbox/assaultcannon/AMWS-21.webp; AMWS-21_fulltriangle_tex.fbx: really a zip, unpacked to models-inbox/amws21/). (The
Type 87 Support went this way first; the Developer preferred it hand-built: v3_type87.py --variant=support.) A rigid part, so Meshy's
shape is kept (the head's rule, not the TSF bodies'): thinned to TRIS, unwrapped afresh, TEX px maps baked from the
full 300k mesh: its normals (the panel lines survive, the thinned surfaces shade flat) and a gunmetal paint (below),
Meshy's own colour kept only for the red sight, and a roughness / metal map.
(models-inbox/amws21/AMWS-21 split.fbx, the exploded parts: not used here, nothing on the gun moves separately yet.)

Frame: the rifle mesh frame as tools/blender/v3_type87.py's (Godot: -z the muzzle, y up, x right; rifle units,
MechModel.RIFLE_MESH_SCALE), sized by K; the grip's bottom at the origin (BOTTOM), its top WeaponMeshes.POINTS' grip.

Run: blender -b --python tools/blender/meshy_gun.py -- amws21 [--shots=<dir>]
Out: assets/tsf/v3/v3_amws21.glb (one mesh "rifle", UV-mapped, its material the albedo), assets/tsf/v3/v3_amws21_normal.png, v3_amws21_rm.png,
     assets/tsf/v3/src/v3_amws21.blend
"""
import bpy
import math
import os
import sys
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# steel: (forward of y, about z, within z): the bare barrels; soot: (muzzle y, z, within z, its fall-off); poly_z: below this
# the matt furniture (magazines, grip); marks: boxes (y0, y1, z0, z1) of light stencil on the flanks; ticks: one such row
GUNS = {
    "amws21": {"dir": "amws21", "stem": "Meshy_AI_Tactical_Rifle_20261105_texture", "K": 5.63, "bottom": (0.16, -0.12),  # (1.9 long -> the Type-87's 10.7 units)
               "steel": [(4.0, 1.75, 0.42), (4.37, 0.45, 0.5)], "soot": [(6.26, 1.75, 0.42, 0.55), (5.92, 0.45, 0.5, 0.5)], "poly_z": 0.32,
               "marks": [(0.6, 1.5, 1.15, 1.27), (-2.6, -1.3, 1.3, 1.38), (-2.6, -2.25, 1.05, 1.25)], "ticks": (1.7, 2.5, 1.15, 1.27)},
}
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
GUN = next((a for a in argv if not a.startswith("--")), "amws21")
CFG = GUNS[GUN]
IN = os.path.join(ROOT, "models-inbox", *CFG["dir"].split("/"))
SRC = os.path.join(IN, CFG["stem"] + ".fbx")
ALB = os.path.join(IN, CFG["stem"] + ".png")
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_%s.glb" % GUN)
K = CFG["K"]
BOTTOM = CFG["bottom"]  # the grip's bottom in Meshy's (x, z): the origin
TRIS = int(os.environ.get("GUN_TRIS", "6000"))
TEX = 1024
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
sc = bpy.context.scene
hi = [o for o in sc.objects if o.type == "MESH"][0]
for o in sc.objects:
    o.select_set(o == hi)
bpy.context.view_layer.objects.active = hi
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# Meshy's muzzle at -x, up +z -> Blender's +y forward (Godot -z), up +z; the grip's bottom to the origin; to size.
hi.data.transform(Matrix.Rotation(math.radians(-90.0), 4, "Z") @ Matrix.Scale(K, 4) @ Matrix.Translation((-BOTTOM[0], 0.0, -BOTTOM[1])))
hi.data.update()

# --- the low mesh ------------------------------------------------------------------------------------------
lo = hi.copy()
lo.data = hi.data.copy()
lo.name = lo.data.name = "rifle"
sc.collection.objects.link(lo)
for o in sc.objects:
    o.select_set(o == lo)
bpy.context.view_layer.objects.active = lo
md = lo.modifiers.new("c", "DECIMATE")
md.ratio = TRIS / max(1, sum(len(p.vertices) - 2 for p in lo.data.polygons))
bpy.ops.object.modifier_apply(modifier=md.name)
lo.data.materials.clear()
while lo.data.uv_layers:
    lo.data.uv_layers.remove(lo.data.uv_layers[0])
for ca in list(lo.data.color_attributes):
    lo.data.color_attributes.remove(ca)
lo.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.quads_convert_to_tris()
bpy.ops.uv.smart_project(angle_limit=math.radians(55.0), island_margin=0.004, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.shade_smooth()  # (all smooth: the normal map carries the hard edges)
tris = sum(len(p.vertices) - 2 for p in lo.data.polygons)

# --- the bake: the albedo, then AO, from the full mesh ----------------------------------------------------
himat = bpy.data.materials.new("hi")
himat.use_nodes = True
nt = himat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
out = nt.nodes.new("ShaderNodeOutputMaterial")
em = nt.nodes.new("ShaderNodeEmission")
tx = nt.nodes.new("ShaderNodeTexImage")
tx.image = bpy.data.images.load(ALB)
nt.links.new(tx.outputs[0], em.inputs["Color"])
nt.links.new(em.outputs[0], out.inputs["Surface"])
hi.data.materials.clear()
hi.data.materials.append(himat)
lomat = bpy.data.materials.new(GUN)
lomat.use_nodes = True
lo.data.materials.append(lomat)
target = lomat.node_tree.nodes.new("ShaderNodeTexImage")
lomat.node_tree.nodes.active = target
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 16
sc.world = bpy.data.worlds.new("w")
sc.world.light_settings.distance = 0.5
for o in sc.objects:
    o.select_set(o in (hi, lo))
bpy.context.view_layer.objects.active = lo
bk = sc.render.bake
bk.use_selected_to_active = True
bk.cage_extrusion = 0.06
bk.max_ray_distance = 0.2
bk.margin = 6


def bake(kind):
    img = bpy.data.images.new("bake_" + kind, TEX, TEX, alpha=False, float_buffer=True)
    target.image = img
    bpy.ops.object.bake(type=kind)
    return np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)


def emit_from(socket):
    nt.links.new(socket, em.inputs["Color"])


# (the maps from the full mesh: the colour, its curvature, each texel's place on the gun; AO and normals)
emit_from(tx.outputs[0])
E = bake("EMIT")
geo = nt.nodes.new("ShaderNodeNewGeometry")
emit_from(geo.outputs["Pointiness"])
P = bake("EMIT")[..., 0]
tc = nt.nodes.new("ShaderNodeTexCoord")
va = nt.nodes.new("ShaderNodeVectorMath")
va.operation = "SCALE"
va.inputs["Scale"].default_value = 0.05
vb = nt.nodes.new("ShaderNodeVectorMath")
vb.operation = "ADD"
vb.inputs[1].default_value = (0.5, 0.5, 0.5)
nt.links.new(tc.outputs["Object"], va.inputs[0])
nt.links.new(va.outputs[0], vb.inputs[0])
emit_from(vb.outputs[0])
XYZ = (bake("EMIT")[..., :3] - 0.5) / 0.05  # (Blender's frame: y forward along the gun (Godot -z), z up)
A = bake("AO")[..., 0]
N = bake("NORMAL")
nimg = bpy.data.images.new(GUN + "_normal", TEX, TEX, alpha=False)
nimg.colorspace_settings.name = "Non-Color"
nimg.pixels[:] = N.reshape(-1)
nimg.filepath_raw = os.path.join(os.path.dirname(OUT), "v3_%s_normal.png" % GUN)
nimg.file_format = "PNG"
nimg.save()


# --- The paint (the Developer 2026-11-05: "they look a bit plastic and fake with their meshy texture"): Meshy's colour
# only kept for the red sight; a cool gunmetal over the body, worn bright on the raised edges, grime in the seams
# and AO, soft blotches, fine scratches along the gun, soot at the muzzles, a few stencils; the barrels bare steel.
def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def vnoise(p, seed=1):
    """Value noise at points p (..., 3), 0..1."""
    i_ = np.floor(p).astype(np.int64)
    f = p - i_
    f = f * f * (3.0 - 2.0 * f)

    def h(dx, dy, dz):
        k = (i_[..., 0] + dx) * 73856093 ^ (i_[..., 1] + dy) * 19349663 ^ (i_[..., 2] + dz) * 83492791 ^ seed * 4256249
        k = (k ^ (k >> 13)) * 1274126177 & 0x7fffffff
        return ((k ^ (k >> 16)) & 0xffff) / 65535.0
    x0 = h(0, 0, 0) * (1 - f[..., 0]) + h(1, 0, 0) * f[..., 0]
    x1 = h(0, 1, 0) * (1 - f[..., 0]) + h(1, 1, 0) * f[..., 0]
    x2 = h(0, 0, 1) * (1 - f[..., 0]) + h(1, 0, 1) * f[..., 0]
    x3 = h(0, 1, 1) * (1 - f[..., 0]) + h(1, 1, 1) * f[..., 0]
    y0 = x0 * (1 - f[..., 1]) + x1 * f[..., 1]
    y1 = x2 * (1 - f[..., 1]) + x3 * f[..., 1]
    return y0 * (1 - f[..., 2]) + y1 * f[..., 2]


def fbm(p, seed=1, n=4):
    out = np.zeros(p.shape[:-1])
    amp, tot = 1.0, 0.0
    for k in range(n):
        out += vnoise(p * (2.0 ** k), seed + k) * amp
        tot += amp
        amp *= 0.5
    return out / tot


x, y, z = XYZ[..., 0], XYZ[..., 1], XYZ[..., 2]
Pv = np.nan_to_num(P)
lum = E[..., 0] * 0.3 + E[..., 1] * 0.59 + E[..., 2] * 0.11
sat = E[..., 0] - np.maximum(E[..., 1], E[..., 2])
sight = sstep(0.05, 0.14, sat)  # (the red panel)
form = np.clip(lum / max(float(np.median(lum[lum > 0.001])) if (lum > 0.001).any() else 1.0, 1e-3), 0.55, 1.5)[..., None]  # (Meshy's tone: only its shading detail)
form = 1.0 + (form - 1.0) * CFG.get("form_k", 1.0)  # (a gun whose Meshy colour is mottled: less of it)
blotch = fbm(XYZ * 0.9, 3)
fine = fbm(XYZ * 7.0, 11, 3)
scr = fbm(XYZ * np.array([26.0, 1.4, 26.0]), 21, 2)  # (long along the gun)
scratch = sstep(0.68, 0.76, scr) * sstep(0.45, 0.6, fbm(XYZ * 1.6, 31, 2))
chips = sstep(0.34, 0.6, fbm(XYZ * 5.0, 41, 3))
_on = Pv[Pv > 0.05]  # (the curvature's range on this mesh: the texels off the gun are 0)
_p50, _p85, _p97, _p15, _p3 = (float(np.percentile(_on, q)) for q in (50, 85, 97, 15, 3))
convex = sstep(_p85, _p97, Pv)
concave = sstep(_p15, _p3, Pv) * (Pv > 0.05)
wear = np.clip(convex * chips + scratch * 0.55, 0.0, 1.0)
grime = np.clip(concave * 0.7 + (1.0 - A) * 0.9, 0.0, 1.0) * (0.65 + 0.35 * fine)
# the pieces: the bare barrels (upper the main gun, lower the 120 mm's), the polymer furniture below the receiver
steel = np.zeros_like(y)
for y0, zc, zr in CFG["steel"]:
    steel = np.maximum(steel, sstep(y0 - 0.05, y0 + 0.05, y) * (np.abs(z - zc) < zr))
poly = (z < CFG["poly_z"]) * (1.0 - steel)
soot = np.zeros_like(y)
for my, zc, zr, fall in CFG["soot"]:
    soot = np.maximum(soot, np.exp(-np.maximum(my - y, 0.0) / fall) * (np.abs(z - zc) < zr))
soot = np.clip(soot, 0.0, 1.0)
GUNMETAL = np.array([0.044, 0.050, 0.070])
POLY = np.array([0.024, 0.026, 0.032])
STEEL = np.array([0.15, 0.15, 0.16])
WORN = np.array([0.34, 0.34, 0.36])
col = GUNMETAL * form
col = col * (1.0 - poly[..., None]) + POLY * form * poly[..., None]
col = col * (1.0 - steel[..., None]) + STEEL * (0.8 + 0.4 * fine[..., None]) * steel[..., None]
col = col * (0.72 + 0.56 * blotch[..., None])
col = col + (WORN - col) * (wear * (1.0 - 0.6 * poly))[..., None] * 0.8
# the stencils: small generic light marks (no lettering: the left gun's a mirror image), on the receiver's and stock's flanks
stencil = (np.abs(x) > 0.22).astype(np.float32)
marks = np.zeros_like(y, dtype=bool)
for y0, y1, z0, z1 in CFG["marks"]:  # (a data bar, a thin line, a plate)
    marks |= (y > y0) & (y < y1) & (z > z0) & (z < z1)
_t = CFG["ticks"]
ticks = (y > _t[0]) & (y < _t[1]) & (z > _t[2]) & (z < _t[3]) & (np.mod(y, 0.16) < 0.08)
mark = (marks | ticks) * stencil * (1.0 - sstep(0.55, 0.8, fbm(XYZ * 9.0, 51, 2)) * 0.6)
col = col + (np.array([0.42, 0.42, 0.40]) - col) * mark[..., None] * 0.85
col = col * (1.0 - grime[..., None] * 0.62)
col = col * (1.0 - soot[..., None] * 0.88)
col = col * (1.0 - sight[..., None]) + E[..., :3] * (0.45 + 0.55 * A[..., None]) * sight[..., None]
covered = (lum > 0.0005) | (np.abs(x) + np.abs(y) + np.abs(z) > 0.01)
F = np.ones((TEX, TEX, 4), dtype=np.float32)
F[..., :3] = np.clip(col, 0.0, 1.0)
F[..., :3] = np.where(F[..., :3] <= 0.0031308, F[..., :3] * 12.92, 1.055 * np.power(F[..., :3], 1 / 2.4) - 0.055)  # (linear -> sRGB)
alb = bpy.data.images.new(GUN + "_albedo", TEX, TEX, alpha=False)
alb.pixels[:] = F.reshape(-1)
alb.filepath_raw = os.path.join(os.path.dirname(OUT), "src", "v3_%s_albedo.png" % GUN)
alb.file_format = "PNG"
alb.save()
target.image = alb
pb = next(n for n in lomat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
lomat.node_tree.links.new(target.outputs[0], pb.inputs["Base Color"])
# roughness (R) and metal (G): the paint's satin, worn edges and the barrels' bare steel uneven; the furniture matt
rough = 0.62 + 0.2 * blotch + 0.1 * fine
rough = rough * (1.0 - steel) + (0.36 + 0.34 * fbm(XYZ * 3.0, 61, 3)) * steel
rough = rough * (1.0 - poly) + (0.82 + 0.1 * fine) * poly
rough = rough * (1.0 - wear * 0.45) + grime * 0.2 + soot * 0.4
metal = 0.3 * (1.0 - poly) + 0.04 * poly
metal = metal * (1.0 - steel) + 0.75 * steel
metal = metal + (0.85 - metal) * wear * (1.0 - 0.6 * poly)
metal = metal * (1.0 - soot * 0.7) * (1.0 - mark * 0.8)
rm = np.ones((TEX, TEX, 4), dtype=np.float32)
rm[..., 0], rm[..., 1], rm[..., 2] = np.clip(rough, 0.05, 1.0), np.clip(metal, 0.0, 1.0), 0.0
rimg = bpy.data.images.new(GUN + "_rm", TEX, TEX, alpha=False)
rimg.colorspace_settings.name = "Non-Color"
rimg.pixels[:] = rm.reshape(-1)
rimg.filepath_raw = os.path.join(os.path.dirname(OUT), "v3_%s_rm.png" % GUN)
rimg.file_format = "PNG"
rimg.save()
print("GUN pointiness %.3f..%.3f median %.3f; wear %.2f grime %.2f" % (float(np.percentile(Pv, 1)), float(np.percentile(Pv, 99)), float(np.median(Pv)), float(wear.mean()), float(grime.mean())))

bpy.data.objects.remove(hi)
for o in sc.objects:
    o.select_set(o == lo)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "src", "v3_%s.blend" % GUN))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_normals=True, export_tangents=True, export_materials="EXPORT")
vs = [v.co for v in lo.data.vertices]
print("GUN: %s (%d triangles) bounds %s .. %s" % (OUT, tris, [round(min(v[k] for v in vs), 2) for k in range(3)], [round(max(v[k] for v in vs), 2) for k in range(3)]))

if shots:
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.6, 0.6, 0.6)
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 12.5
    os.makedirs(shots, exist_ok=True)
    c = Vector((0.0, 0.9, 1.0))
    for name, d in (("side", (20, 0, 0)), ("other", (-20, 0, 0)), ("quarter", (14, 12, 7)), ("rearq", (-14, -12, 7))):
        cam.location = c + Vector(d)
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = shots.replace(chr(92), "/") + "/gun_%s.png" % name
        bpy.ops.render.render(write_still=True)
