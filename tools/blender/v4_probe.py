"""Measures the Grappler v4 body's joints (tools/blender/grappler_v4.py probe): prints them (Blender and Godot frames),
writes <dir>/joints.json and renders the source with a marker at each, front / side / top."""
import json
import os

import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree

import grappler_v3 as g
import vatlib


def _cent(ps):
    return sum(ps, Vector()) / max(1, len(ps))


def run(out):
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = g.load_source()
    col = g.source_colours(src)
    me = src.data
    P = [v.co.copy() for v in me.vertices]
    dark = [g.is_dark(c) for c in col]
    yel = [g.is_yellow(c) for c in col]
    J = {}
    # the grin and head
    teeth = [P[i] for i in range(len(P)) if yel[i]]
    J["mouth"] = _cent(teeth)
    top = max(p.z for i, p in enumerate(P) if not dark[i])
    J["crown"] = Vector((0, 0, top))
    bulb = [p for i, p in enumerate(P) if not dark[i] and p.z > top - 3.0]
    J["bulb"] = _cent(bulb)
    # the neck: down from the bulb, each 0.6 m the pale points near the last centre
    c = J["bulb"].copy()
    neck = []
    z = c.z - 1.5
    while z > 6.0:
        sl = [p for i, p in enumerate(P) if not dark[i] and abs(p.z - z) < 0.3 and (Vector((p.x, p.y)) - Vector((c.x, c.y))).length < 2.2]
        if len(sl) < 30:
            break
        c = _cent(sl)
        neck.append(c.copy())
        z -= 0.6
    J["neck"] = neck
    # hooves: the dark low points in four clusters
    low = [p for i, p in enumerate(P) if dark[i] and p.z < 0.6]  # (the hooves on the ground: the claws' tips stay over 1 m up)
    yc = sum(p.y for p in low) / len(low)
    feet = {}
    for key, fs in (("FL", (-1, -1)), ("FR", (1, -1)), ("BL", (-1, 1)), ("BR", (1, 1))):
        ps = [p for p in low if (p.x > 0) == (fs[0] > 0) and (p.y > yc) == (fs[1] > 0)]
        if not ps:
            continue
        cc = _cent(ps)
        cap = [p for i, p in enumerate(P) if dark[i] and p.z < 3.5 and (Vector((p.x, p.y)) - Vector((cc.x, cc.y))).length < 1.6]
        feet[key] = {"foot": Vector((cc.x, cc.y, min(p.z for p in ps))), "hoof_top": max(p.z for p in cap), "n": len(ps)}
        # up the leg
        c2 = Vector((cc.x, cc.y))
        path = []
        z = feet[key]["hoof_top"] + 0.3
        while z < 8.0:
            sl = [p for i, p in enumerate(P) if not dark[i] and abs(p.z - z) < 0.25 and (Vector((p.x, p.y)) - c2).length < 1.8]
            if len(sl) < 20:
                break
            cs = _cent(sl)
            c2 = Vector((cs.x, cs.y))
            path.append((round(z, 2), round(cs.x, 2), round(cs.y, 2), len(sl)))
            z += 0.5
        feet[key]["path"] = path
    J["feet"] = feet
    # the cables (the claws' arms): dark, in front, between the chest and the claw roots
    cab = [p for i, p in enumerate(P) if dark[i] and abs(p.x) < 5.6 and 5.0 < p.z < 8.4 and p.y < 0.5]
    for s, nm in ((1, "R"), (-1, "L")):
        ps = [p for p in cab if p.x * s > 0.3]
        ps.sort(key=lambda p: abs(p.x))
        J["cable_root_" + nm] = _cent(ps[: max(1, len(ps) // 10)])
        J["cable_end_" + nm] = _cent(ps[-max(1, len(ps) // 10):])
    # the proboscis: pale, under the front, low
    pro = [p for i, p in enumerate(P) if not dark[i] and abs(p.x) < 2.5 and 1.0 < p.z < 4.8 and p.y < -2.0]
    if pro:
        pro.sort(key=lambda p: p.y)
        J["proboscis_tip"] = _cent(pro[: max(1, len(pro) // 20)])
        J["proboscis_root"] = _cent(pro[-max(1, len(pro) // 10):])
    pale = [p for i, p in enumerate(P) if not dark[i] and p.z > 4.0]
    J["body"] = _cent(pale)
    J["body_front_y"] = min(p.y for p in pale if p.z > 5.0 and abs(p.x) < 3.0)
    J["body_back_y"] = max(p.y for p in pale if p.z > 5.0 and abs(p.x) < 3.0)
    J["body_under_z"] = min(p.z for p in pale if abs(p.x) < 2.0 and abs(p.y) < 2.0)

    def ser(v):
        if isinstance(v, Vector):
            return [round(v.x, 2), round(v.y, 2), round(v.z, 2), "godot", round(v.x, 2), round(v.z, 2), round(v.y, 2)]
        if isinstance(v, dict):
            return {k: ser(x) for k, x in v.items()}
        if isinstance(v, list):
            return [ser(x) for x in v]
        return v
    js = ser(J)
    with open(os.path.join(out, "joints.json"), "w") as f:
        json.dump(js, f, indent=1)
    for k, v in js.items():
        print("PROBE", k, v)
    # markers
    marks = [J["mouth"], J["bulb"], J["body"], J.get("proboscis_tip"), J.get("proboscis_root"),
             J["cable_root_R"], J["cable_end_R"], J["cable_root_L"], J["cable_end_L"]] + J["neck"]
    for f in feet.values():
        marks.append(f["foot"])
        for z, x, y, n in f["path"][:: 3]:
            marks.append(Vector((x, y, z)))
    red = bpy.data.materials.new("mk")
    red.use_nodes = True
    red.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (1, 0, 0, 1)
    red.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (1, 0, 0, 1)
    red.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 3.0
    for m in marks:
        if m is None:
            continue
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.35, location=m)
        bpy.context.active_object.data.materials.append(red)
        bpy.context.active_object.show_in_front = True
    src.hide_render = False
    cam = vatlib.setup_render((1000, 750), bg=(0.82, 0.82, 0.83))
    for n, e in {"front": (0, -50, 8), "side": (-50, 0, 8), "top": (0.01, 0, 55)}.items():
        vatlib.look_at(cam, Vector(e), Vector((0, 0, 7)), 40)
        vatlib.render_still(os.path.join(out, "probe_%s.png" % n))
