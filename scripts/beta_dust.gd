class_name BetaDust
extends Node3D
## Destroyers at a charge kick up the ground (and a smaller puff at each foot at a walk or trot;
## a running Grappler-class's feet a low puff each, footfall_g): a burst of dust where each foot comes down and a
## plume dragged out behind, so a charging herd raises a wall of it (and a Destroyer that brakes
## or turns lets it settle). Above DUST_K of top speed only, thicker the faster.
##
## One MultiMesh ring of soft puffs, animated on the GPU from their spawn data (SpeedFx's
## jet-wash shader, reused): the CPU only writes the new ones, the oldest is recycled, and the
## spawn rate has a global cap however many charge at once. Fed by BetaFootfalls (the same pass
## over the swarm: the fast Destroyers, and the tracked ones' footfalls), so there's no scan of
## its own. Tinted by the ground (the zone map: farmland soil, forest litter, river spray).
## Lives in the world viewport (render space) like SpeedFx, so every sensor feed sees it.
## --nobetadust: off (A/B).

const PUFFS := 320  # (192 before the herds' dust: the extra slots are only ever filled on PARTICLES FULL)
const DUST_K := 0.62  # of a Destroyer's top speed: below this, no dust
const D_TOP := 56.0
const MAX_RATE := 48.0  # puffs a second, all of them together (x rate_k)
static var rate_k := 1.0  # the graphics page's PARTICLES (main.gd)
const FAR_M := 650.0  # past this, fewer, bigger puffs (it reads as one cloud at range anyway)

var _mm: MultiMesh
var _mat: ShaderMaterial
var _next := 0
var _t := 0.0
var _acc := 0.0  # global spawn budget (puffs owed)
var _owed := {}  # creature id -> fractional plume puffs owed
var _off := OS.get_cmdline_user_args().has("--nobetadust")
var spawned := 0  # (stats: --footlog)
## PARTICLES FULL (the Developer 2026-11-11, battle effects pass 2): the herds kick the ground up too. Four times a second,
## formations rolling over the ground raise dust along their rear by their size and speed, and the small BETA running
## loose (Tank-, Soldier- and Warrior-class out of the herd: Swarm._active) are binned into HERD_CELL cells, a cell of
## HERD_MIN or more running raising one puff (two past HERD_BIG) where they are, bigger the more of them; never one per
## creature, at most HERD_RATE puffs a second (x PARTICLES), at most HERD_SCAN of the loose ones looked at a pass.
## And every puff soft where it meets the ground (soft contact: DefenceFx.SOFT_FN). Below FULL none of this.
const HERD_DT := 0.25
const HERD_RATE := 28.0
const HERD_CELL := 45.0
const HERD_MIN := 3
const HERD_BIG := 10
const HERD_SCAN := 700
const HERD_RUN := 6.0  # m/s: running
const HERD_FAR := 2500.0
const DefenceFxS := preload("res://scripts/defence_fx.gd")
var _herd_t := 0.0
var _hacc := 0.0
var _last := {}  # loose creature id -> where it was the last pass
var _scan := 0
var _plain: Shader
var _soft: Shader
var _rich := -1


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _off:
		return
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_mm.mesh = q
	_mm.instance_count = PUFFS
	for i in PUFFS:
		_mm.set_instance_custom_data(i, Color(0, 0, 0, -1000.0))  # long dead
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = SpeedFx.PUFF_SHADER
	_plain = sh
	_soft = _soft_shader(SpeedFx.PUFF_SHADER)
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("dot", BetaMeshes.soft_dot())
	mi.material_override = _mat
	add_child(mi)


## The puff shader soft where it meets the ground (null if SpeedFx's shader no longer reads as expected: the plain one then).
static func _soft_shader(code: String) -> Shader:
	var c := DefenceFxS.soft_code(code)
	var reps := [["varying vec4 v_col;", "varying vec4 v_col;\nvarying float v_s;\nuniform sampler2D depth_tex : hint_depth_texture, filter_nearest;"],
		["	MODELVIEW_MATRIX = VIEW_MATRIX * bb;", "	MODELVIEW_MATRIX = VIEW_MATRIX * bb;\n	v_s = s;"],
		["texture(dot, UV).a;", "texture(dot, UV).a;\n	ALPHA *= soft_fade(texture(depth_tex, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z, v_s);"]]
	for r in reps:
		if c.count(r[0]) != 1:
			return null
		c = c.replace(r[0], r[1])
	var sh := Shader.new()
	sh.code = c
	return sh


## Every frame: the plumes behind the fast ones (fast: Destroyers over DUST_K, from the last
## pass; v their speeds then).
func feed(fast: Array, v: PackedFloat32Array, dt: float) -> void:
	if _off:
		return
	_t += dt
	_acc = minf(_acc + MAX_RATE * rate_k * dt, 12.0)
	var me: Vector3 = Game.player.pos if Game.player != null else Vector3.ZERO
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var pa := Swarm._cur._pos
	for i in fast.size():
		var c: Dictionary = fast[i]
		var id: int = c["id"]
		if al[id] == 0:
			continue
		var k := clampf((v[i] / D_TOP - DUST_K) / (1.0 - DUST_K), 0.0, 1.0)
		var pos: Vector3 = pa[id]
		var far := Vector2(pos.x - me.x, pos.z - me.z).length() > FAR_M
		var owed: float = _owed.get(id, randf()) + (0.25 + k) * (2.0 if far else 4.5) * dt
		while owed >= 1.0 and _acc >= 1.0:
			owed -= 1.0
			_acc -= 1.0
			var yaw: float = Swarm.byaw(c)
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var side := Vector3(-fwd.z, 0, fwd.x)
			var lat := randf_range(-1.0, 1.0)
			var at := pos - fwd * randf_range(10.0, 22.0) + side * lat * 9.0
			var sz := randf_range(8.0, 13.0) * (1.6 if far else 1.0)
			var drift := fwd * v[i] * randf_range(0.1, 0.25) + side * lat * randf_range(2.0, 5.0) + Vector3(0, randf_range(3.0, 6.0), 0)
			_spawn(at, sz, randf_range(2.4, 3.4), drift, (0.3 + 0.25 * k) * (1.2 if far else 1.0))
		_owed[id] = minf(owed, 3.0)
	if _owed.size() > 64:
		_owed.clear()  # (stale ids: they fill back up next frame)
	var r := int(DefenceFxS.rich())
	if r != _rich:
		_rich = r
		_mat.shader = _soft if r == 1 and _soft != null else _plain
	if r == 1:
		_hacc = minf(_hacc + HERD_RATE * rate_k * dt, 10.0)
		_herd_t += dt
		if _herd_t >= HERD_DT:
			_herds(_herd_t)
			_herd_t = 0.0
	_mat.set_shader_parameter("now", _t)
	_mat.set_shader_parameter("origin", Game.origin)


## A tracked Destroyer's foot coming down (BetaFootfalls): a burst at that foot (0/1 the front
## pair, 2/3 the hind), at speed only.
func footfall(c: Dictionary, v: float, foot: int, six := false) -> void:
	if _off:
		return
	var k := clampf((v / D_TOP - DUST_K) / (1.0 - DUST_K), 0.0, 1.0)
	if _acc < 1.0 or v < 5.0:
		return
	var yaw: float = Swarm.byaw(c)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3(-fwd.z, 0, fwd.x)
	var pos: Vector3 = Swarm.bpos(c)
	var along := 7.0 if foot < 2 else -8.0
	if six:  # (the hexapod's feet: FL FR, ML MR, HL HR; the front pair planted under its prow)
		along = [14.0, -1.0, -12.0][mini(foot / 2, 2)]
	if k <= 0.0:
		# (a walk or trot: a smaller puff where that foot lands, one side, thinner the slower)
		var w := clampf(v / (D_TOP * DUST_K), 0.0, 1.0)
		var s1 := -1.0 if foot % 2 == 0 else 1.0
		_acc -= 1.0
		var at1 := pos + fwd * along + side * s1 * randf_range(8.5, 10.5)
		_spawn(at1, randf_range(3.0, 4.5) * (0.7 + 0.5 * w), randf_range(1.2, 1.8), side * s1 * randf_range(1.5, 3.5) + Vector3(0, 1.5, 0), 0.18 + 0.16 * w)
		return
	for n in 2:
		var s := -1.0 if n == 0 else 1.0
		_acc -= 1.0
		var at := pos + fwd * (along + randf_range(-2.0, 2.0)) + side * s * randf_range(8.0, 10.5)
		var drift := side * s * randf_range(4.0, 9.0) + fwd * v * 0.12 + Vector3(0, randf_range(2.0, 4.0), 0)
		_spawn(at, randf_range(4.5, 7.0), randf_range(1.6, 2.4), drift, 0.38 + 0.25 * k)


## A tracked Grappler-class's foot coming down (BetaFootfalls; foot 0..5, three a side): a low
## puff of dirt kicked out at it, at a run only.
func footfall_g(c: Dictionary, v: float, foot: int) -> void:
	if _off or _acc < 1.0 or v < 8.0:
		return
	var yaw: float = Swarm.byaw(c)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3(-fwd.z, 0, fwd.x)
	var s1 := -1.0 if foot % 2 == 0 else 1.0
	var along := 1.4 - float(foot >> 1) * 2.6  # (BetaMeshes: its feet at z -1.4 .. +3.2, x +-8.6)
	_acc -= 1.0
	var at: Vector3 = Swarm.bpos(c) + fwd * along + side * s1 * 8.6
	var k := clampf(v / 26.0, 0.0, 1.0)
	_spawn(at, randf_range(2.5, 4.0) * (0.8 + 0.4 * k), randf_range(1.0, 1.6), side * s1 * randf_range(1.0, 3.0) + Vector3(0, 1.4, 0), 0.2 + 0.18 * k)


## (rich) The herds' dust, a pass (see HERD_*). dt: since the last pass.
func _herds(dt: float) -> void:
	var sw = Game.swarm
	if sw == null or _hacc < 1.0:
		return
	var cam := ShellImpact.cam_pos()
	# Formations rolling on: dust along the back of the herd, by its size and its speed
	for b: Dictionary in sw.blobs:
		if _hacc < 1.0:
			return
		if b.get("engaged", false):
			continue
		var bv: Vector3 = b["vel"]
		var v := Vector2(bv.x, bv.z).length()
		var n: int = (b["creatures"] as Array).size()
		if v < 3.0 or n < 6:
			continue
		var bp: Vector3 = b["pos"]
		var d := Vector2(bp.x - cam.x, bp.z - cam.z).length()
		if d > HERD_FAR:
			continue
		var fwd := Vector3(bv.x, 0.0, bv.z) / v
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		var rx := float(b["rx"])
		var rz := float(b["rz"])
		var k := clampf(sqrt(float(n)) / 12.0, 0.2, 1.0) * clampf(v / 10.0, 0.4, 1.2)
		for j in clampi(int(round(1.0 + 2.5 * k)), 1, 4):
			if _hacc < 1.0:
				return
			_hacc -= 1.0
			var at := bp - fwd * rz * randf_range(0.3, 0.8) + side * rx * randf_range(-0.8, 0.8)
			var sz := clampf(maxf(rx, rz) * 0.3, 12.0, 34.0) * (1.4 if d > FAR_M else 1.0)
			_spawn(at, sz, randf_range(3.6, 5.0), -fwd * v * 0.2 + Vector3(0, randf_range(1.5, 3.0), 0), 0.3 + 0.15 * k)
	# The loose ones running: binned, a puff a busy cell
	var act: Array = sw._active
	var na := act.size()
	if na == 0:
		return
	var cells := {}
	var seen := {}
	var m := mini(na, HERD_SCAN)
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var fl := Swarm._cur._fl
	var kk := Swarm._cur._ki
	var pa := Swarm._cur._pos
	for q in m:
		var c: Dictionary = act[(_scan + q) % na]
		var id: int = c["id"]
		if al[id] == 0 or (fl[id] & (Swarm.F_LATCHED | Swarm.F_AIR)) != 0:
			continue
		var k: int = kk[id]
		if k != Swarm.K_TANK and k != Swarm.K_WARRIOR:  # (kind "soldier" is no longer a kind)
			continue
		var p: Vector3 = pa[id]
		seen[id] = p
		if not _last.has(id):
			continue
		var lp: Vector3 = _last[id]
		if Vector2(p.x - lp.x, p.z - lp.z).length() < HERD_RUN * dt:
			continue
		var key := Vector2i(floori(p.x / HERD_CELL), floori(p.z / HERD_CELL))
		var e: Array = cells.get(key, [0, Vector3.ZERO, Vector3.ZERO])
		e[0] += 1
		e[1] += p
		e[2] += p - lp
		cells[key] = e
	_scan = (_scan + m) % na
	_last = seen
	for key in cells:
		var e: Array = cells[key]
		var n: int = e[0]
		if n < HERD_MIN:
			continue
		var at: Vector3 = (e[1] as Vector3) / n
		var d := Vector2(at.x - cam.x, at.z - cam.z).length()
		if d > HERD_FAR:
			continue
		var mv: Vector3 = (e[2] as Vector3) / n
		var back := -Vector3(mv.x, 0.0, mv.z).normalized()
		for j in (2 if n >= HERD_BIG else 1):
			if _hacc < 1.0:
				return
			_hacc -= 1.0
			var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * HERD_CELL * 0.3
			var sz := clampf(7.0 + sqrt(float(n)) * 3.0, 9.0, 26.0) * (1.4 if d > FAR_M else 1.0)
			_spawn(at + o + back * 6.0, sz, randf_range(2.8, 4.0), back * randf_range(2.0, 5.0) + Vector3(0, randf_range(1.5, 3.0), 0), clampf(0.24 + n * 0.02, 0.26, 0.46))


func _spawn(at: Vector3, size: float, life: float, drift: Vector3, alpha: float) -> void:
	if Game.player != null and Vector2(at.x - Game.player.pos.x, at.z - Game.player.pos.z).length_squared() < 30.0 * 30.0:
		return  # (right on the sensor head it's only screen-filling overdraw)
	at.y = Terrain.height(at.x, at.z) + size * 0.35
	var i := _next
	_next = (_next + 1) % PUFFS
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, life, size)), at))
	_mm.set_instance_custom_data(i, Color(drift.x, drift.y, drift.z, _t))
	var zm := Terrain.zone_at(at.x, at.z)  # (black on the corridor: plain dust)
	var col := Color(0.47, 0.4, 0.31)
	col = col.lerp(Color(0.43, 0.35, 0.26), zm.g * 0.8)  # ploughed soil
	col = col.lerp(Color(0.37, 0.36, 0.31), zm.a * 0.6)  # forest litter
	col = col.lerp(Color(0.78, 0.8, 0.82), zm.b)  # river spray
	var shade := randf_range(0.88, 1.08)
	_mm.set_instance_color(i, Color(col.r * shade, col.g * shade, col.b * shade, alpha))
	spawned += 1
