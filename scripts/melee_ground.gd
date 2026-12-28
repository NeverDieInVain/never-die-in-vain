extends RefCounted
## THE AI'S GROUND SWORD STYLE (for 0.8.0, the Developer 2026-12-27: "sword TSFs might need reworking based on the move updates, so
## they can do those moves and use swords properly"). MeleeAI's fight on its feet against the BETA with the player's own moves
## (SwordGround, sword_chain.gd: the same clips, speeds, live spans and damage), in place of its one slow cut at a time:
##   the chain      A, B, C, the finisher linked at the player's own link point, each cut turned onto the next thing in
##                  reach and stepped into it (SwordCqb.COMBO_STEP_*), pitched down onto the small ones
##   THE 360 SLASH  a crowd all round it, the turn held on while they're still there
##   a parry's or an opening's counter: the finisher (two hands), else straight into the chain
## and the footing a pilot who knows the blade keeps: let them come, face the mass, cut them as they arrive giving ground
## slowly, out by the open side before it's buried. How long a chain, how well it's turned, how soon it's out: its class (sk).
## A TSF, THE REAVER, a Fort-class's knee, the NOE drive-by and the jumps stay MeleeAI's. --melee-ground=off: as before.

const Chain := SwordGround.Chain
static var off := "--melee-ground=off" in OS.get_cmdline_user_args()
static var _out_off := "--melee-out=off" in OS.get_cmdline_user_args()
static var _wary_off := "--melee-wary=off" in OS.get_cmdline_user_args()

const LOOK_R := 60.0  # m round it the crowd is counted
const CLOSE_R := 42.0  # m: and a pilot with the tactics goes while its back is still open, by who is this near (CLOSE_N: tactics 0.5, 1)
const CLOSE_N := [18.0, 9.0]
const BURIED_N := 14  # small ones within BURIED_R: out of there (a pilot with the tactics: sooner by what's behind it)
const BURIED_R := 26.0
const ROUND_N := 3  # this many in the blade's reach, one or more behind the shoulders: THE 360 SLASH
const TURNS := 3  # turns held on at most
const FACE_CUT := 0.9  # rad off the nose a cut is begun at
const STEP_R := 13.0  # m past its reach a cut may step in from (x tactics)
const PRIZE_S := 5.0  # s it stays on a Destroyer-class it has stopped on the blade: round to its flank, and in
const STALL_V := 9.0  # m/s: a Destroyer-class slower than this can be cut from the side
const WAIT_R := 70.0  # m: BETA coming this near are waited for, not run at

var m
var w
var gi := -1  # the move under way (SwordGround's index; 4 with two swords is Chain.SCISSOR: `scissor`)
var scissor := false
var links := 0  # cuts of the chain still to come
var turns := 0
var u := 0.0
var _stroke := 0
var _vs := Vector3.ZERO  # the way the cut goes
var _step_v := 0.0
# the crowd, counted once a think
var n_round := 0  # in the blade's reach
var n_back := 0  # of those behind the shoulders
var n_near := 0  # within BURIED_R
var n_mid := 0  # within CLOSE_R
## THE BIG ONES ABOUT (2026-12-27: half of what put a sword pilot down was a Destroyer-class it wasn't minding: beside it as it cut,
## or a second one while it stood braced for the first): a pilot with the tactics keeps off the moving ones' bodies and lanes, and goes
## when there are D_MANY of them round it.
const D_KEEP := 48.0  # m
const D_MANY := 2
var pouncer := {}  # a Grappler-class leaping at it (or crouched for it)
var n_charge := 0  # coming at it within LOOK_R
var d_off := Vector3.ZERO  # the way off them (0..1, flat)
var n_big := 0  # Grappler-class within LOOK_R
var mass := Vector3.ZERO  # the way to the middle of those within LOOK_R (flat)
var way_out := Vector3.ZERO
var prize := {}  # the Destroyer-class it has just stopped (Wingman._brace_ram)
var _prize_end := 0.0


func _init(owner) -> void:
	m = owner
	w = owner.w


## A green pilot (a ROOKIE) with rounds left: the sword's the side arm, fought as it was before this style, on the move. Stood to
## cut with guns that could be firing, they were lost more often (the wing's own loadouts, 2026-12-27). Out of rounds, or never
## any: this style. --melee-gunner=off: this style for them too.
static var _gunner_off := "--melee-gunner=off" in OS.get_cmdline_user_args()

func green_gunner() -> bool:
	return not _gunner_off and m._s("tactics") < 0.5 and not w.dry()


## Fought this way: the wing's own, a BETA in front of it, on its feet with a sword in hand.
func on() -> bool:
	return not off and not green_gunner() and not m.hostile and not m.sim and m.foe.get("k", "") == "beta" and (m.blade == "sword" or m.blade == "dual") and MechModel.is_v3(w.model.style)


func busy() -> bool:
	return m.act == "ground"


## Stopped one on the guard: now for its flank.
func caught(c: Dictionary) -> void:
	prize = c
	_prize_end = m._clock + PRIZE_S


func on_prize() -> bool:
	if prize.is_empty():
		return false
	if prize.has("tun"):
		TunnelSwarm.renew(prize)
	if m._clock > _prize_end or not bool(Swarm.balive(prize)) or (float(Swarm.bv_or(prize, 0.0)) > STALL_V and w._ram_plan == Vector2.ZERO) or buried():
		prize = {}
		return false
	m.foe = {"k": "beta", "c": prize}
	return true


## (once a think) who's round it.
func look() -> void:
	n_round = 0
	n_back = 0
	n_near = 0
	n_mid = 0
	n_big = 0
	n_charge = 0
	pouncer = {}
	d_off = Vector3.ZERO
	mass = Vector3.ZERO
	var sw: Swarm = Game.swarm
	if sw == null:
		return
	var fwd := -Basis(Vector3.UP, w.yaw).z
	var r: float = m.reach()
	var quad := [0, 0, 0, 0, 0, 0, 0, 0]
	for c in SwordCqb._about(w.pos, LOOK_R):
		if not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)):
			continue
		var to: Vector3 = Swarm.bpos(c) - w.pos
		to.y = 0.0
		var d := to.length()
		var dir := to / maxf(d, 0.1)
		var kind := String(Swarm.bkind(c))
		var wt := 1.0
		if kind == "grappler":
			n_big += 1
			wt = 3.0
			if c.has("swing") and int(c["swing"]["a"]) == Swarm.ATK_POUNCE and c["swing"]["p"] == w:
				pouncer = c
		elif kind == "destroyer":
			wt = 4.0
			if float(Swarm.bv_or(c, 0.0)) > STALL_V and not (not prize.is_empty() and is_same(prize, c)):
				var yw := float(Swarm.byaw(c))
				if Vector3(-sin(yw), 0.0, -cos(yw)).dot(-dir) > 0.5:
					n_charge += 1
				d_off -= dir * maxf(1.0 - d / D_KEEP, 0.0)
		if d < CLOSE_R:
			n_mid += 1 if wt < 3.0 else 2
		if d < BURIED_R:
			n_near += 1
		if d < r + 5.0 and kind != "destroyer":
			n_round += 1
			if dir.dot(fwd) < 0.2:
				n_back += 1
		mass += dir * wt * (1.0 - d / (LOOK_R * 1.3))
		quad[int(fposmod(atan2(dir.x, dir.z), TAU) / TAU * 8.0) % 8] += wt
	var best := 0
	var bs := INF
	for i in 8:
		var s: float = quad[i] * 2.0 + quad[(i + 1) % 8] + quad[(i + 7) % 8]
		if s < bs:
			bs = s
			best = i
	var a := (best + 0.5) / 8.0 * TAU
	way_out = Vector3(sin(a), 0.0, cos(a))
	if mass.length() > 0.3:
		way_out = (way_out - mass.normalized() * 0.5).normalized()


func wary() -> bool:
	return not _wary_off and m._s("tactics") >= OUT_TAC and not green_gunner()


## In over its head: time to be somewhere else. A poor pilot sees it late.
func buried() -> bool:
	var tac: float = m._s("tactics")
	var hurt: bool = float(w.parts["torso"]) < PilotMech.PART_MAX["torso"] * 0.5
	if wary() and n_charge >= D_MANY:
		return true  # (no place to stand and cut: somewhere else, and let them come round again)
	if tac >= OUT_TAC and not _out_off and not green_gunner() and n_mid >= int(lerpf(CLOSE_N[0], CLOSE_N[1], (tac - 0.5) * 2.0) * (0.6 if hurt else 1.0)):
		return true  # (the herd's arriving: a few cut, and off before it closes round)
	return w.latched >= 2 or n_near + n_back * 2 >= int(lerpf(26.0, BURIED_N, tac) * (0.6 if hurt else 1.0))


## THE BREAK-OUT (for 0.8.0, the measure 2026-12-27: sword pilots stood among 20 and more with nine tenths of their fuel left, their
## jump out 100 m long and down in the same herd): the way to the emptiest ground a long, low burst can reach, clear of it on the way
## and by the time it's down. What comes after them comes strung out, the quick ones first: met one by one. [the way (flat), m/s, m/s up] or
## [] (no clear way; or a pilot without the tactics for it: the short jump, as it was).
const OUT_R := [130.0, 210.0]  # m
const OUT_V := 72.0  # m/s at most, the NOE's own 82 under it
const OUT_FUEL := 3.0  # % more than a jump's
static var OUT_TAC := 0.5 if "--melee-green=off" in OS.get_cmdline_user_args() else 0.25  # (a ROOKIE has 0.3: late to see it and not far, but out)
const OUT_TOP := 24.0  # m up at most

func break_out() -> Array:
	var tac: float = m._s("tactics")
	var sw: Swarm = Game.swarm
	if off or _out_off or sw == null or tac < OUT_TAC or green_gunner() or w.propellant < 20.0 or w._legless():
		return []
	var room: float = clampf(w._ceiling - 4.0 - (w.pos.y - w.agl), 5.0, OUT_TOP)
	var over := room > 20.0  # (nothing looking: over the tall ones' heads; else low, by a way that's clear of them)
	var vy := sqrt(2.0 * m.HOP_G * room)
	var tf: float = maxf(2.0 * vy / m.HOP_G, 2.4)
	var r0 := minf(OUT_R[1] * lerpf(0.7, 1.0, tac), OUT_V * tf)
	var r1 := minf(OUT_R[0], r0)
	const N := 16
	var land0 := PackedFloat32Array()  # how thick it is where each way comes down: the long one, the shorter one
	var land1 := PackedFloat32Array()
	var way := PackedFloat32Array()  # and on the way there (it flies low: a tall body in the path is a wreck)
	land0.resize(N)
	land1.resize(N)
	way.resize(N)
	var a0 := randf() * TAU / N
	var dirs := PackedVector2Array()
	for i in N:
		dirs.append(Vector2.from_angle(a0 + i * TAU / N))
	for c in Wingman._pg_near(sw, w.pos, r0 + 60.0):  # (one look over them all, a jump out: never a search a way)
		var p: Vector3 = Swarm.bpos(c)
		var q := Vector2(p.x - w.pos.x, p.z - w.pos.z)
		var big: bool = String(Swarm.bkind(c)) in ["grappler", "destroyer"]
		var k := 3.0 if big else 1.0
		for i in N:
			var al := q.dot(dirs[i])
			var side := absf(q.cross(dirs[i]))
			if al > 4.0 and al < r0 and side < (16.0 if big else 7.0):
				way[i] += 6.0 if big else 0.6
			if side < 55.0:
				if absf(al - r0) < 55.0:
					land0[i] += k
				if absf(al - r1) < 55.0:
					land1[i] += k
	var opts := []
	for i in N:
		var dir := Vector3(dirs[i].x, 0.0, dirs[i].y)
		for j in 2:
			var r := r0 if j == 0 else r1
			opts.append([(land0[i] if j == 0 else land1[i]) + way[i] * (0.25 if over else 1.0) - dir.dot(way_out) * 4.0 - r * 0.03 + _astray(w.pos + dir * r), dir, r])
	opts.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
	for k in mini(opts.size(), 8):
		var dir: Vector3 = opts[k][1]
		var r: float = opts[k][2]
		var land: Vector3 = w.pos + dir * r
		var y := Terrain.height(land.x, land.z)
		if absf(y - w.pos.y) > 30.0 or not Wingman._sight(w.pos + Vector3(0, 9, 0), Vector3(land.x, y + 9.0, land.z)) or not w._dash_clear(dir, 45.0 if over else r):
			continue
		return [dir, r / maxf(tf, 0.5), vy]
	return []


## Coming down off a break-out (MeleeAI.vertical, each tick): is it onto a tall one's back, or into a crowd? Then it stays up on its
## units, carried on over them, for HOLD_S at most: looked at a few times a second.
const HOLD_S := 2.6
const HOLD_BURN := 3.2  # % a second
const HOLD_CROWD := 7  # small ones where it would land
var _hold := 0.0  # s held, this jump
var _look_t := 0.0
var _bad := false
var _back := -INF  # the top of a tall one's back it's about to pass over: up past it
const HOLD_BACK_S := 5.0
const LAND_CLEAR := 1.3  # s of a charge ahead of it kept clear of

## How fast it goes up while it's held (over a back it'd scrape, as far as the ceiling lets it).
func hold_vy() -> float:
	return clampf((minf(_back, w._ceiling - 4.0) - w.pos.y) * 2.5, 0.0, 14.0) if _back > -INF else 0.0


func holds_up(dt: float, ground: float) -> bool:
	if _out_off or w.vel.y > 0.0 and _back == -INF or w.agl < 6.0 or m._s("tactics") < OUT_TAC or _hold > (HOLD_BACK_S if _back > -INF else HOLD_S) * m._s("tactics") or w.propellant < 12.0:
		return false
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.12
		_bad = false
		_back = -INF
		var vy: float = w.vel.y
		var t: float = (vy + sqrt(vy * vy + 2.0 * m.HOP_G * maxf(w.pos.y - ground, 0.0))) / m.HOP_G
		var at := Vector3(w.pos.x + w.vel.x * t, 0.0, w.pos.z + w.vel.z * t)
		var small := 0
		var half := Vector2(at.x - w.pos.x, at.z - w.pos.z).length() * 0.5
		for c in Wingman._pg_near(Game.swarm, Vector3((at.x + w.pos.x) * 0.5, ground, (at.z + w.pos.z) * 0.5), half + 60.0):  # (all the way there)
			var kind := String(Swarm.bkind(c))
			var yw := float(Swarm.byaw(c))
			var q: Vector3 = Swarm.bpos(c) + Vector3(-sin(yw), 0.0, -cos(yw)) * float(Swarm.bv_or(c, 0.0)) * t
			var d := Vector2(q.x - at.x, q.z - at.z).length()
			if kind == "destroyer" and not _wary_off:
				# (and over its back on the way down: how high is it as it passes?)
				var p0: Vector3 = Swarm.bpos(c)
				var bv := Vector3(-sin(yw), 0.0, -cos(yw)) * float(Swarm.bv_or(c, 0.0))
				var rv := Vector2(bv.x - w.vel.x, bv.z - w.vel.z)
				var r0 := Vector2(p0.x - w.pos.x, p0.z - w.pos.z)
				var tc := clampf(-r0.dot(rv) / maxf(rv.length_squared(), 1.0), 0.0, t)
				if (r0 + rv * tc).length() < float(Swarm.KINDS[kind]["r"]) + 10.0 and w.pos.y + vy * tc - 0.5 * m.HOP_G * tc * tc < p0.y + float(Swarm.KINDS[kind]["h"]) + 5.0:
					_bad = true
					_back = maxf(_back, p0.y + float(Swarm.KINDS[kind]["h"]) + 5.0)
					continue
				# (or down in front of it, with no time to be out of its way)
				if bv.length() > STALL_V:
					var ahead := Vector3(at.x - q.x, 0.0, at.z - q.z)
					var al := ahead.dot(bv.normalized())
					if al > 0.0 and al < bv.length() * LAND_CLEAR and (ahead - bv.normalized() * al).length() < 20.0:
						_bad = true
						continue
			if kind == "destroyer" or kind == "grappler":
				if d < float(Swarm.KINDS[kind]["r"]) + (18.0 if kind == "destroyer" else 9.0):
					_bad = true
					break
			elif d < 18.0:
				small += 1
		_bad = _bad or small >= HOLD_CROWD
	if _bad:
		_hold += dt
		w.propellant = maxf(w.propellant - HOLD_BURN * dt * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
	return _bad


## No clear way out, and a pilot who'd see it (with them on the hull it jumps regardless).
func stays() -> bool:
	return not _out_off and m._s("tactics") >= OUT_TAC and w.latched < 2 and not green_gunner()


## On its way out on a jump: no setting its feet for a charge now (it stood there braced, the jump's fuel gone).
func away() -> bool:
	return not _out_off and not green_gunner() and m.engaged and m.mode == "boost" and not m._hop.is_empty()


## Up on a jump, over a Destroyer-class's back?
func over_them() -> bool:
	return not _out_off and not green_gunner() and m.mode == "boost" and not m._hop.is_empty() and w.agl > 15.0


## Too far from One to be any use: what a landing there costs.
func _astray(at: Vector3) -> float:
	var p = Game.player
	return maxf(Vector2(at.x - p.pos.x, at.z - p.pos.z).length() - 350.0, 0.0) * 0.06 if p != null and p.alive else 0.0


## Which of foot / noe / boost against this BETA ("": MeleeAI's own say).
func mode_for(d: float, fuel: float) -> String:
	var kind: String = m._foe_kind()
	if kind == "laser":
		return ""
	if fuel > 15.0 and "boost" in m.modes and buried() and m._clock - m._hop_at > 2.5 and (w.brace_id < 0 and w._ram_plan == Vector2.ZERO or _out_off):
		if w._hd_k >= 0 and not _out_off:  # (a dash has the legs: a jump begun now went nowhere, its fuel spent)
			if w._hd_ph != HardDash.PHASE_BRAKE and w._hd_ph != HardDash.PHASE_RECOVER or m._s("tactics") < OUT_TAC:
				return "foot"
			w._hd_stop()  # (its braking and its brace cut short by the jump, as the player's next press may)
		return "boost"
	if kind == "destroyer":
		return "foot"  # (never flown at: its charge is braced for or stepped out of, its side cut once it's stopped)
	if d > 260.0 and fuel > 30.0 and n_near == 0:
		return ""
	return "foot"


# --- the cuts ---

## A chain of `n` cuts begun (`first`: at the finisher, a counter's), or carried on.
func cut(n: int, first := 0) -> void:
	links = n - 1
	_begin(first)


func _begin(i: int) -> void:
	var mo: MechModel = w.model
	var dual: bool = m.blade == "dual" and mo.sword2_held
	scissor = dual and i == Chain.SCISSOR
	gi = i if dual or i < 4 else 3
	_state(0.0)
	m.cut_r = 0.0
	m._atk_n += 1
	m._go("ground", SwordGround.length(mo, mini(gi, SwordGround.FIN)))
	_state(0.0)
	_stroke = 0
	m._stat("cuts")
	m._stat("chain%d" % gi)
	_aim_at()


## The 360 slash (its parts: the slash, a turn held on, the finish).
func spin(part := SwordGround.SPIN) -> void:
	var mo: MechModel = w.model
	gi = part
	scissor = false
	links = 0
	if part == SwordGround.SPIN:
		turns = 0
		m._spin_cd = m.SPIN_CD / maxf(m._s("tactics"), 0.3)
		m._stat("spins")
	_state(0.0)
	m._go("ground", SwordGround.length(mo, part))
	_state(0.0)
	_vs = Vector3.ZERO
	_step_v = 0.0


## The next thing for the edge: turned onto it, stepped into it.
func _aim_at() -> void:
	var to: Vector3 = m._foe_pos() - w.pos
	to.y = 0.0
	var d := to.length()
	_vs = to / maxf(d, 0.1)
	_step_v = clampf(SwordCqb.COMBO_STEP_MIN + maxf(d - m._want_range_for(m.foe), 0.0) * SwordCqb.COMBO_STEP_K, 0.0, SwordCqb.COMBO_STEP_CAP)
	if d < m._want_range_for(m.foe) * 0.75:
		_step_v = 0.0


## The nearest thing the blade can have now (near its nose first); {} none. A Destroyer-class only when it's stopped, off its front.
func pick(reach_more: float) -> Dictionary:
	var sw: Swarm = Game.swarm
	var best := {}
	var bs := INF
	var fwd := -Basis(Vector3.UP, w.yaw).z
	for c in SwordCqb._about(w.pos, m.reach() + 10.0 + reach_more):
		if not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)):
			continue
		var kind := String(Swarm.bkind(c))
		if kind == "destroyer" and (float(Swarm.bv_or(c, 0.0)) > STALL_V or Swarm.frontal(c, Swarm.bpos(c) - w.pos)):
			continue
		var p: Vector3 = Swarm.bpos(c)
		var to := Vector3(p.x - w.pos.x, 0.0, p.z - w.pos.z)
		var d := to.length()
		var f := {"k": "beta", "c": c}
		if d > m._want_range_for(f) + reach_more or absf(p.y - w.pos.y) > 12.0:
			continue
		var s := d + (1.0 - to.dot(fwd) / maxf(d, 0.1)) * 14.0 - (12.0 if kind == "grappler" else 0.0)
		if s < bs:
			bs = s
			best = f
	return best


## (MeleeAI._acts, in the guard) the next attack, if there's one to make. True: it went.
func attack(dt: float) -> bool:
	if w.agl > 2.5 or m.mode == "noe":
		return false
	var tac: float = m._s("tactics")
	if n_round >= ROUND_N and n_back >= 1 and m._spin_cd <= 0.0:
		if randf() < tac * dt * 12.0:
			spin()
			return true
	if m._next > 0.0:
		return false
	var f := pick(STEP_R * tac)
	if f.is_empty():
		return false
	var off_nose := absf(wrapf(_yaw_to(Swarm.bpos(f["c"])) - w.yaw, -PI, PI))
	m.foe = f
	if off_nose > FACE_CUT:
		return false  # (turning onto it, move)
	cut(chain_n())
	return true


## Cuts in a chain: a rookie's one or two and a pause, a good pilot's all of it.
func chain_n() -> int:
	var full := 5 if m.blade == "dual" else 4
	return clampi(1 + int(round(m._s("tactics") * full + randf_range(-0.8, 0.4))), 1, full)


func _yaw_to(p: Vector3) -> float:
	return atan2(-(p.x - w.pos.x), -(p.z - w.pos.z))


## The move's own clock (MeleeAI._acts, act "ground").
func tick(_dt: float) -> void:
	var mo: MechModel = w.model
	u = minf(m.t / m._len, 1.0)
	_state(u)
	if SwordGround.is_spin(gi):
		if gi == SwordGround.SPIN and u >= SwordGround.spin_loop_u(mo) and _turn_on():
			spin(SwordGround.SPIN_LOOP)
		elif gi == SwordGround.SPIN_LOOP and u >= 1.0:
			spin(SwordGround.SPIN_LOOP if _turn_on() else SwordGround.SPIN_END)
		elif u >= 1.0:
			_done()
		return
	if u < SwordGround.live(mo, mini(gi, 3)).x * 0.7:
		if m._foe_alive():
			_aim_at()  # (till the edge comes down it's still turned onto what it's after)
		return
	if u < SwordGround.chain_u(mo, mini(gi, 3)):
		return
	if links > 0 and w.brace_id < 0 and not (m._react_at >= 0.0 and m._react_how != ""):
		var f := pick(STEP_R * m._s("tactics"))
		if not f.is_empty() and absf(wrapf(_yaw_to(Swarm.bpos(f["c"])) - w.yaw, -PI, PI)) < 2.0:
			m.foe = f
			links -= 1
			var full := 5 if m.blade == "dual" else 4
			_begin((gi + 1) % full)
			return
	if u >= 1.0:
		_done()


func _turn_on() -> bool:
	if turns >= int(TURNS * m._s("tactics") + 0.3):
		return false
	look()
	if n_round < 2:
		return false
	turns += 1
	return true


func _done() -> void:
	if not m._landed():
		m._stat("whiffs")
	gi = -1
	m._go("")
	m._next = randf_range(float(m.sk["tempo"][0]), float(m.sk["tempo"][1])) * (1.0 - m._s("tactics")) * 0.8


## Is the cut past stopping (the edge on its way)? Before it, a good read still turns it into the guard or the parry.
func committed() -> bool:
	return busy() and (SwordGround.is_spin(gi) or u > SwordGround.live(w.model, mini(gi, 3)).x * 0.6)


## The edge cutting now: its damage (0: not).
func edge() -> float:
	var mo: MechModel = w.model
	if gi < 0:
		return 0.0
	if gi <= SwordGround.FIN or scissor:
		var s := Chain.stroke(mo, mini(gi, SwordGround.FIN), u)
		if s != _stroke and s > 0:
			m._hits.clear()
			m._sfx("sword_swing", -4.0)
		_stroke = s if s > 0 else _stroke
		return Chain.damage(mo, mini(gi, SwordGround.FIN), u)
	return float(SwordGround.DMG[gi]) if SwordGround.live_now(mo, gi, u) else 0.0


## (Swarm.blade_hit's stagger: the two-handed chain's own)
func stagger() -> float:
	return float(Chain.STAGGER[gi]) if gi >= 0 and gi <= SwordGround.FIN and not w.model.sword_one_hand and not w.model.sword2_held else 0.0


## A Grappler-class's blow on the edge as it goes through: turned aside (SwordCqb._deflect_open's rule for a cut).
func deflects() -> bool:
	return busy() and gi >= 0 and u <= SwordGround.live(w.model, mini(gi, 3) if not SwordGround.is_spin(gi) else gi).y and u >= SwordGround.live(w.model, mini(gi, 3) if not SwordGround.is_spin(gi) else gi).x - 0.08


# --- the gunner's cut ---

## THE GUNNER'S CUT (0.8.0; measured: a gun + sword pilot's guard cuts nearly all missed, swung while it flew on at the gun fight's
## 150 km/h): what will be in the blade's reach as the edge comes down (its own way and this machine's, LEAD_S on) is stepped into,
## feet planted, turned onto, for the length of the cut; then the guns' way of moving again. The gun hand fires on all the while.
const LEAD_S := 0.35
const GUARD_AGL := 9.0  # m: a pilot kept this low by the ceiling comes down for it
const GUARD_STEP := 0.7  # of a sword fighter's step in (STEP_R x tactics)
const GUARD_LINKS := 3  # cuts at most before the guns' way again


func guarding() -> bool:
	return not off and busy() and not m.engaged


func guard_pick() -> Dictionary:
	var best := {}
	var bs := INF
	var more: float = STEP_R * GUARD_STEP * m._s("tactics")
	var own := Vector3(w.vel.x, 0.0, w.vel.z) * LEAD_S * 0.5
	for c in SwordCqb._about(w.pos, m.reach() + 14.0 + more + own.length()):
		if not bool(Swarm.balive(c)) or bool(Swarm.blatched(c)):
			continue
		var kind := String(Swarm.bkind(c))
		if kind == "destroyer":
			continue  # (its front: the guns, the dash, the brace)
		var p: Vector3 = Swarm.bpos(c)
		if absf(p.y - w.pos.y) > 12.0:
			continue
		var yw := float(Swarm.byaw(c))
		var to: Vector3 = p - w.pos - own + Vector3(-sin(yw), 0.0, -cos(yw)) * float(Swarm.bv_or(c, 0.0)) * LEAD_S
		var f := {"k": "beta", "c": c}
		var d := Vector2(to.x, to.z).length()
		if d > m._want_range_for(f) + more:
			continue
		d -= 10.0 if kind == "grappler" else 0.0  # (the one that clubs it down first)
		if d < bs:
			bs = d
			best = f
	return best


func guard_move(dt: float) -> void:
	move(dt)
	var hv := Vector3(w.vel.x, 0.0, w.vel.z)
	if hv.length() > SwordCqb.COMBO_STEP_CAP:
		hv = hv.limit_length(maxf(hv.length() - m.SKID_ACC * dt, 0.0))
		w.vel.x = hv.x
		w.vel.z = hv.z
	w.pos.x += w.vel.x * dt
	w.pos.z += w.vel.z * dt


# --- the model ---

## The move on the model, as the player's own is (SwordCqb: act "ground", the variant its index; two swords, whichever has the cut).
func _state(at: float) -> void:
	var mo: MechModel = w.model
	if mo.sword2_held:
		var both := scissor or SwordGround.is_spin(gi)
		var left := both or gi % 2 == 0
		var right := both or gi % 2 == 1
		mo.sword_act = "ground" if right else ""
		mo.sword_var = mini(gi, SwordGround.FIN) if not SwordGround.is_spin(gi) else gi
		mo.sword_u = at if right else 1.0
		mo.sword2_act = "ground" if left else ""
		mo.sword2_var = 2 if scissor else mo.sword_var
		mo.sword2_u = at if left else 1.0
		return
	mo.sword_act = "ground"
	mo.sword_var = gi
	mo.sword_u = at


func pose() -> void:
	var mo: MechModel = w.model
	_state(u)
	mo.sword2_seq = m._seq
	mo.sword2_brace = 0
	if m.engaged and m._foe_alive():
		# (pitched onto what it's cutting: SwordMoves' own limits)
		var p: Vector3 = m._foe_pos()
		var h: float = float(Swarm.KINDS.get(m._foe_kind(), {}).get("h", 3.0)) * 0.5
		var d := maxf(Vector2(p.x - w.pos.x, p.z - w.pos.z).length(), 6.0)
		mo.aim = Vector2(clampf(atan2(p.y + h - (w.pos.y + 11.0), d), deg_to_rad(SwordMoves.AIM_PITCH.x), 0.2), 0.0)


# --- its feet ---

## On its feet: let them come, face the mass, step into the cut, give ground while they're thick. MeleeAI._move_foot's place.
func move(dt: float) -> void:
	var to: Vector3 = m._foe_pos() - w.pos
	to.y = 0.0
	var d := to.length()
	var dir := to / maxf(d, 0.1)
	var tac: float = m._s("tactics")
	var want := Vector3.ZERO
	var acc: float = m.LEG_ACC
	var turn := 1.0
	if m._panic_t > 0.0 and m._panic_how == "bolt":
		want = -dir * m.RUN
	elif busy():
		if _vs != Vector3.ZERO:
			dir = _vs
			var lv := SwordGround.live(w.model, mini(gi, 3))
			turn = 3.0 if u < lv.y else 1.0
			if u < lv.x + 0.1:
				want = _vs * _step_v
				acc = 110.0
		elif way_out != Vector3.ZERO and tac >= 0.7:
			want = way_out * m.WALK  # (the 360 slash: working its way to the open side)
	elif m.act == "guard" or m.act == "parry" or m.act == "scrape":
		turn = 2.0
	else:
		var near: float = m._want_range_for(m.foe)
		if m._foe_kind() == "destroyer":
			_round(dt, to)
			return
		var coming: bool = m._foe_vel().dot(-dir) > 4.0
		if n_near >= 4 and tac >= 0.5 and d < near + 25.0:
			want = way_out * m.WALK * tac  # (thick in front: giving ground, the blade between it and them)
		elif d < near - 5.0:
			want = -dir * m.WALK
		elif d > near:
			if tac >= 0.5 and coming and d < WAIT_R:
				want = Vector3.ZERO  # (they come to the blade)
			else:
				want = dir * (m.RUN if d > 35.0 else m.WALK)
		turn = 1.6
	if wary() and m._panic_t <= 0.0 and w.brace_id < 0:
		var off: Vector3 = d_off + w._dz_shift / 40.0  # (off the moving ones' bodies, out of their lanes, whatever it's at)
		if off.length() > 0.15:
			want = (want * 0.5 + off.normalized() * m.RUN * minf(off.length() * 1.6, 1.0)).limit_length(m.RUN)
			acc *= 1.5
	if w.agl > 1.0:
		acc *= 0.3
	var hv := Vector3(w.vel.x, 0.0, w.vel.z)
	if w.agl < 1.0 and hv.length() > m.RUN * 1.3 and not busy():
		acc = m.SKID_ACC
	var dv := (want - hv).limit_length(acc * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	if not SwordGround.is_spin(gi) or not busy():
		m._face(dir, dt, turn)


## Round a Destroyer-class to its flank, clear of its nose; one on the move is left to come (the brace, the dodge).
func _round(dt: float, to: Vector3) -> void:
	var c: Dictionary = m.foe["c"]
	var want := Vector3.ZERO
	if float(Swarm.bv_or(c, 0.0)) <= STALL_V:
		var yw := float(Swarm.byaw(c))
		var nose := Vector3(-sin(yw), 0.0, -cos(yw))
		var side := Vector3(-nose.z, 0.0, nose.x)
		if side.dot(-to) < 0.0:
			side = -side
		var near: float = m._want_range_for(m.foe)
		var at: Vector3 = Swarm.bpos(c) + side * near * 0.9 - nose * 4.0
		if (-to).dot(side) < near * 0.6:
			at = Swarm.bpos(c) + side * near * 1.1 + nose * maxf((-to).dot(nose), 0.0)  # (out to the side first, not through it)
		var go := Vector3(at.x - w.pos.x, 0.0, at.z - w.pos.z)
		want = go.limit_length(1.0) * minf(go.length() * 2.5, m.RUN)
	elif to.length() > WAIT_R * 1.5:
		want = to.normalized() * m.RUN  # (nothing else about: up to where it'll charge)
	var dv := (want - Vector3(w.vel.x, 0.0, w.vel.z)).limit_length(m.LEG_ACC * 1.6 * dt)
	w.vel.x += dv.x
	w.vel.z += dv.z
	m._face(to.normalized(), dt, 1.8)
