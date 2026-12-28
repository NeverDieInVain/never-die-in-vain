class_name TsfDebris
extends Node3D
## A TSF BLOWN APART. A self-destruct doesn't leave a machine standing dark: the blast (Bombing's
## fireball, shockwave and smoke) tears it into pieces. breakup() takes the machine's own parts as
## they're drawn that moment (MechModel's merged part meshes: the torso shell, the hips, the limbs,
## the jump units, the head; the rifles) and throws them out of the fireball on arcs, tumbling,
## with a spray of small scorched fragments; the Tank-class clinging to the hull are flung off it
## dead (limp, as the swarm's own tumbling dead: the cling shader's limp mode). The model itself
## then draws nothing (MechModel.blow_apart). Everything lands, bounces once or twice and lies
## there scorched (and burning a while), the wreck's field, then sinks away after LIE_S.
##
## Cheap: two fixed pools of MeshInstance3D made once (no shadows), one Piece each; only the
## pieces in flight or sinking are stepped; nothing allocates per blast but the pool's state. The
## breakup is seeded from the blast (where, whose), so every machine throws the same pieces the
## same way (the blast itself is the host's / the detonating machine's "blast" event: Net.send_fx,
## LastResort.blast on every machine): nothing new on the wire.
##
## The mission's one (inst) lives under Game.world_root: its local frame is world coordinates.
## FlightReplay keeps one of its own in the replay's world (follow_origin: it sits at -Game.origin,
## so its local frame is world coordinates too), stepped by the replay's own clock (manual).
## on_blast() is LastResort.blast's hook: the FLIGHT RECORDER's self-destruct event, then this.

const ARMOUR_N := 72  # pooled armour pieces (a few machines' worth at once)
const FLESH_N := 48  # pooled bodies and gibs (flung clingers, blasted Soldier-class)
const PARTS_MAX := 16  # a machine's biggest parts that fly
const CHUNKS := 12  # small scorched fragments with them
const LIE_S := 45.0  # fragments lie this long (the wreck's field), then sink away
const SINK_S := 4.0
const G := 26.0  # m/s2 (heavy armour: it comes down hard)
const BURN_S := 9.0  # the big pieces smoke this long after they land (the mission's)

static var inst: TsfDebris  # the mission's (under Game.world_root)
static var _limp_mat: ShaderMaterial
static var _chunk_mesh: BoxMesh
static var _chunk_mat: StandardMaterial3D
static var _gib_mesh: BoxMesh
static var _gib_mat: StandardMaterial3D

var follow_origin := false  # (the replay's: sits at -Game.origin)
var manual := false  # stepped by its owner (step), not _process
var trails := true  # smoke and fire off the pieces (the mission's Bombing FX; the replay's world has none)
var pool_scale := 1.0  # (the replay's: half the pools)
var _armour: Array = []  # Piece
var _flesh: Array = []
var _live: Array = []  # in flight, burning or sinking
var _rng := RandomNumberGenerator.new()
const CLING_BATCH := 5  # flung clingers set flying a frame (a breakup's: _cling_q)
var _cling_q: Array = []  # [transform, vel, axis, spin, age]: worked out at the blast, thrown from the next frame
var _clock := 0.0
# (tests / logs)
var pieces_thrown := 0
var clingers_flung := 0
var breakups := 0
static var last_prof := [0, 0, 0]  # (--blastprof) the last breakup: [its parts gathered, the wreck's paint, the pieces thrown] (us)


class Piece:
	var mi: MeshInstance3D
	var vel := Vector3.ZERO
	var axis := Vector3.UP
	var spin := 0.0
	var age := 0.0
	var landed := -1.0  # its age when it came to rest (-1: still moving)
	var rest_y := 0.6  # how far above the ground its origin settles
	var smoke := false  # trails smoke in flight and burns a while where it lands
	var puff_t := 0.0
	var used := -1.0  # the clock when it was taken (the oldest at rest is the one reused)


## The mission's (made at the mission's first frame, main._warmup, so its pools are swept by the warm-up and
## a self-destruct's frame doesn't pay for them: 11.7 ms; or with the first blast, where there's no warm-up).
static func mission() -> TsfDebris:
	if inst != null and is_instance_valid(inst) and inst.is_inside_tree():
		return inst
	if Game.world_root == null or not is_instance_valid(Game.world_root):
		return null
	inst = TsfDebris.new()
	inst.name = "TsfDebris"
	Game.world_root.add_child(inst)
	return inst


## LastResort.blast's hook (every machine, the host's event): a TSF exploding at `at` (world),
## `slot`'s machine. A self-destruct (size >= 0.9) goes into the FLIGHT RECORDER as its own event
## and tears the machine apart; a smaller one (a jump-unit-less wreck hitting home) leaves the
## wreck whole, as it did.
static func on_blast(main, at: Vector3, radius: float, slot: int, size: float) -> void:
	if size < 0.9:
		return
	FlightRecorder.note_sd(at, radius, slot, size)
	var d := mission()
	if d != null:
		d.breakup(model_of(main, slot), at, size, seed_of(at, slot))


## The same seed on every machine for the same blast (where it went up, whose).
static func seed_of(at: Vector3, slot: int) -> int:
	return int(roundf(at.x * 2.0)) * 73856093 ^ int(roundf(at.z * 2.0)) * 19349663 ^ slot * 83492791


## The machine of `slot` on this machine: yours, an AI wingman's, another human's (or a puppet).
static func model_of(main, slot: int) -> MechModel:
	if main != null and main.player != null and int(main.player.slot) == slot:
		return main.player_model
	for w in Game.wing:
		if w != null and is_instance_valid(w) and int(w.get("slot")) == slot and w.get("model") is MechModel:
			return w.model
	return null


func _ready() -> void:
	if _limp_mat == null:
		_limp_mat = BetaMeshes.cling_material()
		_limp_mat.set_shader_parameter("limp", 1.0)  # (dead: legs curled in, the jaw slack, nothing moves)
		_limp_mat.set_shader_parameter("munch", 0.0)
		_chunk_mesh = BoxMesh.new()
		_chunk_mesh.size = Vector3(1.4, 0.45, 1.0)
		_chunk_mat = StandardMaterial3D.new()
		_chunk_mat.albedo_color = Color(0.09, 0.085, 0.08)
		_chunk_mat.roughness = 0.9
		_chunk_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_gib_mesh = BoxMesh.new()
		_gib_mesh.size = Vector3(0.9, 0.6, 1.1)
		_gib_mat = StandardMaterial3D.new()
		_gib_mat.albedo_color = Color(0.5, 0.12, 0.09)
		_gib_mat.roughness = 0.6
		_gib_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	for i in int(ARMOUR_N * pool_scale):
		_armour.append(_make())
	for i in int(FLESH_N * pool_scale):
		_flesh.append(_make())
	# (the fragments' and gibs' meshes and materials given to a pooled piece now, at load, not first on a
	# self-destruct's frame: the sortie audit 2026-10-16 measured a breakup at 33-43 ms, 18 of it the
	# first fragment's mesh and material)
	if not _armour.is_empty() and not _flesh.is_empty():
		(_armour[0] as Piece).mi.mesh = _chunk_mesh
		(_armour[0] as Piece).mi.material_override = _chunk_mat
		(_flesh[0] as Piece).mi.mesh = _gib_mesh
		(_flesh[0] as Piece).mi.material_override = _gib_mat
		if _flesh.size() > 1:
			(_flesh[1] as Piece).mi.mesh = MechModel._cling_mesh if MechModel._cling_mesh != null else BetaMeshes.tank()
			(_flesh[1] as Piece).mi.material_override = _limp_mat
	set_process(false)


func _make() -> Piece:
	var p := Piece.new()
	p.mi = MeshInstance3D.new()
	p.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.mi.visible = false
	p.mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p.mi)
	return p


## A free piece from a pool (none free: the oldest one lying there).
func _take(pool: Array) -> Piece:
	var best: Piece = null
	for p: Piece in pool:
		if not p.mi.visible:
			best = p
			break
		if p.landed >= 0.0 and (best == null or p.used < best.used):
			best = p
	if best == null:
		return null
	if not _live.has(best):
		_live.append(best)
	best.age = 0.0
	best.landed = -1.0
	best.used = _clock
	best.puff_t = 0.0
	best.smoke = false
	best.mi.visible = true
	best.mi.scale = Vector3.ONE
	return best


## Tear `model` apart (see the top): its parts and clingers flung from the blast at `at` (world).
## Returns how many pieces flew.
## `carry`: the machine's own velocity (world, m/s) as it went up: every piece keeps it, so a machine killed on the move
## comes apart along its path, not stopped dead (the Developer 2026-11-20: "the parts fall to the ground with their momentum").
func breakup(model: MechModel, at: Vector3, size: float, seed: int, clingers := -1, carry := Vector3.ZERO) -> int:
	if model == null or not is_instance_valid(model) or not model.is_inside_tree() or model.blown:
		return 0
	var pt0 := Time.get_ticks_usec()
	if follow_origin:
		position = -Game.origin
	_rng.seed = seed
	var inv := global_transform.affine_inverse()
	var centre := at + Vector3(0, 8.0, 0)
	var kick := clampf(size, 0.6, 1.6)
	# The parts as drawn now (a lost limb isn't there to fly; far off, the hidden detail still is).
	var cand: Array = []
	for mi: MeshInstance3D in model._part_mis:
		if mi.mesh == null or not _shown(mi, model):
			continue
		var xf: Transform3D = inv * mi.global_transform
		var ab := mi.mesh.get_aabb()
		var sc := xf.basis.get_scale()
		cand.append([ab.size.x * sc.x * ab.size.y * sc.y * ab.size.z * sc.z, mi, xf, ab, true])
	for mi: MeshInstance3D in model._rifle_mi:
		if mi != null and mi.mesh != null and _shown(mi, model):
			var xf: Transform3D = inv * mi.global_transform
			var ab := mi.mesh.get_aabb()
			var sc := xf.basis.get_scale()
			cand.append([ab.size.x * sc.x * ab.size.y * sc.y * ab.size.z * sc.z, mi, xf, ab, false])
	cand.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	# The clingers as they sit on the hull (`clingers`: the recorder's count, when the frame drawn
	# has fewer on than the blast killed).
	if clingers > model._clingers.size():
		model.set_clingers(clingers)
	var cl: Array = []
	for c: MeshInstance3D in model._clingers:
		if c.visible or clingers >= 0:
			cl.append(inv * c.global_transform)
	# Scorched by the fire (the wreck's darkened paint) before anything flies.
	var pt1 := Time.get_ticks_usec()
	model.wreck(false)
	var pt2 := Time.get_ticks_usec()
	var n := 0
	for k in mini(cand.size(), PARTS_MAX):
		var e: Array = cand[k]
		var src: MeshInstance3D = e[1]
		var p := _take(_armour)
		if p == null:
			break
		p.mi.mesh = src.mesh
		p.mi.material_override = src.material_override
		p.mi.set_instance_shader_parameter(&"wear", 1.0)  # (the mech / gun shader's battle damage, all of it)
		if bool(e[4]):
			var lo = src.get_instance_shader_parameter(&"low")
			p.mi.set_instance_shader_parameter(&"low", float(lo) if lo != null else 0.0)
		p.mi.transform = e[2]
		var ab: AABB = e[3]
		var mid: Vector3 = (e[2] as Transform3D) * ab.get_center()
		var big := k < 2  # (the torso shell and the hips: heavy, they don't go far)
		var out := mid - centre
		out.y = 0.0
		out = out.normalized() if out.length() > 0.2 else Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		var sp := _rng.randf_range(6.0, 12.0) if big else _rng.randf_range(14.0, 36.0)
		p.vel = out * sp * kick + Vector3(0, (_rng.randf_range(10.0, 16.0) if big else _rng.randf_range(16.0, 34.0)) * kick, 0) + carry * (0.9 if big else 1.0)
		p.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		p.spin = _rng.randf_range(1.0, 2.5) if big else _rng.randf_range(3.0, 9.0)
		var sc := (e[2] as Transform3D).basis.get_scale()
		p.rest_y = clampf(minf(ab.size.y * sc.y, minf(ab.size.x * sc.x, ab.size.z * sc.z)) * 0.35, 0.3, 1.6)
		p.smoke = k < 5
		n += 1
	# A spray of small fragments.
	for k in CHUNKS:
		var p := _take(_armour)
		if p == null:
			break
		p.mi.mesh = _chunk_mesh
		p.mi.material_override = _chunk_mat
		var s := _rng.randf_range(0.6, 1.8)
		var a := _rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		p.mi.transform = Transform3D(Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)).scaled(Vector3.ONE * s), centre + dir * 2.0 + Vector3(0, _rng.randf_range(-4, 4), 0))
		p.vel = dir * _rng.randf_range(25.0, 55.0) * kick + Vector3(0, _rng.randf_range(12.0, 40.0) * kick, 0) + carry
		p.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		p.spin = _rng.randf_range(6.0, 14.0)
		p.rest_y = 0.2 * s
		n += 1
	# The clingers: dead, flung off the hull. Worked out now (the same draws, the same seed), thrown
	# CLING_BATCH a frame from the next frames on (_fling_queued: the sortie audit 2026-10-16, LASERJAGD
	# coast seed 2007: 45 pieces and 17 clingers in one frame were a 43 ms spike).
	var f := 0
	for xf: Transform3D in cl:
		if f >= _flesh.size():
			break
		var out := xf.origin - centre
		var up := clampf(out.y * 0.1, -0.3, 0.6)
		out.y = 0.0
		out = out.normalized() if out.length() > 0.2 else Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		var vel := out * _rng.randf_range(22.0, 42.0) * kick + Vector3(0, _rng.randf_range(16.0, 30.0) * kick * (1.0 + up), 0)
		var axis := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1, 1)).normalized()
		var spin := _rng.randf_range(4.0, 10.0)
		_cling_q.append([xf, vel, axis, spin, 0.0])
		f += 1
	model.blow_apart()
	pieces_thrown += n + f
	clingers_flung += f
	breakups += 1
	set_process(not manual)
	last_prof = [pt1 - pt0, pt2 - pt1, Time.get_ticks_usec() - pt2]  # (tests, --blastprof: the breakup's own work, us, before any print)
	if Game.automated():
		LogBatch.out("TSF BREAKUP at %s: %d pieces (%d of its parts), %d clingers flung dead" % [at.round(), n + f, mini(cand.size(), PARTS_MAX), f])
	return n + f


## The breakup's clingers, CLING_BATCH a frame: each where its flight from the blast has taken it by now
## (the time it waited flown on: it looks as if they all went at once).
func _fling_queued(dt: float) -> void:
	for e in _cling_q:
		e[4] = float(e[4]) + dt
	var k := 0
	while not _cling_q.is_empty() and k < CLING_BATCH:
		var e: Array = _cling_q.pop_front()
		k += 1
		var p := _take(_flesh)
		if p == null:
			continue
		var t := float(e[4])
		var xf: Transform3D = e[0]
		var vel: Vector3 = e[1]
		p.mi.mesh = MechModel._cling_mesh if MechModel._cling_mesh != null else BetaMeshes.tank()
		p.mi.material_override = _limp_mat
		p.mi.transform = Transform3D(Basis(e[2], float(e[3]) * t) * xf.basis, xf.origin + vel * t + Vector3(0, -0.5 * G * t * t, 0))
		p.vel = vel - Vector3(0, G * t, 0)
		p.axis = e[2]
		p.spin = e[3]
		p.rest_y = 0.8
		if trails and Game.gore:
			Game.gore.burst(xf.origin, 1.6, Color(0.62, 0.14, 0.1), 10)


## Gibs off a creature killed in a blast (the replay's: its own world has no Gore): `n` chunks
## from `at` (world), thrown away from `from`.
func gibs(at: Vector3, from: Vector3, n: int, seed: int) -> void:
	if follow_origin:
		position = -Game.origin
	_rng.seed = seed
	var away := at - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	for k in n:
		var p := _take(_flesh)
		if p == null:
			return
		p.mi.mesh = _gib_mesh
		p.mi.material_override = _gib_mat
		var s := _rng.randf_range(0.5, 1.3)
		p.mi.transform = Transform3D(Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)).scaled(Vector3.ONE * s), at + Vector3(0, 1.5, 0))
		var dir := (away + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.6, 0.6))).normalized()
		p.vel = dir * _rng.randf_range(10.0, 30.0) + Vector3(0, _rng.randf_range(10.0, 24.0), 0)
		p.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		p.spin = _rng.randf_range(5.0, 12.0)
		p.rest_y = 0.2 * s
	set_process(not manual)


## A flung body (the replay's blasted Tank-class): the limp clinger mesh from `xf` (world).
func body(xf: Transform3D, vel: Vector3, seed: int) -> void:
	if follow_origin:
		position = -Game.origin
	_rng.seed = seed
	var p := _take(_flesh)
	if p == null:
		return
	p.mi.mesh = MechModel._cling_mesh if MechModel._cling_mesh != null else BetaMeshes.tank()
	p.mi.material_override = _limp_mat
	p.mi.transform = xf
	p.vel = vel
	p.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1, 1)).normalized()
	p.spin = _rng.randf_range(3.0, 8.0)
	p.rest_y = 0.8
	set_process(not manual)


## Is it drawn (its own and its parents' visibility up to the model; the hips' far-LOD hiding
## doesn't count: the parts are there, only drawn as the silhouette)?
static func _shown(n: Node, top: Node) -> bool:
	while n != null and n != top:
		if n is Node3D and not (n as Node3D).visible and n != (top as MechModel).hips:
			return false
		n = n.get_parent()
	return true


func _process(dt: float) -> void:
	if not manual:
		step(dt)


func step(dt: float) -> void:
	if follow_origin:
		position = -Game.origin
	_clock += dt
	if not _cling_q.is_empty():
		_fling_queued(dt)
	var bmb = Game.bombing if trails else null
	var i := 0
	while i < _live.size():
		var p: Piece = _live[i]
		p.age += dt
		var x := p.mi.transform
		if p.landed < 0.0:
			p.vel.y -= G * dt
			x.origin += p.vel * dt
			x.basis = Basis(p.axis, p.spin * dt) * x.basis
			var g := Terrain.floor_under(x.origin) + p.rest_y
			if x.origin.y <= g and p.vel.y < 0.0:
				x.origin.y = g
				if p.vel.y < -7.0:
					p.vel = Vector3(p.vel.x * 0.45, -p.vel.y * 0.28, p.vel.z * 0.45)  # a bounce, tumbling on
					p.spin *= 0.5
				else:
					p.landed = p.age
					p.vel = Vector3.ZERO
			if bmb != null and p.smoke:
				p.puff_t -= dt
				if p.puff_t <= 0.0:
					p.puff_t = 0.06
					LastResort.trail(x.origin)
		elif p.age - p.landed > LIE_S:
			x.origin.y -= dt * 0.6  # sinking away
			if p.age - p.landed > LIE_S + SINK_S:
				p.mi.visible = false
				_live.remove_at(i)
				continue
		elif bmb != null and p.smoke and p.age - p.landed < BURN_S:
			p.puff_t -= dt
			if p.puff_t <= 0.0:
				p.puff_t = 0.45
				bmb._add_fx(bmb._smoke_mat, x.origin + Vector3(0, 1.0, 0), 3.0, 2.5, 10.0, 2.5)
				if randf() < 0.5:
					bmb._add_fx(bmb._fire_mat, x.origin + Vector3(0, 0.6, 0), 0.5, 2.0, 2.0, 1.0)
		else:
			i += 1
			continue  # (lying still: nothing to write)
		p.mi.transform = x
		i += 1
	if _live.is_empty() and _cling_q.is_empty():
		set_process(false)


## Anything still in the air or burning (tests).
func busy() -> int:
	var n := _cling_q.size()
	for p: Piece in _live:
		if p.landed < 0.0:
			n += 1
	return n
