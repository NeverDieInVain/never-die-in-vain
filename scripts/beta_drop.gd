class_name BetaDrop
extends Node
## A GAME OPERATION's BETA THAT FALL, AND BETA THAT ARE MOVED (a player on Discord 2026-12-23: "BETA to be repositioned at arbitrary
## 3D coordinates, including mid-air"): the maker's own herds and Laser-class groups (scripts/custom_missions/placements.gd):
##   "height": H     it comes on H m over the ground at its point, falls and lands. There from the start: at the start of the fight
##                   (a Laser-class group "asleep": on its "wake"). A reserve: when its event brings it on. A copy ("repeat_s"): again.
##   ["teleport", "op_<id>", [x, z](, H)]   an event: the group, all of it that's alive, is at that place now; with H it falls there.
## HOW: a formation in the air is "asleep" to the swarm (not stepped, not shot, on nobody's sensors, attacks nobody) but drawn, its
## materials a copy with the shader's g_lift up. b["drop"] marks it, from the mission's start for one still to fall; whoever walks a
## formation leaves one of those alone (StoryGroups._advance_groups, OpHerds, WaveDirector). Woken by anything up there, one that
## waits falls, and one that falls is put back to sleep till it's down. It lands awake and carries on as it was: its orders, its
## route, the director's target. It attacks nobody up there.
## SHOT IN THE AIR (the Developer 2026-12-24: "make each one shootable"): rounds, bursts and missiles meet each of them where it's drawn
## (Swarm.fall_b, _trace_fall, _fall_burst; Swarm.fall_spheres). One killed falls on with the rest, limp. The AI don't aim at them.
## Everyone broken off comes along (one holding on to a TSF stays on it till it's off); the dead stay where they lie. A place in a
## standing building is moved to clear ground beside it. The place is kept on the map.
## THE HOST DECIDES when and where ("bdrop", with the places it changed); every machine draws the fall itself, by the same formula.
## STAGGERED (the Developer 2026-12-24: "Stagger it"; they came down as one flat sheet): each of them starts up to spread_of(h) higher
## than the rest by its own id, so they land one after another, over 1.5 to 2 s from high up. The formation wakes with the last one down.
## Cost: nothing while nothing waits or falls (no process); while one falls, one uniform a material and a look at its chunks a frame.
## TEST: BETADROP log lines; tools/beta_drop_test.gd; --bdlog: every machine, where each of them is every 2 s (a guest's follows the host's).

const G := 9.81
const V_MAX := 80.0  # m/s: as fast as they fall
const HEIGHT := [20.0, 2000.0]  # m over the ground, what a file can ask for
const SPREAD := 0.3  # of the height: how far apart the lowest and the highest of a falling formation are
const SPREAD_MAX := 160.0  # m
const PUFFS := 24  # dust where they land, near a pilot
const LATE := 6.0  # s into the fight: a guest that never heard of a drop has it on the ground
const HUNT_R := 1600.0  # m (OpHerds.SEEN_R)
const EDGE := 200.0  # m kept from the map's edge (Terrain.in_bounds)

static var live: BetaDrop = null

var s  # Story
var _h := {}  # story group -> its "height"
var _wait: Array = []  # formation indices up there till the fight starts
var _hold: Array = []  # formation indices up there till they're woken
var _fall := {}  # formation index -> {t, h, mats: {original: copy}, set: [[node, original], ...], on: [creatures on a hull]}
var _fight_t := -1.0
var _log := "--bdlog" in OS.get_cmdline_user_args()
var _log_t := 0.0
var _moved := {}  # (a guest) formation index -> [ms, place, quiet]: put there just now; the formations' sync from before it is late


## m between the lowest and the highest of a formation let go at h.
static func spread_of(h: float) -> float:
	return minf(h * SPREAD, SPREAD_MAX)


## How far up the spread one of them is, 0..1, by its walk phase (its id and its traits' fraction): swarm.gdshader's g_spread, Swarm.fall_y.
static func above(ph: float) -> float:
	return fposmod(floorf(ph) * 0.618034, 1.0)


static func wanted(mission: Dictionary) -> bool:
	return (mission.get("op_drops") is Array and not (mission["op_drops"] as Array).is_empty()) \
		or ((mission.get("story", {}) as Dictionary).get("events", []) as Array).any(func(e): return (e.get("do", []) as Array).any(func(c): return c is Array and not c.is_empty() and str(c[0]) == "teleport"))


## How high over its point a placed group comes on, 0: on the ground.
static func height_of(group: String) -> float:
	return float(live._h.get(group, 0.0)) if live != null else 0.0


## m fallen t s after it's let go.
static func fallen(t: float) -> float:
	var t1 := V_MAX / G
	return 0.5 * G * t * t if t < t1 else 0.5 * G * t1 * t1 + V_MAX * (t - t1)


func setup(story, mission: Dictionary) -> void:
	s = story
	name = "BetaDrop"
	live = self
	for e in mission.get("op_drops", []):
		var g := String(e.get("group", ""))
		var h := float(e.get("height", 0.0))
		if h <= 0.0 or not s.groups.has(g):
			continue
		_h[g] = h
		if bool(e.get("reserve", false)):
			continue  # (WaveDirector.release drops it)
		for b in s.swarm.nest_blobs(int(s.groups[g])):
			b["drop"] = h
			(_hold if bool(e.get("asleep", false)) else _wait).append(s.swarm.blobs.find(b))
	_idle()
	LogBatch.out("BETADROP setup: %d groups with a height, %d fall at the start" % [_h.size(), _wait.size()])


func _exit_tree() -> void:
	if live == self:
		live = null


func _idle() -> void:
	set_process(not _wait.is_empty() or not _hold.is_empty() or not _fall.is_empty() or not _moved.is_empty() or _log)


func _process(dt: float) -> void:
	if s == null or s.swarm == null:
		return
	if _log and s.m.mission_t >= _log_t:
		_log_t = floorf(s.m.mission_t / 2.0) * 2.0 + 2.0
		_say_all()
	if not _wait.is_empty() and not String(s.beat.get("id", "start_")).begins_with("start_"):
		if _fight_t < 0.0:
			_fight_t = s.m.mission_t
		if Net.is_host():
			for bi in _wait.duplicate():
				_let_go(bi)
		elif s.m.mission_t - _fight_t > LATE:
			for bi in _wait.duplicate():
				_put(bi, s.swarm.blobs[bi]["pos"], 0.0, false, PackedInt32Array(), PackedVector2Array())
	for bi in _hold.duplicate() + _wait.duplicate():
		if not s.swarm.blobs[bi].get("asleep", false):
			# (an event's "wake", or whatever else wakes a formation: it comes down now)
			s.swarm.blobs[bi]["asleep"] = true
			(s.swarm.blobs[bi]["node"] as Node3D).visible = false
			if Net.is_host():
				_let_go(bi)
	for bi in _fall.keys():
		_step(bi, dt)
	for bi in _moved.keys():
		var mv: Array = _moved[bi]
		var b: Dictionary = s.swarm.blobs[bi]
		if Time.get_ticks_msec() - int(mv[0]) > 1000:
			_moved.erase(bi)
		elif FlightNav.flat(b["pos"], mv[1]) > 100.0:
			b["pos"] = mv[1]
			if mv[2]:
				b["asleep"] = true
				(b["node"] as Node3D).visible = false
	_idle()


func _say_all() -> void:
	for bi in s.swarm.blobs.size():
		var b: Dictionary = s.swarm.blobs[bi]
		var n := 0
		for c in b["creatures"]:
			if Swarm.balive(c) and Swarm.bdet(c):
				n += 1
		LogBatch.out("BETADROP AT %.0f %s formation %d (%.0f, %.0f) %s %.0f m up, %d alive, %d out" % [s.m.mission_t, "host" if Net.is_host() else "guest", bi, (b["pos"] as Vector3).x, (b["pos"] as Vector3).z,
			"in the air" if _fall.has(bi) else ("asleep" if b.get("asleep", false) else "awake"), (b["node"] as Node3D).position.y, Scan.alive_n(s.swarm, b), n])


## (host) One that's up there comes down now.
func _let_go(bi: int) -> void:
	var b: Dictionary = s.swarm.blobs[bi]
	drop(bi, b["pos"], float(b["drop"]))


## (host) A placed group, at `at`, h m up (0: on the ground). True when there was anything alive to move.
func drop_group(g: String, at: Vector3, h: float) -> bool:
	var any := false
	if s.groups.has(g):
		for b in s.swarm.nest_blobs(int(s.groups[g])):
			any = drop(s.swarm.blobs.find(b), at, h) or any
	return any


## (host) An event's "teleport": the group and what has joined it (its "ramp").
func teleport(g: String, at: Vector3, h: float) -> void:
	if not Net.is_host() or not s.groups.has(g):
		return
	if s.ss != null and s.ss.director != null:
		for e in s.ss.director.pool:
			if String(e["group"]) == g and e["state"] != "out":
				LogBatch.out("BETADROP %.1f %s isn't on the map: not moved" % [s.m.mission_t, g])
				return
	var any := drop_group(g, at, h)
	if OpHerds.live != null:
		for hd in OpHerds.live.herds:
			if String(hd["group"]) == g and int(hd["extra_nest"]) >= 0:
				for b in s.swarm.nest_blobs(int(hd["extra_nest"])):
					if not b.get("asleep", false) or b.has("drop"):
						drop(s.swarm.blobs.find(b), at, h)
	if not any:
		LogBatch.out("BETADROP %.1f %s has nobody left alive: not moved" % [s.m.mission_t, g])


## (host) One formation, on every machine. One that sleeps and is put down on the ground sleeps on there.
func drop(bi: int, at: Vector3, h: float) -> bool:
	var sw = s.swarm
	var b: Dictionary = sw.blobs[bi]
	if not (b["creatures"] as Array).any(func(c): return Swarm.balive(c)):
		return false
	var lim := Terrain.HALF - EDGE
	var e: Vector2 = b["ext"]
	var mx := maxf(lim - e.x, 0.0)
	var mz := maxf(lim - e.y, 0.0)
	var p := Vector3(clampf(at.x, -mx, mx), 0.0, clampf(at.z, -mz, mz))
	var quiet: bool = h <= 0.0 and b.get("asleep", false) and not b.has("drop")
	_gather(bi)
	var ids := PackedInt32Array()
	var offs := PackedVector2Array()
	_clear_ground(b, p, ids, offs)
	_put(bi, p, h, quiet, ids, offs)
	Net.send_sortie_ev("bdrop", {"b": bi, "x": p.x, "z": p.z, "h": h, "q": quiet, "ms": Net.clock_ms(), "n": ids, "o": offs})
	if JoinRun.host_live != null:
		JoinRun.host_live.dropped(bi, p, ids, offs)  # (for a pilot who joins later)
	return true


## (guest) The host's word.
func from_net(d: Dictionary) -> void:
	var bi := int(d.get("b", -1))
	if Net.is_host() or s == null or bi < 0 or bi >= s.swarm.blobs.size() or not d.get("n") is PackedInt32Array or not d.get("o") is PackedVector2Array:
		return
	_gather(bi, int(d.get("ms", 0)))
	_put(bi, Vector3(float(d["x"]), 0.0, float(d["z"])), float(d["h"]), bool(d["q"]), d["n"], d["o"])


## Any of it alive and off hunting near a pilot: a fresh copy doesn't come out of the sky while there is (they'd be gone from the fight).
func hunting(b: Dictionary) -> bool:
	for c in b["creatures"]:
		if Swarm.balive(c) and Swarm.bdet(c) and s.swarm.near_human(Swarm.bpos(c), HUNT_R):
			return true
	return false


# --- every machine ------------------------------------------------------------------------------------

## Everyone alive back in the formation's mass, its dead out of its own meshes and into the ground's. host_ms: a guest's, when.
func _gather(bi: int, host_ms := -1) -> void:
	var sw = s.swarm
	var b: Dictionary = sw.blobs[bi]
	_down(bi)
	b["pinned"] = []  # (_to_mass takes each off it, one search each)
	var on := []
	for c: Dictionary in b["creatures"]:
		if _home(c, host_ms):
			on.append(c)
	b["pinned"] = on.duplicate()
	_unlist(bi)
	b["_on"] = on


func _unlist(bi: int) -> void:
	var sw = s.swarm
	if not sw.authority:
		return  # (a guest's are its puppets: _puppet_remove)
	for list: Array in [sw._active, sw._dormant]:
		for i in range(list.size() - 1, -1, -1):
			var c: Dictionary = list[i]
			if int(Swarm.bblob(c)) == bi and not Swarm.bdet(c):
				sw._gdel(int(c["id"]))
				list.remove_at(i)


## One of them. True: it's on a TSF's hull and stays there for now.
func _home(c: Dictionary, host_ms: int) -> bool:
	var sw = s.swarm
	var id := int(c["id"])
	if sw._alive[id] == 0:
		if c.has("mvd"):
			# (still falling dead on the live mesh: its body on the ground now, as _settle_list does)
			var data: Color = sw._cdm[id]
			c["mv"] = int(c["mvd"])
			c.erase("mvd")
			sw._dead_bucket(c)
			sw._place(c)
			(sw._mmv[id] as MultiMesh).set_instance_custom_data(sw._idx[id], data)
			sw._cdm[id] = data
			(sw._ffv[id] as MultiMesh).set_instance_custom_data(sw._fi[id], data)
		elif not (sw._chv[id] as Dictionary).has("mv"):
			sw._hide(c)  # (no body of its own on this look: it would go up with the herd)
		return false
	if sw._fl[id] & Swarm.F_LATCHED:
		return true
	if c.has("swing"):
		sw._end_swing(c, c["swing"])
	if sw._det[id] == 0:
		return false
	if SeawallSite.current != null:
		SeawallSite.current.let_go(c)
	if sw._fl[id] & Swarm.F_AIR:
		sw._fl[id] &= ~Swarm.F_AIR
		sw._set_flag(c, Swarm.F_AIR, false)
	if sw._fl[id] & Swarm.F_WIND and sw.authority:
		sw._end_wind(c)
	if sw._fl[id] & Swarm.F_DOWN:
		sw._g_up(c)
	if sw._fl[id] & Swarm.F_PREY:
		sw.story_prey(c, null)
	if sw.authority:
		sw._gdel(id)
		sw._atk[id] = 0
	else:
		if host_ms >= 0:
			c["rj_t"] = sw._host_t(host_ms)  # (a snapshot from before doesn't bring it back: remote_rejoin)
		sw._puppet_remove(c)
		c.erase("hide_at")
		c.erase("at")
	sw._to_mass(c)
	return false


## (host) The places that would be inside a standing building, each moved to the nearest clear ground.
func _clear_ground(b: Dictionary, p: Vector3, ids: PackedInt32Array, offs: PackedVector2Array) -> void:
	var props = Game.props
	if props == null:
		return
	for c: Dictionary in b["creatures"]:
		var o: Vector3 = Swarm.boff(c)
		if props.roof_at(p.x + o.x, p.z + o.z, 1.0e4) == -INF:
			continue
		for k in 96:
			var r := 10.0 + 10.0 * float(k / 8)
			var a := TAU * (float(k % 8) / 8.0 + float(int(c["id"]) % 7) / 56.0)
			var q := Vector2(o.x + cos(a) * r, o.z + sin(a) * r)
			if props.roof_at(p.x + q.x, p.z + q.y, 1.0e4) == -INF and Terrain.in_bounds(p.x + q.x, p.z + q.y):
				ids.append(int(c["id"]))
				offs.append(q)
				break


## The formation at p, h m up. (It's all in its mass: _gather.)
func _put(bi: int, p: Vector3, h: float, quiet: bool, ids: PackedInt32Array, offs: PackedVector2Array) -> void:
	var sw = s.swarm
	var b: Dictionary = sw.blobs[bi]
	_wait.erase(bi)
	_hold.erase(bi)
	b.erase("drop")
	for i in mini(ids.size(), offs.size()):
		if ids[i] < 0 or ids[i] >= sw.creatures.size() or int(Swarm.bblob(sw.creatures[ids[i]])) != bi:
			continue
		var c: Dictionary = sw.creatures[ids[i]]
		sw._home.erase(ids[i])
		sw._set_place(c, b, Vector3(offs[i].x, Swarm.boff(c).y, offs[i].y))
	var bp := Vector3(p.x, Terrain.height(p.x, p.z), p.z)
	var node: Node3D = b["node"]
	b["pos"] = bp
	b["at"] = bp
	b["hd_at"] = bp
	b["dust_at"] = bp
	b.erase("still")
	node.position = Vector3(bp.x, 0.0, bp.z)
	node.reset_physics_interpolation()
	for c: Dictionary in b["creatures"]:
		var id := int(c["id"])
		if sw._alive[id] != 0 and sw._det[id] == 0 and not (sw._fl[id] & Swarm.F_LATCHED):
			var o: Vector3 = sw._off[id]
			sw._pos[id] = Vector3(bp.x + o.x, bp.y, bp.z + o.z)
	for id in ids:
		if id >= 0 and id < sw.creatures.size() and sw._alive[id] != 0 and sw._det[id] == 0:
			sw._place(sw.creatures[id])
	sw._dust_follow(b)
	if not Net.is_host():
		_moved[bi] = [Time.get_ticks_msec(), bp, quiet]
	if quiet:
		b["asleep"] = true
		node.visible = false
	elif h > 0.0:
		b["asleep"] = true
		b["drop"] = h
		b.erase("wake_r")
		node.visible = true
		if b.get("dust_mi") is Node3D and is_instance_valid(b["dust_mi"]):
			(b["dust_mi"] as Node3D).visible = false
		_fall[bi] = {"t": 0.0, "h": h, "mats": {}, "set": [], "on": b.get("_on", []), "spread": spread_of(h)}
		_lift(bi, h)
	else:
		b["asleep"] = false
		b.erase("wake_r")
		node.visible = true
	b.erase("_on")
	_idle()
	LogBatch.out("BETADROP %.1f formation %d at (%.0f, %.0f), %.0f m up, %d alive, %d moved clear of buildings%s (%s)" % [s.m.mission_t, bi, bp.x, bp.z, h,
		Scan.alive_n(sw, b), ids.size(), ", asleep" if quiet else "", "host" if Net.is_host() else "guest"])


func _step(bi: int, dt: float) -> void:
	var f: Dictionary = _fall[bi]
	f["t"] = float(f["t"]) + dt
	var b: Dictionary = s.swarm.blobs[bi]
	if not b.get("asleep", false):
		# (woken up there: asleep again, and any that broke off in between back with it)
		b["asleep"] = true
		for c: Dictionary in b["creatures"]:
			if s.swarm._alive[int(c["id"])] != 0 and s.swarm._det[int(c["id"])] != 0:
				_home(c, -1)
		_unlist(bi)
	for i in range((f["on"] as Array).size() - 1, -1, -1):
		var c: Dictionary = f["on"][i]
		if not (s.swarm._fl[int(c["id"])] & Swarm.F_LATCHED):  # (off the hull: up with the rest, or its body on the ground)
			_home(c, -1)
			(f["on"] as Array).remove_at(i)
			_unlist(bi)
	var y := float(f["h"]) - fallen(float(f["t"]))
	if y <= 0.0:
		_touch(b, f, y)
	if y > -float(f["spread"]):
		_lift(bi, y)
	else:
		_land(bi)


## Those that show dust where they land: [how far up the spread, creature], the lowest first.
func _puffs(b: Dictionary) -> Array:
	var out := []
	if Game.player == null or Game.gore == null:
		return out
	var pp: Vector3 = Game.player.pos
	for c: Dictionary in b["creatures"]:
		var q: Vector3 = Swarm.bpos(c)
		if Swarm.balive(c) and not Swarm.bdet(c) and Vector2(pp.x - q.x, pp.z - q.z).length_squared() < 160000.0:
			out.append([above(float(s.swarm._ph[int(c["id"])])), c])
			if out.size() >= PUFFS:
				break
	out.sort_custom(func(x, z): return x[0] < z[0])
	return out


## The lowest are down (y: 0 to -spread): the thump with the first, dust under each as it lands.
func _touch(b: Dictionary, f: Dictionary, y: float) -> void:
	if not f.has("hit"):
		f["hit"] = true
		f["puffs"] = _puffs(b)
		if Game.player != null and Game.sfx != null:
			var pp: Vector3 = Game.player.pos
			var bp: Vector3 = b["pos"]
			Game.sfx.play("g_slam_hit", 6.0, 0.05, maxf(Vector2(pp.x - bp.x, pp.z - bp.z).length() - float(b["er"]), 0.0), 0.6, 300.0)
	var ps: Array = f["puffs"]
	while not ps.is_empty() and y + float(f["spread"]) * float(ps[0][0]) <= 0.0:
		var c: Dictionary = ps.pop_front()[1]
		if Game.gore != null and Swarm.balive(c) and not Swarm.bdet(c):
			Game.gore.dust(Swarm.bpos(c), 4.0)


## The formation's meshes y m over the ground, the lowest of them (under 0: down already, the rest up to its spread above that). The shader stands each of them on the ground under it, whatever its node's height
## (swarm.gdshader: + g_lift); the node goes up with them for the culling. A chunk made since the last look gets its copy too.
func _lift(bi: int, y: float) -> void:
	var b: Dictionary = s.swarm.blobs[bi]
	var f: Dictionary = _fall[bi]
	var mats: Dictionary = f["mats"]
	(b["node"] as Node3D).position.y = maxf(y, 0.0)
	for ch in (b["chunks"] as Dictionary).values():
		if not ch.has("mv"):
			for mi in ch["mi"]:
				_own(mi, f)
	for k in b:
		if b[k] is MultiMeshInstance3D and String(k).begins_with("ffar_"):
			_own(b[k], f)
	var fb: Dictionary = s.swarm.fall_b
	if fb.has(bi):
		fb[bi][0] = y
		fb[bi][1] = float(f["spread"])
	else:
		fb[bi] = [y, float(f["spread"]), {}, Vector3.INF]  # (shot where they're drawn: Swarm._trace_fall)
	for m in mats.values():
		(m as ShaderMaterial).set_shader_parameter("g_lift", y)
		(m as ShaderMaterial).set_shader_parameter("g_spread", float(f["spread"]))


func _own(mi: MultiMeshInstance3D, f: Dictionary) -> void:
	var m := mi.material_override as ShaderMaterial
	if m == null or m.has_meta("drop"):
		return
	if not (f["mats"] as Dictionary).has(m):
		var own := Swarm.mat_copy(m)
		own.set_meta("drop", true)
		f["mats"][m] = own
	(f["set"] as Array).append([mi, m])
	mi.material_override = f["mats"][m]


## Back on its own materials, on the ground.
func _down(bi: int) -> void:
	if not _fall.has(bi):
		return
	var b: Dictionary = s.swarm.blobs[bi]
	for e in _fall[bi]["set"]:
		if is_instance_valid(e[0]):
			(e[0] as MultiMeshInstance3D).material_override = e[1]
	_fall.erase(bi)
	s.swarm.fall_b.erase(bi)
	s.swarm.air_dead_down(b)
	b.erase("drop")
	var node: Node3D = b["node"]
	node.position.y = 0.0
	node.reset_physics_interpolation()
	if b.get("dust_mi") is Node3D and is_instance_valid(b["dust_mi"]):
		(b["dust_mi"] as Node3D).visible = true


func _land(bi: int) -> void:
	var b: Dictionary = s.swarm.blobs[bi]
	var f: Dictionary = _fall[bi]
	_down(bi)
	b["asleep"] = false
	var bp: Vector3 = b["pos"]
	_touch(b, f, -float(f["spread"]))  # (whoever is left)
	LogBatch.out("BETADROP %.1f formation %d landed at (%.0f, %.0f) after %.1f s, %d alive (%s)" % [s.m.mission_t, bi, bp.x, bp.z, float(f["t"]), Scan.alive_n(s.swarm, b),
		"host" if Net.is_host() else "guest"])
