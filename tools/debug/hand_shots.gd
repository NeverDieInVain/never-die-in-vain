extends Node3D
## Close-ups of a TSF's right (and left) hand in each hold: bare, the Type 87, the Type-79 (one and two hands), the Type-65.
##   godot --path . res://tools/debug/hand_shots.tscn --position 1900,600 -- <style> --out=<dir> [--states=bare,gun,sword,sword2,knife]
## Saves <dir>/<style>_<state>_<view>.png (views: out, front, in: the hand from its outside, the front, the body side), then quits.
var m: MechModel
var cam: Camera3D
var out := "user://hand_shots"
var st := "f4"
var states: Array = ["bare", "gun", "sword", "sword2", "knife"]
var dist := 6.5  # (--dist=: the camera's distance from the hand, m)
var xray := false  # (--xray: the held weapons see-through, to see the grip inside the fist)
var rifle := ""  # (--rifle=<type>: the hangar's gun, e.g. t87s the two-handed Type 87 Support)
var solo := false  # (--solo: only the hand and what it holds, the rest of the machine hidden; with --ortho a flat side-on view)
var ortho := 0.0  # (--ortho=<m>: an orthographic camera this many metres across)
var only_views: Array = []  # (--views=out,front,low,top,in: which views; all but top/in by default)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--rifle="):
			rifle = a.substr(8)
		elif a == "--solo":
			solo = true
		elif a.begins_with("--ortho="):
			ortho = float(a.substr(8))
		elif a == "--xray":
			xray = true
		elif a.begins_with("--views="):
			only_views = Array(a.substr(8).split(",", false))
		elif a.begins_with("--states="):
			states = Array(a.substr(9).split(",", false))
		elif not a.begins_with("--"):
			st = a
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.43, 0.45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.56, 0.6)
	env.environment.ambient_light_energy = 0.8
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var lv := Livery.DEFAULT.duplicate(true)
	if rifle != "":
		lv["rifle"] = rifle
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(lv), 4, st)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)
	cam = Camera3D.new()
	cam.fov = 30.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ortho="):
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = float(a.substr(8))
	add_child(cam)
	cam.current = true
	_run.call_deferred()


func _set_state(s: String) -> void:
	MechV3.hold_knife(m, -1)
	MechV3.hold_sword(m, false)
	m.set_unarmed(s == "bare")
	if s == "sword" or s == "sword2":
		MechV3.hold_sword(m, true, s == "sword2")
	elif s == "knife":
		MechV3.hold_knife(m, 1)
	elif s == "reload":
		m.start_reload(1, 60.0)  # (a long one: still mid-reload when the shots are taken)


func _run() -> void:
	if "--flex" in OS.get_cmdline_user_args():
		await _flex()
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(out)
	for s: String in states:
		_set_state(s)
		for i in 40:
			await get_tree().process_frame
		if m.gun_two_hand and "--tree" in OS.get_cmdline_user_args():
			var gn := MechV3._rifle_mesh(m.rifles[1])
			var hb := (m.hands[0] as Node3D).global_basis.orthonormalized()
			var gb := gn.global_basis.orthonormalized()
			var cup: Vector3 = (m.hands[0] as Node3D).global_transform * (TsfHands.posed_fist(m, "l", "support")[0] as Vector3)
			var sp: Vector3 = m._two_support
			print("SUPPORT cup %s  fore-end %s  apart %.2f m  wrist->support %.2f m" % [gn.global_transform.affine_inverse() * cup, Vector3(0, sp.y, sp.z), cup.distance_to(gn.global_transform * Vector3(0, sp.y, sp.z)), (m.hands[0] as Node3D).global_position.distance_to(gn.global_transform * sp)])
			print("SUPPORT palm(x).gun_y %.2f fingers(-y).gun_x %.2f fingers.-gun_z %.2f  hand.basis %s  two_k %.2f" % [hb.x.dot(gb.y), (-hb.y).dot(gb.x), (-hb.y).dot(-gb.z), (m.hands[0] as Node3D).basis, m._two_k])
		if "--tree" in OS.get_cmdline_user_args():
			_tree(m.hands[1], "")
			_tree(m.rifles[1], "")
		if "--tint" in OS.get_cmdline_user_args():  # (the finger hand in red: what's the hand's, what's the forearm's)
			for fh2 in m.find_children("finger_hand", "", true, false):
				for mi2 in (fh2 as Node).find_children("*", "MeshInstance3D", true, false):
					var tm := StandardMaterial3D.new()
					tm.albedo_color = Color(0.85, 0.15, 0.1)
					(mi2 as MeshInstance3D).material_override = tm
		if solo:
			_solo(m, [m.forearms[0], m.forearms[1]] if "--arms" in OS.get_cmdline_user_args() else [m.rifles[0], m.rifles[1], m.hands[0], m.hands[1]])
		if xray:
			_see_through(m.rifles[0])
			_see_through(m.rifles[1])
		for side in [1, 0]:
			if s != "sword2" and side == 0 and not (s == "gun" and m.gun_two_hand) and not "--both" in OS.get_cmdline_user_args():
				continue
			var h: Node3D = m.rifles[side]
			var fh := h.find_child("finger_hand", true, false) as Node3D
			if fh == null:
				fh = m.hands[side].find_child("finger_hand", true, false) as Node3D
			var cy := -0.7  # (--centre=<y>: the shot's middle that far down the hand from the wrist, the hand's frame)
			for a2 in OS.get_cmdline_user_args():
				if a2.begins_with("--centre="):
					cy = float(a2.substr(9))
			var c := fh.global_transform * Vector3(0, cy, -0.1) if fh else h.global_position
			var mb := m.global_basis
			var sx := -1.0 if side == 0 else 1.0
			var views := {"out": mb.x * sx - mb.z * 0.3, "front": -mb.z + mb.x * sx * 0.3, "low": -mb.z * 0.8 + mb.x * sx * 0.5 - mb.y * 0.9,
				"top": mb.y * 2.0 - mb.z * 0.3 + mb.x * sx * 0.2, "in": -mb.x * sx - mb.z * 0.4}
			for v: String in views:
				if (only_views.is_empty() and v in ["top", "in"]) or (not only_views.is_empty() and v not in only_views):
					continue
				var dir: Vector3 = (views[v] as Vector3) + mb.y * 0.2
				cam.global_position = c + dir.normalized() * dist
				cam.look_at(c, Vector3.UP)
				for i in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var path := "%s/%s_%s_%s%s.png" % [out, st, s, "l_" if side == 0 else "", v]
				get_viewport().get_texture().get_image().save_png(path)
				print("HANDSHOT ", path)
	get_tree().quit()


func _see_through(n: Node) -> void:
	if n.name == "finger_hand":
		return
	if n is GeometryInstance3D:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.1, 0.35)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = true
		(n as GeometryInstance3D).material_override = mat
	for c in n.get_children():
		_see_through(c)


## (--solo) Every mesh of the machine hidden but those under the held nodes (the leaves only, so the held ones stay shown).
func _solo(n: Node, keep: Array) -> void:
	if n in keep:
		return
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visible = false
	for c in n.get_children():
		_solo(c, keep)


## (--tree) What's under a node: names, shown or not, and a skeleton's posed bone turns.
func _tree(n: Node, ind: String) -> void:
	var vis := (n as Node3D).visible if n is Node3D else true
	var extra := ""
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		for b in mini(sk.get_bone_count(), 6):
			extra += " %s:%.0f" % [sk.get_bone_name(b), rad_to_deg(sk.get_bone_pose_rotation(b).get_angle())]
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra += " mesh %s aabb %s skin %s skel %s" % [mi.mesh, mi.mesh.get_aabb() if mi.mesh else null, mi.skin, mi.skeleton]
		if mi.skin:
			var bk := mi.bake_mesh_from_current_skeleton_pose()
			extra += " posed aabb %s" % [bk.get_aabb() if bk else null]
			extra += " fmt %d" % [mi.mesh.surface_get_format(0)]
	print("TREE ", ind, n.name, " vis ", vis, extra)
	for c in n.get_children():
		_tree(c, ind + "  ")


## (--flex, with --fingerhands; record it with Godot's --write-movie) The bare right hand close up, the camera drifting round it, its
## fingers run through the shared poses (TsfHands' bones driven straight: open, fist, a wave of the fingers one by one, the gun's
## grip, the trigger finger off and on, the knife's, a point), both hands alike.
const FLEX := [["open", 0.8], ["sword", 0.9], ["open", 0.7], ["roll", 1.6], ["open", 0.6], ["gun", 0.8], ["reload", 0.6], ["gun", 0.6],
	["reload", 0.6], ["knife", 0.8], ["open", 0.6], ["point", 1.0], ["support", 0.8], ["open", 0.8]]
const FLEX_MOVE := 0.4  # s from one pose to the next


func _flex() -> void:
	_set_state("bare")
	for i in 30:
		await get_tree().process_frame
	_solo(m, [m.forearms[1]])  # (the rest of the machine out of the way: the hand hangs palm in, by the thigh)
	var hs: Array = m.style_state.get("finger_hands", [])
	if hs.is_empty():
		push_error("hand_shots --flex: no finger hands (pass --fingerhands)")
		return
	var cur := []
	for h: Dictionary in hs:
		cur.append(TsfHands.pose_quats(m, h["k"], "open"))
	var t0 := 0.0
	var steps := []  # [start time, from pose index, name, hold]
	for st: Array in FLEX:
		steps.append([t0, st[0], st[1]])
		t0 += FLEX_MOVE + float(st[1])
	var t := 0.0
	var from := [cur[0], cur[1]]
	var si := -1
	while t < t0:
		var k := 0
		while k + 1 < steps.size() and t >= float(steps[k + 1][0]):
			k += 1
		if k != si:
			si = k
			from = [cur[0], cur[1]]
		var u := clampf((t - float(steps[k][0])) / FLEX_MOVE, 0.0, 1.0)
		for i in hs.size():
			var h: Dictionary = hs[i]
			var name: String = steps[k][1]
			var q := []
			if name == "roll":  # (each finger in turn closes and opens again, index to pinky, then the thumb)
				var op := TsfHands.pose_quats(m, h["k"], "open")
				var fs := TsfHands.pose_quats(m, h["k"], "sword")
				var tt := t - float(steps[k][0])
				for b in op.size():
					var f := 0 if b == 0 else (b - 1) / 3  # (0 thumb, 1 index .. 4 pinky)
					var order := 4 if f == 0 else f - 1
					var w := clampf(sin(clampf((tt - order * 0.22) / 0.7, 0.0, 1.0) * PI), 0.0, 1.0)
					q.append((op[b] as Quaternion).slerp(fs[b], smoothstep(0.0, 1.0, w)))
			else:
				var to := TsfHands.pose_quats(m, h["k"], name)
				for b in to.size():
					q.append((from[i][b] as Quaternion).slerp(to[b], smoothstep(0.0, 1.0, u)))
			TsfHands._apply(h, q)
			cur[i] = q
		var fh: Node3D = (hs[1] as Dictionary)["node"]
		var sk: Skeleton3D = (hs[1] as Dictionary)["sk"]
		var tip := sk.global_transform * sk.get_bone_global_pose(9).origin  # (the middle finger's last segment)
		var c := (sk.global_transform * Vector3.ZERO).lerp(tip, 0.5)
		# (seen from the index finger's side, the fingers' curl side on, drifting round toward the palm and back: the hand's frame,
		# the palm to -x on the right hand, the index toward -z)
		var a := lerpf(0.35, 1.1, 0.5 - 0.5 * cos(t / t0 * TAU))
		var dir := fh.global_basis.orthonormalized() * Vector3(-sin(0.0) - cos(a) * 0.9, 0.15, -sin(a))
		cam.global_position = c + dir.normalized() * dist
		cam.look_at(c, Vector3.UP)
		await get_tree().process_frame
		t += 1.0 / 30.0
