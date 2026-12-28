class_name Sea
extends Node3D
## A zone's sea (Terrain.sea_level; only built when the zone has one): the water surface and the
## splashes. TerrainView makes it and moves it with the camera.
##
## The surface: nested rings of flat grid (a clipmap like the ground's, far coarser), drawn by
## shaders/sea.gdshader at the sea level (WATER v2, shaders/water.gdshaderinc: a Gerstner swell moving the
## surface near the camera, crossed and warped ripples, depth colour from the heightmap, sky by Fresnel,
## glint, foam at the shore, whitecaps, the ships' wakes). Opaque, one material, no screen reads.
## WATER QUALITY (set_quality, from MODEL DETAIL: POTATO / LOW 0): 0 flat, one ripple read; 1 the full look.
## The ships (Sea.hull(node, half_beam, half_length)): their speed from how far they moved, for the wakes.
##
## Splashes: one pooled MultiMesh of billboards (POOL of them, recycled oldest-first), so a
## beach full of BETA costs one draw call. Spawned here each frame, from what's in the water:
##   TSFs skimming low over it (NOE wake spray), a TSF wading or going in (a burst), and BETA
##   walking through the shallows (the mass sampled a few per frame, the individuals checked).
## Other code can add its own: Sea.splash(pos, size, count).

const LEVELS := 8
const CELLS := 64
const BASE_SPACING := 4.0  # (4 m under the camera since WATER v2: the swell's shorter waves move the surface)
const HOLE := 30
const POOL := 160
const SPLASH_LIFE := 1.4
const WAKE_H := 26.0  # a TSF this low over the water throws up spray

static var inst: Sea
## The spray's light (it's drawn unshaded): white by day; a scene can dim it (the naval cinematics' night,
## NavalLook: "spray"), so night splashes aren't glowing white.
static var splash_tint := Color(1, 1, 1)
## WATER v2's one texture (tools/style/make_water_textures.py) and the quality every water surface draws at.
const WATER_TEX := "res://assets/terrain/water_v2.png"
static var water_q := 1.0
## Ships on the sea (the wakes): [node, half beam, half length, last position, smoothed velocity].
static var _hulls: Array = []
var _hull_on := 0

var rings: Array[MeshInstance3D] = []
var spacing: Array[float] = []
var level := 0.0
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _sp: Array = []  # [pos, vel, age, life, size] per pool slot
var _next := 0
var _t := 0.0
var _beta_i := 0  # round-robin through the formations' creatures
var _wet := {}  # instance id -> true while that TSF was in the water (the burst on going in)


func setup(ripple_tex: Texture2D) -> void:
	inst = self
	level = Terrain.sea_level
	var sd: Dictionary = Terrain.zone_data.get("sea", {})
	var shader := load("res://shaders/sea.gdshader") as Shader
	for k in LEVELS:
		var s := BASE_SPACING * pow(2.0, k)
		var mi := MeshInstance3D.new()
		mi.mesh = _grid(s, 0 if k == 0 else HOLE)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("sea_level", level)
		mat.set_shader_parameter("wave_k", 1.0)  # (the swell fades with distance in the shader: no per-ring step)
		mat.set_shader_parameter("waves", float(sd.get("waves", 0.5)))
		mat.set_shader_parameter("ripple_tex", ripple_tex)
		mat.set_shader_parameter("water_tex", load(WATER_TEX))
		mat.set_shader_parameter("water_q", water_q)
		if sd.has("colour_deep"):
			var c: Array = sd["colour_deep"]
			mat.set_shader_parameter("deep_col", Vector3(float(c[0]), float(c[1]), float(c[2])))
		if sd.has("colour_shallow"):
			var c: Array = sd["colour_shallow"]
			mat.set_shader_parameter("shallow_col", Vector3(float(c[0]), float(c[1]), float(c[2])))
		mi.material_override = mat
		mi.custom_aabb = AABB(Vector3(-CELLS * s, level - 10.0, -CELLS * s), Vector3(CELLS * s * 2.0, 20.0, CELLS * s * 2.0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		rings.append(mi)
		spacing.append(s)
	LogBatch.out("SEA level %.1f m: %d rings, waves %.2f m" % [level, LEVELS, float(sd.get("waves", 0.5))])
	_apply_sky()
	if "--sea-hide" in OS.get_cmdline_user_args():  # (tests: the surface not drawn, for an A/B of what it costs the GPU)
		for mi in rings:
			mi.visible = false
	if "--sea-ab" in " ".join(OS.get_cmdline_user_args()):
		var ab := SeaAb.new()
		ab.sea = self
		add_child(ab)
	# The splash pool.
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = QuadMesh.new()
	_mm.instance_count = POOL
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = BetaMeshes.soft_dot()
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.material_override = mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mmi.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 1000, 80000))
	_sp.resize(POOL)
	for i in POOL:
		_sp[i] = [Vector3.ZERO, Vector3.ZERO, 99.0, 1.0, 1.0]
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_mm.set_instance_color(i, Color(1, 1, 1, 0))


func _exit_tree() -> void:
	if inst == self:
		inst = null
		_hulls.clear()
	if _mmi != null and is_instance_valid(_mmi) and _mmi.get_parent() == null:
		_mmi.free()


## Weather (TerrainView.set_look): the sun, light colour and the sky the water reflects.
func set_look(sun_dir: Vector3, tint: Color, sky: Color) -> void:
	for mi in rings:
		var mat := mi.material_override as ShaderMaterial
		mat.set_shader_parameter("sun_dir", sun_dir)
		mat.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		mat.set_shader_parameter("sky_col", Vector3(sky.r, sky.g, sky.b))


## SEA SKY (the Developer 2026-11-14: better sea water, "proper sky reflections (matching the sky and weather)";
## shaders/sea_sky.gdshaderinc): the mission sky's material (Weather.set_tier, whenever the weather or SKY / WEATHER FX is
## set; null: the LOW sky, no shader) copied onto the sea once, so the water mirrors that sky, its cloud deck and its
## dusk. Nothing per frame. --sea-old (tests): the sea as before, for an A/B.
static var _sky_src: ShaderMaterial = null


static func sky_from(m: ShaderMaterial) -> void:
	_sky_src = m
	if inst != null:
		inst._apply_sky()


static func _sp_or(m: ShaderMaterial, key: String, def: Variant) -> Variant:
	var v: Variant = m.get_shader_parameter(key)
	return def if v == null else v


static func _v3(c: Variant) -> Vector3:
	var k := c as Color
	return Vector3(k.r, k.g, k.b)


func _apply_sky() -> void:
	var m := _sky_src
	var on := m != null and m.shader != null and not "--sea-old" in OS.get_cmdline_user_args()
	var pr := {"sky_refl": 1.0 if on else 0.0}
	if on:
		var vol := m.shader.resource_path.contains("sky_vol")
		var paint := float(_sp_or(m, "paint", 0.0)) > 0.0
		pr["rs_top"] = _v3(_sp_or(m, "top_col", Color(0.22, 0.38, 0.64)))
		pr["rs_hor"] = _v3(_sp_or(m, "horizon_col", Color(0.64, 0.67, 0.7)))
		pr["rs_curve"] = float(_sp_or(m, "sky_curve", 0.18))
		pr["rs_haze"] = float(_sp_or(m, "haze", 0.12))
		pr["rs_sunset"] = float(_sp_or(m, "sunset", 0.0))
		pr["rs_glow"] = _v3(_sp_or(m, "glow_col", Color(1.0, 0.55, 0.28)))
		pr["rs_lit"] = _v3(_sp_or(m, "cloud_lit", Color(0.95, 0.95, 0.96)))
		pr["rs_dark"] = _v3(_sp_or(m, "cloud_dark", Color(0.55, 0.58, 0.63)))
		pr["rs_belly"] = float(_sp_or(m, "belly", 0.5))
		# the deck the sky draws: the volumetric slab (SKY QUALITY HIGH), the painted cumulus, or the classic deck
		if vol:
			pr["rs_deck"] = Vector4(float(_sp_or(m, "vol_base", 1500.0)) + 0.3 * float(_sp_or(m, "vol_depth", 1400.0)), 1.0 / 9000.0, 0.0, 0.0)
			pr["rs_w"] = Vector2(0.62, 0.38)
			pr["rs_cover"] = float(_sp_or(m, "vol_cover", 0.4))
		elif paint:
			pr["rs_deck"] = Vector4(1600.0, 0.62 / 9000.0, 0.21, 0.13)
			pr["rs_w"] = Vector2(0.6, 0.4)
			pr["rs_cover"] = float(_sp_or(m, "cover", 0.35))
		else:
			pr["rs_deck"] = Vector4(1600.0, 1.0 / 9000.0, 0.0, 0.0)
			pr["rs_w"] = Vector2(0.62, 0.38)
			pr["rs_cover"] = float(_sp_or(m, "cover", 0.35))
	for mi in rings:
		var mat := mi.material_override as ShaderMaterial
		for k in pr:
			mat.set_shader_parameter(k, pr[k])


## WATER QUALITY: 0 (MODEL DETAIL POTATO / LOW: no displacement, one ripple read) or 1.
static func quality_for_gfx() -> float:
	return 0.0 if String(Game.gfx_sel.get("models", "")) in ["potato", "low"] else 1.0


func set_quality(q: float) -> void:
	water_q = q
	for mi in rings:
		(mi.material_override as ShaderMaterial).set_shader_parameter("water_q", q)


## A ship on the sea (its waterline at the node's origin, bow toward its -z): foam round her and, under way, her
## wake. Up to 4 drawn at once (the nearest the camera). Purely visual.
static func hull(node: Node3D, half_beam: float, half_length: float) -> void:
	for h in _hulls:
		if h[0] == node:
			return
	_hulls.append([node, half_beam, half_length, Vector3.INF, Vector3.ZERO])


func _hulls_tick(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var at := cam.global_position if cam != null else Vector3.ZERO
	var live: Array = []
	for h in _hulls:
		var nd = h[0]
		if nd == null or not is_instance_valid(nd):
			continue
		var n := nd as Node3D
		var p := n.global_position + Game.origin  # (world: the render origin shifts)
		if h[3] != Vector3.INF and dt > 0.0:
			var v: Vector3 = (p - (h[3] as Vector3)) / dt
			if v.length() > 60.0:  # (a jump: she was placed)
				v = h[4]
			h[4] = (h[4] as Vector3).lerp(v, minf(dt * 2.0, 1.0))
		h[3] = p
		if n.is_visible_in_tree():
			live.append(h)
	_hulls = _hulls.filter(func(h): return is_instance_valid(h[0]))
	live.sort_custom(func(a, b): return (a[0] as Node3D).global_position.distance_squared_to(at) < (b[0] as Node3D).global_position.distance_squared_to(at))
	var ha := PackedVector4Array()
	var hb := PackedVector4Array()
	ha.resize(4)
	hb.resize(4)
	var n_on := mini(live.size(), 4)
	_hull_on = n_on
	for i in n_on:
		var h: Array = live[i]
		var nd := h[0] as Node3D
		var wp: Vector3 = h[3]
		var v: Vector3 = h[4]
		var sp := Vector2(v.x, v.z).length()
		var dir := Vector2(v.x, v.z) / sp if sp > 0.3 else Vector2(-nd.global_basis.z.x, -nd.global_basis.z.z).normalized()
		ha[i] = Vector4(wp.x, wp.z, dir.x, dir.y)
		hb[i] = Vector4(sp if sp > 0.3 else 0.0, float(h[1]), float(h[2]), 0.0)
	for mi in rings:
		var m := mi.material_override as ShaderMaterial
		m.set_shader_parameter("hull_n", n_on)
		if n_on > 0:
			m.set_shader_parameter("hull_a", ha)
			m.set_shader_parameter("hull_b", hb)


func follow(world_focus: Vector3) -> void:
	for k in LEVELS:
		var snap := spacing[k] * 2.0
		var c := Vector3(snappedf(world_focus.x, snap), 0.0, snappedf(world_focus.z, snap))
		rings[k].position = Game.to_render(c)


## A splash: `count` puffs of spray at pos (world), each about `size` m across, thrown up.
static func splash(pos: Vector3, size := 4.0, count := 1, up := 6.0) -> void:
	if inst != null:
		inst._add(pos, size, count, up)


func _add(pos: Vector3, size: float, count: int, up: float) -> void:
	for n in count:
		var s: Array = _sp[_next]
		var r := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * size * 0.4
		s[0] = Vector3(pos.x + r.x, level + 0.3, pos.z + r.z)
		s[1] = Vector3(r.x * 0.6, up * randf_range(0.6, 1.2), r.z * 0.6)
		s[2] = 0.0
		s[3] = SPLASH_LIFE * randf_range(0.7, 1.2)
		s[4] = size * randf_range(0.7, 1.3)
		_next = (_next + 1) % POOL


func _process(dt: float) -> void:
	if Game.world_root == null:
		return
	if _mmi.get_parent() == null:
		Game.world_root.add_child(_mmi)  # (world space, like the props: it moves with the origin)
	_t += dt
	if not _hulls.is_empty() or _hull_on > 0:
		_hulls_tick(dt)
	_spawn(dt)
	for i in POOL:
		var s: Array = _sp[i]
		if float(s[2]) >= float(s[3]):
			if float(s[2]) < 90.0:
				s[2] = 99.0
				_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue
		s[2] = float(s[2]) + dt
		var v: Vector3 = s[1]
		v.y -= 9.0 * dt
		s[1] = v
		var p: Vector3 = s[0] + v * dt
		p.y = maxf(p.y, level)
		s[0] = p
		var k := float(s[2]) / float(s[3])
		var sz := float(s[4]) * (0.6 + 0.9 * k)
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz, sz * 0.8, 1.0)), p + Vector3(0, sz * 0.3, 0)))
		_mm.set_instance_color(i, Color(0.88 * splash_tint.r, 0.9 * splash_tint.g, 0.9 * splash_tint.b, 0.75 * (1.0 - k)))


## What's in the water this frame makes spray.
func _spawn(dt: float) -> void:
	var mechs: Array = []
	if Game.player != null:
		mechs.append(Game.player)
	for w in Game.wing:
		if w != null and is_instance_valid(w):
			mechs.append(w)
	for m in mechs:
		if not m.alive:
			continue
		var p: Vector3 = m.pos
		var depth := Terrain.water_depth(p.x, p.z)
		var key: int = m.get_instance_id()
		if depth < 0.4:
			_wet.erase(key)
			continue
		var v: Vector3 = m.vel
		var hs := Vector2(v.x, v.z).length()
		var above := p.y - level
		if above < 0.5:
			# In it: a burst going in, then spray round the legs as it wades.
			if not _wet.has(key):
				_wet[key] = true
				_add(p, 9.0 + absf(v.y) * 0.3, 10, 9.0 + absf(v.y) * 0.4)
			elif hs > 2.0 and randf() < hs * dt * 0.8:
				_add(p, 4.0, 1, 3.0)
		else:
			_wet.erase(key)
			if above < WAKE_H and hs > 25.0 and randf() < (1.0 - above / WAKE_H) * hs * dt * 0.4:
				# The jump units' blast on the water: a wake of spray behind and under it.
				var side := Vector3(-v.z, 0, v.x).normalized() * randf_range(-6.0, 6.0)
				_add(p - Vector3(v.x, 0, v.z) * 0.05 + side, 6.0 + hs * 0.035, 1, 3.0 + (WAKE_H - above) * 0.45)
	# BETA in the shallows: a few of the mass checked each frame, and the individuals.
	var sw = Game.swarm
	if sw == null:
		return
	var budget := 3
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	for c in sw._active:
		if budget <= 0:
			break
		if al[c["id"]] == 0 or randf() > 0.15:
			continue
		var cp: Vector3 = Swarm._cur._pos[c["id"]]
		var d := Terrain.water_depth(cp.x, cp.z)
		if d > 0.3 and d < float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 1.1:
			_add(cp, 2.0 + float(Swarm._RADIUS[Swarm.bkind(c)]) * 0.5, 1, 3.0)
			budget -= 1
	var blobs: Array = sw.blobs
	if blobs.is_empty():
		return
	for n in 6:
		_beta_i += 1
		var b: Dictionary = blobs[_beta_i % blobs.size()]
		if b.get("asleep", false) or b["creatures"].is_empty():
			continue
		var cr: Dictionary = b["creatures"][(_beta_i * 7919) % b["creatures"].size()]
		if not Swarm.balive(cr) or Swarm.bdet(cr):
			continue
		var cp: Vector3 = (b["pos"] as Vector3) + Swarm.boff(cr)
		var d := Terrain.water_depth(cp.x, cp.z)
		if d > 0.3 and d < float(Swarm.KINDS[Swarm.bkind(cr)]["h"]) * 1.1:
			_add(cp, 2.5 + float(Swarm._RADIUS[Swarm.bkind(cr)]) * 0.6, 1, 3.5)


func _grid(s: float, hole: int) -> ArrayMesh:
	var n := CELLS
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var half := n * s * 0.5
	for j in n + 1:
		for i in n + 1:
			verts.append(Vector3(i * s - half, 0.0, j * s - half))
	var h0 := (n - hole) / 2
	var h1 := h0 + hole
	for j in n:
		for i in n:
			if hole > 0 and i >= h0 and i < h1 and j >= h0 and j < h1:
				continue
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + n + 1
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## tests: --sea-ab=SLICE[@WARM] flips SEA SKY off / on every SLICE s (after WARM s, default 4; a uniform: the same shader)
## and prints SEAAB lines at the end: per setting the world view's GPU ms, its render CPU ms, the frame's script process ms,
## the frame's ms. (Only made with the flag: nothing otherwise.)
class SeaAb extends Node:
	var sea: Sea
	var _slice := 3.0
	var _warm := 4.0
	var _t := 0.0
	var _cur := -1
	var _acc := []
	## --sea-ab-modes=full,hide,q0,nosky (in turn, a slice each): full: as set; hide: the surface not drawn; q0: WATER
	## QUALITY 0 (POTATO / LOW's flat sea); nosky: SEA SKY off. Default: full,nosky (lines SEAAB full / nosky).
	var _modes := PackedStringArray(["full", "nosky"])
	var _skip := 0
	var _last := 0

	func _ready() -> void:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--sea-ab="):
				var v := a.get_slice("=", 1)
				_slice = float(v.get_slice("@", 0))
				if "@" in v:
					_warm = float(v.get_slice("@", 1))
			elif a.begins_with("--sea-ab-modes="):
				_modes = a.get_slice("=", 1).split(",")
		for i in _modes.size():
			_acc.append([0.0, 0.0, 0, 0.0, 0.0])
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		_last = Time.get_ticks_usec()

	func _process(dt: float) -> void:
		var now := Time.get_ticks_usec()
		var fms := (now - _last) / 1000.0
		_last = now
		_t += dt
		if _t < _warm or Sea._sky_src == null:
			return
		var want := int((_t - _warm) / _slice) % _modes.size()
		if want != _cur:
			_cur = want
			var md := _modes[want]
			for mi in sea.rings:
				mi.visible = md != "hide"
				(mi.material_override as ShaderMaterial).set_shader_parameter("sky_refl", 0.0 if md == "nosky" else 1.0)
				(mi.material_override as ShaderMaterial).set_shader_parameter("water_q", 0.0 if md == "q0" else Sea.water_q)
			_skip = 8
			return
		if _skip > 0:
			_skip -= 1
			return
		var a: Array = _acc[_cur]
		var vp := get_viewport().get_viewport_rid()
		a[0] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		a[1] += fms
		a[2] += 1
		a[3] += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		a[4] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0

	func _exit_tree() -> void:
		for k in _acc.size():
			var a: Array = _acc[k]
			if a[2] > 0:
				LogBatch.out("SEAAB %s: %d frames  world GPU %.3f ms  render CPU %.3f ms  process %.3f ms  frame %.2f ms" % [_modes[k], a[2], a[0] / a[2], a[3] / a[2], a[4] / a[2], a[1] / a[2]])
