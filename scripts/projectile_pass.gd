class_name ProjectilePass
extends Node3D
## THE MODS' PROJECTILES IN FLIGHT (list item 32, 0.7.10: docs/MODDING.md "Projectiles, missiles and racks"). What a gun or a
## pauldron rack fires when its file's "projectile" block (ProjectileKind) asks for more than the game's own traced round: an
## explosive shell (a burst with falloff), a beam (hitscan, drawn a moment), a round that falls differently, goes through BETA
## or carries a model, a missile (homes on what was locked as it left). The game's own rounds never come here: they stay in
## Weapons._tracers and its native pass, untouched; this node exists only once a mod's projectile has been fired (Weapons.
## projectiles()), or from the mission's warm-up when a launcher of a mod's is fitted (Weapons.warm_projectiles: made on the first
## shot it cost that tick 33-44 ms, its smoke's and beams' shaders and pools), and the round pass then pays one null test a tick.
##
## Every projectile a typed record (Proj: no Dictionary lookups per tick), its numbers read once from its ProjectileKind.
## Caps: MAX_LIVE in flight here, MAX_MISSILES a pilot, MAX_BEAMS drawn; the streaks come out of Weapons' own pools (a full
## pool flies the round undrawn), the smoke and bursts out of a small DefenceFx of its own (GPU rings, written once).
##
## MULTIPLAYER (docs/architecture/NET_RULES.md): the shooter's machine flies its own and decides what it struck; the damage
## goes the way the hand guns' does: Swarm.hit (a guest's becomes Net.request_hit) and the burst as Swarm.splash_hit on the
## host or Net.request_splash from a guest, so the host settles every hit and every burst. The other machines fly a harmless
## copy (no damage), told by the shot wire (Net.send_shot) with a calibre byte no gun has (W_*): a round or a shell (W_PROJ),
## a beam (W_BEAM, its length as its speed), a missile's launch (W_LAUNCH), its place 8 times a second (W_MSL) and its end
## (W_GONE). The bytes are bounded and the copies counted; what each copy is comes from the shooter's livery as this machine
## knows it (its gun's or its rack's file here), never from the wire.

const MAX_LIVE := 200
const MAX_MISSILES := 12
const MAX_AI_MISSILES := 24  # (the AI wing's, all of them together: WingMissiles)
const MAX_BEAMS := 24
const MAX_MODELS := 48  # (a modelled projectile's instances, per model)
const BEAM_LIFE := 0.12
const ROUND_LIFE := 4.0
const MISSILE_COAST := 3.0  # (s a missile flies on once its motor's burnt out)
const SMOKE_GAP := 0.045
const NET_GAP := 0.125
static var MISSILES_LASED: bool = BetaKinds.num("laser.fire.ordnance.missiles", 0.0) > 0.0 and BetaKinds.num("laser.fire.targets.shells", 1.0) > 0.0  # (the game's: never)
const LASED_LOOK := 0.25  # (s between the Laser-class's looks at a missile)
const STRAIGHT_S := 0.15  # (s a missile leaves the rail straight before it steers)
const COPY_R := 4000.0
const WIRE_R := 1000.0  # (_wire_ok)  # (another machine's projectile further off than this: not drawn)
## The shot wire's calibre bytes (Net.send_shot: cal * 40): above every gun's.
const W_PROJ := 248
const W_BEAM := 249
const W_LAUNCH := 250
const W_MSL := 251
const W_GONE := 252
const CAL_MARK := 247.5 / 40.0
## (Weapons' own, as its streaks are tinted: kept here so this file doesn't need weapons.gd compiled first)
const TINT_OWN := Color(1.0, 0.6, 0.16, 0.46)
const TINT_REMOTE := Color(1.0, 0.26, 0.3, 0.36)
const TINT_SHELL := Color(1.0, 0.55, 0.18, 0.5)
const SPARK_R := 700.0  # (Net.shot's cal at or over this: one of these, main_net hands it to remote())
## Where it came from (the W_ byte's other half): the left hand's gun, the right's, the pauldron racks.
const SRC_RACK := 2
## THE PYLON GUNS (list item 6): a mod's gun on the left pylon (3), the right (4). A missile's launch byte holds 3 at most (its id +
## 64 x src): either pylon's there (remote's W_LAUNCH).
const SRC_PYLON := 3


class Proj:
	var pk: ProjectileKind
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 0.0
	var age := 0.0
	var dmg := 0.0  # (a direct hit's: the gun's "dmg"; 0 on another machine's copy)
	var from := Vector3.ZERO  # (where it was fired from: PvP's falloff with range, PvpMatch.seg_hit)
	var mine := false
	var ai := false  # (an AI pilot's, flown here)
	var by := 0
	var pierce := 0
	var s0 := -1
	var s1 := -1
	var streak := -1
	var mdl := -1
	var ctx := {}  # (Swarm.round_ctx: its hits count once for ACCURACY)
	# a missile's
	var look := 0.0  # s till the Laser-class's next look at it (MISSILES_LASED)
	var mid := -1
	var key := -1
	var tgt: Dictionary = {}
	var rp = null  # (PvP: a rival's machine it was locked on, RemotePilot: MissileLock)
	var tpt := Vector3.INF
	var tlast := Vector3.INF
	var tvel := Vector3.ZERO
	var fuel := 0.0
	var gone := 0.0
	var tier := ""  # (--pjlog: how the swarm holds its target)
	var t0 := Vector3.INF  # (--pjlog: its target where it was at the launch)
	var smoke_t := 0.0
	var smoke_at := Vector3.INF  # (_trail: its trail's last point)
	var smoke_tt := 0.0  # (and that point's time on the trail's clock)
	var net_t := 0.0
	var reacq := 1


var w  # (Weapons: untyped, so this file and weapons.gd don't wait on each other to compile)
var _live: Array[Proj] = []
var _copies := {}  # slot * 64 + missile id -> Proj (another machine's missile)
var _mine_n := 0
var _ai_n := 0
var _mid := 0
var _fx: Node3D  # (DefenceFx)
const MissileSeek := preload("res://scripts/missile_seek.gd")
const MissileTrail := preload("res://scripts/missile_trail.gd")
var _smoke: MissileTrail  # (every missile's smoke trail)
var _beam_mm: MultiMesh
var _beams: Array = []  # [[instance, age, colour]]
var _beam_free: Array[int] = []
var _models := {}  # ProjectileKind -> [MultiMesh, free Array[int], Transform3D (the mesh's own)]
var _log := "--pjlog" in OS.get_cmdline_user_args()  # (tests: every launch, lock, hit and burst)


func _init(weapons) -> void:
	w = weapons
	name = "ProjectilePass"


func _ready() -> void:
	_fx = preload("res://scripts/defence_fx.gd").new()
	_fx.cap = Vector3i(32, 1024, 512)
	add_child(_fx)
	_smoke = MissileTrail.new()
	add_child(_smoke)
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = false
	bm.material = mat
	_beam_mm = MultiMesh.new()
	_beam_mm.transform_format = MultiMesh.TRANSFORM_3D
	_beam_mm.use_colors = true
	_beam_mm.mesh = bm
	_beam_mm.instance_count = MAX_BEAMS
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _beam_mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	for i in range(MAX_BEAMS - 1, -1, -1):
		_beam_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3.ZERO))
		_beam_free.append(i)


# --- firing (this machine's) ---

## A hand gun of a mod's fired (Weapons._shoot): `n` projectiles (its pellets) down the cone, each with the gun's `dmg`.
## `hand`: 0 left, 1 right; SRC_PYLON / + 1 a mod's gun on the left / right pylon (list item 6). `tgt`: what a missile homes on
## ([creature, point], PINTLE AUTO's mark), [] the reticle's (acquire).
func fire_gun(pk: ProjectileKind, hand: int, start: Vector3, v: Vector3, aim: Vector3, spread: float, speed: float, dmg: float, n: int, tgt: Array = []) -> void:
	var by: int = w.player.slot
	match pk.kind:
		ProjectileKind.BEAM:
			for k in n:
				var d: Vector3 = aim if k == 0 else w._spread_dir(aim, spread)
				var ln := _beam(pk, start, d, dmg, true, by)
				if k == 0:
					Net.send_shot(by, start, d * ln, W_BEAM / 40.0, hand / 4.0)
		ProjectileKind.MISSILE:
			var tg: Array = [tgt] if not tgt.is_empty() else acquire(w.aim_from(), w.aim_dir(), pk, n)
			for k in n:
				var d: Vector3 = aim if k == 0 else w._spread_dir(aim, maxf(spread, 0.02))
				launch(pk, start, d * pk.launch_speed + w.player.vel, dmg, mini(hand, SRC_PYLON), tg[k % tg.size()])
		_:
			for k in n:
				var vk: Vector3 = v if k == 0 else w.launch(w._spread_dir(aim, spread), w.player.vel, speed)
				_add(pk, start, vk, dmg, true, by)
			Net.send_shot(by, start, v, W_PROJ / 40.0, hand / 4.0)


## A rocket off a rack (an "explosive" rack's): flown as a gun's shell, no direct hit's damage of its own.
func fire_rack_round(pk: ProjectileKind, from: Vector3, v: Vector3, slot := -1) -> void:
	var by: int = slot if slot >= 0 else int(w.player.slot)
	_add(pk, from, v, 0.0, true, by)
	Net.send_shot(by, from, v, W_PROJ / 40.0, SRC_RACK / 4.0)


## A missile away, this machine's: `target` from acquire() or a lock (MissileLock.release: [record, INF] a BETA, [{}, its place,
## its RemotePilot] a PvP rival). `src`: 0 / 1 the hand, SRC_RACK the racks, SRC_PYLON a pylon. False: not fired (the caps).
func launch(pk: ProjectileKind, from: Vector3, v: Vector3, dmg: float, src: int, target: Array, by := -1) -> bool:
	var ai: bool = by >= 0 and by != int(w.player.slot)  # (an AI pilot's: WingMissiles)
	if not can_launch(ai):
		return false
	var p := _make(pk, from, v, dmg, true, by if ai else int(w.player.slot))
	p.ai = ai
	p.mid = _mid
	_mid = (_mid + 1) % 64
	p.tgt = target[0]
	p.tpt = target[1]
	if target.size() > 2 and is_instance_valid(target[2]):
		p.rp = target[2]
	p.fuel = pk.fuel
	p.life = pk.fuel + MISSILE_COAST
	if ai:
		_ai_n += 1
	else:
		_mine_n += 1
	_live.append(p)
	Net.send_shot(p.by, from, v, W_LAUNCH / 40.0, float(p.mid + 64 * src) / 4.0)
	if _log:
		p.t0 = MissileLock.where(p.tgt) if not p.tgt.is_empty() else p.tpt
		LogBatch.out("PJ LAUNCH #%d %s at %s lock %s" % [p.mid, "rack" if src == SRC_RACK else ("pylon" if src == SRC_PYLON else "hand %d" % src), from.snapped(Vector3.ONE),
			("%s #%d" % [Swarm.bkind(p.tgt), int(p.tgt["id"])]) if not p.tgt.is_empty() else (("rival slot %d" % int(p.rp.slot)) if p.rp != null else "a point %s" % p.tpt.snapped(Vector3.ONE))])
	return true


## What a missile salvo of `n` homes on, looking down `d` from `eye`: one [creature, point] each (the creature {} for a fixed
## point). What's under the reticle first (a BETA, a Fort- or Heavy Laser-class), then the nearest others broken off inside the
## seeker's cone (the salvo spread over them); none: the nearest in the cone still in its formation, else the reticle's point.
func acquire(eye: Vector3, d: Vector3, pk: ProjectileKind, n: int) -> Array:
	var out: Array = []
	var sw: Swarm = Game.swarm
	var far := eye + d * pk.lock_range
	if SeawallSite.current != null:
		var wt: float = SeawallSite.current.cut(eye, far)
		if wt >= 0.0:
			far = eye.lerp(far, wt)  # (not what's behind THE SEAWALL's concrete)
	if HiveSpireShape.current != null:
		var ht: float = HiveSpireShape.current.cut(eye, far)
		if ht >= 0.0:
			far = eye.lerp(far, ht)
	if sw != null:
		var c: Dictionary = sw.trace(eye, far, 3.0)
		if c.is_empty():
			c = _acquire_far(eye, d, far, pk)
		if not c.is_empty():
			out.append([c, Vector3.INF])
		if out.size() < n:
			var cands: Array = []
			var cosmax := cos(deg_to_rad(pk.lock_cone))
			var r2 := pk.lock_range * pk.lock_range
			for cc: Dictionary in sw._active:
				if (not c.is_empty() and is_same(cc, c)) or not Swarm.balive(cc):
					continue
				var rel := Swarm.bpos(cc) - eye
				var l2 := rel.length_squared()
				if l2 > r2 or l2 < 900.0:
					continue
				var cs := rel.dot(d) / sqrt(l2)
				if cs >= cosmax:
					cands.append([cs, cc])
			cands.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
			for e in cands:
				if out.size() >= n:
					break
				if w.wall_clear(eye, Swarm.bpos(e[1]) + Vector3(0, 2.0, 0)) and not HiveSpireShape.hides(eye, Swarm.bpos(e[1]) + Vector3(0, 2.0, 0)):
					out.append([e[1], Vector3.INF])
		if out.is_empty():
			var mc := _seek_now(eye, d, pk.lock_cone, pk.lock_range)
			if not mc.is_empty():
				out.append([mc, Vector3.INF])
	if out.is_empty():
		out.append([{}, w._aim_point])
	return out


const RETICLE_DEG := 1.0  # (under the reticle, for one still in its formation: this far off it)
const TAP_UNITS := 6000  # (MissileSeek's looks at most for a tap: once a press, never each tick)


## Under the reticle, but not among the broken-off BETA: a Fort-class, a Heavy Laser-class, one still in its formation; or {}.
func _acquire_far(eye: Vector3, d: Vector3, far: Vector3, pk: ProjectileKind) -> Dictionary:
	if not FortClass.all.is_empty():
		var fh: Array = FortClass.trace_all(eye, far)
		if not fh.is_empty() and MissileSeek.sight(eye, fh[1]):
			return MissileLock.big_rec(fh[2], "fort")
	if not HeavyLaser.all.is_empty():
		var hh: Array = HeavyLaser.trace_all(eye, far)
		if not hh.is_empty() and MissileSeek.sight(eye, hh[2]):
			return MissileLock.big_rec(hh[0], "heavy_laser")
	if not BigCreature.all.is_empty() or not AlphaTank.all.is_empty():
		var gh: Array = BigCreature.trace_marks(eye, far)
		if not gh.is_empty() and MissileSeek.sight(eye, gh[2]):
			return MissileLock.big_rec(gh[0], "big")
	return _seek_now(eye, d, RETICLE_DEG, pk.lock_range)


## The nearest BETA not broken off in that cone, looked for at once (MissileSeek), or {}.
func _seek_now(eye: Vector3, d: Vector3, cone_deg: float, rng: float) -> Dictionary:
	var sk := MissileSeek.new()
	sk.start(eye, d, cone_deg, rng, PackedInt32Array([0, 0, 0, 0, 0]), {}, 1, INF)
	sk.step(Game.swarm, TAP_UNITS)
	return sk.best if sk.best != null else {}


# --- the flight ---

func tick(dt: float) -> void:
	if _live.is_empty() and _beams.is_empty():
		return
	var sw: Swarm = Game.swarm
	var i := _live.size() - 1
	while i >= 0:
		var p: Proj = _live[i]
		if sw != null:
			sw.round_ctx = p.ctx
		var done := _missile(p, dt, sw) if p.pk.kind == ProjectileKind.MISSILE else _fly(p, dt, sw)
		if done:
			_end(p)
			_live.remove_at(i)
		else:
			_draw(p)
		i -= 1
	if sw != null:
		sw.round_ctx = null
	_tick_beams(dt)


## A round or a shell, one tick: false while it flies on.
func _fly(p: Proj, dt: float, sw: Swarm) -> bool:
	var v := p.vel
	v.y -= 9.8 * p.pk.gravity * dt
	var np := p.pos + v * dt
	p.life -= dt
	p.age += dt
	p.vel = v
	if _strike(p, np, sw):
		return true
	p.pos = np
	return p.life <= 0.0


## A missile, one tick: it steers for its target (leading it), burns its motor, then coasts and falls.
func _missile(p: Proj, dt: float, sw: Swarm) -> bool:
	var pk := p.pk
	p.age += dt
	p.life -= dt
	if not p.mine:
		# (another machine's: flown on from its last word (W_MSL), drawn, its smoke; it ends at W_GONE, the ground, or its time)
		p.gone += dt
		var cv := p.vel
		if p.fuel <= 0.0:
			cv.y -= 9.8 * pk.gravity * dt
		p.fuel -= dt
		p.vel = cv
		var cp := p.pos + cv * dt
		_trail(p, dt)
		if cp.y < Terrain.height(cp.x, cp.z) or p.gone > 1.5 or p.life <= 0.0:
			if cp.y < Terrain.height(cp.x, cp.z):
				_burst_fx(p.pos, pk, cv.normalized())
			return true
		p.pos = cp
		return false
	var tp := p.tpt
	if p.rp != null:
		# (PvP: a rival locked, MissileLock: its machine's middle while it's up in it; else where it was last)
		if is_instance_valid(p.rp) and p.rp.alive and p.rp.phase == "mech" and PvpMatch.live != null:
			tp = (p.rp.pos as Vector3) + Vector3(0, PvpMatch.SPHERE_Y, 0)
		else:
			p.rp = null
			p.tpt = p.tlast
			tp = p.tlast
	elif not p.tgt.is_empty():
		if MissileLock.there(p.tgt):  # (broken off, in its formation's mass or a big one: followed from one to the other)
			tp = MissileLock.where(p.tgt)
			if not p.tgt.has("big"):
				tp.y += 2.0
			if _log and MissileLock.tier(p.tgt) != p.tier:
				p.tier = MissileLock.tier(p.tgt)
				LogBatch.out("PJ TARGET #%d %s #%d: %s, %.0f m to go" % [p.mid, Swarm.bkind(p.tgt), int(p.tgt["id"]), p.tier, p.pos.distance_to(tp)])
		elif p.reacq > 0 and sw != null and p.tlast.is_finite():
			p.reacq -= 1  # (its BETA dead before it got there: the nearest other, once)
			p.tgt = sw.nearest_active(p.tlast, 80.0)
			if p.tgt.is_empty():
				p.tgt = sw.nearest_held(p.tlast, 80.0)
			tp = p.tlast
		else:
			p.tgt = {}
			p.tpt = p.tlast
			tp = p.tlast
	if tp.is_finite():
		if p.tlast.is_finite():
			p.tvel = p.tvel.lerp((tp - p.tlast) / maxf(dt, 0.001), 0.25)
		p.tlast = tp
	var sp := p.vel.length()
	var dir := p.vel / maxf(sp, 0.01)
	if p.fuel > 0.0:
		p.fuel -= dt
		sp = minf(sp + pk.accel * dt, pk.speed)
	if tp.is_finite() and p.age > STRAIGHT_S:
		var to := tp - p.pos
		var tgo := to.length() / maxf(sp, 50.0)
		var want := (to + p.tvel * minf(tgo, 3.0)).normalized()
		var ang := dir.angle_to(want)
		var most := deg_to_rad(pk.turn) * dt
		if ang > 0.0001:
			dir = dir.slerp(want, minf(1.0, most / ang)).normalized()
	var v := dir * sp
	if p.fuel <= 0.0:
		v.y -= 9.8 * pk.gravity * dt
	p.vel = v
	var np := p.pos + v * dt
	p.gone += v.length() * dt  # (on its own machine: how far it's flown, for the arming distance)
	_trail(p, dt)
	p.net_t -= dt
	if p.net_t <= 0.0:
		p.net_t = NET_GAP
		if _wire_ok(p.pos):
			Net.send_shot(p.by, p.pos, p.vel, W_MSL / 40.0, float(p.mid) / 4.0)
	# (the proximity fuse: armed, close to what it was sent at)
	if p.gone >= pk.arm and tp.is_finite() and np.distance_to(tp) < maxf(3.0, pk.radius * 0.3):
		_burst(p, np, v.normalized(), sw)
		return true
	if _strike(p, np, sw):
		return true
	if MISSILES_LASED and Game.lasers != null and p.gone >= pk.arm:
		# (a mod's laser.fire.ordnance.missiles: each machine asks for its own missiles, as it does for its own pilot; the beam goes to
		# everyone, the Laser-class rests on every machine, and W_GONE ends the copies)
		p.look -= dt
		if p.look <= 0.0:
			p.look = LASED_LOOK
			if Game.lasers.intercept_shell(np, LaserNet.ORD_MISSILE):
				_lased(p, np, v.normalized())
				return true
	p.pos = np
	return p.life <= 0.0


## A Laser-class burned it on its way: its burst up there, harmless, on every machine.
func _lased(p: Proj, at: Vector3, dir: Vector3) -> void:
	_burst_fx(at, p.pk, dir)
	if p.mid >= 0:
		if _wire_ok(at):
			Net.send_shot(p.by, at, p.vel, W_GONE / 40.0, float(p.mid + 64) / 4.0)
		p.mid = -1
	if _log:
		LogBatch.out("PJ LASED a missile at %s, %.0f m from its launcher" % [at.snapped(Vector3.ONE), p.gone])


## What the step p.pos -> np strikes, dealt with: true when that ends it.
func _strike(p: Proj, np: Vector3, sw: Swarm) -> bool:
	var a := p.pos
	var dir := p.vel.normalized()
	var gh := Terrain.height(np.x, np.z)
	var explosive := p.pk.kind != ProjectileKind.ROUND
	if p.mine and PvpMatch.live != null:
		# (PvP, list item 38: my own met a rival's machine. As on a BETA: a round's or a shell's hit (the host decides it), then
		# its end: a shell's or a missile's burst, its splash on the rivals through Weapons._impact -> PvpMatch.splash)
		var rv := PvpMatch.live.seg_hit(a, np, p.from, 0.0 if p.pk.kind == ProjectileKind.MISSILE else p.dmg)
		if rv.is_finite():
			if _log:
				LogBatch.out("PJ PVP %s met a rival at %s, %.0f m from its gun" % [ProjectileKind.KINDS[p.pk.kind], rv.snapped(Vector3.ONE), p.from.distance_to(rv)])
			_burst(p, rv, dir, sw)
			return true
	if sw != null:
		var rr := 1.2 if explosive else 0.6
		var c: Dictionary = sw.trace(a, np, rr, p.s0, p.s1)
		if c.is_empty() and minf(a.y, np.y) < gh + Swarm.TALL_H and p.mine:
			c = sw.trace_mass(a, np, rr, p.s0, p.s1)
		if not c.is_empty():
			var hp: Vector3 = sw.hit_point
			_hit_beta(p, c, hp, dir, sw)
			if p.pierce > 0:
				p.pierce -= 1
				p.s1 = p.s0
				p.s0 = int(c["id"])
				return false
			if p.mine and p.pk.kind == ProjectileKind.MISSILE and p.gone >= p.pk.arm:
				_burst_on(c, hp, p, sw)
			_burst(p, hp, dir, sw)
			return true
	if not FortClass.all.is_empty():
		var fh: Array = FortClass.trace_all(a, np)
		if not fh.is_empty():
			if p.mine and p.dmg > 0.0:
				(fh[2] as FortClass).hit(fh[0], p.dmg, fh[1], dir, true)
			if p.mine and p.pk.kind == ProjectileKind.MISSILE and p.gone >= p.pk.arm and (fh[0] as Dictionary).has("hide") \
					and (fh[2] as FortClass).body_at().distance_to(fh[1]) - 18.0 >= p.pk.radius:
				# (burst against its hide out past the middle 18 m FortClass.splash counts from: on the hide all the same)
				(fh[2] as FortClass).hit(fh[0], p.pk.damage, fh[1], dir, true)
			_burst(p, fh[1], dir, sw)
			return true
	if not HeavyLaser.all.is_empty():
		var hh: Array = HeavyLaser.trace_all(a, np)
		if not hh.is_empty():
			if p.mine and p.dmg > 0.0:
				(hh[0] as HeavyLaser).hit(String(hh[1]), p.dmg, hh[2], dir, true)
			_burst(p, hh[2], dir, sw)
			return true
	if not BigCreature.all.is_empty() or not AlphaTank.all.is_empty():
		var kh: Array = BigCreature.trace_marks(a, np)  # (a mod's big BETA)
		if not kh.is_empty():
			if p.mine and p.dmg > 0.0:
				kh[0].hit(String(kh[1]), p.dmg, kh[2], dir, true)
			_burst(p, kh[2], dir, sw)
			return true
	if Game.props and (np.y < gh + Props.tallest or Game.props.hive_spire != null):
		var bh: Array = Game.props.trace_building(a, np)
		if not bh.is_empty():
			if p.mine and p.dmg > 0.0:
				Game.props.damage(int(bh[0]), p.dmg, dir, bh[1])
			_burst(p, bh[1], dir, sw)
			return true
	if SeawallSite.current != null:
		# (THE SEAWALL's concrete, 2026-12-24: a missile flew through it, a shell vanished on it with no burst)
		var wt: float = SeawallSite.current.cut(a, np)
		if wt >= 0.0:
			_burst(p, a.lerp(np, wt) - dir * 0.5, dir, sw)
			return true
	if Terrain.interior != null:
		var wall: Vector3 = Terrain.interior.ray(a, np, p.mine)
		if wall.is_finite():
			_burst(p, wall, dir, sw)
			return true
	if np.y < gh:
		_burst(p, Vector3(np.x, gh + 0.5, np.z), dir, sw)
		return true
	return false


## A missile that burst against a big BETA's hide (a Destroyer-class's front is 17 m from its middle, where the burst paths
## measure to): the burst is on it all the same, by where it struck and from its own side (its crest still turns what it turns).
func _burst_on(c: Dictionary, hp: Vector3, p: Proj, sw: Swarm) -> void:
	var to := MissileLock.where(c) - hp
	if not Swarm.bdet(c):
		to.y = 0.0  # (one in its mass: Swarm._mass_burst measures in the flat)
	if to.length() < p.pk.radius or p.pk.damage <= 0.0:
		return  # (the burst itself has it)
	var was := sw.hit_cause
	var left := MissileLock.left_of(c) if _log else ""
	sw.hit_cause = Swarm.CAUSE_BLAST
	sw.hit(c, p.pk.damage, Swarm._blast_dir(c, hp), p.by, hp)
	sw.hit_cause = was
	if _log:
		LogBatch.out("PJ HULL %s #%d: %s -> %s" % [Swarm.bkind(c), int(c["id"]), left, MissileLock.left_of(c)])


func _hit_beta(p: Proj, c: Dictionary, hp: Vector3, dir: Vector3, sw: Swarm) -> void:
	var kind := String(Swarm.bkind(c))
	var alive_was: bool = Swarm.balive(c)
	if p.mine and p.dmg > 0.0:
		sw.hit_cause = Swarm.CAUSE_RIFLE
		sw.hit(c, p.dmg, dir, p.by, hp)
		if w.player:
			w.flesh.hit(kind, hp.distance_to(w.player.pos), alive_was and not Swarm.balive(c), false)
	elif not p.mine:
		sw.react(c, dir, 1.0)  # (another machine's: the host settles it; its flinch here)
	if Game.gore:
		Game.gore.spurt(hp, dir, 2.0 if kind == "grappler" else 1.0)
	if _log and p.mine:
		LogBatch.out("PJ HIT %s #%d %s %.0f (alive %s)" % [ProjectileKind.KINDS[p.pk.kind], int(c["id"]), kind, p.dmg, Swarm.balive(c)])


## Its end where it struck: a shell's or a missile's burst (the damage this machine's to send), a round's dust.
func _burst(p: Proj, at: Vector3, dir: Vector3, sw: Swarm) -> void:
	var pk := p.pk
	if pk.kind == ProjectileKind.ROUND:
		w._impact(at, 0.0, 0.0, p.by)
		if w.player and at.distance_squared_to(w.player.pos) < SPARK_R * SPARK_R:
			w._burn_out(at, p.vel, false)
		return
	if pk.kind == ProjectileKind.MISSILE and p.gone < pk.arm:
		w._impact(at, 0.0, 0.0, p.by)  # (struck before its arming distance: it breaks up, no burst)
		return
	_burst_fx(at, pk, dir)
	if p.mid >= 0:
		if _wire_ok(at):
			Net.send_shot(p.by, at, p.vel, W_GONE / 40.0, float(p.mid + 64) / 4.0)
		p.mid = -1
	if not p.mine or pk.damage <= 0.0:
		return
	# The falloff (to the existing burst path, Swarm.splash_hit, its damage flat): two rings, the whole radius at the damage
	# three quarters of the way out, the inner half topped up to the damage a quarter of the way out.
	var f := pk.falloff
	var outer := pk.damage * (1.0 - 0.75 * f)
	var inner := pk.damage * 0.5 * f
	var was := MissileLock.left_of(p.tgt) if _log and not p.tgt.is_empty() else ""
	var n0 := sw.near(at, pk.radius).size() if _log and sw != null else 0
	if sw != null:
		sw.hit_cause = Swarm.CAUSE_BLAST
	w._impact(at, pk.radius, outer * 2.0, p.by)  # (Weapons': the BETA (host: Swarm.splash_hit; guest: Net.request_splash), the buildings, the army, the tunnels)
	if sw != null and sw.authority:
		sw.mass_strike(at, Terrain.height(at.x, at.z), Vector3.ZERO, outer, pk.radius, p.by)  # (as the host does for a guest's burst)
		if inner > 0.01:
			sw.splash_hit(at, pk.radius * 0.5, inner, p.by)
		if pk.kind == ProjectileKind.MISSILE:
			sw.dormant_burst(at, pk.radius, outer, p.by)
	elif inner > 0.01:
		Net.request_splash(at, pk.radius * 0.5, inner)
	if _log:
		var tl := ""
		var tnow := MissileLock.where(p.tgt) if not p.tgt.is_empty() else p.tpt
		if p.t0.is_finite() and tnow.is_finite():
			tl = " | its target moved %.0f m since the launch, the burst %.1f m from it, %.1f s flown" % [p.t0.distance_to(tnow), at.distance_to(tnow), p.age]
		if was != "":
			tl += " | %s #%d: %s -> %s" % [Swarm.bkind(p.tgt), int(p.tgt["id"]), was, MissileLock.left_of(p.tgt)]
		LogBatch.out("PJ BURST %s at %s r %.1f dmg %.1f / %.1f inside %.1f: BETA in it %d, now %d%s" % [ProjectileKind.KINDS[pk.kind], at.snapped(Vector3.ONE), pk.radius, outer,
			outer + inner, pk.radius * 0.5, n0, sw.near(at, pk.radius).size() if sw != null else 0, tl])


## A burst seen and heard (every machine).
func _burst_fx(at: Vector3, pk: ProjectileKind, dir: Vector3) -> void:
	var size := pk.burst_size()
	if at.y - Terrain.height(at.x, at.z) < 4.0 and size >= 6.0:
		ShellImpact.blast(_fx, at, size * 0.6, 0.0, 1.0, Vector3.INF, ShellImpact.ROCKET, dir)
	else:
		_fx.explosion(at, size)
	if Game.boom:
		Game.boom.play_explosion("shell" if pk.radius >= 10.0 else "small", at)


## A missile's motor while it burns: the flame (a flash every SMOKE_GAP s) and, with "smoke", its trail: a ribbon of smoke
## (MissileTrail) taking a new point each MissileTrail.SEG m of the way it has come.
func _trail(p: Proj, dt: float) -> void:
	if p.fuel <= 0.0:
		p.smoke_at = Vector3.INF
		return
	var back := p.pos - p.vel.normalized() * 1.6
	p.smoke_t -= dt
	if p.smoke_t <= 0.0:
		p.smoke_t = SMOKE_GAP
		_fx.flash(back, 1.4, 0.6, 0.07, Color(1.0, 0.72, 0.35, 1.0))
	if not p.pk.smoke:
		return
	var d := back.distance_squared_to(p.smoke_at) if p.smoke_at.is_finite() else INF
	if d > MissileTrail.BREAK * MissileTrail.BREAK:  # (its first point, or a long jump: the trail starts again here)
		p.smoke_at = back
		p.smoke_tt = _smoke.now
	elif d >= MissileTrail.SEG * MissileTrail.SEG:
		p.smoke_tt = _smoke.seg(p.smoke_at, p.smoke_tt, back, float(p.get_instance_id() % 97))
		p.smoke_at = back


func _make(pk: ProjectileKind, from: Vector3, v: Vector3, dmg: float, mine: bool, by: int) -> Proj:
	var p := Proj.new()
	p.pk = pk
	p.pos = from
	p.from = from
	p.vel = v
	p.dmg = dmg if mine else 0.0
	p.mine = mine
	p.by = by
	p.pierce = pk.pierce
	p.life = ROUND_LIFE
	if pk.mesh() != null:
		p.mdl = _model_take(pk)
	else:
		var tint := pk.tint
		if tint.a <= 0.0:
			tint = TINT_SHELL if pk.kind != ProjectileKind.ROUND else (TINT_OWN if mine else TINT_REMOTE)
		var pool = w._shell_pool
		p.streak = pool.take(Transform3D(Basis().scaled(Vector3.ONE * 0.0001), from))
		if p.streak >= 0:
			(pool.mm as MultiMesh).set_instance_color(p.streak, tint)
	return p


## A round or a shell: flown here.
func _add(pk: ProjectileKind, from: Vector3, v: Vector3, dmg: float, mine: bool, by: int) -> void:
	if _live.size() >= MAX_LIVE:
		return
	_live.append(_make(pk, from, v, dmg, mine, by))


func _draw(p: Proj) -> void:
	if p.streak >= 0:
		w._place_streak(w._shell_pool.mm, p.streak, p.pos, p.vel, p.age, p.life, (0.6 + 0.4 * (2.0 if p.pk.kind == ProjectileKind.MISSILE else 1.0)) * p.pk.tr_w,
			true, false, p.pk.tr_len)
	elif p.mdl >= 0:
		var mm: Array = _models[p.pk]
		var d := p.vel.normalized()
		var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT
		var b := Basis.looking_at(d, up).scaled(Vector3.ONE * p.pk.model_scale)
		(mm[0] as MultiMesh).set_instance_transform(p.mdl, Transform3D(b, p.pos) * (mm[2] as Transform3D))


func _end(p: Proj) -> void:
	if p.streak >= 0:
		w._shell_pool.put(p.streak)
		p.streak = -1
	if p.mdl >= 0:
		var mm: Array = _models[p.pk]
		(mm[0] as MultiMesh).set_instance_transform(p.mdl, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3.ZERO))
		(mm[1] as Array).append(p.mdl)
		p.mdl = -1
	if p.pk.kind == ProjectileKind.MISSILE:
		if p.mine:
			if p.ai:
				_ai_n -= 1
			else:
				_mine_n -= 1
			if p.mid >= 0 and _wire_ok(p.pos):  # (gone without a burst: its copies end too)
				Net.send_shot(p.by, p.pos, p.vel, W_GONE / 40.0, float(p.mid) / 4.0)
		elif p.key >= 0:
			_copies.erase(p.key)


## (Weapons.warm_projectiles, the mission's warm-up) A fitted launcher's projectile ready before its first shot: its model loaded
## and its pool made now, so the warm-up's sweep draws it once.
func prepare(pk: ProjectileKind) -> void:
	if pk != null and pk.mesh() != null:
		_model_pool(pk)


func _model_take(pk: ProjectileKind) -> int:
	_model_pool(pk)
	var fl: Array = _models[pk][1]
	return -1 if fl.is_empty() else int(fl.pop_back())


func _model_pool(pk: ProjectileKind) -> void:
	if not _models.has(pk):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pk.mesh()
		mm.instance_count = MAX_MODELS
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.extra_cull_margin = 16384.0
		add_child(mi)
		var free: Array = []
		for i in range(MAX_MODELS - 1, -1, -1):
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3.ZERO))
			free.append(i)
		_models[pk] = [mm, free, pk.mesh_xf]


# --- beams ---

## A beam from `from` along `d`: what it reaches, struck (this machine's own); drawn. Returns its length.
func _beam(pk: ProjectileKind, from: Vector3, d: Vector3, dmg: float, mine: bool, by: int) -> float:
	var to := from + d * pk.range_m
	var g := _ground_on(from, to)
	if g.is_finite():
		to = g
	if Game.props:
		var bh: Array = Game.props.trace_building(from, to)
		if not bh.is_empty():
			if mine and dmg > 0.0:
				Game.props.damage(int(bh[0]), dmg, d, bh[1])
			to = bh[1]
	if SeawallSite.current != null:
		var wt: float = SeawallSite.current.cut(from, to)
		if wt >= 0.0:
			to = from.lerp(to, wt)
	if Terrain.interior != null:
		var wall: Vector3 = Terrain.interior.ray(from, to, mine)
		if wall.is_finite():
			to = wall
	# (PvP, list item 38: a rival's machine on the line cuts it; its hit once nothing nearer stops the beam, below)
	var rv := PvpMatch.live.seg_hit(from, to, from, 0.0) if mine and PvpMatch.live != null else Vector3.INF
	if rv.is_finite():
		to = rv
	var sw: Swarm = Game.swarm
	if sw != null:
		var s0 := -1
		var s1 := -1
		var ctx := {}
		sw.round_ctx = ctx
		for k in pk.pierce + 1:
			var c: Dictionary = sw.trace(from, to, maxf(pk.width * 0.5, 0.6), s0, s1)
			if c.is_empty() and minf(from.y, to.y) < Terrain.height(to.x, to.z) + Swarm.TALL_H and mine:
				c = sw.trace_mass(from, to, maxf(pk.width * 0.5, 0.6), s0, s1)
			if c.is_empty():
				break
			var hp: Vector3 = sw.hit_point
			if mine and dmg > 0.0:
				var alive_was: bool = Swarm.balive(c)
				sw.hit_cause = Swarm.CAUSE_RIFLE
				sw.hit(c, dmg, d, by, hp)
				if w.player:
					w.flesh.hit(String(Swarm.bkind(c)), hp.distance_to(w.player.pos), alive_was and not Swarm.balive(c), false)
				if _log:
					LogBatch.out("PJ BEAM HIT #%d %s at %.0f m %.0f (alive %s)" % [int(c["id"]), Swarm.bkind(c), from.distance_to(hp), dmg, Swarm.balive(c)])
			if Game.gore:
				Game.gore.spurt(hp, d, 1.0)
			s1 = s0
			s0 = int(c["id"])
			if k == pk.pierce:
				to = hp
		sw.round_ctx = null
	if not FortClass.all.is_empty():
		var fh: Array = FortClass.trace_all(from, to)
		if not fh.is_empty():
			if mine and dmg > 0.0:
				(fh[2] as FortClass).hit(fh[0], dmg, fh[1], d, true)
			to = fh[1]
	if not HeavyLaser.all.is_empty():
		var hh: Array = HeavyLaser.trace_all(from, to)
		if not hh.is_empty():
			if mine and dmg > 0.0:
				(hh[0] as HeavyLaser).hit(String(hh[1]), dmg, hh[2], d, true)
			to = hh[2]
	if not BigCreature.all.is_empty() or not AlphaTank.all.is_empty():
		var kh: Array = BigCreature.trace_marks(from, to)
		if not kh.is_empty():
			if mine and dmg > 0.0:
				kh[0].hit(String(kh[1]), dmg, kh[2], d, true)
			to = kh[2]
	if rv.is_finite() and to.is_equal_approx(rv) and dmg > 0.0:
		PvpMatch.live.seg_hit(rv - d * 2.0, rv + d * 2.0, from, dmg)  # (the host decides it)
		if _log:
			LogBatch.out("PJ PVP BEAM met a rival at %s, %.0f m" % [rv.snapped(Vector3.ONE), from.distance_to(rv)])
	_beam_draw(from, to, pk)
	if _log and mine:
		LogBatch.out("PJ BEAM from %s %.0f m to %s (the reticle's point %.0f m off its line)" % [from.snapped(Vector3.ONE), from.distance_to(to), to.snapped(Vector3.ONE),
			Geometry3D.get_closest_point_to_segment(w._aim_point, from, from + d * pk.range_m).distance_to(w._aim_point)])
	return from.distance_to(to)


## Where the line a -> b first goes under the ground (INF: it doesn't): 20 m steps, then halved.
func _ground_on(a: Vector3, b: Vector3) -> Vector3:
	var n := maxi(ceili(a.distance_to(b) / 20.0), 1)
	var prev := a
	for k in range(1, n + 1):
		var q := a.lerp(b, float(k) / n)
		if q.y < Terrain.height(q.x, q.z):
			var lo := prev
			var hi := q
			for _j in 6:
				var mid := (lo + hi) * 0.5
				if mid.y < Terrain.height(mid.x, mid.z):
					hi = mid
				else:
					lo = mid
			return hi
		prev = q
	return Vector3.INF


func _beam_draw(from: Vector3, to: Vector3, pk: ProjectileKind) -> void:
	if _beam_free.is_empty():
		return
	var i: int = _beam_free.pop_back()
	var d := to - from
	var ln := maxf(d.length(), 0.1)
	var z := d / ln
	var x := z.cross(Vector3.UP if absf(z.y) < 0.98 else Vector3.RIGHT).normalized()
	var y := x.cross(z)
	var wd := pk.width * pk.tr_w
	_beam_mm.set_instance_transform(i, Transform3D(Basis(x * wd, y * wd, z * ln), (from + to) * 0.5))
	var col := pk.tint if pk.tint.a > 0.0 else Color(1.0, 0.45, 0.25, 0.8)
	col.a = clampf(col.a * 1.6, 0.1, 1.0)
	_beam_mm.set_instance_color(i, col)
	_beams.append([i, 0.0, col])
	_fx.flash(to, pk.width * 2.0, pk.width * 4.0, 0.1, Color(col.r, col.g, col.b, 1.0))


func _tick_beams(dt: float) -> void:
	var k := _beams.size() - 1
	while k >= 0:
		var b: Array = _beams[k]
		b[1] = float(b[1]) + dt
		var i: int = b[0]
		if float(b[1]) >= BEAM_LIFE:
			_beam_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3.ZERO))
			_beam_free.append(i)
			_beams.remove_at(k)
		else:
			var c: Color = b[2]
			_beam_mm.set_instance_color(i, Color(c.r, c.g, c.b, c.a * (1.0 - float(b[1]) / BEAM_LIFE)))
		k -= 1


# --- the other machines' ---

## Net.shot with a W_ calibre (main_net): another machine's projectile, a harmless copy. `rp`: its RemotePilot (null: not
## known here, nothing drawn).
func remote(slot: int, from: Vector3, vel: Vector3, cal: float, splash: float, rp) -> void:
	var code := roundi(cal * 40.0)
	var b := clampi(roundi(splash * 4.0), 0, 255)
	var near: bool = w.player != null and from.distance_squared_to(w.player.pos) < COPY_R * COPY_R
	match code:
		W_PROJ:
			var pk := _pk_of(rp, b)
			if pk != null and near and pk.kind != ProjectileKind.MISSILE and pk.kind != ProjectileKind.BEAM:
				_add(pk, from, vel, 0.0, false, slot)
		W_BEAM:
			var pk := _pk_of(rp, b)
			if pk != null and near and pk.kind == ProjectileKind.BEAM:
				_beam_draw(from, from + vel.limit_length(pk.range_m), pk)
		W_LAUNCH:
			var key := slot * 64 + (b & 63)
			_drop_copy(key)
			var pk := _pk_of(rp, b >> 6)
			if b >> 6 == SRC_PYLON and (pk == null or pk.kind != ProjectileKind.MISSILE):
				pk = _pk_of(rp, SRC_PYLON + 1)  # (the launch byte's 3 is either pylon: the right's when the left's isn't a missile)
			if pk == null or pk.kind != ProjectileKind.MISSILE or _live.size() >= MAX_LIVE:
				return
			var n := 0
			for k: int in _copies:
				if k / 64 == slot:
					n += 1
			if n >= MAX_MISSILES:
				return
			var p := _make(pk, from, vel, 0.0, false, slot)
			p.key = key
			p.fuel = pk.fuel
			p.life = pk.fuel + MISSILE_COAST
			_copies[key] = p
			_live.append(p)
			if _log:
				LogBatch.out("PJ COPY slot %d's missile %d drawn here, from %s" % [slot, b & 63, from.snapped(Vector3.ONE)])
		W_MSL:
			var p: Proj = _copies.get(slot * 64 + (b & 63))
			if p != null:
				p.pos = from
				p.vel = vel
				p.gone = 0.0
		W_GONE:
			var p: Proj = _copies.get(slot * 64 + (b & 63))
			if p != null:
				_drop_copy(p.key)
			if (b & 64) != 0 and near:
				var pk := _pk_of(rp, SRC_RACK) if p == null else p.pk
				if pk == null:
					pk = _pk_of(rp, 1)
				if pk != null:
					_burst_fx(from, pk, vel.normalized())


## A missile's place on the shot wire only within WIRE_R of this machine: the wire's shots are kept to 1/32 m from its batch's
## first (Net.send_shot, 1024 m either way), and this machine's own rounds share the batch. Further off, its copies fly on
## by themselves and end after 1.5 s without word (_missile).
func _wire_ok(at: Vector3) -> bool:
	return w.player != null and at.distance_squared_to(w.player.pos) < WIRE_R * WIRE_R


func _drop_copy(key: int) -> void:
	var p: Proj = _copies.get(key)
	if p == null:
		return
	var i := _live.find(p)
	_end(p)
	if i >= 0:
		_live.remove_at(i)


## What that machine's gun in hand `src` (0 / 1), or its racks (SRC_RACK), or a mod's gun on its left / right pylon (SRC_PYLON / + 1,
## list item 6), fires: its file here, by its livery.
func _pk_of(rp, src: int) -> ProjectileKind:
	if rp == null or rp.model == null:
		return null
	return kind_of(rp.model.livery, src)


## (_pk_of; Weapons.warm_projectiles: another machine's kit) What a livery's hand gun, racks or pylon gun fires (null: none).
static func kind_of(liv: Dictionary, src: int) -> ProjectileKind:
	if src == SRC_RACK:
		var it := Equipment.item("racks", String(liv.get("rack", "")))
		return it.get("pj", null)
	if src == SRC_PYLON or src == SRC_PYLON + 1:
		var pg := Livery.pylon_gun(liv, src - SRC_PYLON)
		return Equipment.gun_stats(pg).get("pj", null) if pg != "" else null
	if src > 1:
		return null
	return Equipment.gun_stats(Livery.gun_of(liv, src)).get("pj", null)


## Room for another missile of mine (MAX_MISSILES, MAX_LIVE)?
func can_launch(ai := false) -> bool:
	return (_ai_n < MAX_AI_MISSILES if ai else _mine_n < MAX_MISSILES) and _live.size() < MAX_LIVE


## PvP: the rivals my missiles are on their way at (MissileLock's MISSILE LOCK word to them): bit 1 << slot each.
func rivals_inbound() -> int:
	var on := 0
	if _mine_n <= 0:
		return 0
	for p in _live:
		if p.mine and p.rp != null and is_instance_valid(p.rp):
			on |= 1 << clampi(int(p.rp.slot), 0, 30)
	return on


## (tests) Projectiles flying, of them this machine's missiles, beams drawn.
func counts() -> Vector3i:
	return Vector3i(_live.size(), _mine_n, _beams.size())
