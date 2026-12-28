extends Node3D
## Close-ups of a TSF's hands on a held gun, for posing the fingers (the Developer 2026-11-12: the two-handed holds, "manually set
## correct finger positions yourself"): the model standing, its rifle (--rifle=) held two-handed (--twohand: the AC Type 87's hold, the
## left gun holstered; a two-handed gun holds that way by itself), each hand shot from several sides.
##   godot --path . --audio-driver Dummy --position 1900,600 res://tools/hand_closeup.tscn -- <out dir> --tsf=f4 --rifle=t87s [--twohand] [--fingerhands]
## Out: <dir>/L_<view>.png, R_<view>.png. Quits by itself.

const W := 900
const H := 700
const VIEWS := {"front": Vector3(0, 0.15, -1), "below": Vector3(0.2, -0.8, -0.6), "out": Vector3(-1, 0.1, -0.3), "in": Vector3(1, 0.2, -0.4), "above": Vector3(0.1, 1, -0.3)}
const DIST := 3.2

var out := "."
var m: MechModel
var vp: SubViewport
var cam: Camera3D
var frames := 0
var shots: Array = []


func _ready() -> void:
	var style := "f4"
	var two := false
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a
		elif a.begins_with("--tsf="):
			style = a.substr(6)
		elif a == "--twohand":
			two = true
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.player_type()
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	w.add_child(m)
	m.set_unarmed(false)
	m.holster_hand(0, two, false)
	m.rifle_two_hand = two or m.gun_two_hand
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 145, 0)
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(30, -35, 0)
	fill.light_energy = 0.5
	w.add_child(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.72, 0.73, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.74)
	env.environment.ambient_light_energy = 0.8
	w.add_child(env)
	cam = Camera3D.new()
	cam.fov = 40.0
	w.add_child(cam)
	cam.current = true
	for side in ["L", "R"]:
		for v in VIEWS:
			shots.append([side, v])


func _bb(n: Node, acc: Array, ref := Transform3D.IDENTITY) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as Node3D).is_visible_in_tree():
		var ab: AABB = ref * (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
		acc[0] = ab if acc[0] == null else (acc[0] as AABB).merge(ab)
	for c in n.get_children():
		_bb(c, acc, ref)


func _process(_d: float) -> void:
	frames += 1
	if frames == 119 and "--measure" in OS.get_cmdline_user_args():  # (sizes: the machine's height, the held gun's box)
		var all := [null]
		var g := [null]
		_bb(m, all)
		_bb(m.rifles[1], g, m.rifles[1].global_transform.affine_inverse())
		print("MEASURE mech %s  gun %s" % [(all[0] as AABB).size, (g[0] as AABB).size])
	if frames < 120:
		return
	var idx := (frames - 120) / 4
	if idx >= shots.size():
		get_tree().quit()
		return
	var s: Array = shots[idx]
	var hand: Node3D = m.hands[0]
	var c := hand.global_position + hand.global_basis.orthonormalized() * Vector3(0, -0.6, 0)
	var v: Vector3 = VIEWS[s[1]]
	if s[0] == "R":  # (the right hand on the grip: the rifle node, its fingers round it; the views mirrored; the shoulder armour hidden)
		c = m.rifles[1].global_position
		v.x = -v.x
		for pd in m.style_state.get("v3_pads", []):
			if pd != null:
				(pd as Node3D).visible = false
	var dir: Vector3 = m.global_basis.orthonormalized() * v
	cam.fov = 40.0 if s[0] == "L" else 9.0
	cam.look_at_from_position(c + dir.normalized() * DIST * (2.5 if s[0] == "L" else 9.0), c, Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.FORWARD)
	if (frames - 120) % 4 == 3:
		vp.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [s[0], s[1]]))
