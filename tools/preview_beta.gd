extends SceneTree
## Renders the BETA models and saves PNGs.
## Usage: godot --path . -s tools/preview_beta.gd -- shots/destroyer_preview
##   default: the Destroyer-class beside a TSF (MechModel) for scale, drawn with the swarm's own
##   shader (legs, corpse pose), from the front, the side, three-quarters, plus its corpse:
##   <out>_front.png, <out>_side.png, <out>_34.png, <out>_low.png, <out>_frill.png, <out>_rear.png, <out>_corpse.png
##   PREVIEW_ALL=1: every BETA side by side from a front-quarter view (<out>.png).
##   PREVIEW_PICK=<index>: just that one, framed close (0 destroyer .. 4 laser).
##   PREVIEW_SPEED=<m/s>: the stills' Destroyer galloping at that speed, caught PREVIEW_T s in.
##   PREVIEW_MOVIE=1: a line of five Destroyers charging at full gallop, then slowing to a trot,
##     a tracking camera; run with --write-movie <dir>/f.png (a PNG per frame) --fixed-fps 30.

var frames := 0
var out := "shots/destroyer_preview"
var views: Array = []
var cam: Camera3D
var tsf: Node3D
var dmm: MultiMesh
var views_pending_tsf := false
var movie := false
var still_speed := -1.0  # PREVIEW_SPEED: held at one point of its stride (re-aimed every frame)
var still_phase := 0.0
var mz := 0.0
var mspeed := 56.0
var moff := [0.0, 2.3, 4.6, 0.6, 2.9]


static func _rate(q: float) -> float:
	return TAU * q / lerpf(9.0, 46.0, clampf(q / 56.0, 0.0, 1.0))


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0].trim_suffix(".png")
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.48, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = float(OS.get_environment("PREVIEW_FOV")) if OS.get_environment("PREVIEW_FOV") != "" else 75.0
	var pick := OS.get_environment("PREVIEW_PICK")
	if OS.get_environment("PREVIEW_ALL") != "" or pick != "":
		_lineup(root, pick)
		return
	# The Destroyer through the swarm shader (terrain height taken out), alive and dead.
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	var mat := ShaderMaterial.new()
	mat.shader = sh
	# (Swarm.KINDS["destroyer"] and Swarm.SHADER_EXTRA: swarm.gd itself needs the game's
	# autoloads, so a -s tool can't load it. Keep these in step.)
	var params := {"scuttle_speed": 9.0, "leg_height": BetaMeshes.DESTROYER_LEG_Y, "stride_len": 1.3,
		"leg_wave": 0.55, "dead_curl": 1.0, "dead_pitch": 0.1, "dead_squash": 0.85, "bound": 1.0, "top_speed": 56.0}
	for p in params:
		mat.set_shader_parameter(p, params[p])
	dmm = MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	dmm.use_custom_data = true
	dmm.mesh = BetaMeshes.destroyer()
	dmm.instance_count = 1
	dmm.set_instance_transform(0, Transform3D())
	dmm.set_instance_custom_data(0, Color(0, 0, 0, 3.0))
	var spd := OS.get_environment("PREVIEW_SPEED")
	if spd != "":
		# Speed q in whole m/s, and an offset that puts it PREVIEW_T s into its stride now.
		var q := float(int(spd))
		var rate := TAU * q / lerpf(9.0, 46.0, clampf(q / 56.0, 0.0, 1.0))
		var t := float(OS.get_environment("PREVIEW_T")) if OS.get_environment("PREVIEW_T") != "" else 0.0
		still_speed = q
		still_phase = t * rate
	if OS.get_environment("PREVIEW_MOVIE") != "":
		dmm.instance_count = 5
		for i in 5:
			dmm.set_instance_custom_data(i, Color(0, 0, 56.0 * 8.0 + moff[i], 3.0))
		movie = true
		plane.size = Vector2(6000, 6000)
		for k in 400:  # rubble, so the ground's speed reads
			var rb := MeshInstance3D.new()
			rb.mesh = BoxMesh.new()
			rb.scale = Vector3(1, 0.5, 1) * randf_range(0.8, 2.5)
			rb.position = Vector3(randf_range(-160, 160), 0.2, randf_range(-1600, 100))
			rb.material_override = gm
			root.add_child(rb)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = dmm
	mmi.material_override = mat
	root.add_child(mmi)
	# -s scripts don't instantiate autoloads: a stand-in Game (MechModel looks up /root/Game),
	# registered before mech_model.gd is loaded.
	var stub := GDScript.new()
	stub.source_code = "extends Node
var origin := Vector3.ZERO
"
	stub.reload()
	var game: Node = stub.new()
	game.name = "Game"
	get_root().add_child(game)
	Engine.register_singleton("Game", game)
	tsf = load("res://scripts/mech_model.gd").new(Color(0.84, 0.83, 0.78), Color(0.17, 0.2, 0.28), true)
	root.add_child(tsf)
	if movie:
		tsf.position = Vector3(62, 0, -300)
		tsf.rotation.y = PI / 2.0
	var aabb := dmm.mesh.get_aabb()
	print("DESTROYER near %d tris, far %d tris, size %.1f w x %.1f h x %.1f l" % [_tris(dmm.mesh), _tris(BetaMeshes.destroyer_far()),
		aabb.size.x, aabb.size.y, aabb.size.z])
	views_pending_tsf = true
	# [name, tsf position, tsf yaw, camera, look at, corpse]
	views = [
		["front", Vector3(16, 0, -4), 0.0, Vector3(6, 9, -46), Vector3(6, 8, 0), false],
		["side", Vector3(0, 0, -26), PI / 2.0, Vector3(-50, 9, -8), Vector3(0, 8, -8), false],
		["34", Vector3(15, 0, -14), -0.5, Vector3(-28, 17, -36), Vector3(3, 6, -3), false],
		["low", Vector3(22, 0, -12), 0.0, Vector3(-14, 4, -58), Vector3(0, 5, -4), false],  # a walking TSF's eye line, front quarter
		["frill", Vector3(40, 0, 0), 0.0, Vector3(-11, 10, -36), Vector3(0, 8, -11), false],  # the shield close up
		["rear", Vector3(-22, 0, -8), PI, Vector3(26, 15, 40), Vector3(0, 6, 2), false],
		["hero", Vector3(60, 0, 60), -0.3, Vector3(-20, 2.5, -30), Vector3(0, 8, -4), false],  # low front quarter, as on the reference sheet
		["corpse", Vector3(15, 0, -10), -0.4, Vector3(-26, 17, -32), Vector3(3, 3, 0), true],
	]


func _lineup(root: Node3D, pick: String) -> void:
	var models := [BetaMeshes.destroyer(), BetaMeshes.grappler(), BetaMeshes.tank(), BetaMeshes.warrior(), BetaMeshes.laser()]
	if pick != "":
		models = [models[int(pick)]]
	var x := 0.0
	for m in models:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.position = Vector3(x, 0, 0)
		mi.rotation.y = PI * float(OS.get_environment("PREVIEW_YAW") if OS.get_environment("PREVIEW_YAW") != "" else "0.8")
		root.add_child(mi)
		x += 22.0 if x < 20.0 else 12.0
	if pick != "":
		var h: float = models[0].get_aabb().size.y
		cam.look_at_from_position(Vector3(0, h * 0.9, h * 2.2), Vector3(0, h * 0.45, 0))
	else:
		cam.look_at_from_position(Vector3(30, 16, 46), Vector3(30, 5, 0))


static func _tris(m: ArrayMesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## The charging line: 4 s at full gallop seen from the flank, tracking; then easing to a trot
## head-on as it closes on the camera.
func _movie(d: float) -> bool:
	var t := frames / 30.0
	if t > 7.0:
		quit()
		return false
	if t > 4.0:
		var ns := lerpf(56.0, 14.0, clampf((t - 4.0) / 1.5, 0.0, 1.0))
		if int(ns) != int(mspeed):
			# (as Swarm._d_gait: the offset shifts so each stride carries on at the new rate)
			for i in 5:
				moff[i] = fposmod(moff[i] + t * (_rate(float(int(mspeed))) - _rate(float(int(ns)))), TAU)
				dmm.set_instance_custom_data(i, Color(0, 0, float(int(ns)) * 8.0 + moff[i], 3.0))
		mspeed = ns
	mz -= mspeed * d
	for i in 5:
		dmm.set_instance_transform(i, Transform3D(Basis(), Vector3(-50.0 + i * 25.0, 0, mz + (i % 2) * 9.0)))
	if t < 4.0:
		cam.look_at_from_position(Vector3(-100, 7, mz - 22), Vector3(-45, 8, mz + 2))
	else:
		cam.look_at_from_position(Vector3(-30, 6, mz - 70), Vector3(-10, 8, mz))
	return false


func _set_view(v: Array) -> void:
	tsf.position = v[1]
	tsf.rotation.y = v[2]
	cam.look_at_from_position(v[3], v[4])
	if v[5]:
		dmm.set_instance_custom_data(0, Color(1.0, 0.8, 0.32, 3.0))  # Swarm.corpse_pose: lift 0.8, roll 0.22-0.4


func _process(d: float) -> bool:
	frames += 1
	if movie:
		return _movie(d)
	if still_speed > 0.0 and (views.is_empty() or not views[mini((frames - 1) / 6, views.size() - 1)][5]):
		var now := Time.get_ticks_usec() / 1000000.0  # ~ the shader's TIME
		dmm.set_instance_custom_data(0, Color(0, 0, still_speed * 8.0 + fposmod(still_phase - now * _rate(still_speed), TAU), 3.0))
	if views_pending_tsf and frames == 2:
		views_pending_tsf = false
		var box := AABB()
		var first := true
		for n in tsf.find_children("*", "VisualInstance3D", true, false):
			var b: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		print("TSF size %.1f w x %.1f h x %.1f l" % [box.size.x, box.size.y, box.size.z])
	if views.is_empty():
		if frames == 5:
			get_root().get_texture().get_image().save_png(out + ".png")
			quit()
		return false
	# Each view gets a few frames to settle, then is saved.
	var i := (frames - 1) / 6
	var f := (frames - 1) % 6
	if i >= views.size():
		quit()
		return false
	if f == 0:
		_set_view(views[i])
	elif f == 5:
		var path := "%s_%s.png" % [out, views[i][0]]
		get_root().get_texture().get_image().save_png(path)
		print("saved ", path)
	return false
