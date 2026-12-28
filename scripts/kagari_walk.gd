extends Node3D
## KAGARI WALK (KagariWalk.bat, 2026-10-27): the rigged Meshy Kagari (tools/blender/kagari_meshy_rig.py) in the iso
## briefing room, under your control: WASD walks (screen-relative), Shift jogs, still = idle;
## the camera follows her. E by a chair sits her down (the camera swings round to face the screen square on, the
## seated view), E again stands her up. Tab swaps to the next rigged pilot (MODELS: every pilot from the master sheet,
## docs/art/pilots/PILOT_MODEL_PIPELINE.md); the others wait where you left them. Mouse wheel zooms. No collisions, only
## the room's floor as a fence.

const MODELS := [
	# (2026-11-02, the Developer: "we arent using any old assets this is the start": the A-pose master (the web-app figure
	# off docs/art/pilots/masters/MASTER_chibi_casual_bald_apose.png, joints src/joints_apose.json) and its hairstyles,
	# each cut off its own figure (a Sunburst hair-only edit of the master, Meshy API + Auto Split) and fitted onto her
	# scalp by tools/blender/pilot_hair_from_figure.py. Earlier lists: git history.)
	"res://assets/pilots/set4/apose_web_rigged.glb",
	"res://assets/pilots/set4/master_bob.glb",
	"res://assets/pilots/set4/master_ponytail.glb",
	"res://assets/pilots/set4/master_pigtails.glb",
	"res://assets/pilots/set4/master_medium.glb",
	"res://assets/pilots/set4/master_pixie.glb",
	"res://assets/pilots/set4/hardsuit_v2_rigged.glb",
	"res://assets/pilots/set4/hs_bob.glb",
	"res://assets/pilots/set4/hs_ponytail.glb",
	"res://assets/pilots/set4/hs_pigtails.glb",
	"res://assets/pilots/set4/hs_medium.glb",
	"res://assets/pilots/set4/hs_pixie.glb",
	"res://assets/pilots/set4/kurenai_coat_rigged.glb",
	"res://assets/pilots/set4/master_braid.glb",
	"res://assets/pilots/set4/master_twintails.glb",
	"res://assets/pilots/set4/master_topbun.glb",
	"res://assets/pilots/set4/master_spacebuns.glb",
	"res://assets/pilots/set4/hs_braid.glb",
	"res://assets/pilots/set4/hs_twintails.glb",
	"res://assets/pilots/set4/hs_topbun.glb",
	"res://assets/pilots/set4/hs_spacebuns.glb",
	"res://assets/pilots/set4/master_cap.glb",
	"res://assets/pilots/set4/hs_cap.glb",
	"res://assets/pilots/set4/male_casual_rigged.glb",
	"res://assets/pilots/set4/male_hardsuit_rigged.glb",
	"res://assets/pilots/set4/m_crewcut.glb",
	"res://assets/pilots/set4/m_spiky.glb",
	"res://assets/pilots/set4/m_medium.glb",
	"res://assets/pilots/set4/m_sidepart.glb",
	"res://assets/pilots/set4/m_slickback.glb",
	"res://assets/pilots/set4/m_messy.glb",
	"res://assets/pilots/set4/m_receding.glb",
	"res://assets/pilots/set4/mhs_crewcut.glb",
	"res://assets/pilots/set4/mhs_spiky.glb",
	"res://assets/pilots/set4/mhs_medium.glb",
	"res://assets/pilots/set4/mhs_sidepart.glb",
	"res://assets/pilots/set4/mhs_slickback.glb",
	"res://assets/pilots/set4/mhs_messy.glb",
	"res://assets/pilots/set4/mhs_receding.glb"]
const PIXEL_HEAD_PX := 0.19 * 0.88 / 62.0  # (pixelhead_test_render.py: the sheet's head:body ratio, prep frame metres)
const PIXEL_HEAD_NECK := Vector3(0.0, 0.826, -0.024)  # the drawn neck's bottom, prep frame (Blender (0, 0.024, 0.826))
const WALK_LIB := "res://assets/quaternius/ual/UAL1_Standard.glb"
const RIG_S := 0.944 / 0.593  # (kagari_meshy_rig.S: her 1.10 m model built at the pack's size)
const PILOT_SCALE := 1.3      # (iso_test.PILOT_SCALE)
const SET4_HEIGHT := 1.437     # m every set 4 pilot stands in the room (the casual chibi's height under the old hip scaling)
const SET4_HEAD := 0.90 / 1.10  # the Head bone's height on the bald master (joints_apose.json), of her full height
const AT := Vector3(3.0, 0.0, 4.0)
const HEAD_UP := 25.0          # degrees the walk's head is tipped back (the pack's walk looks down; her face hides)
const IDLE_LEGS := 0.6         # how far the idle's legs are eased back to her own straight stance (0 the pack's, 1 hers)
const IDLE_TRUNK := 0.6        # the same for the idle's hips, spine, neck and head (it slumps and leans to one side)
const CLAVICLES := 0.6         # every animation's collarbones eased back to her own (the pack's hero pose throws them back)
const IDLE_SPEED := 0.55       # the idle's breathing, slowed (the pack's is far too fast for her)
const TRUNK := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head"]
const LEGS := ["thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
const WALK_SPEED := 1.25       # m/s (her 1.43 m in the room: the pack's walk scaled down)
const JOG_SPEED := 2.7
const TURN := 10.0             # how fast she turns to face where she goes
const FLOOR := Rect2(0.3, 0.3, 7.4, 7.4)  # (the 8 x 8 m room, x/z) she stays on

const SIT_REACH := 0.9         # m: how close to a chair E sits her in it
const SIT_LIFT := 0.0          # m: her Sitting_Idle's hips onto the chair's seat (0.72 m chairs, 2026-10-27)
const SIT_PITCH := -22.0       # the seated view: square on to the screen wall (looking west), from behind the rows
const SIT_YAW := 90.0
const SIT_SIZE := 6.4          # m tall: the whole 6 m screen and the rows' backs

var her: Node3D                # the pilot you control (pilots[cur]) and her player
var ap: AnimationPlayer
var pilots: Array = []         # {"node", "ap", "seat", "stand_at"} per MODELS entry
var cur := 0
var room: IsoRoom
var seat := -1                 # the chair she sits in (room.seats), -1 standing
var _stand_at := Vector3.ZERO  # where she stood before sitting
var _k := 0.0                  # 0 the follow view .. 1 the seated view
var _zoom := 3.2               # the follow view's size (mouse wheel)
var _posing := false           # --pose-test: the animations play in place, no input

var cam: Camera3D


func _ready() -> void:
	var hint := Label.new()
	hint.text = "WASD / arrows walk     SHIFT jog     E sit in a chair / stand up     TAB next pilot     mouse wheel zoom"
	hint.position = Vector2(16, 12)
	hint.add_theme_font_size_override("font_size", 18)
	add_child(hint)
	room = IsoRoom.open("briefing")
	add_child(room)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.93, 0.84)
	env.ambient_light_energy = 0.42
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.light_energy = 0.75
	sun.rotation_degrees = Vector3(-38, 70, 0)
	sun.shadow_enabled = true
	add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.2
	cam.far = 120.0
	cam.rotation_degrees = Vector3(-30.0, 45.0, 0)
	add_child(cam)
	cam.current = true
	var along := Vector3(0.7, 0, -0.7)
	# the rigged ones, yours (all built at the pack's size, RIG_S, by kagari_meshy_rig.py)
	for i in MODELS.size():
		var k: Node3D = (load(MODELS[i]) as PackedScene).instantiate()
		var hk := Node3D.new()
		hk.position = AT - along * (0.5 - 0.8 * i)
		hk.scale = Vector3.ONE * PILOT_SCALE / RIG_S
		hk.rotation.y = deg_to_rad(45.0)
		add_child(hk)
		hk.add_child(k)
		if "/set4/" in MODELS[i]:
			# (set 4 is one character in different clothes, but kagari_meshy_rig.py scales each by its hip height, so a
			# figure with lower hips stood taller ("the size was WELL out", 2026-11-01): each stands SET4_HEIGHT tall instead)
			var box := AABB()
			var first := true
			for m in k.find_children("*", "MeshInstance3D", true, false):
				var mi := m as MeshInstance3D
				if mi.skin == null and not (mi.get_parent() is Skeleton3D):
					continue  # (the pack's stray Icosphere)
				var b := k.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
				box = b if first else box.merge(b)
				first = false
			if not first:
				hk.scale = Vector3.ONE * SET4_HEIGHT / box.size.y
			# (but hair counts in the box, so a tall bun stood her shorter (Kurenai, 2026-11-02): one on the A-pose
			# master's joints is sized by her Head bone instead, which sits at SET4_HEAD of the bald master's height)
			var sks := k.find_children("*", "Skeleton3D", true, false)
			if not sks.is_empty():
				var sk := sks[0] as Skeleton3D
				var hb := sk.find_bone("Head")
				if hb >= 0:
					var hy := (k.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(hb)).origin.y
					hk.scale = Vector3.ONE * SET4_HEIGHT * SET4_HEAD / hy
		if "pixelhead" in MODELS[i]:
			var sk := k.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			PixelHead.new().setup(sk, "res://assets/pilots/pixelhead_test", PIXEL_HEAD_PX * RIG_S, PIXEL_HEAD_NECK * RIG_S)
		if "--matt-hair" in OS.get_cmdline_user_args():
			_matt_hair(k)
		var pct: String = MODELS[i].get_file().get_basename().get_slice("_head", 1)
		var tag := Label3D.new()  # (which is which: the head scale it was baked at, over her head, always facing you)
		tag.text = (pct if pct != "" else "100").replace("_pad", "% FIXED").trim_suffix("%") + "%"
		if tag.text.ends_with("FIXED%"):
			tag.text = tag.text.trim_suffix("%")  # (TRIAL: the hair-only texture, pilot_hair_texfix.py)
		if "/set4/" in MODELS[i]:
			var lbl := {"apose_web_rigged": "MASTER", "master_bob": "BOB", "master_ponytail": "PONYTAIL",
					"master_pigtails": "PIGTAILS", "master_medium": "MEDIUM", "master_pixie": "PIXIE",
					"hardsuit_v2_rigged": "HARDSUIT", "hs_bob": "HS BOB", "hs_ponytail": "HS PONYTAIL",
					"hs_pigtails": "HS PIGTAILS", "hs_medium": "HS MEDIUM", "hs_pixie": "HS PIXIE",
					"kurenai_coat_rigged": "KURENAI",
					"master_braid": "BRAID", "master_twintails": "TWINTAILS", "master_topbun": "TOP BUN", "master_spacebuns": "SPACE BUNS", "hs_braid": "HS BRAID", "hs_twintails": "HS TWINTAILS", "hs_topbun": "HS TOP BUN", "hs_spacebuns": "HS SPACE BUNS", "master_cap": "HAT HAIR", "hs_cap": "HS HAT HAIR", "male_casual_rigged": "MALE", "male_hardsuit_rigged": "MALE HARDSUIT", "m_crewcut": "M CREWCUT", "m_spiky": "M SPIKY", "m_medium": "M MEDIUM", "m_sidepart": "M SIDEPART", "m_slickback": "M SLICKBACK", "m_messy": "M MESSY", "m_receding": "M RECEDING", "mhs_crewcut": "M HS CREWCUT", "mhs_spiky": "M HS SPIKY", "mhs_medium": "M HS MEDIUM", "mhs_sidepart": "M HS SIDEPART", "mhs_slickback": "M HS SLICKBACK", "mhs_messy": "M HS MESSY", "mhs_receding": "M HS RECEDING"}
			tag.text = lbl.get(MODELS[i].get_file().get_basename(), MODELS[i].get_file().get_basename())
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.font_size = 48
		tag.outline_size = 12
		tag.pixel_size = 0.004
		tag.position = Vector3(0, 2.0, 0)
		k.add_child(tag)
		pilots.append({"node": hk, "ap": _anims(k), "seat": -1, "stand_at": Vector3.ZERO})
	her = pilots[0]["node"]
	ap = pilots[0]["ap"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilot="):
			for n in int(a.substr(8)):
				_next_pilot()
	if "--walk-test" in OS.get_cmdline_user_args():
		_test()
	elif "--pose-test" in OS.get_cmdline_user_args():
		_pose_test()
	elif "--far-test" in OS.get_cmdline_user_args():
		_far_test()


## --pose-test: the chosen pilot alone, close, playing idle, walk and jog in place, facing the camera then side on;
## a shot of each into shots/kagari/pose_<anim>_<front|side>.png (2026-11-02: checking the rig and animation fixes).
func _pose_test() -> void:
	_posing = true
	for q in pilots:
		q["node"].visible = q["node"] == her
	her.position = AT
	_zoom = 1.7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zoom="):
			_zoom = float(a.substr(7))  # (closer, e.g. 0.8: the chin fix, 2026-11-02)
	for anim in ["idle", "walk", "jog_fwd"]:
		ap.play(anim)
		for view in [["front", 45.0], ["side", 135.0]]:
			her.rotation.y = deg_to_rad(view[1])
			await get_tree().create_timer(1.3).timeout
			get_viewport().get_texture().get_image().save_png("res://shots/kagari/pose_%s_%s.png" % [anim, view[0]])
	get_tree().quit()


## --far-test: every pilot in the line idling, the view zoomed out (the mipmap speckle shows far off); a shot at each
## zoom into shots/kagari/far_<zoom>.png (2026-11-02: the speckle check on the hardsuit hairstyles).
func _far_test() -> void:
	_posing = true
	ap.play("idle")
	for z in [4.0, 7.0, 12.0]:
		_zoom = z
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png("res://shots/kagari/far_%d.png" % int(z))
	get_tree().quit()


## --walk-test: holds walk-up for 1.5 s, then jog-right for 1 s, then lets go; prints where she is and what she plays,
## a shot of each into shots/kagari/.
func _test() -> void:
	if "--sit" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.5).timeout
		her.position = (room.seats[1][0] as Vector3) + Vector3(0.5, 0, 0)
		_sit_toggle()
		await get_tree().create_timer(1.6).timeout
		LogBatch.out("WALKTEST sit seat %d pos %s anim %s" % [seat, her.position, ap.current_animation])
		get_viewport().get_texture().get_image().save_png("res://shots/kagari/walktest_sit.png")
		_sit_toggle()
		await get_tree().create_timer(1.4).timeout
		get_viewport().get_texture().get_image().save_png("res://shots/kagari/walktest_room.png")
		get_tree().quit()
		return
	for step in [["ui_up", 1.5, "walk"], ["ui_right", 1.0, "jog"], ["", 0.8, "idle"]]:
		if step[0] != "":
			Input.action_press(step[0])
		if step[2] == "jog":
			var ev := InputEventKey.new()
			ev.physical_keycode = KEY_SHIFT
			ev.pressed = true
			Input.parse_input_event(ev)
		await get_tree().create_timer(step[1]).timeout
		LogBatch.out("WALKTEST %s pos %s anim %s" % [step[2], her.position, ap.current_animation])
		# (the feet: each ball bone's height now vs at rest, in the pilot's own skeleton space; minus = sunk in the floor)
		var fsk := her.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for b in ["ball_l", "ball_r"]:
			var bi := fsk.find_bone(b)
			var up := fsk.get_bone_global_rest(fsk.find_bone("Head")).origin.normalized()
			LogBatch.out("WALKTEST %s %s now %.4f rest %.4f" % [step[2], b, fsk.get_bone_global_pose(bi).origin.dot(up),
					fsk.get_bone_global_rest(bi).origin.dot(up)])
		get_viewport().get_texture().get_image().save_png("res://shots/kagari/walktest_%s.png" % step[2])
		if step[0] != "":
			Input.action_release(step[0])
	her.rotation.y = deg_to_rad(45.0)  # (facing the camera, close: the face and hair)
	_zoom = 1.8
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("res://shots/kagari/walktest_front.png")
	get_tree().quit()


## --matt-hair (TRIAL, 2026-11-01, the Developer: "what causes that speckliness in the hair when zoomed out"): Meshy's
## bumpy normal map and shiny roughness on the hair sparkle at lobby zoom (specular aliasing); the hair mesh here gets
## no normal map, full roughness, no metal.
func _matt_hair(k: Node3D) -> void:
	for m in k.find_children("hair_mesh*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := (mi.get_active_material(s) as BaseMaterial3D).duplicate() as BaseMaterial3D
			mat.normal_enabled = false
			mat.roughness_texture = null
			mat.roughness = 1.0
			mat.metallic_texture = null
			mat.metallic = 0.0
			mat.metallic_specular = 0.0
			mi.set_surface_override_material(s, mat)


## The pack's Idle, Walk and Jog_Fwd on her skeleton, looping, the head tipped back HEAD_UP (the idle too: her face).
func _anims(k: Node3D) -> AnimationPlayer:
	var src: Node = (load(WALK_LIB) as PackedScene).instantiate()
	var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var ln := String(sap.get_animation_library_list()[0])
	var sk := k.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var pk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var axis := (sk.get_bone_global_rest(sk.get_bone_parent(sk.find_bone("Head"))).basis.inverse() * Vector3.RIGHT).normalized()
	var back := Quaternion(axis, deg_to_rad(-HEAD_UP))
	var lib := AnimationLibrary.new()
	for n in ["Idle", "Walk", "Jog_Fwd", "Sitting_Idle"]:
		var a := sap.get_animation(n if ln == "" else ln + "/" + n).duplicate() as Animation
		a.loop_mode = Animation.LOOP_LINEAR
		# (2026-11-02, the Developer: "the breathing was far too fast, the posture was slumped and to one side, and the
		# shoulders seem rigged very far back in a heroic type pose": the idle slowed and its trunk eased back to her rest,
		# every animation's collarbones too; the idle's head, already eased, gets only the rest of its tip back)
		_ease(a, sk, ["clavicle_l", "clavicle_r"], CLAVICLES)
		if n == "Idle":
			_ease(a, sk, TRUNK, IDLE_TRUNK)
			_stretch(a, 1.0 / IDLE_SPEED)
		var tip := back if n != "Idle" else Quaternion(axis, deg_to_rad(-HEAD_UP * (1.0 - IDLE_TRUNK)))
		var t := a.find_track(NodePath("Armature/Skeleton3D:Head"), Animation.TYPE_ROTATION_3D)
		for i in a.track_get_key_count(t):
			a.track_set_key_value(t, i, tip * (a.track_get_key_value(t, i) as Quaternion))
		_fit_hips(a, pk, sk)
		if n == "Idle":
			_calm_legs(a, sk)
		# (the tracks point at the pack's "Armature/Skeleton3D"; a head-swapped pilot's armature is "body_arm", so its
		# tracks never resolved and it stood still, 2026-10-28: every track re-aimed at this pilot's own skeleton)
		var skp := String(k.get_path_to(sk))
		for i in a.get_track_count():
			var tp := String(a.track_get_path(i))
			if tp.begins_with("Armature/Skeleton3D:"):
				a.track_set_path(i, NodePath(skp + tp.substr(19)))
		lib.add_animation(n.to_lower(), a)
	src.free()
	var p := AnimationPlayer.new()
	k.add_child(p)
	p.root_node = p.get_path_to(k)
	p.add_animation_library("", lib)
	p.play("idle")
	return p


## The pack's hip track is in ITS pelvis's parent frame; a pilot rigged on her own joints (a whole VRoid girl) has a
## different one, and the pack's numbers sank her feet ~11 cm into the floor (2026-10-28). Each key goes to the pack's
## skeleton space, moves by the difference of the two rest hips, and comes back into this pilot's frame: her hips ride
## at her own height. (Pilots built on the pack's joints: no change.)
func _fit_hips(a: Animation, pk: Skeleton3D, sk: Skeleton3D) -> void:
	var pt := a.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
	if pt < 0:
		return
	var pb := pk.find_bone("pelvis")
	var sb := sk.find_bone("pelvis")
	var p_par := pk.get_bone_global_rest(pk.get_bone_parent(pb)) if pk.get_bone_parent(pb) >= 0 else Transform3D()
	var s_par := sk.get_bone_global_rest(sk.get_bone_parent(sb)) if sk.get_bone_parent(sb) >= 0 else Transform3D()
	var d := sk.get_bone_global_rest(sb).origin - pk.get_bone_global_rest(pb).origin
	for i in a.track_get_key_count(pt):
		var v: Vector3 = a.track_get_key_value(pt, i)
		a.track_set_key_value(pt, i, s_par.affine_inverse() * (p_par * v + d))


## The pack's Idle stands wide and a little crouched, knees bent and turned out: bowlegged on the pilots' thicker thighs
## and big boots (the Developer, 2026-10-27). Her legs are eased IDLE_LEGS of the way back to her own rest stance
## (straight knees, feet under the hips), the hips raised to match so the boots stay on the floor.
func _calm_legs(a: Animation, sk: Skeleton3D) -> void:
	for b in LEGS:
		var t := a.find_track(NodePath("Armature/Skeleton3D:" + b), Animation.TYPE_ROTATION_3D)
		if t < 0:
			continue
		var rest := sk.get_bone_rest(sk.find_bone(b)).basis.get_rotation_quaternion()
		for i in a.track_get_key_count(t):
			a.track_set_key_value(t, i, (a.track_get_key_value(t, i) as Quaternion).slerp(rest, IDLE_LEGS))
	var pt := a.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
	if pt >= 0:
		var ry := sk.get_bone_rest(sk.find_bone("pelvis")).origin.y
		for i in a.track_get_key_count(pt):
			var v: Vector3 = a.track_get_key_value(pt, i)
			v.y = lerpf(v.y, ry, IDLE_LEGS)
			a.track_set_key_value(pt, i, v)


## Bones' rotations eased k of the way back to her own rest pose, every key.
func _ease(a: Animation, sk: Skeleton3D, bones: Array, k: float) -> void:
	for b in bones:
		var t := a.find_track(NodePath("Armature/Skeleton3D:" + b), Animation.TYPE_ROTATION_3D)
		var bi := sk.find_bone(b)
		if t < 0 or bi < 0:
			continue
		var rest := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
		for i in a.track_get_key_count(t):
			a.track_set_key_value(t, i, (a.track_get_key_value(t, i) as Quaternion).slerp(rest, k))


## An animation played f times slower: every key's time and the length stretched (last key first, so none overtakes).
func _stretch(a: Animation, f: float) -> void:
	for t in a.get_track_count():
		for i in range(a.track_get_key_count(t) - 1, -1, -1):
			a.track_set_key_time(t, i, a.track_get_key_time(t, i) * f)
	a.length *= f


## Tab: control the next pilot (the one left keeps sitting or stands idle where she is).
func _next_pilot() -> void:
	pilots[cur]["seat"] = seat
	pilots[cur]["stand_at"] = _stand_at
	if seat < 0:
		ap.play("idle", 0.25)
	cur = (cur + 1) % pilots.size()
	her = pilots[cur]["node"]
	ap = pilots[cur]["ap"]
	seat = pilots[cur]["seat"]
	_stand_at = pilots[cur]["stand_at"]


func _process(d: float) -> void:
	_k = move_toward(_k, 1.0 if seat >= 0 else 0.0, d / 0.9)
	var k := ease(_k, -2.2)  # (in and out softly, iso_test's push-in)
	cam.size = lerpf(_zoom, SIT_SIZE, k)
	cam.rotation_degrees = Vector3(lerpf(-30.0, SIT_PITCH, k), lerpf(45.0, SIT_YAW, k), 0)
	var sc: Array = room.data.get("screen", [0.0, 4.0])
	var screen := Vector3(float(sc[0]) + 2.2, 1.45, float(sc[1]))
	_aim(((her.position if her else AT) + Vector3(0, 0.75, 0)).lerp(screen, k))
	if seat >= 0 or _posing:
		return
	var inp := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if inp == Vector2.ZERO:
		inp = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).limit_length(1.0)
	var b := Basis.from_euler(Vector3(0, deg_to_rad(45.0), 0))  # (the follow view's ground axes: input stays screen-relative)
	var dir := b.x * inp.x + b.z * inp.y
	var jog := Input.is_physical_key_pressed(KEY_SHIFT)
	if dir.length() > 0.1:
		her.position += dir * (JOG_SPEED if jog else WALK_SPEED) * d
		her.position.x = clampf(her.position.x, FLOOR.position.x, FLOOR.end.x)
		her.position.z = clampf(her.position.z, FLOOR.position.y, FLOOR.end.y)
		var want := atan2(dir.x, dir.z)  # (glTF: her front is +Z)
		her.rotation.y = lerp_angle(her.rotation.y, want, minf(1.0, TURN * d))
		var anim := "jog_fwd" if jog else "walk"
		if ap.current_animation != anim:
			ap.play(anim, 0.2)
	elif ap.current_animation != "idle":
		ap.play("idle", 0.25)


## E: into the nearest chair within SIT_REACH (facing the way it faces), or back up where she stood.
func _sit_toggle() -> void:
	if seat >= 0:
		seat = -1
		her.position = _stand_at
		ap.play("idle", 0.25)
		return
	var best := -1
	var bd := SIT_REACH
	for i in room.seats.size():
		if pilots.any(func(q): return q["seat"] == i and q["node"] != her):
			continue
		var p: Vector3 = room.seats[i][0]
		var dd := Vector2(p.x - her.position.x, p.z - her.position.z).length()
		if dd < bd:
			best = i
			bd = dd
	if best < 0:
		return
	seat = best
	_stand_at = her.position
	her.position = (room.seats[best][0] as Vector3) + Vector3(0, SIT_LIFT, 0)
	her.rotation.y = float(room.seats[best][1])  # (the chair's yaw: both fronts are +Z)
	ap.play("sitting_idle", 0.3)


func _aim(target: Vector3) -> void:
	cam.global_position = target + cam.global_transform.basis.z * 40.0


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_E:
		_sit_toggle()
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_TAB:
		_next_pilot()
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(1.5, _zoom * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(12.0, _zoom * 1.1)
