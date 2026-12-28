extends SceneTree
## The Destroyer-class's gait through the swarm shader, driven the way Swarm drives it (the charge's
## acceleration, Swarm._d_gait's INSTANCE_CUSTOM packing): stood still (its weight shifting), the
## launch off the mark into the bound (shots by speed), one stride of the full gallop, then the
## overshoot: bleeding speed off and swinging round (the skid, the bank), down to a crawl, a stop.
## Prints the time to top speed. Saves <dir>/<tag>_NN_<what>.png (side view tracking it; the
## overshoot from its front quarter).
## Usage: godot --path . --resolution 960x540 -s tools/preview_destroyer_gait.gd -- <dir> [tag] [shader]
##   tag: "after" (default: the game's acceleration and motion packing) or "before" (the old flat
##   5 m/s2 and no motion data: pass the old shader's file as [shader], e.g. from git show).
## A windowed run of ~25-35 s that quits itself.
## With the Blender model's VAT (BetaMeshes.destroyer_vat; tag "after"): the charge's wind-up
## (shots windup_a / _b) before the launch. Tag "proc": the procedural model and gallop
## (--destroyer-vat=off's look) with the game's motion packing.

var dir := "shots/dgait"
var tag := "after"
var dmm: MultiMesh
var cam: Camera3D
var t := 0.0
var v := 0.0
var yaw := 0.0
var pos := Vector3.ZERO
var seg := "idle"
var seg_t := 0.0
var shot_i := 0
var marks: Array = []  # speeds still to shoot on the launch
var stride_shots: Array = []
var brk_marks: Array = []
var top_t := -1.0
var c := {"ph": 3.0}  # (as a Swarm creature: _d_gait's state)
var gq := -2
var goff := 0.0
var mx := 0.0
var dac := 0.0
var dtr := 0.0
var pv := 0.0
var pyw := 0.0
var mt := -9.0
var front_cam := false
var gzv := -1.0
var wu_t0 := -1.0
const TOP := 56.0


static func _rate(q: float) -> float:  # (Swarm._stride_rate)
	return TAU * q / lerpf(9.0, 46.0, clampf(q / 56.0, 0.0, 1.0))


func _accel(s: float) -> float:  # (Swarm._d_accel; before: the flat 5 m/s2)
	return 5.0 if tag == "before" else lerpf(28.0, 10.0, clampf(s / TOP, 0.0, 1.0))


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		tag = args[1]
	DirAccess.make_dir_recursive_absolute(dir)
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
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
	plane.size = Vector2(4000, 4000)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.48, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.36, 0.34, 0.3)
	for k in 900:  # rubble, so the ground's speed reads
		var rb := MeshInstance3D.new()
		rb.mesh = BoxMesh.new()
		rb.scale = Vector3(1, 0.5, 1) * randf_range(0.8, 2.2)
		rb.position = Vector3(randf_range(-400, 120), 0.2, randf_range(-1500, 60))
		rb.material_override = rm
		root.add_child(rb)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	var src: String
	if args.size() > 2:
		src = FileAccess.get_file_as_string(args[2])
	else:
		src = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "const vec2 origin_xz = vec2(0.0);\nfloat terrain_height(vec2 p) { return 0.0; }")  # (flat ground)
	var sh := Shader.new()
	sh.code = src
	var mat := ShaderMaterial.new()
	mat.shader = sh
	# (Swarm.KINDS["destroyer"] and SHADER_EXTRA: keep in step)
	var params := {"scuttle_speed": 9.0, "leg_height": BetaMeshes.DESTROYER_LEG_Y, "stride_len": 1.3,
		"leg_wave": 0.55, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4,
		"mouth_at": Vector4(0, 3.7, -16.4, 3.2)}
	for p in params:
		mat.set_shader_parameter(p, params[p])
	var use_vat := tag == "after" and not BetaMeshes.destroyer_vat().is_empty()
	if use_vat:
		BetaMeshes.d_vat_material(mat)
	dmm = MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	dmm.use_custom_data = true
	dmm.mesh = BetaMeshes.destroyer() if use_vat else BetaMeshes.destroyer_proc()
	dmm.instance_count = 1
	dmm.set_instance_custom_data(0, Color(0, 0, -1.0, 3.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = dmm
	mmi.material_override = mat
	mmi.extra_cull_margin = 60.0
	root.add_child(mmi)
	marks = [3.0, 8.0, 14.0, 20.0, 28.0, 38.0, 48.0, 55.0]
	brk_marks = [50.0, 40.0, 28.0, 16.0]


## Swarm._d_gait, as the game does it (the "before" tag: speed and phase only).
func _gait(dt: float) -> void:
	var q := int(roundf(v))
	var nmx := mx
	if tag != "before" and dt > 0.0:
		var ra := clampf((v - pv) / dt, -24.0, 30.0)
		var rt := clampf(angle_difference(pyw, yaw) / dt, -0.55, 0.55)
		dac = lerpf(dac, ra, minf(1.0, dt * 6.0))
		dtr = lerpf(dtr, rt, minf(1.0, dt * 5.0))
		pv = v
		pyw = yaw
		var ai := clampi(roundi(dac / 0.5) + 48, 0, 127)
		var ti := clampi(roundi(rad_to_deg(dtr)) + 32, 0, 63)
		var old := int(-mx - 1.0 + 0.5) if mx < -0.5 else 48 + 128 * 32
		var oa := old % 128
		var ot := (old / 128) % 64
		if absi(ai - oa) >= 2 or absi(ti - ot) >= 2 or ((ai != oa or ti != ot) and (t - mt > 0.3 or q != gq)):
			nmx = -1.0 - float(ai + 128 * ti)
	if q == gq and nmx == mx:
		return
	if nmx != mx:
		mx = nmx
		mt = t
	if q != gq:
		var now := fmod(Time.get_ticks_usec() / 1000000.0, 3600.0)
		if gq > 0:
			goff += now * _rate(float(gq))
		if q > 0:
			goff -= now * _rate(float(q))
		goff = fposmod(goff, TAU)
		gq = q
	gzv = float(q) * 8.0 + goff if q > 0 else -1.0


func _shot(what: String) -> void:
	var path := "%s/%s_%02d_%s.png" % [dir, tag, shot_i, what]
	shot_i += 1
	get_root().get_texture().get_image().save_png(path)
	print("saved ", path)


func _process(d: float) -> bool:
	d = minf(d, 0.05)
	t += d
	seg_t += d
	var turn := 0.0
	match seg:
		"idle":
			if seg_t > 0.6 and shot_i == 0:
				_shot("idle_a")
			if seg_t > 1.9 and shot_i == 1:
				_shot("idle_b")
			if seg_t > 2.5:
				seg = "windup" if tag == "after" else "launch"
				seg_t = 0.0
				wu_t0 = t
		"windup":
			if seg_t > 0.3 and not c.has("wu1"):
				c["wu1"] = true
				_shot("windup_a")
			if seg_t > 0.62 and not c.has("wu2"):
				c["wu2"] = true
				_shot("windup_b")
			if seg_t >= 0.8:
				seg = "launch"
				seg_t = 0.0
		"launch":
			v = minf(v + _accel(v) * d, TOP)
			if not marks.is_empty() and v >= marks[0]:
				_shot("launch_v%02d" % int(marks[0]))
				marks.pop_front()
			if v >= TOP - 0.01 and top_t < 0.0:
				top_t = seg_t
				print("DGAIT %s: 0 -> %.0f m/s in %.2f s" % [tag, TOP, top_t])
			if top_t >= 0.0 and seg_t > top_t + 1.2:
				seg = "gallop"
				seg_t = 0.0
				var per := TAU / _rate(TOP)
				for k in 6:
					stride_shots.append(per * k / 6.0)
		"gallop":
			if not stride_shots.is_empty() and seg_t >= stride_shots[0]:
				_shot("gallop_%d" % (6 - stride_shots.size()))
				stride_shots.pop_front()
			if stride_shots.is_empty():
				seg = "overshoot"
				seg_t = 0.0
				front_cam = true
		"overshoot":
			# Past its prey: bleeding speed off, swinging round (Swarm._charge: turn lerps with speed)
			v = maxf(v - 5.0 * d, 9.0)
			var k := clampf((v - 9.0) / (TOP - 9.0), 0.0, 1.0)
			turn = deg_to_rad(lerpf(24.0, 4.0, k))
			if not brk_marks.is_empty() and v <= brk_marks[0]:
				_shot("skid_v%02d" % int(brk_marks[0]))
				brk_marks.pop_front()
			if v <= 9.0:
				seg = "crawl"
				seg_t = 0.0
		"crawl":
			turn = deg_to_rad(24.0)
			if seg_t > 0.8 and shot_i < 100 and not c.has("cr1"):
				c["cr1"] = true
				_shot("crawl_turn")
			if seg_t > 1.6:
				seg = "stop"
				seg_t = 0.0
		"stop":
			v = maxf(v - 5.0 * d, 0.0)
			if v < 4.0 and not c.has("st1"):
				c["st1"] = true
				_shot("stopping_v4")
			if v <= 0.0 and not c.has("st0"):
				c["st0"] = true
				c["st0_t"] = seg_t
			if c.has("st0") and seg_t > float(c["st0_t"]) + 1.2:
				_shot("stopped")
				quit()
				return false
	yaw += turn * d
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	pos += fwd * v * d
	_gait(d)
	RenderingServer.global_shader_parameter_set("beta_t", t)
	# (the wind-up: z = -2 - beta_t at its start, as Swarm._d_wind)
	dmm.set_instance_custom_data(0, Color(mx, 0.0, -2.0 - wu_t0 if seg == "windup" else gzv, 3.0))
	dmm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw), pos))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	if front_cam:
		cam.look_at_from_position(pos + fwd * 36.0 - right * 26.0 + Vector3(0, 9, 0), pos + Vector3(0, 7, 0))
	else:
		cam.look_at_from_position(pos - right * 40.0 + Vector3(0, 7, 0), pos + Vector3(0, 7.5, 0))
	if t > 58.0:
		quit()
	return false
