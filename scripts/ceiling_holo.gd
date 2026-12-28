class_name CeilingHolo
extends Node3D
## The laser ceiling as a red hologram (shaders/ceiling_holo.gdshader). When the player closes
## on the ceiling (the HUD's laser warning: LaserNet.level >= 1, or the margin under SHOW_MARGIN)
## or breaches it, a translucent red sheet fades in over a patch ~900 m across round them, at the
## height where the mech's top would be seen (LaserNet's raw sight-line ceiling, or the
## ground-hug floor + body_top where only the floor hides you: the HUD's CEIL figure + body_top,
## so the HUD's margin is exactly the gap from the mech's top to the sheet). It fades out a
## moment after they're back under it by HIDE_MARGIN. The HUD minimap draws the same samples.
##
## Cost: the ceiling is a real sight-line trace per Laser-class, so the sheet is a coarse G x G
## grid of samples on a world-aligned lattice (a moving patch keeps what it already has), taken
## a few traces per tick (TRACE_BUDGET), nearest first, each retaken every REFRESH seconds. Only
## the Laser-class that matter here are traced: those whose ceiling over the player is within
## RELEVANT of the lowest, and a tight nest far off counts once (the same reasoning as LaserNet's
## cluster mode). Nothing is sampled until the player is within ARM_MARGIN of the ceiling.
## The traces are LaserNet's own (COARSE 1: the same continuous field the HUD and the wing use); the
## sheet is pinned to the HUD's exact figure round the player (anchor: only the bilinear in-between
## differs), so where it matters the two agree.
## What it draws is LaserNet's DISPLAYED ceiling (see laser_net.gd's top): the ops ceiling over the
## ground, dipping under it where a CONFIRMED group sees (a group nobody has reported draws nothing);
## the floor (CEIL_FLOOR) under it all. Every change (a resample, a group confirmed or dead) glides
## (SETTLE s) instead of jumping.
## Tutorial 1's simulated flat ceiling (training.gd, the ceiling step) drives it too.

const G := 9  # samples per side
const SPACING := 112.5  # m between samples: the patch is (G - 1) * SPACING = 900 m across
const SUB := 4  # mesh quads per sample cell (the shader interpolates the heights)
const SHOW_MARGIN := 40.0  # m of margin under which the sheet shows (or LaserNet.level >= 1)
const HIDE_MARGIN := 60.0  # m: back under by this much (and level 0) for HIDE_HOLD s, it goes
const HIDE_HOLD := 1.5
const ARM_MARGIN := 80.0  # m: sampling starts here, so the sheet is whole when it shows
const TRACE_BUDGET := 2  # (coarse) Laser-class sight-line traces per physics tick, at most
const COARSE := 1.0  # the sheet's traces are LaserNet's own (its exact value at the player pins the sheet there)
const REFRESH := 6.0  # s: a sample older than this is taken again (the Laser-class move slowly)
const SELECT_EVERY := 2.0  # s between rounds of picking the Laser-class that matter
const ANCHOR_R := 250.0  # m: how far round the player the HUD's exact ceiling pins the sheet
const RELEVANT := 220.0  # m: a Laser-class this much higher over the player than the lowest is skipped
const MAX_SITES := 3
const OUTSIDE_M := 9.0  # m from the TSF's top to the camera: past this it's a third-person view (clear_k)
const NEST_R := 250.0  # Laser-class this close together and > NEST_FAR off count as one
const NEST_FAR := 2500.0
const RED := Color(1.0, 0.13, 0.08)
const SETTLE := 0.35  # s: a sample's change eases in over about this long (the sheet never jumps)

var lasers: LaserNet
var clear_k := 0.0  # 0 the cockpit .. 1 third person: the sheet cleared round the TSF (the shader's clear_k)
var training  # Training, or null
var advisory := 0.0  # (a story's reported ceiling: LaserNet's ops ceiling now carries it, Story "advisory"; kept for the story's setter)
var p: PilotMech

var alpha := 0.0  # 0..1 how much of it shows (the HUD minimap reads this)
var breach := 0.0
var active := false  # there is a ceiling to show at all (Laser-class / the sim ceiling)
## The samples, row-major from the patch corner (gx0, gz0) in lattice cells: absolute world
## height of the sheet (INF where no Laser-class can see that spot at all).
var heights := PackedFloat32Array()  # (as drawn: eased toward _target)
var _target := PackedFloat32Array()
var gx0 := 0
var gz0 := 0
var head_y := 0.0  # the player's top (absolute world y), as the sheet was last drawn

var _want := false
var _off_t := 0.0
var _cache := {}  # Vector2i lattice cell -> [raw ceiling, ground, time, sig]
var _sel: Array[int] = []  # the Laser-class (LaserNet.sites indices) that matter here
var _sel_sig := -1
var _sel_hash := 0  # the selection (and the sites): samples taken with another one are stale
var _site_c := PackedFloat32Array()  # each site's ceiling over the player, last round
var _site_k := 0  # the next site to look at this round
var _sel_wait := 0.0
var _sel_pending := false
var _idle := 0.0
## The sheet pinned to the HUD's exact ceiling round the player (the samples are coarse): metres
## added at the player, fading out over ANCHOR_R. The minimap uses it too.
var anchor := 0.0
var _order: Array[Vector2i] = []  # lattice offsets from the patch centre, nearest first
var _scan_from := 0
var _dirty := true
var _tex_t := 0.0
var _tex_age := 0.0
var _settling := false
var _retex := false
var _img: Image
var _tex: ImageTexture
var _mat: ShaderMaterial
var _mi: MeshInstance3D
var _now := 0.0
var _prof := OS.get_cmdline_user_args().has("--prof")
var _prof_us := 0
var _prof_n := 0
var _prof_traces := 0
var _prof_tex_us := 0
var _prof_samp_us := 0
var _log := OS.get_cmdline_user_args().has("--ceilholo-log")
var _off := OS.get_cmdline_user_args().has("--no-ceilholo")  # (profiling: the before)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	heights.resize(G * G)
	heights.fill(INF)
	_target.resize(G * G)
	_target.fill(INF)
	_img = Image.create(G, G, false, Image.FORMAT_RGF)
	_tex = ImageTexture.create_from_image(_img)
	var half := G / 2
	for j in G:
		for i in G:
			_order.append(Vector2i(i - half, j - half))
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/ceiling_holo.gdshader") as Shader
	_mat.set_shader_parameter(&"hmap", _tex)
	_mat.set_shader_parameter(&"samples", float(G))
	_mat.set_shader_parameter(&"col", RED)
	_mat.set_shader_parameter(&"radius", (G - 1) * SPACING * 0.5 - 20.0)
	_mat.set_shader_parameter(&"anchor_r", ANCHOR_R)
	_mi = MeshInstance3D.new()
	_mi.mesh = _grid_mesh()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var w := (G - 1) * SPACING
	_mi.custom_aabb = AABB(Vector3(-50, -500, -50), Vector3(w + 100, 6000, w + 100))
	_mi.visible = false
	add_child(_mi)


## The flat grid the shader lifts: x, z in metres from the patch corner, UV 0..1 across it.
func _grid_mesh() -> ArrayMesh:
	var n := (G - 1) * SUB + 1
	var w := (G - 1) * SPACING
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var u := Vector2(float(i) / (n - 1), float(j) / (n - 1))
			v.append(Vector3(u.x * w, 0.0, u.y * w))
			uv.append(u)
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _sim() -> bool:
	return training != null and bool(training.sim_ceiling)


func _sim_h() -> float:
	return Training.SIM_CEIL


## Every physics tick from main.gd, after the mission (training sets its sim ceiling there).
## The sky opens (a sortie's nest destroyed: StorySortie on "hunt_done"): the last sheet drawn lifts
## away (LIFT_H m in LIFT_T s, easing in) and fades, wherever the player is: the ceiling going.
const LIFT_T := 4.5
const LIFT_H := 650.0
var _lift_t := -1.0


func open_sky() -> void:
	if _off or _cache.is_empty() or p == null:
		return
	_lift_t = 0.0
	_lift_a = maxf(alpha, 0.75)


var _lift_a := 0.0


func _lift_tick(dt: float) -> void:
	_lift_t += dt
	var k := clampf(_lift_t / LIFT_T, 0.0, 1.0)
	if k >= 1.0:
		_lift_t = -1.0
		alpha = 0.0
		breach = 0.0
		_want = false
		_mi.visible = false
		_mat.set_shader_parameter(&"lift", 0.0)
		return
	alpha = _lift_a * (1.0 - k) * (1.0 - k * 0.3)
	breach = 0.0
	_mi.visible = true
	_mat.set_shader_parameter(&"lift", LIFT_H * k * k)
	_mat.set_shader_parameter(&"fade", alpha)
	_mat.set_shader_parameter(&"breach", 0.0)
	_mat.set_shader_parameter(&"head", Vector3(p.pos.x, p.pos.y + LaserNet.body_top(p.stance), p.pos.z))


func update(dt: float) -> void:
	if _off:
		return
	if _lift_t >= 0.0:
		_lift_tick(dt)
		return
	var t0 := Time.get_ticks_usec()
	_now += dt
	var sim := _sim()
	active = p != null and p.alive and p.phase == "mech" and (sim or lasers.ops_on)
	var margin := lasers.margin
	if not active or is_inf(margin) or is_nan(margin):
		_want = false
		_off_t = 0.0
	elif lasers.level >= 1 or margin < SHOW_MARGIN:
		_want = true
		_off_t = 0.0
	elif margin > HIDE_MARGIN and lasers.level == 0:
		_off_t += dt
		if _off_t >= HIDE_HOLD:
			_want = false
	else:
		_off_t = 0.0
	alpha = move_toward(alpha, 1.0 if _want else 0.0, dt / (0.6 if _want else 1.2))
	breach = move_toward(breach, 1.0 if (_want and margin < 0.0) else 0.0, dt / 0.35)
	var armed := active and (_want or margin < ARM_MARGIN)
	if not armed and alpha <= 0.0:
		if _mi.visible:
			_mi.visible = false
		return
	var ts := Time.get_ticks_usec()
	_sample(sim, dt)
	_prof_samp_us += Time.get_ticks_usec() - ts
	if alpha > 0.0:
		_draw_sheet(dt, sim)
	elif _mi.visible:
		_mi.visible = false
	if _prof:
		_prof_us += Time.get_ticks_usec() - t0
		_prof_n += 1
		if _prof_n >= 120:
			LogBatch.out("PROF ceilholo %.3fms/tick (sample %.3f texture %.3f)  traces %.2f/tick  sites %d/%d  alpha %.2f  cache %d" % [_prof_us / 1000.0 / _prof_n, _prof_samp_us / 1000.0 / _prof_n, _prof_tex_us / 1000.0 / _prof_n, float(_prof_traces) / _prof_n, _sel.size(), lasers.sites.size(), alpha, _cache.size()])
			_prof_us = 0
			_prof_n = 0
			_prof_traces = 0
			_prof_samp_us = 0
			_prof_tex_us = 0


## The Laser-class worth tracing here, worked out a site per tick (each one's ceiling over the
## player, coarse) every SELECT_EVERY seconds: the lowest and any within RELEVANT of it. A nest
## far off counts once (its Laser-class share the sky), and the group LaserNet has behind the
## player's own ceiling right now always counts. Returns the traces it spent.
func _select_step(sig: int, dt: float) -> int:
	var n := lasers.sites.size()
	if sig != _sel_sig or _site_c.size() != n:
		_sel_sig = sig
		_site_c.resize(n)
		_site_c.fill(INF)
		_site_k = 0
		_sel_wait = 0.0
		_sel.clear()  # (indices into the old list: a Laser-class died or a nest merged)
		_sel_pending = true  # (no sampling till the round's done: the sheet holds what it has)
	var spent := 0
	if _site_k >= n:
		_sel_wait -= dt
		if _sel_wait > 0.0:
			_sel_merge_who()
			return 0
		_site_k = 0
	while _site_k < n:
		var i := _site_k
		_site_k += 1
		if _far_twin(i) or not lasers.site_confirmed(i):
			_site_c[i] = INF  # (a twin far off shares the sky; a group nobody has reported draws nothing)
			continue
		_site_c[i] = lasers.site_ceiling(i, p.pos.x, p.pos.z, COARSE)
		spent += 1
		break
	_prof_traces += spent
	if _site_k >= n:
		_sel_wait = SELECT_EVERY
		_sel_pending = false
		var order := []
		for i in n:
			if not is_inf(_site_c[i]):
				order.append(i)
		order.sort_custom(func(a: int, b: int) -> bool: return _site_c[a] < _site_c[b])
		_sel.clear()
		var ops_here := Terrain.height(p.pos.x, p.pos.z) + lasers.ops_ceiling
		for i in order:
			if _site_c[i] > minf(_site_c[order[0]], ops_here) + RELEVANT or _sel.size() >= MAX_SITES:
				break
			_sel.append(i)
	_sel_merge_who()
	return spent


func _sel_merge_who() -> void:
	var who := lasers._track.swho
	if who >= 0 and who < lasers.sites.size() and not _sel.has(who) and lasers.site_confirmed(who):
		_sel.append(who)
	var h := lasers._sites_sig
	for i in _sel:
		h = h * 31 + i + 7
	_sel_hash = h


## A Laser-class far off whose nest-mate (earlier in the list) is within NEST_R: one sky.
func _far_twin(i: int) -> bool:
	var s := lasers.sites[i]
	if Vector2(s.x - p.pos.x, s.z - p.pos.z).length() < NEST_FAR:
		return false
	for j in range(i - 1, -1, -1):  # (backwards: its nest-mates stand next to it in the list, so the first look mostly finds one)
		var o := lasers.sites[j]
		if Vector2(s.x - o.x, s.z - o.z).length() < NEST_R:
			return true
	return false


func _sample(sim: bool, dt: float) -> void:
	var cx := floori(p.pos.x / SPACING + 0.5)
	var cz := floori(p.pos.z / SPACING + 0.5)
	var half := G / 2
	if cx - half != gx0 or cz - half != gz0:
		_shift(cx - half - gx0, cz - half - gz0)
		gx0 = cx - half
		gz0 = cz - half
		_dirty = true
		_retex = true
		_scan_from = 0
		_idle = 0.0
		if _cache.size() > G * G * 3:
			_prune()
	var budget := TRACE_BUDGET
	var sig := 0
	if not sim:
		budget -= _select_step(lasers._sites_sig, dt)
		sig = _sel_hash  # (no confirmed group here: the ops ceiling alone, no traces)
		if _sel_pending:
			return
	_idle -= dt
	if _idle > 0.0:
		return
	var cost := 0 if sim else _sel.size()
	var k := _scan_from
	var looked := 0
	var did := 0
	while looked < _order.size():
		var off: Vector2i = _order[k]
		var cell := Vector2i(cx + off.x, cz + off.y)
		var e = _cache.get(cell)
		if e == null or (not sim and (int(e[3]) != sig or _now - float(e[2]) > REFRESH)):
			if did > 0 and budget < cost and cost > 0:
				break  # (next tick; at least one sample a tick)
			var x := cell.x * SPACING
			var z := cell.y * SPACING
			var ground: float = Terrain.height(x, z) if e == null else float(e[1])
			var raw := INF
			if not sim:
				for i in _sel:
					raw = minf(raw, lasers.site_ceiling(i, x, z, COARSE))
				_prof_traces += _sel.size()
			_cache[cell] = [raw, ground, _now, sig]
			budget -= cost
			did += 1
			_dirty = true
		k = (k + 1) % _order.size()
		looked += 1
		if budget <= 0 and not sim and cost > 0:
			break
	if looked >= _order.size() and did == 0:
		_idle = 0.25  # all fresh: look again in a moment (or as soon as the patch moves)
		_scan_from = 0
	else:
		_scan_from = k


## The patch moved (di, dj) cells: what's drawn moves with the world, not with the patch.
func _shift(di: int, dj: int) -> void:
	var old := heights.duplicate()
	for j in G:
		for i in G:
			var si := i + di
			var sj := j + dj
			heights[j * G + i] = old[sj * G + si] if si >= 0 and sj >= 0 and si < G and sj < G else INF


func _prune() -> void:
	var keep := {}
	var half := G / 2 + 2
	for cell in _cache:
		if absi(cell.x - (gx0 + G / 2)) <= half and absi(cell.y - (gz0 + G / 2)) <= half:
			keep[cell] = _cache[cell]
	_cache = keep


## The sheet's heights from the samples (LaserNet's displayed ceiling: the ops ceiling blended with
## the confirmed dips, the floor with the current posture), eased toward (SETTLE), into the texture
## the shader lifts the grid with; then the per-tick numbers.
func _draw_sheet(dt: float, sim: bool) -> void:
	var top := LaserNet.body_top(p.stance)
	head_y = p.pos.y + top
	_tex_t -= dt
	var near := lasers.near_skim_r > 0.0 or LaserNet.POINT_BLANK_R > 100.0  # (a mod's wider point blank too)  # (THE NEAR FIELD: the floor per cell)
	var fl := LaserNet.floor_feet(top) + top
	if _dirty:
		_dirty = false
		for j in G:
			for i in G:
				var e = _cache.get(Vector2i(gx0 + i, gz0 + j))
				var h := INF
				if e != null:
					var ground := float(e[1])
					if sim:
						h = ground + _sim_h() + top
					elif lasers.ops_on:
						var cfl := lasers.floor_at((gx0 + i) * SPACING, (gz0 + j) * SPACING, top) + top if near else fl
						h = maxf(LaserNet.smin(ground + lasers.ops_ceiling, float(e[0]) + top - LaserNet.sight_top(top)), ground + cfl)  # (THE LORE RULES: the sight is on the torso; the sheet is the top's)
				_target[j * G + i] = h
	_tex_age += dt
	if _settling or _retex or _tex_t <= 0.0 or not _mi.visible:
		var tt := Time.get_ticks_usec()
		var k := 1.0 - exp(-_tex_age / SETTLE) if _mi.visible else 1.0
		_tex_t = 0.1
		_tex_age = 0.0
		_retex = false
		var fallback := lasers.ceiling + top if not is_inf(lasers.ceiling) else head_y + 30.0
		var moved := false
		for j in G:
			for i in G:
				var n := j * G + i
				var want := _target[n]
				var h := heights[n]
				if is_inf(want) or is_inf(h):
					h = want
				else:
					h = lerpf(h, want, k)
				if not moved and not is_inf(h) and absf(h - want) > 0.05:
					moved = true
				heights[n] = h
				_img.set_pixel(i, j, Color(fallback if is_inf(h) else h, 0.0 if is_inf(h) else 1.0, 0.0))
		_settling = moved  # (every tick while it eases, then 10 Hz)
		_tex.update(RenderThread.img(_img))  # (its own copy for a separate render thread: _img is written again next tick)
		position = Vector3(gx0 * SPACING, 0.0, gz0 * SPACING)
		_prof_tex_us += Time.get_ticks_usec() - tt
	# Pin it to the HUD's own (exact) figure where the player is.
	var want := 0.0
	if not is_inf(lasers.ceiling):
		var here := sheet_at(p.pos.x, p.pos.z)
		if not is_inf(here):
			want = clampf(lasers.ceiling + top - here, -20.0, 20.0)
	anchor = lerpf(anchor, want, 1.0 - exp(-6.0 * dt))
	_mi.visible = true
	_mat.set_shader_parameter(&"anchor", anchor)
	_mat.set_shader_parameter(&"fade", alpha)
	_mat.set_shader_parameter(&"breach", breach)
	_mat.set_shader_parameter(&"head", Vector3(p.pos.x, head_y, p.pos.z))
	# Third person (the camera well outside the machine: the chase, high and side views): a clear hole round the TSF.
	var cam := get_viewport().get_camera_3d()
	var outside := cam != null and cam.global_position.distance_to(Game.to_render(Vector3(p.pos.x, head_y, p.pos.z))) > OUTSIDE_M
	clear_k = move_toward(clear_k, 1.0 if outside else 0.0, dt * 3.0)
	_mat.set_shader_parameter(&"clear_k", clear_k)
	if _log and Engine.get_physics_frames() % 30 == 0:
		LogBatch.out("CEILHOLO t %.1f margin %.1f level %d alpha %.2f breach %.2f head %.1f sheet_here %.1f anchor %+.1f sites %d src %d" % [_now, lasers.margin, lasers.level, alpha, breach, head_y, sheet_at(p.pos.x, p.pos.z), anchor, _sel.size(), lasers.ceil_src])


## The sheet's height at (x, z) from the samples (bilinear), INF off the patch or where none.
func sheet_at(x: float, z: float) -> float:
	var fx := x / SPACING - gx0
	var fz := z / SPACING - gz0
	if fx < 0.0 or fz < 0.0 or fx > G - 1 or fz > G - 1:
		return INF
	var i := mini(int(fx), G - 2)
	var j := mini(int(fz), G - 2)
	var a := heights[j * G + i]
	var b := heights[j * G + i + 1]
	var c := heights[(j + 1) * G + i]
	var d := heights[(j + 1) * G + i + 1]
	if is_inf(a) or is_inf(b) or is_inf(c) or is_inf(d):
		return INF
	return lerpf(lerpf(a, b, fx - i), lerpf(c, d, fx - i), fz - j)
