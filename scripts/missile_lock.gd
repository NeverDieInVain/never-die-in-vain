class_name MissileLock
extends RefCounted
## THE MISSILE FIRE CONTROL (0.7.10; the Developer 2026-12-21: "we need a more cohesive missile system even though we don't
## have missiles in game, just the basics of a missile arm / lock on / mass fire"). One layer every missile launcher of a
## mod's uses: the pauldron racks (PauldronRack), a missile gun in a hand or on a pylon (Weapons._ml_trigger). The game has
## no missiles of its own: nothing here runs until a mod's launcher is pressed (Weapons.missile_lock is made then).
##
##   ARM      the launcher's key held (the racks' RACK SALVO, a gun's own trigger): the seeker is up, a circle on the HUD
##            as wide as its missile's "lock_cone" (ProjectileKind), out to its "lock_range".
##            WHO: every BETA in sight, however the swarm holds it: broken off (Swarm._active), still in its formation's mass or
##            dormant (MissileSeek: nobody is broken off for a lock), a Heavy Laser- and a Fort-class (big_rec, by the
##            Laser-class's and the Destroyer-class's rank).
##   LOCK     what's inside it locks ONE AT A TIME, each over "time_s": the BETA classes that matter first ("priority":
##            the biggest before the Soldier-class), the nearest first within a class; a PvP rival too (PvpMatch.is_foe).
##            Up to "max_locks" (0 or left out: the rack's salvo, a gun's rounds in its magazine; MAX at most), "per_target" on
##            one when there are fewer targets than locks. A lock drops when its target dies, or is out of the cone or the
##            range for more than "drop_s". A short tone each lock, a steady one at full lock ("tones": false, none).
##   FIRE     the key let go: the salvo, one missile a lock in the order they locked, the extras cycling over them
##            (PauldronRack.tick / Weapons._ml_trigger), each homing on its own (ProjectilePass.launch). No lock yet (a tap):
##            as before, at what the reticle's on (ProjectilePass.acquire).
## Several launchers held together share the one seeker (the first one pressed sets its numbers); each fires at the locks
## as it's let go; the seeker clears when the last one is.
## MULTIPLAYER: the locks are this machine's own (nothing sent for them). In PvP a rival locked, or with my missiles on their
## way at it, is told so (PvpMatch.send_lock: through the host, rate-limited): its HUD's MISSILE LOCK (draw_warn).
## Cost: none without a launcher; armed and short of a lock, a scan of the broken-off BETA (Swarm._active, MAX_ACTIVE at most)
## every SCAN_DT and MissileSeek's look through the rest (MissileSeek.UNITS looks a tick at most), the locks (MAX at most, fixed arrays) each tick; the HUD draws straight from them (no allocations).
## docs/MODDING.md "Missiles: arm, lock-on and salvo". Tests: --mllog (each arm, lock, drop, release and PvP word, each look's cost), --lock-near,
## tools/debug/msllock.sh.

const MissileSeek := preload("res://scripts/missile_seek.gd")
const MAX := 12  # (ProjectilePass.MAX_MISSILES: one missile a lock at most in flight)
const SCAN_DT := 0.1
## The launchers (Weapons' bits): the racks, the left / right hand's gun, the left / right pylon's.
const SRC_RACK := 0
const SRC_HAND := 1
const SRC_PYLON := 3
const TSF_RANK := 5  # (the priority list's slot for a PvP rival: Swarm.KIND_OF's five, then "tsf")
const KINDS := ["tank", "warrior", "grappler", "destroyer", "laser", "tsf"]  # (Swarm.KIND_OF's order, "tsf" after)
const PRIORITY_DEFAULT := ["tsf", "destroyer", "grappler", "laser", "tank", "warrior"]
## A "lock" block's numbers: [min, max, default].
const NUMS := {"time_s": [0.05, 5.0, 0.4], "max_locks": [0.0, 12.0, 0.0], "per_target": [1.0, 12.0, 2.0], "drop_s": [0.0, 3.0, 0.5]}  # (max_locks 0: the launcher's)
const KEYS := ["time_s", "max_locks", "per_target", "drop_s", "tones", "priority"]
const MULT := ["", "", "x2", "x3", "x4", "x5", "x6", "x7", "x8", "x9", "x10", "x11", "x12"]
## PvP: a rival's lock state said again this often (the warning ends WARN_HOLD after the last word), checked every PV_DT.
const PV_EVERY := 1.0
const PV_DT := 0.25
const WARN_HOLD := 1.6
const WARN_TONE := 0.8


## A launcher's "lock" block, read once (Equipment: kept on its ProjectileKind's "lock"). The cone and the range are its
## missile's own ("lock_cone", "lock_range").
class Cfg:
	var time_s := 0.4
	var max_locks := 0  # (0: the launcher's own: a rack's salvo, a gun's rounds loaded)
	var per_target := 2
	var drop_s := 0.5
	var tones := true
	var rank := PackedInt32Array([4, 5, 2, 1, 3, 0])  # (per KINDS: lower locks first; PRIORITY_DEFAULT)

	func describe() -> String:
		var pr: Array = []
		for r in 6:
			pr.append([rank[r], KINDS[r]])
		pr.sort()
		return "lock %.2f s each, %s locks, %d a target, drops after %.2f s, tones %s, priority %s" % [time_s, str(max_locks) if max_locks > 0 else "the launcher's",
			per_target, drop_s, "on" if tones else "off", ", ".join(pr.map(func(e): return e[1]))]


## The block read and checked: [Cfg, [notes]] (null or no block: the defaults).
static func parse(d) -> Array:
	var notes: Array[String] = []
	var c := Cfg.new()
	if d == null:
		return [c, notes]
	if not d is Dictionary:
		notes.append("\"lock\" must be an object: the defaults")
		return [c, notes]
	for key in d:
		if not key in KEYS:
			notes.append("lock \"%s\" isn't one the game knows: left out" % str(key).substr(0, 40))
	for key: String in NUMS:
		if not d.has(key):
			continue
		var x = d[key]
		if not (x is float or x is int) or not is_finite(float(x)):
			notes.append("lock \"%s\" must be a number: left out" % key)
			continue
		var lo: float = NUMS[key][0]
		var hi: float = NUMS[key][1]
		var n := clampf(float(x), lo, hi)
		if key != "time_s" and key != "drop_s":
			n = roundf(n)
		if n != float(x):
			notes.append("lock \"%s\" %s -> %s (%s to %s)" % [key, x, n, lo, hi])
		match key:
			"time_s": c.time_s = n
			"max_locks": c.max_locks = int(n)
			"per_target": c.per_target = int(n)
			"drop_s": c.drop_s = n
	if d.has("tones"):
		if d["tones"] is bool:
			c.tones = d["tones"]
		else:
			notes.append("lock \"tones\" must be true or false: on")
	if d.has("priority"):
		var pv = d["priority"]
		if not pv is Array:
			notes.append("lock \"priority\" must be a list of %s: the default" % ", ".join(KINDS))
		else:
			var rk := PackedInt32Array([100, 100, 100, 100, 100, 100])
			var k := 0
			for e in pv:
				var i := KINDS.find(String(e).to_lower() if e is String else "")
				if i < 0:
					notes.append("lock \"priority\": \"%s\" isn't one of %s: left out" % [str(e).substr(0, 20), ", ".join(KINDS)])
				elif rk[i] == 100:
					rk[i] = k
					k += 1
			for i in 6:  # (a kind left out: after those named, in the default's order)
				if rk[i] == 100:
					rk[i] = 50 + PRIORITY_DEFAULT.find(KINDS[i])
			c.rank = rk
	return [c, notes]


# --- the seeker (the player's: Weapons.missile_lock) ---

var w  # (Weapons: untyped, so this file and weapons.gd don't wait on each other to compile)
var pk: ProjectileKind  # (the launcher that armed it: its cone and range)
var cfg: Cfg
var cap := 0  # (locks at most, this arming)
var mask := 0  # (the launchers held: 1 << SRC_*)
var n := 0  # (locks)
var tg: Array = []  # (MAX: each lock's target: a BETA's record, or a rival's machine (RemotePilot); null free)
var tid := PackedInt32Array()  # (MAX: its id: the BETA's, or -1 - the rival's slot: two locks on one target share it)
var thh := PackedFloat32Array()  # (MAX: the height of its middle over its feet)
var tout := PackedFloat32Array()  # (MAX: seconds out of the cone)
var cand = null  # (the target being locked now)
var cand_id := -1
var cand_hh := 0.0
var cand_t := 0.0
var cand_out := 0.0
var _seek := MissileSeek.new()  # (the BETA that aren't broken off: _pick starts it, tick steps it)
var _near = null  # (what _pick found among the broken-off, the big ones and the rivals: the target if _seek has none better)
var _near_id := -1
var _near_hh := 0.0
var _scan_t := 0.0
var _eye := Vector3.ZERO
var _dir := Vector3.FORWARD
var _cosc := 1.0
var _r2 := 0.0
var _beeps: Array[AudioStreamPlayer] = []
var _beep_i := 0
var _steady: AudioStreamPlayer
var _lbl := ""
var _lbl_key := -1
var _pv_t := 0.0
var _pv_sent := PackedFloat32Array()  # (per slot: when its "locked" was last said; -1 not said)
var _log := "--mllog" in OS.get_cmdline_user_args()
static var _near_only := "--lock-near" in OS.get_cmdline_user_args()  # (tests, the A/B: only the broken-off BETA and the rivals lock, as in 0.7.11)
static var _half := PackedFloat32Array()
static var _beep_wav: AudioStreamWAV
static var _steady_wav: AudioStreamWAV
static var _warn_wav: AudioStreamWAV


var _rank := PackedInt32Array()  # (cfg.rank, the pilot's own order first: TsfOs)


func _init(weapons) -> void:
	w = weapons
	tg.resize(MAX)
	tid.resize(MAX)
	thh.resize(MAX)
	tout.resize(MAX)
	_pv_sent.resize(9)
	_pv_sent.fill(-1.0)
	if _half.is_empty():
		_half.resize(5)
		for k in 5:
			_half[k] = float(Swarm._HALF_H.get(KINDS[k], 2.0))


## Is that launcher holding the seeker up?
func holds(src: int) -> bool:
	return (mask & (1 << src)) != 0


func armed() -> bool:
	return mask != 0


## A launcher's key down: the seeker up with its numbers (the first one held), `most` the launcher's own locks at most
## (a rack's salvo, a gun's rounds loaded) unless its "max_locks" says.
func press(src: int, p: ProjectileKind, c: Cfg, most: int) -> void:
	if mask == 0:
		pk = p
		cfg = c if c != null else Cfg.new()
		_rank = Weapons.TsfOs.lock_rank(cfg.rank)
		cap = clampi(cfg.max_locks if cfg.max_locks > 0 else most, 1, MAX)
		n = 0
		cand = null
		_scan_t = 0.0
		if _log:
			LogBatch.out("ML ARM src %d: cone %.0f deg, %.0f m, %d locks at most, %.2f s each" % [src, pk.lock_cone, pk.lock_range, cap, cfg.time_s])
	mask |= 1 << src


## A launcher's key let go: what it fires at, the locks in the order they were made ([record, Vector3.INF] a BETA, [{}, its
## place, its RemotePilot] a rival); [] none (a tap: it fires as before). The seeker clears with the last launcher.
func release(src: int) -> Array:
	var out: Array = []
	if not holds(src):
		return out
	var names: Array = []
	for i in n:
		out.append(_entry(i))
		if _log:
			names.append(_name(tg[i]))
	mask &= ~(1 << src)
	if _log:
		LogBatch.out("ML RELEASE src %d: %d locks%s" % [src, n, (" (%s)" % ", ".join(names)) if n > 0 else ""])
	if mask == 0:
		_clear()
	return out


## Launchers no longer held (their key not seen this tick: SAFE, IFF, the hand changed): dropped without firing.
func keep_only(bits: int) -> void:
	if mask & ~bits == 0:
		return
	mask &= bits
	if mask == 0:
		_clear()


func reset() -> void:
	mask = 0
	_clear()


func _clear() -> void:
	for i in n:
		tg[i] = null
	n = 0
	cand = null
	_near = null
	_seek.stop()
	_steady_off()


func _entry(i: int) -> Array:
	var t = tg[i]
	if typeof(t) == TYPE_DICTIONARY:
		return [t, Vector3.INF]
	if not is_instance_valid(t):
		return [{}, _eye + _dir * 400.0]
	return [{}, (t.pos as Vector3) + Vector3(0, PvpMatch.SPHERE_Y, 0), t]


## One tick (Weapons.update, the player's machine). `ok`: up in its machine and able to fire.
func tick(dt: float, ok: bool) -> void:
	if PvpMatch.live != null:
		_pv_tick(dt)
	if mask == 0:
		return
	if not ok or Game.swarm == null:
		reset()
		return
	_eye = w.aim_from()
	_dir = w.aim_dir()
	_cosc = cos(deg_to_rad(pk.lock_cone))
	_r2 = pk.lock_range * pk.lock_range
	var i := n - 1
	while i >= 0:
		var t = tg[i]
		var keep := _alive(t)
		if keep:
			if _in_cone(_at(t, thh[i])):
				tout[i] = 0.0
			else:
				tout[i] += dt
				keep = tout[i] <= cfg.drop_s
		if not keep:
			_drop(i)
		i -= 1
	if cand != null:
		if not _alive(cand) or _count(cand_id) >= cfg.per_target:
			cand = null
		elif _in_cone(_at(cand, cand_hh)):
			cand_out = 0.0
		else:
			cand_out += dt
			if cand_out > cfg.drop_s:
				cand = null
	if cand != null:
		cand_t += dt
		if cand_t >= cfg.time_s and n < cap:
			tg[n] = cand
			tid[n] = cand_id
			thh[n] = cand_hh
			tout[n] = 0.0
			n += 1
			if _log:
				LogBatch.out("ML LOCK %d/%d %s at %.0f m" % [n, cap, _name(cand), _eye.distance_to(_at(cand, cand_hh))])
			cand = null
			_scan_t = 0.0
			_seek.stop()
			if cfg.tones:
				_beep()
	if cand == null and n < cap:
		_scan_t -= dt
		if not _seek.busy and _scan_t <= 0.0:
			_scan_t = SCAN_DT
			_pick()
		if _seek.busy:
			var t0 := Time.get_ticks_usec() if _log else 0
			var done := _seek.step(Game.swarm)
			if _log:
				_log_step(Time.get_ticks_usec() - t0, done)
			if done:
				_take()
	if cfg.tones and n >= cap:
		_steady_on()
	else:
		_steady_off()


func _drop(i: int) -> void:
	if _log:
		LogBatch.out("ML DROP %s (%s)" % [_name(tg[i]), "dead" if not _alive(tg[i]) else "out of the cone %.2f s" % tout[i]])
	for j in range(i, n - 1):
		tg[j] = tg[j + 1]
		tid[j] = tid[j + 1]
		thh[j] = thh[j + 1]
		tout[j] = tout[j + 1]
	n -= 1
	tg[n] = null


## The next to lock: in the cone and the range, fewest locks on it first, then its class by "priority", then the nearest. Here
## the broken-off ones, the big ones and the rivals; then _seek looks for a better one in the mass (tick), and _take has it.
func _pick() -> void:
	var best = null
	var best_k := INF
	var best_id := -1
	var best_hh := 0.0
	var sw: Swarm = Game.swarm
	var al := Swarm._cur._alive
	var ki := Swarm._cur._ki
	var rng := maxf(pk.lock_range, 1.0)
	for c: Dictionary in sw._active:
		var id: int = c["id"]
		if al[id] == 0:
			continue
		var k: int = ki[id]
		var at := Swarm.bpos(c)
		at.y += _half[k]
		var rel := at - _eye
		var l2 := rel.length_squared()
		if l2 > _r2 or l2 < 400.0 or rel.dot(_dir) < _cosc * sqrt(l2):
			continue
		var have := _count(id)
		if have >= cfg.per_target:
			continue
		var s := have * 1000.0 + _rank[k] * 10.0 + sqrt(l2) / rng
		if s < best_k:
			best_k = s
			best = c
			best_id = id
			best_hh = _half[k]
	var pv: PvpMatch = PvpMatch.live
	if pv != null and not pv.ended:
		for sl in pv.m.remotes:
			var rp = pv.m.remotes[sl]
			if not is_instance_valid(rp) or not rp.alive or rp.phase != "mech" or not pv.is_foe(int(sl)):
				continue
			var at: Vector3 = (rp.pos as Vector3) + Vector3(0, PvpMatch.SPHERE_Y, 0)
			var rel := at - _eye
			var l2 := rel.length_squared()
			if l2 > _r2 or l2 < 400.0 or rel.dot(_dir) < _cosc * sqrt(l2):
				continue
			var have := _count(-1 - int(sl))
			if have >= cfg.per_target:
				continue
			var s := have * 1000.0 + _rank[TSF_RANK] * 10.0 + sqrt(l2) / rng
			if s < best_k:
				best_k = s
				best = rp
				best_id = -1 - int(sl)
				best_hh = PvpMatch.SPHERE_Y
	for e in ([] if _near_only else bigs()):
		var r: Dictionary = e
		var at := _at(r, 0.0)
		if not _in_cone(at):
			continue
		var id := int(r["id"])
		var have := _count(id)
		var s := have * 1000.0 + _rank[Swarm.K_LASER if r["kind"] == "heavy_laser" else Swarm.K_DESTROYER] * 10.0 + _eye.distance_to(at) / rng
		if have < cfg.per_target and s < best_k and MissileSeek.sight(_eye, at):
			best_k = s
			best = r
			best_id = id
			best_hh = 0.0
	_near = best
	_near_id = best_id
	_near_hh = best_hh
	if _near_only:
		_take()
		return
	var on := {}
	for i in n:
		on[tid[i]] = int(on.get(tid[i], 0)) + 1
	_seek.start(_eye, _dir, pk.lock_cone, rng, _rank, on, cfg.per_target, best_k)


## _seek's look is done: the better of what it found and _pick's own is the one to lock.
func _take() -> void:
	if _seek.best != null:
		cand = _seek.best
		cand_id = _seek.best_id
		cand_hh = _half[_seek.best_kind]
	elif _near != null:
		cand = _near
		cand_id = _near_id
		cand_hh = _near_hh
	_seek.best = null
	_near = null
	cand_t = 0.0
	cand_out = 0.0


var _st_us := 0  # (--mllog: this look's time, its longest tick, its ticks)
var _st_max := 0
var _st_n := 0


func _log_step(us: int, done: bool) -> void:
	_st_us += us
	_st_max = maxi(_st_max, us)
	_st_n += 1
	if done:
		LogBatch.out("ML SEEK %d looks, %d us in %d ticks (longest %d us): %s" % [_seek.looks, _st_us, _st_n, _st_max, _name(_seek.best) if _seek.best != null else "nothing better"])
		_st_us = 0
		_st_max = 0
		_st_n = 0


# --- the big ones (not in the swarm: HeavyLaser.all, FortClass.all) ---

static var _big_n := 0


## Every Heavy Laser- and Fort-class up and alive, and each mod's big BETA, each as a target like a BETA's record (big_rec).
static func bigs() -> Array:
	var out: Array = []
	for hl in HeavyLaser.all:
		if is_instance_valid(hl) and hl.state != "dead":
			out.append(big_rec(hl, "heavy_laser"))
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and not f.submerged:
			out.append(big_rec(f, "fort"))
	if not BigCreature.all.is_empty() or not AlphaTank.all.is_empty():
		for c in BigCreature.marks():  # (a mod's big BETA)
			out.append(big_rec(c, "big"))
	return out


## Its record, one for its life: a look-alike (Swarm.bkind and the rest read its keys), its "big" the creature itself, its id
## under every rival's (-1 - slot). big_there / big_at keep it.
static func big_rec(who: Node3D, kind: String) -> Dictionary:
	if not who.has_meta("ml_rec"):
		_big_n += 1
		who.set_meta("ml_rec", {"kind": kind, "id": -100 - _big_n, "alive": true, "pos": Vector3.ZERO, "big": who})
	return who.get_meta("ml_rec")


## Is a target's record (a BETA's, or a big one's) still there to shoot at?
static func there(t: Dictionary) -> bool:
	if not t.has("big"):
		return Swarm.bthere(t)
	var b = t["big"]
	if t["kind"] == "big":
		return BigCreature.markable(b)
	return is_instance_valid(b) and (b.state != "dead" if b is HeavyLaser else not b.dead and not b.submerged)


## Where it is: a BETA's feet (Swarm.bwhere), a Heavy Laser-class's body (where its burst counts from: HeavyLaser.splash_all), a
## Fort-class's knee (_fort_at: its hide soaks a burst), a mod's big one's softest part.
static func where(t: Dictionary) -> Vector3:
	if t.has("big"):
		var b = t["big"]
		if t["kind"] == "big":
			if is_instance_valid(b):
				t["pos"] = BigCreature.soft_at(b, Game.player.pos + Vector3(0, 13, 0) if Game.player != null else b.pos)
		elif is_instance_valid(b):
			t["pos"] = b.transform * Vector3(0, 12, 1) if b is HeavyLaser else _fort_at(t, b)
		return t["pos"]
	return Swarm.bwhere(t)


## The knee they go for, kept till it's off: on the side with the most gone (three on a side bring it down), the nearest to you,
## as the AI wing picks (Wingman._fort_pick). Its body once it's down.
static func _fort_at(t: Dictionary, f: FortClass) -> Vector3:
	if f.down:
		return f.body_at()
	var li := int(t.get("knee", -1))
	if li < 0 or f.severed & (1 << li):
		var me: Vector3 = Game.player.pos if Game.player != null else f.pos
		var bs := INF
		li = -1
		for k in 8:
			if f.severed & (1 << k):
				continue
			var s := f.knee_at(k).distance_to(me) - 60.0 * f._n_severed(-1 if k < 4 else 1)
			if s < bs:
				bs = s
				li = k
		t["knee"] = li
	return f.knee_at(li) if li >= 0 else f.body_at()


## (--pjlog) How the swarm holds a BETA now.
static func tier(t: Dictionary) -> String:
	if t.has("big") or not Swarm.bdet(t):
		return "big" if t.has("big") else "in its mass"
	return "dormant" if Game.swarm._dormant.has(t) else "broken off"


## (--pjlog) What a target has left: "hp 5.0", "dead"; a Fort-class's the knee they go for and its body.
static func left_of(t: Dictionary) -> String:
	if not there(t):
		return "dead or gone"
	if not t.has("big"):
		return "%s, hp %.1f" % [tier(t), Swarm.bhp(t)]
	var b = t["big"]
	if b is HeavyLaser or t["kind"] == "big":
		return "hp %.1f" % float(b.hp)
	return "knee %d hp %.1f, body %.0f" % [int(t.get("knee", -1)), float(b.knee_hp[maxi(int(t.get("knee", 0)), 0)]), float(b.body_hp)]


func _count(id: int) -> int:
	var c := 0
	for i in n:
		if tid[i] == id:
			c += 1
	return c


func _alive(t) -> bool:
	if typeof(t) == TYPE_DICTIONARY:
		return there(t)
	return is_instance_valid(t) and t.alive and t.phase == "mech" and PvpMatch.live != null and not PvpMatch.live.ended and PvpMatch.live.is_foe(int(t.slot))


static func _at(t, hh: float) -> Vector3:
	if typeof(t) == TYPE_DICTIONARY:
		var p := where(t)
		p.y += hh
		return p
	return (t.pos as Vector3) + Vector3(0, hh, 0) if is_instance_valid(t) else Vector3.INF


func _in_cone(at: Vector3) -> bool:
	var rel := at - _eye
	var l2 := rel.length_squared()
	return l2 <= _r2 and l2 >= 400.0 and rel.dot(_dir) >= _cosc * sqrt(l2)


static func _name(t) -> String:  # (--mllog)
	if typeof(t) == TYPE_DICTIONARY:
		return "%s #%d" % [Swarm.bkind(t), int(t["id"])]
	return "rival slot %d" % int(t.slot) if is_instance_valid(t) else "a rival gone"


# --- PvP: a rival told it's locked (PvpMatch.send_lock) ---

func _pv_tick(dt: float) -> void:
	_pv_t -= dt
	if _pv_t > 0.0:
		return
	_pv_t = PV_DT
	var pv: PvpMatch = PvpMatch.live
	var on := 0
	for i in n:
		if tid[i] < 0 and tid[i] > -100:  # (a rival; a big one's: big_rec)
			on |= 1 << (-1 - tid[i])
	if w._pj != null:
		on |= w._pj.rivals_inbound()
	var now := Time.get_ticks_msec() / 1000.0
	for sl in range(1, 9):
		var was := _pv_sent[sl] >= 0.0
		if (on & (1 << sl)) != 0:
			if not was or now - _pv_sent[sl] >= PV_EVERY:
				_pv_sent[sl] = now
				pv.send_lock(sl, true)
				if _log and not was:
					LogBatch.out("ML PVP LOCK on slot %d said" % sl)
		elif was:
			_pv_sent[sl] = -1.0
			pv.send_lock(sl, false)
			if _log:
				LogBatch.out("ML PVP LOCK off slot %d said" % sl)


## (this machine's pilot) A rival's lock on me, or its end (PvpMatch, the host's word).
static var warn_on := false
static var _warn_until := PackedFloat32Array()
static var _warn_tone_t := 0.0
static var _warn_player: AudioStreamPlayer
static var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # (the warning's pointer, reused)


static func warn(by: int, on: bool) -> void:
	if by < 1 or by > 8:
		return
	if _warn_until.is_empty():
		_warn_until.resize(9)
	_warn_until[by] = Time.get_ticks_msec() / 1000.0 + WARN_HOLD if on else 0.0
	warn_on = warn_on or on
	if "--mllog" in OS.get_cmdline_user_args():
		LogBatch.out("ML PVP WARNING %s: slot %d" % ["ON" if on else "OFF", by])


## THE MISSILE LOCK WARNING (Hud._draw_over, a PvP rival's lock on me): an arc on the side it's on by the machine's nose, as
## THE TSF FIGHT's (HudTsf), "MISSILE LOCK" under the reticle's ring, a warble every WARN_TONE s.
static func draw_warn(hud: Hud, f: Font, vw: float, h: float, blink: bool) -> void:
	if _warn_until.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var by := -1
	var near := INF
	var pv: PvpMatch = PvpMatch.live
	for sl in range(1, 9):
		if _warn_until[sl] <= now:
			continue
		var rp = pv.m.remotes.get(sl) if pv != null else null
		var d: float = (rp.pos as Vector3).distance_to(hud.p.pos) if is_instance_valid(rp) else 1e9
		if d < near:
			near = d
			by = sl
	if by < 0 or not hud.p.alive or hud.p.phase != "mech":
		warn_on = by >= 0
		return
	var ci: CanvasItem = hud._ci
	var c := Vector2(vw * 0.5, h * 0.5)
	var r := clampf(h * 0.085, 58.0, 100.0) + 30.0
	var col: Color = Hud.RED if blink else Hud.AMBER
	if near < 1e8:
		var b := Hud.d_warn_bearing(hud.p, (pv.m.remotes[by].pos as Vector3))
		var a := deg_to_rad(float(b[0]) - 90.0)  # (up: ahead; clockwise: to the right)
		var half := deg_to_rad(16.0)
		ci.draw_arc(c, r, a - half, a + half, 16, Color(0, 0, 0, 0.5), 9.0, true)
		ci.draw_arc(c, r, a - half, a + half, 16, col, 4.0, true)
		var d := Vector2.from_angle(a)
		var nv := Vector2(-d.y, d.x)
		_tri[0] = c + d * (r + 16.0)
		_tri[1] = c + d * (r + 5.0) + nv * 8.0
		_tri[2] = c + d * (r + 5.0) - nv * 8.0
		ci.draw_colored_polygon(_tri, col)
	var y := c.y + r + 44.0
	ci.draw_string(f, Vector2(c.x - 150.0 + 1.0, y + 1.0), Lang.t("MISSILE LOCK"), HORIZONTAL_ALIGNMENT_CENTER, 300, 17, Color(0, 0, 0, 0.7))
	ci.draw_string(f, Vector2(c.x - 150.0, y), Lang.t("MISSILE LOCK"), HORIZONTAL_ALIGNMENT_CENTER, 300, 17, col)
	if now >= _warn_tone_t:
		_warn_tone_t = now + WARN_TONE
		if _warn_player == null or not is_instance_valid(_warn_player):
			_warn_player = AudioStreamPlayer.new()
			_warn_player.bus = Game.alerts_bus()
			_warn_player.stream = warn_wav()
			_warn_player.volume_db = -13.0
			hud.add_child(_warn_player)
		_warn_player.play()


# --- the HUD (Hud._draw_over, while armed) ---

## The seeker's circle round the reticle (its missile's cone, as wide on the screen as the view's field of view makes it),
## "LOCK n / m" under it; each lock's box, solid amber (x2 on a target locked twice); the one locking now, four corners
## closing in on it as it's made. The circle amber at full lock. Every HUD style, both views; under the zoom only the boxes.
func draw(hud: Hud, f: Font, w0: float, h: float) -> void:
	var ci: CanvasItem = hud._ci
	var third: bool = hud.world_cam != null and hud.world_cam.current and hud.world_cam.is_inside_tree()
	var zoomed: bool = Game.zoom != null and Game.zoom.aiming()
	var ink: Color = HudLore.INK if hud.lore else Hud.CYAN
	var full := n >= cap
	var dark := Color(0.0, 0.04, 0.07, 0.55)
	if not zoomed:
		var c: Vector2 = hud._ret_at if hud._ret_at.x > -1e5 else Vector2(w0 * 0.5, h * 0.5)
		var cam: Camera3D = hud.world_cam if third else hud.cockpit.pilot_cam
		var fov := clampf(cam.fov if cam != null else 74.0, 10.0, 150.0)
		var r := clampf(tan(deg_to_rad(pk.lock_cone)) / tan(deg_to_rad(fov * 0.5)) * h * 0.5, 26.0, h * 0.42)
		var col: Color = Hud.AMBER if full else Color(ink, 0.85)
		var wd := 2.2 if third else 1.5
		for k in 16:  # (a dashed ring: 16 arcs, 15 deg each)
			var a0 := k * TAU / 16.0 + 0.11
			ci.draw_arc(c, r, a0, a0 + TAU / 16.0 - 0.22, 6, dark, wd + 2.4, true)
			ci.draw_arc(c, r, a0, a0 + TAU / 16.0 - 0.22, 6, col, wd, true)
		var key := n * 100 + cap
		if key != _lbl_key:
			_lbl_key = key
			_lbl = Lang.t("LOCK %d / %d" % [n, cap])
		var ly := minf(c.y + maxf(r + 20.0, 94.0), h - 250.0)
		ci.draw_string(f, Vector2(c.x - 100.0 + 1.0, ly + 1.0), _lbl, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, Color(0, 0, 0, 0.7))
		ci.draw_string(f, Vector2(c.x - 100.0, ly), _lbl, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, col)
	# the locks: one box a target
	for i in n:
		var first := true
		for j in i:
			if tid[j] == tid[i]:
				first = false
				break
		if not first:
			continue
		var at := _at(tg[i], thh[i])
		if not at.is_finite():
			continue
		var q: Vector3 = hud._proj(at)
		if q.z <= 0.0:
			continue
		var s := clampf(2200.0 / maxf(at.distance_to(hud.p.pos), 1.0), 9.0, 26.0)
		var rc := Rect2(Vector2(q.x, q.y) - Vector2(s, s), Vector2(s, s) * 2.0)
		ci.draw_rect(rc, dark, false, 4.5)
		ci.draw_rect(rc, Hud.AMBER, false, 2.2)
		ci.draw_rect(Rect2(Vector2(q.x, q.y) - Vector2(1.5, 1.5), Vector2(3, 3)), Hud.AMBER)
		var m := _count(tid[i])
		if m > 1:
			ci.draw_string(f, Vector2(q.x + s + 3.0, q.y - s + 10.0), MULT[mini(m, MAX)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Hud.AMBER)
	# the one locking now: its corners close in from three times its size
	if cand != null and _alive(cand):
		var at := _at(cand, cand_hh)
		var q: Vector3 = hud._proj(at)
		if q.z > 0.0:
			var s := clampf(2200.0 / maxf(at.distance_to(hud.p.pos), 1.0), 9.0, 26.0)
			var k := clampf(cand_t / maxf(cfg.time_s, 0.01), 0.0, 1.0)
			var e := s * lerpf(3.0, 1.0, k * k * (3.0 - 2.0 * k))
			var arm := maxf(e * 0.4, 5.0)
			var col := Color(Hud.AMBER, lerpf(0.45, 1.0, k))
			var o := Vector2(q.x, q.y)
			for kc in 4:  # (the four corners)
				var sx := -1.0 if kc & 1 == 0 else 1.0
				var sy := -1.0 if kc < 2 else 1.0
				var cn := o + Vector2(sx, sy) * e
				ci.draw_line(cn, cn - Vector2(sx * arm, 0), col, 1.6)
				ci.draw_line(cn, cn - Vector2(0, sy * arm), col, 1.6)


# --- the tones (made once, procedurally: no sound files) ---

func _players() -> void:
	if _steady != null and is_instance_valid(_steady):
		return
	_beeps.clear()
	for k in 2:
		var b := AudioStreamPlayer.new()
		b.bus = Game.alerts_bus()
		b.stream = beep_wav()
		b.volume_db = -17.0
		w.add_child(b)
		_beeps.append(b)
	_steady = AudioStreamPlayer.new()
	_steady.bus = Game.alerts_bus()
	_steady.stream = steady_wav()
	_steady.volume_db = -22.0
	w.add_child(_steady)


func _beep() -> void:
	_players()
	var b := _beeps[_beep_i % _beeps.size()]
	_beep_i += 1
	b.play()


func _steady_on() -> void:
	_players()
	if not _steady.playing:
		_steady.play()


func _steady_off() -> void:
	if _steady != null and is_instance_valid(_steady) and _steady.playing:
		_steady.stop()


static func _wav(data: PackedByteArray, rate: int, loop_end := -1) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	if loop_end > 0:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = loop_end
	return s


## A lock made: a short soft pip, 1.76 kHz, 70 ms, a quick rise and a gentle fall.
static func beep_wav() -> AudioStreamWAV:
	if _beep_wav == null:
		var rate := 22050
		var ln := 0.07
		var nn := int(rate * ln)
		var data := PackedByteArray()
		data.resize(nn * 2)
		for i in nn:
			var t := float(i) / rate
			var env := minf(t / 0.003, 1.0) * clampf((ln - t) / 0.04, 0.0, 1.0)
			var ph := TAU * 1760.0 * t
			var v := (sin(ph) + 0.12 * sin(2.0 * ph)) * 0.32 * env
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_beep_wav = _wav(data, rate)
	return _beep_wav


## Full lock: a steady tone while it holds (1102.5 Hz, a whole number of cycles a loop, a faint 11 Hz swell so it isn't a
## dead whistle).
static func steady_wav() -> AudioStreamWAV:
	if _steady_wav == null:
		var rate := 22050
		var nn := 4000  # (200 cycles of the tone, 2 of the swell: it loops clean)
		var data := PackedByteArray()
		data.resize(nn * 2)
		for i in nn:
			var t := float(i) / rate
			var ph := TAU * 1102.5 * t
			var v := (sin(ph) + 0.08 * sin(2.0 * ph)) * 0.24 * (0.94 + 0.06 * sin(TAU * 11.025 * t))
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_steady_wav = _wav(data, rate, nn)
	return _steady_wav


## MISSILE LOCK (a rival's on me): a two-note warble, 880 / 660 Hz, twice, 0.48 s, a little hard-edged so it cuts through.
static func warn_wav() -> AudioStreamWAV:
	if _warn_wav == null:
		var rate := 22050
		var note := 0.12
		var nn := int(rate * note * 4.0)
		var data := PackedByteArray()
		data.resize(nn * 2)
		for i in nn:
			var t := float(i) / rate
			var u := fmod(t, note)
			var hz := 880.0 if int(t / note) % 2 == 0 else 660.0
			var env := minf(u / 0.004, 1.0) * clampf((note - u) / 0.01, 0.0, 1.0)
			var v := tanh(sin(TAU * hz * t) * 2.0) * 0.3 * env
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_warn_wav = _wav(data, rate)
	return _warn_wav
