class_name TsfBodies
extends RefCounted
## TSF-to-TSF collision: two machines that run into each other are shoved apart. No damage:
## a vertical capsule each (R in XZ, the feet to LaserNet.body_top in height), checked between
## every pair close enough to matter, in flight order. The overlap is
## pushed out and the closing speed taken out of them both, with some bounce (a hard one: SLAM); a real knock jars the cockpit, clangs, staggers the machine, and now and then
## the one you hit says something about it.
## Who moves what (like the BETA body push and prop crashes): this machine's own pilot is
## pushed here, on every client; the host pushes its AI wingmen; a remote player's machine is
## only an obstacle here (their own client pushes them). Pinned, downed, parked or crashing
## machines don't move: they're just in the way.
## Formation slots (scripts/formation.gd MIN_SEP 30 m, the wing's 60-200 m, a story flight's
## 35 m apron and 70 m+ slots) are all well outside 2 * R, so holding formation never bumps.

const R := 5.75  # m: a TSF's reach in XZ (6.1 m from its middle to the shoulder blocks' edge, measured on the F-4J): two touch at 11.5 m (4.5 and 9 till 2026-12-23: shoulders went into each other)
const NEAR := 2.0 * R
const BOUNCE := 0.5  # restitution: of the closing speed, sent back apart (shared between movers)
## The AI see each other coming: inside AVOID they steer apart (harder the closer and the faster
## they're closing), so a wing weaving through a fight rarely actually touches. The player
## gets no such help (and the AI give way to the player too, as far as they can).
const AVOID := 45.0
const AVOID_ACC := 40.0  # m/s^2 at contact, from the gap alone
const AVOID_MAX := 160.0  # m/s^2 at most (on top of their own steering, which is fighting it)
const KICK_MAX := 18.0  # m/s of closing speed that comes back as bounce, at most
const FELT := 2.5  # m/s closing: below this it's a lean, not a knock (no jolt, no sound)
## A SLAM (the Developer 2026-12-23: "let the TSFs slam into each other for a slight stagger or something"): harder than this and
## neither goes on into the other: the one running in is stopped, the one it hit is shoved, both lurch, and for a moment neither
## has its feet under it (_reel: what its pilot asks of it only half comes). No damage.
const SLAM := 15.0  # m/s closing
const SLAM_FULL := 60.0  # m/s: as bad as it gets
const SLAM_T := Vector2(0.35, 0.8)  # s
const SLAM_GRIP := 0.3  # of its steering it keeps, at the first of it
const SHOVE_MAX := 24.0  # m/s at most the one that was hit is given
const BUMP_GAP := 0.6  # s between felt knocks for one machine
const BARK_MIN := 3.0  # m/s closing for the bumped pilot to bother saying anything
const BARK_GAP := 14.0  # s between any two bump barks
const BARK_P := 0.75
## Free-form barks (data/radio_lines.json) by the bumped machine's callsign.
const BARKS := {"01": ["bump_01_a", "bump_01_b"], "02": ["bump_02_a", "bump_02_b"], "03": ["bump_03_a", "bump_03_b"]}

var m  # main.gd
var bumps := 0  # (tests)
var cost_us := 0  # total µs in update, and how many ticks (tests: the per-tick cost)
var ticks := 0
var _t := 0.0
var _bump := {}  # body key -> time of its last felt knock
var _bark_t := -100.0
var _b: Array = []  # this tick's bodies (reused)


func _init(main) -> void:
	m = main


func update(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_t += dt
	if not _reels.is_empty():
		_reel()
	if _skip > 0:
		_skip -= 1
	else:
		_skip = _broad(dt)
		if _skip < 0:
			_skip = 0
			_pairs(dt)
	cost_us += Time.get_ticks_usec() - t0
	ticks += 1


var slams := 0  # (tests)
var _reels := {}  # body -> [till, how long, its speed last tick]


## Off balance: of what changed in its speed since last tick (its pilot's doing), only part of it comes, more as it recovers.
func _reel() -> void:
	for body in _reels.keys():
		var e: Array = _reels[body]
		if not is_instance_valid(body) or _t >= float(e[0]) or not body.alive or body.downed or body.pinned:
			_reels.erase(body)
			continue
		var g := lerpf(1.0, SLAM_GRIP, clampf((float(e[0]) - _t) / float(e[1]), 0.0, 1.0))
		var was: Vector3 = e[2]
		body.vel.x = was.x * 0.985 + (body.vel.x - was.x) * g
		body.vel.z = was.z * 0.985 + (body.vel.z - was.z) * g
		e[2] = body.vel


func reeling(body) -> bool:
	return _reels.has(body)


func _slam(e: Array, k: float, from: Vector3) -> void:
	var body = e[0]
	var mo = Game.weapons.model if body == m.player and Game.weapons != null else body.get("model")
	if mo is MechModel:
		mo.impact(0.6 + 0.9 * k, Basis(Vector3.UP, float(body.yaw)).inverse() * from)
	if body is Reaver:
		body.rammed(k)
	elif e[4]:
		var s := lerpf(SLAM_T.x, SLAM_T.y, k)
		_reels[body] = [_t + s, s, body.vel]


## Broad phase: positions only. Returns -1 if some pair is in reach (do the full pass), else
## how many ticks nothing can close the smallest gap even head-on at the fastest one's speed.
var _skip := 0
var _pp := PackedVector3Array()


func _broad(dt: float) -> int:
	_pp.clear()
	var p: PilotMech = m.player
	var vmax := p.vel.length()
	_pp.append(p.pos)
	for w in Game.wing:
		_pp.append(w.pos)
		vmax = maxf(vmax, (w.vel as Vector3).length())
	for r in Reaver.all:  # (THE REAVER: a body too, its dashes from nothing to DASH_V at once)
		if not r.dead:
			_pp.append(r.pos)
			vmax = maxf(vmax, Reaver.DASH_V)
	var g2 := INF
	var n := _pp.size()
	for i in n:
		var a := _pp[i]
		for j in range(i + 1, n):
			var b := _pp[j]
			var dx := a.x - b.x
			var dz := a.z - b.z
			g2 = minf(g2, dx * dx + dz * dz)
			# Only a clear formation needs the exact minimum to schedule the next check.
			if g2 <= (AVOID + 1.0) * (AVOID + 1.0):
				return -1
	var gap := sqrt(g2) - AVOID - 1.0
	return clampi(int(gap / (2.0 * vmax + 1.0) / dt) - 1, 0, 30)


func _pairs(dt: float) -> void:
	var host := Net.is_host()
	_b.clear()
	var p: PilotMech = m.player
	var dr: DeckRecovery = DeckRecovery.live if DeckRecovery.live != null and is_instance_valid(DeckRecovery.live) else null
	if p.alive and p.phase == "mech" and (dr == null or not dr.caught(null)):  # (the deck crew bringing it in: no bumps)
		var held: bool = p.downed or p.pinned or p.rise_t > 0.0
		_b.append([p, p.pos, p.vel, LaserNet.body_top(p.stance) if not held else 5.0, not held])
	for w in Game.wing:
		if not w.alive or w.phase != "mech":
			continue
		if w is Wingman:
			var wm: Wingman = w
			if dr != null and dr.caught(wm):
				continue
			var fixed: bool = wm.downed or wm.pinned or wm.story_park or wm._crash_t >= 0.0 or wm._rise_t > 0.0
			_b.append([wm, wm.pos, wm.vel, LaserNet.body_top(wm.model.stance) if not (wm.downed or wm.pinned) else 5.0, host and not fixed])
		elif w is RemotePilot:
			var rp: RemotePilot = w
			if rp._wrecked or rp._out:
				continue
			_b.append([rp, rp.pos, rp.vel, LaserNet.body_top(rp.stance) if not (rp.downed or rp.pinned) else 5.0, false])
	for r in Reaver.all:
		if not r.dead and not r.show_off:
			_b.append([r, r.pos, r.vel, Reaver.BODY_HI, not r.puppet])
	var n := _b.size()
	var sc := not SupportCarry.idle()  # (THE SUPPORT CARRY: machines holding each other don't shove each other off)
	# The eligible bodies can differ from _broad's. Reject distant pairs using
	# packed positions before accessing the body records or testing exceptions.
	_pp.resize(n)
	for i in n:
		_pp[i] = _b[i][1]
	for i in n:
		var a: Array = _b[i]
		var pa := _pp[i]
		for j in range(i + 1, n):
			var pb := _pp[j]
			var dx := pa.x - pb.x
			if absf(dx) >= AVOID:
				continue
			var dz := pa.z - pb.z
			var d2 := dx * dx + dz * dz
			if d2 >= AVOID * AVOID:
				continue
			var b: Array = _b[j]
			if not (a[4] or b[4]):
				continue  # nothing this machine moves
			if sc and SupportCarry.paired(a[0], b[0]):
				continue
			var rv: Reaver = b[0] if b[0] is Reaver else null  # (they're last on the list)
			if rv != null and (a[0] is Reaver or rv.held_apart(a[0])):
				continue
			if pa.y >= pb.y + float(b[3]) + 10.0 or pb.y >= pa.y + float(a[3]) + 10.0:
				continue  # one passing (well) over the other
			var near := NEAR if rv == null else Reaver.TOUCH
			if d2 >= near * near or pa.y >= pb.y + float(b[3]) or pb.y >= pa.y + float(a[3]):
				if rv == null:  # (how near they stand to THE REAVER is their fight's: Wingman._rv_think, MeleeAI)
					_avoid(a, b, dx, dz, sqrt(d2), dt)
				continue
			_contact(a, b, dx, dz, sqrt(d2), dt, near)
			# A shove changes both positions for later pairs. _avoid only changes velocity.
			pa = a[1]
			_pp[j] = b[1]


## One pair in contact: `nx/nz` from b to a.
func _contact(a: Array, b: Array, dx: float, dz: float, d: float, dt: float, near := NEAR) -> void:
	var nrm := Vector3(dx, 0, dz) / d if d > 0.01 else Vector3(1, 0, 0)
	var depth := near - d
	var va: Vector3 = a[2]
	var vb: Vector3 = b[2]
	var was := Vector3(dx - (va.x - vb.x) * dt, 0, dz - (va.z - vb.z) * dt)  # (where they stood to each other a tick ago)
	if was.dot(nrm) < 0.0 and was.length() > 0.5:
		nrm = was.normalized()  # (so fast it was past the middle already: back out the side it came in by, not on through)
		depth = near + d
	var closing := (vb - va).dot(nrm)  # > 0: running into each other
	var share_a := 0.5 if a[4] and b[4] else (1.0 if a[4] else 0.0)
	var share_b := 1.0 - share_a if b[4] else 0.0
	# All of the closing speed taken out, and some of it sent back. The one hit is shoved, never launched: past SHOVE_MAX it's
	# the one running in that loses it.
	var kick := maxf(closing, 0.0) + clampf(closing, 0.0, KICK_MAX) * BOUNCE
	var ka := kick * share_a
	var kb := kick * share_b
	if a[4] and b[4]:
		if -va.dot(nrm) < vb.dot(nrm):
			ka = minf(ka, SHOVE_MAX)
			kb = kick - ka
		else:
			kb = minf(kb, SHOVE_MAX)
			ka = kick - kb
	_move(a, nrm * depth * share_a, nrm * ka)
	_move(b, -nrm * depth * share_b, -nrm * kb)
	if closing < FELT:
		return
	bumps += 1
	var p: PilotMech = m.player
	var mine: bool = a[0] == p or b[0] == p
	if m.shots_dir != "":
		LogBatch.out("TSFBUMP %s <-> %s at %.1f m/s closing (overlap %.1f m)" % [_name(a[0]), _name(b[0]), closing, depth])
	var hard := clampf((closing - SLAM) / (SLAM_FULL - SLAM), 0.0, 1.0)
	if closing > SLAM:
		slams += 1
		if Game.gore and minf((a[1] as Vector3).y, (b[1] as Vector3).y) - Terrain.ground(a[1]) < 2.0:
			var mid: Vector3 = ((a[1] as Vector3) + (b[1] as Vector3)) * 0.5
			Game.gore.dirt(Vector3(mid.x, Terrain.ground(mid), mid.z), 1.6 + 1.4 * hard, 8)
	for e in [a, b]:
		var body = e[0]
		if _t - float(_bump.get(body, -100.0)) < BUMP_GAP:
			continue
		_bump[body] = _t
		if closing > SLAM:
			_slam(e, hard, -nrm if e == a else nrm)
		var side := signf(nrm.dot(Basis(Vector3.UP, float(body.yaw)).x)) * (1.0 if e == a else -1.0)
		if body == p:
			# The cockpit: thrown against the straps, a deep clang through the frame, a stagger.
			var k := clampf((closing - FELT) / 18.0, 0.0, 1.0)
			p.jolt.emit(0.15 + 1.3 * k)
			m.cockpit.trauma = maxf(m.cockpit.trauma, 0.15 + 0.7 * k)
			p.yaw_rate += side * (0.15 + 0.7 * k)
			p.roll += side * (0.04 + 0.22 * k)
			m.sfx.play("crest_clang" if closing > 9.0 else "claw_hit", lerpf(-12.0, -1.0, k), 0.1)
		elif body is Wingman:
			(body as Wingman).struggle = maxf((body as Wingman).struggle, 0.35 + minf(closing / 25.0, 0.6))
		if body != p and not mine and e == a:
			m.sfx.play("crest_clang" if closing > SLAM else "claw_hit", -6.0 + 4.0 * hard, 0.1, (e[1] as Vector3).distance_to(p.pos))
	if not b[0] is Reaver:
		_bark(a, b, closing, mine)


## Two closing in: each AI pilot in the pair eases off sideways (along the line between them).
func _avoid(a: Array, b: Array, dx: float, dz: float, d: float, dt: float) -> void:
	var nrm := Vector3(dx, 0, dz) / maxf(d, 0.01)
	var closing := ((b[2] as Vector3) - (a[2] as Vector3)).dot(nrm)
	# The gap pushing them apart, and whatever braking it takes to kill the closing speed before
	# they touch (v^2 / 2s, with a margin).
	var room := maxf(d - NEAR - 2.0, 1.0)
	# (a sparring TSF (DuelPuppet) closes to a blade's length on purpose: it doesn't give way; it held at
	# ~35 m and never came in to fight, the Developer 2026-10-16)
	var ai_a: bool = a[4] and a[0] is Wingman and not ((a[0] as Wingman).puppet is DuelPuppet)
	var ai_b: bool = b[4] and b[0] is Wingman and not ((b[0] as Wingman).puppet is DuelPuppet)
	if not (ai_a or ai_b):
		return
	var brake := maxf(closing, 0.0) * maxf(closing, 0.0) / (2.0 * room) * 1.5 / (2.0 if ai_a and ai_b else 1.0)
	var acc := minf(AVOID_ACC * (1.0 - d / AVOID) + brake, AVOID_MAX) * dt
	if ai_a:
		_move(a, Vector3.ZERO, nrm * acc)
	if ai_b:
		_move(b, Vector3.ZERO, -nrm * acc)


func _move(e: Array, push: Vector3, dv: Vector3) -> void:
	if not e[4]:
		return
	var body = e[0]
	body.pos += push
	body.vel += dv
	e[1] = body.pos
	e[2] = body.vel


## The bumped one (not this machine's own pilot) tells them about it, now and then.
func _bark(a: Array, b: Array, closing: float, mine: bool) -> void:
	if closing < BARK_MIN or _t - _bark_t < BARK_GAP or m.radio == null:
		return
	var who = b[0] if a[0] == m.player else (a[0] if b[0] == m.player else (a[0] if randf() < 0.5 else b[0]))
	if not mine and randf() < 0.5:
		return  # two AI bumping each other: less often
	var cs := String(who.callsign)
	if not BARKS.has(cs) or (who is Wingman and ((who as Wingman).panic != "" or (who as Wingman).downed)) \
			or (who is RemotePilot and Net.is_human(int(who.slot))):
		return
	_bark_t = _t
	if randf() > BARK_P:
		return
	var ids: Array = BARKS[cs]
	var id := String(ids[randi() % ids.size()])
	if m.shots_dir != "":
		LogBatch.out("TSFBARK %s" % id)
	m.radio.event(id, true)


func _name(body) -> String:
	return "ME" if body == m.player else "THE REAVER" if body is Reaver else String(body.callsign)
