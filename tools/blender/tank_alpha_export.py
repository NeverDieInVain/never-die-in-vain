"""The Alpha Tank-class into the game: a skinned, animated GLB (one creature, drawn on its own: scripts/alpha_tank.gd).

  blender -b --factory-startup --python tools/blender/tank_alpha_export.py -- --out assets/beta/alpha/alpha_tank.glb

tank_alpha.py's model (its glass head by default) on tank_v2_anim's armature and authored cycles (idle, walk, run, crouch,
air, land, death...), exported as glTF actions; the glass shell its own mesh on the bulb bone (its own see-through
material in game); the textures baked as for the Tank-class (2048, the GPT tiles). Built at the Tank-class's model size:
the game scales it (AlphaTank.SCALE). The neck's upper bone (stalk2) and the feelers are left to the game to move.
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_alpha as A  # noqa: E402
import tank_v2 as T  # noqa: E402


def main():
	import tank_v2_anim as AN
	import tank_v2_tex as TX
	out = T._arg("--out", os.path.join(T.ROOT, "assets", "beta", "alpha", "alpha_tank.glb"))
	os.makedirs(os.path.dirname(out), exist_ok=True)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	A.tex_shift()
	m, img = T.build(480)
	AN.rest_info()
	AN.find_curl_sign()
	img.filepath_raw = os.path.join(os.path.dirname(out), "alpha_tank_albedo.png")
	img.file_format = 'PNG'
	img.save()
	mat = TX.tex_material(img, "alpha_tank")
	ob = TX.to_object("alpha_tank", m, material=mat)
	arm = AN.build_armature(T.JOINTS, "alpha_rig")
	AN.skin(ob, arm)
	rig, acts = AN.key_cycles(arm)
	if A.HEAD == "glass":
		sh = A.glass_shell("alpha_glass")
		bpy.context.view_layer.update()
		mw = sh.matrix_world.copy()
		sh.parent = arm
		sh.parent_type = 'BONE'
		sh.parent_bone = "bulb"
		bpy.context.view_layer.update()
		sh.matrix_world = mw
	# every cycle on the armature as its own glTF animation (NLA strips, one per action)
	ad = arm.animation_data or arm.animation_data_create()
	for name, act in acts.items():
		act.name = name
		tr = ad.nla_tracks.new()
		tr.name = name
		tr.strips.new(name, int(act.frame_range[0]), act)
		tr.mute = True
	ad.action = None
	bpy.ops.object.select_all(action='DESELECT')
	for o in (ob, arm) + ((bpy.data.objects.get("alpha_glass"),) if A.HEAD == "glass" else ()):
		if o:
			o.select_set(True)
	bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True,
		export_animation_mode='NLA_TRACKS', export_skins=True, export_apply=False, export_yup=True)
	print("ALPHA EXPORT %s: %d verts, %d bones, cycles %s" % (out, len(m.p), len(arm.data.bones), ", ".join(acts.keys())))


if __name__ == "__main__":
	main()
