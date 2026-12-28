extends Node
## Shots of the line's infantry (scripts/infantry.gd, shaders/soldier.gdshader) on plain ground, for
## the v2 figure's review and old / new sheets: close-ups (front, side, back, three-quarter), each
## kit, every pose one by one, the three LODs side by side, a file out to 640 m (the LODs as the game
## picks them). Each subject stands at its own spot on the main road (flat); one shot a few frames.
## Usage (windowed; --soldier=v1 for the old figure):
##   godot --path . --resolution 960x720 --position 1900,600 tools/infantry_sheet.tscn -- <out dir> [--soldier=v1]
##   <out>/<shot>.png; quits itself. PREVIEW_ONLY=<prefix>: just those. `tris` (headless): the triangle counts.

const Infantry := preload("res://scripts/infantry.gd")
const P := Infantry

var out := "shots/infantry"
var cam: Camera3D
var inf: Infantry
var shots: Array = []  # [name, site, eye (rel), look (rel), fov, lod]
var sites: Array = []  # [origin (world, on the ground), first soldier, count]
var si := -1
var wait := 0
var _site_of := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	if args.has("tris"):
		inf = Infantry.new()
		inf.add(0, Vector3.ZERO, 0.0, 0, 0.5)
		var root := Node3D.new()
		add_child(root)
		inf.commit(root)
		print("INFSHEET tris near %d / mid %d / far %d (all kits); a rifleman near %d; v1=%s; vertices near %d / mid %d / far %d" % [Infantry.mesh_tris[0], Infantry.mesh_tris[1],
			Infantry.mesh_tris[2], Infantry.mesh_tris[3], Infantry.v1, Infantry._mesh.surface_get_arrays(0)[0].size(), Infantry._mid_mesh.surface_get_arrays(0)[0].size(), Infantry._far_mesh.surface_get_arrays(0)[0].size()])
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(out)
	var top := Node3D.new()
	add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.1
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_color = Color(0.56, 0.58, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	top.add_child(env)
	cam = Camera3D.new()
	cam.far = 4000.0
	top.add_child(cam)
	cam.current = true
	inf = Infantry.new()
	_build()
	inf.commit(top)
	for c in top.get_children():
		if c.get_class() == "Node" and c.get_script() != null:
			c.queue_free()  # (the LOD ticker: the shots pick the LOD themselves)
	# the ground: a plain sand-grey plane under each site
	for s in sites:
		var g := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(60, 1400) if s[3] else Vector2(280, 280)
		g.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.48, 0.42)
		mat.roughness = 1.0
		g.material_override = mat
		g.position = s[0] + Vector3(0, -0.01, -680.0 if s[3] else 0.0)
		top.add_child(g)
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return String(s[0]).begins_with(only))
	print("INFSHEET %d soldiers, %d shots, v1=%s, tris near %d (a rifleman %d) / mid %d / far %d" % [inf.count, shots.size(), Infantry.v1,
		Infantry.mesh_tris[0], Infantry.mesh_tris[3], Infantry.mesh_tris[1], Infantry.mesh_tris[2]])


func _road(z: float) -> Vector3:
	var x: float = Terrain.road_a1 * sin(z / Terrain.road_p1) + Terrain.road_a2 * sin(z / Terrain.road_p2 + Terrain.road_ph) + Terrain.road_x0
	return Vector3(x, Terrain.height(x, z), z)


## A site: soldiers [dx, dz, yaw (deg, 0 = facing -z: away from a camera at +z... see shots), pose, kit, phase, run].
func _site(name: String, list: Array, apart := false) -> int:
	var k := sites.size()
	var o := _road(float(k) * 300.0 - 1200.0 + (8000.0 if apart else 0.0))
	var first := inf.count
	for e in list:
		var p := o + Vector3(float(e[0]), 0, float(e[1]))
		inf.add(k, p, deg_to_rad(float(e[2])), int(e[3]), float(e[5]), float(e[6]) if e.size() > 6 else 0.0, 0.0, int(e[4]))
	sites.append([o, first, inf.count - first, apart])
	_site_of[name] = k
	return k


func _shot(name: String, site: int, eye: Vector3, look: Vector3, fov := 30.0, lod := "near") -> void:
	shots.append([name, site, eye, look, fov, lod])


func _build() -> void:
	# The camera looks from +z towards -z unless said: a soldier facing the camera has yaw 180.
	var F := 180.0
	# 1 close-ups: front, side (his right), back, three-quarter: a rifleman at the low ready, one aiming
	var ph_ready := 0.13  # (the idle's rifle held / slung is by phase: these were picked by eye)
	var k := _site("close", [[-1.5, 0, F, P.POSE_IDLE, P.KIT_RIFLE, ph_ready], [-0.5, 0, F - 90.0, P.POSE_IDLE, P.KIT_RIFLE, ph_ready],
		[0.5, 0, 0.0, P.POSE_IDLE, P.KIT_RIFLE, ph_ready], [1.5, 0, F - 40.0, P.POSE_AIM, P.KIT_RIFLE, 0.3]])
	_shot("close_row", k, Vector3(0, 1.3, 6.0), Vector3(0, 0.95, 0), 34.0)
	_shot("close_front", k, Vector3(-1.5, 1.45, 2.6), Vector3(-1.5, 1.0, 0), 40.0)
	_shot("close_side", k, Vector3(-0.5, 1.45, 2.6), Vector3(-0.5, 1.0, 0), 40.0)
	_shot("close_back", k, Vector3(0.5, 1.45, 2.6), Vector3(0.5, 1.0, 0), 40.0)
	_shot("close_aim", k, Vector3(1.0, 1.5, 2.4), Vector3(1.4, 1.2, 0), 40.0)
	_shot("close_head", k, Vector3(-1.48, 1.62, 0.9), Vector3(-1.5, 1.56, 0), 30.0)
	# 2 the kits: rifleman, radioman, officer, gun crew; front then back
	k = _site("kits", [[-2.4, 0, F, P.POSE_IDLE, 0, ph_ready], [-0.8, 0, F, P.POSE_IDLE, 1, ph_ready], [0.8, 0, F, P.POSE_IDLE, 2, 0.41],
		[2.4, 0, F, P.POSE_IDLE, 3, 0.2]])
	_shot("kits_front", k, Vector3(0, 1.6, 7.5), Vector3(0, 1.05, 0), 36.0)
	var k2 := _site("kits_b", [[-2.4, 0, 30.0, P.POSE_IDLE, 0, ph_ready], [-0.8, 0, 30.0, P.POSE_IDLE, 1, ph_ready], [0.8, 0, 30.0, P.POSE_IDLE, 2, 0.41],
		[2.4, 0, 30.0, P.POSE_IDLE, 3, 0.2]])
	_shot("kits_back", k2, Vector3(0, 1.6, 7.5), Vector3(0, 1.05, 0), 36.0)
	# 3 every pose, one at a time, three-quarter front
	var poses := [["idle_ready", P.POSE_IDLE, 0, ph_ready], ["idle_slung", P.POSE_IDLE, 0, 0.62], ["lean", P.POSE_LEAN, 0, 0.5],
		["aim", P.POSE_AIM, 0, 0.3], ["fire", P.POSE_FIRE, 0, 0.3], ["kneel_aim", P.POSE_KNEEL_AIM, 0, 0.4], ["kneel_fire", P.POSE_KNEEL_FIRE, 0, 0.4],
		["load", P.POSE_LOAD, 3, 0.5], ["point", P.POSE_POINT, 2, 0.5], ["walk", P.POSE_WALK, 0, 0.1, 1.5], ["run", P.POSE_RUN, 0, 0.1, 1.5],
		["salute", P.POSE_SALUTE, 0, 0.5], ["panic_wild", P.POSE_PANIC, 0, 0.21], ["panic_cower", P.POSE_PANIC, 0, 0.77], ["dead_a", P.POSE_DEAD, 0, 0.3],
		["dead_b", P.POSE_DEAD, 1, 0.8]]
	for e in poses:
		var run: float = e[4] if e.size() > 4 else 0.0
		var yaw := F - 35.0 if run == 0.0 else 90.0
		k = _site("pose_" + e[0], [[0, 0, yaw, e[1], e[2], e[3], run]])
		var dead: bool = e[1] == P.POSE_DEAD
		if run > 0.0:  # (a runner's whole beat: back and forth along his 1.5 m, across the view)
			_shot("pose_" + e[0], k, Vector3(-0.75, 1.4, 6.0), Vector3(-0.75, 0.9, 0), 40.0)
		else:
			_shot("pose_" + e[0], k, Vector3(0.2, 2.6 if dead else 1.4, 3.6), Vector3(0, 0.3 if dead else 0.9, 0), 40.0)
	# 4 the LODs side by side, close: near, mid, far (the same soldier three times, each its own group)
	for lod in ["near", "mid", "far"]:
		k = _site("lod_" + lod, [[0, 0, F - 30.0, P.POSE_IDLE, 0, ph_ready], [1.0, 0, F - 30.0, P.POSE_FIRE, 0, 0.3]])
		_shot("lod_" + lod, k, Vector3(0.5, 1.4, 4.2), Vector3(0.5, 0.9, 0), 40.0, lod)
	# 5 a file of soldiers out to 640 m from a TSF's cockpit height: the LODs as the game picks them
	var file := []
	var d := 8.0
	var i := 0
	while d < 640.0:
		file.append([1.5 if i % 2 == 0 else -1.5, -d, F, P.POSE_FIRE if i % 3 == 0 else P.POSE_IDLE, 0, fmod(i * 0.37, 1.0)])
		d *= 1.18
		i += 1
	k = _site("file", file, true)  # (far from the rest: the LOD choice sees only it)
	_shot("lod_file", k, Vector3(-6.0, 16.0, 14.0), Vector3(0, 0, -160.0), 62.0, "auto")
	# 6 a squad at mid range (40 m: still the near figure) and at 120 m (the mid)
	var squad := []
	for j in 12:
		squad.append([float(j % 6) * 2.2 - 5.5, -float(j / 6) * 2.0, F + 30.0 * sin(j * 2.1), [P.POSE_FIRE, P.POSE_AIM, P.POSE_KNEEL_FIRE, P.POSE_IDLE][j % 4],
			1 if j == 7 else 0, fmod(j * 0.29, 1.0)])
	k = _site("squad", squad)
	_shot("squad_40m", k, Vector3(10.0, 8.0, 38.0), Vector3(0, 0.8, -1.0), 22.0, "near")
	_shot("squad_120m_mid", k, Vector3(30.0, 22.0, 114.0), Vector3(0, 0.8, -1.0), 8.0, "mid")


func _show(site: int, lod: String) -> void:
	for g in inf._lods.size():
		var lg: Dictionary = inf._lods[g]
		var on := g == site
		(lg["far"] as Node3D).visible = on and lod == "far"
		for lc in lg["cells"]:
			(lc["near"] as Node3D).visible = on and lod == "near"
			(lc["mid"] as Node3D).visible = on and lod == "mid"


func _process(_dt: float) -> void:
	if shots.is_empty() and si < 0:
		if inf != null and Engine.get_process_frames() > 5:
			get_tree().quit()
		return
	if wait > 0:
		wait -= 1
		if wait == 0:
			var s: Array = shots[si]
			var img := get_viewport().get_texture().get_image()
			img.save_png(out.path_join(String(s[0]) + ".png"))
			print("INFSHEET shot %s" % s[0])
		elif String(shots[si][5]) == "auto":
			inf._lod_tick(cam.global_position, null, 1.0)
		return
	si += 1
	if si >= shots.size():
		print("INFSHEET done")
		get_tree().quit()
		return
	var s: Array = shots[si]
	var o: Vector3 = sites[s[1]][0]
	cam.global_position = o + s[2]
	cam.look_at(o + s[3])
	cam.fov = s[4]
	if s[5] == "auto":
		_show(s[1], "none")
		inf._lods[s[1]]["at"] = -1
		for lc in inf._lods[s[1]]["cells"]:
			lc["at"] = -2
		inf._lod_tick(cam.global_position, null, 1.0)
	else:
		_show(s[1], s[5])
	wait = 8
