extends Node3D
## THE OTHER FLIGHTS, FAR OFF (the Developer 2026-11-03: "make it feel like a war with other flights fighting in
## the distance etc"). Part of the background front (scripts/front_life.gd, which owns it: the sortie's
## "front_life": {"flights": {...}}). Purely cosmetic and cheap: no nodes per machine, no gameplay, no network.
##   * wings of 3-4 TSFs 2-8 km out, low and fast round their own sectors (an oval in each "areas" entry, long
##     along its "dir"), jinking, hopping, now and then setting down to fight on their legs and lifting off again;
##   * firing bursts of 36 mm down at the ground ahead of them (where the BETA would be), the odd 120 mm, the
##     rounds landing as small bursts and the occasional bigger blast (heard as a "distant" boom);
##   * every so often ("loss_every") one pops up too high and a Laser-class beam from the plain ("lasers")
##     finds it: the machine flares, trails fire and smoke, tumbles down and blows up; the beam's roar arrives
##     with the distance (LaserAudio). A replacement joins the flight a while later from behind;
##   * other beaches along the coast ("beaches"): naval shells bursting inland, tracers off the strand and
##     a smoke column standing over each.
## Drawing: the game's own far silhouette of the TSF (MechModel's one-mesh LOD, the Type-89 by default) as two
## MultiMeshes (in the glide / standing), their few transforms written as one buffer a frame; a pixel-floored
## jump-unit glow per machine (one MultiMesh); the beams one small MultiMesh. The fire, smoke and blasts go into
## the front's DefenceFx ring buffers (GPU-animated, born now or later). ~16 machines: a few us a frame.
## Every machine runs its own from the roll's seed (cosmetic: the moments needn't match).
## Keys (all optional but "areas"):
##   "areas": [{"c": [x, z], "r": m, "dir": [x, z]}...]   a flight's sector each (an oval r long, 0.45 r wide)
##   "n": flights (default one per area; more share areas, out of phase)    "size": [min, max] TSFs a flight [3, 4]
##   "lasers": [[x, z]...] where beams come from          "loss_every": [s_min, s_max] between losses [35, 70]
##   "beaches": [[x, z]...] other beaches' fighting        "agl": [min, max] cruise height m [25, 70]
##   "speed": m/s cruise [150]                              "scale": x the machines' size [1.0]
## (No class_name: preloaded by FrontLife.)

const DefenceFx := preload("res://scripts/defence_fx.gd")
const VIEW_R := 14000.0
const SPACING := 70.0  # m between the flight's machines

var fx  # the front's DefenceFx (shared)
var life  # FrontLife
var m
var spec: Dictionary
var _rng := RandomNumberGenerator.new()
var _fwd := Vector3(0, 0, -1)
var _t := 0.0
var _rate := 1.0
var _log := false
## --flightcam[=m] (captures, with --chase): the camera that far (900 m) off one of the flights, on the next victim
## once one's climbing (the first loss due 6 s in).
var _cam_on := false
var _cam_d := 900.0

var _flights: Array = []  # [area dict (c Vector3, a, b, ax, sd), theta, speed now, phase, phase t, land spot]
var _mechs: Array = []  # see _new_mech
var _lasers: Array[Vector3] = []
var _beaches: Array = []  # [pos, next shell t, next mg t, next smoke t]
var _loss_t := 40.0
var _loss_rng := Vector2(35.0, 70.0)
var _agl := Vector2(25.0, 70.0)
var _speed := 150.0
var _scale := 1.0
var _ground_i := 0
var _frame := 0
const FAR_STEP := 3000.0
var _boom_t := 0.0

# drawing
var _mm_air: MultiMesh
var _mm_gnd: MultiMesh
var _mm_glow: MultiMesh
var _mm_beam: MultiMesh
var _mats: Array[ShaderMaterial] = []
var _buf_air := PackedFloat32Array()
var _buf_gnd := PackedFloat32Array()
var _buf_glow := PackedFloat32Array()
var _beams: Array = []  # [instance, mech or null, site, birth]
var _bi := 0
var _drawn := false
var _cap := 0

# stats (--prof / --frontlog)
var _losses := 0
var _bursts := 0
var _pf_us := 0
var _pf_n := 0
var _pf_worst := 0
var _stat_t := 10.0

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A jump unit's flame seen from far off: a billboard at least px_floor pixels across (of a ref_h-high view, as
// DefenceFx's tracers), so a machine 6 km out still reads as a moving spark. custom.x size (m), custom.y brightness
// (0: hidden); colour the tint.
uniform float px_floor = 2.2;
uniform float ref_h = 480.0;
uniform sampler2D dot_tex : source_color, filter_linear;
varying float va;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	va = INSTANCE_CUSTOM.y;
	if (va <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c, 1.0));
		vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c + INV_VIEW_MATRIX[1].xyz, 1.0));
		float px_per_m = length(c1.xy / max(c1.w, 0.01) - c0.xy / max(c0.w, 0.01)) * ref_h * 0.5;
		float sz = max(INSTANCE_CUSTOM.x, px_floor / max(px_per_m, 0.001));
		float d = length(c - INV_VIEW_MATRIX[3].xyz);
		va *= clamp(1.25 - d / 12000.0, 0.35, 1.0) * clamp(INSTANCE_CUSTOM.x / sz + 0.45, 0.45, 1.0);
		vec3 p = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * sz;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	}
}
void fragment() {
	ALBEDO = COLOR.rgb * 2.2;
	ALPHA = texture(dot_tex, UV).a * va;
	if (ALPHA < 0.002) { discard; }
}
"""

const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A Laser-class beam from far off: origin the Laser-class's eye, basis x the whole beam (to the target);
// custom = (birth, life, lance-out time, width m). It lances out, holds, then thins and fades; never thinner
// than px_floor pixels (a 2 m beam 6 km off is still a hard red line).
uniform float t_now;
uniform float px_floor = 1.6;
uniform float ref_h = 480.0;
varying float va;
varying float vx;
void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	va = 0.0;
	vx = 0.0;
	if (age < 0.0 || age > INSTANCE_CUSTOM.y) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 o = MODEL_MATRIX[3].xyz;
		vec3 v = MODEL_MATRIX[0].xyz;
		float reach = clamp(age / max(INSTANCE_CUSTOM.z, 0.001), 0.0, 1.0);
		vec3 p = o + v * UV.x * reach;
		vec3 dir = normalize(v);
		vec3 to_p = p - INV_VIEW_MATRIX[3].xyz;
		float d = max(length(to_p), 0.01);
		vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
		vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p + INV_VIEW_MATRIX[1].xyz, 1.0));
		float px_per_m = length(c1.xy / max(c1.w, 0.01) - c0.xy / max(c0.w, 0.01)) * ref_h * 0.5;
		float fade = clamp((INSTANCE_CUSTOM.y - age) / 0.5, 0.0, 1.0);
		float wm = INSTANCE_CUSTOM.w * mix(0.15, 1.0, fade);
		float w = max(wm, px_floor / max(px_per_m, 0.001));
		vec3 sd = cross(dir, to_p);
		vec3 side = length(sd) > 1e-4 * d ? normalize(sd) : normalize(cross(INV_VIEW_MATRIX[1].xyz, to_p));
		p += side * (UV.y - 0.5) * w;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		va = COLOR.a * fade * clamp(wm / w + 0.4, 0.4, 1.0);
		vx = UV.y * 2.0 - 1.0;
	}
}
void fragment() {
	ALBEDO = COLOR.rgb * va * 2.5 * (1.0 - vx * vx);
}
"""


func setup(p_life, p_spec: Dictionary) -> void:
	life = p_life
	m = life.m
	fx = life.fx
	spec = p_spec
	_fwd = life._fwd
	_log = life._log
	_rng.seed = int(life.spec.get("seed", 0)) * 104729 + 911
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--flightcam"):
			_cam_on = true
			_cam_d = float(arg.substr(12)) if arg.length() > 12 else 900.0
	if _cam_on:
		process_priority = 1101
	var lr = spec.get("loss_every", [35, 70])
	_loss_rng = Vector2(float(lr[0]), float(lr[1]))
	_loss_t = _rng.randf_range(_loss_rng.x * 0.4, _loss_rng.x)
	if _cam_on:
		_loss_t = 6.0
	var ag = spec.get("agl", [25, 70])
	_agl = Vector2(float(ag[0]), float(ag[1]))
	_speed = float(spec.get("speed", 150.0))
	_scale = float(spec.get("scale", 1.0))
	for q in spec.get("lasers", []):
		_lasers.append(Vector3(float(q[0]), 0, float(q[1])))
	for q in spec.get("beaches", []):
		_beaches.append([Vector3(float(q[0]), 0, float(q[1])), _rng.randf_range(0.5, 5.0), _rng.randf_range(0.5, 3.0), 0.0])
	var areas: Array = spec.get("areas", [])
	if areas.is_empty():
		return
	var nf := int(spec.get("n", areas.size()))
	var sz = spec.get("size", [3, 4])
	for i in nf:
		var ar: Dictionary = areas[i % areas.size()]
		var c := Vector3(float(ar["c"][0]), 0, float(ar["c"][1]))
		var r := float(ar.get("r", 2000.0))
		var dv = ar.get("dir", [1, 0])
		var ax := Vector3(float(dv[0]), 0, float(dv[1])).normalized()
		var area := {"c": c, "a": r, "b": r * 0.45, "ax": ax, "sd": Vector3(-ax.z, 0, ax.x)}
		var th := _rng.randf_range(0.0, TAU) + PI * float(i / areas.size())
		var f := [area, th, _speed, "cruise", _rng.randf_range(15.0, 40.0), Vector3.ZERO, 1.0 if _rng.randf() < 0.5 else -1.0]
		_flights.append(f)
		var n := _rng.randi_range(int(sz[0]), int(sz[1]))
		var lead := _path_pos(f, th)
		for k in n:
			var mc := _new_mech(_flights.size() - 1, k)
			mc["pos"] = lead + _slot_off(f, k, th) + Vector3(0, _agl.x, 0)
			mc["vel"] = _path_dir(f, th) * _speed
			_mechs.append(mc)
	_cap = _mechs.size()
	_build_draw()
	if _log:
		LogBatch.out("FRONT flights: %d flights, %d TSFs, %d Laser-class sites, %d other beaches" % [_flights.size(), _mechs.size(), _lasers.size(), _beaches.size()])


func _new_mech(fi: int, slot: int) -> Dictionary:
	return {"f": fi, "slot": slot, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "gy": 0.0, "state": "fly", "st": 0.0,
		"fire": _rng.randf_range(1.0, 5.0), "hop": _rng.randf_range(6.0, 20.0), "hop_k": 0.0, "ph": _rng.randf_range(0.0, TAU),
		"spin": Vector3.ZERO, "rot": Basis(), "smoke": 0.0, "acc": 0.0, "agl": _rng.randf_range(_agl.x, _agl.y)}


## The flight's sector: an oval, flown at a steady speed (theta advanced by speed over the path's local length).
func _path_pos(f: Array, th: float) -> Vector3:
	var a: Dictionary = f[0]
	return a["c"] + a["ax"] * float(a["a"]) * cos(th) + a["sd"] * float(a["b"]) * sin(th) * float(f[6])


func _path_dir(f: Array, th: float) -> Vector3:
	var a: Dictionary = f[0]
	var d: Vector3 = -a["ax"] * float(a["a"]) * sin(th) + a["sd"] * float(a["b"]) * cos(th) * float(f[6])
	return d.normalized()


func _slot_off(f: Array, k: int, th: float) -> Vector3:
	if k == 0:
		return Vector3.ZERO
	var d := _path_dir(f, th)
	var s := Vector3(-d.z, 0, d.x)
	var side := -1.0 if k % 2 == 1 else 1.0
	return -d * SPACING * float((k + 1) / 2) * 0.8 + s * side * SPACING * float((k + 1) / 2)


# --- drawing ------------------------------------------------------------------------------------------------

func _build_draw() -> void:
	_mm_air = _pool(null, null, _cap, false)
	_mm_gnd = _pool(null, null, _cap, false)
	var gm := _shader(GLOW_SHADER)
	gm.set_shader_parameter("dot_tex", BetaMeshes.soft_dot())
	_mm_glow = _pool(DefenceFx.disc_mesh(), gm, _cap, true)
	var strip := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mm_beam = _pool(strip, _shader(BEAM_SHADER), 12, true)
	for i in 12:
		_mm_beam.set_instance_custom_data(i, Color(-1000.0, 0.0, 0.0, 0.0))
	for i in _cap:
		_mm_glow.set_instance_color(i, Color(1.0, 0.62, 0.3, 1.0))
	_buf_air.resize(_cap * 12)
	_buf_gnd.resize(_cap * 12)
	_buf_glow.resize(_cap * 20)  # (transform 12, colour 4, custom 4)


func _shader(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var mt := ShaderMaterial.new()
	mt.shader = sh
	_mats.append(mt)
	return mt


func _pool(mesh: Mesh, mat: Material, n: int, data: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = data
	mm.use_custom_data = data
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if mat != null:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 8000, 80000))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm


## The machines' mesh: the game's own far silhouette of a TSF (MechModel bakes one per paint, upright and in the
## glide, the first time a machine is built: the player's own is), the default model's if there is one; cut down
## on a worker thread (meshoptimizer, ImporterMesh's LODs: ~32k tris to a few hundred) since at 2-8 km a machine
## is a few pixels tall: the full silhouette x 17 would be half a million triangles for specks.
static var _low_cache := {}  # source silhouette mesh -> its cut-down copy (shared by every mission this session)
var _task := -1
var _src: Array = []
var _low: Array = [null, null]


func _find_meshes() -> bool:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return false
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for k in 2:
			_low_cache[_src[k]] = _low[k]
		_apply(_low[0], _low[1])
		return true
	var cache: Dictionary = MechModel._sil_cache
	if cache.is_empty():
		return false
	var pick = null
	for k in cache:
		if pick == null or String(k).ends_with("|" + MechModel.style_for({"flight": "front", "role": "wingman"})):  # (THE TSF CHOICE)
			pick = cache[k]
	_src = [pick[0], pick[1]]
	if _low_cache.has(_src[0]) and _low_cache.has(_src[1]):
		_apply(_low_cache[_src[0]], _low_cache[_src[1]])
		return true
	var arrs := [(_src[0] as ArrayMesh).surface_get_arrays(0), (_src[1] as ArrayMesh).surface_get_arrays(0)]
	_task = WorkerThreadPool.add_task(func() -> void:
		for k in 2:
			_low[k] = _cut(arrs[k]), true, "front flights: far TSF LOD")
	return false


## A copy of a silhouette's arrays cut down to its coarsest LOD with at least MIN_TRIS triangles.
const MIN_TRIS := 350
static func _cut(arr: Array) -> ArrayMesh:
	var im := ImporterMesh.new()
	var a2 := []
	a2.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
		a2[k] = arr[k]
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a2)
	im.generate_lods(25.0, 60.0, [])
	var idx: PackedInt32Array = a2[Mesh.ARRAY_INDEX]
	for l in im.get_surface_lod_count(0):
		var li := im.get_surface_lod_indices(0, l)
		if li.size() / 3 >= MIN_TRIS:
			idx = li
	# (only the vertices the cut keeps)
	var vs: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a2[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = a2[Mesh.ARRAY_COLOR]
	var remap := PackedInt32Array()
	remap.resize(vs.size())
	remap.fill(-1)
	var v2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	var c2 := PackedColorArray()
	var i2 := PackedInt32Array()
	i2.resize(idx.size())
	for j in idx.size():
		var v := idx[j]
		if remap[v] < 0:
			remap[v] = v2.size()
			v2.append(vs[v])
			n2.append(ns[v])
			c2.append(cs[v])
		i2[j] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v2
	out[Mesh.ARRAY_NORMAL] = n2
	out[Mesh.ARRAY_COLOR] = c2
	out[Mesh.ARRAY_INDEX] = i2
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am


func _apply(gnd: ArrayMesh, air: ArrayMesh) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	mat.albedo_color = Color(0.85, 0.87, 0.9)
	_mm_gnd.mesh = gnd
	_mm_air.mesh = air
	for mm in [_mm_air, _mm_gnd]:
		for c in get_children():
			if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).multimesh == mm:
				(c as MultiMeshInstance3D).material_override = mat
	_drawn = true
	if _log:
		LogBatch.out("FRONT flights: the far TSF silhouette cut to %d / %d tris a machine (glide / standing)" % [
			air.surface_get_array_index_len(0) / 3, gnd.surface_get_array_index_len(0) / 3])


# --- the fight ----------------------------------------------------------------------------------------------

func wind_down() -> void:
	_rate = 0.4


func _cam() -> Vector3:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position + Game.origin
	return Game.player.pos if Game.player != null else Vector3.ZERO


func _process(dt: float) -> void:
	if _flights.is_empty():
		return
	if not life.on:
		if visible:
			visible = false
		return
	if not visible:
		visible = true
	if not _drawn and not _find_meshes():
		return
	var t0 := Time.get_ticks_usec() if _log else 0
	_tick(dt)
	if _cam_on:
		_flightcam()
	if _log:
		var us := Time.get_ticks_usec() - t0
		_pf_us += us
		_pf_n += 1
		_pf_worst = maxi(_pf_worst, us)
		_stat_t -= dt
		if _stat_t <= 0.0:
			_stat_t = 10.0
			var alive := _mechs.filter(func(mc): return mc["state"] != "dead").size()
			LogBatch.out("FRONT flights %.0f: %d of %d TSFs up, %d bursts, %d lased down; %.3f ms a frame (worst %.2f ms)" % [m.mission_t, alive, _mechs.size(), _bursts, _losses,
				_pf_us / 1000.0 / maxf(_pf_n, 1), _pf_worst / 1000.0])
			_pf_us = 0
			_pf_n = 0
			_pf_worst = 0


func _tick(dt: float) -> void:
	_t += dt
	_frame += 1
	_boom_t -= dt
	for mt in _mats:
		mt.set_shader_parameter("t_now", _t)
	var cam := _cam()
	# The flights' path points: each flight's sector flown at its pace; now and then it sets down to fight.
	for f in _flights:
		f[4] = float(f[4]) - dt
		var ph := String(f[3])
		var want := _speed
		if ph == "cruise" and float(f[4]) <= 0.0:
			if _rng.randf() < 0.45:
				f[3] = "land"
				f[4] = _rng.randf_range(9.0, 16.0)
			else:
				f[4] = _rng.randf_range(15.0, 35.0)
		elif ph == "land":
			want = 0.0
			if float(f[4]) <= 0.0:
				f[3] = "cruise"
				f[4] = _rng.randf_range(25.0, 50.0)
		f[2] = move_toward(float(f[2]), want, dt * (28.0 if want < 1.0 else 40.0))
		var a: Dictionary = f[0]
		var th := float(f[1])
		var dp := Vector2(float(a["a"]) * sin(th), float(a["b"]) * cos(th)).length()
		f[1] = th + float(f[2]) * dt / maxf(dp, 1.0)
	# Ground under each machine (two a frame, round robin: the terrain doesn't change fast under them).
	for k in 2:
		if _mechs.is_empty():
			break
		_ground_i = (_ground_i + 1) % _mechs.size()
		var mg: Dictionary = _mechs[_ground_i]
		var p: Vector3 = mg["pos"] + Vector3(mg["vel"]) * 0.4
		mg["gy"] = Terrain.surface(p.x, p.z)
	# Each machine has its own slot in all three MultiMeshes (the other two zeroed): only the ones stepped this frame
	# are written. Past FAR_STEP from the camera a machine is stepped every other frame, past 2 x FAR_STEP every
	# third (a few pixels tall out there: 20-30 Hz doesn't show).
	var dirty := false
	for i in _mechs.size():
		var mc: Dictionary = _mechs[i]
		var st := String(mc["state"])
		mc["st"] = float(mc["st"]) + dt
		if st == "dead":
			if float(mc["st"]) > 0.0:
				_rejoin(mc)
			continue
		if st == "fall":
			_fall(mc, dt)
		else:
			mc["acc"] = float(mc["acc"]) + dt
			var p0: Vector3 = mc["pos"]
			var d2 := Vector2(p0.x - cam.x, p0.z - cam.z).length_squared()
			var every := 1 if d2 < FAR_STEP * FAR_STEP else (2 if d2 < 4.0 * FAR_STEP * FAR_STEP else 3)
			if (i + _frame) % every != 0:
				continue
			_fly(mc, float(mc["acc"]), cam)
			mc["acc"] = 0.0
		dirty = true
		if String(mc["state"]) == "dead":
			_put(_buf_air, i, Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
			_put(_buf_gnd, i, Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
			_buf_glow[i * 20 + 17] = 0.0
			continue
		var pos: Vector3 = mc["pos"]
		var b: Basis = mc["rot"]
		var falling := String(mc["state"]) == "fall"
		var grounded := not falling and pos.y - float(mc["gy"]) < 3.0 and Vector3(mc["vel"]).length() < 20.0
		var xb := b.scaled(Vector3.ONE * _scale)
		_put(_buf_gnd if grounded else _buf_air, i, xb, pos)
		_put(_buf_air if grounded else _buf_gnd, i, Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		# The jump units' glow (on the back, low behind the shoulders): brighter climbing, a fire when falling.
		var gp := pos + b.y * 9.0 * _scale + b.z * 2.5 * _scale
		var o := i * 20
		_buf_glow[o] = 1.0; _buf_glow[o + 1] = 0.0; _buf_glow[o + 2] = 0.0; _buf_glow[o + 3] = gp.x
		_buf_glow[o + 4] = 0.0; _buf_glow[o + 5] = 1.0; _buf_glow[o + 6] = 0.0; _buf_glow[o + 7] = gp.y
		_buf_glow[o + 8] = 0.0; _buf_glow[o + 9] = 0.0; _buf_glow[o + 10] = 1.0; _buf_glow[o + 11] = gp.z
		_buf_glow[o + 12] = 1.0; _buf_glow[o + 13] = 0.45 if falling else 0.62; _buf_glow[o + 14] = 0.2 if falling else 0.3; _buf_glow[o + 15] = 1.0
		# (falling: the burning machine, a big flare the moment it's hit: it reads as a loss even 6-8 km off)
		var hit := falling and float(mc["st"]) < 0.8
		_buf_glow[o + 16] = (26.0 if hit else 9.0) if falling else 2.6
		_buf_glow[o + 17] = (1.8 if hit else 1.2) if falling else (0.0 if grounded else 0.55 + 0.6 * float(mc["hop_k"]))
	if dirty:
		_mm_air.buffer = _buf_air
		_mm_gnd.buffer = _buf_gnd
		_mm_glow.buffer = _buf_glow
	# Beams held on their machines while they burn.
	for bm in _beams:
		var mc = bm[1]
		if mc != null and _t - float(bm[3]) < 0.95:
			var site: Vector3 = bm[2]
			_mm_beam.set_instance_transform(int(bm[0]), Transform3D(Basis(Vector3(mc["pos"]) + Vector3(0, 8, 0) - site, Vector3.UP, Vector3.BACK), site))
	_beams = _beams.filter(func(bm): return _t - float(bm[3]) < 1.0)
	# A loss now and then: one of them is caught high by a Laser-class.
	_loss_t -= dt * _rate
	if _loss_t <= 0.0 and not _lasers.is_empty():
		_loss_t = _rng.randf_range(_loss_rng.x, _loss_rng.y)
		_pick_victim(cam)
	for bc in _beaches:
		_beach(bc, dt, cam)


func _put(buf: PackedFloat32Array, i: int, b: Basis, p: Vector3) -> void:
	var o := i * 12
	buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = p.x
	buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = p.y
	buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = p.z


## A machine flying its slot: steered toward the flight's path point plus its slot, jinking, hopping.
func _fly(mc: Dictionary, dt: float, cam: Vector3) -> void:
	var f: Array = _flights[int(mc["f"])]
	var th := float(f[1])
	var landing := String(f[3]) == "land"
	var ph := float(mc["ph"])
	var dir := _path_dir(f, th)
	var side := Vector3(-dir.z, 0, dir.x)
	var jink := 0.0 if landing else (sin(_t * 0.55 + ph) * 45.0 + sin(_t * 1.7 + ph * 2.0) * 18.0)
	var tgt := _path_pos(f, th) + _slot_off(f, int(mc["slot"]), th) + side * jink
	# Height: NOE most of the time; a hop now and then (up and back down); feet on the ground when the flight lands.
	mc["hop"] = float(mc["hop"]) - dt
	if float(mc["hop"]) <= 0.0 and not landing:
		mc["hop"] = _rng.randf_range(8.0, 22.0)
		mc["hop_k"] = 1.0
	mc["hop_k"] = maxf(float(mc["hop_k"]) - dt * 0.45, 0.0)
	var hk := float(mc["hop_k"])
	var agl := 0.0 if landing and float(f[2]) < 25.0 else float(mc["agl"]) + 70.0 * sin(hk * PI)
	if String(mc["state"]) == "climb":
		agl = 140.0 + 90.0 * minf(float(mc["st"]) / 2.0, 1.0)  # (popped up: too high, too long)
	tgt.y = float(mc["gy"]) + agl
	var pos: Vector3 = mc["pos"]
	var vel: Vector3 = mc["vel"]
	var want := dir * float(f[2]) + (tgt - pos) * 0.9
	var vmax := _speed * 1.5
	if want.length() > vmax:
		want = want.normalized() * vmax
	vel = vel.lerp(want, 1.0 - exp(-2.5 * dt))
	pos += vel * dt
	pos.y = maxf(pos.y, float(mc["gy"]))
	mc["pos"] = pos
	mc["vel"] = vel
	# Facing along the path (on the legs: toward the BETA's side), leaning into the turn and forward with speed.
	var hv := Vector3(vel.x, 0, vel.z)
	var face := hv.normalized() if hv.length() > 8.0 else (_fwd if landing else dir)
	var lean := clampf(hv.length() / _speed, 0.0, 1.2) * 0.25
	var bank := clampf((want - vel).dot(Vector3(-face.z, 0, face.x)) * 0.004, -0.5, 0.5)
	var bs := Basis.looking_at(face, Vector3.UP)
	mc["rot"] = bs * Basis(Vector3.RIGHT, -lean) * Basis(Vector3.FORWARD, bank)
	# Firing down at the ground ahead: 36 mm bursts, the odd 120 mm.
	mc["fire"] = float(mc["fire"]) - dt * _rate
	if float(mc["fire"]) <= 0.0:
		mc["fire"] = _rng.randf_range(1.6, 4.5) * (0.7 if landing else 1.0)
		if Vector2(pos.x - cam.x, pos.z - cam.z).length() < VIEW_R:
			_burst(mc, face, cam)
	if String(mc["state"]) == "climb" and float(mc["st"]) > 1.6:
		_lase(mc)


func _burst(mc: Dictionary, face: Vector3, cam: Vector3) -> void:
	var pos: Vector3 = mc["pos"]
	var muzzle := pos + Vector3(0, 9.0 * _scale, 0) + face * 3.0
	var aim := pos + face * _rng.randf_range(220.0, 600.0) + Vector3(-face.z, 0, face.x) * _rng.randf_range(-120.0, 120.0)
	aim.y = Terrain.height(aim.x, aim.z) + 1.5
	var big := _rng.randf() < 0.18
	var n := 1 if big else 6 + _rng.randi() % 6
	var col := Color(1.0, 0.85, 0.5, 1.0) if big else Color(1.0, 0.6, 0.25, 1.0)
	var tof := 0.0
	for k in n:
		var j := Vector3(_rng.randf_range(-15, 15), 0, _rng.randf_range(-15, 15))
		tof = fx.tracer(muzzle, aim + j, 1100.0 if not big else 1600.0, 40.0, col, k * 0.07)
		if k % 2 == 0 or big:
			fx.flash(aim + j + Vector3(0, 2, 0), 3.0, 7.0, 0.15, Color(1.0, 0.7, 0.4, 0.9), tof + k * 0.07)
			fx.smoke(aim + j + Vector3(0, 3, 0), 4.0, 14.0, 2.2, Color(0.5, 0.44, 0.36, 0.5), tof + k * 0.07)
	fx.flash(muzzle, 2.0, 5.0, 0.1 + n * 0.07, Color(1.0, 0.8, 0.45, 0.9))
	_bursts += 1
	# Something under it goes up: a 120 mm hit, or a burst that found a big one.
	if big or _rng.randf() < 0.25:
		fx.explosion(aim, 14.0 if big else 10.0, tof + 0.1)
		if _boom_t <= 0.0 and Game.boom != null:
			_boom_t = 1.5
			Game.boom.play_explosion("distant", aim, tof)


## Who goes down next: a machine 1.5-9 km from the camera, in front of it if any is (seen go), climbs too high...
func _pick_victim(cam: Vector3) -> void:
	var vp := get_viewport()
	var c3 := vp.get_camera_3d() if vp != null else null
	var look := -c3.global_transform.basis.z if c3 != null else _fwd
	var best = null
	var bs := -INF
	for mc in _mechs:
		if String(mc["state"]) != "fly" or String(_flights[int(mc["f"])][3]) == "land":
			continue
		var d := Vector2(mc["pos"].x - cam.x, mc["pos"].z - cam.z)
		var L := d.length()
		if L < 1500.0 or L > 10000.0:
			continue
		var s := Vector2(look.x, look.z).normalized().dot(d / L) + _rng.randf_range(0.0, 0.6) - absf(L - 4000.0) / 8000.0  # (best 2-6 km off)
		if s > bs:
			bs = s
			best = mc
	if best == null:
		_loss_t = 5.0
		return
	best["state"] = "climb"
	best["st"] = 0.0


## ...and the Laser-class nearest it finds it: the beam, the flare, then the fall.
func _lase(mc: Dictionary) -> void:
	var pos: Vector3 = mc["pos"]
	var site := _lasers[0]
	for L in _lasers:
		if Vector2(L.x - pos.x, L.z - pos.z).length() < Vector2(site.x - pos.x, site.z - pos.z).length():
			site = L
	site += Vector3(_rng.randf_range(-400, 400), 0, _rng.randf_range(-400, 400))
	site.y = Terrain.height(site.x, site.z) + 6.0
	var tgt := pos + Vector3(0, 8, 0)
	for layer in [[4.5, Color(1.0, 0.12, 0.06, 0.55)], [1.6, Color(1.0, 0.8, 0.75, 1.0)]]:
		var i := _bi
		_bi = (_bi + 1) % 12
		_mm_beam.set_instance_transform(i, Transform3D(Basis(tgt - site, Vector3.UP, Vector3.BACK), site))
		_mm_beam.set_instance_custom_data(i, Color(_t, 1.0, 0.12, float(layer[0])))
		_mm_beam.set_instance_color(i, layer[1])
		_beams.append([i, mc, site, _t])
	fx.flash(site + Vector3(0, 2, 0), 6.0, 14.0, 0.5, Color(1.0, 0.3, 0.2, 1.0))  # (its eye flaring)
	fx.flash(tgt, 10.0, 34.0, 0.7, Color(1.0, 0.75, 0.5, 1.0), 0.12)  # (the machine going up)
	fx.flash(tgt, 6.0, 20.0, 1.4, Color(1.0, 0.4, 0.15, 0.9), 0.3)
	fx.smoke(tgt, 8.0, 30.0, 4.0, Color(0.18, 0.17, 0.16, 0.75), 0.3)
	if is_instance_valid(Game.laser_audio):
		Game.laser_audio.beam(site, tgt)  # (the roar, arriving with the distance)
	mc["state"] = "fall"
	mc["st"] = -0.25  # (held a moment in the beam before it drops)
	mc["vel"] = Vector3(mc["vel"]) * 0.6 + Vector3(0, 12, 0)
	mc["spin"] = Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-3.0, 3.0))
	_losses += 1
	if _log:
		LogBatch.out("FRONT flights %.1f: a TSF of flight %d lased down at (%.0f, %.0f, %.0f), %.0f m from the camera" % [m.mission_t, int(mc["f"]), pos.x, pos.y, pos.z, pos.distance_to(_cam())])


func _fall(mc: Dictionary, dt: float) -> void:
	if float(mc["st"]) < 0.0:
		return
	var pos: Vector3 = mc["pos"]
	var vel: Vector3 = mc["vel"]
	vel.y -= 9.8 * dt
	vel *= 1.0 - 0.15 * dt
	pos += vel * dt
	var sp: Vector3 = mc["spin"]
	mc["rot"] = (Basis(Vector3(mc["rot"].x).normalized(), sp.x * dt) * Basis(Vector3.UP, sp.y * dt) * Basis(Vector3(mc["rot"].z).normalized(), sp.z * dt)) * Basis(mc["rot"])
	mc["rot"] = Basis(mc["rot"]).orthonormalized()
	mc["smoke"] = float(mc["smoke"]) - dt
	if float(mc["smoke"]) <= 0.0:
		mc["smoke"] = 0.09
		fx.smoke(pos + Vector3(0, 6, 0), 7.0, 34.0, 7.0, Color(0.13, 0.12, 0.11, 0.75))
		fx.flash(pos + Vector3(0, 7, 0), 4.0, 7.0, 0.25, Color(1.0, 0.5, 0.18, 0.9))
	var gy := Terrain.surface(pos.x, pos.z)
	mc["pos"] = pos
	mc["vel"] = vel
	if pos.y <= gy + 2.0:
		var at := Vector3(pos.x, gy, pos.z)
		fx.explosion(at, 26.0)
		ShellImpact.blast(fx, at, 20.0, 0.0, 1.0, _cam())
		for k in 10:  # the wreck burning: a column for half a minute (born as it goes)
			fx.smoke(at + Vector3(_rng.randf_range(-6, 6), 8.0, _rng.randf_range(-6, 6)), 12.0, 45.0, 9.0, Color(0.12, 0.11, 0.1, 0.6), 1.0 + k * 2.8)
			fx.flash(at + Vector3(0, 3, 0), 5.0, 8.0, 3.0, Color(1.0, 0.45, 0.15, 0.7), 0.5 + k * 2.8)
		if Game.boom != null:
			Game.boom.play_explosion("distant", at)
		mc["state"] = "dead"
		mc["st"] = -_rng.randf_range(45.0, 90.0)  # (a replacement joins this long after)


## A replacement joins: from well behind the flight on its path, catching up at speed.
func _rejoin(mc: Dictionary) -> void:
	var f: Array = _flights[int(mc["f"])]
	var th := float(f[1])
	var p := _path_pos(f, th) - _path_dir(f, th) * 2200.0
	p.y = Terrain.surface(p.x, p.z) + _agl.y
	mc["pos"] = p
	mc["gy"] = p.y - _agl.y
	mc["vel"] = _path_dir(f, th) * _speed * 1.3
	mc["rot"] = Basis.looking_at(_path_dir(f, th), Vector3.UP)
	mc["state"] = "fly"
	mc["st"] = 0.0
	mc["hop_k"] = 0.0
	mc["acc"] = 0.0


## Another beach along the coast: naval shells bursting inland, tracers off the strand, the smoke standing over it.
func _beach(bc: Array, dt: float, cam: Vector3) -> void:
	var c: Vector3 = bc[0]
	if Vector2(c.x - cam.x, c.z - cam.z).length() > VIEW_R:
		return
	var r := Vector3(-_fwd.z, 0, _fwd.x)
	bc[1] = float(bc[1]) - dt * _rate
	if float(bc[1]) <= 0.0:
		bc[1] = _rng.randf_range(2.5, 7.0)
		var at := c + _fwd * _rng.randf_range(300.0, 1400.0) + r * _rng.randf_range(-900.0, 900.0)
		at.y = Terrain.height(at.x, at.z)
		ShellImpact.blast(fx, at, _rng.randf_range(16.0, 24.0), 0.0, 1.0, cam)
		if _boom_t <= 0.0 and Game.boom != null:
			_boom_t = 1.5
			Game.boom.play_explosion("distant", at)
	bc[2] = float(bc[2]) - dt * _rate
	if float(bc[2]) <= 0.0:
		bc[2] = _rng.randf_range(1.5, 4.0)
		var g := c + r * _rng.randf_range(-700.0, 700.0) - _fwd * _rng.randf_range(0.0, 80.0)
		g.y = Terrain.surface(g.x, g.z) + 3.0
		var aim := g + _fwd * _rng.randf_range(400.0, 900.0) + r * _rng.randf_range(-200.0, 200.0)
		aim.y = Terrain.height(aim.x, aim.z) + 2.0
		for k in 5 + _rng.randi() % 4:
			fx.tracer(g, aim + Vector3(_rng.randf_range(-10, 10), 0, _rng.randf_range(-10, 10)), 900.0, 30.0, Color(1.0, 0.55, 0.22, 1.0), k * 0.09)
		fx.flash(g, 2.0, 4.0, 0.5, Color(1.0, 0.8, 0.45, 0.9))
	bc[3] = float(bc[3]) - dt
	if float(bc[3]) <= 0.0:
		bc[3] = 2.2
		var s := c + _fwd * _rng.randf_range(150.0, 700.0) + r * _rng.randf_range(-500.0, 500.0)
		s.y = Terrain.height(s.x, s.z) + 20.0
		fx.smoke(s, 40.0, 140.0, 26.0, Color(0.2, 0.19, 0.18, 0.4))


# --- --flightcam (captures): the camera off one of the flights, the next victim's if one's climbing ----------

func _flightcam() -> void:
	var cc = m.get("chase_cam")
	if cc == null or _mechs.is_empty():
		return
	m.set("cam_hold", true)
	if not bool(m.get("chase")) and m.has_method("_toggle_chase") and _t > 0.3:
		m._toggle_chase()
	var mc: Dictionary = _mechs[0]
	for q in _mechs:
		if String(q["state"]) in ["climb", "fall"]:
			mc = q
			break
	if String(mc["state"]) == "dead":
		for q in _mechs:
			if String(q["state"]) != "dead":
				mc = q
				break
	var f: Array = _flights[int(mc["f"])]
	var p: Vector3 = mc["pos"]
	var a: Dictionary = f[0]
	var away: Vector3 = (p - Vector3(a["c"])).normalized() if p.distance_to(a["c"]) > 10.0 else Vector3(0, 0, 1)
	var eye := p + away * _cam_d
	eye.y = maxf(Terrain.surface(eye.x, eye.z) + 40.0, p.y - 20.0)
	var at := p + Vector3(0, 30, 0)
	if _cam_d <= 0.0 and Game.player != null:  # (--flightcam=0: from the player's own machine, as the pilot would see it)
		var to := Vector3(p.x - Game.player.pos.x, 0, p.z - Game.player.pos.z).normalized()
		eye = Game.player.pos + Vector3(0, 32, 0) - to * 30.0
		at = p + Vector3(0, 40, 0)
	(cc as Camera3D).global_transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), Game.to_render(eye))
	(cc as Camera3D).far = maxf((cc as Camera3D).far, 30000.0)
