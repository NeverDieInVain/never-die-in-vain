"""The Alpha Tank-class next to the F-4 (the default TSF), both at their in-game sizes: a scale check.

  blender -b --factory-startup --python tools/blender/tank_alpha_scale.py -- --out DIR [--k 2.5]

The Alpha is built by tank_alpha.py at the Tank-class's model size; the game draws a Tank-class at Swarm SIZE_K 1.25 of
that, the Alpha twice the Tank-class (k 2.5 of the model). The F-4 comes from its rig file (art-inbox/kagerou/sketchy/
rig/f4_excalibur_rig.blend: ~18.7 m, as in game).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_alpha as A  # noqa: E402
import tank_v2 as T  # noqa: E402
import vatlib  # noqa: E402

F4 = os.path.join(T.ROOT, "art-inbox", "kagerou", "sketchy", "rig", "f4_excalibur_rig.blend")


def main():
	import tank_v2_tex as TX
	out = T._arg("--out")
	k = float(T._arg("--k", "2.5"))
	os.makedirs(out, exist_ok=True)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	A.tex_shift()
	m, img = T.build(480)
	ob = TX.to_object("tank_alpha", m, material=TX.tex_material(img))
	ob.scale = (k, k, k)
	ob.location = (-9.0, 0.0, 0.0)
	ob.rotation_euler = (0, 0, math.radians(-20))
	with bpy.data.libraries.load(F4, link=False) as (src, dst):
		dst.objects = list(src.objects)
	f4 = []
	for o in dst.objects:
		if o is None or o.type not in ("MESH", "ARMATURE", "EMPTY"):
			continue
		if o.name.lower().startswith(("cam", "light", "ground", "floor", "key", "fill", "rim")):
			continue
		bpy.context.scene.collection.objects.link(o)
		f4.append(o)
	roots = [o for o in f4 if o.parent is None]
	for o in roots:
		o.location = (o.location.x + 9.0, o.location.y, o.location.z)
	bpy.context.view_layer.update()
	zs = [(o.matrix_world @ v.co).z for o in f4 if o.type == "MESH" for v in o.data.vertices]
	print("F4 height %.1f m" % (max(zs) - min(zs)))
	az = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
	print("ALPHA height %.1f m" % (max(az) - min(az)))
	cam = T.setup_scene()
	for nm, eye, at, lens in (("front", (0.0, -58.0, 8.0), (0.0, 0.0, 7.5), 50), ("three_q", (-38.0, -44.0, 12.0), (0.0, 0.0, 7.0), 50),
			("side", (-60.0, 2.0, 7.0), (0.0, 0.0, 7.0), 50)):
		vatlib.look_at(cam, Vector(eye), Vector(at), lens)
		vatlib.render_still(os.path.join(out, nm + ".png"))


if __name__ == "__main__":
	main()
