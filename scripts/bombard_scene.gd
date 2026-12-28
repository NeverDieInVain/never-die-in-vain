extends Node3D
## THE FLEET'S BOMBARDMENT (2026-10-18, the Developer: "add some battleships firing their main cannons at a beta filled
## shore"): three battleships (scripts/battleship.gd) off the HAMANOURA coast (the game's 'coast' zone: its terrain,
## its sea) shell the BETA massed on the centre beach (the game's real Swarm: Tank, Soldier, Grappler and
## Destroyer-class coming ashore, a Laser-class group dug in on the dunes, shooting shells down), while the TSF
## carrier (scripts/carrier_ship.gd) launches its flight behind them (scripts/carrier_launch.gd). The bombardment:
## scripts/bombardment.gd. SETTINGS > DEBUG SCENES > CINEMATIC, or
##   godot --path . res://scenes/carrier/bombardment.tscn -- [args]
## Off the record: nothing here touches a save (any user argument makes the game use its test saves); the game
## state it borrows (Game.swarm, .lasers, .gore, .boom, .bombing, .player, .world_root; the zone) is put back on exit.
##
## Args: --bship-cam=<name> (CAMS; director by default), --bship-tod=dusk|dawn|day|night, --bship-shots=<dir> (the
## stills, SHOTS, then quit), --bship-quit=<s>, --bship-bench (frame times per camera), --bship-carrier=off (no
## carrier), --bship-log (the salvos, landings and shoot-downs). Keys: 1-8 the cameras, 0 the director, R restart
## (the bombardment's clock; the dead stay dead), T time of day, Esc the menu.
## Movie: the windowed exe with --write-movie <file.avi> --fixed-fps 30 --quit-after <frames>.

const CAMS := ["director", "fleet_wide", "broadside", "barrels", "overhead", "shore", "lasers", "combined", "orbit"]
const CUT := [[0.0, "fleet_wide"], [4.6, "broadside"], [8.6, "overhead"], [12.4, "barrels"], [15.6, "shore"], [20.0, "combined"]]
const SHOTS := [[4.6, "fleet_wide", "fleet_wide"], [5.45, "broadside", "broadside_low"], [10.5, "overhead", "shells_overhead"],
	[13.5, "barrels", "along_the_barrels"], [17.2, "shore", "impacts_on_shore"], [18.2, "lasers", "lasers_shoot_down"],
	[24.0, "combined", "carrier_and_fleet"]]

## The layout (world, the coast zone): the centre beach and its dunes, the fleet ~3 km off, the carrier behind it.
const BEACH := Vector3(-1900.0, 0.0, -6380.0)
const FLEET_Z := -9300.0
## The battle line: tight, in echelon toward the shore (from seaward they stack up, line-of-battle fashion).
const FLEET_X := [-2300.0, -1900.0, -1500.0]
const FLEET_DZ := [-250.0, 0.0, 250.0]
const CARRIER_AT := Vector3(-3400.0, 0.0, -10400.0)

var cam: Camera3D
var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var tv: Node3D  # TerrainView
var ocean: CarrierOcean
var swarm: Swarm
var lasers: LaserNet
var fx  # DefenceFx
var ships: Array = []
var bomb: Bombardment
var carrier: CarrierShip
var launch: CarrierLaunch
var ear: Node3D  # cine_listener.gd: Game.player's stand-in
var cam_name := "director"
var tod := "dusk"
var _t := 0.0
var _quit := -1.0
var _shots := ""
var _shot_i := 0
var _bench := false
var _log := false
var _with_carrier := true
var _leaving := false
var _label: Label
var _orbit := Vector3(-30.0, 14.0, 2400.0)
var _drag := false
var _drift := Vector2.ZERO
var _bench_stats := {}
var _last_cam := ""
var _subject := {}
var _laser_at := Vector3.INF  # the last shoot-down (the lasers camera looks there)
var _downed_seen := 0
var _zone0 := ""
var _mission0 := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bship-cam="):
			cam_name = a.substr(12)
		elif a.begins_with("--bship-tod="):
			tod = a.substr(12)
		elif a.begins_with("--bship-shots="):
			_shots = a.substr(14)
		elif a.begins_with("--bship-quit="):
			_quit = float(a.substr(13))
		elif a.begins_with("--quit="):
			_quit = float(a.substr(7))  # (the game's own --quit: the QA sweep's debug-scene look, dbg_*, timed out at 240 s without it)
		elif a == "--bship-bench":
			_bench = true
		elif a == "--bship-log":
			_log = true
		elif a == "--bship-carrier=off":
			_with_carrier = false
	if DebugScenes.current != "":
		var pc = DebugScenes.preset(DebugScenes.current).get("bship", {})
		if pc is Dictionary:
			cam_name = String(pc.get("cam", cam_name))
			tod = String(pc.get("tod", tod))
			_with_carrier = bool(pc.get("carrier", _with_carrier))
	if _bench:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_world()
	_fleet()
	if _with_carrier:
		_carrier()
	_ui()
	_set_tod(tod)
	bomb.start()
	if launch != null:
		launch.start()
	if _log:  # (the ground under the layout: where the beach and the water are)
		for x in [BEACH.x - 600.0, BEACH.x, BEACH.x + 600.0]:
			var row := ""
			for z in range(int(FLEET_Z), int(BEACH.z) + 900, 300):
				row += " %d:%.0f/%.0f" % [z, Terrain.height(x, z), Terrain.water_depth(x, z)]
			LogBatch.out("BSHIP ground x %.0f (z:height/depth)%s" % [x, row])
	LogBatch.out("BOMBARDMENT: %d battleships, %d BETA, %d Laser-class, carrier %s, camera %s, %s" % [ships.size(), swarm.creatures.size(), swarm.lasers.size(), _with_carrier, cam_name, tod])


# --- The world: the coast zone, the swarm on its beach, the game's FX ---------------------------------------------

func _world() -> void:
	_zone0 = String(Terrain.zone) if "zone" in Terrain else ""
	_mission0 = Game.mission_id
	Terrain.set_zone("coast")
	Game.origin = Vector3.ZERO
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2.ZERO)
	# The BETA: the wave come ashore on the centre beach (still wading at its back), Destroyer-class at its head,
	# a Laser-class group dug in on the dunes behind (Swarm.formations_for reads DebugScenes' mission).
	DebugScenes._mission = {"formations": [
		{"wx": BEACH.x, "z": BEACH.z, "rx": 300.0, "rz": 90.0, "count": 520, "mix": {"tank": 0.55, "warrior": 0.38, "grappler": 0.07}, "drift": 3.0, "ashore": true},
		{"wx": BEACH.x + 650.0, "z": BEACH.z - 60.0, "rx": 220.0, "rz": 80.0, "count": 300, "mix": {"tank": 0.6, "warrior": 0.4}, "drift": 2.5, "ashore": true},
		{"wx": BEACH.x - 620.0, "z": BEACH.z - 40.0, "rx": 200.0, "rz": 70.0, "count": 240, "mix": {"tank": 0.5, "warrior": 0.45, "grappler": 0.05}, "drift": 2.5, "ashore": true},
		{"wx": BEACH.x - 120.0, "z": BEACH.z + 70.0, "rx": 220.0, "rz": 40.0, "count": 14, "mix": {"destroyer": 1.0}, "drift": 3.5, "ashore": true},
		{"wx": BEACH.x + 180.0, "z": BEACH.z + 330.0, "rx": 70.0, "rz": 50.0, "count": 0, "mix": {}, "lasers": 8, "laser_spread": 90.0, "drift": 0.0},
	]}
	Game.mission_id = "debug/bombardment"
	var w := NavalLook.build(self, 900.0)
	env = w[0]
	sky_mat = w[1]
	sun = w[2]
	var root := Node3D.new()
	root.name = "World"
	add_child(root)
	Game.world_root = root
	tv = preload("res://scripts/terrain_view.gd").new()
	add_child(tv)
	# The water: the naval sea (scripts/carrier_ocean.gd, linear and seamless close up on the water) over the zone's
	# coast (its shallows, surf and foam line from the heightmap) in place of the zone's own Sea (left for its
	# splashes: Sea.splash).
	if tv.get("sea") != null:
		(tv.sea as Node3D).visible = false
	ocean = CarrierOcean.new()
	add_child(ocean)
	ocean.set_param("ship_on", 0.0)
	ocean.set_param("terrain_on", 1.0)
	ocean.set_param("waves", 0.7)
	ear = preload("res://scripts/cine_listener.gd").new()
	root.add_child(ear)
	Game.player = ear
	Game.wing = []
	var gore := Gore.new()
	root.add_child(gore)
	Game.gore = gore
	var boom := ExplosionAudio.new()
	add_child(boom)
	Game.boom = boom
	var la := LaserAudio.new()
	add_child(la)
	Game.laser_audio = la
	Swarm.new_look = not BetaMeshes.old_look()
	swarm = Swarm.new()
	root.add_child(swarm)
	Game.swarm = swarm
	lasers = LaserNet.new()
	root.add_child(lasers)
	Game.lasers = lasers
	var bombing := Bombing.new()
	root.add_child(bombing)
	Game.bombing = bombing
	fx = preload("res://scripts/defence_fx.gd").new()
	fx.flash_fog_free = true  # (2026-10-25: the shells' fireballs burn through the dust the mass raises, as the carpet's do)
	root.add_child(fx)
	cam = Camera3D.new()
	cam.fov = 45.0
	cam.near = 0.5
	cam.far = 22000.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(BEACH.x - 2000, 600, FLEET_Z - 2000)


func _fleet() -> void:
	for i in FLEET_X.size():
		var s := Battleship.new(11 + i)
		add_child(s)
		s.global_position = Vector3(FLEET_X[i], 0.0, FLEET_Z + FLEET_DZ[i])
		s.rotation.y = deg_to_rad(90.0)  # (her bow to the west: the shore on her port side)
		# (the shells: fast (8 s to the beach, ~380 m/s across) yet still arcing ~250 m up, where the Laser-class on
		# the dunes can see them and burn some: a heavier screen gravity than the ship's own)
		s.g = 9.8 * 3.2
		ships.append(s)
	bomb = Bombardment.new()
	add_child(bomb)
	bomb.setup(ships, fx, {"gap": 8.0, "first": 4.2, "stagger": 1.1, "tof": 8.0})  # (fast shells, 2026-10-25: 8 s, steep: see _fleet)
	bomb.aim_points = [BEACH, BEACH + Vector3(560.0, 0, -40.0), BEACH + Vector3(-560.0, 0, -30.0), BEACH + Vector3(-100.0, 0, 70.0)]
	for s: Battleship in ships:  # (the scene opens with the guns already trained on the beach)
		s.lay(BEACH + Vector3(0, Terrain.height(BEACH.x, BEACH.z), 0), 8.0)
		s.snap_next = true
	bomb.shot_down.connect(func(p: Vector3): _laser_at = p)
	if _log:
		bomb.salvo.connect(func(s: Battleship, t: int): print("BSHIP t %.2f %s fires turret %s" % [_t, s.name, Battleship.TURRETS[t]]))
		bomb.shell_landed.connect(func(at: Vector3, wet: bool): print("BSHIP t %.2f shell lands %s at %s (%d BETA alive)" % [_t, "in the water" if wet else "ashore", at.round(), _alive()]))
		bomb.shot_down.connect(func(at: Vector3): print("BSHIP t %.2f a Laser-class burns a shell at %.0f m" % [_t, at.y]))


func _carrier() -> void:
	carrier = CarrierShip.new()
	add_child(carrier)
	carrier.global_position = CARRIER_AT
	carrier.rotation.y = deg_to_rad(90.0)
	var models: Array = []
	var loads: Array = ["ac57", "t87sword", "ac57sword", "t87", "ac57", "dualsword", "ac57", "t87sword", "ac57sword", "t87"]
	for i in 10:
		var liv := Livery.normalize(Livery.DEFAULT).duplicate(true)
		liv["rifle"] = WeaponMeshes.player_type()
		liv["pintle"] = loads[i]
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, i + 1)
		add_child(m)
		models.append(m)
	launch = CarrierLaunch.new()
	add_child(launch)
	# The trailer's brisk pace, the wing turning toward the shore (to port) as it forms.
	launch.setup(carrier, models, {"stagger": 1.2, "warn": 0.8, "rise": 6.0, "lower": 5.0, "hold": 0.6, "turn": 0.8, "walk": 11.0,
		"settle": 0.4, "spool": 1.4, "climb": 3.0, "board": 0.6, "heading": -90.0, "alt": 120.0, "clear": 9000.0})


func _alive() -> int:
	var n := 0
	for c: Dictionary in swarm.creatures:
		if Swarm.balive(c):
			n += 1
	return n


## The swarm steps on the physics tick, as in a mission (main.gd): its nodes are physics-interpolated between
## ticks (stepping it from _process moved them outside the tick: the engine's "MultiMesh interpolation is being
## triggered from outside physics process" on its dust).
func _physics_process(dt: float) -> void:
	swarm.update(dt, [])
	swarm.crowd_lod(cam.global_position, dt)
	lasers.now += dt


## The Laser-class have the departing flight (scripted, so the combined shot stays good: they miss): [time, what].
## "charge": a Laser-class's eye flares as it tracks the flight; "fire": it fires past one of them; the flight
## breaks for the deck and jinks (CarrierLaunch.evade) on the first beam.
const LASER_ON_FLIGHT := [[19.6, "charge", 0], [20.6, "fire", 0], [21.2, "charge", 1], [22.2, "fire", 1], [22.9, "charge", 2], [23.8, "fire", 2]]
var _lof_i := 0


func _lasers_on_flight() -> void:
	if launch == null or _lof_i >= LASER_ON_FLIGHT.size() or _t < float(LASER_ON_FLIGHT[_lof_i][0]):
		return
	var e: Array = LASER_ON_FLIGHT[_lof_i]
	_lof_i += 1
	var flying: Array = []
	for s: Dictionary in launch.tsf:
		if String(s["phase"]) == "depart":
			flying.append(s)
	var live: Array = swarm.lasers.filter(func(c): return Swarm.balive(c))
	if flying.is_empty() or live.is_empty():
		return
	var c: Dictionary = live[int(e[2]) * 3 % live.size()]
	if e[1] == "charge":
		swarm.laser_firing(c, 1.0, LaserNet.FIRE_AFTER)
		return
	var b: Dictionary = swarm.blobs[Swarm.bblob(c)]
	var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (b["pos"] as Vector3) + Swarm.boff(c)
	var eye := Vector3(w.x, Terrain.base_height(w.x, w.z) + LaserNet.EYE, w.z)
	var s: Dictionary = flying[int(e[2]) % flying.size()]
	var p: Vector3 = (s["gpos"] as Vector3) + (s["vel"] as Vector3) * 0.3
	# Just past it: over its back, or under it, a few metres off (the dodge is what saves it).
	p += Vector3(randf_range(-8.0, 8.0), [9.0, -7.0, 12.0][int(e[2]) % 3], randf_range(-8.0, 8.0))
	lasers.beam(eye, p, null, false)
	if not launch.evading():
		launch.evade(7.5, 18.0)
	if _log:
		LogBatch.out("BSHIP t %.2f a Laser-class fires on the flight (TSF %d at %.0f m)" % [_t, int(s["i"]) + 1, (s["gpos"] as Vector3).y])


func _process(dt: float) -> void:
	_t += dt
	_lasers_on_flight()
	_drift += Vector2(3.0, 1.0) * dt
	RenderingServer.global_shader_parameter_set("cloud_drift", Vector4(_drift.x, _drift.y, cam.global_position.x, cam.global_position.z))
	if _quit > 0.0 and _t >= _quit:
		_finish()
		return
	var cn := cam_name
	if cn == "director":
		for c: Array in CUT:
			if _t >= float(c[0]):
				cn = c[1]
	if _shots != "":
		cn = _shot_cam()
	if cn != _last_cam:
		_subject.clear()
		_last_cam = cn
	_place_cam(cn, dt)
	tv.follow(cam.global_position)
	ocean.follow(cam.global_position)
	ear.pos = cam.global_position
	ear.sim_pos = ear.pos
	ear.yaw = cam.global_rotation.y
	if _bench and _t > 1.0:
		var st: Array = _bench_stats.get(cn, [0, 0.0, 0.0, 0, 0])
		st[0] += 1
		st[1] += dt * 1000.0
		st[2] = maxf(st[2], dt * 1000.0)
		st[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		st[4] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_bench_stats[cn] = st
	if _label != null:
		_label.visible = _shots == "" and Engine.get_write_movie_path() == ""
		_label.text = "FLEET BOMBARDMENT  camera: %s%s   %s   t %.1f   salvos %d  landed %d  shot down %d  BETA %d\n0 director  1 fleet  2 broadside  3 barrels  4 overhead  5 shore  6 lasers  7 carrier  8 orbit   R restart  T time of day  Esc menu" % [
			cn, " (director)" if cam_name == "director" else "", tod.to_upper(), _t, bomb.shots, bomb.landed, bomb.downed, swarm.creatures.size() if _t < 1.0 else _alive()]


# --- The cameras ------------------------------------------------------------------------------------------------

func _place_cam(cn: String, _dt: float) -> void:
	var mid: Battleship = ships[1]
	match cn:
		"fleet_wide":
			# High off the fleet's quarter: the three of them firing in line, the burning shore beyond.
			# (low and seaward of the line, a long lens: the three of them stacked up broadside-on, firing, the burning
			# shore beyond them; a slow drift along the line)
			var k := _t * 1.5
			_look(Vector3(BEACH.x - 40.0 + k, 42.0, FLEET_Z - 1020.0), Vector3(BEACH.x - 200.0 + k, 40.0, BEACH.z), 32.0)
		"broadside":
			# Low on the water off her port bow (the side she fires from): the broadside goes off over the lens.
			var p := mid.global_position
			_look(p + Vector3(-125.0, 7.0, 105.0), p + Vector3(25.0, 16.0, 0.0), 64.0)
		"barrels":
			# Behind and over B turret, along its guns, out to the shore.
			var tn: Node3D = (mid.turrets[1] as Dictionary)["node"]
			var g: Node3D = (mid.turrets[1] as Dictionary)["guns"]
			_look(tn.global_transform * Vector3(7.0, 11.0, 15.0), g.global_transform * Vector3(0.0, 0.0, -320.0), 52.0)
		"overhead":
			# On the water between the fleet and the shore: the shells arc overhead toward the beach.
			_look(Vector3(BEACH.x + 120.0, 8.0, (FLEET_Z + BEACH.z) * 0.5), Vector3(BEACH.x - 60.0, 300.0, (FLEET_Z + BEACH.z) * 0.5 - 380.0), 78.0)
		"shore":
			# Off the beach, low over the surf: the mass coming ashore, the shells landing in it.
			_look(Vector3(BEACH.x - 260.0, 16.0, BEACH.z - 300.0), Vector3(BEACH.x + 60.0, 12.0, BEACH.z + 40.0), 56.0)
		"lasers":
			# Behind the Laser-class on the dunes, looking out to sea up their beams.
			var lp := BEACH + Vector3(180.0, 0.0, 330.0)
			var at := _laser_at if _laser_at != Vector3.INF else Vector3(BEACH.x, 300.0, BEACH.z - 1500.0)
			var eye := lp + Vector3(-70.0, 0.0, 130.0)
			eye.y = Terrain.height(eye.x, eye.z) + 14.0
			_look(eye, lerp(lp + Vector3(0, 40, 0), at, 0.5), 62.0)
		"combined":
			# From the carrier's starboard side, over her deck: the flight lifting off, the battleships firing beyond.
			if carrier == null:
				_place_cam("fleet_wide", _dt)
				return
			var xf := carrier.global_transform
			_look(xf * Vector3(48.0, 48.0, 70.0), xf * Vector3(-260.0, 22.0, 80.0), 58.0)
		"orbit":
			var yaw := deg_to_rad(_orbit.x)
			var pitch := deg_to_rad(_orbit.y)
			var c := Vector3(BEACH.x, 0.0, (FLEET_Z + BEACH.z) * 0.5)
			_look(c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * _orbit.z, c, 50.0)


func _look(eye: Vector3, at: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.global_position = eye
	if (at - eye).length() > 0.01:
		cam.look_at(at, Vector3.UP)


func _shot_cam() -> String:
	var i := mini(_shot_i, SHOTS.size() - 1)
	var s: Array = SHOTS[i]
	# (the lasers' still waits for a shoot-down at or after its time, and takes it as the beam burns)
	var due: bool = _t >= float(s[0]) and (s[1] != "lasers" or (_laser_at != Vector3.INF and bomb.downed > _downed_seen) or _t > float(s[0]) + 8.0)
	if s[1] == "lasers" and _t < float(s[0]):
		_downed_seen = bomb.downed
	if due and not _subject.has("shot%d" % i):
		_subject["shot%d" % i] = true
		_save_shot.call_deferred(String(s[2]))
	return s[1]


func _save_shot(fname: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	var path := _shots.path_join(fname + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	LogBatch.out("BOMBARDMENT SHOT %s (t %.1f)" % [path, _t])
	_shot_i += 1
	if _shot_i >= SHOTS.size():
		_finish()


func _finish() -> void:
	if _leaving:
		return
	_leaving = true
	if _bench:
		for k in _bench_stats:
			var st: Array = _bench_stats[k]
			var n := maxi(int(st[0]), 1)
			LogBatch.out("BOMBARDMENT BENCH %-10s frames %4d  avg %.2f ms (%.0f fps)  worst %.2f ms  draws %d  tris %d" % [k, n, st[1] / n, 1000.0 * n / maxf(st[1], 0.001), st[2], st[3] / n, st[4] / n])
	LogBatch.out("BOMBARDMENT: %d salvos, %d shells landed, %d shot down, %d of %d BETA alive" % [bomb.shots, bomb.landed, bomb.downed, _alive(), swarm.creatures.size()])
	get_tree().quit()


func _set_tod(t: String) -> void:
	tod = t if t in NavalLook.TODS else "dusk"
	var L := NavalLook.apply(tod, env, sky_mat, sun)
	env.fog_density *= 0.45  # (the shore is 3 km off: thinner haze than the carrier's close-ups)
	bomb.light_k = 0.3 if tod == "night" else 1.0  # (smoke and spray take the light: dark at night)
	Sea.splash_tint = L["spray"]
	# The BETA in this light (what Weather does in a mission): their sheen and back-light from the sun, and the
	# herds' dust (unshaded) taking the spray's light, not glowing beige at night.
	var sd: Vector3 = L["sun_dir"]
	RenderingServer.global_shader_parameter_set("beta_sun", Vector4(sd.x, sd.y, sd.z, sun.light_energy * sun.light_color.get_luminance()))
	for b: Dictionary in swarm.blobs:
		var dmi = b.get("dust_mi")
		if dmi != null and is_instance_valid(dmi):
			var dm := (dmi as GeometryInstance3D).material_override as ShaderMaterial
			var sp: Color = L["spray"]
			if dm != null:
				dm.set_shader_parameter("light", Vector3(sp.r, sp.g, sp.b))  # (Swarm's dust colour, lit: shaders/herd_dust.gdshader)
			break  # (one material, every herd's)
	var sky: Color = Color(L["skyc"].x, L["skyc"].y, L["skyc"].z)
	tv.set_look(L["sun_dir"], Color(L["tint"].x, L["tint"].y, L["tint"].z), 0.0, sky)
	ocean.set_param("sun_dir", L["sun_dir"])
	ocean.set_param("deep_col", L["deep"])
	ocean.set_param("crest_col", L["crest"])
	ocean.set_param("shallow_col", (L["crest"] as Vector3) * 1.5 + Vector3(0.02, 0.05, 0.04))
	ocean.set_param("sky_col", L["skyc"])
	ocean.set_param("light_tint", L["tint"])
	if carrier != null:
		carrier.lights_on = L["lamps"]


func _ui() -> void:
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
			KEY_1: cam_name = "fleet_wide"
			KEY_2: cam_name = "broadside"
			KEY_3: cam_name = "barrels"
			KEY_4: cam_name = "overhead"
			KEY_5: cam_name = "shore"
			KEY_6: cam_name = "lasers"
			KEY_7: cam_name = "combined"
			KEY_8: cam_name = "orbit"
			KEY_R:
				_t = 0.0
				bomb.start()
			KEY_T: _set_tod(NavalLook.TODS[(NavalLook.TODS.find(tod) + 1) % NavalLook.TODS.size()])
			KEY_ESCAPE: _back()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit.z = maxf(_orbit.z * 0.9, 150.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit.z = minf(_orbit.z * 1.1, 9000.0)
	elif e is InputEventMouseMotion and _drag and cam_name == "orbit":
		var mm := e as InputEventMouseMotion
		_orbit.x = fmod(_orbit.x - mm.relative.x * 0.3, 360.0)
		_orbit.y = clampf(_orbit.y + mm.relative.y * 0.2, 2.0, 85.0)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	DebugScenes.clear()
	DebugScenes.menu_page = true
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


## The game state borrowed for the scene, given back (Game is an autoload: it outlives the scene).
func _exit_tree() -> void:
	for k in ["swarm", "lasers", "gore", "boom", "bombing", "player", "world_root", "laser_audio"]:
		Game.set(k, null)
	Game.wing = []
	Game.mission_id = _mission0
	Sea.splash_tint = Color(1, 1, 1)
	DebugScenes._mission = {}
	if _zone0 != "" and _zone0 != "coast":
		Terrain.set_zone(_zone0)
