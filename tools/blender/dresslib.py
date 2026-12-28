"""Small modelling kit for the lounge rooms' new props (tools/hub3d/dress.py, tools/blender/hub3d_dress.py).

Units are metres. Axes are Blender's: X east, Y north, Z up. A prop is built round its own origin, standing on the floor
(Z = 0) and facing south (-Y, toward the game camera). Every part gets a clay colour (`col`, RGB 0..1): the paint-over
(GPT) gets a readable shape and a hint of the material, nothing more.

  box(w, d, h, at, col, bevel, rz)          a block: w along X, d along Y, h up; `at` is its bottom centre
  cyl(r, h, at, col, n, r2, rx, ry, rz)     a cylinder (r2: top radius: a cone / tapered mug), standing on `at`
  ball(r, at, col, sx, sy, sz)              a squashed sphere
  torus(R, r, at, col, rx, ry, rz)          a ring (a handle, a coil of cable, a bucket's rim)
  cloth(w, d, at, col, folds, seed, drape)  a soft sheet: a subdivided slab with folds and an optional drape over an edge
  tube(points, r, col)                      a cable / a rail through points
  plane(w, h, at, col, rx, rz)              a flat card (a photo, a poster, a playing card)
  group(name, parts)                        joins the parts into one mesh object named `name` (vertex colours kept
                                            per part as materials)
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

_MATS = {}


def mat(col):
    key = tuple(round(c, 3) for c in col)
    if key not in _MATS:
        m = bpy.data.materials.new("clay_%02x%02x%02x" % tuple(int(c * 255) for c in key))
        m.diffuse_color = (key[0], key[1], key[2], 1.0)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (key[0], key[1], key[2], 1.0)
            bsdf.inputs["Roughness"].default_value = 0.8
        _MATS[key] = m
    return _MATS[key]


def _obj(name, bm, col):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat(col))
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def _place(ob, at, rx=0.0, ry=0.0, rz=0.0):
    ob.location = Vector(at)
    ob.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
    return ob


def box(w, d, h, at=(0, 0, 0), col=(0.5, 0.5, 0.5), bevel=0.0, rx=0.0, ry=0.0, rz=0.0, name="box"):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * w, v.co.y * d, (v.co.z + 0.5) * h))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, w / 2.1, d / 2.1, h / 2.1), segments=2, affect="EDGES")
    return _place(_obj(name, bm, col), at, rx, ry, rz)


def cyl(r, h, at=(0, 0, 0), col=(0.5, 0.5, 0.5), n=16, r2=None, rx=0.0, ry=0.0, rz=0.0, name="cyl"):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    for v in bm.verts:
        v.co.z += h / 2
    return _place(_obj(name, bm, col), at, rx, ry, rz)


def ball(r, at=(0, 0, 0), col=(0.5, 0.5, 0.5), sx=1.0, sy=1.0, sz=1.0, name="ball"):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
    return _place(_obj(name, bm, col), at)


def torus(R, r, at=(0, 0, 0), col=(0.5, 0.5, 0.5), rx=0.0, ry=0.0, rz=0.0, n=20, name="torus"):
    bm = bmesh.new()
    for i in range(n):
        a = 2 * math.pi * i / n
        c = Vector((R * math.cos(a), R * math.sin(a), 0))
        ring = []
        for j in range(8):
            b = 2 * math.pi * j / 8
            ring.append(bm.verts.new(c + Vector((math.cos(a) * math.cos(b), math.sin(a) * math.cos(b), math.sin(b))) * r))
        if i:
            for j in range(8):
                bm.faces.new((prev[j], prev[(j + 1) % 8], ring[(j + 1) % 8], ring[j]))
        else:
            first = ring
        prev = ring
    for j in range(8):
        bm.faces.new((prev[j], prev[(j + 1) % 8], first[(j + 1) % 8], first[j]))
    return _place(_obj(name, bm, col), at, rx, ry, rz)


def cloth(w, d, at=(0, 0, 0), col=(0.5, 0.5, 0.5), thick=0.03, folds=0.02, seed=1, drape=None, rz=0.0, name="cloth"):
    """A soft sheet lying on a surface at `at` (its bottom), w x d, with random folds; drape=("s"|"n"|"e"|"w", drop)
    hangs its edge down over that side by `drop` metres (a blanket over a bed's edge, a towel over a chair)."""
    rnd = random.Random(seed)
    nx, ny = 10, 8
    bm = bmesh.new()
    grid = []
    ph = [rnd.uniform(0, 6.28) for _ in range(4)]
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            x, y = (u - 0.5) * w, (v - 0.5) * d
            z = thick + folds * (math.sin(u * 9 + ph[0]) * math.sin(v * 5 + ph[1]) + 0.5 * math.sin(u * 17 + v * 11 + ph[2]))
            z = max(z, thick * 0.4)
            if drape:
                side, drop = drape
                t = {"s": 1 - v, "n": v, "e": u, "w": 1 - u}[side]
                if t > 0.85:  # (the last strip folds down over the edge)
                    k = (t - 0.85) / 0.15
                    z -= drop * k
                    if side in "sn":
                        y += (-1 if side == "s" else 1) * 0.04 * k
                    else:
                        x += (1 if side == "e" else -1) * 0.04 * k
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=-thick * 0.6)
    return _place(_obj(name, bm, col), at, 0, 0, rz)


def tube(points, r=0.01, col=(0.1, 0.1, 0.1), name="tube"):
    bm = bmesh.new()
    rings = []
    pts = [Vector(p) for p in points]
    for k, p in enumerate(pts):
        t = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        a = t.orthogonal().normalized()
        b = t.cross(a)
        rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * j / 6) + b * math.sin(2 * math.pi * j / 6)) * r) for j in range(6)])
    for k in range(len(rings) - 1):
        for j in range(6):
            bm.faces.new((rings[k][j], rings[k][(j + 1) % 6], rings[k + 1][(j + 1) % 6], rings[k + 1][j]))
    return _obj(name, bm, col)


def plane(w, h, at=(0, 0, 0), col=(0.8, 0.8, 0.8), rx=90.0, rz=0.0, name="plane"):
    """A card w x h, upright facing south (-Y) by default (rx=90); rx=0 lies flat."""
    bm = bmesh.new()
    vs = [bm.verts.new((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bm.faces.new(vs)
    bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=0.004)
    return _place(_obj(name, bm, col), at, rx, 0, rz)


def group(name, parts):
    """Join parts into one object `name` (materials kept), origin at the prop's origin."""
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    return ob
