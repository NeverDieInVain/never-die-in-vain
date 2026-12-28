extends Node3D
## THE TSF CARRIER: LAUNCH (2026-10-18; the trailer's build-up and, later, the missions' carrier starts). The
## carrier at sea (scripts/carrier_ship.gd, the Blender model; scripts/carrier_ocean.gd) with up to 10 TSFs
## brought up its elevators, stepped to their pads and launched in formation (scripts/carrier_launch.gd),
## seen through a set of cinematic cameras. SETTINGS > DEBUG SCENES > CINEMATIC, or
##   godot --path . res://scenes/carrier/carrier_launch.tscn -- [args]
## Off the record: nothing here touches a save (any user argument makes the game use its test saves).
##
## Args (all optional):
##   --carrier-cam=<name>     the camera (CAMS): director (the cut, default), hangar, elevator, deck_wide, island,
##                            liftoff, chase, orbit (drag to orbit, wheel to zoom), waterline, horizon (stills)
##   --carrier-tod=<t>        dusk (default) | dawn | day | night
##   --carrier-timing=<t>     trailer (default here: brisk) | full (CarrierLaunch.DEFAULTS: a real deck's pace)
##   --carrier-cfg=k:v,k:v    any CarrierLaunch setting (rise:6,climb_h:50,from:elevator,count:5,heading:20 ...)
##   --carrier-count=N        TSFs (1..10)
##   --carrier-shots=<dir>    the stills (SHOTS: each camera at its moment) into <dir>, then quit (windowed)
##   --carrier-quit=<s>       quit after s seconds
##   --carrier-bench          frame times, draw calls and triangles per camera, printed as "CARRIER BENCH" at the end
##   --carrier-ui=off         no on-screen label (the movie / shots turn it off themselves)
##   --carrier-log            the launcher's steps and signals (lifted_off, handed_off, departed, all_launched)
##   --carrier-hide=a,b       tests: leave out ship / ocean / tsf / glow / sun / sky / lights / fx
## Keys: 1-6 the cameras, 0 the director, 9 orbit, R restart, T time of day, Esc back to the menu.
## Movie (offline, fixed fps): the windowed exe with --write-movie <file.avi> --fixed-fps 30 --quit-after <frames>.

const CAMS := ["director", "hangar", "elevator", "deck_wide", "island", "liftoff", "chase", "orbit", "waterline", "horizon"]
## The director's cut (trailer timing): [from s, camera]. The liftoff and chase cameras pick their own subject.
const CUT := [[0.0, "hangar"], [3.6, "elevator"], [8.4, "deck_wide"], [12.0, "island"], [14.6, "liftoff"], [19.6, "chase"]]
## --carrier-shots: [time s, camera, file, the TSF it's on (-1: the camera's own pick)]
const SHOTS := [[3.0, "hangar", "hangar_deck", -1], [4.0, "waterline", "hull_waterline", -1], [5.0, "horizon", "sea_horizon", -1],
	[6.8, "elevator", "elevator_rising", 2], [10.5, "deck_wide", "deck_wide", -1],
	[13.4, "island", "island_top", -1], [16.3, "liftoff", "liftoff", 1], [24.0, "chase", "chase", -1]]
const TRAILER := {"stagger": 1.2, "warn": 0.8, "rise": 6.0, "lower": 5.0, "hold": 0.6, "turn": 0.8, "walk": 11.0,
	"settle": 0.4, "spool": 1.4, "climb": 3.0, "board": 0.6}
const TODS := NavalLook.TODS

var ship: CarrierShip
var ocean: CarrierOcean
var launch: CarrierLaunch
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var models: Array = []
var cam_name := "director"
var tod := "dusk"
var _cfg := {}
var _count := 10
var _t := 0.0
var _quit := -1.0
var _shots := ""
var _shot_i := 0
var _shot_only := false
var _bench := false
var _ui := true
var _label: Label
var _orbit := Vector3(-35.0, 18.0, 420.0)  # yaw, pitch, distance
var _drag := false
var _leaving := false
var _bench_stats := {}  # cam -> [frames, ms sum, ms max, draws sum, prims sum]
var _subject := {}  # cam -> the TSF it's on (picked as it cuts in)
var _last_cam := ""
var _drift := Vector2.ZERO
var _pose_us := 0.0
var _pose_n := 0


func _ready() -> void:
	var timing := "trailer"
	# From the menu (SETTINGS > DEBUG SCENES > CINEMATIC): the preset's own "carrier" block (data/debug_scenes.json).
	if DebugScenes.current != "":
		var pc = DebugScenes.preset(DebugScenes.current).get("carrier", {})
		if pc is Dictionary:
			cam_name = String(pc.get("cam", cam_name))
			tod = String(pc.get("tod", tod))
			timing = String(pc.get("timing", timing))
			var c = pc.get("cfg", {})
			if c is Dictionary:
				_cfg.merge(c, true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carrier-cam="):
			cam_name = a.substr(14)
		elif a.begins_with("--carrier-tod="):
			tod = a.substr(14)
		elif a.begins_with("--carrier-timing="):
			timing = a.substr(17)
		elif a.begins_with("--carrier-count="):
			_count = clampi(int(a.substr(16)), 1, 10)
		elif a.begins_with("--carrier-shots="):
			_shots = a.substr(16)
		elif a.begins_with("--carrier-quit="):
			_quit = float(a.substr(15))
		elif a.begins_with("--quit="):
			_quit = float(a.substr(7))  # (the game's own --quit: the QA sweep's debug-scene look, dbg_*, timed out at 240 s without it)
		elif a == "--carrier-bench":
			_bench = true
		elif a == "--carrier-ui=off":
			_ui = false
		elif a.begins_with("--carrier-cfg="):
			for kv in a.substr(14).split(",", false):
				var p := kv.split(":")
				if p.size() == 2:
					_cfg[p[0]] = p[1] if not p[1].is_valid_float() else float(p[1])
	if timing == "trailer":
		for k in TRAILER:
			if not _cfg.has(k):
				_cfg[k] = TRAILER[k]
	_cfg["count"] = _count
	if _shots != "" or Engine.get_write_movie_path() != "":  # (no label on the stills or the movie)
		_ui = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _bench:  # (frame times uncapped: no vsync, no fps cap)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	_build_world()
	_build_tsfs()
	_build_ui()
	_set_tod(tod)
	_restart()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carrier-hide="):  # (tests: leave things out, to find what draws what)
			for k in a.substr(15).split(",", false):
				match k:
					"ship": ship.visible = false
					"ocean": ocean.visible = false
					"tsf":
						for m: MechModel in models:
							m.visible = false
					"glow": env.glow_enabled = false
					"sun": sun.visible = false
					"sky":
						env.background_mode = Environment.BG_COLOR
						env.background_color = Color(0.5, 0.45, 0.55)
					"lights":
						for c in ship.find_children("*", "Light3D", true, false):
							(c as Light3D).light_energy = 0.0
					"fx":
						for c in ship.find_children("*", "CPUParticles3D", true, false):
							c.visible = false
		elif a.begins_with("--carrier-shotonly="):
			var keep := int(a.substr(19))
			_shot_i = keep
			_shot_only = true
	LogBatch.out("CARRIER: %d TSFs, camera %s, %s, timing %s" % [_count, cam_name, tod, timing])


func _build_world() -> void:
	var w := NavalLook.build(self)
	env = w[0]
	sky_mat = w[1]
	sun = w[2]
	ocean = CarrierOcean.new()
	add_child(ocean)
	ship = CarrierShip.new()
	add_child(ship)
	cam = Camera3D.new()
	cam.fov = 45.0
	cam.near = 0.3
	cam.far = 16000.0  # (past the sea's 11.5 km edge: the fog has it by then)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true


## The flight: the current kit (AC Type 87 in hand, the hangar's pylon loads), the default model (k89).
func _build_tsfs() -> void:
	var loads: Array = ["ac57", "t87sword", "ac57sword", "t87", "ac57", "dualsword", "ac57", "t87sword", "ac57sword", "t87"]
	for i in _count:
		var liv := Livery.normalize(Livery.DEFAULT).duplicate(true)
		liv["rifle"] = WeaponMeshes.player_type()
		var pl: String = loads[i]
		liv["pintle"] = pl if pl in Livery.PINTLE_ISSUED else Livery.PINTLE_DEFAULT
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, i + 1)
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m)
		models.append(m)


func _restart() -> void:
	if launch != null:
		launch.queue_free()
	launch = CarrierLaunch.new()
	add_child(launch)
	for m: MechModel in models:
		m.visible = true
	launch.setup(ship, models, _cfg)
	if "--carrier-log" in OS.get_cmdline_user_args():  # (tests: the launcher's signals, as a mission would see them)
		launch.lifted_off.connect(func(i: int, _m: MechModel): print("CARRIER SIGNAL t %.2f lifted_off %d" % [launch.clock, i + 1]))
		launch.handed_off.connect(func(i: int, m: MechModel, v: Vector3): print("CARRIER SIGNAL t %.2f handed_off %d at %s, %s m/s" % [launch.clock, i + 1, m.global_position.snapped(Vector3.ONE * 0.1), v.snapped(Vector3.ONE * 0.1)]))
		launch.departed.connect(func(i: int): print("CARRIER SIGNAL t %.2f departed %d" % [launch.clock, i + 1]))
		launch.all_launched.connect(func(): print("CARRIER SIGNAL t %.2f all_launched" % launch.clock))
	for p in 10:
		ship.set_deflector(p, 0.0)
	launch.start()
	_t = 0.0
	_subject.clear()


func _process(dt: float) -> void:
	_t += dt
	_drift += Vector2(3.0, 1.0) * dt
	RenderingServer.global_shader_parameter_set("cloud_drift", Vector4(_drift.x, _drift.y, cam.global_position.x, cam.global_position.z))
	if _quit > 0.0 and _t >= _quit:
		_finish()
		return
	var cn := cam_name
	if cn == "director":
		cn = "hangar"
		for c: Array in CUT:
			if _t >= float(c[0]):
				cn = c[1]
	if _shots != "":
		cn = _shot_cam()
	if cn != _last_cam:
		if _shots == "":
			_subject.erase(cn)
		_last_cam = cn
	_place_cam(cn, dt)
	ocean.follow(cam.global_position)
	if _bench and _t > 0.5:
		var st: Array = _bench_stats.get(cn, [0, 0.0, 0.0, 0, 0])
		st[0] += 1
		st[1] += dt * 1000.0
		st[2] = maxf(st[2], dt * 1000.0)
		st[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		st[4] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_bench_stats[cn] = st
		_pose_us += MechModel.prof_usec
		_pose_n += 1
	MechModel.prof_usec = 0
	if _label != null:
		_label.visible = _ui
		_label.text = "TSF CARRIER  camera: %s%s   %s   t %.1f\n0 director  1 hangar  2 elevator  3 deck  4 island  5 lift-off  6 chase  9 orbit   R restart  T time of day  Esc menu" % [
			cn, " (director)" if cam_name == "director" else "", tod.to_upper(), _t]


# --- The cameras ------------------------------------------------------------------------------------------------

func _place_cam(cn: String, dt: float) -> void:
	var D := CarrierShip.DECK_Y
	var Z: Array = CarrierShip.ELEV_Z
	match cn:
		"hangar":
			# Down in the hangar: the second wave in its scaffold bay, a platform going up the shaft beyond.
			var k := clampf(_t / 6.0, 0.0, 1.0)
			_look(Vector3(-22.0 + 3.0 * k, 9.0 + 1.0 * k, float(Z[3]) + 46.0), Vector3(-2.0, 17.0, float(Z[3]) + 4.0), 58.0)
		"elevator":
			# On the deck at the shaft's lip: the TSF coming up out of it.
			var i := _pick(cn, ["ride", "board"], 2)
			var top := ship.elevator_top(int(launch.tsf[i]["e"]))
			var z := float(Z[int(launch.tsf[i]["e"])])
			var k := clampf((_t - 3.6) / 5.0, 0.0, 1.0)
			_look(Vector3(-8.0 + 2.0 * k, D + 1.5, z - 21.0), Vector3(0.0, maxf(top.y + 10.0, D + 3.0), z), 52.0)
		"deck_wide":
			var k := _t * 0.012
			_look(Vector3(-185.0 + 40.0 * k, 92.0, -205.0 + 25.0 * k), Vector3(5.0, D, -10.0), 40.0)
		"waterline":
			# Low over the water off the port bow: the hull meeting the sea, the bow wave.
			_look(Vector3(-72.0, 4.0, -182.0), Vector3(-30.0, 6.0, -90.0), 50.0)
		"horizon":
			# From the island's height out over the open sea: one surface to the horizon.
			_look(Vector3(-60.0, 45.0, -170.0), Vector3(-900.0, 0.0, -2400.0), 60.0)
		"island":
			_look(Vector3(41.0, D + 44.0, -14.0), Vector3(-14.0, D, -82.0), 50.0)
		"liftoff":
			# Low on the deck by a pad: the TSF lifting off right over the lens.
			var i := _pick(cn, ["spool", "settle", "turn_in", "walk_off", "turn_out", "hold"], 1)
			var s: Dictionary = launch.tsf[i]
			var pp := ship.pad(int(s["pad"])) if String(launch.cfg["from"]) == "pad" else ship.elevator_top(int(s["e"]))
			var side := signf(pp.x) if pp.x != 0.0 else -1.0
			var eye := Vector3(pp.x + side * 12.0, D + 1.6, pp.z - 30.0)
			var tp := launch.world_pos(i) + Vector3(0, 9.0, 0)
			# (the look held part way down: the deck and the island stay in the frame as it goes up over the lens)
			var at := tp.lerp(pp + Vector3(0, 11.0, 0), 0.4)
			_look(eye, at, 64.0, dt)
		"chase":
			# Off the leader's port quarter as the wing forms on it and goes (the others come up into the frame).
			var i := _pick(cn, ["depart", "climb", "spool"], 0)
			if launch._leader >= 0 and String(launch.tsf[launch._leader]["phase"]) == "depart":
				i = launch._leader
			var p := launch.world_pos(i)
			var s: Dictionary = launch.tsf[i]
			var v: Vector3 = s["vel"] if String(s["phase"]) == "depart" else Vector3(0, 0, -1)
			var fwd := Vector3(v.x, 0, v.z).normalized() if Vector2(v.x, v.z).length() > 5.0 else Vector3(0, 0, -1)
			var right := fwd.cross(Vector3.UP)
			var want := p - fwd * 34.0 + Vector3.UP * 7.0 - right * 20.0
			var at := p + fwd * 45.0 + right * 4.0
			if not _subject.has("chase_pos"):
				_subject["chase_pos"] = want
			var cp: Vector3 = (_subject["chase_pos"] as Vector3).lerp(want, minf(dt * 3.0, 1.0))
			_subject["chase_pos"] = cp
			_look(cp, at, 50.0)
		"orbit":
			var yaw := deg_to_rad(_orbit.x)
			var pitch := deg_to_rad(_orbit.y)
			var c := Vector3(0, D, 0)
			_look(c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * _orbit.z, c, 45.0)


## The TSF a camera's on: the first in one of `phases` (the earliest elevator), kept while it's on screen.
func _pick(cn: String, phases: Array, fallback: int) -> int:
	if _subject.has(cn):
		return int(_subject[cn])
	var best := -1
	for ph in phases:
		for s: Dictionary in launch.tsf:
			if String(s["phase"]) == ph and not s["free"]:
				best = int(s["i"])
				break
		if best >= 0:
			break
	if best < 0:
		best = mini(fallback, launch.tsf.size() - 1)
	_subject[cn] = best
	return best


func _look(eye: Vector3, at: Vector3, fov: float, _dt := 0.0) -> void:
	cam.fov = fov
	cam.global_position = eye
	if (at - eye).length() > 0.01:
		cam.look_at(at, Vector3.UP)


func _shot_cam() -> String:
	var i := mini(_shot_i, SHOTS.size() - 1)
	var s: Array = SHOTS[i]
	if _t >= float(s[0]):
		var c: String = s[1]
		if not _subject.has("shot%d" % i):
			_subject["shot%d" % i] = true
			if int(s[3]) >= 0:
				_subject[c] = int(s[3])
			_place_cam(c, 0.0)
			_save_shot.call_deferred(String(s[2]))
		return c
	return s[1]


func _save_shot(fname: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	var img := get_viewport().get_texture().get_image()
	var path := _shots.path_join(fname + ".png")
	img.save_png(path)
	LogBatch.out("CARRIER SHOT %s (t %.1f)" % [path, _t])
	_shot_i += 1
	if _shot_i >= SHOTS.size() or _shot_only:
		_finish()


func _finish() -> void:
	if _leaving:
		return
	_leaving = true
	if _bench:
		var keys := _bench_stats.keys()
		for k in keys:
			var st: Array = _bench_stats[k]
			var n := maxi(int(st[0]), 1)
			LogBatch.out("CARRIER BENCH %-10s frames %4d  avg %.2f ms (%.0f fps)  worst %.2f ms  draws %d  tris %d" % [k, n, st[1] / n, 1000.0 * n / maxf(st[1], 0.001), st[2], st[3] / n, st[4] / n])
		LogBatch.out("CARRIER BENCH MechModel posing (all TSFs) %.3f ms/frame" % (_pose_us / 1000.0 / maxf(_pose_n, 1)))
	get_tree().quit()


# --- Time of day ----------------------------------------------------------------------------------------------

func _set_tod(t: String) -> void:
	tod = t if t in TODS else "dusk"
	var L := NavalLook.apply(tod, env, sky_mat, sun)
	ocean.set_param("sun_dir", L["sun_dir"])
	ocean.set_param("deep_col", L["deep"])
	ocean.set_param("crest_col", L["crest"])
	ocean.set_param("sky_col", L["skyc"])
	ocean.set_param("light_tint", L["tint"])
	ship.lights_on = L["lamps"]


# --- The panel and the keys -----------------------------------------------------------------------------------

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	ui.add_child(_label)


func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_0: cam_name = "director"
			KEY_1: cam_name = "hangar"
			KEY_2: cam_name = "elevator"
			KEY_3: cam_name = "deck_wide"
			KEY_4: cam_name = "island"
			KEY_5: cam_name = "liftoff"
			KEY_6: cam_name = "chase"
			KEY_9: cam_name = "orbit"
			KEY_R: _restart()
			KEY_T: _set_tod(TODS[(TODS.find(tod) + 1) % TODS.size()])
			KEY_ESCAPE: _back()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit.z = maxf(_orbit.z * 0.9, 40.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit.z = minf(_orbit.z * 1.1, 2500.0)
	elif e is InputEventMouseMotion and _drag and cam_name == "orbit":
		var mm := e as InputEventMouseMotion
		_orbit.x = fmod(_orbit.x - mm.relative.x * 0.3, 360.0)
		_orbit.y = clampf(_orbit.y + mm.relative.y * 0.2, 2.0, 85.0)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	LogBatch.out("CARRIER: back to the menu")
	DebugScenes.clear()
	DebugScenes.menu_page = true
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")
