extends RefCounted
## THE WING'S MISSILES (for 0.8.0, the Developer 2026-12-27: "also need allied TSFs using missiles even though its not in yet, but need
## the AI for it"). An AI pilot whose machine carries a launcher uses it: a mod's pauldron racks (Livery "rack", PauldronRack) or a
## missile gun in the hands (Equipment "projectile": "missile"). The game has no missiles of its own: with no such launcher on the
## machine this is never made (make: null) and costs one null test a tick.
##
## THE SAME RULES AS THE PLAYER'S (MissileLock): what it locks is inside the missile's own cone round its aim and its own range, in
## sight, one lock after another over the launcher's "time_s", "per_target" on one at most, "max_locks"; a lock is lost out of the
## cone for "drop_s". The missiles are ProjectilePass's: flown, burst, credited to this pilot's slot and drawn on the other machines as
## a player's are. WHO SEES IT: the host decides (the AI wing is the host's).
##
## WHAT THE PILOT DECIDES, by class (CLS): how often it looks for a salvo and how long it takes over a lock; what's worth one (WORTH: a
## Heavy Laser-, a Fort- and a Laser-class first, then Destroyer- and Grappler-class, small ones only where a burst takes several); how many
## each needs (its hp by the missile's damage), less what's already on its way there from anyone (`inbound`); a crest it won't
## waste one on. A ROOKIE looses what it has at the first things it sees; an ACE keeps them for what the guns are poor at.
## NEVER, any class: a burst within SAFE_PAD m of a friendly TSF, inside the arming distance, under hold fire / WEAPONS HOLD.
##
## COST: a look (one pilot, every CLS look s) passes over LOOK_N of the BETA near its aim at most, and weighs the best WEIGH of
## them; the far look (MissileSeek, its own budget) only when there's nothing near. Tests: --wing-missiles=off, --wmslog,
## tools/debug/wing_msl.sh.

const MissileSeek := preload("res://scripts/missile_seek.gd")
static var off := "--wing-missiles=off" in OS.get_cmdline_user_args()
static var _log := "--wmslog" in OS.get_cmdline_user_args()
static var tally := {}  # (tests) callsign -> [salvos, missiles]

## look: s between looks for a salvo; lock: x the launcher's time a lock; wait: s after a salvo; worth: the least a salvo must be worth;
## share: the chance a look counts what's already on its way; crest: won't send one into a crest; hasty: the chance it fires at its
## first lock; far: m it opens at on a herd not yet broken off (0: never).
const CLS := {
	"ROOKIE": {"look": 1.5, "lock": 1.9, "wait": [2.0, 4.0], "worth": 1.0, "share": 0.1, "crest": false, "hasty": 0.45, "far": 0.0},
	"PILOT": {"look": 1.1, "lock": 1.35, "wait": [3.0, 6.0], "worth": 3.0, "share": 0.5, "crest": false, "hasty": 0.15, "far": 0.0},
	"VETERAN": {"look": 0.8, "lock": 1.1, "wait": [2.5, 5.0], "worth": 4.0, "share": 0.9, "crest": true, "hasty": 0.0, "far": 900.0},
	"ACE": {"look": 0.55, "lock": 1.0, "wait": [1.5, 3.5], "worth": 5.0, "share": 1.0, "crest": true, "hasty": 0.0, "far": 1300.0},
}
const WORTH := {"laser": 8.0, "destroyer": 5.0, "grappler": 4.0, "tank": 0.8, "warrior": 0.5, "heavy_laser": 14.0, "fort": 9.0, "big": 9.0}
const NEAR_R := 650.0  # m: the BETA about it are looked through this far; past it the far look
const ROCKET_R := 420.0  # m: a rack of unguided rockets
const LOOK_N := 90
const WEIGH := 6
const WANE := 25.0  # s without a salvo till it settles for a fifth of what it holds out for: missiles left on the rack kill nothing
const SAFE_PAD := 14.0
const LOCK_MAX := 6.0  # s it goes on locking at most: then it fires what it has
const SALVO_MAX := 8
const RANK := [2, 4, 1, 3, 0, 5]  # (MissileSeek's, per MissileLock.KINDS: the Laser-class, Grappler-class, Tank-class first)

static var inbound := {}  # a target's id -> [missiles on their way or promised, till when (s)]

var w: Wingman
var rack: PauldronRack = null
var gun := false  # (the hands' gun is the launcher)
var pk: ProjectileKind
var cfg: MissileLock.Cfg
var state := ""  # "" looking / "lock" / "fire"
var plan: Array = []  # what it wants locked, in order: records
var locks: Array = []  # locked: [record, Vector3.INF]
var _out: Array = []  # s each lock has been out of the cone
var _t := 0.0
var _lock_t := 0.0
var _long := 0.0
var _k := 0
var _noted: Array = []  # what of its plan is counted in `inbound` and not fired yet
var _seek: MissileSeek = null
var _far_at := -100.0
var _last := 0.0  # when its last salvo went


## This machine's launcher's AI (null: it carries none).
static func make(wm: Wingman):
	if off or wm.model == null:
		return null
	var r: PauldronRack = PauldronRack.make(Game.weapons, wm.model) if Game.weapons != null else null
	var g = wm.rgun.get("pj", null)
	if r == null and (g == null or g.kind != ProjectileKind.MISSILE):
		return null
	var a = load("res://scripts/wing_missiles.gd").new()
	a.w = wm
	if r != null:
		r.who = wm
		a.rack = r
		a.pk = r.pk
	else:
		a.gun = true
		a.pk = g
	a.cfg = a.pk.lock if a.pk.lock != null else MissileLock.Cfg.new()
	a._t = randf_range(0.5, 2.0)
	Game.weapons.projectiles().prepare(a.pk)
	if _log:
		LogBatch.out("WMS %s (%s) carries %s, %d missiles" % [wm.callsign, wm.pilot_class, r.id if r != null else "a missile gun", a.rounds()])
	return a


func rounds() -> int:
	if rack != null:
		return rack.left
	var n := 0
	for i in 2:
		n += int(w.ammo["rifle"][i]) if _hand_ok(i) else 0
	return n


func _hand_ok(i: int) -> bool:
	return i != w.shield_arm and not w.rifle_out(i) and float(w.parts["l_arm" if i == 0 else "r_arm"]) > 0.0 and w._reload[i] <= 0.0 \
		and (w.model.hand_sword & (1 << i)) == 0 and not w.model.holster_arm[i]


func _s() -> Dictionary:
	return CLS.get(w.pilot_class, CLS["ACE"] if w.pilot_class == "KENSEI" else CLS["VETERAN"])


## Free to use them now?
func _can() -> bool:
	return w.alive and w.phase == "mech" and not w.downed and not w.pinned and not w.hold_fire and not w.cease_fire and w._stall <= 0.0 \
		and w.panic == "" and w.brace_id < 0 and w._spin_t < 0.0 and Terrain.interior == null and Game.swarm != null and Game.swarm.authority \
		and not (w.melee != null and w.melee.engaged) and (w._fight or w.noe)


func tick(dt: float) -> void:
	if state == "" and _seek == null:
		_t -= dt
		if _t > 0.0:
			return
	if not _can():
		_drop()
		_t = maxf(_t, 0.5)
		return
	match state:
		"":
			if _seek != null:
				_far_step()
				return
			_t = float(_s()["look"]) * randf_range(0.8, 1.25)
			if rounds() > 0:
				_look()
		"lock":
			_locking(dt)
		"fire":
			_t -= dt
			if _t <= 0.0:
				_fire()


func _drop() -> void:
	state = ""
	for c: Dictionary in _noted:
		if MissileLock.there(c):
			_note(c, -1)
	_noted.clear()
	plan.clear()
	locks.clear()
	_out.clear()
	_seek = null


func _eye() -> Vector3:
	return w.pos + Vector3(0, 6.0 if w.noe else 13.0, 0)


static func _mid(c: Dictionary) -> Vector3:
	var p := MissileLock.where(c)
	if not c.has("big"):
		p.y += 2.0
	return p


func _in_cone(at: Vector3, eye: Vector3, slack := 1.0) -> bool:
	var to := at - eye
	var d := to.length()
	return d < (pk.lock_range if pk.kind == ProjectileKind.MISSILE else ROCKET_R) and d > maxf(pk.arm + 10.0, pk.radius * 2.0) and to.dot(w._aim) >= d * cos(deg_to_rad(minf(pk.lock_cone * slack, 80.0)))


## Nobody of ours where it would burst.
func _safe(at: Vector3) -> bool:
	var r := pk.radius + SAFE_PAD
	var p = Game.player
	if p != null and p.alive and (p.pos as Vector3).distance_squared_to(at) < r * r:
		return false
	for o in Game.wing:
		if is_instance_valid(o) and o.alive and (o.pos as Vector3).distance_squared_to(at) < r * r:
			return false
	return true


## How many of these it takes to put it down (at most the launcher's "per_target").
func _needs(c: Dictionary, share: bool) -> int:
	var hp := 60.0
	if not c.has("big"):
		hp = maxf(Swarm.bhp(c), 0.1)
	var n := clampi(ceili(hp / _burst()), 1, cfg.per_target)
	if share:
		var e: Array = inbound.get(int(c["id"]), [])
		if not e.is_empty() and float(e[1]) > w._t:
			n -= int(e[0])
	return n


## What one of them does to what it hits.
func _burst() -> float:
	return maxf(pk.damage * (1.0 - 0.75 * pk.falloff), 0.1)


## What a missile sent at `c` meets first: `c` (nothing short of it but what its burst reaches), or the BETA in its way, the one it
## would really be spent on ({}: a Destroyer-class, whose hull would take it).
func _meets(eye: Vector3, at: Vector3, c: Dictionary) -> Dictionary:
	var h: Dictionary = Game.swarm.trace(eye - Vector3(0, 1.5, 0), at, 1.0)
	if h.is_empty() or is_same(h, c) or not Swarm.bthere(h):
		return c
	if String(Swarm.bkind(h)) == "destroyer":
		return {}
	return c if _mid(h).distance_to(at) < pk.radius * 0.8 else h


## Is there a salvo to be made of what's in front of it?
func _look() -> void:
	var s := _s()
	var eye := _eye()
	var share := randf() < float(s["share"])
	var cand: Array = []  # [value, record]
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and not f.submerged and f.awake:
			cand.append([float(WORTH["fort"]), MissileLock.big_rec(f, "fort")])
	for h in HeavyLaser.all:
		if is_instance_valid(h) and h.state != "dead":
			cand.append([float(WORTH["heavy_laser"]), MissileLock.big_rec(h, "heavy_laser")])
	cand = cand.filter(func(e): return MissileLock.there(e[1]) and _in_cone(_mid(e[1]), eye))
	var r := minf(pk.lock_range, NEAR_R) * 0.5
	var mid := w.pos + Vector3(w._aim.x, 0.0, w._aim.z).normalized() * r
	var about: Array = Wingman._pg_near(Game.swarm, mid, r)
	var step := maxi(ceili(float(about.size()) / LOOK_N), 1)
	var i := randi() % step
	while i < about.size():
		var c: Dictionary = about[i]
		i += step
		var kind := String(Swarm.bkind(c))
		if not Wingman._real(c, Game.swarm) or not _in_cone(_mid(c), eye):
			continue
		var v := float(WORTH.get(kind, 0.5))
		if kind == "destroyer" and bool(s["crest"]) and Swarm.frontal(c, Swarm.bpos(c) - w.pos):
			v = 0.0  # (its crest turns it: the side, or something else)
		elif kind == "destroyer" and float(s["worth"]) > 1.0:
			v *= clampf(_burst() * cfg.per_target / maxf(Swarm.bhp(c), 0.1), 0.2, 1.0)  # (one its missiles can put down, or nearly)
		elif float(s["worth"]) <= 1.0:
			v = 2.0 - eye.distance_to(Swarm.bpos(c)) / NEAR_R  # (green: the nearest)
		if kind == "grappler" and v > 0.0 and eye.distance_squared_to(Swarm.bpos(c)) < 62500.0:
			v += 2.0  # (one this close: now)
		if v > 0.0:
			cand.append([v + randf() * 0.2, c])
	cand.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var most := mini(cfg.max_locks if cfg.max_locks > 0 else (maxi(rack.salvo, 1) if rack != null else SALVO_MAX), mini(rounds(), SALVO_MAX))
	var worth := 0.0
	plan.clear()
	var taken: Array[Vector3] = []
	var seen := 0
	for e: Array in cand:
		if plan.size() >= most or seen >= WEIGH:
			break
		var c: Dictionary = e[1]
		var at := _mid(c)
		if taken.any(func(q: Vector3): return q.distance_squared_to(at) < pk.radius * pk.radius):
			continue  # (in the burst of one it's sending already)
		seen += 1
		var small: bool = not c.has("big") and String(Swarm.bkind(c)) in ["tank", "warrior"]
		var v := float(e[0])
		if small and float(s["worth"]) > 1.0:
			v = float(WORTH["tank"]) * mini(Wingman._pg_near(Game.swarm, at, pk.radius * 0.8).size(), 8)  # (what one burst takes)
		var n := mini(_needs(c, share), most - plan.size())
		if n <= 0 or not _safe(at) or not WeaponsOrder.allows_for(w, c, eye.distance_to(at)) or not Wingman._sight(eye, at):
			continue
		if bool(s["crest"]):
			var m := _meets(eye, at, c)
			if m.is_empty():
				continue
			if not is_same(m, c):
				c = m
				at = _mid(c)
				if not _in_cone(at, eye) or not _safe(at) or taken.any(func(q: Vector3): return q.distance_squared_to(at) < pk.radius * pk.radius):
					continue
				v = float(WORTH.get(String(Swarm.bkind(c)), 0.5))
				if String(Swarm.bkind(c)) in ["tank", "warrior"]:
					v = float(WORTH["tank"]) * mini(Wingman._pg_near(Game.swarm, at, pk.radius * 0.8).size(), 8)
				n = mini(_needs(c, share), most - plan.size())
				if n <= 0:
					continue
		worth += v
		taken.append(at)
		for k in n:
			plan.append(c)
	if plan.is_empty() or worth < float(s["worth"]) * clampf(1.0 - (w._t - _last) / WANE, 0.2, 1.0):
		plan.clear()
		_far_look(s, eye)
		return
	_begin()


## Nothing worth it near: a herd still in its mass, far off (a VETERAN's opening salvo).
func _far_look(s: Dictionary, eye: Vector3) -> void:
	if pk.kind != ProjectileKind.MISSILE:
		return
	var far := minf(float(s["far"]), minf(pk.lock_range, pk.speed * (pk.fuel + 1.0) * 0.8))
	if far <= NEAR_R * 0.5 or w._t - _far_at < 6.0:
		return
	_far_at = w._t
	_seek = MissileSeek.new()
	_seek.start(eye, w._aim, pk.lock_cone, far, PackedInt32Array(RANK), {}, 1, INF)


func _far_step() -> void:
	if not _seek.step(Game.swarm):
		return
	var c = _seek.best
	_seek = null
	if c == null or not MissileLock.there(c):
		return
	var at := _mid(c)
	if not _safe(at) or not WeaponsOrder.allows_for(w, c, _eye().distance_to(at)):
		return
	c = _meets(_eye(), at, c)
	if c.is_empty() or not _in_cone(_mid(c), _eye()) or not _safe(_mid(c)):
		return
	plan.clear()
	for k in mini(mini(_needs(c, true), rack.salvo if rack != null else 2), rounds()):
		plan.append(c)
	if not plan.is_empty():
		_begin()


func _begin() -> void:
	state = "lock"
	locks.clear()
	_out.clear()
	_lock_t = 0.0
	_long = 0.0
	for c: Dictionary in plan:
		_note(c, 1)  # (the others know it's this pilot's)
	_noted = plan.duplicate()


## `n` more (or fewer) missiles on their way to it, for LOCK_MAX + its flight (inbound).
func _note(c: Dictionary, n: int) -> void:
	var id := int(c["id"])
	var e: Array = inbound.get(id, [0, 0.0])
	var on := int(e[0]) if float(e[1]) > w._t else 0
	if inbound.size() > 200:
		inbound.clear()
	inbound[id] = [maxi(on + n, 0), w._t + 2.0 + _eye().distance_to(_mid(c)) / maxf(pk.speed * 0.7, 20.0)]


## Locking, one after another, its eyes kept on them (the guns stay on what they're on).
func _locking(dt: float) -> void:
	var s := _s()
	var eye := _eye()
	_long += dt
	w._retarget = maxf(w._retarget, 0.2)
	for i in range(locks.size() - 1, -1, -1):
		var c: Dictionary = locks[i][0]
		_out[i] = 0.0 if _in_cone(_mid(c), eye) else float(_out[i]) + dt
		if not MissileLock.there(c) or float(_out[i]) > cfg.drop_s:
			locks.remove_at(i)
			_out.remove_at(i)
	while not plan.is_empty() and (not MissileLock.there(plan[0]) or not _in_cone(_mid(plan[0]), eye, 1.3)):
		plan.pop_front()
		_lock_t = 0.0
	if not plan.is_empty():
		if _in_cone(_mid(plan[0]), eye):
			_lock_t += dt
		if _lock_t >= (cfg.time_s if pk.kind == ProjectileKind.MISSILE else 0.15) * float(s["lock"]):
			_lock_t = 0.0
			locks.append([plan.pop_front(), Vector3.INF])
			_out.append(0.0)
			if randf() < float(s["hasty"]):
				plan.clear()
	if not plan.is_empty() and _long < LOCK_MAX:
		return
	if locks.is_empty():
		_drop()
		_t = float(s["look"])
		return
	state = "fire"
	_k = 0
	_t = 0.0
	if _log:
		var names := []
		for l in locks:
			names.append("%s #%d %.0f m" % [Swarm.bkind_or(l[0], "?"), int(l[0]["id"]), eye.distance_to(_mid(l[0]))])
		LogBatch.out("WMS %.1f %s (%s) SALVO of %d, %.1f s locking: %s" % [w._t, w.callsign, w.pilot_class, locks.size(), _long, ", ".join(names)])
	var tl: Array = tally.get_or_add(w.callsign, [0, 0])
	tl[0] += 1


func _fire() -> void:
	while _k < locks.size() and (not MissileLock.there(locks[_k][0]) or not _safe(_mid(locks[_k][0]))):
		_k += 1  # (dead by now, or a mate gone in on it: that one stays on the rail)
	if _k >= locks.size() or rounds() <= 0:
		_end_salvo()
		return
	var tg: Array = locks[_k]
	var eye := _eye()
	var at := _mid(tg[0])
	var line := (at - eye).normalized()
	var pj: ProjectilePass = Game.weapons.projectiles()
	if not pj.can_launch(true) or Weapons.iff_scan(eye, line, minf(eye.distance_to(at), 250.0), w)[0] == Weapons.IFF_HOLD:
		_long += 0.1
		_t = 0.1
		if _long > LOCK_MAX * 1.5:
			_end_salvo()  # (a friendly in the way for good)
		return
	var gone := false
	if rack != null:
		rack._targets = locks
		rack.aim_at = at
		if not tg[0].has("big"):  # (led: a rocket doesn't turn)
			var yw := Swarm.byaw(tg[0])
			rack.aim_at += Vector3(-sin(yw), 0.0, -cos(yw)) * float(Swarm.bv_or(tg[0], 0.0)) * eye.distance_to(at) / maxf(pk.speed, 100.0)
		gone = rack._fire_one(_k)
		if gone:
			rack.left -= 1
			_t = rack.gap
	else:
		gone = _gun_shot(line, tg)
	if not gone:
		_end_salvo()
		return
	_k += 1
	w.shots += 1
	(tally.get_or_add(w.callsign, [0, 0]) as Array)[1] += 1
	for i in _noted.size():
		if is_same(_noted[i], tg[0]):
			_noted.remove_at(i)  # (in the air: it stays counted)
			break


## A missile gun's: a round off whichever hand has one.
func _gun_shot(line: Vector3, tg: Array) -> bool:
	for j in 2:
		var i := (_k + j) % 2
		if not _hand_ok(i) or int(w.ammo["rifle"][i]) <= 0 or not w.model.is_inside_tree():
			continue
		if not Weapons.arc_ok(w.hull_basis().inverse() * line, false, w.noe, w.yaw_limit()):
			return false
		if not Game.weapons.projectiles().launch(pk, w.model.rifle_muzzle(i, false) + Game.origin, line * pk.launch_speed + w.vel, float(w.rgun.get("dmg", 0.0)), i, tg, w.slot):
			return false
		w.model.fire_rifle(i, true, 1.0)
		w.ammo["rifle"][i] -= 1
		_t = 1.0 / maxf(float(w.rgun.get("rate", 2.0)), 0.2)
		return true
	return false


func _end_salvo() -> void:
	_last = w._t
	_drop()
	var wt: Array = _s()["wait"]
	_t = randf_range(float(wt[0]), float(wt[1]))


## (Resupply: a RELOADING FRAME's arms, as the player's racks)
func refill() -> void:
	if rack != null and rack.short():
		rack.refill()
