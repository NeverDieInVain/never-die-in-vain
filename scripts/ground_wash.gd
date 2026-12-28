class_name GroundWash
extends Node3D
## GROUND WASH: what the jump units do to the ground under a TSF, and the ground rushing past at speed.
## The Developer: "exhaust plumes for when hovering very close to the ground, some dirt kicked up /
## back draft effect visible from the cockpit to visually cue the player they are in hover mode, not
## walking." On the units within ~15 m of the ground (hovering, NOE, skimming on boost), the downwash
## kicks up a ring of dust and flung grass, earth or spray (by the zone map: GPU) racing out from
## under the machine, scours a flattened patch with streaks of dust running out over it, and at speed
## leaves a long wake of it behind; on the legs, nothing (the plumes are out). Strongest close to the
## ground, gone by WASH_TOP. Every TSF in the sortie gets it (yours, the AI wing, other players'
## machines, from their replicated state: nothing new on the network), and a contact shadow under
## it (the dark smudge of a machine standing on, or hovering low over, the ground), which with the
## TSFs' own contact shading (shaders/mech.gdshader, tsf_ground) seats them in the scene.
##
## Plus SPEED FX's near-ground rush (Game.GFX "speedfx"): low and fast, grass, leaves and grit
## streaking past in the first metres over the ground (shaders/ground_rush.gdshader).
##
## Cost: three draws per view (the sheets: one MultiMesh, an instance a machine; the puffs and flecks:
## one MultiMesh of PUFFS; the rush: one MultiMesh of RUSH), all animated on the GPU. The CPU per
## frame: one terrain height a machine, its sheet's transform, and a few new puffs a second (each one
## terrain height and two MultiMesh writes). Lives in the world viewport, in render space, so every
## sensor feed sees it. Driven by SpeedFx.update.

const PUFFS := 320
const SHEETS := 16
const RUSH := 1400
const RUSH_BOX := 150.0  # (from a TSF's eye ~20 m up, the ground in view starts ~35 m out)
const WASH_TOP := 28.0  # m over the ground: the downwash reaches no further (was 15: at the terrain assist's usual 14 m it was all but gone, the Developer's playtest 2026-11-21: "no ground wash effect for some reason")
const WASH_FULL := 6.0  # m: full strength under this (was 3)
const FAR := 900.0  # m from the camera: past this no wash (a speck), the contact shadow to SHEET_FAR
const SHEET_FAR := 1400.0

## Off for A/B benches and grabs (MissionStyle's gwash_on / gwash_off), and --gwash=off.
static var enabled := not "--gwash=off" in OS.get_cmdline_user_args()
## Spawn rate scale (the graphics page's PARTICLES).
static var rate_k := 1.0

var main
var fx_k := 0.6  # SPEED FX: 0 OFF, 0.6 SUBTLE, 1 STRONG (the rush)

var _puff_mm: MultiMesh
var _puff_mat: ShaderMaterial
var _pf_next := 0
var _sheet_mm: MultiMesh
var _sheet_mat: ShaderMaterial
var _rush_mat: ShaderMaterial
var _rush_mi: MultiMeshInstance3D
var _nodes: Array[GeometryInstance3D] = []
var _acc := {}  # mech -> fractional puffs owed
var _water := {}  # mech -> Vector3(when looked up, over the sea, over water)
var _sand := {}  # mech -> the beach's sand under it (0..1, looked up with _water): more and bigger billows
var _landed_on := false  # (the player's touchdowns: a burst)
var _t := 0.0
var _tint_t := 0.0
var _rng := RandomNumberGenerator.new()
## The player's own wash this frame (0..1) and height: the cockpit's buffeting reads it.
var player_wash := 0.0
var player_agl := 99.0
var _log := "--washlog" in OS.get_cmdline_user_args()
var _log_t := 0.0


func setup(m) -> void:
	main = m
	add_to_group(&"ground_wash")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var noise: Texture2D = load("res://assets/tsf/armour_noise.png")
	var huge := AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))

	# The sheets: a 2 m plane cut 24 x 24 (draped on the terrain in the shader).
	_sheet_mm = MultiMesh.new()
	_sheet_mm.transform_format = MultiMesh.TRANSFORM_3D
	_sheet_mm.use_custom_data = true
	var pl := PlaneMesh.new()
	pl.size = Vector2(2, 2)
	pl.subdivide_width = 23
	pl.subdivide_depth = 23
	_sheet_mm.mesh = pl
	_sheet_mm.instance_count = SHEETS
	_sheet_mm.visible_instance_count = 0
	_sheet_mat = ShaderMaterial.new()
	_sheet_mat.shader = load("res://shaders/ground_wash_sheet.gdshader")
	_sheet_mat.set_shader_parameter("noise_tex", noise)
	_sheet_mat.render_priority = -1  # (under the puffs)
	_nodes.append(_mmi(_sheet_mm, _sheet_mat, huge))

	# Puffs and flecks.
	_puff_mm = MultiMesh.new()
	_puff_mm.transform_format = MultiMesh.TRANSFORM_3D
	_puff_mm.use_colors = true
	_puff_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_puff_mm.mesh = q
	_puff_mm.instance_count = PUFFS
	for i in PUFFS:
		_puff_mm.set_instance_custom_data(i, Color(0, 0, 0, -1000.0))  # long dead
	_puff_mat = ShaderMaterial.new()
	_puff_mat.shader = load("res://shaders/ground_wash_puff.gdshader")
	_puff_mat.set_shader_parameter("dot", BetaMeshes.soft_dot())
	_puff_mat.set_shader_parameter("noise_tex", noise)
	_nodes.append(_mmi(_puff_mm, _puff_mat, huge))

	# The rush: a fixed scatter in a box, wrapped round the camera on the GPU.
	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	var rq := QuadMesh.new()
	rq.size = Vector2.ONE
	rmm.mesh = rq
	rmm.instance_count = RUSH
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in RUSH:
		rmm.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf(), rng.randf(), rng.randf()) * RUSH_BOX))
	_rush_mat = ShaderMaterial.new()
	_rush_mat.shader = load("res://shaders/ground_rush.gdshader")
	_rush_mat.set_shader_parameter("box", RUSH_BOX)
	_rush_mi = _mmi(rmm, _rush_mat, huge)
	_rush_mi.visible = false
	_nodes.append(_rush_mi)
	# The TSFs' own contact shading and low ambient occlusion (shaders/mech.gdshader): on in a sortie.
	RenderingServer.global_shader_parameter_set(&"tsf_ground", Vector4(1.0, 1.0, 0.0, 0.0) if enabled else Vector4.ZERO)


func _mmi(mm: MultiMesh, mat: Material, aabb: AABB) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = aabb
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = mat
	add_child(mi)
	return mi


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"tsf_ground", Vector4.ZERO)


## A/B live (benches, grabs): everything here and the TSFs' contact shading on or off.
func set_enabled(on: bool) -> void:
	enabled = on
	for n in _nodes:  # (right away: the grabs switch it paused)
		n.visible = on and (n != _rush_mi or float(_rush_mat.get_shader_parameter("alpha")) > 0.005)
	RenderingServer.global_shader_parameter_set(&"tsf_ground", Vector4(1.0, 1.0, 0.0, 0.0) if on else Vector4.ZERO)


## Each frame (SpeedFx.update). cam_pos: the drawing camera (render space).
func update(dt: float, cam_pos: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_update(dt, cam_pos)
	_us += Time.get_ticks_usec() - t0
	_frames += 1
	if _log:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 1.0
			LogBatch.out("WASH t=%.1f sheets %d  player wash %.2f agl %.1f  speed %.0f  rush %.2f  cpu %.1f us/frame" % [_t, _sheet_mm.visible_instance_count, player_wash, player_agl, main.player.vel.length(), float(_rush_mat.get_shader_parameter("alpha")), float(_us) / maxf(_frames, 1)])
			_us = 0
			_frames = 0

var _us := 0
var _frames := 0


func _update(dt: float, cam_pos: Vector3) -> void:
	_t += dt
	if not enabled:
		for n in _nodes:
			n.visible = false
		player_wash = 0.0
		return
	if not _nodes[0].visible:
		_nodes[0].visible = true
		_nodes[1].visible = true
	_tint_t -= dt
	if _tint_t <= 0.0 and main.sun:
		_tint_t = 0.5
		var s: DirectionalLight3D = main.sun
		var tint := Color(1, 1, 1).lerp(s.light_color, 0.5) * clampf(0.55 + 0.4 * s.light_energy, 0.45, 1.1)
		for mat in [_sheet_mat, _puff_mat, _rush_mat]:
			mat.set_shader_parameter("sun_tint", Vector3(tint.r, tint.g, tint.b))
	var p: PilotMech = main.player
	if p != null and is_instance_valid(p) and not p.landed.is_connected(_on_landed):
		p.landed.connect(_on_landed)
	var mechs: Array = [p]
	mechs.append_array(Game.wing)
	var n := 0
	player_wash = 0.0
	for m in mechs:
		if n >= SHEETS:
			break
		if m == null or not is_instance_valid(m) or not m.alive or m.phase != "mech":
			continue
		var model: MechModel = main.player_model if m == p else m.model
		if model == null or not is_instance_valid(model) or model.blown:
			continue
		var rp: Vector3 = model.global_position  # render space, as drawn (smoothed)
		var d := rp.distance_to(cam_pos)
		if d > SHEET_FAR:
			continue
		var wp := rp + Game.origin
		# The height over the ground: the machine's own (it has measured it already this tick: no
		# terrain query here), else the terrain's.
		var agl: float = m.agl  # (PilotMech, Wingman, RemotePilot all keep it)
		var g := wp.y - agl
		var vel: Vector3 = m.vel
		var hs := Vector2(vel.x, vel.z).length()
		# On the units: the model's own plume state (out on the legs, lit in the air or skimming).
		var jets: float = model._flame_k * (0.55 + 0.45 * clampf(model.throttle, 0.0, 1.0))
		if model.fallen:
			jets = 0.0
		var boost: bool = m == p and p.boosting
		var low := 1.0 - smoothstep(WASH_FULL, WASH_TOP, agl)
		var wash := jets * low * (1.15 if boost else 1.0) if d < FAR else 0.0
		if wash > 0.0 and (SeawallSite.tunnel_at(wp.x, wp.z, wp.y) > -INF or DriftCavern.floor_at(wp.x, wp.z, wp.y) > -INF):
			wash = 0.0  # (THE SEAWALL's launch tubes: bare concrete, no ground to kick up; the Developer 2026-11-09, "the smoke effect / dust looks weird")
		var contact := (1.0 - smoothstep(0.5, 18.0, agl)) * (0.6 if model.fallen else 1.0)
		if m == p:
			player_wash = wash
			player_agl = agl
		if contact < 0.01 and wash < 0.01:
			continue
		var stretch := smoothstep(20.0, 140.0, hs)
		var back: Vector3
		if hs > 4.0:
			back = Vector3(-vel.x, 0.0, -vel.z) / hs
		else:
			back = model.global_basis.z
			back.y = 0.0
			back = back.normalized() if back.length() > 0.1 else Vector3.BACK
		var right := Vector3.UP.cross(back).normalized()
		var rad := 9.0 + 27.0 * minf(wash, 1.0)  # m: the contact shadow alone needs ~8
		var glow := wash * (1.0 - smoothstep(2.0, 9.0, agl)) * (0.6 + 0.4 * clampf(model.throttle, 0.0, 1.0)) * (1.0 - stretch)
		_sheet_mm.set_instance_transform(n, Transform3D(Basis(right * rad, Vector3.UP, back * rad), Vector3(rp.x, rp.y - agl, rp.z)))
		_sheet_mm.set_instance_custom_data(n, Color(contact, minf(wash, 1.0), glow, stretch))
		n += 1
		if wash > 0.02:
			_spawn(m, wp, g, vel, hs, wash, stretch, boost, m == p, dt, d)
	_sheet_mm.visible_instance_count = n
	_sheet_mat.set_shader_parameter("now", _t)
	_puff_mat.set_shader_parameter("now", _t)
	_puff_mat.set_shader_parameter("origin", Game.origin)
	_rush(p)



## New puffs and flecks for one machine: hovering a ring blown out from under it; moving, a wake
## left behind (world-fixed, so it trails out as the machine flies on).
func _spawn(m, wp: Vector3, g: float, vel: Vector3, hs: float, wash: float, stretch: float, boost: bool, mine: bool, dt: float, d: float) -> void:
	var far_k := 1.0 - smoothstep(250.0, FAR, d)
	# (SAND, the Developer 2026-11-13: "puffs of sand if landing or flying low": loose dry sand goes up in clouds: more of them,
	# bigger and lasting longer, the beach's own colour in the shaders)
	var sand: float = _sand.get(m, 0.0)
	var rate := wash * (70.0 if mine else 24.0) * rate_k * (0.35 + 0.65 * far_k) * (1.0 + 1.0 * stretch) * (1.25 if boost else 1.0) * (1.0 + 1.3 * sand)
	var acc: float = _acc.get(m, 0.0) + rate * dt
	if acc < 1.0:
		_acc[m] = acc
		return
	var fwd := Vector3(vel.x, 0.0, vel.z) / hs if hs > 4.0 else -Vector3.BACK
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	# Over water? (looked up a few times a second a machine: the sea isn't in the zone map, the shader's told)
	var wc: Vector3 = _water.get(m, Vector3(-1.0, 0.0, 0.0))
	if _t - wc.x > 0.25:
		var sea_ := Terrain.water_depth(wp.x, wp.z) > 0.3
		wc = Vector3(_t, 1.0 if sea_ else 0.0, 1.0 if (sea_ or Terrain.zone_at(wp.x, wp.z).b > 0.5) else 0.0)
		_water[m] = wc
		_sand[m] = 0.0 if sea_ else Terrain.sand_at(wp.x, wp.z)
	var sea := wc.y > 0.5
	var water := wc.z > 0.5
	while acc >= 1.0:
		acc -= 1.0
		var moving := _rng.randf() < stretch
		var fleck := _rng.randf() < (0.22 if water else 0.4) * (0.6 if moving else 1.0) and d < 400.0
		var at: Vector3
		var v: Vector3
		if moving:
			var lat := _rng.randf_range(-1.0, 1.0)
			at = wp - fwd * _rng.randf_range(-2.0, 8.0) + side * lat * 7.0
			v = vel * 0.45 + side * signf(lat) * _rng.randf_range(8.0, 22.0) + Vector3(0, _rng.randf_range(3.0, 8.0), 0)  # (the air dragged along: it lingers in view)
		else:
			var a := _rng.randf() * TAU
			var dir := Vector3(cos(a), 0.0, sin(a))
			at = wp + dir * _rng.randf_range(3.0, 9.0)
			v = dir * _rng.randf_range(30.0, 50.0) * (0.6 + 0.4 * minf(wash, 1.0)) + vel * 0.5 + Vector3(0, _rng.randf_range(7.0, 15.0) * (0.6 + 0.4 * minf(wash, 1.0)), 0)
		at.y = g + (0.4 if fleck else 1.2)  # (the ground under the machine: a billow metres wide hides a slope)
		var i := _pf_next
		_pf_next = (_pf_next + 1) % PUFFS  # the oldest is recycled
		var sz: float
		var life: float
		var drag: float
		if fleck:
			sz = _rng.randf_range(0.4, 0.9)
			life = _rng.randf_range(0.8, 1.3)
			drag = 0.25  # (x4 in the shader: 1 /s)
			v = v * 1.2 + Vector3(0, _rng.randf_range(8.0, 16.0), 0)
		else:
			sz = _rng.randf_range(3.5, 6.0) * (1.0 + 0.6 * stretch) * (1.0 + 0.25 * float(boost)) * (1.0 + 0.45 * sand)
			life = _rng.randf_range(1.6, 2.6) * (1.0 - 0.25 * stretch) * (1.0 + 0.35 * sand)
			drag = 0.3  # (x4 in the shader: 1.2 /s, a billow carried out ~30 m and slowing)
		_puff_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz, life, sz)), at))
		_puff_mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, _t))
		var alpha := _rng.randf_range(0.85, 1.0) if fleck else minf(_rng.randf_range(0.5, 0.72) * (0.6 + 0.4 * minf(wash, 1.0)) * (1.0 + 0.3 * sand), 0.95)
		_puff_mm.set_instance_color(i, Color(_rng.randf_range(0.85, 1.1), (1.0 if fleck else 0.0) + (2.0 if sea else 0.0), drag, alpha))
	_acc[m] = acc


## A touchdown (the player's, PilotMech.landed: the vertical speed it hit at): a ring of dust and grit blown out from the feet,
## bigger with the impact, a cloud of it on sand.
func _on_landed(impact: float) -> void:
	var p: PilotMech = main.player if main != null else null
	if p == null or not is_instance_valid(p) or not p.alive or impact < 2.5 or not _nodes[0].visible:
		return
	var wp: Vector3 = p.pos
	if Terrain.water_depth(wp.x, wp.z) > 0.3:
		return
	var sand := Terrain.sand_at(wp.x, wp.z)
	var g := Terrain.height(wp.x, wp.z)
	var n := int(clampf(impact * 1.6, 6.0, 26.0) * (1.0 + 0.8 * sand) * rate_k)
	for k in n:
		var a := _rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var fleck := _rng.randf() < 0.3
		var at := wp + dir * _rng.randf_range(1.5, 5.0)
		at.y = g + (0.4 if fleck else 0.9)
		var v := dir * _rng.randf_range(10.0, 22.0) * clampf(impact / 10.0, 0.6, 1.6) + Vector3(0, _rng.randf_range(2.0, 6.0) + (6.0 if fleck else 0.0), 0)
		var i := _pf_next
		_pf_next = (_pf_next + 1) % PUFFS
		var sz := _rng.randf_range(0.4, 0.8) if fleck else _rng.randf_range(3.0, 5.5) * (1.0 + 0.5 * sand)
		var life := _rng.randf_range(0.7, 1.1) if fleck else _rng.randf_range(1.8, 3.0) * (1.0 + 0.4 * sand)
		_puff_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz, life, sz)), at))
		_puff_mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, _t))
		_puff_mm.set_instance_color(i, Color(_rng.randf_range(0.9, 1.1), 1.0 if fleck else 0.0, 0.3, _rng.randf_range(0.85, 1.0) if fleck else _rng.randf_range(0.55, 0.8)))


## SPEED FX's near-ground rush: on with SPEED FX, low (under ~16 m) and fast (from ~200 km/h).
func _rush(p: PilotMech) -> void:
	var on: bool = fx_k > 0.0 and p.phase == "mech" and p.alive and SeawallSite.tunnel_at(p.pos.x, p.pos.z, p.pos.y) == -INF and DriftCavern.floor_at(p.pos.x, p.pos.z, p.pos.y) == -INF
	var k := 0.0
	if on:
		var sp := p.vel.length()
		k = fx_k * (1.0 - smoothstep(5.0, 16.0, player_agl)) * smoothstep(55.0, 150.0, sp)
		if k > 0.005:
			var wind := p.vel / maxf(sp, 0.01)
			_rush_mat.set_shader_parameter("wind_dir", wind)
			var o := Game.origin
			_rush_mat.set_shader_parameter("orig_mod", Vector2(fposmod(o.x, RUSH_BOX), fposmod(o.z, RUSH_BOX)))
			_rush_mat.set_shader_parameter("len", 0.8 + sp * 0.022)
			_rush_mat.set_shader_parameter("alpha", clampf(k, 0.0, 1.0) * 0.95)
	_rush_mi.visible = k > 0.005
	if not _rush_mi.visible:
		_rush_mat.set_shader_parameter("alpha", 0.0)
