class_name HiveDirector
extends RefCounted
## THE PACE OF A HIVE (the Developer 2026-12-23: "a mission director to pace the mission, so the player gets moments of reprieve, light
## fighting, stressful surges"; "spawn points of various sizes to keep a steady trickle"). It brings the tunnels' BETA in (TunnelSwarm's
## "pool") out of the burrows in the walls (the layout's "holes": s Tank- and Warrior-class, m Grapple-class, l Destroyer-class), by turns:
##
##   QUIET    nothing comes. Skittering in the rock, a word from the wing.
##   TRICKLE  ones, twos and threes out of the small burrows ahead.
##   FIGHT    squads out of several burrows at once, a Grapple-class or two.
##   SURGE    the rock shakes TELL_S s, then hundreds, from ahead and behind, the heavies with them. When it's broken: QUIET, always.
##
## What it measures is strain (0-1): the BETA round you, those on you, the damage you've taken lately. High, a fight's cut short; low
## all through a fight, the surge comes sooner. It answers two things you do:
##   a sealer shut in your way (GATE_R): the hive throws a surge at whoever's stopped there, once a sealer;
##   flying through without a fight (RUSH_V toward the core, held RUSH_S): BETA drop into the way ahead of you, thicker each time.
## Host only: the others see its BETA as any tunnel BETA; the shaking goes to them (HiveDefences.HV_RUMBLE).
##
## A debug scene's "tunnel_swarm": {"pool": {kind: n}, "director": {
##   "k": 1.0      everything it sends, times this (each other player: + PLAYER_K)
##   "order": ["quiet", "trickle", "fight", "trickle", "surge"]
##   "quiet" / "trickle" / "fight": s each lasts ([least, most]); "surge": how many come in one
##   "core": "vox_core" the named point it's all on the way to; "core_r": m from it where the last fight is (no more QUIETs)
## }}. Tests: --hive-director-log.

const HOLE_NEAR := {"s": 42.0, "m": 65.0, "l": 120.0}  # m: no nearer to you than this
const HOLE_FAR := {"s": 260.0, "m": 330.0, "l": 520.0}
const CAP := {"trickle": 34, "fight": 110, "surge": 330}  # alive at once
const TELL_S := 4.0
const SURGE_S := 75.0  # s: at the most
const SURGE_OVER := 45  # alive near you: under this, it's broken
const NEAR_R := 170.0
const GATE_R := 190.0
const RUSH_V := 42.0  # m/s (150 km/h) nearer the core, averaged over RUSH_S
const RUSH_S := 8.0
const RUSH_EVERY := 5.0
const PLAYER_K := 0.45

var sw: TunnelSwarm
var cfg := {}
var phase := "quiet"
var t_in := 0.0  # s in this phase
var t_for := 12.0  # ... and how long it's to last
var strain := 0.0
var k := 1.0
var _step := 0
var _holes: Array = []  # {p, q, th, size, r, floor, cav, core: m to the core along the graph}
var _core_d := PackedFloat32Array()  # per vertex
var _next := 0.0
var _left := 0  # a surge's BETA still to come
var _big := 0  # ... and its Destroyer-class
var _surge_holes: Array = []
var _tell := 0.0
var _hp := -1.0
var _hurt := 0.0
var _gates_done := {}
var _dist := INF  # you to the core
var _track: Array = []  # [t, dist] lately
var _t := 0.0
var _rush_t := 0.0
var _rushes := 0
var _voice_t := 6.0
var _noise_t := 4.0
var _slow := 0.0
var _since_surge := 0.0
var _fight_strain := 0.0
var _core_at := Vector3.INF
var _core_v := -1
var _spared := 0  # surges put off in a row
var _call_t := 0.0  # s left to get the surge called
var _log := "--hive-director-log" in OS.get_cmdline_user_args() or "--tunnel-swarm-log" in OS.get_cmdline_user_args()
var stats := {"trickle": 0, "fight": 0, "surge": 0, "rush": 0, "phases": []}


func setup(swarm: TunnelSwarm, block: Dictionary) -> void:
	sw = swarm
	cfg = block
	var wp: Dictionary = Terrain.zone_data.get("waypoints", {}).get(String(cfg.get("core", "vox_core")), {})
	if not wp.is_empty():
		_core_at = Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
	_fields()
	for h in sw.space.layout.get("holes", []):
		if not h.has("q"):
			continue
		var d := {"p": TunnelNav._v(h["p"]), "q": TunnelNav._v(h["q"]), "th": float(h["th"]), "size": String(h["size"]), "r": float(h["r"]),
			"floor": float(h["floor"]), "cav": bool(h["cav"])}
		d["core"] = _core_dist(d["p"])
		_holes.append(d)
	t_for = _span("quiet", Vector2(14.0, 18.0))
	LogBatch.out("HIVE DIRECTOR: %d burrows, core at %s" % [_holes.size(), _core_at.round()])


## Every vertex's way to the core, m (the shut sealers no matter: they open).
func _fields() -> void:
	var nav := sw.nav
	_core_d.resize(nav.vp.size())
	_core_d.fill(INF)
	if not _core_at.is_finite():
		return
	var best := INF
	for v in nav.vp.size():
		var d := nav.vp[v].distance_squared_to(_core_at)
		if d < best:
			best = d
			_core_v = v
	_core_d[_core_v] = 0.0
	var open := [_core_v]
	while not open.is_empty():  # (a few dozen vertices: no heap)
		var bi := 0
		for q in open.size():
			if _core_d[open[q]] < _core_d[open[bi]]:
				bi = q
		var v: int = open.pop_at(bi)
		for a in range(nav.adj0[v], nav.adj0[v + 1]):
			var e := nav.adje[a]
			var o := nav.eb[e] if nav.ea[e] == v else nav.ea[e]
			var nd := _core_d[v] + nav.elen[e]
			if nd < _core_d[o]:
				_core_d[o] = nd
				open.append(o)


func _core_dist(p: Vector3) -> float:
	var q := p
	q.y = minf(p.y, float(sw.space.floor_at(p + Vector3(0, 3, 0))) + 2.0)  # (what's under it: height counts three times, one flying high was off every way and nothing came)
	var here := sw.nav.locate(q, 0, 320.0)
	if here.x < 0.0:
		return p.distance_to(_core_at) if sw.nav.in_hall(p) else INF  # (the last chamber's open floor, far from any way: straight across)
	return core_at(int(here.x), here.z)


## s along edge e: how far that is from the core.
func core_at(e: int, s: float) -> float:
	return minf(_core_d[sw.nav.ea[e]] + s, _core_d[sw.nav.eb[e]] + sw.nav.elen[e] - s)


func _span(ph: String, d: Vector2) -> float:
	var v = cfg.get(ph, [d.x, d.y])
	return randf_range(float(v[0]), float(v[1])) if v is Array else float(v)


# --- the tick --------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_t += dt
	t_in += dt
	_since_surge += dt
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		_measure()
		if _call_t > 0.0:  # (the air was busy: again)
			_call_t = 0.0 if _say("hive_surge") else _call_t - 0.5
	if _tell > 0.0:
		_tell -= dt
		if _tell <= 0.0:
			_noise("expl_distant", -2.0, 30.0)
		return
	_voice(dt)
	match phase:
		"quiet":
			_quiet(dt)
		"trickle":
			_come(dt, "trickle")
		"fight":
			_come(dt, "fight")
		"surge":
			_surge(dt)
	if phase != "surge":
		_answer(dt)
	if phase != "surge" and t_in >= t_for:
		_turn()


## Whom it's about: the one furthest in (the first of you to meet things).
func _lead():
	var best = null
	var bd := INF
	for mech in sw._mechs:
		if mech is Wingman and not mech is RemotePilot:
			continue
		var d := _core_dist(mech.pos)
		if best == null or d < bd:
			best = mech
			bd = d
	return best if best != null else (sw._mechs[0] if not sw._mechs.is_empty() else null)


func _measure() -> void:
	var who = _lead()
	if who == null:
		return
	k = float(cfg.get("k", 1.0))
	var people := 0
	for mech in sw._mechs:
		people += 0 if (mech is Wingman and not mech is RemotePilot) else 1
	k *= 1.0 + PLAYER_K * maxi(0, people - 1)
	_dist = _core_dist(who.pos)
	_track.append([_t, _dist])
	while _track.size() > 2 and _t - float(_track[0][0]) > RUSH_S:
		_track.pop_front()
	# the strain
	var on := 0
	if Game.swarm != null:
		on = (Game.swarm.latched.get(int(who.slot), []) as Array).size()
	var parts = who.get("parts")
	if parts is Dictionary:
		var sum := 0.0
		for q in parts:
			sum += float(parts[q])
		if _hp >= 0.0:
			_hurt += maxf(0.0, _hp - sum) / 60.0
		_hp = sum
	_hurt = maxf(0.0, _hurt - 0.02)
	var want := clampf(sw.near(who.pos, 70.0) / (45.0 * k) + on * 0.12 + _hurt, 0.0, 1.0)
	strain = move_toward(strain, want, 0.15 if want > strain else 0.05)
	if phase == "fight":
		_fight_strain = maxf(_fight_strain, strain)


func _go(ph: String) -> void:
	(stats["phases"] as Array).append("%.0f %s" % [_t, ph])
	if _log:
		LogBatch.out("HIVE DIRECTOR %.0f s: %s -> %s (strain %.2f, %d in, %.0f m to the core)" % [_t, phase, ph, strain, sw.alive_in(), _dist])
	phase = ph
	t_in = 0.0
	_next = 0.0
	match ph:
		"quiet":
			t_for = _span("quiet", Vector2(18.0, 28.0))
			_voice_t = randf_range(5.0, 9.0)
		"trickle":
			t_for = _span("trickle", Vector2(30.0, 48.0))
			_voice_t = randf_range(10.0, 20.0)
		"fight":
			t_for = _span("fight", Vector2(28.0, 42.0))
			_fight_strain = 0.0
			_voice_t = randf_range(10.0, 18.0)


func _turn() -> void:
	var order: Array = cfg.get("order", ["quiet", "trickle", "fight", "trickle", "surge"])
	_step = (_step + 1) % order.size()
	var ph := String(order[_step])
	if phase == "fight" and _fight_strain < 0.25 and ph == "trickle":
		_step = (_step + 1) % order.size()  # (they walked through it: straight to the surge)
		ph = String(order[_step])
	if ph == "surge" and strain > 0.45 and _spared < 2:
		_spared += 1  # (they're on their knees: a breather first, then the surge)
		_step = posmod(_step - 1, order.size())
		ph = "quiet"
	if ph == "quiet" and _in_core():
		ph = "trickle"
	if ph == "surge":
		_spared = 0
		_start_surge()
	else:
		_go(ph)


func _in_core() -> bool:
	if _dist < float(cfg.get("core_r", 420.0)):
		return true
	var who = _lead()
	return who != null and sw.nav.in_hall(who.pos)


# --- the turns ------------------------------------------------------------------------------------------------------

func _quiet(dt: float) -> void:
	# (something moving in the rock)
	_noise_t -= dt
	if _noise_t <= 0.0:
		_noise_t = randf_range(3.5, 9.0)
		_noise(["alpha_skitter", "alpha_scrabble", "alpha_chatter", "stomp_crush"].pick_random(), randf_range(-20.0, -11.0), randf_range(60.0, 160.0))


## A trickle or a fight: some more, out of the burrows ahead, while there's room.
func _come(dt: float, what: String) -> void:
	if strain > 0.85 and t_in > 8.0:
		t_for = minf(t_for, t_in + 4.0)  # (enough: no more, and on to the next)
		return
	_next -= dt
	if _next > 0.0:
		return
	var room := int(int(CAP[what]) * k) - sw.alive_in()
	if what == "trickle":
		_next = randf_range(1.1, 2.6)
		if room <= 0:
			return
		var h := _hole("s", 0.75)
		if h.is_empty():
			return
		var kind := "warrior" if randf() < 0.25 else "tank"
		stats["trickle"] += _out(kind, h, mini(room, ceili(randi_range(1, 3) * k)))
	else:
		_next = randf_range(3.2, 5.0)
		if room <= 0:
			return
		for q in randi_range(2, 3):
			var h := _hole("s", 0.65)
			if h.is_empty():
				continue
			stats["fight"] += _out("tank", h, ceili(randi_range(4, 7) * k))
			stats["fight"] += _out("warrior", h, ceili(randi_range(1, 2) * k))
		if randf() < 0.3:
			var hm := _hole("m", 0.65)
			if not hm.is_empty():
				stats["fight"] += _out("grappler", hm, 1)


func _start_surge() -> void:
	if not _any_way():
		_go("quiet")  # (nowhere for it to come from: up on the rim the rock shook, the wing called it, and nothing came)
		return
	_go("surge")
	_since_surge = 0.0
	_tell = TELL_S
	_left = int(float(cfg.get("surge", 340)) * k)
	_big = int(ceilf(2.0 * k))
	_surge_holes = []
	for q in 9:
		var h := _hole("s", 0.6)
		if not h.is_empty() and not _surge_holes.has(h):
			_surge_holes.append(h)
	for q in 3:
		var h := _hole("m", 0.6)
		if not h.is_empty() and not _surge_holes.has(h):
			_surge_holes.append(h)
	var who = _lead()
	if who != null:
		_shake(who.pos, 2)
	_call_t = 0.0 if _say("hive_surge") else 7.0


func _any_way() -> bool:
	if _dist == INF:
		return false
	for q in 6:
		if not _hole("s", 0.6).is_empty():
			return true
	return not sw.nav.route_points(320.0, 0).is_empty()


func _surge(dt: float) -> void:
	_next -= dt
	if _left > 0 and _next <= 0.0:
		_next = 0.25
		var room := int(CAP["surge"] * k) - sw.alive_in()
		var many := mini(mini(_left, room), ceili(5.0 * k))
		if many > 0:
			var got := 0
			if not _surge_holes.is_empty():
				var h: Dictionary = _surge_holes.pick_random()
				if h["size"] == "m" and randf() < 0.2:
					got += _out("grappler", h, 1)
				got += _out("warrior" if randf() < 0.22 else "tank", h, many)
			if got == 0:
				got = _along("tank", many)
			_left -= maxi(got, 1)
			stats["surge"] += got
		if _big > 0 and t_in > 9.0:
			_big -= 1
			var hl := _hole("l", 0.6)
			if (hl.is_empty() or _out("destroyer", hl, 1) == 0) and _along("destroyer", 1) == 0:
				_big = 0
	var who = _lead()
	if who == null:
		return
	if (_left <= 0 and t_in > 15.0 and sw.near(who.pos, NEAR_R) < int(SURGE_OVER * k)) or t_in > SURGE_S:
		_step = 0
		_go("quiet" if not _in_core() else "trickle")
		_say("hive_stress")


## What you do, answered (a sealer in the way; flying through).
func _answer(dt: float) -> void:
	var who = _lead()
	if who == null:
		return
	if _since_surge > 25.0 and sw._tick % 20 == 0:
		var g: int = sw.space.shut_gate_near((who.pos as Vector3) + Vector3(0, 30, 0), GATE_R)
		if g >= 0 and not _gates_done.has(g):
			_gates_done[g] = true
			_start_surge()
			return
	_rush_t -= dt
	if _rush_t > 0.0 or _track.size() < 2:
		return
	var span := float(_track[-1][0]) - float(_track[0][0])
	if span < RUSH_S * 0.8:
		return
	var v := (float(_track[0][1]) - float(_track[-1][1])) / span
	if v < RUSH_V:
		_rushes = maxi(0, _rushes - 1)
		_rush_t = RUSH_EVERY
		return
	# (into the way ahead: where you'll be in 4 to 8 s, off the walls and the crown)
	_rush_t = RUSH_EVERY
	_rushes += 1
	var lo := v * 3.5
	var hi := v * 8.0 + 60.0
	var ahead := _holes.filter(func(h):
		var gap: float = _dist - float(h["core"])
		return gap > lo and gap < hi and (h["p"] as Vector3).distance_to(who.pos) < hi + 80.0)
	if ahead.is_empty():
		return
	ahead.shuffle()
	var got := 0
	var many := ceili((10.0 + 6.0 * mini(_rushes, 5)) * k)
	for h in ahead:
		if got >= many:
			break
		match String(h["size"]):
			"s":
				got += _out("tank", h, 6)
			"m":
				got += _out("grappler", h, 1) if _rushes > 1 else 0
			"l":
				got += _out("destroyer", h, 1) if _rushes > 2 and _open_to(h) else 0
	stats["rush"] += got
	if _log:
		LogBatch.out("HIVE DIRECTOR %.0f s: %.0f km/h toward the core, %d put in the way" % [_t, v * 3.6, got])


# --- where they come out ---------------------------------------------------------------------------------------------

## A burrow of this size near the lead, ahead of them (toward the core) this share of the time; {} none.
func _hole(size: String, ahead: float) -> Dictionary:
	var who = _lead()
	if who == null:
		return {}
	var lo := float(HOLE_NEAR[size])
	var hi := float(HOLE_FAR[size])
	var front: Array = []
	var back: Array = []
	for h in _holes:
		if h["size"] != size:
			continue
		var d := (h["p"] as Vector3).distance_to(who.pos)
		# (near as the crow flies and near along the way: not the next tunnel's, not past a shut sealer)
		if d < lo or d > hi or absf(_dist - float(h["core"])) > d * 1.5 + 60.0 or not _open_to(h):
			continue
		(front if float(h["core"]) < _dist else back).append(h)
	var from := front if (randf() < ahead and not front.is_empty()) or back.is_empty() else back
	if from.is_empty() and _in_core():
		return _chamber_hole(size, who.pos)
	return from.pick_random() if not from.is_empty() else {}


## The last chamber's own burrows (it's open floor, wall to wall): Black Marrow's are all 290 m and more from the middle and up its walls, so none
## was ever near enough, and once its first wave was dead nothing came at whoever fought the Superior. One of the nearest CHAMBER_PICK; {} none.
const CHAMBER_PICK := 4
func _chamber_hole(size: String, at: Vector3) -> Dictionary:
	var r := float(cfg.get("core_r", 420.0)) * 1.6  # (its walls stand well outside core_r)
	var near: Array = []
	for h in _holes:
		var p: Vector3 = h["p"]
		if h["size"] != size or not h["cav"] or absf(p.y - _core_at.y) > 330.0 or Vector2(p.x - _core_at.x, p.z - _core_at.z).length() > r:
			continue
		var d := p.distance_to(at)
		if d > float(HOLE_NEAR[size]) and d < r:
			near.append([d, h])
	near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	near.resize(mini(near.size(), CHAMBER_PICK))
	return near.pick_random()[1] if not near.is_empty() else {}


func _open_to(h: Dictionary) -> bool:
	var nav := sw.nav
	var grp := int(TunnelNav.KIND_GROUP["destroyer"]) if h["size"] == "l" else 0  # (theirs: a way too narrow for them is no way)
	var at: Vector3 = h["p"] if h["cav"] else Vector3(h["p"].x, h["floor"], h["p"].z)  # (a burrow up a wall: the way under it, as spawn_hole has it)
	var here := nav.locate(at, grp, 320.0)
	return here.x >= 0.0 and nav.dist_at(int(here.x), here.z, grp) < float(HOLE_FAR[h["size"]]) * 1.8


func _out(kind: String, h: Dictionary, many: int) -> int:
	var got := 0
	for q in many:
		if not sw.spawn_hole(kind, h):
			break
		got += 1
	if got > 0 and Game.gore != null and randf() < 0.5:
		Game.gore.dust(h["p"], 4.0 + float(h["r"]) * 0.3)
	return got


## Down the tunnels from out of sight (no burrow to hand).
func _along(kind: String, many: int) -> int:
	var grp := int(TunnelNav.KIND_GROUP[kind])
	var cand := sw.nav.route_points(randf_range(260.0, 380.0), grp)
	if cand.is_empty():
		return 0
	cand = sw.unseen(cand)
	var c: Array = cand.pick_random()
	var e := int(c[0])
	var s := float(c[1])
	var away := 1.0 if sw.nav.dist_at(e, minf(s + 1.0, sw.nav.elen[e]), grp) > sw.nav.dist_at(e, s, grp) else -1.0
	var got := 0
	for q in many:
		got += 1 if sw.spawn_route(kind, e, s + away * randf_range(0.0, 60.0), away, 0.5) else 0
	return got


# --- what's heard and felt ------------------------------------------------------------------------------------------

func _shake(at: Vector3, hard: int) -> void:
	rumble(at, hard)
	if Net.online():
		Net.send_fx("hv", Vector3(HiveDefences.HV_RUMBLE, hard, 0), at)


## The rock shakes round at: dust off the crown, a jolt through the machine (every player's own).
static func rumble(at: Vector3, hard: int) -> void:
	var pl = Game.player
	if pl == null:
		return
	var d: float = at.distance_to(pl.pos)
	if d > 700.0:
		return
	pl.jolt.emit(0.35 * hard)
	if Game.sfx != null:
		Game.sfx.play("expl_debris", -5.0, 0.12, d, 0.6, 200.0)
		Game.sfx.play("fort_groan", -9.0, 0.1, d + 40.0, 0.55, 200.0)
	if Game.gore == null or Terrain.interior == null:
		return
	for q in 5 * hard:
		var a := randf() * TAU
		var r := randf_range(10.0, 90.0)
		var p: Vector3 = pl.pos + Vector3(cos(a) * r, 10.0, sin(a) * r)
		var up: Vector3 = Terrain.interior.ray(p, p + Vector3(0, 220, 0))
		if up.is_finite():
			Game.gore.dust(up - Vector3(0, 3, 0), 5.0)
			Game.gore.rubble(up - Vector3(0, 3, 0), randf_range(0.6, 1.8), Color(0.34, 0.32, 0.3), Vector3(0, -4, 0))


func _noise(s: String, db: float, dist: float) -> void:
	if Game.sfx != null:
		Game.sfx.play(s, db, 0.2, dist, randf_range(0.65, 0.9))


func _voice(dt: float) -> void:
	_voice_t -= dt
	if _voice_t > 0.0:
		return
	_voice_t = randf_range(14.0, 24.0)
	match phase:
		"quiet":
			_say("hive_vibe" if _t < 150.0 or randf() < 0.3 else "hive_paranoia")
		"trickle":
			_say("hive_paranoia" if randf() < 0.6 else "hive_stress")
		"fight":
			if strain > 0.5:
				_say("hive_stress")


## One of the wing says their line of this kind, whoever can.
func _say(slot: String) -> bool:
	var w := Game.wing.filter(func(x): return HiveLines.can(x, slot))
	return not w.is_empty() and HiveLines.say(w.pick_random(), slot)


func line() -> String:
	return "; director %s %.0f/%.0f s, strain %.2f, k %.2f, sent trickle %d fight %d surge %d rush %d, %.0f m to go" % [phase, t_in, t_for, strain, k,
		stats["trickle"], stats["fight"], stats["surge"], stats["rush"], _dist]
