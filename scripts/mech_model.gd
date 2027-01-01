class_name MechModel
extends "res://scripts/mech_model_core.gd"
## TSF-03C "Raijin": a chunky PS1-era low-poly Tactical Surface Fighter built from boxes.
## About 18 m tall, origin at the feet, front faces -Z.
## stance: 0 = upright (jump/ground), 1 = NOE attack glide (a ski-jumper lean, knees bent).
## Colours: main_col = light armour panels, trim_col = dark inner frame / joints.
## Or a full Livery (main / trim / accent, a camo pattern, decals on fixed slots): decals are
## children of the part they sit on, so they go when the part is blown off.
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/mech_model.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   mech_model_core.gd  building the TSF (_init and the builders it calls), gait helpers, ground IK, plumes, animation LOD and the rest
##   mech_model_boarding.gd  hatch, lift, belly hoist, kneel, ladder and pole, entry points, panels
##   mech_model_falls.gd  knock-down, struggle and get-up keyframes, fall kinds and codes
##   mech_model_arms.gd  rifle reloads and mags, holsters and the free hand
##   mech_model_fx.gd  damage effects and sparks, clingers on the hull, chew marks and scars, blowing apart, wrecks
##   mech_model_meshes.gd  pintle meshes and materials, merging parts, paint/armour materials, silhouette and far/mid LOD
##   mech_model_style.gd  which TSF model: style families, style_for (the one choice point), forced/debug styles
##   mech_model_state.gd  every member variable, constant (incl. the RIG_* tables), enum, signal and inner class
##   (engine base: Node3D)



## The second sword's blade (render space), as sword_blade().
func sword2_blade(visual := false) -> PackedVector3Array:
	var sw := sword2_node()
	if sw == null or not sword2_held or not sw.is_inside_tree():
		return PackedVector3Array()
	_catch_up()
	var g := sw.global_transform
	if not visual and _eye_blade.has(0):
		g = global_transform * (_eye_blade[0] as Transform3D)
	return PackedVector3Array([g * MechV3.SWORD_FORTE, g * MechV3.blade_pt(MechV3.SWORD_MID), g * MechV3.blade_pt(MechV3.SWORD_TIP)])


func _init(main_col := Color(0.84, 0.83, 0.78), trim_col := Color(0.17, 0.2, 0.28), exact := false, p_livery := {}, p_number := 4, p_style := "") -> void:
	number = p_number
	style = built(p_style) if known(p_style) else default_style()
	if TsfCustom.has(style):  # (a custom machine: its own joints over its base's, its own meshes (MechV3.plates); everything else the base's)
		custom = style
		style = TsfCustom.base_of(custom)
		rig = TsfCustom.entry(custom)["rig"]
		nozzle_fx = rig.get("nozzle_fx", [])
	else:
		rig = RIGS.get(style, RIG)
	if rig.has("run_anim"):
		_ra = _run_anim_load(String(rig["run_anim"]))
	if rig.has("move_anims"):  # (its own sidesteps and backwards walk / run, Blender's too: tools/blender/f4_excalibur_rig.py)
		for k: String in rig["move_anims"]:
			var t := _run_anim_load(String(rig["move_anims"][k]))
			if not t.is_empty():
				_ma[k] = t
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pyllevel="):
			PYL_LEVEL_K = float(arg.substr(11))
		elif arg.begins_with("--runpreset=") and RUN_PRESETS.has(arg.substr(12)):
			K89_RUN_LEAN = float(RUN_PRESETS[arg.substr(12)][0])
			PG_RUN_STRIKE = float(RUN_PRESETS[arg.substr(12)][1])
		elif arg.begins_with("--runlean="):
			K89_RUN_LEAN = float(arg.substr(10))
		elif arg.begins_with("--runstrike="):
			PG_RUN_STRIKE = float(arg.substr(12))
	if is_k89(style) and _k89_gait() != "old":
		planted_gait = true  # (the Developer 2026-10-17: the Kagerou's walk skated; the IK gait, feet planted)
	_thigh = rig["thigh_l"]
	_shin = rig["shin_l"]
	_ankle = rig["ankle_h"]
	_hip_h = rig["hip_height"]
	_hip_j = -(rig["leg"] as Vector3).y
	_hip_y = _hip_h
	_grip = rig["grip"]
	for a_ in OS.get_cmdline_user_args():  # (tests: --shroll=<fwd>,<in> m: the F-4's shoulders rolled forward and in, arms and blocks, the Developer 2026-11-13 "show me the rolled forward")
		if a_.begins_with("--shroll=") and style == "f4":
			var sr := a_.substr(9).split(",")
			rig = rig.duplicate()
			var av: Vector3 = rig["arm"]
			rig["arm"] = Vector3(av.x - (float(sr[1]) if sr.size() > 1 else 0.0), av.y, av.z - float(sr[0]))
	if style == "f4" and upper_scale() != 1.0:  # (tests: --upperarm=<k>, longer upper arms to try, the Developer 2026-11-13; _upper_stretch)
		rig = rig.duplicate()
		rig["elbow"] = (rig["elbow"] as Vector3) * upper_scale()
	_cockpit = rig.get("cockpit", Vector3.ZERO)
	_rack_k = rig.get("rack", Vector3(1, 0, 0))
	_splay = rig.get("splay", 0.0)
	_stand_d = rig.get("stand", Vector2.ZERO)
	if p_livery.is_empty() or p_livery.keys() == ["ai"]:
		# Light armour leans toward off-white so slot tints stay subtle.
		livery = Livery.from_colours(main_col if exact else main_col.lerp(Color(0.84, 0.83, 0.78), 0.55), trim_col)  # exact: a pilot's own paint scheme
	else:
		livery = Livery.normalize(p_livery)
	if bool(p_livery.get("ai", false)):
		livery = Livery.ai_markings(livery)  # (an AI's machine: its number and the Hinomaru on the shoulders, no accent armour: Livery.AI_MARKINGS)
	if style == "t89" or style == "t89n":
		livery = Livery.for_kagerou(livery)  # the stock Raijin white becomes the Kagerou's slate (any other scheme stays)
		fin_hang = style == "t89"
	if is_v3(style) and MechV3.RIFLE != "" and not String(livery.get("rifle", "")) in WeaponMeshes.issued():
		livery = livery.duplicate()
		livery["rifle"] = MechV3.RIFLE  # V3 carries its own rifle, unless the hangar's picked another issued one
	if livery.has("rifle_l") and not String(livery["rifle_l"]) in WeaponMeshes.issued():
		livery = livery.duplicate()
		livery.erase("rifle_l")  # (the left's own gun, list item 40: one this machine hasn't got, the right's in its place)
	_apply_stance()
	var mats := Livery.materials(livery)
	var lt: Material = mats["lt"]  # upper armour
	var lo: Material = mats["lo"]  # lower armour (two-tone: a second shade)
	var dk: Material = mats["dk"]
	var fr: Material = mats["fr"]  # joints / frame / rifle
	var red: Material = mats["acc"]  # accent: the chevrons, fin tips and stripes
	var glow := _unshaded(Livery.lights_col(livery))  # (the livery's LIGHTS: red as they always were, or the pilot's pick)
	var visor := _unshaded(Color(0.35, 0.75, 1.0))
	if _flame_shader == null:
		_flame_shader = load("res://shaders/jet_flame.gdshader")
		_flame_mesh = CylinderMesh.new()  # a cone: wide at the nozzle (-y), narrow at the tip
		_flame_mesh.top_radius = 0.05
		_flame_mesh.bottom_radius = 0.6
		_flame_mesh.height = 1.0
		_flame_mesh.radial_segments = 8
		_flame_mesh.rings = 6  # (the shader's turbulent edge needs a few rings)
		_flame_mesh.cap_top = false  # (the tip: a disc nobody sees, where the white orbs came from)
	if _cling_mesh == null:
		# The clingers' Tank-class mesh and their materials, made with the first model (at the
		# mission's load), not on the first leap that lands on a machine mid-fight (set_clingers).
		_cling_mesh = BetaMeshes.tank()
		BetaMeshes.chew_mat(0)
	flame_mat = ShaderMaterial.new()
	flame_mat.shader = _flame_shader

	# --- Hips / pelvis -------------------------------------------------------------------
	hips = _node(self, Vector3(0, _hip_h, 0))
	_box(hips, Vector3(2.8, 1.4, 2.0), Vector3.ZERO, fr)
	_box(hips, Vector3(1.3, 1.5, 0.7), Vector3(0, -0.4, -1.15), lo)  # front crotch plate
	_tri(hips, 0.5, Vector3(0, -0.35, -1.52), red)
	for side in [-1.0, 1.0]:
		_box(hips, Vector3(0.5, 1.9, 1.9), Vector3(side * 2.35, -0.45, -0.25), lo)  # side skirt
		# Magazine hardpoint on the skirt: a rail plate with spare rifle magazines clipped on
		# (shown per magazine left; the rifle arm reaches down here to reload).
		_box(hips, Vector3(0.18, 1.25, 2.0), Vector3(side * 2.68, -0.5, -0.25), fr)
		_box(hips, Vector3(0.3, 0.16, 2.0), Vector3(side * 2.75, 0.12, -0.25), fr)  # top rail
		var rack: Array = []
		if style != "v1":  # both racks are ONE mesh (MechV2.rack_meshes), not two draws per magazine
			if _rack.is_empty():
				var sz: Vector3 = WeaponMeshes.info(String(livery.get("rifle", "")), "mag_size", Vector3(0.42, 0.95, 0.52))
				var sz_l: Vector3 = WeaponMeshes.info(Livery.gun_of(livery, 0), "mag_size", sz) if livery.has("rifle_l") else Vector3.ZERO  # (the left's own gun: list item 40)
				_rack_v2 = MechV2.rack_meshes(_paint(dk), _paint(red), sz, RACK_SLOTS, sz_l)
				var rmi := MeshInstance3D.new()
				rmi.position = Vector3(0, _rack_k.y, _rack_k.z)  # (a style's own rack place: RIGS)
				rmi.scale = Vector3(_rack_k.x, 1, 1)
				rmi.material_override = armour_material(null, is_v3(style))
				rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				hips.add_child(rmi)
				rack.append(rmi)
			else:
				rack = _rack[0]
		for k in (0 if style != "v1" else RACK_SLOTS):
			var mag := _mag_mesh(dk, red, 0 if side < 0.0 else 1)
			mag.position = Vector3(side * 3.0, -0.52, -0.9 + k * 0.65)
			hips.add_child(mag)
			rack.append(mag)
		_rack.append(rack)
	_mag_mats = [dk, red]
	for i in 2:
		set_spares(i, _spares[i])

	# --- Torso -----------------------------------------------------------------------------
	torso = _node(hips, rig["torso"])
	_box(torso, Vector3(2.2, 1.6, 1.8), Vector3(0, 0.6, 0.1), fr)  # waist
	_box(torso, Vector3(4.4, 2.8, 3.0), Vector3(0, 2.9, 0), lt)  # chest block
	_box(torso, Vector3(2.4, 0.9, 2.4), Vector3(0, 4.6, 0.2), dk)  # collar
	_box(torso, Vector3(3.4, 2.8, 1.5), Vector3(0, 3.0, 2.0), dk)  # back pack
	_decal(torso, "back", Vector3(0, 3.0, 2.77), 0.0, 1.9)
	_box(torso, Vector3(1.4, 1.0, 0.6), Vector3(0, 1.75, -1.15), dk)  # cockpit hatch underside
	_tri(torso, 0.55, Vector3(0, 2.1, -1.5), red)
	# The V prow is the cockpit hatch: hinged along its top edge (see the boarding hooks below).
	hatch_pivot = _node(torso, rig.get("hatch", HATCH_HINGE))
	hatch_pivot.name = "HatchPivot"
	_hatch_rest = hatch_pivot.position
	for side in [-1.0, 1.0]:
		var prow_yaw := deg_to_rad(side * 14.0)  # V-shaped chest front
		var prow_pos := Vector3(side * 0.85, 3.25, -1.7) - HATCH_HINGE
		_box(hatch_pivot, Vector3(1.7, 2.0, 0.7), prow_pos, lt, Vector3(0, prow_yaw, 0))
		if side < 0.0:
			_decal(hatch_pivot, "chest", prow_pos + Basis(Vector3.UP, prow_yaw) * Vector3(0, 0.05, -0.37), PI + prow_yaw, 1.2)
		_box(torso, Vector3(1.0, 1.5, 0.5), Vector3(side * 1.75, 2.35, -1.6), dk)  # intake frame
		_box(torso, Vector3(0.7, 1.15, 0.1), Vector3(side * 1.75, 2.35, -1.88), glow)  # red intake
		# Control surfaces behind the shoulders: upright plates that sweep back in NOE.
		var bf := _node(torso, _sx(rig["back_fin"], side))
		_box(bf, Vector3(0.3, 3.2, 2.2), Vector3(0, 1.4, 0.3), lt)
		_box(bf, Vector3(0.32, 0.5, 2.2), Vector3(0, 3.0, 0.3), red)
		back_fins.append(bf)
	_build_boarding(fr, dk)

	# --- Head ------------------------------------------------------------------------------
	head = _node(torso, rig["head"])
	_box(head, Vector3(0.9, 0.6, 0.9), Vector3(0, -0.1, 0.1), fr)  # neck
	_box(head, Vector3(1.3, 1.1, 1.5), Vector3(0, 0.5, 0), lt)
	_box(head, Vector3(1.05, 0.55, 0.4), Vector3(0, 0.35, -0.8), dk)  # face
	_box(head, Vector3(0.85, 0.2, 0.1), Vector3(0, 0.42, -1.03), visor)
	for side in [-1.0, 1.0]:
		_box(head, Vector3(0.14, 1.9, 0.3), Vector3(side * 0.42, 1.65, -0.45), lt, Vector3(deg_to_rad(18.0), 0, deg_to_rad(-side * 30.0)))  # V-fin

	# --- Arms ------------------------------------------------------------------------------
	for side in [-1.0, 1.0]:
		var arm := _node(torso, _sx(rig["arm"], side))
		_box(arm, Vector3(1.2, 1.2, 1.4), Vector3.ZERO, fr)  # shoulder joint
		_box(arm, Vector3(2.1, 2.7, 3.1), Vector3(side * 0.6, 0.5, 0), lt)  # shoulder block
		_box(arm, Vector3(2.2, 0.45, 2.8), Vector3(side * 0.6, -1.05, 0), dk)  # block underside
		_decal(arm, "l_shoulder" if side < 0.0 else "r_shoulder", Vector3(side * 1.67, 0.55, 0), side * PI * 0.5, 1.7)
		_box(arm, Vector3(0.95, 2.6, 1.05), Vector3(0, -1.9, 0), fr)  # upper arm
		var fore := _node(arm, _sx(rig["elbow"], side))
		_box(fore, Vector3(1.0, 0.8, 1.1), Vector3.ZERO, fr)  # elbow
		_box(fore, Vector3(1.5, 2.6, 1.7), Vector3(0, -1.5, 0), lo)  # forearm armour
		_box(fore, Vector3(0.3, 2.0, 1.3), Vector3(side * 0.85, -1.4, 0), dk)
		var rtype := Livery.gun_of(livery, 0 if side < 0.0 else 1)  # (each hand its own gun: A GUN EACH HAND, list item 40)
		var hand := WeaponMeshes.has_hand(rtype)
		_wrist[0 if side < 0.0 else 1] = deg_to_rad(float(WeaponMeshes.info(rtype, "wrist", 0.0)))
		gun_two_hand = WeaponMeshes.two_handed(rtype)
		if gun_two_hand:
			rifle_two_hand = true
			_apply_stance()  # (its own brace, "v3_support")
		_two_butt = WeaponMeshes.info(rtype, "two_butt", TWO_HAND_BUTT)
		_two_support = WeaponMeshes.info(rtype, "two_support", TWO_HAND_SUPPORT)
		_two_palm = WeaponMeshes.info(rtype, "two_palm", TWO_HAND_PALM)
		if not hand:
			_box(fore, Vector3(0.9, 0.9, 0.9), Vector3(0, -3.2, 0), fr)  # fist
		arms.append(arm)
		forearms.append(fore)
		# A rifle in each fist (the two arm guns), aimed where the pilot aims. Each hand's gun
		# is its own mirror image: the ejection port on the outer side.
		var rn := _node(fore, _grip)
		var rm := MeshInstance3D.new()  # the assault rifle from the concept sheet
		var left: bool = side < 0.0
		WeaponMeshes.dress(rm, rtype, false, left)  # the livery's rifle type
		var mpos: Vector3 = WeaponMeshes.info(rtype, "mesh_pos", RIFLE_MESH_POS) + TsfHands.grip_offset(self, rtype, left, true)  # (a model with finger hands: the gun out in its fist)
		_rifle_port[0 if left else 1] = mpos + WeaponMeshes.point(rtype, "port", left) * RIFLE_MESH_SCALE
		_rifle_mag[0 if left else 1] = mpos + WeaponMeshes.point(rtype, "mag", left) * RIFLE_MESH_SCALE
		_rifle_muzzle[0 if left else 1] = mpos + WeaponMeshes.point(rtype, "muzzle") * RIFLE_MESH_SCALE
		var m2 = WeaponMeshes.info(rtype, "muzzle2")
		_rifle_muzzle2[0 if left else 1] = mpos + (m2 as Vector3) * RIFLE_MESH_SCALE if m2 != null else _rifle_muzzle[0 if left else 1]
		var baked := WeaponMeshes.baked(rtype)
		if baked:  # the hand is in the gun's own mesh (in this machine's paint): one draw per arm
			_kick_slide = 0.15  # (the palm stays at the forearm's end through the recoil)
			var hc := {"hand": _paint(fr), "armour": _paint(lo), "accent": _paint(red)}
			for kk in hc:
				var pc: Color = hc[kk]
				hc[kk] = Livery.col(livery, "main") if absf(pc.a - 0.5) < 0.1 else Color(pc.r, pc.g, pc.b)  # (camo: its base)
			held_cols = hc  # (the cockpit's rifle hands are painted the same: FpArms.set_palette)
			rm.mesh = WeaponMeshes.held_mesh(rtype, RIFLE_MESH_SCALE, left, hc)
			_held_mag.append([rm.mesh, WeaponMeshes.held_mesh(rtype, RIFLE_MESH_SCALE, left, hc, false)])
			_rifle_mi.append(rm)
		elif hand and not TsfHands.has(self):  # the TSF's fingers round the grip, merged with the fist node (a model with finger hands: its own, TsfHands)
			for hb: Array in WeaponMeshes.hand_boxes(rtype, left):
				var hx: Transform3D = hb[0]
				var hm: Material = lo if hb[2] == "armour" else fr
				_items[rn].append(["b", (hb[1] as Vector3) * RIFLE_MESH_SCALE,
					Transform3D(hx.basis, mpos + hx.origin * RIFLE_MESH_SCALE), _paint(hm)])
		rm.scale = Vector3.ONE * (1.0 if baked else RIFLE_MESH_SCALE)  # (held_mesh is built to scale)
		rm.position = mpos
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rn.add_child(rm)
		rifles.append(rn)
		if hand:  # an open hand for when it carries nothing (set_unarmed): the gun's own hand goes with the gun
			_build_bare_hand(fore, side, fr, lo)
	rifle = rifles[1]

	# --- Legs ------------------------------------------------------------------------------
	for side in [-1.0, 1.0]:
		var leg := _node(hips, _sx(rig["leg"], side))
		_box(leg, Vector3(1.1, 1.1, 1.1), Vector3.ZERO, fr)  # hip joint
		_box(leg, Vector3(1.2, 4.0, 1.3), Vector3(0, -2.2, 0), fr)  # thigh frame
		_box(leg, Vector3(1.95, 2.8, 2.0), Vector3(0, -1.9, -0.1), lo)  # thigh armour
		var shin := _node(leg, Vector3(0, -_thigh, 0))
		_box(shin, Vector3(1.2, 1.0, 1.3), Vector3.ZERO, fr)  # knee joint
		_box(shin, Vector3(1.8, 1.8, 0.9), Vector3(0, 0.15, -1.1), lo)  # knee plate
		_tri(shin, 0.5, Vector3(0, 0.25, -1.57), red)
		_box(shin, Vector3(2.3, 3.5, 2.4), Vector3(0, -2.25, 0.1), lo)  # shin armour
		_decal(shin, "l_leg" if side < 0.0 else "r_leg", Vector3(side * 1.17, -2.1, 0.1), side * PI * 0.5, 1.6)
		_box(shin, Vector3(1.3, 2.0, 0.3), Vector3(0, -2.0, -1.2), dk)  # shin insert
		_box(shin, Vector3(1.8, 2.4, 0.8), Vector3(0, -1.9, 1.6), lo)  # calf
		_box(shin, Vector3(0.7, 0.25, 0.1), Vector3(0, -3.6, -1.33), red)
		# The ankle: a yoke from under the shin armour down to the pivot, and the foot's joint
		# block round the pivot (above and below it), so shin and foot overlap at any pitch or
		# roll (the armour stops 0.6 m above the pivot: without these, daylight in between).
		_box(shin, Vector3(1.25, 0.8, 1.35), Vector3(0, -4.2, 0.05), fr)  # ankle yoke
		var foot := _node(shin, Vector3(0, -_shin, 0))
		_box(foot, Vector3(1.15, 1.1, 1.2), Vector3(0, -0.1, 0), fr)  # ankle joint (round the pivot)
		_box(foot, Vector3(2.3, 0.8, 4.0), Vector3(0, -0.8, -0.6), dk)  # foot
		_box(foot, Vector3(1.8, 0.4, 2.3), Vector3(0, -0.25, -1.1), lo)  # instep plate
		_box(foot, Vector3(1.7, 0.6, 0.8), Vector3(0, -0.85, 1.7), fr)  # heel
		legs.append(leg)
		shins.append(shin)
		feet.append(foot)

	# --- Jump units (hip mounted, exhaust along local +Z) -----------------------------------
	for side in [-1.0, 1.0]:
		var unit := _node(hips, _sx(rig["unit"], side))
		_box(unit, Vector3(1.7, 1.7, 3.8), Vector3(0, 0, 0.6), dk)
		_box(unit, Vector3(0.35, 1.4, 2.8), Vector3(side * 0.95, 0, 0.3), lt)  # outer armour
		_decal(unit, "jump", Vector3(side * 1.14, 0, 0.3), side * PI * 0.5, 1.3)
		_box(unit, Vector3(1.9, 1.9, 0.7), Vector3(0, 0, NOZZLE_Z - 0.35), fr)  # nozzle housing
		_box(unit, Vector3(1.3, 1.3, 0.1), Vector3(0, 0, NOZZLE_Z + 0.02), glow)  # lit nozzle
		var fin := _node(unit, Vector3(side * 0.5, 0.85, 0.9))
		_box(fin, Vector3(0.22, 1.8, 2.0), Vector3(0, 0.85, 0.2), lt)
		unit_fins.append(fin)
		var flame := MeshInstance3D.new()
		flame.mesh = _flame_mesh
		flame.material_override = flame_mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.rotation_degrees.x = 90.0
		unit.add_child(flame)
		_hazes.append(HeatHaze.plume(flame))  # (HEAT HAZE: the shimmer behind it, shown with the flame)
		if not Game.quality_changed.is_connected(_haze_apply):
			Game.quality_changed.connect(_haze_apply)
		units.append(unit)
		flames.append(flame)
		var rf := MeshInstance3D.new()
		rf.mesh = _flame_mesh
		if _retro_mat == null:
			_retro_mat = ShaderMaterial.new()
			_retro_mat.shader = _flame_shader
		rf.material_override = _retro_mat
		rf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rf.rotation_degrees.x = -90.0  # (pointing out of the unit's top: -z)
		rf.visible = false
		unit.add_child(rf)
		retro_flames.append(rf)
		# What's left when the unit is blown off: a torn, blackened mount.
		var stub := _node(hips, _sx(rig["unit"], side) + Vector3(-side * 0.2, 0, -0.4))
		_box(stub, Vector3(1.1, 1.0, 1.0), Vector3.ZERO, _mat(Color(0.08, 0.07, 0.07)))
		_box(stub, Vector3(0.5, 0.4, 0.9), Vector3(side * 0.3, -0.4, 0.5), _mat(Color(0.2, 0.08, 0.04)))
		stub.visible = false
		_unit_stub.append(stub)
	# Damage smoke and sparks on the hip units (a soft billboard each, shown when hurt).
	_fx_mat = StandardMaterial3D.new()
	_fx_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fx_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_fx_mat.billboard_keep_scale = true
	_fx_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fx_mat.albedo_texture = BetaMeshes.soft_dot()
	_fx_mat.albedo_color = Color(0.12, 0.11, 0.1, 0.75)
	_spark_mat = _fx_mat.duplicate()
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.albedo_color = Color(1.0, 0.6, 0.2, 1.0)
	var q := QuadMesh.new()
	for i in 2:
		var sm := MeshInstance3D.new()
		sm.mesh = q
		sm.material_override = _fx_mat
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.visible = false
		hips.add_child(sm)
		_unit_smoke.append(sm)
		var sp := MeshInstance3D.new()
		sp.mesh = q
		sp.material_override = _spark_mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visible = false
		hips.add_child(sp)
		_unit_spark.append(sp)

	# --- Shoulder pintle autocannons (upper back, swing forward over the shoulders) ---------
	if bool(rig.get("no_pintles", false)):  # (a rig with no pylons at all, the F-4 for now: nothing on its back, whatever the loadout
		livery["pintle"] = "bare"  # or the Grey Room asks for; the Developer 2026-11-10, "get rid of those autocannons")
	var trim := Livery.col(livery, "trim")
	var pm := {"base": trim.darkened(0.35), "armour": Livery.col(livery, "main"), "dark": trim,
		"barrel": Color(0.12, 0.13, 0.15), "accent": Livery.col(livery, "accent")}
	var empty_load := String(livery.get("pintle", Livery.PINTLE_DEFAULT)) != "cannon"  # (the old models: the autocannons only on the mothballed "cannon" load)
	for side in [-1.0, 1.0]:
		var pp := build_pintle(torso, side, pm, 1.0, 1, true)
		if empty_load:
			empty_pintle(pp, side, pm, 1.0)
		var pmv: Vector3 = PINTLE_MOUNT_T89 if style == "t89" else rig.get("pintle", PINTLE_MOUNT)
		(pp["root"] as Node3D).position = Vector3(side * pmv.x, pmv.y, pmv.z)
		var fl := MeshInstance3D.new()  # muzzle flash: a hot soft blob, shown for a blink per shot
		fl.mesh = q
		fl.material_override = _spark_mat
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.position = PINTLE_MUZZLE + Vector3(0, 0, -0.9)
		fl.scale = Vector3.ONE * 3.2
		fl.visible = false
		(pp["bar"] as Node3D).add_child(fl)
		pp["flash"] = fl
		for gmi in pp["mis"]:
			dmg_reg("torso", gmi)  # (the torso's scorch reaches the guns on it)
		pintle_parts.append(pp)
		if bool(rig.get("no_pintles", false)):
			(pp["root"] as Node3D).visible = false
	for ri in rifles.size():  # rifle muzzle flashes
		var rn := rifles[ri]
		var rf := MeshInstance3D.new()
		rf.mesh = q
		rf.material_override = _spark_mat
		rf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rf.position = _rifle_muzzle[clampi(ri, 0, 1)] + Vector3(0, 0, -0.9)
		rf.scale = Vector3.ONE * 2.2
		rf.visible = false
		rn.add_child(rf)
		_rflash_mi.append(rf)
	if style != "v1":
		var P := {"lt": _paint(lt), "lo": _paint(lo), "dk": _paint(dk), "fr": _paint(fr), "red": _paint(red),
			"glow": _paint(glow), "visor": _paint(visor)}
		if style == "t89":
			MechT89.build_kagerou(self, P)
		elif style == "t89n":
			MechT89N.build(self, P)
		elif is_v3(style):
			MechV3.build_v3(self, P)  # (the Developer's working copy of v2, 2026-10-14)
		else:
			MechV2.build(self, P)
	_upper_stretch()
	_merge_parts(lt)
	if not _rack_v2.is_empty() and use_mid_lod and not (_rack[0][0] in _fittings):
		_fittings.append(_rack[0][0])  # (both racks are one mesh, too wide to count as a fitting)
		_fit_ranges()
	if is_v3(style):
		MechV3.fit_hand_swords(self)  # (a Type-79 carried in the hand: in it from the start, the player's, the wing's, the others', the hangar's)
	MechV3.fit_empty_hands(self)  # (a hand fitted EMPTY in the hangar: no rifle in it or on its hip)
	_hands_state()  # (the build fits the shield without the hands' refresh (MechV3.set_shield): its hand's rifle hid only once something else refreshed them, a 2nd gun in the hangar, the Developer 2026-11-16)
	warm_wreck_paint.call_deferred()  # (its wreck's darkened paint made now, not in the frame it dies: perf 2026-11-17)


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	if not _ghf_read:
		_ghf_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--gun-heat="):
				gun_heat_force = clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
	if gun_heat_force >= 0.0:
		gun_heat.fill(gun_heat_force + delta * GUN_HEAT_COOL)
		_gun_hot = true
	if _gun_hot:
		_tick_gun_heat(delta)
	if _holster[0] >= 0.0 or _holster[1] >= 0.0:
		_tick_holster(delta)
	if _carry_busy:
		_tick_carry(delta)
	if sword_kick > 0.0:
		sword_kick = maxf(sword_kick - delta * 4.0, 0.0)
	if sword_two_hand or cutscene_trails or _trail != null:
		var ht0 := Hitch.ts()
		_sword_trail(delta)
		Hitch.lap_s("mdl.trail", ht0)
	if (sword2_held and (sword2_act == "sweep" or sword2_act == "flourish" or sword2_act == "levi" or sword2_act == "drill" or sword2_act == "saw" or sword2_act == "ground" or cutscene_trails)) or _trail2 != null:  # (dual: the left sword's NOE sweep and flourish, SwordCqb)
		var stroke2 := SwordMoves.drill_stroke(sword2_var, sword2_u, true, true) if sword2_act == "drill" or sword2_act == "saw" else 0
		var on2 := (sword2_act == "sweep" and sword2_u >= SwordCqb.SWEEP_LIVE.x and sword2_u <= SwordCqb.SWEEP_LIVE.y + 0.05) 			or (sword2_act == "flourish" and sword2_u >= SwordMoves.FLOURISH_SPIN.x and sword2_u <= SwordMoves.FLOURISH_SPIN.y) or (sword2_act == "levi" and sword2_u >= 0.08 and sword2_u <= 0.92) \
			or stroke2 != 0 or (sword2_act == "ground" and SwordGround.live_now(self, sword2_var, sword2_u))
		if cutscene_trails and sword2_held:
			on2 = _cut_live(sword2_act, sword2_u)
		on2 = on2 and _blade_now()
		if _trail2 == null and get_parent() != null:
			_trail2 = SwordTrail.new()
			get_parent().add_child(_trail2)
		if _trail2 != null:
			if _trail2.layers != trail_layer:
				_trail2.layers = trail_layer
			_trail2.feed(delta, sword2_blade(true) if on2 else PackedVector3Array(), on2, sword2_act != "levi" and sword2_act != "drill" and sword2_act != "saw" and sword2_act != "ground", global_transform, stroke2 == 2 or (SwordGround.Chain.both(self) and SwordGround.Chain.stroke(self,3,sword2_u)==2))  # (the spin's in the world: a helix)
	if sword_play and sword_two_hand and sword_act != "guard":
		var cap := SwordCqb.PLUNGE_HOLD if sword_act == "plunge" and sword_u <= SwordCqb.PLUNGE_HOLD else 1.0  # (the plunge: raised through the fall till the packets say it's planted)
		sword_u = minf(sword_u + delta / (SwordGround.length(self, sword_var) if sword_act == "ground" else SwordMoves.length_of(sword_act)), cap)
	if sword_play and sword2_held and sword2_act != "guard":  # (the other players' second sword: NET_PROTOCOL 90)
		sword2_u = minf(sword2_u + delta / (SwordGround.length(self, sword2_var) if sword2_act == "ground" else SwordMoves.length_of(sword2_act)), 1.0)
	if _reload[0] >= 0.0 or _reload[1] >= 0.0 or not _drops.is_empty():
		_tick_reload(delta)
	if style_state.has("aux") and not style_state.has("aux_driven"):
		AuxPylons.pose_other(self, delta)  # (THE EXTRA PYLON ARMS on another player's or the AI's machine; the player's: Weapons' AuxPylons)
	# Hidden (the player's own machine from the cockpit: only its muzzles and parts are read, for
	# where the rounds leave and the like) it is posed at HIDDEN_HZ at most, its springs stepped
	# with the time gathered: the same pose a frame or two late, ~1/5 of the cost at 300 fps.
	var pd := delta
	if not visible:
		_hidden_dt += delta
		if _hidden_dt < 1.0 / HIDDEN_HZ:
			if _carry_busy:
				_seat_pods()
			prof_usec += Time.get_ticks_usec() - t0
			Hitch.lap("model", t0)
			return
		pd = _hidden_dt
	_hidden_dt = 0.0
	var far_now := _far_lod(pd)
	if census and far_now:
		_cs_set(0, true)
	if not _dmg_fx.is_empty():
		_dmg_fx_tick(far_now)  # (every frame, not with the pose: the animation LOD posed it every 2nd-8th frame and the puffs stuttered)
	if not far_now and not pose_hold:
		# Animation LOD: off screen not posed at all; on screen, posed every frame near, every 2nd /
		# 4th / 8th frame as it gets smaller (staggered across machines), the springs stepped with the
		# time gathered. Coming back on screen, or a gun or a part read for gameplay (_catch_up): one
		# full pose at once.
		var per := _anim_period() if visible and anim_lod else 1
		_lod_skips = per != 1
		if census:
			_cs_set(per, false)
		if per != 1:
			_anim_owed = minf(_anim_owed + pd, ANIM_OWED_MAX)
			_anim_n += 1
			if per == 0 or _anim_n % per != 0:
				if _carry_busy:
					_seat_pods()
				prof_usec += Time.get_ticks_usec() - t0
				Hitch.lap("model", t0)
				return
		if not _pose_slot(pd):
			if _carry_busy:
				_seat_pods()
			prof_usec += Time.get_ticks_usec() - t0
			Hitch.lap("model", t0)
			return
		pd += _anim_owed
		_anim_owed = 0.0
		_crude = per >= crude_from
		_lite = lite_pose and per >= 2
		_plain = _crude or _lite
		if _crude:
			poses_crude += 1
		else:
			poses_full += 1
		if census:
			_cs_add(3 if _crude else (2 if _lite else 1))
		if TsfParts.on:
			TsfParts.tick(self)  # (--tsf-parts, a test flag)
		if not _clingers.is_empty():
			_chew(pd)
		posed_t += pd
		if _probe_on:
			_pose_probe(pd)
		else:
			_pose_or_far(pd)
		if TsfParts.pad > 0:
			TsfParts.after()  # (--tsf-pad, a test)
		_crude = false
		_lite = false
	if _carry_busy:
		_seat_pods()
	prof_usec += Time.get_ticks_usec() - t0
	Hitch.lap("model", t0)


## THE POSE BUDGET (perf pass 2026-12-05, THE SEAWALL): past POSE_BUDGET full poses in a frame, another machine (never
## yours) waits for the next frame with the time gathered, first in line then; a frame with the whole wing near the camera
## posed them all at once (~0.6 ms each). --pose-budget=0: off.
const POSE_BUDGET_DEFAULT := 3
static var pose_budget := -1
static var _pb_frame := -1
static var _pb_n := 0
var _pb_waited := false
var _mine_chk := -1000
var _mine := false


func _pose_slot(pd: float) -> bool:
	if pose_budget < 0:
		pose_budget = POSE_BUDGET_DEFAULT
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pose-budget="):
				pose_budget = int(a.substr(14))
	if pose_budget == 0:
		return true
	var f := Engine.get_process_frames()
	if f - _mine_chk > 60:
		_mine_chk = f
		var mn = get_tree().current_scene if is_inside_tree() else null
		_mine = mn != null and "player_model" in mn and mn.player_model == self
	if _mine:
		return true
	if f != _pb_frame:
		_pb_frame = f
		_pb_n = 0
	if _pb_n >= pose_budget and not _pb_waited:
		_pb_waited = true
		if census:
			_cs_add(4)
		if not _lod_skips:  # (an LOD-spaced one has this frame's time in _anim_owed already)
			_anim_owed = minf(_anim_owed + pd, ANIM_OWED_MAX)
		return false
	_pb_n += 1
	_pb_waited = false
	return true


func _catch_up(gun := false) -> void:
	if _anim_owed > 0.0 and not _far and is_inside_tree():
		if gun and catch_up_every > 1 and _lod_skips:
			var f := Engine.get_physics_frames()
			if f - _catch_frame < catch_up_every:
				return
			_catch_frame = f
		var d := _anim_owed
		_anim_owed = 0.0
		if census:
			_cs_add(5)
		var hc := Hitch.ts()  # (--cpuprof: mdl.catchup, the poses a gameplay read forced, apart from _process's own)
		_pose_or_far(d)
		Hitch.lap_s("mdl.catchup", hc)


## The full pose, or a machine small on screen THE FAR POSE's (far_pose.gd; --far-pose=0: never).
func _pose_or_far(d: float) -> void:
	if not FarPose.on:
		_pose(d)
		return
	var hf := Hitch.ts()
	if anim_lod and visible and FarPose.run(self, d):
		if hf: Hitch.lap_s("mdl.far", hf)
		return
	_pose(d)
	if _fp != null:
		FarPose.after_full(self, d)


func _set_fire_lead(i: int) -> void:
	if i == _fire_lead or not _stc_fire:
		_fire_lead = i
		return
	_fire_lead = i
	var bn := "v3_fire_r" if i == 1 else "v3_fire"
	var bk: String = bn if rig == RIG else bn + "|" + shape_key()
	if not _stance_cache.has(bk):
		_stance_cache[bk] = _stance_of(STANCE_PRESETS[bn])
	stance_xf()
	_stc_brace = _stance_cache[bk]
	_blend_stance(smoothstep(0.0, 1.0, _brace))


## Fold leg i by s metres (vertical) at the knee, the ankle staying under the hip as it was and the
## sole keeping its pitch: the foot on higher ground.
func _shorten_leg(i: int, s: float, hip_deg: float) -> void:
	var thigh := _lpose[i * 4]
	var knee := _lpose[i * 4 + 1]
	var tw := deg_to_rad(hip_deg + thigh)
	var k := deg_to_rad(knee)
	var fwd := _thigh * sin(tw) + _shin * sin(tw + k)
	var dn := _thigh * cos(tw) + _shin * cos(tw + k)
	var ik := _leg_ik(fwd, dn - minf(s, FOOT_SHORTEN_MAX) / cos(deg_to_rad(_lpose[i * 4 + 3])))
	thigh = rad_to_deg(ik.x) - hip_deg
	knee = rad_to_deg(ik.y)
	legs[i].rotation.x = deg_to_rad(thigh)
	shins[i].rotation.x = deg_to_rad(knee)
	feet[i].rotation.x = deg_to_rad(_lpose[i * 4 + 2] - hip_deg - thigh - knee)


## Two-bone leg IK in the leg's plane: the ankle `fwd` ahead of and `dn` below the hip joint ->
## Vector2(thigh's world angle, knee) in radians (+ thigh forward, the knee bending negative).
func _leg_ik(fwd: float, dn: float) -> Vector2:
	var d := clampf(sqrt(fwd * fwd + dn * dn), 0.5, _thigh + _shin - 0.001)
	var a := acos(clampf((_thigh * _thigh + d * d - _shin * _shin) / (2.0 * _thigh * d), -1.0, 1.0))
	var kn := acos(clampf((_thigh * _thigh + _shin * _shin - d * d) / (2.0 * _thigh * _shin), -1.0, 1.0))
	return Vector2(atan2(fwd, dn) + a, kn - PI)


## This model's stance: its style's preset (STYLE_STANCE), or the default one (STANCE_ACTIVE, or
## --stance= for every model). Worked out once per preset, copied once per model: no per-frame cost.
func _apply_stance() -> void:
	if stance_preset == "":
		_stance_ik()
	var nm := stance_preset
	if nm == STANCE_ACTIVE and STYLE_STANCE.has(style):  # (an explicit --stance= wins)
		nm = STYLE_STANCE[style]
	var ck: String = nm if rig == RIG else nm + "|" + shape_key()  # (worked out on this model's own legs)
	if not _stance_cache.has(ck):
		_stance_cache[ck] = _stance_of(STANCE_PRESETS[nm])
	var c: Dictionary = _stance_cache[ck]
	if nm == STYLE_STANCE.get(style, "") and STYLE_BRACE.has(style):
		var bn: String = "v3_support" if gun_two_hand and not two_hand_armless() else STYLE_BRACE[style]
		if bn == "v3_fire" and "--fire-stance=old" in OS.get_cmdline_user_args():  # (tests: the old firing brace, held no longer than the guns)
			bn = "wide"
		_stc_fire = bn == "v3_fire"
		if _stc_fire and _fire_lead == 1:
			bn = "v3_fire_r"
		var bk: String = bn if rig == RIG else bn + "|" + shape_key()
		if not _stance_cache.has(bk):
			_stance_cache[bk] = _stance_of(STANCE_PRESETS[bn])
		_stc_idle = c
		_stc_brace = _stance_cache[bk]
		_sp_toe = PackedFloat32Array([0.0, 0.0])  # (this model's own arrays: _blend_stance writes them)
		_sp_arm = PackedFloat32Array([0.0, 0.0])
		_st_thigh = PackedFloat32Array([0.0, 0.0])
		_st_knee = PackedFloat32Array([0.0, 0.0])
		_st_lat = PackedFloat32Array([0.0, 0.0])
		_blend_stance(0.0)
		return
	_sp_toe = c["toe"]
	_sp_weight = c["weight"]
	_sp_torso = c["torso"]
	_sp_head = c["head"]
	_sp_arm = c["arm"]
	_st_thigh = c["thigh"]
	_st_knee = c["knee"]
	_st_lat = c["lat"]


## One preset's values: two-bone IK in each leg's plane puts the ankle the POSE_UP way (foot flat)
## but lower by the drop and, for the right leg, set back by the stagger; the splay keeps both feet
## where they'd be with the pelvis centred. (The arrays are shared read-only by every model using it.)
func _stance_of(sp: Dictionary) -> Dictionary:
	var th := PackedFloat32Array([0.0, 0.0])
	var kn := PackedFloat32Array([0.0, 0.0])
	var la := PackedFloat32Array([0.0, 0.0])
	var wt: float = sp["weight"]
	var lv: Vector2 = POSE_UP["leg_l"]
	var t0 := deg_to_rad(lv.x)
	var k0 := deg_to_rad(float(POSE_UP["shin_l"]))
	var fwd0 := _thigh * sin(t0) + _shin * sin(t0 + k0)
	var h1 := (_thigh * cos(t0) + _shin * cos(t0 + k0) + _ankle) * (1.0 - float(sp["drop"]))
	var ta := tan(deg_to_rad(float(sp["abduct"])))
	for i in 2:
		var lat := atan(ta - wt / h1 if i == 0 else ta + wt / h1)
		var fwd := fwd0 - float(sp["stagger"] if i == 1 else sp.get("stagger_l", 0.0)) * (_thigh + _shin + _ankle)
		var ik := _leg_ik(fwd, h1 / cos(lat) - _ankle)
		th[i] = rad_to_deg(ik.x - t0)
		kn[i] = rad_to_deg(ik.y - k0)
		la[i] = rad_to_deg(lat)
	return {"toe": PackedFloat32Array([sp["toe_out"], float(sp["toe_out"]) + float(sp["toe_out_r"])]), "weight": wt,
		"torso": float(sp["torso"]), "head": float(sp["head"]), "arm": PackedFloat32Array([sp["arm_l"], sp["arm_r"]]),
		"thigh": th, "knee": kn, "lat": la}


## (the Developer 2026-11-16: "with a sword in hand it for some reason stops the shield block pose when you are actively blocking with
## the shield attack key": sword_two_hand stays on for the one-handed grip too, which kept the block's stance off; now only both
## hands on the sword do. Lowered, the sword's own stance comes back.)
func _shield_stance() -> void:
	var on := shield_fitted and shield_block and not shield_broken and knife_hand < 0 and not (sword_two_hand and not sword_one_hand) and is_v3(style)
	if on == _sblock_stance:
		return
	_sblock_stance = on
	stance_xf()
	if on:
		var bn := "v3_shield" if shield_side == 0 else "v3_shield_r"
		var bk: String = bn if rig == RIG else bn + "|" + shape_key()
		if not _stance_cache.has(bk):
			_stance_cache[bk] = _stance_of(STANCE_PRESETS[bn])
		_stc_idle = _stance_cache[bk]
		_stc_brace = _stance_cache[bk]
		_brace_set = -1.0  # (blended in on the next frame)
	elif knife_hand < 0 and sword_two_hand:
		var c := _stance_of(STANCE_PRESETS["v3_sword"])  # (the swordsman's again, as MechV3.hold_sword gives it)
		_stc_idle = c
		_stc_brace = c
		_brace_set = -1.0
	elif knife_hand < 0:
		_apply_stance()


var gs_move := 0.0  # contribution of the normal gait to a moving sword chain


func gs_walk_weight() -> float:
	return smoothstep(0.0, 1.0, gs_move)


func _motion(delta: float) -> void:
	if delta <= 0.0:
		return  # the silhouette bake: the rest pose
	var dt := clampf(delta, 0.0005, 0.05)
	# First the elbows fold under the hit, then the weight comes forward.
	# Keep this outside the solver so the native and script poses agree.
	if ram_load > 0.0 or _ram_w > 0.0:
		var load_w := smoothstep(0.0, 0.24, ram_load) if not fallen and stance < 0.3 else 0.0
		_ram_w = move_toward(_ram_w, load_w, dt * (10.0 if load_w > _ram_w else 5.0))
		_ram_burn = move_toward(_ram_burn, minf(1.0, ram_drive) if load_w > 0.0 else 0.0, dt * 5.5)
		_ram_recoil = smoothstep(0.0, 0.085, ram_time) * (1.0 - smoothstep(0.09, 0.31, ram_time))
		_ram_recoil += 0.055 * ram_load * sin(ram_time * TAU / 0.22)
	# (the Type-92's block: snapped up quickly, lowered a touch slower; knocked aside fast, recovering slowly)
	var bw := 1.0 if shield_fitted and (shield_block or shield_broken) else 0.0
	if shield_fitted and sword_act == "arc" and sword_u < 0.85:
		# (through a spin or pivot, the Developer 2026-11-08: the shield swung out and showed its back: it comes up
		# part way into the block's guard, upright before the chest, and goes back down as the turn ends; looks only)
		bw = maxf(bw, SHIELD_ARC_GUARD)
	_sblock_w = move_toward(_sblock_w, bw, dt * (7.0 if bw > _sblock_w else 4.0))
	var pw := 1.0 if shield_punch and shield_fitted and not shield_broken else 0.0
	_spunch_w = move_toward(_spunch_w, pw, dt * (16.0 if pw > _spunch_w else 5.0))
	_shield_stance()
	_sbroken_w = move_toward(_sbroken_w, 1.0 if shield_broken else 0.0, dt * (9.0 if shield_broken else 1.5))
	_hover_t += dt
	var on_ground := grounded or fallen  # (knocked down: lying there, legs still)
	if not on_ground and _was_grounded:
		_t_air = 0.0
	if on_ground and not _was_grounded and _t_air > 0.3:
		_t_land = 0.0
		_land_amt = clampf(-_vloc.y / 14.0, 0.3, 1.0)
		_hard_k = clampf((-_vloc.y - HARD_LAND_V) / (HARD_LAND_FULL - HARD_LAND_V) * 0.7 + 0.3, 0.0, 1.0) if -_vloc.y >= HARD_LAND_V else 0.0
	_was_grounded = on_ground
	_t_air += dt
	_t_land += dt
	var skim := on_ground and not fallen and throttle > 0.6  # boost-skimming: on the units, not the legs
	_skim = move_toward(_skim, 1.0 if skim else 0.0, dt * 4.0)
	_vdash_s = move_toward(_vdash_s, clampf(vdash, -1.0, 1.0), dt * VDASH_EASE)
	if DynPose.on():
		DynPose.step(self, dt, on_ground)  # (the --dynpose mock-up: the Alt dash's throw, the skim's lean and trail)
	_air = move_toward(_air, 0.0 if on_ground and not skim else 1.0, dt * 9.0)
	_flame_k = move_toward(_flame_k, 0.0 if (on_ground and maxf(throttle, plume_lit) < 0.6) or legs_air or units_dead else 1.0, dt * (12.0 if units_dead else (3.0 if on_ground or legs_air else 8.0)))  # (plume_lit: the TSF BUILDER's PLUMES)
	var jet_t := 1.0 if (throttle > 0.25 and not on_ground) or skim else 0.0
	_jet = move_toward(_jet, jet_t, dt * (4.0 if jet_t > _jet else 2.5))
	var climb_t := 0.0
	if not on_ground and not legs_air and throttle > 0.2:
		var tdl := thrust_dir.length()
		var t_up := smoothstep(0.25, 0.6, thrust_dir.y) * (1.0 - smoothstep(0.3, 0.8, Vector2(thrust_dir.x, thrust_dir.z).length())) if tdl > 0.1 else 0.0
		var v_up := smoothstep(2.0, 9.0, _vloc.y)
		climb_t = maxf(t_up, v_up) * (1.0 - smoothstep(CLIMB_SLOW.x, CLIMB_SLOW.y, Vector2(_vloc.x, _vloc.z).length()))
	_climb_k = move_toward(_climb_k, climb_t, dt * CLIMB_RATE)
	GroundSkate.step(self, dt, on_ground)
	_gsk_now = GroundSkate.weight(self)
	_crouch_s = move_toward(_crouch_s, clampf(maxf(maxf(crouch, _sword_crouch * 0.9 if sword_two_hand or sword_act == "levi" or sword_act == "ground" or sword2_act == "ground" else 0.0), punch_crouch), 0.0, 1.0), dt * 6.0)
	var h := Vector2(_vloc.x, _vloc.z).length()
	_slide = move_toward(_slide, 1.0 if sliding and on_ground and not fallen else 0.0, dt * (6.0 if sliding else 3.0))
	if _slide > 0.0:
		h *= 1.0 - _slide  # (sliding: no stride, the feet braced)
		_crouch_s = maxf(_crouch_s, float(rig.get("slide_crouch", SLIDE_CROUCH)) * _slide)  # (a rig's own: the F-15's short thighs and long shins look near straight-legged at the F-4's)
	# (turning on the spot, a pivot / spin: the legs step round it, sideways to the turn: 2026-10-17 footwork)
	var h_move := h  # (the travel alone, not the turn's steps)
	var ht := absf(_yaw_rate) * PilotMech.TURN_STEP_M if on_ground and not fallen else 0.0
	if ht > h and ht > 2.0 and (not _ma.has("turn") or _legs_crawl()):  # (a rig with its own turn steps keeps its travel as it is; not on the crawl or the limp: _legs_crawl)
		_gdir = _turn_dir(_gdir, Vector2(-signf(_yaw_rate), 0.3).normalized(), 1.0 - exp(-6.0 * dt))
	h = maxf(h, ht)
	if sword_act == "mocap":
		h = 0.0  # (a motion-captured sword move: the clip has the legs, no steps of the gait's)
	if sword_act == "levi" and PilotMech.PIROUETTE and absi(sword_var) != SwordMoves.FLURRY_VAR:
		h_move = 0.0  # (the hips not turned to the travel either)
		h = 0.0  # (THE PIROUETTE, the Developer 2026-12-09 "check the spin animation works whilst running forward, seemed to be a slight
		# glitch": three turns in 0.9 s had the turn's steps and the run's stride swinging round with the hull; the feet braced, crouched, slid)
	# (THE GROUND SWORD STYLE, SwordGround: a move's clip has the legs as the mocap's; standing still on the legs with the blade out,
	# the style's guard stance (its feet set, the weight breathing over them), eased out as it walks off)
	_gs_legs = SwordGround.legs(self) if sword_held and on_ground and not fallen and stance < 0.3 else []
	var move_cut := not _gs_legs.is_empty() and (sword_var if sword_act == "ground" else sword2_var) <= SwordGround.FIN and gs_move > 0.0
	if not _gs_legs.is_empty() and not move_cut:
		h = 0.0
	var gs_on := sword_held and on_ground and not fallen and stance < 0.3 and throttle < 0.3 and h < GS_STILL and SwordMoves.in_hand(self) 		and (sword_act == "" or sword_act == "guard" or sword_act == "ground") and sword_act != "draw"
	_gs_w = move_toward(_gs_w, 1.0 if gs_on else 0.0, dt * (2.5 if gs_on else 6.0))
	_gs_t += dt
	# (THE LANDING SLIDE: no steps from the moment it's down. h only fades with _slide, and 2.5 m/s is a full walk: at 90 m/s the gait
	# came up, not down, through the slide's first third of a second, its cycle racing with the speed: the legs whirled, sideways and
	# on the diagonal most; the Developer 2026-12-15, "some angles/conditions they still bicycle kick / scooby doo legs")
	_amp = lerpf(_amp, clampf(h / (2.5 if planted_gait else 12.0), 0.0, 1.0) if on_ground and not fallen and not sliding else 0.0, 1.0 - exp(-(14.0 if sliding and on_ground else 5.0) * dt))  # (planted: the full gait from a slow walk up: a part-blended IK skates)
	var run_to := clampf((h - 12.0) / 20.0, 0.0, 1.0)
	if planted_gait:  # (the walk and run blend between this machine's own walk and run speeds: tests may slow them)
		var sp := _leg_speeds()
		var w0 := sp.x * 1.1
		run_to = clampf((h - w0) / maxf(sp.y - w0, 1.0), 0.0, 1.0)
	_run = lerpf(_run, run_to, 1.0 - exp(-3.0 * dt))
	_bound = lerpf(_bound, 1.0 if on_ground and throttle > 0.6 else 0.0, 1.0 - exp(-3.0 * dt))
	if h > 2.0 and ht <= Vector2(_vloc.x, _vloc.z).length():
		_gdir = _turn_dir(_gdir, Vector2(_vloc.x, _vloc.z) / h, 1.0 - exp(-6.0 * dt))
	var ta := rad_to_deg(atan2(_gdir.x, _gdir.y))  # (0 ahead, +90 right, +-180 back)
	var hy := ta if absf(ta) <= 110.0 else ta - signf(ta) * 180.0
	var hk := (1.0 if run_mode else smoothstep(STRAFE_RUN_BLEND.x, STRAFE_RUN_BLEND.y, _run)) if planted_gait and on_ground and not fallen and h > 2.0 else 0.0
	var hmax := STRAFE_HIPS_MAX
	if not _ma.is_empty():
		# (a rig with its own moves, the F-4: the hips turn into the travel walking and running alike, the legs on the diagonal with
		# their own walk or run and the chest twisted back onto the aim; a slow shuffle keeps the sidestep. Backwards past
		# STRAFE_BACK, held either side of it so the hips do not flick across. The Developer 2026-11-11: "a proper sideways blend
		# walk / run rather than sidestepping")
		if absf(ta) > STRAFE_BACK.y:
			_strafe_back = true
		elif absf(ta) < STRAFE_BACK.x:
			_strafe_back = false
		hy = ta - signf(ta) * 180.0 if _strafe_back else ta
		hk = smoothstep(1.5, 4.0, h_move) if planted_gait and on_ground and not fallen else 0.0
		hk *= 1.0 - smoothstep(0.0, 1.0, _skim)  # (on the jets, not running: the hips kept square, as the Alt dash; the Developer 2026-12-10 "the shift sideways movement causes torso to be very skewed", the hips were turned up to ~70 deg to the travel, the chest wrung back against them)
		hmax = float(rig.get("strafe_hips_max", STRAFE_HIPS_MAX))
	_leg_yaw = lerpf(_leg_yaw, clampf(hy, -hmax, hmax) * hk, 1.0 - exp(-5.0 * dt))
	var la := deg_to_rad(ta - _leg_yaw)
	_gdir_leg = Vector2(sin(la), cos(la))
	if _gdir_leg.y < -0.25:
		_gback = true
	elif _gdir_leg.y > 0.25:
		_gback = false
	_aim_p = _spring(_aim_p, clampf(aim.x, deg_to_rad(-40.0), deg_to_rad(30.0)), 11.0, 0.8, dt)
	_aim_y = _spring(_aim_y, clampf(aim.y, deg_to_rad(-60.0), deg_to_rad(60.0)), 9.0, 0.8, dt)
	_fire_hold = maxf(_fire_hold - dt, 0.0)
	_fire_stance = maxf(_fire_stance - dt, 0.0)
	for i in 2:
		_fire_side[i] = maxf(_fire_side[i] - dt, 0.0)
	for i in 2:
		var only: bool = _fire_side[i] > 0.0 and _fire_side[1 - i] <= 0.0 and not _arm_free[i]
		onehand[i] = move_toward(onehand[i], 1.0 if only else 0.0, dt * 4.0)
	_arms_k = move_toward(_arms_k, maxf(arms_up, 1.0 if _fire_hold > 0.0 else 0.0), dt * 5.0)
	if not _stc_brace.is_empty():
		# Braced (STYLE_BRACE): firing or the arms up, the pintles out, or setting off.
		var bt := maxf(maxf(maxf(maxf(_arms_k, 1.0 if pintles_out else 0.0), clampf(_amp * 3.0, 0.0, 1.0)), _two_k if gun_two_hand else 0.0), 1.0 if _fire_stance > 0.0 and _stc_brace != _stance_cache.get("wide" if rig == RIG else "wide|" + style) else 0.0)
		_brace = move_toward(_brace, bt, dt * BRACE_RATE)
		var bs := smoothstep(0.0, 1.0, _brace)
		if _stc_xf < 1.0:
			_stc_xf = minf(_stc_xf + dt / STANCE_XF, 1.0)
			_blend_stance(bs)
		elif absf(bs - _brace_set) > 0.002:
			_blend_stance(bs)
	for i in 2:
		_rkick[i] = move_toward(_rkick[i], 0.0, dt * 12.0)  # (back to rest inside a round's cycle: each round a visible rock, 2026-10-16)
		_rflash[i] = maxf(_rflash[i] - dt, 0.0)
		var rf := _rflash_mi[i]
		rf.visible = _rflash[i] > 0.0
		if rf.visible:
			rf.scale = Vector3.ONE * randf_range(2.2, 3.8)


## --pose-probe (docs/native_pose_plan.md step 1): each regular pose timed, then every part it changed written again with the
## same transform and timed: the share of a pose that's Node3D writes (a native port leaves those) against its maths. A
## POSEPROBE line every 300 poses (all machines together).
static var _probe_on := "--pose-probe" in OS.get_cmdline_user_args()
static var _probe := PackedInt64Array([0, 0, 0, 0, 0, 0])  # poses, pose us, rewrite us, parts changed, parts looked at, poses walking (gait on)
var _probe_nodes: Array[Node3D] = []
var _probe_tag := ""
static var _probe_by := {}  # tag -> [poses, us]


## (the probe) whose machine this is: the player's own, or the first script above it (wingman, remote_pilot, allies...)
func _probe_owner() -> String:
	var mn = get_tree().current_scene
	if mn != null and "player_model" in mn and mn.player_model == self:
		return "player"
	var n := get_parent()
	for _k in 8:
		if n == null:
			break
		var sc = n.get_script()
		if sc != null and not String(sc.resource_path).get_file().begins_with("mech_"):
			var t := String(sc.resource_path).get_file().get_basename()
			if t == "wingman" and "flight" in n and String(n.flight) != "":
				t += ":" + String(n.flight)
			return t
		n = n.get_parent()
	return "other"


func _pose_probe(pd: float) -> void:
	if _probe_nodes.is_empty() or _probe_nodes.any(func(x): return not is_instance_valid(x)):
		_probe_nodes.clear()
		for c in find_children("*", "Node3D", true, false):
			_probe_nodes.append(c)
	var before: Array[Transform3D] = []
	before.resize(_probe_nodes.size())
	for i in _probe_nodes.size():
		before[i] = _probe_nodes[i].transform
	var t0 := Time.get_ticks_usec()
	_pose(pd)
	var t1 := Time.get_ticks_usec()
	var changed: Array[Node3D] = []
	for i in _probe_nodes.size():
		if _probe_nodes[i].transform != before[i]:
			changed.append(_probe_nodes[i])
	var t2 := Time.get_ticks_usec()
	for n in changed:
		n.transform = n.transform
	var t3 := Time.get_ticks_usec()
	if _probe_tag == "":
		_probe_tag = _probe_owner()
	var pb: Array = _probe_by.get(_probe_tag, [0, 0])
	pb[0] += 1
	pb[1] += t1 - t0
	_probe_by[_probe_tag] = pb
	_probe[0] += 1
	_probe[1] += t1 - t0
	_probe[2] += t3 - t2
	_probe[3] += changed.size()
	_probe[4] += _probe_nodes.size()
	if _stance_k > 0.0 or _amp > 0.01:
		_probe[5] += 1
	if _probe[0] % 300 == 0:
		var n := float(_probe[0])
		LogBatch.out("POSEPROBE %d poses: pose %.3f ms, its %.1f changed parts (of %.0f) written again %.3f ms (%.0f%% of the pose); on the legs (gait or stance) %.0f%% of poses" % [
			_probe[0], _probe[1] / n / 1000.0, _probe[3] / n, _probe[4] / n, _probe[2] / n / 1000.0, 100.0 * _probe[2] / maxf(_probe[1], 1.0), 100.0 * _probe[5] / n])
		var parts := PackedStringArray()
		for k in _probe_by:
			parts.append("%s %d poses %.0f%% of the time (%.3f ms each)" % [k, _probe_by[k][0], 100.0 * _probe_by[k][1] / maxf(_probe[1], 1.0), _probe_by[k][1] / maxf(_probe_by[k][0], 1.0) / 1000.0])
		LogBatch.out("POSEPROBE by machine: " + "; ".join(parts))


var blade_chain: SwordGround.Chain

func _pose(delta: float) -> void:
	if not _eye_restore.is_empty():
		_eye_reset()
	var hq := Hitch.ts()  # (--cpuprof: mdl.* the pose's parts, perf 2026-11-28; 'model' is the whole)
	if not _poff_undo.is_empty():
		PoseOffsets.restore(self)  # (a mod's pose fixes off: the game poses from its own)
	if dance != null:
		dance.before()
	if _brace_w > 0.0:
		hips.position.z = 0.0  # (THE LATCH moved it off the wall; nothing else in the pose always sets it)
	var s := stance
	var td := thrust_dir.limit_length(1.5)
	# Upright -> attack glide with the stance, eased so the change of posture doesn't snap.
	_stance_eased = lerpf(_stance_eased, s, 1.0 - exp(-10.0 * delta))
	var se := smoothstep(0.0, 1.0, _stance_eased)
	_flavour(delta, se)
	_motion(delta)
	hq = Hitch.lap2("mdl.motion", hq)
	var pskip := pose_skip if _anim_depth > 20.0 else 0  # (--pose-skip, tests)
	if pskip & SK_MIN:
		return
	if _k_up.is_empty():
		_k_up = _pack(POSE_UP)
		if is_v3(style):
			_k_up[K_UNIT] = UNIT_PARK_V3  # (V3's units park facing straight down, the Developer 2026-10-14)
		_k_glide_base = _pack(POSE_GLIDE)
		_k_dive_base = _pack(POSE_DIVE)
		_k_flare_base = _pack(POSE_FLARE)
		_k_glide_ski = _pack(_with(POSE_GLIDE, SKI_GLIDE))
		_k_dive_ski = _pack(_with(POSE_DIVE, SKI_DIVE))
		_k_flare_ski = _pack(_with(POSE_FLARE, SKI_FLARE))
		_k_flare_fp = _pack(_with(POSE_FLARE, FP_FLARE))
		_k_flare_ski_fp = _pack(_with(_with(POSE_FLARE, SKI_FLARE), FP_FLARE))
		_k_glide_skate = _pack(_with(POSE_GLIDE, SKATE_GLIDE))
		_k_dive_skate = _pack(_with(POSE_DIVE, SKATE_DIVE))
		_k_haf = _pack(POSE_HAF)
	var np := noe_pose_now()
	var skate := np == "skate"
	_k_glide = _k_glide_skate if skate else (_k_glide_ski if np == "ski" else _k_glide_base)
	_k_dive = _k_dive_skate if skate else (_k_dive_ski if np == "ski" else _k_dive_base)
	if np == "auto" and _stance_eased > 0.01:
		if not _k_noe_var.has("crouch"):
			_k_noe_var["crouch"] = [_pack(_with(POSE_GLIDE, NOE_LEGS["crouch"][0])), _pack(_with(POSE_DIVE, NOE_LEGS["crouch"][1]))]
		var wp := (global_position if is_inside_tree() else Vector3.ZERO) + Game.origin  # (the far silhouette's bake poses it out of the tree, delta 0: no engine error printed per model built)
		var agl := wp.y - Terrain.height(wp.x, wp.z)
		_noe_low = move_toward(_noe_low, 1.0 - smoothstep(NOE_AUTO_LOW, NOE_AUTO_HIGH, agl), delta * 1.2)
		if _kg_auto.size() != K_SIZE:
			_kg_auto.resize(K_SIZE)
			_kd_auto.resize(K_SIZE)
		var cg: PackedFloat32Array = _k_noe_var["crouch"][0]
		var cd: PackedFloat32Array = _k_noe_var["crouch"][1]
		for k in K_SIZE:
			_kg_auto[k] = lerpf(_k_glide_base[k], cg[k], _noe_low)
			_kd_auto[k] = lerpf(_k_dive_base[k], cd[k], _noe_low)
		_k_glide = _kg_auto
		_k_dive = _kd_auto
	if NOE_LEGS.has(np):
		if not _k_noe_var.has(np):
			_k_noe_var[np] = [_pack(_with(POSE_GLIDE, NOE_LEGS[np][0])), _pack(_with(POSE_DIVE, NOE_LEGS[np][1]))]
		_k_glide = _k_noe_var[np][0]
		_k_dive = _k_noe_var[np][1]
	_k_flare = _k_flare_ski if np == "ski" else _k_flare_base
	if fp_body:
		_k_flare = _k_flare_ski_fp if np == "ski" else _k_flare_fp
	if _pb.size() != K_SIZE:
		_pb.resize(K_SIZE)
	for k in K_SIZE:
		_pb[k] = _k_up[k]
	_mix_in(_k_glide, se)
	# Flavour: dig in when pushing (the dive look in NOE, a light lean when hovering), tip back
	# into a flare when braking.
	_mix_in(_k_dive, maxf(dive.x, 0.0) * se)
	_mix_in(_k_glide, maxf(dive.x, 0.0) * 0.22 * (1.0 - se))
	_mix_in(_k_flare, maxf(flare.x, 0.0) * lerpf(0.45, 1.0, se))
	# (NOE's twin-blade spin, SwordCqb "levi", the Developer 2026-11-08 / GPT: "lock the legs into one compact swept-back
	# silhouette" and "lean the torso into the flight": the deep crouch's legs and the dive's lean through the turns)
	_levi_w = move_toward(_levi_w, 1.0 if sword_act == "levi" or sword_act == "drill" or sword_act == "saw" else 0.0, delta * 6.0)
	if _levi_w > 0.0 and se > 0.0:
		if not _k_noe_var.has("deep"):
			_k_noe_var["deep"] = [_pack(_with(POSE_GLIDE, NOE_LEGS["deep"][0])), _pack(_with(POSE_DIVE, NOE_LEGS["deep"][1]))]
		var lw := SwordMoves.soft(_levi_w) * se
		_mix_in(_k_noe_var["deep"][1], lw)
		_mix_in(_k_dive, LEVI_LEAN * lw)
	if haf > 0.0:
		_mix_in(_k_haf, smoothstep(0.0, 1.0, haf) * se)
	_step_brake(delta)
	var p := _pb
	hq = Hitch.lap2("mdl.mix", hq)
	_cut_chain = (sword2_held or not sword_one_hand) and _cut_active(delta)
	# (THE NATIVE POSE, PoseNative: the gait and legs below worked out in C++, the same sums; its poses return from here)
	var par := false
	var par_ff := footfalls
	var par_t0 := 0
	if PoseNative.usable(self, se, skate):
		if PoseNative.parity:
			par = true
			PoseNative.par_begin(self, delta, se, p)
			par_t0 = Time.get_ticks_usec()
		else:
			var no := PoseNative.run(self, delta, se, p)
			if not no.is_empty():
				hq = Hitch.lap2("mdl.native", hq)
				var n_hip := no[PoseNativeIO.SO_HIP_DEG]
				var n_wg := no[PoseNativeIO.SO_WG]
				var n_gk := no[PoseNativeIO.SO_GK]
				var n_boost := smoothstep(0.8, 1.0, throttle)
				var n_us := _pose_units(delta, td, p, n_hip, n_wg, n_gk, no[PoseNativeIO.SO_FWD_PITCH], n_boost, DynPose.on() and _dp.size() == DynPose.N, pskip)
				Hitch.add_s("mdl.units", n_us)
				_pose_tail(delta, se, p, td, pskip, n_hip, no[PoseNativeIO.SO_BODY_DEG], n_wg, n_gk, no[PoseNativeIO.SO_KS], 0.0, no[PoseNativeIO.SO_BETA], no[PoseNativeIO.SO_UP], no[PoseNativeIO.SO_HMAX], no[PoseNativeIO.SO_HMIN], n_boost, hq)
				return
	if _np_live:
		PoseNative.pull(self)  # (its leg state was the C++'s: back for the script's own gait and legs)

	# --- Jump mode: walk / run / strafe on the legs, a leg jump, hanging on the units --------
	var up := 1.0 - se
	var wg := up * (1.0 - _air)  # on the legs
	var wair := up * _air  # in the air (a leg jump blending into the hover legs by _jet)
	var sq := 0.0  # touchdown squash
	if _t_land < 1.2:
		sq = _land_amt * (_t_land / 0.06 if _t_land < 0.06 else exp(-(_t_land - 0.06) * 4.5))
	# (a dangerously hard one: down hard in 0.08 s, held to 0.5 s, up slowly by HARD_LAND_T)
	_hard_env = 0.0
	if _hard_k > 0.0 and _t_land < HARD_LAND_T and not fallen:
		var tl := _t_land
		_hard_env = _hard_k * (tl / 0.08 if tl < 0.08 else (1.0 if tl < 0.5 else 1.0 - smoothstep(0.5, HARD_LAND_T, tl)))
		sq = maxf(sq, _hard_env)
	var wc := wg * clampf(maxf(_crouch_s, sq), 0.0, 1.0)
	var ks := maxf(wg - wc, 0.0) * (1.0 - _amp)  # the standing stance's weight
	_stance_k = ks
	var beta := lerpf(lerpf(PG_BETA if planted_gait else 0.6, PG_RUN_BETA if planted_gait else 0.36, _run), 0.28, _bound)  # fraction of a leg's cycle on the ground (planted: a clear flight phase running)
	var gk_full := wg * _amp  # the gait's weight
	var gk := gk_full * float(rig.get("gait_calm", 1.0))  # (a rig's "gait_calm": a big heavy body rocks less; its feet still step: gk_full)
	# (the Kagerou walks on the planted gait and RUNS on the original stride-driven one: the Developer 2026-10-18, the
	# planted runs "looked awful": "revert to the original run with sliding". The switch has a little hysteresis on the
	# walk-to-run blend, and the cycle's phase carries across it so the legs don't jump.)
	if K89_RUN_OLD and is_k89(style) and _k89_gait() != "old":
		if planted_gait and _run > 0.55:
			planted_gait = false
			_ph_off = _gait_ph - stride
			_xf_t = GAIT_XFADE
			_xf_pose = _lpose.duplicate()
		elif not planted_gait and _run < 0.45:
			planted_gait = true
			_gait_ph = stride + _ph_off
			_xf_t = GAIT_XFADE
			_xf_pose = _lpose.duplicate()
	_xf_t = maxf(_xf_t - delta, 0.0)
	_ph = stride + _ph_off
	if planted_gait:
		_plant_phase(delta, beta)
		_ph = _gait_ph
	# (a rig's own Blender run: its phase from the distance run, its weight up with the run's speed; running on it, the whole body
	# keeps its time: the hips' swing and roll, the chest's twist and nod and the arms ran on the game run's quicker cycle, the
	# Developer 2026-11-10: "the arms are pumping too fast")
	_ra_w = 0.0
	# (THE 360 SLASH: its clip has the legs all the way; the rig's turn-on-the-spot table came back in as the hull slowed and the
	# right foot jumped near its end: Codex's handoff 2026-12-15)
	# (and the sword + gun cuts', SwordGround.gun_cuts: Codex's handoff 2026-12-16)
	var gs_spin := not _gs_legs.is_empty() and (String(_gs_legs[0]).contains("_spin") or String(_gs_legs[0]).begins_with(SwordGround.GUN_CLIP))
	if (not _ra.is_empty() or not _ma.is_empty()) and not gs_spin and not _legs_crawl():  # (a leg at its floor: the gait's own crawl or limp, _legs_crawl)
		# (out of walk mode its own run from the first step, no walk blended in before it: the Developer 2026-11-11, "have the mech
		# begin running automatically with the run animation, dont blend in the walk". Its own sidesteps and backwards walk / run by
		# the way it travels, the hips held square: "proper higher quality sidestep walk and sidestep-run animations ... reverse")
		var rsp := Vector2(_vloc.x, _vloc.z).length()
		var dx := _gdir_leg.x
		var dy := _gdir_leg.y
		var wf := maxf(dy, 0.0) * maxf(dy, 0.0)
		var wb := maxf(-dy, 0.0) * maxf(-dy, 0.0)
		var ws := dx * dx
		# (turning on the spot: its own steps round, the feet planted and twisting as the body turns over them; the Developer
		# 2026-11-11, "animations to position the legs whilst turning sensibly". Authored turning left, mirrored for the right.)
		var wt := 0.0
		if _ma.has("turn") and grounded and not fallen:
			wt = smoothstep(0.4, 1.6, absf(_yaw_rate) * PilotMech.TURN_STEP_M) * (1.0 - smoothstep(1.0, 3.0, rsp))
		var mv := clampf(rsp / 1.5, 0.0, 1.0) * (1.0 - wt)
		# The four possible clips are fixed. Keep scalar weights instead of
		# building a list of [table, weight, mirror] arrays on every pose.
		var side_key := "side_run" if run_mode else "side_walk"
		var back_key := "back_run" if run_mode else "back_walk"
		wf = wf * mv if run_mode and not _ra.is_empty() else 0.0
		ws = ws * mv if _ma.has(side_key) else 0.0
		wb = wb * mv if _ma.has(back_key) else 0.0
		var wsum := wf + ws + wb + wt
		var rate := 0.0
		if wf > 0.0:
			rate += wf * _cycle_rate(_ra, rsp, _yaw_rate)
		if ws > 0.0:
			rate += ws * _cycle_rate(_ma[side_key], rsp, _yaw_rate)
		if wb > 0.0:
			rate += wb * _cycle_rate(_ma[back_key], rsp, _yaw_rate)
		if wt > 0.0:
			rate += wt * _cycle_rate(_ma["turn"], rsp, _yaw_rate)
		if wsum > 0.01:
			_ra_ph = fposmod(_ra_ph + rate / wsum * delta, 1.0)
			_ra_w = minf(wsum, 1.0) * wg * (1.0 - _skim) * (1.0 - smoothstep(0.0, 1.0, _slide))  # (a fast landing: the slide, braced, not the run table at speed; the Developer 2026-11-11)
			# Keep phase advancing in flight and through slides. No joint reads
			# the sampled row until the gait has a nonzero blend weight again.
			if _ra_w > 0.0:
				_ra_row.fill(0.0)
				if wf > 0.0:
					_blend_gait_row(_ra, false, wf, wsum)
				if ws > 0.0:
					_blend_gait_row(_ma[side_key], dx > 0.0, ws, wsum)
				if wb > 0.0:
					_blend_gait_row(_ma[back_key], false, wb, wsum)
				if wt > 0.0:
					_blend_gait_row(_ma["turn"], _yaw_rate < 0.0, wt, wsum)
		if _ra_w > 0.5:
			_ph = _ra_ph * TAU
	var cyc := _ph - PI * beta  # 0 at the left leg's mid-stance
	var rock := PG_SWAY if planted_gait else 1.0  # (the planted gait: its own side-to-side shift over the planted foot)
	# (a rig's "walk_still": walking, the hips and chest don't turn or roll at all, the upper body carried steady over the legs: the
	# Developer 2026-11-10 for the F-4, "for the walk dont rotate the torso at all, possibly not the hips"; running as before)
	var keep_turn := 0.0 if bool(rig.get("walk_still", false)) else 1.0  # (walking and running: "the torso still rotates when walking and running")
	var g_roll := -3.0 * cos(cyc) * gk * (PG_ROLL if planted_gait else 1.0 - 0.5 * _run) * keep_turn  # the pelvis drops on the swing side
	var dl := _drag_side()
	if dl != 0.0:
		g_roll += DRAG_LEAN * dl * wg  # (a dead leg: the hip sags onto it, the weight leant over the good one)
	var g_yaw := (-7.0 * cos(_ph) * _gdir_leg.y * (lerpf(0.3, 0.8, _run) if planted_gait else 1.0) * keep_turn - (0.0 if planted_gait else 10.0) * _gdir.x) * gk  # hips swing with the legs and lead a sidestep (less on planted feet: it would drag them round)
	var lean := -(3.0 + 4.0 * _run + 8.0 * _bound) * _amp * _gdir_leg.y * wg - 14.0 * wc + SLIDE_LEAN * _slide * _gdir.y
	lean -= HARD_LAND_LEAN * _hard_env * wg  # (a hard landing: the hull goes right over)
	var dyn := DynPose.on() and _dp.size() == DynPose.N
	var skim_blend := smoothstep(0.0, 1.0, _skim)
	lean -= (DynPose.skim_lean(self) if dyn else SKIM_LEAN) * skim_blend  # (the boost sprint: leant into the speed, the legs still plumb under it)
	if dyn:
		lean += _dp[DynPose.C_HIP].x * up  # (the Alt dash's dive / brace on top of the drawn lean)
	if planted_gait:
		lean -= lerpf(PG_LEAN.x, PG_LEAN.y, _run) * _amp * maxf(_gdir_leg.y, 0.0) * wg * (lerpf(K89_LEAN, K89_RUN_LEAN, _run) if is_k89(style) else 1.0)  # (the Kagerou keeps its own carriage: the t89n's stoop not taken on)
		lean -= PG_TILT * sin(TAU * fposmod(_ph / PI, 1.0) - 0.6) * gk  # (the pelvis tips forward into each push-off, levels at the strike)
	if _ra_w > 0.0:  # (a rig's own Blender run / moves: their tables' lean)
		lean = lerpf(lean, -_ra_row[2 * RA_LEG], _ra_w)
	# (a sideways jump: upright, only a touch of lean into it, the legs plumb under it: the Developer
	# 2026-10-15, it stayed slanted, legs over to one side, till it landed)
	var hop_roll := -clampf(_vloc.x / 14.0, -1.0, 1.0) * HOP_LEAN * wair * (1.0 - _jet)
	# Air pose: pushing off (legs straight, toes down), tucked, then reaching for the ground.
	var ext := 1.0 - smoothstep(0.05, 0.32, _t_air)
	var reach := clampf((-_vloc.y - 2.0) / 8.0, 0.0, 1.0)
	var vf := clampf(_vloc.z / 70.0, -1.0, 1.0)
	var vr := clampf(_vloc.x / 70.0, -1.0, 1.0)
	var vv := clampf(_vloc.y / 30.0, -1.0, 1.0)

	var hip_deg: float = p[K_HIP] + sway.x * 4.0 + lean
	if _gsk_now > 0.0:  # (THE GROUND SKATE: the hull pitched over its lunge)
		hip_deg = lerpf(hip_deg, GroundSkate.hip_deg(self), _gsk_now)
	var pel_ex := 0.0  # (planted gait: the forward lean past PG_PELVIS_MAX taken by the chest, not the pelvis)
	if planted_gait:
		pel_ex = minf(hip_deg + PG_PELVIS_MAX, 0.0) * clampf(gk * 1.5, 0.0, 1.0)
		hip_deg -= pel_ex
	_hip_last = hip_deg
	var body_deg: float = hip_deg + pel_ex + p[K_TORSO] + (GroundSkate.chest_deg(self) * _gsk_now if _gsk_now > 0.0 else 0.0)
	var yaw_g := deg_to_rad(g_yaw)  # (the gait's own hip swing)
	var yaw_r := yaw_g - deg_to_rad(_leg_yaw)  # (and the strafe run's turn toward the travel: _leg_yaw)
	var dp_roll := (_dp[DynPose.C_ROLL].x + _dp[DynPose.C_SKR].x) * up if dyn else 0.0
	if _gsk_now > 0.0:
		dp_roll = lerpf(dp_roll, GroundSkate.roll_deg(self), _gsk_now)
	# (ONE WRITE EACH to the hips, the chest and the head, perf 2026-12-15: a write to a joint walks every part under it, ~3 us on the
	# hips; they were written 3, up to 5 and up to 3 times here. The same values.)
	var hb := Basis(Vector3.UP, yaw_r) * Basis(Vector3.BACK, bank.x + deg_to_rad(g_roll + hop_roll + dp_roll)) * Basis(Vector3.RIGHT, deg_to_rad(hip_deg))
	var hpos := hips.position
	hpos.x = -0.4 * cos(cyc) * gk * (1.0 - 0.6 * _run) * rock - _sp_weight * ks  # weight over the planted foot
	if planted_gait:
		hpos.z = -lerpf(PG_HIP_FWD.x, PG_HIP_FWD.y, _run) * gk  # (the pelvis over the stance foot, not trailing it)
	hips.transform = Transform3D(hb, hpos)
	var torso_yaw := -1.5 * yaw_g + deg_to_rad(_leg_yaw) + _aim_y.x * (0.25 * up + 0.4 * se * _arms_k)  # shoulders counter the hips; the chest turns a little toward the aim (in NOE, firing, more: the far arm needn't reach across the chest)
	torso_yaw += deg_to_rad(ONEHAND_TWIST) * (onehand[1] - onehand[0]) * up  # (one gun firing: its shoulder leads)
	if shield_fitted and _sblock_w > 0.0:  # (blocking: the shield's shoulder leads, SHIELD_BLOCK_TWIST)
		torso_yaw += deg_to_rad(SHIELD_BLOCK_TWIST) * (-1.0 if shield_side == 0 else 1.0) * smoothstep(0.0, 1.0, _sblock_w) * (1.0 - _sbroken_w) * up
	var trot := Vector3(deg_to_rad(p[K_TORSO] + pel_ex + 8.0 * wc + _sp_torso * ks - (PG_TORSO * _amp * maxf(_gdir.y, 0.0) * wg if planted_gait else 0.0)), torso_yaw, deg_to_rad(-0.8 * g_roll))
	if dyn:
		trot.x += deg_to_rad(_dp[DynPose.C_TORSO].x * up) * (1.0 - _gsk_now)
		trot.z += deg_to_rad(_dp[DynPose.C_TROLL].x * up) * (1.0 - _gsk_now)
	if _gsk_now > 0.0:
		trot.x += deg_to_rad(GroundSkate.chest_deg(self)) * _gsk_now
	var planting := planted_gait and gk > 0.001
	var nod := 0.0
	var twist := 0.0
	if planting:
		# The chest's own weight: a nod forward just after each strike, the shoulders countering the legs.
		var qs := fposmod(_ph / PI, 1.0)
		nod = deg_to_rad(lerpf(PG_NOD.x, PG_NOD.y, _run) * pulse(qs, 0.13, lerpf(0.1, 0.16, _run), lerpf(0.1, 0.2, _run)) * gk)
		twist = deg_to_rad(lerpf(PG_TWIST, PG_RUN_TWIST, _run) * cos(_ph) * _gdir_leg.y * gk)
		trot.x -= nod
		trot.y += twist * keep_turn
	torso.rotation = trot
	var hrot := Vector3(deg_to_rad(-lerpf(0.62, GroundSkate.HEAD_LEVEL, _gsk_now) * body_deg + (_sp_head - _sp_torso) * ks) + _aim_p.x * 0.5 * up, (_aim_y.x * 0.75) * up - torso_yaw - yaw_r, 0.0)
	if planting:  # Stabilise the sensors against the chest's own nod and twist.
		hrot.x += nod * 0.8
		hrot.y -= twist * 0.8 * keep_turn
	head.rotation = hrot
	var fwd_pitch := clampf(-body_deg / 68.0, 0.0, 1.0)  # how far forward the body is (fins sweep)
	var hmax := -1.0
	var hmin := 1e9
	# Feet on the ground under them (on the legs, not knocked down): soles follow the slope, each
	# leg reaches its own ground.
	var gw := 0.0
	if wg > 0.001 and (not _plain or _mine) and (pskip & SK_FEET) == 0 and ground_fn.is_valid() and _dn_t < 0.0 and _rs_t < 0.0 and is_inside_tree() and _ground_feet():
		gw = wg
	var boost_k := smoothstep(0.8, 1.0, throttle)  # boosting: the afterburner's punch
	if wair > 0.001:
		_pendulums(delta, vf, vr, vv)
	var mcw := SwordMocap.leg_w(sword_u) * wg if sword_act == "mocap" else 0.0  # (a motion-captured sword move: its own feet)
	var mc_name := SwordMocap.current
	var mc_u := sword_u
	var mc_mir := false
	if not _gs_legs.is_empty():  # (THE GROUND SWORD STYLE: a move's own feet, SwordGround.legs)
		mc_name = _gs_legs[0]
		mc_u = float(_gs_legs[1])
		mc_mir = bool(_gs_legs[2])
		mcw = SwordMocap.leg_w(mc_u, mc_name) * wg
		if SwordGround.gun_link(self, mc_name, mc_u) and mc_u < SwordMocap.BLEND_IN:
			mcw = wg  # (one sword + gun cut straight into the next: the clips meet there, so the feet don't ease back through the guard)
	# (between moves, standing: the guard stance's feet, as much as it's still (_gs_w); a move eases out into it)
	if not _gs_legs.is_empty() and (sword_var if sword_act == "ground" else sword2_var) <= SwordGround.FIN:
		mcw *= 1.0 - gs_walk_weight()
	var gs_gw := _gs_w * wg * (1.0 - mcw)
	var gs_name := SwordGround.clip_name(self, -1) if gs_gw > 0.001 else ""
	var gs_u := SwordGround.guard_u(self, _gs_t) if gs_gw > 0.001 else 0.0
	hq = Hitch.lap2("mdl.gait", hq)
	var hk_us := 0  # (--cpuprof: mdl.kernel, the gait / IK / leg-height functions inside it: docs/native_pose_plan.md step 2's part)
	# Both IK solves use the same stride, heel strike and foot easing.
	var rr := _pg_reach() if planting else Vector2.ZERO
	var stiff := float(rig.get("gait_stiff", 1.0)) if planting else 0.0
	var strike := lerpf(PG_STRIKE, PG_RUN_STRIKE, _run) * stiff
	var strike_roll := _pg_roll(strike) if planting else Vector2.ZERO
	var foot_ease := 1.0 - exp(-FOOT_EASE * maxf(delta, 0.0)) if planting else 0.0
	for i: int in 2:
		var side := -1.0 if i == 0 else 1.0
		var mc_yaw := 0.0
		# Legs (positive x swings a limb forward; the knee bends with negative shin x). The key
		# pose, then trailing the push, swinging out of a turn and folding on landings.
		var leg_key: int = K_LEG[i]
		var shin_key: int = K_SHIN[i]
		var foot_key: int = K_FOOT[i]
		var thigh := p[leg_key] + sway.x * 16.0 + bob.x * 16.0 + (_st_thigh[i] + _stand_d.x) * ks
		var lat := side * (p[leg_key + 1] + _st_lat[i] * ks + _splay) + swing.x
		var knee := p[shin_key] + sway.x * 10.0 - bob.x * 30.0 + (_st_knee[i] + _stand_d.y) * ks
		if skate and se > 0.01:
			# Skating: on a turn the outside leg pushes out and straightens, the inside one
			# tucks; pushing hard (a turn or the dive) the legs stroke alternately.
			var turn := clampf(bank.x / 0.35, -1.0, 1.0)
			var outk := side * turn  # + this is the outside leg
			var str_k := clampf(absf(turn) + maxf(dive.x, 0.0) * 0.6, 0.0, 1.0)
			var stroke := sin(_hover_t * 2.6 + float(i) * PI)
			lat += se * (8.0 * outk + 6.0 * str_k * maxf(stroke, 0.0))
			knee += se * (16.0 * outk + 10.0 * str_k * maxf(stroke, 0.0))
			thigh += se * (-6.0 * str_k * stroke)
		var fw := hip_deg + thigh + knee + p[foot_key] + bob.x * 14.0 - (_st_thigh[i] + _st_knee[i] + _stand_d.x + _stand_d.y) * ks  # foot pitch in the world
		var ohs := (onehand[0] - onehand[1]) * (1.0 if i == 0 else -1.0) * ks * up  # (standing, one gun firing: that side's foot forward, the other back; the sole kept flat)
		if ohs != 0.0:
			thigh += ONEHAND_STEP * ohs
			knee -= ONEHAND_STEP * 0.6 * absf(ohs)
		var thigh0 := thigh
		var knee0 := knee
		var lat0 := lat
		if gk > 0.001:
			var gp := fposmod(_ph / TAU + (0.0 if i == 0 else 0.5), 1.0)
			if planted_gait and _gback:
				gp = 1.0 - gp  # (walking backwards: the forward cycle played in reverse, the Developer 2026-10-17)
			var struck := (gp < _last_gp[i] - 0.5) if not (planted_gait and _gback) else (_last_gp[i] >= beta and gp < beta and _last_gp[i] - gp < 0.5)
			if struck and gk_full > 0.3 and wg > 0.5 and _skim < 0.5:
				footfalls += 1  # (this leg's foot down: forward its heel strike, backwards its toe)
			_last_gp[i] = gp
			var hk0 := Time.get_ticks_usec() if hq > 0 else 0
			var g := _gait_leg(gp, beta, side)
			if hk0 > 0:
				hk_us += Time.get_ticks_usec() - hk0
			thigh += g.x * gk
			knee += g.y * gk
			fw = lerpf(fw, g.z, gk)
			lat += g.w * gk
			if planted_gait:
				# KEY POSES + IK (the GPT-reviewed approach, 2026-10-14): the ankle's path is planned in the
				# world (planted through the stance, an arc through the swing) under the hips' own planned
				# height (contact, down, passing, up), and a two-bone solve finds thigh and knee, the knee
				# always bending forward. The foot's pitch is its own key-pose curve.
				_pg_dx = side * float((rig["leg"] as Vector3).x) * sin(yaw_g) + lerpf(PG_HIP_FWD.x, PG_HIP_FWD.y, _run) * gk  # (the pelvis's yaw and its ride ahead carry this hip joint forward: the planted ankle stays put)
				_pg_side = side
				var hk1 := Time.get_ticks_usec() if hq > 0 else 0
				var ik := _pg_ik(gp, beta, hip_deg, rr, stiff, strike, strike_roll)
				if hk1 > 0:
					hk_us += Time.get_ticks_usec() - hk1
				thigh = lerpf(thigh, ik.x, gk)
				knee = lerpf(knee, ik.y, gk)
				# (the foot's pitch eased over a few frames: no snap at the strike, the toe-off or the swing's hold, 2026-10-18)
				_fw_s[i] = lerpf(_fw_s[i], ik.z, foot_ease)
				fw = lerpf(fw, _fw_s[i], gk)
				_pg_lift[i] = ik.w * gk
				_pg_swing[i] = gp >= beta
				lat += (_pg_lat_out - g.w) * gk  # (the side-step's lean, not the old gait's forward-phase sweep)
				if gp < beta:  # (the hips' sway over the planted foot taken out of the leg, so the foot stays put)
					lat -= rad_to_deg(asin(clampf(hips.position.x / (_thigh + _shin), -0.5, 0.5))) * gk
				lat -= g_roll  # (and the pelvis's roll: the legs stay plumb under it, the feet where they were)
			if dl == side:  # _drag_side() identified the single dead leg above.
				# (THE DEAD LEG: it takes no steps; trailed behind, near straight, the toe scraping the ground, a
				# little swing as the body lurches on the good one)
				var dk := clampf(_amp * 6.0, 0.0, 1.0) * wg  # (full on as soon as it's moving: a limp has no small version)
				thigh = lerpf(thigh, thigh0 + DRAG_POSE.x + 3.0 * sin(_ph), dk)
				knee = lerpf(knee, knee0 + DRAG_POSE.y, dk)
				fw = lerpf(fw, DRAG_POSE.z, dk)
				lat = lerpf(lat, lat0 + side * DRAG_POSE.w, dk)
				if planted_gait:
					_pg_lift[i] = 0.0
					_pg_swing[i] = false  # (on the ground, scraping: it props the hips while the good leg swings)
		elif planted_gait:
			_pg_lift[i] = 0.0
			_pg_swing[i] = false
		if wc > 0.001:
			thigh = lerpf(thigh, CROUCH.x, wc)
			knee = lerpf(knee, CROUCH.y, wc)
			fw = lerpf(fw, CROUCH.z, wc)
			lat = lerpf(lat, side * (CROUCH.w + float(rig.get("crouch_splay", 0.0))), wc)  # (a rig's own extra splay: wide hips, knees kept out over the feet)
		if wair > 0.001:
			# A leg jump: push, tuck (one knee a little higher), reach.
			var tk := 1.0 - reach
			var at := ext * -14.0 + (1.0 - ext) * (reach * 20.0 + tk * (52.0 + (1.0 if i == 0 else -1.0)))  # (both knees tucked alike)
			var ak := ext * -4.0 + (1.0 - ext) * (reach * -20.0 + tk * -96.0)
			var af := ext * -38.0 + (1.0 - ext) * (reach * 6.0 + tk * -12.0)
			var al := side * (4.0 + 3.0 * tk) - hop_roll  # (plumb under the hips' little lean: no swing over with the sideways speed)
			# Hanging on the units: legs dangling, slightly bent, toes down, swinging on springs
			# like pendulums: speeding up swings them back, braking swings them forward, a
			# sideways push swings them aside; held speed trails them back a little. They settle
			# to a relaxed hang with a slow bob when steady.
			var ht: float = _pend_thigh[i].x
			var hk: float = _pend_knee[i].x
			var hf := hip_deg + ht + hk - 46.0 + 4.0 * sin(_hover_t * 1.7 + i * 1.1) - 0.25 * _pend_thigh[i].y + 18.0 * _climb_k + GROUND_SOLE * smoothstep(0.0, 1.0, _jump_ground) + LOW_SOLE * smoothstep(0.0, 1.0, _jump_low)  # (the climb, the deck, low down: toes less pointed, the sole nearer level)
			var hl: float = side * 6.0 + _pend_lat[i].x
			thigh = lerpf(thigh, lerpf(at, ht, _jet), wair)
			knee = lerpf(knee, lerpf(ak, hk, _jet), wair)
			fw = lerpf(fw, lerpf(af, hf, _jet), wair)
			lat = lerpf(lat, lerpf(al, hl, _jet), wair)
			var sk := smoothstep(0.0, 1.0, _jump_low) * _jet * (1.0 - smoothstep(0.0, 1.0, _climb_k)) * wair  # (THE SURFACE SKATE)
			if sk > 0.001:
				var sp := SKATE_LEAD if i == 0 else SKATE_BACK
				var sb := 3.0 * sin(_hover_t * 1.7 + i * 1.1)  # (a little life)
				var g_th: float = _sa_th[i].x  # (the skate's give: SKATE_GIVE)
				var g_kn: float = _sa_kn[i].x
				thigh = lerpf(thigh, sp.x - hip_deg + 0.3 * sb + g_th - 0.5 * g_kn, sk)  # (a knee taken in: the thigh forward over it, the foot kept under)
				knee = lerpf(knee, sp.y + sb + g_kn, sk)
				fw = lerpf(fw, sp.z + g_th + 0.5 * g_kn, sk)  # (the sole kept level through it: the foot takes the thigh and knee back out, as the hang's hf)
				lat = lerpf(lat, side * 6.0 + 0.5 * _pend_lat[i].x + _sa_lat[i].x, sk)
		if _skim > 0.001:  # (boost-sprinting on the surface: the legs held stiff under the hips, SKIM_STIFF, no trail or swing)
			var skk := skim_blend
			var give := -5.0 * cos(_hover_t * SKIM_BOB.y + 0.4 * i)  # (the knees take the bob)
			thigh = lerpf(thigh, SKIM_STIFF.x - hip_deg + (SKIM_LEAD.x if i == 0 else SKIM_LEAD.y) + _sk_th[i].x - 0.4 * give, skk)
			knee = lerpf(knee, SKIM_STIFF.y + _sk_kn[i].x + give, skk)
			fw = lerpf(fw, SKIM_STIFF.z + 0.3 * _sk_th[i].x, skk)
			lat = lerpf(lat, side * SKIM_STIFF.w + 0.6 * _pend_lat[i].x, skk)
		if absf(_vdash_s) > 0.001 and wg < 0.5:  # (the vertical hard dash: VDASH_UP's crouch, VDASH_DOWN's braced splay)
			var vk := smoothstep(0.0, 1.0, absf(_vdash_s))
			var vp: Vector4 = VDASH_UP if _vdash_s > 0.0 else VDASH_DOWN
			var vw := vk * (VDASH_UP_W if _vdash_s > 0.0 else VDASH_DOWN_W)
			thigh = lerpf(thigh, vp.x - hip_deg + (2.0 if i == 0 else -2.0), vw)  # (a hair of stagger, not mirror-twins)
			knee = lerpf(knee, vp.y, vw)
			fw = lerpf(fw, vp.z, vw)
			lat = lerpf(lat, side * vp.w, vw)
		if dyn and up > 0.001:  # (the --dynpose mock-up: the Alt dash's throw, the skim's trail and swing)
			var dl4 := DynPose.leg(self, i, hip_deg, Vector4(thigh, knee, fw, lat), skim_blend)
			thigh = dl4.x
			knee = dl4.y
			fw = dl4.z
			lat = dl4.w
		if _ra_w > 0.0:  # (the rig's own run: its table's angles; the thigh's from plumb, so less the hips' pitch)
			thigh = lerpf(thigh, _ra_row[i * RA_LEG] - hip_deg, _ra_w)
			knee = lerpf(knee, -_ra_row[i * RA_LEG + 1], _ra_w)
			fw = lerpf(fw, _ra_row[i * RA_LEG + 2], _ra_w)
			lat = lerpf(lat, side * _ra_row[i * RA_LEG + 4], _ra_w)  # (the leg's own lean out, its sidesteps' too)
		for pass_i in 2:  # (the guard stance's feet first, then a move's over them)
			var fw_w := gs_gw if pass_i == 0 else mcw
			if fw_w <= 0.0:
				continue
			# (SwordMocap: the clip's ankle put where it is from this hip joint, scaled leg for leg; the foot's turn and pitch as
			# captured. The Developer 2026-11-21: "follow the feet because otherwise its tippytoeing a lot")
			var mf := SwordMocap.foot(gs_name, gs_u, i) if pass_i == 0 else SwordMocap.foot(mc_name, mc_u, i, mc_mir)
			if not mf.is_empty():
				var an: Vector3 = (mf["a"] as Vector3) * (_thigh + _shin)
				var dn := maxf(-an.y, 0.5)
				var mlat := rad_to_deg(atan2(an.x, dn))
				var ik := _leg_ik(-an.z, sqrt(dn * dn + an.x * an.x))
				thigh = lerpf(thigh, rad_to_deg(ik.x) - hip_deg, fw_w)
				knee = lerpf(knee, rad_to_deg(ik.y), fw_w)
				fw = lerpf(fw, clampf(float(mf["p"]), -40.0, 40.0), fw_w)
				lat = lerpf(lat, mlat, fw_w)
				mc_yaw = lerpf(mc_yaw, deg_to_rad(clampf(float(mf["y"]), -50.0, 50.0)), fw_w)
		if _cut_chain:
			# Keep toe rotation out of the thigh during a cut.
			_cut_turn[i] = mc_yaw * mcw
			mc_yaw -= _cut_turn[i]
		if _xf_t > 0.0:  # (the walk / run gait switch: eased from the legs' pose at the switch, K89_RUN_OLD)
			var xk := smoothstep(0.0, 1.0, 1.0 - _xf_t / GAIT_XFADE)
			thigh = lerpf(_xf_pose[i * 4], thigh, xk)
			knee = lerpf(_xf_pose[i * 4 + 1], knee, xk)
			fw = lerpf(_xf_pose[i * 4 + 2], fw, xk)
			lat = lerpf(_xf_pose[i * 4 + 3], lat, xk)
		var hk2 := Time.get_ticks_usec() if hq > 0 else 0
		var lh := _leg_h(hip_deg + thigh, knee, fw, lat)  # (against level ground, before the slope)
		if hk2 > 0:
			hk_us += Time.get_ticks_usec() - hk2
		_ra_lh[i] = lh
		legs[i].rotation = Vector3(deg_to_rad(thigh), -side * deg_to_rad(_sp_toe[i] * ks) + (deg_to_rad(_ra_row[i * RA_LEG + 5]) * _ra_w if _ra_w > 0.0 else 0.0), deg_to_rad(lat))
		shins[i].rotation = Vector3(deg_to_rad(knee), 0.0, 0.0)  # (all of it: THE LATCH's brace turns the shin freely, and a lone .x kept that twist for good: the leg in the plume, the units splayed into an X)
		feet[i].rotation = Vector3(deg_to_rad(fw - hip_deg - thigh - knee), 0.0, -side * deg_to_rad(_st_lat[i] * ks + _splay))  # (the splay's roll undone: soles flat)
		if mcw > 0.0 or gs_gw > 0.0:
			legs[i].rotation.y += mc_yaw
			feet[i].rotation.z = lerpf(feet[i].rotation.z, -deg_to_rad(lat), maxf(mcw, gs_gw))
		_lpose[i * 4] = thigh
		_lpose[i * 4 + 1] = knee
		_lpose[i * 4 + 2] = fw
		_lpose[i * 4 + 3] = lat
		_reach[i] = lh + (_gc[i] + _ankle * (1.0 / _gnorm.y - 1.0) + FOOT_CLEAR) * gw + (_pg_lift[i] if planted_gait else 0.0)  # hip joint height for this foot to stand on its ground (+ a planned step's lift: the hips don't drop to a raised foot)
		if ((broken >> (4 + i)) & 1) == 0 and not (planted_gait and _pg_swing[i] and gk_full > 0.5 and ((broken >> (5 - i)) & 1) == 0):  # (the planted gait: the planted leg sets the hips; a swing leg capped short of its plan (PG_SWING_KNEE) would hoist them: a hop)
			hmax = maxf(hmax, _reach[i])
			hmin = minf(hmin, _reach[i])
	var hu_us := _pose_units(delta, td, p, hip_deg, wg, gk, fwd_pitch, boost_k, dyn, pskip)
	if par:
		PoseNative.par_end(self, PackedFloat64Array([up, wg, wair, wc, ks, beta, gk_full, gk, hip_deg, body_deg, fwd_pitch, hmax, hmin, footfalls - par_ff]), Time.get_ticks_usec() - par_t0 - hu_us)
	Hitch.add_s("mdl.units", hu_us)
	Hitch.add_s("mdl.kernel", hk_us)
	_pose_tail(delta, se, p, td, pskip, hip_deg, body_deg, wg, gk, ks, gw, beta, up, hmax, hmin, boost_k, hq)


## Keep the planted boot fixed in world space through the 2H and dual
## ground cuts, even when a queued cut changes hands. The mocap still
## drives the hips, the attack and all movement of the player.
var _cut_chain := false
var _cut_turn := Vector2.ZERO
var _cut_plants: Array[Transform3D] = []
var _cut_swing := 0
var _cut_lift := Vector2.ZERO
var _cut_settle := 0.0
const CUT_SETTLE := 0.16


func _cut_active(dt: float) -> bool:
	if not grounded or not sword_held or sliding or fallen or (broken & 48) != 0 or dt <= 0.0 or dt > 0.1 \
			or kneel > 0.0005 or _brace_w > 0.0 or brace_n != Vector3.ZERO or _dn_t >= 0.0 or _rs_t >= 0.0 or _gsk_now > 0.0:
		return false
	if gs_move > 0.0:
		return false
	if _gs_legs.is_empty():
		# Let a completed cut step back to guard. Cancel immediately
		# on a different action, walking a chamber, or leaving the ground.
		return not _cut_plants.is_empty() and _cut_settle < CUT_SETTLE and _gs_w > 0.0 \
				and sword_act == "" and (not sword2_held or sword2_act == "")
	var cut := sword_var if sword_act == "ground" else sword2_var
	return cut >= SwordGround.A and cut <= SwordGround.FIN


## Stagger the boots along the charge line. The ground pose uses the
## same ankle solver as the cuts. Aloft one knee folds up under the guard
## and the other leg trails behind the jump units as the pilot burns.
func _ram_legs(hip_deg: float, terrain: bool) -> void:
	var w := SwordMoves.soft(_ram_w)
	var lead := shield_side if ram_shield else 0
	var span := _thigh + _shin
	if grounded:
		var low := _hip_j + _ankle + span * (0.71 - 0.09 * _ram_recoil)
		hips.position.y = lerpf(hips.position.y, low + minf(_gc[0], _gc[1]) if terrain else low, w)
	else:
		hips.position.y -= (0.9 + 0.5 * _ram_recoil) * w
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if not grounded:
			var thigh := 62.0 + _ram_recoil * 13.0 - _ram_burn * 12.0 if i == lead else 3.0 - _ram_burn * 18.0
			var knee := -108.0 if i == lead else -62.0 + _ram_burn * 12.0
			legs[i].rotation = legs[i].rotation.lerp(Vector3(deg_to_rad(thigh - hip_deg), -side * 0.1, side * 0.22), w)
			shins[i].rotation = shins[i].rotation.lerp(Vector3(deg_to_rad(knee), 0, 0), w)
			feet[i].rotation = feet[i].rotation.lerp(Vector3(deg_to_rad(-thigh - knee - 30.0), 0, -side * 0.12), w)
			continue
		var h := _gc[i] if terrain else 0.0
		var boot := Vector3(side * span * 0.31, 0, span * (-0.31 if i == lead else 0.37))
		var at := global_transform * boot
		var n := _gnorm if terrain else Vector3.UP
		at.y = global_position.y + h + (_ankle + FOOT_CLEAR) / maxf(n.y, 0.5)
		var ahead := (-global_basis.z).slide(n).normalized()
		var goal := Transform3D(Basis(n, -side * (0.10 if i == lead else 0.38)) * Basis.looking_at(ahead, n), at)
		_cut_ankle(i, feet[i].global_transform.orthonormalized().interpolate_with(goal, w))


func _cut_feet(dt: float, terrain: bool) -> void:
	var n := _gnorm if terrain else Vector3.UP
	var reach := _thigh + _shin
	var guard := _gs_legs.is_empty()
	_cut_settle = _cut_settle + dt if guard else 0.0
	var u := 1.0 if guard else float(_gs_legs[1])
	# Queued cuts briefly sample guard before the incoming stance.
	# Keep the old plant through that handoff.
	var cut := sword_var if sword_act == "ground" else sword2_var
	var enter := smoothstep(0.015, 0.095, u) if cut > SwordGround.A else 1.0
	var recover := smoothstep(0.0, CUT_SETTLE, _cut_settle)
	var first := _cut_plants.is_empty()
	var gaps := Vector2.ZERO
	if first:
		_cut_plants.resize(2)
		_cut_swing = 0
		_cut_lift = Vector2.ZERO
	else:
		# Change support only once the swinging boot has caught up.
		for i in 2:
			_cut_plants[i].origin -= Game.origin
			var diff := feet[i].global_position - _cut_plants[i].origin
			gaps[i] = diff.slide(Vector3.UP).length() * enter / reach
		# The long 2H lunge can outrun the trailing boot. Transfer
		# weight before that knee reaches full extension.
		var other := gaps[1 - _cut_swing]
		if other > 0.115 and (gaps[_cut_swing] < 0.09 or other > gaps[_cut_swing] + 0.32):
			_cut_swing = 1 - _cut_swing
	for i in 2:
		var raw: Transform3D = feet[i].global_transform.orthonormalized()
		var goal := raw
		var ahead := (-raw.basis.z).slide(n).normalized()
		if ahead != Vector3.ZERO:
			goal.basis = Basis(n, _cut_turn[i]) * Basis.looking_at(ahead, n)
		var lift := 0.0
		if not first:
			var prev := _cut_plants[i]
			var step := (raw.origin - prev.origin).slide(Vector3.UP)
			if step.length_squared() < 2.25 * reach * reach:
				var gap := gaps[i]
				# Let a planted boot pivot. Lift and follow the captured
				# ankle when the next stance takes it beyond a small shuffle.
				var swing := i == _cut_swing
				var follow := smoothstep(0.055, 0.11, gap) if swing else smoothstep(0.215, 0.46, gap)
				var travel := step * enter * (1.0 - exp(-29.0 * dt)) * follow
				goal.origin = prev.origin + travel.limit_length(reach * (5.4 if swing else 2.0) * dt)
				# Keep the plates clear when the rear foot comes through.
				var away := (goal.origin - _cut_plants[1 - i].origin).slide(Vector3.UP)
				var width := reach * 0.32
				if away.length_squared() < width * width:
					goal.origin += away.normalized() * (width - away.length()) * 0.5
				goal.basis = prev.basis.orthonormalized().slerp(goal.basis, (1.0 - exp(-22.0 * dt)) * enter)
				if swing:
					lift = _ankle * 0.52 * smoothstep(0.055, 0.22, gap)
		_cut_lift[i] = move_toward(_cut_lift[i], lift, dt * _ankle * 13.0)
		var ground := _gc[i] if terrain else 0.0
		if n.y < 0.9999:
			# The existing sample is under last frame's foot. On an incline
			# check the new plant, with the same drop limit as _ground_feet.
			var g := float(ground_fn.call(goal.origin.x, goal.origin.z)) - global_position.y
			ground = clampf(g, -FOOT_SHORTEN_MAX, FOOT_SHORTEN_MAX) if absf(g) < 6.0 else 0.0
		goal.origin.y = global_position.y + ground + (_ankle + FOOT_CLEAR) / n.y + _cut_lift[i]
		_cut_ankle(i, goal.interpolate_with(raw, recover) if recover > 0.0 else goal)
	for i in 2:
		_cut_plants[i] = feet[i].global_transform
		_cut_plants[i].origin += Game.origin


## Keep both segment lengths and a stable knee direction. Stop short of
## full extension when the previous plant is already out of reach.
func _cut_ankle(i: int, goal: Transform3D) -> void:
	var hip := legs[i].global_position
	var upper := shins[i].global_position - hip
	var lower := feet[i].global_position - shins[i].global_position
	var axis := (goal.origin - hip).normalized()
	var pole := (-goal.basis.z).slide(axis)
	var a := upper.length()
	var b := lower.length()
	if pole.length_squared() < 0.0001 or axis == Vector3.ZERO or minf(a, b) < 0.01:
		return
	var span := clampf(hip.distance_to(goal.origin), absf(a - b) + 0.001, a + b - 0.001)
	var along := (a * a - b * b + span * span) / (2.0 * span)
	var bend := axis * along + pole.normalized() * sqrt(maxf(0.0, a * a - along * along))
	var rotate_thigh := Basis(Quaternion(upper / a, bend.normalized()))
	legs[i].global_basis = rotate_thigh * legs[i].global_basis
	var rotate_shin := Basis(Quaternion((rotate_thigh * lower).normalized(), (axis * span - bend).normalized()))
	shins[i].global_basis = rotate_shin * shins[i].global_basis
	feet[i].global_basis = goal.basis


## Gimbal target before each unit's own servo, sway and arm motion.
func _unit_aim(tu: Vector3, pitch: float) -> Vector2:
	# The gimbals point the exhaust against the commanded thrust (the Developer 2026-10-14: they
	# were too wobbly and swung too far): the angle the thrust wants (0 straight back, 90 down,
	# >90 forward) less the pose's own, scaled by how hard it's pushing and held to a modest
	# range (GIMBAL_PITCH: further forward only to brake / retro); a sideways push swings them
	# across GIMBAL_YAW at most. Climbing or hovering on V3's straight-down units: no swing at all.
	var mag := clampf(Vector2(tu.y, tu.z).length() * 1.4, 0.0, 1.0)
	if tu.y < -0.2:
		mag *= clampf(1.0 + (tu.y + 0.2) * 2.5, 0.0, 1.0)  # (pushing DOWN: the retro jets out of the units' tops do it; the units hold still: the Developer 2026-10-15)
	var retro_back := bool(rig.get("retro_back", false))
	var ang := pitch
	if retro_back and tu.z > 0.1 and mag > 0.0:
		# (thrusting backwards, the F-4's units tip so their tops aim ahead like a gun and the retro jets out of the tops push
		# it back; the main nozzles stay quiet: the Developer 2026-11-11, "yes switch it")
		ang = rad_to_deg(atan2(tu.y * float(rig.get("retro_flat", 1.0)), tu.z))  # (a rig's "retro_flat": aimed nearer level, the Developer 2026-11-11, "aim the jump unit a little more front i.e. closer to parallel to the ground")
	elif mag > 0.0:
		ang = rad_to_deg(atan2(tu.y, -tu.z))
	var hi := GIMBAL_PITCH.y
	if tu.z > 0.0:
		hi = lerpf(GIMBAL_PITCH.y, float(rig.get("gimbal_retro", GIMBAL_RETRO_V3 if is_v3(style) else GIMBAL_PITCH.z)), clampf(tu.z, 0.0, 1.0))  # (a rig's "gimbal_retro": the F-4's swing right round, aimed ahead like a gun, the retro out of their tops)
	# (the F-4's retro: let right round toward level, its tops ahead like a gun, not stopped at the usual tip back; the Developer
	# 2026-11-11 of Alt + S, "aim the jump unit a little more front i.e. closer to parallel to the ground")
	var lo := lerpf(GIMBAL_PITCH.x, float(rig.get("retro_low", GIMBAL_PITCH.x)), clampf(tu.z * 1.5, 0.0, 1.0)) if retro_back else GIMBAL_PITCH.x
	return Vector2(clampf(wrapf(ang - pitch, -180.0, 180.0), lo, hi) * mag, clampf(-tu.x * GIMBAL_YAW.x, -GIMBAL_YAW.y, GIMBAL_YAW.y))


## Both scripted and native legs feed the same pair of jump units. Outside
## a spin they share the thrust target, but each servo has its own history.
func _pose_units(delta: float, td: Vector3, p: PackedFloat32Array, hip_deg: float, wg: float, gk: float, fwd_pitch: float, boost_k: float, dyn: bool, pskip: int) -> int:
	if no_units or (pskip & SK_UNITS):
		return 0  # (none drawn: hidden once, at the build; nothing of theirs to pose)
	var hu0 := Hitch.ts()
	var spinning := absf(spin_k) >= 0.02
	var has_arm := rig.has("unit_arm")
	var tilt := float(rig.get("unit_stand_tilt", 0.0)) * wg
	var aim := Vector2.ZERO
	var thr := maxf(throttle, plume_lit)  # (the TSF BUILDER's PLUMES: lit standing too)
	var thrust_power := thr * (0.55 + 0.45 * minf(td.length(), 1.0) + 0.5 * maxf(surge.x, 0.0))
	var pf: Vector2 = rig.get("plume", Vector2.ONE)  # (a slot nozzle's plume: wider along the unit's x, flatter across it; the F-15's)
	if _brake_w > 0.0:
		pf = pf.lerp(Vector2(1.17, 1.15) if style == "f4" else Vector2(1.60, 0.95), _brake_w)
	for i: int in 2:
		var side := -1.0 if i == 0 else 1.0
		# (a pivot / spin, spin_k: one unit's tops aimed ahead for its retro, the other's nozzle straight back)
		var tu := td if not spinning else td.lerp(Vector3(0.0, 0.2, 1.4 if spin_k * side < 0.0 else -1.4), minf(absf(spin_k), 1.0))
		if _brake_w > 0.0 and tu.z > 0.1:
			tu = Vector3(0.0, 0.65, 0.0)  # Keep the ordinary gimbal near its return pose.
		if i == 0 or spinning:
			aim = _unit_aim(tu, p[K_UNIT])
		var dead := ((broken >> (6 + i)) & 1) == 1
		var other_dead := ((broken >> (6 + (1 - i))) & 1) == 1
		var want := Vector2.ZERO if dead else aim
		if has_arm and not dead:
			# (a machine whose units hang on two ball joints, the F-4: the Developer 2026-11-11, "if the mech boosts left then the
			# RIGHT most jump unit should swivel left, giving left direction thrust, the LEFT jump unit still stays vaguely pointed down".
			# Only the unit on the far side swings out, on its arm's joint at the machine; the other keeps pushing up. No common yaw.)
			want.y = 0.0
			var side_k := clampf(-tu.x * side * 1.4, 0.0, 1.0)
			# (and the unit on the near side leans in a little with it, so both feel alive: the Developer 2026-11-11, "for left and right,
			# have the other jump unit move a LITTLE bit")
			var near_k := clampf(tu.x * side * 1.4, 0.0, 1.0)
			_uarm_want[i] = deg_to_rad(float(rig.get("unit_side_swing", 75.0))) * side_k - deg_to_rad(float(rig.get("unit_side_lean", 12.0))) * near_k
			if _gsk_now > 0.0:
				_uarm_want[i] *= GroundSkate.arm_k(self)
		var gm := _gimbal_step(i, want, delta)
		_gimbal[i] = gm
		if dyn and _skim > 0.001:  # (the --dynpose skim: the units sway a little on the jets, each its own)
			gm += Vector2(DynPose.SKIM_UNIT_SWAY * sin(_hover_t * (2.1 + 0.37 * i) + 1.3 * i), 0.5 * DynPose.SKIM_UNIT_SWAY * sin(_hover_t * 1.6 + 2.0 * i)) * smoothstep(0.0, 1.0, _skim)
		if rig.has("unit_swing"):  # (a rig whose hips hold still: its units swing with the stride themselves, as the Kagerou's do riding
			# its swinging hips; the Developer 2026-11-10: "the jump units barely move at all ... way too stiff")
			var us: Vector2 = rig["unit_swing"]
			var ugk := gk * lerpf(0.6, 1.0, _run)
			gm += Vector2(us.x * sin(2.0 * _ph + 0.6), us.y * cos(_ph) * side) * ugk
		var unit_deg := clampf(p[K_UNIT] + gm.x, -60.0, 160.0) - hip_deg
		if _gsk_now > 0.0:  # (THE GROUND SKATE: pushing ahead, the plumes near straight back)
			unit_deg = lerpf(unit_deg, GroundSkate.unit_deg(self) - hip_deg, _gsk_now * clampf(-td.z * 1.5, 0.0, 1.0))
		# (a rig's "unit_stand_tilt": on the legs its units hang this much further back than the exhaust straight down, as its model
		# carries them: the F-4's are laid in by their angled nozzles, so standing they hung plumb against the legs)
		unit_deg += tilt
		if _brake_coast > 0.0:
			unit_deg = lerpf(unit_deg, maxf(unit_deg, 54.0), smoothstep(0.0, 0.20, _brake_coast))
		# (The outward swing that keeps the plume off the legs is added once both legs are
		# posed: _plume_clear.)
		# (the sideways swing tips the exhaust itself across, whichever way it points: a yaw about the hips'
		# up axis did nothing to units firing straight down, V3's hover)
		var bp := Basis(Vector3.RIGHT, deg_to_rad(unit_deg))
		_ubase[i] = bp if gm.y == 0.0 else Basis(bp.z.cross(Vector3.RIGHT).normalized(), deg_to_rad(gm.y)) * bp
		units[i].visible = not dead and not hide_units
		_unit_stub[i].visible = dead and not hide_units
		unit_fins[i].rotation.z = -side * deg_to_rad(8.0 + 50.0 * fwd_pitch)
		if fin_hang:  # the Kagerou's wing binders hang down and back, and stream straight back in the glide
			back_fins[i].rotation = Vector3(deg_to_rad(-32.0 - 4.0 * fwd_pitch), 0, side * deg_to_rad(15.0 - 6.0 * fwd_pitch))
		else:
			back_fins[i].rotation = Vector3(deg_to_rad(-6.0 + 100.0 * fwd_pitch), 0, -side * deg_to_rad(8.0 + 22.0 * fwd_pitch))
		# Flame: the thrust being used; a lone survivor works twice as hard.
		var power := thrust_power * (1.6 if other_dead else 1.0)
		var pulse := 1.0 + 0.07 * sin(Time.get_ticks_msec() * 0.031 + i * 2.1) * minf(thr * 2.0, 1.0)  # a living flame
		var fl := (1.0 + power * 7.0) * pulse * (1.0 + haf * 0.9) * (1.0 + 0.35 * boost_k) * (1.0 + 1.6 * maxf(maxf(burn_k, skim_k), 0.6 * absf(spin_k)))  # (skim_k: Shift's, the same length; HAF: a long hard plume; boost: the afterburner; burn_k: the hard burn's)
		if _brake_w > 0.0:
			fl = maxf(fl, (8.5 if style == "f4" else 11.5) * pulse * _brake_w)
		var rk := _retro_of(i)
		flames[i].visible = _flame_k > 0.02 and rk < 0.9
		fl *= _flame_k
		fl *= 1.0 - rk  # (pushing down: the retro jets do the work, nothing out of the bottom: the Developer 2026-10-15)
		var wd := (1.0 + (0.4 if other_dead else 0.0)) * (0.85 + 0.25 * minf(power, 1.0) + 0.15 * boost_k) * (1.0 + 0.35 * maxf(burn_k, skim_k))
		var sc := Vector3(wd * pf.x, maxf(fl, 0.01), wd * pf.y) * Vector3(maxf(_flame_k, 0.05), 1.0, maxf(_flame_k, 0.05))
		if nozzle_fx.is_empty():
			flames[i].scale = sc
			flames[i].position = unit_nozzle + Vector3(0, 0, 0.1 + fl * 0.5)
		else:  # (a custom machine's nozzle adjust: TsfNozzle)
			flame_put(i, sc)
		if pskip & SK_UFX:
			continue
		_pose_retro(i, dead, delta)
		# Smoke trails a hurt unit; sparks crackle off a badly hurt one; the stump of a lost one burns.
		var hurt := 1.0 if dead else clampf(1.0 - float(unit_health[i]) * 2.0, 0.0, 1.0)
		var sm := _unit_smoke[i]
		sm.visible = hurt > 0.0
		if hurt == 0.0:
			_unit_spark[i].visible = false
			continue
		var at_u := units[i].position + units[i].basis * (unit_nozzle * Vector3(1, 1, 0.6) + Vector3(0, 0.4, 0))  # (follows the nozzle)
		var tt := Time.get_ticks_msec() * 0.001 + i * 1.3
		sm.position = at_u + Vector3(0, 0.8 + fmod(tt, 1.0) * 2.5, fmod(tt, 1.0) * 1.5)
		sm.scale = Vector3.ONE * (1.6 + fmod(tt, 1.0) * 3.0) * (0.6 + hurt * 0.6)
		sm.transparency = _puff_fade(fmod(tt, 1.0))
		_spark_tick(_unit_spark[i], at_u, Vector3(0.8, 0.6, 0.8), (hurt - 0.5) * 2.0 if hurt > 0.5 else -1.0, i * 0.37)
	return (Time.get_ticks_usec() - hu0) if hu0 > 0 else 0


## A distant pose's jump units (_plain): laid where _pose_units has them, without _plume_clear's look at the legs. Nothing laid them
## at all: a machine never posed near kept its build's units, straight back (a player's F-14 in the hangar, NDIV-A1), and one flying
## off held its last near angle. The parts under a unit all move with it: written only when it has turned.
func _units_lay(delta: float) -> void:
	var has_arm := rig.has("unit_arm")
	for i: int in 2:
		var u := units[i]
		if not u.visible:
			continue
		var b: Basis = _ubase[i]
		var side := -1.0 if i == 0 else 1.0
		if _uout[i] > 0.0:  # (the near pose's splay eased back in, at its own rate)
			_uout[i] = move_toward(_uout[i], 0.0, deg_to_rad(25.0) * clampf(delta, 0.0, 0.05))
			var axis := b.z.cross(Vector3(side, 0, 0))
			if axis.length_squared() > 1e-4:
				b = Basis(axis.normalized(), _uout[i]) * b
		if has_arm and (_uarm[i] != 0.0 or _uarm_v[i] != 0.0 or _uarm_want[i] != 0.0):
			var ua := _heavy_servo(Vector2(_uarm[i], _uarm_v[i]), _uarm_want[i], UARM_HZ, GIMBAL_Z, deg_to_rad(UARM_VMAX), deg_to_rad(UARM_AMAX), clampf(delta, 0.0, 0.05))
			if _uarm_want[i] == 0.0 and absf(ua.x) < 0.001 and absf(ua.y) < 0.001:
				ua = Vector2.ZERO  # (home: at rest it costs nothing)
			_uarm[i] = ua.x
			_uarm_v[i] = ua.y
			var ra := Basis(Vector3.BACK, side * ua.x)
			var piv: Vector3 = _sx(rig["unit_arm"], side)
			var xf := Transform3D(ra * b, piv + ra * (_sx(rig["unit"], side) - piv))
			if not u.transform.is_equal_approx(xf):
				u.transform = xf
				var arms_n: Array = style_state.get("unit_arms", [])
				if arms_n.size() == 2:
					(arms_n[i] as Node3D).basis = ra
		elif not u.basis.is_equal_approx(b):
			u.basis = b


## The rest of the pose once the legs and units are laid: the flame, the back guns, the arms, the hips' height, the feet on the
## ground, kneels / braces / falls and the style's extras. Shared by the script's own pose and THE NATIVE POSE (PoseNative).
func _pose_tail(delta: float, se: float, p: PackedFloat32Array, td: Vector3, pskip: int, hip_deg: float, body_deg: float, wg: float, gk: float, ks: float, gw: float, beta: float, up: float, hmax: float, hmin: float, boost_k: float, hq: int) -> void:
	if not no_units:
		# Shared by the native and scripted pose solvers, after their parity comparison.
		if _brake_w > 0.0 and _brake_air > 0.0:
			_brake_body()
			body_deg = lerpf(body_deg, 2.0, _brake_w * smoothstep(0.0, 1.0, _brake_air))
		var show_brake := (_brake_w > 0.0 or _brake_reset) and (pskip & SK_UNITS) == 0
		if show_brake or (not _plain and (pskip & SK_FEET) == 0):
			_plume_clear(delta)
		elif _plain and (pskip & SK_UNITS) == 0:
			_units_lay(delta)
		if _brake_w > 0.0 or _brake_reset:
			flame_mat.set_shader_parameter(&"brake", _brake_w)
		var thr := maxf(throttle, plume_lit)  # (the TSF BUILDER's PLUMES)
		flame_mat.set_shader_parameter(FP_ALPHA, (0.35 + 0.6 * thr) * _flame_k)
		flame_mat.set_shader_parameter(FP_POWER, clampf(thr * (0.6 + 0.4 * minf(td.length(), 1.0)) + 0.3 * maxf(surge.x, 0.0), 0.0, 1.0))
		flame_mat.set_shader_parameter(FP_BOOST, maxf(boost_k, maxf(burn_k, skim_k)))
		flame_mat.set_shader_parameter(&"rich", skim_k * (1.0 - burn_k))  # (Shift's burn yellower; the Alt dash's stays as it is)
		flame_mat.set_shader_parameter(FP_SPUTTER, (1.0 - absf(2.0 * _flame_k - 1.0)) if _flame_k > 0.02 and _flame_k < 0.98 else 0.0)
	hq = Hitch.lap2("mdl.legs", hq)
	if (pskip & SK_PINTLES) == 0 and not (_lite and _pintles_quiet(delta)):
		_pose_pintles(delta, body_deg)
		_lite_gap = 0.0
		_lite_ps = pintle_state
		_lite_br = broken
	hq = Hitch.lap2("mdl.pintles", hq)
	# Lost limbs.
	head.visible = (broken & 1) == 0
	for i in 2:
		arms[i].visible = ((broken >> (2 + i)) & 1) == 0
		shins[i].visible = ((broken >> (4 + i)) & 1) == 0
	if ram_shield and _ram_w > 0.0 and shield_fitted:
		var lean := deg_to_rad((14.0 if grounded else 21.0) + 10.0 * _ram_burn - 13.0 * _ram_recoil) * SwordMoves.soft(_ram_w)
		torso.rotation.x -= lean
		head.rotation.x += lean * 0.8
	if carry_pose != null:
		carry_pose.body(self, delta)
	var tb0 := torso.basis
	if (pskip & SK_ARMS) == 0:
		_pose_arms(p, se, gk)
		if carry_pose != null:
			carry_pose.arms(self, delta)
	if torso.basis != tb0 and is_v3(style):
		MechV3.relay(self)  # (the sword's / a punch's chest turn came after the guns were laid: laid again on it)
	hq = Hitch.lap2("mdl.arms", hq)
	# Hips height: on the legs, the lower foot stands on the ground (the walk's rise and fall,
	# crouches and the landing squash come from the legs themselves); a run floats between
	# strides. In the air and in NOE the hips sit at their usual height.
	var dd := _drag_side() if planted_gait and ((broken >> 4) & 3) == 0 else 0.0
	var dk := clampf(_amp * 6.0, 0.0, 1.0) * wg if dd != 0.0 else 0.0  # (the drag's own weight: full on once it moves)
	if dk > 0.0:
		# (THE DEAD LEG: the good leg alone sets the hips, planted; over its swing they ride no higher than they are, the
		# dragged leg propping them (a swing leg capped short of its plan would hoist them, as above). The dragged leg's
		# near-straight, toe-down pose reached ~1 m over the good one's stride and, never swinging, held the hull up with
		# neither foot down: the Caps Lock limp floated, a player's report on 0.7.8. It folds to the hips' height below, its
		# toe on the ground.)
		var g := 0 if dd > 0.0 else 1
		var rg: float = minf(_reach[g], _hip_y - _hip_j) if _pg_swing[g] and gk > 0.5 else _reach[g]
		hmin = lerpf(hmin, rg, dk) if hmax > 0.0 else rg
		hmax = lerpf(hmax, rg, dk) if hmax > 0.0 else rg
	if hmax < 0.0 and planted_gait and gk > 0.5 and wg > 0.5 and ((broken >> 4) & 3) == 0:
		# (a run's float, both feet up (2026-10-17: the Kagerou's run has one now): no planted leg to set the
		# hips, so the swing legs' own planned heights do (their lift and the float in _reach), not the air
		# pose's height: the hull dropped ~0.9 m for a frame at each strike)
		hmax = maxf(_reach[0], _reach[1])
		hmin = minf(_reach[0], _reach[1])
	var y_air := _hip_h - bob.x * 1.3
	var y := y_air
	if ((broken >> 4) & 3) == 3:
		y = y_air - up * 5.0  # both legs gone below the knee: down on the stumps
	elif hmax > 0.0:
		# (Standing on uneven ground the hips settle to the lower foot and the other leg folds;
		# striding, the planted (longer) leg sets them as before.)
		var y_gnd := lerpf(hmax, hmin, ks if gw > 0.0 else 0.0) + _hip_j
		if beta < 0.5 and gk > 0.001 and not planted_gait:
			var q := fposmod(_ph / PI, 1.0)
			if q > 2.0 * beta:
				# Between strides (a run's float): from the push-off height to the next strike's,
				# on an arc, not down onto the folded legs.
				var u := (q - 2.0 * beta) / (1.0 - 2.0 * beta)
				var fly := lerpf(_gait_h(beta, beta, hip_deg), _gait_h(0.0, beta, hip_deg), u) + _hip_j
				if planted_gait:  # (high through the float, not sagging between the swept-back toe-off and the strike: the reaching foot would drag)
					fly = maxf(_gait_h(beta, beta, hip_deg), _gait_h(0.0, beta, hip_deg)) + _hip_j
				fly += ((1.1 if planted_gait else 0.6) * _run + 1.8 * _bound) * sin(PI * u)
				y_gnd = lerpf(y_gnd, fly, gk)
		if false and planted_gait and gk > 0.001:  # (replaced by the IK gait's planned hips, _pg_ik) (the weight coming on: the hull sinks into each strike and rises over the planted leg)
			var qd := fposmod(_ph / PI, 1.0)
			y_gnd -= lerpf(0.28, 0.45, _run) * pulse(qd, lerpf(0.09, 0.05, _run), 0.09, 0.09) * gk
		y = lerpf(y_air, y_gnd, wg)
		if _skim > 0.0:
			# Skimming: the hanging toes just clear the ground (the model's origin is on it).
			var skb := SKIM_BOB.x * (0.6 * sin(_hover_t * SKIM_BOB.y) + 0.4 * sin(_hover_t * SKIM_BOB.y * 2.3 + 1.1))  # (riding the jets' push over the ground: an uneven bob)
			y = lerpf(y, maxf(y_air, y_gnd + 0.35) + SKIM_LIFT + skb, _skim * up)  # (SKIM_LIFT: the braced feet's clearance)
	if _gsk_now > 0.0:
		y = lerpf(y, GroundSkate.hips_y(self), _gsk_now)
	if _ra_w > 0.0:  # (the rig's own run: the hips held by the foot its table has lowest, at its clearance: the flights come from the table)
		var rk := 0 if _ra_row[3] <= _ra_row[RA_LEG + 3] else 1
		y = lerpf(y, _ra_lh[rk] + _ra_row[rk * RA_LEG + 3] + _hip_j, _ra_w * wg)
	_hip_y = lerpf(_hip_y, y, 1.0 - exp(-30.0 * delta))
	hips.position.y = _hip_y
	_hip_base = lerpf(_hip_base, _hip_y, 1.0 - exp(-2.5 * delta))
	var legs_k := clampf(gk * 2.0, 0.0, 1.0) * (1.0 - _skim)
	walk_bob = (_hip_y - _hip_base) * legs_k
	walk_sway = hips.position.x * legs_k
	if gw > 0.0:
		for i in 2:  # a foot that would go into the ground: its leg folds to stand on it
			var sink := (_reach[i] - (_hip_y - _hip_j)) * gw
			var pg_air := planted_gait and _pg_swing[i] and gk > 0.5  # (2026-10-18: a planted-gait swing leg is planned in the air with its own lift and ankle: refolding it here undid its knee and laid its foot flat)
			if sink > 0.005 and ((broken >> (4 + i)) & 1) == 0 and not pg_air and _ra_w < 0.5:
				_shorten_leg(i, sink + 0.035, hip_deg)  # (+ the fold's own approximation)
			if _gnorm.y < 0.9999 and not pg_air:  # the sole laid on the slope, turning about the ankle
				# (tilted by the slope, not laid flat on it: aligning the sole's up to the ground's normal flattened the
				# planted gait's heel strike and toe roll, which then snapped in and out at each end of the stance, 2026-10-18)
				var fb := feet[i].global_basis.orthonormalized()
				var hu := global_basis.orthonormalized().y
				feet[i].global_basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(hu, _gnorm), gw)) * fb
	if _gsk_now > 0.0:
		GroundSkate.legs(self, _gsk_now)
	if sword_act == "drill" and absi(sword_var) == SwordMoves.BLEND_VAR:
		SwordMoves.vault_legs(self, hip_deg)
	if _ram_w > 0.0 and not fallen and (broken & 48) == 0:
		_ram_legs(hip_deg, gw > 0.0)
	if kneel > 0.0005 and _dn_t < 0.0 and _rs_t < 0.0:
		_kneel_pose()  # (the boarding kneel, over the gait: BOARDING B)
	if _brace_w > 0.0 or brace_n != Vector3.ZERO:
		_brace_pose(delta)  # (THE LATCH: braced on a surface: over everything)
	if _dn_t >= 0.0 or _rs_t >= 0.0:
		_down_anim(delta)
		_a10_fold_guns(delta)
	if _cut_chain:
		_cut_feet(delta, gw > 0.0)
	elif not _cut_plants.is_empty():
		_cut_plants.clear()
	hq = Hitch.lap2("mdl.feet", hq)
	if is_v3(style) and (pskip & SK_V3X) != 0:
		if (pskip & SK_HANDS) == 0:
			TsfHands.update(self, delta)
	elif is_v3(style):
		MechV3.jian_arm_out(self)  # (the F-15's arms swung out of the way of its forward gun arms: MechV3.JIAN_ARM_OUT)
		if fp_body:
			FpBody.apply(self, delta)  # (the trial view from its own head: the guns moved for that view alone)
		var authored:=SwordGround.Chain.active(self)
		if authored and blade_chain==null:blade_chain=SwordGround.Chain.new()
		if blade_chain!=null and (authored or blade_chain.weight>0.):
			blade_chain.pose(self,delta)
		MechV3.pose_extra(self)  # (its pauldrons follow the arms just posed)
		if gs_sensor and not authored:
			_eye_cuts(delta)
		elif authored and _eye_cut_w>0.:
			_eye_shoulders(false)
			_eye_cut_w=0.
		MechV3.unit_lod(self)  # (the jump units: detailed close up, plain at range)
		hq = Hitch.lap2("mdl.v3extra", hq)
		if (pskip & SK_HANDS) == 0:
			TsfHands.update(self, delta)  # (the finger hands: where each is and its pose, blended close up)
		hq = Hitch.lap2("mdl.hands", hq)
		MechV3.pose_sheathes(self)  # (the forearm knives: hidden from the hand that holds one)
		MechV3.pose_rcs(self, delta)  # (its RCS jets: puffs on kicks, blasts, rolls and pivots)
	elif style_state.has("skel"):  # (t89n's own; any other old style only carries the pylon guns' marks, and posing it closed the game. A player's crash, 120 mm on the TYPE-89 OLD TEST)
		MechT89N.pose_extra(self)  # (its shoulder blocks and hip guards follow the limbs just posed)
	if carry_pose != null:
		carry_pose.last(self)
	if dance != null:
		dance.after(self, delta)  # (TsfDance: the RADIO WHEEL's DANCE, over everything)
	PoseOffsets.apply(self)  # (a mod's pose fixes, data/pose_offsets.json: nothing unless its style has some)
	Hitch.lap_s("mdl.tail", hq)


## (tests) the least any of these clears the surface by (m, along its normal): the units' two ends, the rifles, the shoulder guns, the head.
func brace_clear() -> float:
	if brace_n == Vector3.ZERO:
		return INF
	var pl := global_position - brace_n * HardDash.LATCH_OFF
	var pts: Array[Vector3] = [head.global_position]
	for i in 2:
		if units[i].visible:
			pts.append(units[i].global_transform * unit_nozzle)
			pts.append(units[i].global_transform * Vector3(-unit_nozzle.x, unit_nozzle.y, -unit_nozzle.z * 0.3))
		if i < rifles.size():
			pts.append(rifles[i].global_position)
			pts.append(rifle_muzzle(i))
	var least := INF
	for q in pts:
		least = minf(least, (q - pl).dot(brace_n))
	return least


## The alternating ground cuts can link at 75% of their live spans.
## Bring the blade across the aim before that point and carry the actual
## finishing pose into the opposite hand's wind-up. The hips still run
## on the clip's clock, including the held wind-up and hit-stop.
const CUT_SWEEPS := [Vector2(0.126, 0.34), Vector2(0.087, 0.197), Vector2(0.165, 0.259)]
var _carry_cut := -1
var _carry_start: Array = []
var _carry_last: Array = []


func _follow_cuts(tb: Basis) -> Basis:
	var first := sword_act == "ground"
	var cut := sword_var if first else sword2_var
	var u := sword_u if first else sword2_u
	if SwordGround.Chain.active(self) or not sword2_held or (not first and sword2_act != "ground") or cut < SwordGround.A or cut > SwordGround.FIN \
			or (cut == SwordGround.FIN and (_carry_cut < 0 or u >= 0.15)) or fallen or sliding or u >= 0.78:
		_carry_cut = -1
		return tb
	var raw := torso.rotation
	if cut != _carry_cut:
		_carry_start = _carry_last if _carry_cut >= 0 else [raw, _sword2_pose, _sword_pose]
		_carry_cut = cut
	var enter := smoothstep(0.0, 0.15 if cut == SwordGround.FIN else CUT_SWEEPS[cut].x, u)
	var weight := 1.0 - smoothstep(0.45, 0.78, u)
	var side := -1.0 if cut == SwordGround.B else 1.0
	var t := 0.0
	var pose := raw
	var yaw := float(get_meta("gs_yaw", 0.0))
	if cut != SwordGround.FIN:
		var span: Vector2 = CUT_SWEEPS[cut]
		t = smoothstep(span.x, span.y, u)
		var turn := lerpf(-48.0, 68.0, t) * side
		pose.y = lerpf(raw.y, clampf(deg_to_rad(turn) - yaw - hips.rotation.y, -1.08, 1.08), weight)
		pose.x = lerpf(raw.x, deg_to_rad(-9.0 - 7.0 * sin(t * PI)), weight)
	torso.rotation = (_carry_start[0] as Vector3).lerp(pose, enter)
	head.rotation.y += raw.y - torso.rotation.y
	head.rotation.x += (raw.x - torso.rotation.x) * 0.8
	tb = hips.basis * torso.basis
	var chest := Basis(Vector3.UP, yaw) * tb
	for i in 2:
		var p := _sword_pose if i == 1 else _sword2_pose
		if cut != SwordGround.FIN and weight > 0.0:
			var s := 1.0 if i == 1 else -1.0
			var aim := _cut_arc(chest, cut, t, s, s == side)
			p = _cut_blend(aim, p, 1.0 - weight)
		if enter < 1.0:
			p = _cut_blend(_carry_start[i + 1], p, enter)
		if i == 1:
			_sword_pose = MechV3.sword_reach(self, p, i)
		else:
			_sword2_pose = MechV3.sword_reach(self, p, i)
	_carry_last = [torso.rotation, _sword2_pose, _sword_pose]
	return tb


## The cutting edge turns with the hand. Keep the off hand outside
## the crossing blade. Offsets from the shoulder scale with the rig.
func _cut_arc(chest: Basis, cut: int, t: float, s: float, strike: bool) -> Dictionary:
	var mid := sin(PI * t)
	var up := cut == SwordGround.B
	var offset := Vector3(s * 0.42, -0.67, -0.29)
	var d := Vector3(s * 0.89, 0.14, -0.43).normalized()
	var edge := Vector3.DOWN
	if strike:
		var high := lerpf(-0.54, 0.24, t) if up else lerpf(0.42, -0.56, t)
		var pitch := lerpf(-27.0, 31.0, t) if up else lerpf(36.0, -30.0, t)
		if cut == SwordGround.C:
			high = lerpf(-0.04, -0.30, t)
			pitch = lerpf(-4.0, -13.0, t)
		offset = Vector3(s * lerpf(0.48, -0.49, t), high, -0.56 - 0.34 * mid)
		var az := deg_to_rad(s * lerpf(-103.0, 100.0, t))
		var swing := Basis(Vector3.UP, az) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
		d = chest.transposed() * -swing.z
		edge = chest.transposed() * (-s * swing.x + (0.35 if up else -0.35) * swing.y)
	var reach := (rig["elbow"] as Vector3).length() + _grip.length()
	return {"f": shoulder(s) + offset * reach, "yaw": rad_to_deg(atan2(-d.x, -d.z)),
		"pitch": rad_to_deg(asin(clampf(d.y, -1.0, 1.0))), "edge": edge, "left": 0.0}


## Interpolate the entire blade frame so the wrist never takes the
## long way round at the +/-180 degree seam.
func _cut_blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var q := b.duplicate()
	var blade := SwordMoves.basis_of(a).orthonormalized().slerp(SwordMoves.basis_of(b).orthonormalized(), t)
	q["f"] = (a["f"] as Vector3).lerp(b["f"], t)
	q["yaw"] = rad_to_deg(atan2(-blade.y.x, -blade.y.z))
	q["pitch"] = rad_to_deg(asin(clampf(blade.y.y, -1.0, 1.0)))
	q["edge"] = -blade.z
	q["left"] = 0.0
	return q


func _pose_arms(p: PackedFloat32Array, se: float, gk: float) -> void:
	var aph := _ra_ph * TAU if _ra_w > 0.5 else _ph  # (a rig's own run: the arms swing with its legs' cycle, not the game run's quicker one)
	# (a rig with its own moves swings its arms by the travel as the chest sees it: none fore and aft going sideways, a slight sway
	# left; the Developer 2026-11-11, "sideways shouldnt bob the arms forward and backwards")
	var afy := _gdir_leg.y if _ma.is_empty() else _gdir.y
	var apk := 1.0 if _ma.is_empty() else lerpf(0.2, 1.0, absf(_gdir.y))
	var w := 1.0 - 0.7 * se * (1.0 - _arms_k)  # (in NOE the glide's arms, unless up on the aim)
	# (lean_comp.inverse(): the Forefront style's drawn lean taken out, the guns laid on the aim, not tipped with the body; the
	# Developer 2026-11-16, "gun flash seems to be mis aligned to gun barrels now suddenly": the flash went to the reticle,
	# the leant barrels pointed under it)
	var aim_b := lean_comp.inverse() * Basis(Vector3.UP, _aim_y.x) * Basis(Vector3.RIGHT, _aim_p.x)
	var tb := hips.basis * torso.basis
	_shoulder_roll()
	_sword_hs = _sword_hs and sword_two_hand  # (out of the two-handed hold: its hands set again when it's back)
	if sword_two_hand:
		tb = _sword_frame(tb)
		if sword2_held or _carry_cut >= 0:
			tb = _follow_cuts(tb)
	elif punch_lean != 0.0 or punch_twist != 0.0:  # (punching low / a knife stab: the chest goes over and round into it, the eyes stay on it)
		torso.rotation.x -= punch_lean
		head.rotation.x += punch_lean * 0.8
		torso.rotation.y += punch_twist
		head.rotation.y -= punch_twist * 0.8
		tb = hips.basis * torso.basis
	var chest_inv := tb.transposed()
	var f0 := chest_inv * (aim_b * Vector3.FORWARD)
	var dn := chest_inv * Vector3.DOWN
	var hip_hold := HIP_FIRE and (two_hand_armless() or (not gun_two_hand and not rifle_two_hand))
	var arm_out := float(rig.get("arm_out", 0.0))
	var rw_aim := 1.0 if haf <= 0.0 else lerpf(1.0, w, smoothstep(0.0, 1.0, haf) * se)
	var gait_sway := planted_gait and gk > 0.001 and _arms_k < 1.0
	var sway_angle := 0.0
	var phase_cos := cos(aph)
	var dip0 := 0.0
	var dip_l := 1.0  # (the arm on the striking leg's side dips fully, the other less: the guns don't move as one)
	if gait_sway:
		sway_angle = deg_to_rad(lerpf(PG_ARM_SWAY, 6.0, _run) * cos(aph - 0.7) * afy * gk * (1.0 - _arms_k))
		# The guns' weight (not while firing): they dip a beat after each strike and come back up.
		var qs := fposmod(aph / PI, 1.0)
		dip0 = deg_to_rad(lerpf(PG_GUN_DIP.x, PG_GUN_DIP.y, _run)) * pulse(qs, 0.2, 0.12, 0.12) * gk * (1.0 - _arms_k)
		dip_l = 1.0 if int(floor(aph / PI)) % 2 == 0 else 0.55  # (the left leg strikes at aph 0)
	var hang := up_hang()
	_palm_posed = false
	for i: int in 2:
		var side := -1.0 if i == 0 else 1.0
		var dip := dip0 * (dip_l if i == 0 else 1.55 - dip_l)
		if dip0 > 0.0:  # (and the two guns rise and fall against each other with the legs, as arms swing)
			dip += deg_to_rad(lerpf(PG_ARM_PITCH.x, PG_ARM_PITCH.y, _run)) * sin(aph + (0.0 if i == 0 else PI)) * gk * (1.0 - _arms_k) * apk
		var f := f0.rotated(Vector3.RIGHT, -dip) if dip != 0.0 else f0
		if gait_sway:
			f = f.rotated(Vector3.UP, sway_angle)
		if _skim > 0.001 and _arms_k < 1.0 and _dp.size() == DynPose.N and DynPose.on():  # (the --dynpose skim: the arms counter the legs' trail, not firing)
			f = f.rotated(Vector3.RIGHT, _dp[DynPose.C_ARM + i].x * (1.0 - _arms_k))
		var arm_b := Basis.IDENTITY
		var fore_b := Basis.IDENTITY
		var key_arm := Basis.IDENTITY
		var key_fore := Basis.IDENTITY
		var wi := w
		if w < 1.0:  # the keyframed arms (NOE): only worked out when they show
			var ak: int = K_ARM[i]
			var fk: int = K_FORE[i]
			key_arm = Basis.from_euler(Vector3(deg_to_rad(p[ak] + sway.x * 14.0), deg_to_rad(side * p[ak + 1]), side * deg_to_rad(p[ak + 2]) + deg_to_rad(swing.x * 0.3)))
			key_fore = Basis(Vector3.RIGHT, deg_to_rad(p[fk] + sway.x * 10.0))
			arm_b = key_arm
			fore_b = key_fore
			if not _arm_free[i] and haf <= 0.0:
				# The rifle lies along the aim; the tuck's forearm doesn't. Past ARM_WRIST_FREE off it the arm
				# comes up onto the aim instead (all of it by ARM_WRIST_MAX): the wrist no longer cranks the
				# gun round sideways or across the chest (the Developer 2026-10-14).
				var kf := (key_arm * key_fore) * Vector3.DOWN  # (the forearm runs down its -y to the hand)
				wi = maxf(w, smoothstep(ARM_WRIST_FREE, ARM_WRIST_MAX, kf.angle_to(f0)))
		if wi > 0.0 and _arm_free[i]:
			# Bare handed: the arms hang a little out from the body, the elbows soft, and swing
			# against the legs (further and with more bend running); nothing to aim.
			var sw := (phase_cos if i == 1 else -phase_cos) * gk * afy
			var amp := lerpf(0.42, 0.7, _run)
			var u := Vector3(side * (0.2 + hang + arm_out), -1.0, -sw * amp).normalized()
			if _stance_k > 0.0:
				u = u.rotated(Vector3.BACK, side * deg_to_rad(_sp_arm[i]) * _stance_k)
			var bend := 0.22 + 0.45 * _run * gk + maxf(sw, 0.0) * lerpf(0.35, 0.8, _run)  # the elbow folds more on the forward swing
			# (the elbow's hinge square across the machine and the upper arm, the forearm folded forward about it: the F-4's own elbow,
			# the Developer 2026-11-12: "the elbow joint is front facing ... the knife-sheath housings ... sit on the back of the arm".
			# The hinge was the cross of the near-parallel upper arm and forearm: the arms' splay turned it front to back, the
			# forearms rolled a quarter turn, the housings out to the sides.)
			var x := u.cross(Vector3.FORWARD)
			x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
			var fd := u.rotated(x, atan(bend))
			var ab := _limb(u, x)
			var fb := ab.transposed() * _limb(fd, x)
			arm_b = key_arm.orthonormalized().slerp(ab.orthonormalized(), wi) if wi < 1.0 else ab
			fore_b = key_fore.orthonormalized().slerp(fb.orthonormalized(), wi) if wi < 1.0 else fb
		elif wi > 0.0:
			var swing_f := (phase_cos if i == 1 else -phase_cos) * 0.22 * gk * afy * (1.0 - _arms_k)  # (none while firing: the arms brace, 2026-10-18)
			var fa := f
			# (HIP FIRE, the Developer 2026-11-10: only the gun's default hold changes, to the hip: the upper arm hangs straight down at
			# the side, the elbow square, the forearm out along the aim (level aiming level); the arm still follows the aim as ever.
			# The shouldered hold's forearm tip under the stock and the stance's arm spread don't apply to it.)
			if _wrist[i] != 0.0 and not hip_hold:  # (a rifle whose stock rides over the forearm: the forearm tips up to the hand, the elbow under the stock)
				var k := fa.cross(Vector3.UP)
				if k.length_squared() > 0.0001:
					fa = fa.rotated(k.normalized(), _wrist[i])
			# (the upper arm hangs toward the ground, not down the torso: in the NOE glide the chest leans ~45 deg
			# forward, and hanging down the torso left the elbow back by the hip, the forearm folded up past the
			# shoulder into the pauldron to reach the aim: the Developer 2026-10-14, F3 front chase)
			# (HIP FIRE, the Developer 2026-11-10, from the VN: a one-handed machine gun is fired from the hip: the upper arm hangs
			# close to the body, the elbow bent near square, the forearm and gun out ahead at the waist along the aim. A gun held
			# two-handed, or a long rifle, keeps the shouldered hold.)
			var reach := 0.55 + ONEHAND_REACH * onehand[i]
			var tuck := 0.28
			if hip_hold:
				reach = HIP_FIRE_REACH + HIP_FIRE_REACH_ONE * onehand[i]
				tuck = HIP_FIRE_TUCK
				# (the forearm runs along the aim, so it is level aiming level ("for hip fire the forearm is parallel with the ground")
				# and still tracks the aim up and down: levelling it always stopped the arms following the aim, the Developer 2026-11-10)
			var u := (Vector3(side * (tuck + hang + arm_out), 0.0, -swing_f - 0.35 * absf(fa.x)) + dn + fa * reach).normalized()
			if _stance_k > 0.0 and not hip_hold:
				u = u.rotated(Vector3.BACK, side * deg_to_rad(_sp_arm[i]) * _stance_k)  # (clear of the body)
			var x := u.cross(fa)
			x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
			var ab := _limb(u, x)
			if _rkick[i] != 0.0:
				ab *= Basis(Vector3.RIGHT, -_rkick[i] * ARM_RECOIL)
			var fb := ab.transposed() * _limb(fa, x)
			if _rkick[i] != 0.0:
				fb *= Basis(Vector3.RIGHT, _rkick[i] * 0.16)
			arm_b = key_arm.orthonormalized().slerp(ab.orthonormalized(), wi) if wi < 1.0 else ab
			fore_b = key_fore.orthonormalized().slerp(fb.orthonormalized(), wi) if wi < 1.0 else fb
		# The muzzles: in the NOE glide the keyframes' rifle yaw is mirrored per side (each gun
		# angled in across the chest), which left the two barrels converging, not parallel. Both
		# lie along the aim there (the arms keep the glide's tuck); only High Altitude Flight's
		# prone tuck keeps its guns along the chest.
		var rb := aim_b
		if rw_aim < 1.0:
			var rv := Vector2(p[K_RIFLE], p[K_RIFLE + 1] * side)
			var tuck_b := Basis(Vector3.UP, deg_to_rad(rv.y)) * Basis(Vector3.RIGHT, deg_to_rad(rv.x))
			rb = tuck_b.slerp(aim_b, rw_aim)
		if dip != 0.0:  # (the barrels tip with it, half as much)
			rb = Basis(rb.x.normalized(), -dip * 0.5) * rb
		var rw := reload_weight(_reload[i]) if _reload[i] >= 0.0 else 0.0
		if rw > 0.0:
			var rp := _reload_pose(i, tb)
			arm_b = arm_b.orthonormalized().slerp((rp[0] as Basis).orthonormalized(), rw)
			fore_b = fore_b.orthonormalized().slerp((rp[1] as Basis).orthonormalized(), rw)
			rb = rb.orthonormalized().slerp((rp[2] as Basis).orthonormalized(), rw)
		var hw := _holster_weight(i) if _holster[i] >= 0.0 else 0.0
		var on_sword := sword_two_hand and not (sword_one_hand and i != sword_hand)
		var on_sword2 := i == 0 and sword2_held and not _sword2_pose.is_empty()
		if hw > 0.0 and not on_sword:
			var hp := _holster_pose(i, tb)
			# (both sides squared up first: the IK's bases come out a hair off unit (0.99999), and Basis.slerp's quaternions then
			# threw "must be normalized" several times a frame through every holster and rack: 1734 errors in the Developer's
			# playtest 2026-11-28 21:54)
			arm_b = arm_b.orthonormalized().slerp((hp[0] as Basis).orthonormalized(), hw)
			fore_b = fore_b.orthonormalized().slerp((hp[1] as Basis).orthonormalized(), hw)
			rb = rb.orthonormalized().slerp((hp[2] as Basis).orthonormalized(), hw)
		if i == shield_side and shield_fitted:
			# (carried, the Developer 2026-11-06: the elbow a little bent, the fist out ahead of the hip, so the shield
			# rides angled forward at its side, not hanging straight down off a dead arm; not in NOE's own arms)
			var cw := 1.0 - smoothstep(0.25, 0.85, stance)
			if cw > 0.0:
				var cmx := Vector3(1, 1, 1) if shield_side == 0 else Vector3(-1, 1, 1)
				var csh: Vector3 = rig["arm"]
				csh = Vector3(-absf(csh.x), csh.y, csh.z)
				var cel := csh + SHIELD_CARRY_UPPER.normalized() * (rig["elbow"] as Vector3).length()
				var cq := arm_ik(shield_side, (cel + SHIELD_CARRY_FORE.normalized() * _grip.length()) * cmx, SHIELD_CARRY_UPPER * cmx)
				arm_b = arm_b.slerp(cq[0], cw)
				fore_b = fore_b.slerp(cq[1], cw)
		if i == shield_side and shield_fitted and _sblock_w <= 0.001:
			_shield_set(arm_b * fore_b, _torso_b(), 0.0, 1.0 - smoothstep(0.25, 0.85, stance))  # (carried: SHIELD_CARRY_BASIS; in NOE as mounted)
		if i == shield_side and shield_fitted and _sblock_w > 0.001:
			# The Type-92's block: the fist up, the forearm upright in front of the body, turned so the
			# shield's face (the forearm's -x: MechV3 mounts it there) looks forward; knocked aside, the arm
			# flung out and back.
			var sbk := smoothstep(0.0, 1.0, _sbroken_w)
			var smx := Vector3(1, 1, 1) if shield_side == 0 else Vector3(-1, 1, 1)  # (the right arm: mirrored)
			var tob := _torso_b()
			var fist := _sblock_hand() + Vector3(0.0, _shield_lift(), 0.0)
			if ram_shield and _ram_w > 0.0:
				fist += Vector3(0.25, -0.45, 0.72 * _ram_recoil - 0.56) * SwordMoves.soft(_ram_w)
			var bp := arm_ik(shield_side, fist.lerp(SHIELD_AWAY_HAND, sbk) * smx, _sbh_hint.lerp(SHIELD_AWAY_HINT, sbk) * smx)
			var sab: Basis = bp[0]
			var syd: Vector3 = (sab * (bp[1] as Basis)).y.normalized()
			# (the forearm's x so the shield's face (-x on the left forearm, +x on the right) looks forward,
			# turned out SHIELD_BLOCK_YAW to its own side)
			var sxd := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(SHIELD_BLOCK_YAW)) if shield_side == 0 else Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(SHIELD_BLOCK_YAW))
			sxd = tob.inverse() * sxd  # (the machine's front, not the bladed chest's)
			sxd = sxd - syd * syd.dot(sxd)
			sxd = sxd.normalized() if sxd.length_squared() > 0.0001 else Vector3.RIGHT
			var sfb := sab.transposed() * Basis(sxd, syd, sxd.cross(syd))
			var sw := smoothstep(0.0, 1.0, _sblock_w)
			arm_b = arm_b.slerp(sab, sw)
			fore_b = fore_b.slerp(sfb, sw)
			_shield_set(arm_b * fore_b, tob, sw, maxf(1.0 - smoothstep(0.25, 0.85, stance), sw) * (1.0 - sbk))
		elif on_sword2:
			var sp2 := MechV3.sword_pose(self, 0, tb, _sword2_pose, 0)
			arm_b = sp2[0]
			fore_b = sp2[1]
			rb = sp2[2]
		elif i == 0 and sword_held and sword_one_hand and sword_hand == 1 and sword_act == "ground" and SwordGround.is_spin(sword_var) \
				and not SwordMocap.clip(SwordGround.clip_name(self, sword_var) + "_left").is_empty():
			# (THE 360 SLASH, a sword and a gun: the gun arm's own keys through the turn, Codex's 1h_spin_left: the wrist's place
			# from the chest and the gun's line)
			var sg_nm := SwordGround.clip_name(self, sword_var) + "_left"
			var sg_u := clampf(sword_u, 0.0, 1.0)
			var sg_k := SwordMocap.pose_at(self, sg_nm, sg_u)
			var sg_w := SwordMocap.leg_w(sg_u, sg_nm)
			var sg_q := arm_ik(0, sg_k["f"], Vector3(-0.85, -0.65, 0.3))
			arm_b = arm_b.orthonormalized().slerp((sg_q[0] as Basis).orthonormalized(), sg_w)
			fore_b = fore_b.orthonormalized().slerp((sg_q[1] as Basis).orthonormalized(), sg_w)
			rb = rb.orthonormalized().slerp((tb * Basis.looking_at(SwordMoves.dir_of(sg_k), sg_k["edge"])).orthonormalized(), sg_w)
		elif on_sword:
			var sp := MechV3.sword_pose(self, i, tb, _sword_pose)
			arm_b = sp[0]
			fore_b = sp[1]
			rb = sp[2]
		elif i == grab_side and grab_w > 0.0:  # (a hand reaching / holding: HandGrab; the right's mirrored)
			var gp := arm_ik(i, grab_palm, Vector3(-0.8 if i == 0 else 0.8, -0.6, 0.2))
			arm_b = arm_b.orthonormalized().slerp((gp[0] as Basis).orthonormalized(), grab_w)
			fore_b = fore_b.orthonormalized().slerp((gp[1] as Basis).orthonormalized(), grab_w)
		elif i == 0 and _hard_env > 0.05:  # (a hard landing: the left hand thrown down to catch it)
			var hq := arm_ik(0, HARD_LAND_HAND, Vector3(-0.9, 0.2, 0.3))
			arm_b = arm_b.orthonormalized().slerp((hq[0] as Basis).orthonormalized(), clampf(_hard_env * 1.3, 0.0, 1.0))
			fore_b = fore_b.orthonormalized().slerp((hq[1] as Basis).orthonormalized(), clampf(_hard_env * 1.3, 0.0, 1.0))
		elif float(punch_w[i]) > 0.0:  # (a straight punch: HandGrab)
			var pq := arm_ik(i, punch_palm[i], Vector3(side * 0.9, -0.5, 0.1))
			arm_b = arm_b.orthonormalized().slerp((pq[0] as Basis).orthonormalized(), float(punch_w[i]))
			fore_b = fore_b.orthonormalized().slerp((pq[1] as Basis).orthonormalized(), float(punch_w[i]))
			if i == knife_hand and knife_dir != Vector3.ZERO:  # (the Type-65 pointed along knife_dir, the edge forward)
				# Index finger toward the tip. A forward thrust passes through
				# -Z, so use the top of the wrist as a stable roll reference.
				var ky := knife_dir.normalized()
				var guide := Vector3(side * 0.35, 1.0, 0.65)
				if absf(guide.normalized().dot(ky)) > 0.995:
					guide = Vector3.BACK
				var kz := (guide - ky * guide.dot(ky)).normalized()
				var wrist := Basis(ky.cross(kz).normalized(), ky, kz)
				# The palm follows the weapon mount's rake. Aim the blade itself.
				var blade := rifles[i].get_node_or_null("knife") as Node3D
				if blade != null:
					wrist *= blade.basis.orthonormalized().transposed()
				rb = (tb * wrist).slerp(rb, 1.0 - float(punch_w[i]))
		if arm_ovr_w[i] > 0.0:  # (a scripted reach over all of it: A10Reload)
			var oq := arm_ik(i, arm_ovr[i].lerp(CARRY_PALM_NOE * (Vector3(-1, 1, 1) if i == 1 else Vector3.ONE), se) if _carry_arm[i] else arm_ovr[i], arm_ovr_hint[i])
			arm_b = arm_b.slerp(oq[0], arm_ovr_w[i])
			fore_b = fore_b.slerp(oq[1], arm_ovr_w[i])
			if _carry_arm[i]:  # (the wrist turned palm up: about the forearm's own length, as far as it takes)
				var fw := arm_b * fore_b
				var inw := 1.0 if i == 0 else -1.0
				fore_b = fore_b * Basis(Vector3.UP, atan2(-Vector3.UP.dot(fw.z) * inw, Vector3.UP.dot(fw.x) * inw) * arm_ovr_w[i])
		var spc: Dictionary = {}
		var spb: Dictionary = {}
		var skc := 0.0
		var skb := 0.0
		if i == shield_side and shield_fitted:  # (the shield arm as the Developer posed it, carried and blocking, over the game's own: TsfHands.shield_pose)
			spc = TsfHands.shield_pose(self, "carry")
			spb = TsfHands.shield_pose(self, "block")
			skb = smoothstep(0.0, 1.0, _sblock_w) * (1.0 - smoothstep(0.0, 1.0, _sbroken_w)) if not spb.is_empty() else 0.0
			skc = (1.0 - smoothstep(0.25, 0.85, stance)) * (1.0 - skb) if not spc.is_empty() else 0.0
			if skc > 0.0:
				arm_b = _bslerp(arm_b, (spc["arm"] as Transform3D).basis, skc)
				fore_b = _bslerp(fore_b, (spc["fore"] as Transform3D).basis, skc)
			if skb > 0.0:
				arm_b = _bslerp(arm_b, (spb["arm"] as Transform3D).basis, skb)
				fore_b = _bslerp(fore_b, (spb["fore"] as Transform3D).basis, skb)
			if _spunch_w > 0.0:  # (THE JIAN'S PUNCH: the arm out straight ahead, the shield along it as carried, blade first)
				var pk := smoothstep(0.0, 1.0, _spunch_w)
				arm_b = _bslerp(arm_b, Basis(Vector3.RIGHT, deg_to_rad(PUNCH_ARM_DEG)), pk)
				fore_b = _bslerp(fore_b, Basis(Vector3.RIGHT, deg_to_rad(PUNCH_FORE_DEG)), pk)
				skb *= 1.0 - pk
				if not spc.is_empty():
					skc = maxf(skc, pk)
		arms[i].basis = arm_b
		forearms[i].basis = fore_b
		# The rifle: undo the arm chain so the muzzle points along the aim (in HAF, mostly the
		# prone tuck along the chest).
		var chain := tb * arm_b * fore_b
		var kick := _rkick[i]
		var gun_b := chain.inverse() * rb
		if kick != 0.0:
			gun_b *= Basis(Vector3.RIGHT, kick * 0.12)
		var wrist_origin := TsfHands.gun_wrist(self, i).origin
		rifles[i].transform = Transform3D(gun_b, _grip + gun_b * (Vector3(0, 0, kick * _kick_slide) - wrist_origin))
		if i == shield_side and shield_fitted:
			_shield_in_hand(i)
			if skc > 0.0 or skb > 0.0:  # (the shield and the hand curled on it where they were posed)
				var shn: Node3D = style_state.get("v3_shield")
				var t := shn.transform
				var hp := hands[i].transform if i < hands.size() else Transform3D.IDENTITY
				var hsc := hp.basis.get_scale()  # (the hand's own size and handedness: the left is the right mirrored; the pose's turn on it, as the Pose Lab loads it)
				if skc > 0.0:
					t = t.interpolate_with(spc["shield"], skc)
					if spc.has("palm"):
						hp = hp.interpolate_with(_with_scale(spc["palm"], hsc), skc)
				if skb > 0.0:
					t = t.interpolate_with(spb["shield"], skb)
					if spb.has("palm"):
						hp = hp.interpolate_with(_with_scale(spb["palm"], hsc), skb)
				shn.transform = t
				if i < hands.size() and hands[i] != null and hands[i].get_parent() == forearms[i]:
					hands[i].transform = hp
					_palm_posed = _palm_posed or i == 0
	_two_hand_arm()


func _sword_trail(dt: float) -> void:
	var on := sword_cutting() and _blade_now()
	if _trail == null:
		if not on or get_parent() == null:
			return
		_trail = SwordTrail.new()
		get_parent().add_child(_trail)
	if _trail.layers != trail_layer:
		_trail.layers = trail_layer
	var back := sword_act == "drill" and SwordMoves.drill_stroke(sword_var, sword_u, sword2_held) == 2
	_trail.feed(dt, sword_blade(true) if on else PackedVector3Array(), on, sword_act == "sweep" or sword_act == "flourish", global_transform, back or (SwordGround.Chain.both(self) and SwordGround.Chain.stroke(self,3,sword_u)==2))  # (the sweep's and the flourish's: the longer trail in the machine's frame)


## Is the blade where it's drawn, for the trail? One the animation LOD is between poses with (off screen, or small on it) gives
## it a sample on the frames it's posed, not a pose forced on every frame for the ribbon's sake (perf 2026-12-13).
func _blade_now() -> bool:
	return _anim_owed <= 0.0 or _trail_old


static var _trail_old := "--sword-trail=gd" in OS.get_cmdline_user_args()


## The Type-79's blade in the world (render space: + Game.origin for the absolute): the forte by the
## guard, the middle of the blade and the tip ([] without the sword in hand).
func sword_blade(visual := false) -> PackedVector3Array:
	if not sword_two_hand:
		return PackedVector3Array()
	_catch_up()
	var sw := sword_node()
	if sw == null or not sw.is_inside_tree():
		return PackedVector3Array()
	var g := sw.global_transform
	if not visual and _eye_blade.has(sword_hand):
		g = global_transform * (_eye_blade[sword_hand] as Transform3D)
	return PackedVector3Array([g * MechV3.SWORD_FORTE, g * MechV3.blade_pt(MechV3.SWORD_MID), g * MechV3.blade_pt(MechV3.SWORD_TIP)])
func fire_rifle(i: int, flash := true, heavy := 1.0) -> void:
	if i < 0:
		i = _next_rifle
		_next_rifle = 1 - _next_rifle
	if i > 1:
		return
	_rkick[i] = randf_range(0.75, 1.0) * heavy
	add_gun_heat(i, GUN_HEAT_SHOT if heavy <= 1.0 else GUN_HEAT_SLUG)
	if _fire_side[1 - i] <= 0.0:  # (this hand alone: its foot leads)
		_set_fire_lead(i)
	_fire_hold = FIRE_HOLD
	_fire_side[i] = FIRE_HOLD
	_fire_stance = FIRE_STANCE_HOLD
	shots += 1
	if flash:
		_rflash[i] = 0.045  # (a marker gun: the kick, no flame)


## World (render-space) position of a rifle's muzzle; add Game.origin for absolute coordinates.
func rifle_muzzle(i: int, alt := false) -> Vector3:
	_catch_up(true)
	i = clampi(i, 0, 1)
	return rifles[i].to_global(_rifle_muzzle2[i] if alt else _rifle_muzzle[i])


## Where rifle i's barrel points as drawn (world, unit): the bore its rounds should leave along.
func rifle_bore(i: int) -> Vector3:
	_catch_up(true)
	return -rifles[clampi(i, 0, 1)].global_basis.z.normalized()


## Pintle i's barrel as drawn (world, unit).
func pintle_bore(i: int) -> Vector3:
	_catch_up(true)
	if style_state.has("v3_t87"):
		return MechV3.t87_bore(self, i)
	return -((pintle_parts[clampi(i, 0, pintle_parts.size() - 1)] as Dictionary)["bar"] as Node3D).global_basis.z.normalized()


## The cannons' deploy spring (pintle_deploy.x), caught up first: a machine off screen isn't posed
## (the animation LOD), so an AI wingman waiting on it to fire its cannons at a Grappler-class waited
## for as long as it stayed out of the player's view (the last stand, 2026-10-17: Kurosawa behind Four
## never fired at the Grapplers at all, the rifles held for the cannons too).
func pintles_deployed() -> float:
	_catch_up(true)
	return pintle_deploy.x


## A rifle's ejection port (render space) and its outward side and bore directions ([port,
## side, fwd]): where its spent cases fly from.
func rifle_port(i: int) -> Array:
	_catch_up(true)
	i = clampi(i, 0, 1)
	var r := rifles[i]
	var b := r.global_transform.basis.orthonormalized()
	return [r.to_global(_rifle_port[i]), b.x if i == 1 else -b.x, -b.z]  # out of the outer side


## The rifle whose muzzle is nearest a point (render space), or -1 if neither arm is there.
func nearest_rifle(to: Vector3) -> int:
	_catch_up()
	var best := -1
	var bd := INF
	for i in 2:
		if ((broken >> (2 + i)) & 1) == 1:
			continue
		var d := rifles[i].global_position.distance_squared_to(to)
		if d < bd:
			bd = d
			best = i
	return best


## Where a part is on the drawn model (render space; add Game.origin), for the blast when it's
## destroyed: mid-arm, the knee, the hip unit, the pintle's yoke on the shoulder, the head, the
## chest or the back plate. Vector3.INF if it isn't placed (not in the tree / not built).
func part_world(part: String) -> Vector3:
	_catch_up()
	if not is_inside_tree() or torso == null:
		return Vector3.INF
	var i := 0 if part.begins_with("l_") else 1
	match part:
		"head":
			return head.global_position + head.global_basis * Vector3(0, 0.8, 0)
		"torso":
			return torso.to_global(Vector3(0, 2.2, -1.0))
		"back":
			return torso.to_global(Vector3(0, 2.0, 2.2))
		"l_arm", "r_arm":
			return forearms[i].global_position if i < forearms.size() else Vector3.INF
		"l_leg", "r_leg":
			return shins[i].global_position if i < shins.size() else Vector3.INF
		"l_jump", "r_jump":
			return units[i].global_position if i < units.size() else Vector3.INF
		"l_pintle", "r_pintle":
			return (pintle_parts[i]["yoke"] as Node3D).global_position if i < pintle_parts.size() else Vector3.INF
	return Vector3.INF


## Another machine's shot from the wire (render-space muzzle point): if its cannons are out, the
## nearer one recoils and flashes. (Net carries no gun index: the sender puts pintle rounds at the
## pintle muzzle, and the drawn model lags the same for both guns, so the nearer side is the one.)
func fire_pintle_near(p: Vector3) -> bool:
	if pintle_parts.size() < 2 or pintle_deploy.x < 0.5 or (pintle_parts[0] as Dictionary).get("empty", false):
		return false
	var i := 0 if pintle_muzzle(0).distance_squared_to(p) <= pintle_muzzle(1).distance_squared_to(p) else 1
	fire_pintle(i)
	return true


## World (render-space) position of a pintle muzzle; add Game.origin for absolute coordinates.
func pintle_muzzle(i: int, alt := false) -> Vector3:
	_catch_up(true)
	if style_state.has("v3_t87"):
		return MechV3.t87_muzzle(self, i, alt)
	var pp: Dictionary = pintle_parts[clampi(i, 0, pintle_parts.size() - 1)]
	return (pp["bar"] as Node3D).to_global(PINTLE_MUZZLE)


func _merge_parts(lt: Material) -> void:
	var pattern: Texture2D = (lt as StandardMaterial3D).albedo_texture
	var mat := armour_material(pattern, is_v3(style), MechV3.bake_tex(self) if is_v3(style) else null, MechV3.tex(self, "surf") if is_v3(style) else null)
	var mtex: Texture2D = MechV3.tex(self, "metal") if is_v3(style) else null
	if mtex:  # (its frame's metal tile in its own colours, MechV3 ASSETS "metal": the A-10's, the Kagerou's; the material is its own by its bake)
		mat.set_shader_parameter("metal_tex", mtex)
		mat.set_shader_parameter("use_metal_tex", true)
	var b2tex: Texture2D = MechV3.tex(self, "bake2") if is_v3(style) and MechV3.bake_tex(self) else null
	if b2tex:  # (a second bake for parts built apart, read at UV.x >= 2: the F-4's back pylons, f4_jian_pylons.py; mech.gdshader bake_at)
		mat.set_shader_parameter("bake2_tex", b2tex)
	var ntex: Texture2D = MechV3.tex(self, "navy") if is_v3(style) else null
	if ntex:  # (its navy plates' own tile, MechV3 ASSETS "navy")
		mat.set_shader_parameter("navy_tex", ntex)
		mat.set_shader_parameter("use_navy_tex", true)
	if is_v3(style) and MechV3.asset(self, "surf_paint") != "":  # (the white tile's strength on the paint)
		mat.set_shader_parameter("surf_paint_k", float(MechV3.asset(self, "surf_paint")))
	for k in ["gloss", "hot_rough"]:  # (the F-4's finish: a shiny composite's sky reflection, burnt hot metal; mech.gdshader)
		if is_v3(style) and MechV3.asset(self, k) != "":
			mat.set_shader_parameter(k, float(MechV3.asset(self, k)))
	for smi: MeshInstance3D in style_state.get("mis", []):  # (t89n's skinned body: the same armour material)
		smi.material_override = mat
		dmg_reg("torso", smi)  # (one mesh: the torso's wear scorches it all)
	for smi: MeshInstance3D in style_state.get("finger_mis", []):  # (the skinned finger hands, TsfHands: the arm's wear)
		smi.material_override = mat
		var fz := _zone_of(smi)
		dmg_reg(fz[0], smi)
	# (The whole livery: the rifle type decides the hands and fists, the lights colour the glowing plates, the jump units, pylons
	# and shield what's built; with only the paint in the key a repaint that changed those reused the last machine's merged
	# parts: the Developer 2026-11-11, "it doesnt seem to apply anything".) The machine by its shape_key, not its style: a custom
	# machine's style is its base's, and with that in the key a mod TSF and its base machine (or two on one base, or the TSF BUILDER's
	# before and after a slider) in the same paint took each other's parts (xinba 2026-12-19, the hangar on 0.7.8).
	var key := "%s|%s|%s|%s" % [Livery.pack(livery, false), livery.get("lights", ""), shape_key(), livery.get("accent_trim", true)]
	var painted := TsfPaint.key(livery, style_id()) if is_v3(style) else ""
	var i := 0
	for part in _items:
		var items: Array = _items[part]
		if items.is_empty():
			continue
		var ck := "%s#%d" % [key, i]
		i += 1
		if painted != "":  # (the paint by part: only the parts it's on are its own)
			for it: Array in items:
				if it[0] == "g" and (it[1] as Mesh).has_meta("paint"):
					ck += "|" + String((it[1] as Mesh).get_meta("paint"))
		if not _part_cache.has(ck):
			_part_cache[ck] = _merge(items)
		var mi := MeshInstance3D.new()
		mi.mesh = _part_cache[ck]
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(part as Node3D).add_child(mi)
		if keep_parts:
			_kept[mi] = items
		var zone := _zone_of(part)
		if float(zone[1]) > 0.0:
			mi.set_instance_shader_parameter(&"low", zone[1])
		dmg_reg(zone[0], mi)
		if not (part in _unit_stub) and not (part in _no_sil):
			_part_mis.append(mi)
	_items.clear()
	for h: Node3D in (style_state.get("v3_own", {}) as Dictionary).values():  # (a custom machine in its own materials, MechV3._own_part: its painted copy on no layer, never drawn)
		for c in h.get_children():
			if c is MeshInstance3D and not c.has_meta("own_mesh"):
				(c as MeshInstance3D).layers = 0
		_own_paint_on(h, mat)
	if not _sil_cache.has(key + painted):
		_sil_cache[key + painted] = [_bake_silhouette(0.0), _bake_silhouette(1.0)]
	_sil_meshes = _sil_cache[key + painted]
	_sil = MeshInstance3D.new()
	_sil.mesh = _sil_meshes[0]
	_sil.material_override = mat
	_sil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sil.visible = false
	add_child(_sil)
	_sil.set_instance_shader_parameter(&"wear", float(_dmg.get("torso", 0.0)))
	_mid_lod()
	if is_v3(style):
		MechV3.merge_pylons(self, key, mat)  # (each pylon at rest as one mesh: perf audit 2026-10-16)
		_v3_pkey = [Vector4.INF, Vector4.INF]


## The painted places on a custom machine in its own materials (MechV3.own_show) take the armour's material, and its part's wear.
func _own_paint_on(h: Node3D, mat: Material) -> void:
	for c in h.get_children():
		if c.has_meta("own_paint"):
			var mi := c as MeshInstance3D
			mi.material_override = mat
			var zone := _zone_of(h)
			if float(zone[1]) > 0.0:
				mi.set_instance_shader_parameter(&"low", zone[1])
			dmg_reg(zone[0], mi)


## The meshes kept from one machine to the next, by its paint. Never let go in a mission: its next machine finds its own there. (The
## hangar does, for what it tried on: LoadoutEditor._rebuild_model; and the way home, all of it: MissionLeftovers.)
static func mesh_caches() -> Array[Dictionary]:
	return [_part_cache, _sil_cache, _lod_meshes, MechV3._plate_cache, MechV3._pyl_cache, TsfHands._built, TsfPaint._made, TsfPaint._splits]


## The livery's paint by part (TsfPaint) changed on a machine built with keep_parts: only the parts it changed on are made
## again, and the machine stays as it stands (the hangar's ADVANCED tab: a click is a few ms, a new machine 100 to 200). Its
## far silhouette isn't: the hangar's camera never sees it.
func repaint() -> void:
	var base: Array = style_state.get("v3_base", [])
	if base.is_empty() or _kept.is_empty():
		return
	var was: Dictionary = style_state["v3_parts"]
	var now := TsfPaint.painted(self, base[0], base[1], false, was)
	style_state["v3_parts"] = now
	for mi: MeshInstance3D in _kept:
		var items: Array = _kept[mi]
		var hit := false
		for i in items.size():
			var it: Array = items[i]
			if it[0] != "g" or not (it[1] as Mesh).has_meta("part"):
				continue
			var mesh = now.get((it[1] as Mesh).get_meta("part"))
			if mesh != null and mesh != it[1]:
				items[i] = it.duplicate()
				items[i][1] = mesh
				hit = true
		if hit:
			mi.mesh = _merge(items)
	var own: Dictionary = style_state.get("v3_own", {})  # (a custom machine in its own materials: what's painted over them)
	if own.is_empty():
		return
	var meshes := TsfCustom.own_of(custom)
	for part: String in own:
		if now.get(part) != was.get(part) and meshes.has(part):
			MechV3.own_show(self, own[part], now[part], meshes[part], false)
			_own_paint_on(own[part], (_kept.keys()[0] as MeshInstance3D).material_override)


## The whole machine as one mesh, posed at stance s (no flavour, no walk): its armour parts
## only (no rifle, pintles, decals or flames: specks at that range).
func _bake_silhouette(s: float) -> ArrayMesh:
	var keep := [stance, _stance_eased]
	stance = s
	_stance_eased = s
	_pose(0.0)
	stance = keep[0]
	_stance_eased = keep[1]
	_have_prev = false  # the bake's sample isn't motion
	_hist.clear()
	_clock = 0.0
	_vel_fresh = true
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for mi in _part_mis:
		var xf := mi.transform
		var n: Node = mi.get_parent()
		while n != self:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var base := verts.size()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		verts.append_array(xf * v)  # (whole arrays at a time, as MechV2.append_mesh)
		var tn: PackedVector3Array = Transform3D(xf.basis, Vector3.ZERO) * nm
		for j in tn.size():
			tn[j] = tn[j].normalized()
		norms.append_array(tn)
		cols.append_array(arr[Mesh.ARRAY_COLOR])
		uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if base > 0:
			for j in ix.size():
				ix[j] += base
		idx.append_array(ix)
	if style_state.has("skel"):
		MechT89N.far_arrays(self, verts, norms, cols, uvs, idx)  # (t89n: its skinned body, posed on the CPU)
	return _array_mesh(verts, norms, cols, uvs, idx)


## The boarding kneel laid over this frame's pose (after the gait and the feet on the ground, before a fall): the
## hips go back and down with the right foot planted where it stood, the left foot steps back onto its toes and the
## left knee comes down, the chest leans over the knee. `kneel` is the motion's progress (0 standing .. 1 down);
## played backwards it's the stand-up. The standing end is this frame's own pose, so it eases out of whatever the
## legs were doing and back into it.
func _kneel_pose() -> void:
	var u := clampf(kneel, 0.0, 1.0)
	var sc := (_thigh + _shin) / (THIGH_L + SHIN_L)
	var hd := _hip_last
	var hp := hips.position
	var ank: Array[Vector3] = []  # each foot as it stands this frame: (x, ankle height, z), the model's frame
	var pitch := PackedFloat32Array([0.0, 0.0])
	for i in 2:
		var a := deg_to_rad(hd + _lpose[i * 4])
		var k := deg_to_rad(_lpose[i * 4 + 1])
		var fwd := _thigh * sin(a) + _shin * sin(a + k)
		var dn := _thigh * cos(a) + _shin * cos(a + k)
		ank.append(Vector3(0.0, hp.y - _hip_j - dn, hp.z - fwd))
		pitch[i] = _lpose[i * 4 + 2]
	var hj0 := Vector2(hp.y - _hip_j, hp.z)  # the hip joints (height, z) standing
	var k_r: Vector2 = rig.get("kneel_r", KNEEL_R)  # (a rig's own: the F-15's long shins put its knee on the ground lower)
	var k_l: Vector2 = rig.get("kneel_l", KNEEL_L)
	var hj1 := Vector2(_ankle + k_r.y * sc - KNEEL_DROP, ank[1].z + k_r.x * sc)  # knelt: over the planted right foot
	var e_dn := smoothstep(0.08, 1.0, u)
	var e_bk := smoothstep(0.0, 0.85, u)
	var hj := Vector2(lerpf(hj0.x, hj1.x, e_dn), lerpf(hj0.y, hj1.y, e_bk))
	var we := smoothstep(0.0, 0.25, u)  # (how far the gait's own hips and splay are taken out)
	# the left foot: a step back onto its toes, then down onto the knee, the instep flat
	var fin_l := Vector3(0.0, hj1.x - k_l.y * sc, hj1.y - k_l.x * sc)
	var land := Vector3(0.0, _ankle + 0.35, fin_l.z - 0.6)
	var s1 := smoothstep(0.0, 0.5, u)
	var s2 := smoothstep(0.5, 1.0, u)
	var al: Vector3 = ank[0].lerp(land, s1) + Vector3(0, sin(PI * s1) * 1.1, 0) if u < 0.5 else land.lerp(fin_l, s2)
	var pl := lerpf(pitch[0], -35.0, s1) if u < 0.5 else lerpf(-35.0, KNEEL_FOOT_L, s2)
	var tgt: Array[Vector3] = [al, ank[1]]
	var fp := PackedFloat32Array([pl, lerpf(pitch[1], 0.0, we)])
	var hd_now := lerpf(hd, 0.0, we)
	hips.basis = hips.basis.orthonormalized().slerp(Basis(), we)
	hips.position = Vector3(lerpf(hp.x, 0.0, we), hj.x + _hip_j, hj.y)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var ik := _leg_ik(hj.y - tgt[i].z, hj.x - tgt[i].y)
		var th := rad_to_deg(ik.x) - hd_now
		var kn := rad_to_deg(ik.y)
		var lat := lerpf(_lpose[i * 4 + 3], side * 3.0, we)  # (_lpose's splay has its side in it)
		legs[i].rotation = Vector3(deg_to_rad(th), 0.0, deg_to_rad(lat))
		shins[i].rotation = Vector3(deg_to_rad(kn), 0.0, 0.0)
		feet[i].rotation = Vector3(deg_to_rad(fp[i] - hd_now - th - kn), 0.0, -deg_to_rad(lat))  # (the soles flat again)
	var e_lean := smoothstep(0.25, 1.0, u)
	torso.rotation = Vector3(lerpf(torso.rotation.x, deg_to_rad(KNEEL_LEAN), e_lean), lerpf(torso.rotation.y, 0.0, we), lerpf(torso.rotation.z, 0.0, we))
	head.rotation.x += deg_to_rad(-KNEEL_LEAN * 0.45) * e_lean


## LORE / TSF BODY sees the machine's own hands. Keep the measured blade
## in model space for combat and give the sensor its own arm solve only.
## No changes to the body transform, the head camera, guns or simulation.
var gs_sensor := false
var _eye_blade := {}
var _eye_restore := {}
var _eye_pads := {}
var _eye_cut_w := 0.0
var _eye_cut_pose := [{}, {}]
var _eye_last := ["", ""]
var _eye_from := [{}, {}]
var _eye_return := [0.0, 0.0]


func _eye_reset() -> void:
	for node: Node3D in _eye_restore:
		if is_instance_valid(node):
			node.transform = _eye_restore[node]
	_eye_restore.clear()
	_eye_blade.clear()


func _eye_shoulders(hide_pads: bool) -> void:
	if hide_pads:
		if not _eye_pads.is_empty():
			return
		# The stationary clips can turn the back of the chest through the
		# view by a half turn. The sensor still sees its arms and legs.
		for mount: Node3D in [torso, units[0], units[1]]:
			for vi: VisualInstance3D in mount.find_children("*", "VisualInstance3D", true, false):
				if arms[0].is_ancestor_of(vi) or arms[1].is_ancestor_of(vi) or head.is_ancestor_of(vi):
					continue
				if vi.layers == 1 or vi.layers == MoveCam.OWN_LAYER:
					_eye_pads[vi] = vi.layers
					vi.layers = Cockpit.HEAD_LAYER
	elif not _eye_pads.is_empty():
		for vi: VisualInstance3D in _eye_pads:
			if is_instance_valid(vi) and vi.layers == Cockpit.HEAD_LAYER:
				vi.layers = _eye_pads[vi]
		_eye_pads.clear()


func sword_sensor(on: bool) -> void:
	gs_sensor = on
	if not on:
		_eye_reset()
		_eye_shoulders(false)
		_eye_cut_w = 0.0
		_eye_last = ["", ""]
		_eye_cut_pose = [{}, {}]


## Carry the blade with the shoulder line. Each pair is a wind-up and
## follow-through, in degrees (pitch, turn, bank). Both hands on the long
## sword share one pivot, so the support hand stays on the pommel.
const EYE_SWINGS := [
	[Vector3(12, -40, 4), Vector3(-8, 46, -5)],
	[Vector3(-9, 44, -5), Vector3(11, -43, 5)],
	[Vector3(4, -45, 2), Vector3(-3, 48, -3)],
	[Vector3(14, 40, -5), Vector3(-10, -46, 5)]
]


func _eye_arc(idx: int, t: float, second: bool) -> Dictionary:
	var hit := 0 if sword2_held and idx == 1 else idx
	var k: Array = EYE_SWINGS[hit]
	var sweep := smoothstep(0.08, 1.0, t)
	var reach := sin(PI * sweep)
	var turn: Vector3 = (k[0] as Vector3).lerp(k[1], sweep)
	var light := sword_one_hand or sword2_held
	var grip := Vector3(1.20 if light else 0.25, 2.29, -3.95 - 0.63 * reach)
	if light:
		turn.y += 7.0
		turn.x += 3.0
		grip.x -= 0.45 * reach
	if sword2_held and hit == SwordGround.FIN:
		# Pass under the first forearm, then extend as the blades part.
		if second:
			var clear := smoothstep(0.44, 0.95, sweep)
			turn.x += lerpf(-6.0, -2.0, clear)
			grip.y += lerpf(-0.70, -0.22, clear)
			grip.z += lerpf(0.85, -0.24, clear)
		else:
			turn.x += 5.0
			grip.y += 0.40
			grip.z -= 0.30
	# A small amount of give as the elbows extend. No reversal of
	# the wrist at the link between a forehand and its return cut.
	var yaw := turn.y * 0.30 + 7.0
	var pitch := turn.x * 0.40 + 8.0
	return {"f": grip, "yaw": yaw, "pitch": pitch, "roll": deg_to_rad(32.0),
			"swing": turn, "reach": reach}


func _eye_mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var q := SwordMoves.lerp_pose(a, b, t)
	q.roll = lerp_angle(a.get("roll", 0.0), b.get("roll", 0.0), t)
	q.swing = (a.get("swing", Vector3.ZERO) as Vector3).lerp(b.get("swing", Vector3.ZERO), t)
	q.reach = lerpf(a.get("reach", 0.0), b.get("reach", 0.0), t)
	return q


## One arm's keys in a forward-facing shoulder frame. The inactive
## second sword waits low at its own edge of the image.
func _eye_key(second: bool, dt: float) -> Dictionary:
	var i := 0 if second else 1
	var side := -1.0 if second or sword_hand == 0 else 1.0
	var act := sword2_act if second else sword_act
	var idx := sword2_var if second else sword_var
	var u := sword2_u if second else sword_u
	var seq := sword2_seq if second else sword_seq
	var key := "%s/%d/%d" % [act, idx, seq]
	var low := {"f": Vector3(2.85 if sword_one_hand else 1.5, 1.6, -4.30),
			"yaw": 14.0, "pitch": 19.0}
	if sword2_held:
		low = {"f": Vector3(3.50, 1.58, -3.50), "yaw": -4.0, "pitch": 18.0,
				"swing": Vector3(0.0, -8.0 * side, 0.0)}
	if side < 0.0:
		low = SwordMoves.mirror(low)
	if _eye_last[i] != key:
		_eye_from[i] = low if _eye_cut_pose[i].is_empty() else _eye_cut_pose[i]
		_eye_last[i] = key
		_eye_return[i] = 0.0
	var q := low
	if act == "ground" and idx >= 0 and idx <= SwordGround.FIN:
		var win := SwordGround.live(self, idx)
		var link := SwordGround.chain_u(self, idx)
		var t := clampf(inverse_lerp(win.x, minf(win.y, link), u), 0.0, 1.0)
		q = _eye_arc(idx, t, second)
		if side < 0.0:
			q = SwordMoves.mirror(q)
			q.roll = -q.roll
			q.swing *= Vector3(1.0, -1.0, -1.0)
		var ready := lerpf(win.x, minf(win.y, link), 0.14)
		q = _eye_mix(_eye_from[i], q, smoothstep(0.0, ready, u))
		q = _eye_mix(q, low, smoothstep(link, 1.0, u))
	else:
		# A linked dual cut can leave its partner idle with u frozen.
		# Retract it below the incoming forearm on its own clock.
		_eye_return[i] = minf(1.0, _eye_return[i] + dt / 0.30)
		var back := smoothstep(0.0, 1.0, _eye_return[i])
		q = _eye_mix(_eye_from[i], low, back)
		if sword2_held and _eye_from[i].has("roll"):
			q.f += Vector3(0.0, -0.96, 0.85) * sin(PI * back)
	var aim := Basis(Vector3.UP, deg_to_rad(q.yaw)) * Basis(Vector3.RIGHT, deg_to_rad(q.pitch))
	q.edge = aim * Vector3(-sin(q.roll), -cos(q.roll), 0.0)
	_eye_cut_pose[i] = q
	return MechV3.sword_reach(self, q, i if sword2_held else -1)


func _eye_cuts(dt: float) -> void:
	var cut := sword_act == "ground" and sword_var <= SwordGround.FIN
	cut = cut or (sword2_held and sword2_act == "ground" and sword2_var <= SwordGround.FIN)
	if not grounded or fallen or not sword_held or stance > 0.3 or (not cut and sword_act != ""):
		_eye_cut_w = 0.0
	else:
		_eye_cut_w = move_toward(_eye_cut_w, 1.0 if cut else 0.0, dt / (0.105 if cut else 0.18))
	_eye_shoulders(_eye_cut_w > 0.0)
	if _eye_cut_w <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, _eye_cut_w)
	var body := global_basis.orthonormalized() * Basis(Vector3.UP, -float(get_meta("gs_yaw", 0.0)))
	var chest := Transform3D(body, head.global_position + body * Vector3(0.0, -1.05, -4.25))
	var local := torso.global_transform.affine_inverse() * chest
	var main_pose := _eye_key(false, dt)
	var other := _eye_key(true, dt) if sword2_held else {}
	for i in 2:
		if sword_one_hand and not sword2_held and i != sword_hand:
			continue
		var second := sword2_held and i == 0
		if second or i == sword_hand:
			var blade := sword2_node() if second else sword_node()
			if blade != null:
				_eye_blade[i] = global_transform.affine_inverse() * blade.global_transform
		var pose := other if second else main_pose
		var arm := MechV3.sword_pose(self, i, Basis.IDENTITY, pose, i if sword2_held else -1)
		var turn := Basis.from_euler((pose.swing as Vector3) * (PI / 180.0))
		# Pivot between the shoulders and the hands. The grip follows a
		# broad arc but the shoulders stay outside the middle of the sight.
		var side := -1.0 if i == 0 else 1.0
		var socket := shoulder(side) - Vector3(0.0, 3.33, -0.85)
		var drive := Vector3(0.0, -0.18, -0.48) * float(pose.reach)
		var upper: Basis = turn * arm[0]
		var root := turn * socket + drive
		# The pauldron normally closes the back of the shoulder. Keep
		# that joint below the lens by swinging only the upper arm about
		# the elbow. Preserve the forearm frame and both points of grip.
		var tuck := smoothstep(-0.8, 1.1, -root.z)
		var lower: Basis = arm[1]
		if tuck > 0.0:
			var back := -(upper * (rig.elbow as Vector3))
			var elbow := root - back
			var anchor := Vector3(3.85 * side, -1.72, 2.30)
			var adjust := Quaternion(back.normalized(), (anchor - elbow).normalized())
			var bend := Basis(Quaternion.IDENTITY.slerp(adjust, tuck))
			root = elbow + bend * back
			lower = upper.transposed() * bend.transposed() * upper * lower
			upper = bend * upper
		var base := local * Transform3D(upper, root)
		var wrist: Basis = (arm[0] * arm[1]).inverse() * arm[2]
		for node: Node3D in [arms[i], forearms[i], rifles[i]]:
			_eye_restore[node] = node.transform
		arms[i].transform = arms[i].transform.interpolate_with(base, w)
		forearms[i].basis = forearms[i].basis.orthonormalized().slerp(lower.orthonormalized(), w)
		rifles[i].transform = rifles[i].transform.interpolate_with(Transform3D(wrist, _grip - wrist * TsfHands.gun_wrist(self, i).origin), w)
