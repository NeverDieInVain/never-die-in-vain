"""Builds the game's characters from scratch in Blender, on the animation rig (Quaternius UAL,
53 bones), as one low-poly mesh each - made for crowds.

  blender -b --python tools/blender/build_character.py -- [--only silencer,guard]

Every character is a list of parts (see KITS): tapered limb segments, ellipsoids, bevelled boxes
and plates, each fixed to a rig bone and given a colour. The script builds them in the rig's rest
(T) pose, blends skin weights across elbows, knees and the spine so joints bend smoothly, bakes
the colours into the vertices and uses two shared materials (matte cloth, glossy armour), then
exports assets/characters/built/<name>.glb with the rig. The animation clips play on it as-is.

Coordinates for offsets are in the rest pose, in metres: x = the character's left, y = back
(negative is the front), z = up. Change a kit and re-run to edit a character, or open the .glb.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RIG_FILE = os.path.join(ROOT, "assets", "characters", "ual.glb")
OUT_DIR = os.path.join(ROOT, "assets", "characters", "built")

# --- Palette ----------------------------------------------------------------
RED = (0.6, 0.055, 0.045)
RED_LIGHT = (0.75, 0.09, 0.07)
RED_DARK = (0.24, 0.025, 0.02)
UNDERSUIT = (0.07, 0.065, 0.07)
VISOR = (0.02, 0.02, 0.025)
STEEL = (0.42, 0.46, 0.53)
STEEL_LIGHT = (0.55, 0.59, 0.66)
NAVY = (0.08, 0.1, 0.16)
WHITE = (0.86, 0.86, 0.84)
BLACK = (0.03, 0.03, 0.035)
CHARCOAL = (0.16, 0.16, 0.17)
SKIN = (0.76, 0.55, 0.42)
LIP = (0.55, 0.32, 0.27)
YELLOW = (0.84, 0.58, 0.09)
YELLOW_DARK = (0.55, 0.36, 0.05)
BROWN = (0.28, 0.17, 0.09)
LEATHER = (0.18, 0.1, 0.05)
GREY_HAIR = (0.66, 0.66, 0.68)
GOLD = (0.75, 0.55, 0.18)


def figure(skin, suit, boots, gloves):
    """The base body every character starts from: smooth limbs, torso, neck and head."""
    return [
        ("blob", "DEF-hips", (0, 0.015, 0.02), (0.17, 0.12, 0.11), suit, "cloth"),
        ("seg", "DEF-spine.001", 0.135, 0.14, suit, "cloth", {"flat": 0.7}),
        ("seg", "DEF-spine.002", 0.14, 0.16, suit, "cloth", {"flat": 0.68}),
        ("seg", "DEF-spine.003", 0.165, 0.15, suit, "cloth", {"flat": 0.66}),
        ("seg", "DEF-neck", 0.052, 0.048, skin, "cloth"),
        ("blob", "DEF-head", (0, 0.005, 0.085), (0.088, 0.1, 0.11), skin, "cloth"),
        ("blob", "DEF-shoulder.L", (0.07, 0, 0.0), (0.075, 0.07, 0.065), suit, "cloth"),
        ("blob", "DEF-shoulder.R", (-0.07, 0, 0.0), (0.075, 0.07, 0.065), suit, "cloth"),
        ("seg", "DEF-upper_arm.L", 0.058, 0.047, suit, "cloth"),
        ("seg", "DEF-upper_arm.R", 0.058, 0.047, suit, "cloth"),
        ("seg", "DEF-forearm.L", 0.048, 0.038, suit, "cloth"),
        ("seg", "DEF-forearm.R", 0.048, 0.038, suit, "cloth"),
        ("hand", "DEF-hand.L", gloves),
        ("hand", "DEF-hand.R", gloves),
        ("seg", "DEF-thigh.L", 0.082, 0.058, suit, "cloth"),
        ("seg", "DEF-thigh.R", 0.082, 0.058, suit, "cloth"),
        ("seg", "DEF-shin.L", 0.058, 0.044, suit, "cloth"),
        ("seg", "DEF-shin.R", 0.058, 0.044, suit, "cloth"),
        ("boot", "DEF-foot.L", boots),
        ("boot", "DEF-foot.R", boots),
    ]


def face(skin, hair=None, brow=BROWN):
    """Eyes, brows, nose and mouth for a bare head (and hair, if any)."""
    parts = [
        ("box", "DEF-head", (0.032, -0.095, 0.1), (0.02, 0.01, 0.01), BLACK, "cloth"),  # eyes
        ("box", "DEF-head", (-0.032, -0.095, 0.1), (0.02, 0.01, 0.01), BLACK, "cloth"),
        ("box", "DEF-head", (0.032, -0.097, 0.117), (0.028, 0.01, 0.007), brow, "cloth"),  # brows
        ("box", "DEF-head", (-0.032, -0.097, 0.117), (0.028, 0.01, 0.007), brow, "cloth"),
        ("box", "DEF-head", (0, -0.105, 0.078), (0.018, 0.02, 0.035), skin, "cloth"),  # nose
        ("box", "DEF-head", (0, -0.094, 0.045), (0.035, 0.01, 0.008), LIP, "cloth"),  # mouth
        ("blob", "DEF-head", (0.088, 0.0, 0.085), (0.012, 0.02, 0.028), skin, "cloth"),  # ears
        ("blob", "DEF-head", (-0.088, 0.0, 0.085), (0.012, 0.02, 0.028), skin, "cloth"),
    ]
    if hair:
        parts.append(("blob", "DEF-head", (0, 0.018, 0.13), (0.094, 0.1, 0.075), hair, "cloth"))
    return parts


def pair(kind, bone, offset, size, color, mat, opt=None):
    """The same part on the left and right (offset is for the left; x is mirrored)."""
    right = bone.replace(".L", ".R")
    p = [(kind, bone, offset, size, color, mat)]
    q = [(kind, right, (-offset[0],) + tuple(offset[1:]), size, color, mat)]
    if opt:
        p[0] += (opt,)
        q[0] += (opt,)
    return p + q


KITS = {}

# The Silencer: layered crimson armour over a black undersuit, helmet with a black faceplate.
KITS["silencer"] = (
    figure(SKIN, UNDERSUIT, RED_DARK, CHARCOAL)
    + [
        ("blob", "DEF-head", (0, 0.008, 0.095), (0.118, 0.128, 0.13), RED, "armour"),  # helmet
        ("plate", "DEF-head", (0, -0.1, 0.075), (0.15, 0.04, 0.09), VISOR, "armour"),  # faceplate
        ("plate", "DEF-head", (0, -0.124, 0.098), (0.13, 0.012, 0.022), (0.5, 0.04, 0.03), "armour"),  # visor glint line
        ("plate", "DEF-spine.003", (0, -0.03, 0.06), (0.34, 0.24, 0.22), RED, "armour"),  # chest
        ("plate", "DEF-spine.003", (0, -0.155, 0.08), (0.2, 0.02, 0.12), RED_LIGHT, "armour"),  # sternum ridge
        ("plate", "DEF-spine.002", (0, -0.02, 0.0), (0.3, 0.22, 0.1), RED_DARK, "armour"),  # abdomen
        ("plate", "DEF-spine.001", (0, 0.0, -0.03), (0.32, 0.23, 0.06), BLACK, "cloth"),  # belt
        ("plate", "DEF-spine.001", (0.11, -0.115, -0.03), (0.06, 0.04, 0.07), LEATHER, "cloth"),  # pouches
        ("plate", "DEF-spine.001", (-0.11, -0.115, -0.03), (0.06, 0.04, 0.07), LEATHER, "cloth"),
        ("plate", "DEF-spine.003", (0, 0.13, 0.04), (0.24, 0.07, 0.24), RED_DARK, "armour"),  # back unit
    ]
    + pair("blob", "DEF-upper_arm.L", (0.025, 0, 0.035), (0.1, 0.105, 0.075), RED, "armour")  # pauldrons
    + pair("blob", "DEF-upper_arm.L", (0.045, 0, 0.055), (0.075, 0.08, 0.04), RED_LIGHT, "armour")
    + pair("plate", "DEF-forearm.L", (0.13, 0, 0.0), (0.16, 0.1, 0.095), RED, "armour")  # vambraces
    + pair("plate", "DEF-thigh.L", (0, -0.02, -0.16), (0.13, 0.12, 0.2), RED, "armour")  # thigh plates
    + pair("blob", "DEF-shin.L", (0, -0.05, -0.02), (0.06, 0.04, 0.06), RED_LIGHT, "armour")  # knee caps
    + pair("plate", "DEF-shin.L", (0, -0.02, -0.2), (0.11, 0.11, 0.22), RED, "armour")  # greaves
)

# WEC guard: blue-grey plate over a navy fatigue suit, white helmet with a black visor.
KITS["guard"] = (
    figure(SKIN, NAVY, BLACK, BLACK)
    + [
        ("blob", "DEF-head", (0, 0.01, 0.1), (0.118, 0.125, 0.125), WHITE, "armour"),  # helmet
        ("plate", "DEF-head", (0, -0.103, 0.085), (0.17, 0.03, 0.06), VISOR, "armour"),  # visor
        ("plate", "DEF-head", (0, -0.085, 0.03), (0.11, 0.03, 0.04), CHARCOAL, "cloth"),  # respirator
        ("plate", "DEF-spine.003", (0, -0.03, 0.06), (0.33, 0.23, 0.21), STEEL, "armour"),  # chest
        ("plate", "DEF-spine.003", (0, -0.15, 0.1), (0.16, 0.02, 0.06), STEEL_LIGHT, "armour"),  # chest band
        ("plate", "DEF-spine.002", (0, -0.02, 0.0), (0.29, 0.21, 0.09), STEEL, "armour"),
        ("plate", "DEF-spine.001", (0, 0.0, -0.03), (0.31, 0.22, 0.055), BLACK, "cloth"),  # belt
        ("plate", "DEF-spine.001", (0.08, -0.115, -0.04), (0.05, 0.035, 0.07), BLACK, "cloth"),  # mag pouches
        ("plate", "DEF-spine.001", (0.0, -0.115, -0.04), (0.05, 0.035, 0.07), BLACK, "cloth"),
    ]
    + pair("blob", "DEF-upper_arm.L", (0.02, 0, 0.03), (0.085, 0.09, 0.06), STEEL, "armour")
    + pair("blob", "DEF-shin.L", (0, -0.05, -0.02), (0.055, 0.04, 0.055), STEEL, "armour")  # knee pads
    + pair("plate", "DEF-shin.L", (0, -0.03, -0.24), (0.1, 0.09, 0.16), STEEL, "armour")  # shin guards
)

# Technician: yellow work suit, tool belt, goggles up on the forehead.
KITS["tech"] = (
    figure(SKIN, YELLOW, BROWN, CHARCOAL)
    + face(SKIN, hair=BROWN)
    + [
        ("plate", "DEF-spine.003", (0, -0.12, 0.08), (0.12, 0.03, 0.12), YELLOW_DARK, "cloth"),  # chest pocket flap
        ("plate", "DEF-spine.003", (0, -0.02, 0.17), (0.2, 0.18, 0.04), YELLOW_DARK, "cloth"),  # collar
        ("plate", "DEF-spine.001", (0, 0.0, -0.03), (0.31, 0.22, 0.05), LEATHER, "cloth"),  # tool belt
        ("plate", "DEF-spine.001", (0.12, -0.1, -0.06), (0.06, 0.05, 0.09), LEATHER, "cloth"),
        ("plate", "DEF-spine.001", (-0.13, -0.05, -0.06), (0.04, 0.08, 0.1), CHARCOAL, "armour"),  # tool
        ("plate", "DEF-head", (0, -0.035, 0.16), (0.19, 0.18, 0.025), BLACK, "cloth"),  # goggle strap
        ("blob", "DEF-head", (0.03, -0.098, 0.158), (0.026, 0.02, 0.022), CHARCOAL, "armour"),  # goggles
        ("blob", "DEF-head", (-0.03, -0.098, 0.158), (0.026, 0.02, 0.022), CHARCOAL, "armour"),
    ]
)

# Reginald: tailcoat with tails, dove-grey waistcoat, starched shirt, bow tie, white gloves,
# polished shoes, silver hair and a stern moustache.
KITS["butler"] = (
    figure(SKIN, BLACK, BLACK, WHITE)
    + face(SKIN, hair=GREY_HAIR, brow=GREY_HAIR)
    + [
        ("plate", "DEF-head", (0, -0.1, 0.062), (0.05, 0.012, 0.012), GREY_HAIR, "cloth"),  # moustache
        ("plate", "DEF-spine.003", (0, -0.03, 0.05), (0.33, 0.22, 0.22), BLACK, "cloth"),  # coat body
        ("plate", "DEF-spine.003", (0, -0.14, 0.05), (0.14, 0.02, 0.2), (0.45, 0.45, 0.47), "cloth"),  # waistcoat
        ("plate", "DEF-spine.003", (0, -0.152, 0.12), (0.07, 0.01, 0.12), WHITE, "cloth"),  # shirt front
        ("plate", "DEF-spine.003", (0, -0.11, 0.18), (0.13, 0.06, 0.035), WHITE, "cloth"),  # collar
        ("plate", "DEF-spine.003", (0, -0.16, 0.165), (0.08, 0.015, 0.025), BLACK, "cloth"),  # bow tie
        ("plate", "DEF-spine.003", (0.06, -0.155, 0.0), (0.015, 0.01, 0.015), GOLD, "armour"),  # buttons
        ("plate", "DEF-spine.003", (-0.06, -0.155, 0.0), (0.015, 0.01, 0.015), GOLD, "armour"),
        ("plate", "DEF-hips", (0.07, 0.12, -0.2), (0.12, 0.025, 0.42), BLACK, "cloth"),  # coat tails
        ("plate", "DEF-hips", (-0.07, 0.12, -0.2), (0.12, 0.025, 0.42), BLACK, "cloth"),
    ]
)


# --- Building ----------------------------------------------------------------

class Builder:
    def __init__(self, rig):
        self.rig = rig
        self.bones = rig.data.bones
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.float_color.new("Col")
        self.weights = []
        self.mats = {"cloth": 0, "armour": 1}

    def head(self, b):
        return self.rig.matrix_world @ self.bones[b].head_local

    def tail(self, b):
        return self.rig.matrix_world @ self.bones[b].tail_local

    def _child(self, b):
        kids = [c.name for c in self.bones[b].children if c.name.startswith("DEF-") and not c.name.startswith(("DEF-f_", "DEF-thumb"))]
        return kids[0] if len(kids) == 1 else None

    def _parent(self, b):
        p = self.bones[b].parent
        return p.name if p and p.name.startswith("DEF-") else None

    def _merge(self, part, color, mat, weight_fn, smooth):
        """Copies a finished part into the character mesh with colours, material and weights."""
        index = {}
        for v in part.verts:
            nv = self.bm.verts.new(v.co)
            index[v] = nv
            self.weights.append(weight_fn(v.co))
        for f in part.faces:
            try:
                nf = self.bm.faces.new([index[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = self.mats[mat]
            nf.smooth = smooth
            for loop in nf.loops:
                loop[self.color] = (*color, 1.0)
        part.free()

    def seg(self, b, r0, r1, color, mat, opt=None):
        """A tapered segment along a bone with rounded ends; weights blend into parent and child."""
        opt = opt or {}
        a, z = self.head(b), self.tail(b)
        axis = (z - a).normalized()
        up = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, -1, 0))
        side = axis.cross(up).normalized()
        up = side.cross(axis).normalized()
        flat = opt.get("flat", 1.0)
        n = 12
        part = bmesh.new()
        rings = []
        for t in (-0.1, -0.05, 0.0, 0.25, 0.5, 0.75, 1.0, 1.05, 1.1):
            r = r0 + (r1 - r0) * min(max(t, 0.0), 1.0)
            if t < 0:
                r *= 1.0 - (-t / 0.1) ** 2 * 0.55
            if t > 1:
                r *= 1.0 - ((t - 1) / 0.1) ** 2 * 0.55
            c = a + (z - a) * t
            ring = []
            for i in range(n):
                ang = 2 * math.pi * i / n
                ring.append(part.verts.new(c + side * math.cos(ang) * r + up * math.sin(ang) * r * flat))
            rings.append(ring)
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                part.faces.new([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
        part.faces.new(list(reversed(rings[0])))
        part.faces.new(rings[-1])
        parent, child = self._parent(b), self._child(b)
        length = (z - a).length

        def weights(co):
            t = (co - a).dot(axis) / length
            if child and t > 0.72:
                s = min((t - 0.72) / 0.28, 1.0) * 0.5
                return [(b, 1.0 - s), (child, s)]
            if parent and t < 0.28:
                s = min((0.28 - t) / 0.28, 1.0) * 0.5
                return [(b, 1.0 - s), (parent, s)]
            return [(b, 1.0)]

        self._merge(part, color, mat, weights, True)

    def blob(self, b, offset, radii, color, mat):
        """A smooth ellipsoid fixed to a bone, at an offset from its head."""
        part = bmesh.new()
        bmesh.ops.create_uvsphere(part, u_segments=14, v_segments=9, radius=1.0)
        m = Matrix.Translation(self.head(b) + Vector(offset)) @ Matrix.Diagonal((*radii, 1.0))
        bmesh.ops.transform(part, matrix=m, verts=part.verts)
        self._merge(part, color, mat, lambda co: [(b, 1.0)], True)

    def plate(self, b, offset, size, color, mat, center=None):
        """A box with bevelled edges (armour plates, belts, pouches) fixed to a bone."""
        part = bmesh.new()
        bmesh.ops.create_cube(part, size=1.0)
        c = center if center is not None else self.head(b) + Vector(offset)
        m = Matrix.Translation(c) @ Matrix.Diagonal((*size, 1.0))
        bmesh.ops.transform(part, matrix=m, verts=part.verts)
        bevel = min(min(size) * 0.3, 0.012)
        bmesh.ops.bevel(part, geom=list(part.edges), offset=bevel, segments=2, profile=0.5, affect="EDGES")
        self._merge(part, color, mat, lambda co: [(b, 1.0)], True)

    def box(self, b, offset, size, color, mat):
        """A small sharp box (facial features, studs)."""
        part = bmesh.new()
        bmesh.ops.create_cube(part, size=1.0)
        m = Matrix.Translation(self.head(b) + Vector(offset)) @ Matrix.Diagonal((*size, 1.0))
        bmesh.ops.transform(part, matrix=m, verts=part.verts)
        self._merge(part, color, mat, lambda co: [(b, 1.0)], False)

    def hand(self, b, color):
        """A gloved hand: palm, fingers curled as if round a grip, and a thumb."""
        a, z = self.head(b), self.tail(b)
        d = (z - a).normalized()
        out = 1.0 if d.x > 0 else -1.0
        self.plate(b, None, (0.075, 0.075, 0.03), color, "cloth", center=a + d * 0.04 + Vector((0, 0, -0.005)))
        self.plate(b, None, (0.045, 0.07, 0.035), color, "cloth", center=a + d * 0.095 + Vector((0, 0, -0.012)))
        self.plate(b, None, (0.03, 0.022, 0.022), color, "cloth", center=a + d * 0.045 + Vector((0, -0.045, -0.005)))

    def boot(self, b, color):
        """A boot: ankle, foot and toe cap, with a dark sole."""
        a = self.head(b)
        self.plate(b, None, (0.1, 0.13, 0.11), color, "cloth", center=Vector((a.x, a.y + 0.0, 0.07)))
        self.plate(b, None, (0.1, 0.17, 0.07), color, "cloth", center=Vector((a.x, a.y - 0.08, 0.045)))
        self.plate(b, None, (0.105, 0.27, 0.025), BLACK, "cloth", center=Vector((a.x, a.y - 0.055, 0.0125)))

    def build(self, parts):
        for p in parts:
            kind, b = p[0], p[1]
            if kind == "seg":
                self.seg(b, p[2], p[3], p[4], p[5], p[6] if len(p) > 6 else None)
            elif kind == "blob":
                self.blob(b, p[2], p[3], p[4], p[5])
            elif kind == "plate":
                self.plate(b, p[2], p[3], p[4], p[5])
            elif kind == "box":
                self.box(b, p[2], p[3], p[4], p[5])
            elif kind == "hand":
                self.hand(b, p[2])
            elif kind == "boot":
                self.boot(b, p[2])


def material(name, rough, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def build(name, parts):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=RIG_FILE)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for ob in list(bpy.data.objects):
        if ob.type != "ARMATURE":
            bpy.data.objects.remove(ob, do_unlink=True)
    rig.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)

    b = Builder(rig)
    b.build(parts)
    mesh = bpy.data.meshes.new(name)
    b.bm.to_mesh(mesh)
    b.bm.free()
    mesh.materials.append(material("cloth", 0.8, 0.0))
    mesh.materials.append(material("armour", 0.35, 0.3))
    ob = bpy.data.objects.new("Body", mesh)
    bpy.context.scene.collection.objects.link(ob)
    groups = {}
    for i, ws in enumerate(b.weights):
        for bone, w in ws:
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([i], w, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig

    os.makedirs(OUT_DIR, exist_ok=True)
    out = os.path.join(OUT_DIR, f"{name}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB",
                              export_animations=False, export_skins=True, export_yup=True)
    tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
    print(f"[build] {name}: {tris} triangles, {len(mesh.vertices)} vertices -> {out}", flush=True)


only = None
if "--" in sys.argv:
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith("--only="):
            only = a[7:].split(",")
for name, parts in KITS.items():
    if only is None or name in only:
        build(name, parts)
