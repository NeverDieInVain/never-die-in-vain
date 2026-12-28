extends Node
## Dev showcase camera for the front-line defences (tests only: --dcam=<mode>, with --chase so
## the world view fills the screen). Runs after main.gd has placed the chase camera each frame
## and puts it somewhere else:
##   tsf     over the TSF's shoulder, looking out over the line to the north
##   ground  eye height in the fire trench, looking along it and out over the wire
##   noe     a nap-of-the-earth pass along the line, 25 m up, at 70 m/s
##   sky     high over the line, looking down at the BETA coming in (--skycam does this too)
##   orbit   circling the middle of the line, 140 m out
##   guns    behind the emplacements in turn (heavy gun, autocannon, mortar, rockets, HMG, bunker)
##   tour    tsf, ground, guns, noe, sky, orbit in turn (12 s each), for the clip
## The HUD is hidden. (No class_name: Defences adds it when the argument is there.)

var mode := "tsf"
var m  # main.gd
var d  # Defences
var _t := 0.0
var _sec := -1
var _sec_t := -100.0
var _g_eye := Vector3.ZERO


func _ready() -> void:
	process_priority = 1100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dcam="):
			mode = a.substr(7)
		elif a == "--skycam":
			mode = "sky"
	m = get_tree().current_scene
	d = Game.defences


func _process(dt: float) -> void:
	_t += dt
	if m == null or not ("chase_cam" in m) or d == null or d._lines.is_empty():
		return
	if m.hud:
		m.hud.visible = false
		m.comms.visible = false
		for bus in ["Radio", "Music"]:  # the showcase is about the line's own sound
			var bi := AudioServer.get_bus_index(bus)
			if bi >= 0:
				AudioServer.set_bus_mute(bi, true)
	var cam: Camera3D = m.chase_cam
	var L: Array = d._lines[0]
	var pts: PackedVector2Array = L[0]
	var cum: PackedFloat32Array = L[1]
	var front: Vector2 = L[2]
	var total := cum[cum.size() - 1]
	var mid := Defences._at(pts, cum, total * 0.5)
	var md := mode
	var lt := _t
	if mode == "tour":
		var modes := ["tsf", "ground", "guns", "noe", "sky", "orbit"]
		md = modes[int(_t / 12.0) % modes.size()]
		lt = fmod(_t, 12.0)
	var f3 := Vector3(front.x, 0, front.y)
	var side := Vector3(-front.y, 0, front.x)
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	match md:
		"tsf":
			var p: Vector3 = m.player.pos
			eye = p + Vector3(0, 21.0, 0) - f3 * 26.0 + side * 9.0
			look = p + f3 * 700.0 + Vector3(0, -20.0, 0)
		"ground":
			# Standing on the parados behind a trench section the BETA are going for (one of
			# the exposed ones; it holds a section for 8 s), looking out over it at them.
			if _t - _sec_t > 8.0 or _sec < 0:
				_sec_t = _t
				_sec = -1
				for u in d.pic._exposed:
					if u.kind == "trench" and u.owner == d:
						_sec = -1 - u.idx
						break
				if _sec < 0:
					_sec = d.s_pos.size() / 4
			var sp: Vector3 = d.s_pos[_sec]
			var sf: Vector2 = d.s_front[_sec]
			var sf3 := Vector3(sf.x, 0, sf.y)
			var want_eye := sp - sf3 * 9.0 + Vector3(-sf.y, 0, sf.x) * 7.0
			want_eye.y = Terrain.height(want_eye.x, want_eye.z) + 3.4
			_g_eye = want_eye if _g_eye == Vector3.ZERO else _g_eye.lerp(want_eye, minf(dt * 1.5, 1.0))
			eye = _g_eye
			look = sp + sf3 * 90.0 + Vector3(0, 3.0, 0)
		"guns":
			# Over the shoulder of one emplacement after another (4 s each), looking where it shoots.
			var order := ["heavy", "autocannon", "mortar", "rockets", "hmg", "bunker"]
			var want: String = order[int(lt / 4.0) % order.size()]
			var g := -1
			var bd := INF
			for i in d.g_kind.size():
				if Defences.KINDS[d.g_kind[i]] == want:
					var dd := Vector2(d.g_pos[i].x - mid.x, d.g_pos[i].z - mid.y).length()
					if dd < bd:
						bd = dd
						g = i
			if g < 0:
				g = 0
			var gp: Vector3 = d.g_pos[g]
			var yaw: float = d.g_yaw[g]
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var sd := Vector3(-fwd.z, 0, fwd.x)
			var r := float(Defences.STATS[want]["r"])
			eye = gp - fwd * (r * 2.6 + 6.0) + sd * (r * 1.2 + 3.0) + Vector3(0, r * 0.9 + 3.5, 0)
			look = gp + fwd * 120.0 + Vector3(0, 2.0, 0)
		"noe":
			var s := fmod(lt * 70.0 + 200.0, total)
			var c := Defences._at(pts, cum, s)
			eye = Vector3(c.x, 0, c.y) - f3 * 35.0
			eye.y = Terrain.height(eye.x, eye.z) + 25.0
			var c2 := Defences._at(pts, cum, minf(s + 160.0, total))
			look = Vector3(c2.x, 0, c2.y) + f3 * 60.0
			look.y = Terrain.height(look.x, look.z)
		"sky":
			# High behind the line, looking down over it at the BETA coming in.
			var c := mid + front * 160.0
			eye = Vector3(c.x, 0, c.y) - f3 * 520.0 + side * 140.0
			eye.y = Terrain.height(eye.x, eye.z) + 380.0
			look = Vector3(c.x, Terrain.height(c.x, c.y), c.y)
		"orbit":
			var a := lt * 0.12
			var c := Vector3(mid.x, Terrain.height(mid.x, mid.y), mid.y)
			eye = c + Vector3(sin(a) * 140.0, 45.0, cos(a) * 140.0)
			look = c + Vector3(0, 2.0, 0)
	m.terrain_view.follow(eye)  # (the ground's fine rings follow the camera, not the TSF)
	cam.global_position = Game.to_render(eye)
	cam.look_at(Game.to_render(look))
	cam.fov = 62.0
	cam.far = 9000.0
