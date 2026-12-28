extends Node
## A SORTIE ON A TUNNEL MAP (BLACK MARROW on the board and in the MISSION BUILDER; the Developer 2026-12-24). The mission's
## "tunnels" block: {"start": a waypoint of the map, "swarm": TunnelSwarm's block, "win": "superior" | "events"}. The map's ordinary ground
## is kilometres under the Hive, so the flight is stood on the rock's own floor here, on every machine alike, and the BETA are
## the tunnels' own. The debug scenes keep their own placing (HiveSpire._place).
##   "far": [squad, ...]   other flights' drops in the distance (scripts/far_drops.gd), from the landing till everyone is under
##   "end_s": s            from the Superior's death to the debrief
##   "words": [...]        what's said and shown on the way down (the Developer 2026-12-25: a full mission out of it), each once:
##      {"id", "when": {all must hold: "t": s since the landing, "depth": m, "above": m (nobody deeper), "near": [waypoint, m],
##       "gate": m (a shut living gate this near), "gates": n open, "core": true (someone in the Superior's hall),
##       "superior": s since its death}, "say": [radio line, or "*slot": one of the wing in their own words (HiveLines)],
##       "objective": [text, key], "start": "spire_rim" (only from that start)}
##      The host says them, for everyone (Story._say, HiveLines.say); the objective is every machine's own.
## THE ORBITAL DROP first, if the mission has it ("orbital_drop"): the plates' sites are put on the rock and the BETA wait.
## THE SURFACE is off once everyone is under UNDER m: no raids out of the cliffs, the BETA left up there gone, the far drops gone.

const FILES := [Vector2(-4, 0), Vector2(-10, 24), Vector2(46, 36), Vector2(12, 34),
	Vector2(-57, 43), Vector2(67, 53), Vector2(-13, 61), Vector2(39, 73)]  # (HiveSpire.FILES)
const TUNNEL_FILE := 0.35  # (the flight closer together: a bore is not the rim)
const END_S := 15.0  # s from the Superior's death to the debrief
const UNDER := 90.0  # m below the rim
const LOOK := 0.5  # s between looks at the words and the surface
const WAIT_SAY := 14.0  # s a pilot's line waits for the air to be free
const QUIET_S := 7.0  # s the tunnels' BETA take to go still once the Superior is dead

static var live = null

var s  # Story
var cfg := {}
var space = null
var _stood := false
var _over := false
var surface_on := true
var _down_t := -1.0  # mission_t the flight was down (the drop's end, or stood here)
var _dead_at := -1.0
var _said := {}  # word id -> true
var _wing_say: Array = []  # [HiveLines slot, the last moment for it, not before]
var _look := 0.0
var _far: FarDrops = null
var _held := []  # [node, its process mode] while the drop plays
var _sites := false
var _keep := false  # (tests: --keep-surface, the surface never goes off; the far drops stay)
var _tour_s := 0.0  # (tests: --marrow-tour=<s>: the whole flight is put at the next point down, each that many s)
var _tour_i := 0
var _kill_at := INF  # (tests: --superior-dies=<s>, the host kills it then)


static func wanted(mission: Dictionary) -> bool:
	return mission.get("tunnels") is Dictionary and Terrain.interior != null and DebugScenes.current.is_empty()


func setup(story, mission: Dictionary) -> void:
	s = story
	cfg = mission["tunnels"]
	space = Terrain.interior
	name = "OpTunnels"
	live = self
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--superior-dies="):
			_kill_at = float(a.get_slice("=", 1))
		elif a.begins_with("--marrow-tour="):
			_tour_s = float(a.get_slice("=", 1))
		elif a == "--no-far":
			cfg.erase("far")
		elif a == "--keep-surface":
			_keep = true
	process_priority = -10  # (before the map's own look at the Superior: its debug scenes' closing words aren't for a sortie)
	if cfg.get("swarm") is Dictionary:  # (none: the builder's tunnel BETA at NONE; the Hive's own defences stay)
		s.m.world_root.add_child(TunnelSwarm.make(s.m, cfg["swarm"]))


func _exit_tree() -> void:
	if live == self:
		live = null


func superior_dead() -> bool:
	return space != null and space.defences != null and space.defences.get("dead") == true


## How many of the living gates are open.
func gates_open() -> int:
	return space._gates.filter(func(g): return float(g["hp"]) <= 0.0).size() if space != null else 0


## Metres below the rim, the deepest of the flight.
func depth() -> float:
	var low := INF
	for w in Game.wing + [Game.player]:
		if w != null and is_instance_valid(w) and w.get("alive") == true and w.get("hostile") != true:
			low = minf(low, w.pos.y)
	return maxf(float(Terrain.zone_data["waypoints"]["spire_rim"]["y"]) - low, 0.0) if low < INF and _stood else 0.0


## (the host) The tunnels' BETA come at the flight from all round (an event's ["surge"]).
func surge() -> void:
	var sw = TunnelSwarm.live
	if sw != null and sw.authority and sw.director != null:
		sw.director._start_surge()
		LogBatch.out("OP TUNNELS %.1f a surge" % s.m.mission_t)


## The start's rock floor at this slot's place in the flight, and its heading: [Vector3, yaw] (ARCADE RESPAWNS come back here).
func spot(slot: int) -> Array:
	var wp: Dictionary = Terrain.zone_data["waypoints"][String(cfg.get("start", "spire_rim"))]
	var yaw := deg_to_rad(float(wp.get("yaw", 0.0)))
	var off: Vector2 = FILES[clampi(slot, 1, FILES.size()) - 1] * (TUNNEL_FILE if String(cfg.get("start", "")) == "spire_solo" else 1.0)
	return [ground(Vector3(float(wp["x"]), 0.0, float(wp["z"])) + Basis(Vector3.UP, yaw) * Vector3(off.x, 0, off.y)), yaw]


## The floor of the start's own level under a point.
func ground(p: Vector3) -> Vector3:
	p.y = float(Terrain.zone_data["waypoints"][String(cfg.get("start", "spire_rim"))]["y"])
	p.y = space.floor_at(p + Vector3.UP * 45.0)
	return p


func _process(dt: float) -> void:
	if not _stood and Game.player != null and is_instance_valid(Game.player):
		_stand()
	if _dropping():
		return
	_look -= dt
	if _look <= 0.0 and _stood:
		_look = LOOK
		_words()
		_surface()
	if _dead_at >= 0.0:
		_still()
	if _tour_s > 0.0:
		_tour()
	if s.m.mission_t >= _kill_at and s.ss != null and s.ss.authority():
		_kill_at = INF
		space.defences._damage(1000000)
	if not _over and superior_dead():
		_over = true
		_dead_at = s.m.mission_t
		LogBatch.out("OP TUNNELS %.1f the Superior is dead" % s.m.mission_t)
		if "_finished" in space:
			space._finished = true
		if String(cfg.get("win", "")) == "superior" and s.ss != null:
			s.ss.op_result = 1
			if s.ss.authority():
				s.ss._end(float(cfg.get("end_s", END_S)))


## The flight on the floor of the start's own level.
func _stand() -> void:
	var all: Array = Game.wing.duplicate()
	all.append(Game.player)
	for w in all:
		if w.slot < 1 or w.slot > FILES.size() or w.get("hostile") == true:
			continue
		var sp := spot(w.slot)
		var p: Vector3 = sp[0]
		if "yaw" in w:
			w.yaw = sp[1]
		if "yaw_target" in w:
			w.yaw_target = sp[1]
		w.pos = p
		w.vel = Vector3.ZERO
		if "prev_pos" in w:
			w.prev_pos = p
		if w is Node3D:
			w.position = p
			w.reset_physics_interpolation()
	_stood = true
	if s.orbital == null:
		_landed()
	LogBatch.out("OP TUNNELS slot %d at %s, %d machines" % [Net.my_slot, Game.player.pos, all.size()])


## The flight is on the ground and the mission runs.
func _landed() -> void:
	_down_t = s.m.mission_t
	if "_placed" in space:
		space._placed = true  # (the map's raids, marker and gates wait for this)
	for h in _held:
		if is_instance_valid(h[0]):
			h[0].process_mode = h[1]
	_held.clear()
	if cfg.get("far") is Array and String(cfg.get("start", "")) == "spire_rim" and DisplayServer.get_name() != "headless":
		_far = FarDrops.new()
		s.m.world_root.add_child(_far)
		_far.setup((cfg["far"] as Array).map(func(q): return (q as Dictionary).merged({"y": maxf(space.floor_at(Vector3(q["at"][0], 155.0, q["at"][1])), 0.0)})))


## THE ORBITAL DROP is on: the tunnels wait for it.
func _dropping() -> bool:
	if s.orbital == null:
		if _stood and _down_t < 0.0:
			_landed()
		return false
	if _held.is_empty() and _stood:
		for n in [TunnelSwarm.live, space.defences]:
			if n != null and is_instance_valid(n):
				_held.append([n, n.process_mode])
				n.process_mode = Node.PROCESS_MODE_DISABLED
	var dive = s.orbital.dive
	if not _sites and dive != null and is_instance_valid(dive) and not dive.drop.sites.is_empty():
		_sites = true  # (the plates come down on the terrain's height: here that is under the Hive)
		for i in dive.drop.sites.size():
			dive.drop.sites[i] = ground(dive.drop.sites[i])
	return true


## (tests) Down the points, the first gate opened on the way; the last one is the Superior's hall.
func _tour() -> void:
	const POINTS := ["", "spire_fork", "spire_basin", "spire_reach", "spire_turn", "spire_nursery", "spire_septum", "vox_core"]
	var i := mini(int((s.m.mission_t - _down_t) / _tour_s), POINTS.size() - 1)
	if i == _tour_i:
		return
	_tour_i = i
	var wp: Dictionary = Terrain.zone_data["waypoints"][POINTS[i]]
	if i == 2 and space._gates.size() > 0 and s.ss != null and s.ss.authority():
		space._gates[0]["hp"] = 0.0
	if i == 1 and "--marrow-gate" in OS.get_cmdline_user_args():
		wp = _by_gate(wp)
	for w in _machines():
		var at := Vector3(float(wp["x"]) + (int(w.slot) - 2) * 26.0, float(wp["y"]) + 12.0, float(wp["z"]))
		at.y = space.floor_at(at)
		w.pos = at
		w.vel = Vector3.ZERO
		if "prev_pos" in w:
			w.prev_pos = at
	LogBatch.out("OP TUNNELS %.1f tour: %s, %.0f m down, %d BETA" % [s.m.mission_t, POINTS[i], depth(), TunnelSwarm.live.alive_in() if TunnelSwarm.live != null else 0])


## (tests: --marrow-gate, the tour's first stop) A floor 80 to 160 m from the shut gate nearest that stop.
func _by_gate(wp: Dictionary) -> Dictionary:
	var from := Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
	var caps: Array = space._caps.duplicate()
	caps.sort_custom(func(a, b): return (a["p"] as Vector3).distance_squared_to(from) < (b["p"] as Vector3).distance_squared_to(from))
	for c in caps:
		for k in 48:
			var p: Vector3 = (c["p"] as Vector3) + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0) * (80.0 + 40.0 * floorf(k / 16.0))
			var y: float = space.floor_at(p)
			if absf(y - p.y) < 60.0:
				LogBatch.out("OP TUNNELS tour: %.0f m from the shut gate %d" % [p.distance_to(c["p"]), int(c["gate"])])
				return {"x": p.x, "y": y, "z": p.z}
	return wp


# --- the words ---------------------------------------------------------------------------------------------------------

func _machines() -> Array:
	return (Game.wing + [Game.player]).filter(func(w): return w != null and is_instance_valid(w) and w.get("alive") == true and w.get("hostile") != true)


func _holds(w: Dictionary) -> bool:
	if w.has("superior") and (_dead_at < 0.0 or s.m.mission_t - _dead_at < float(w["superior"])):
		return false
	if not w.has("superior") and _dead_at >= 0.0:
		return false
	if w.has("t") and s.m.mission_t - _down_t < float(w["t"]):
		return false
	if (w.has("depth") and depth() < float(w["depth"])) or (w.has("above") and depth() > float(w["above"])) or (w.has("gates") and gates_open() < int(w["gates"])):
		return false
	if w.has("near"):
		var wp: Dictionary = Terrain.zone_data["waypoints"][String(w["near"][0])]
		var at := Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
		if not _machines().any(func(x): return x.pos.distance_to(at) < float(w["near"][1])):
			return false
	if w.has("gate") and not _machines().any(func(x): return space.shut_gate_near(x.pos, float(w["gate"])) >= 0):
		return false
	if w.has("core") and not _machines().any(func(x): return space.defences.in_arena(x.pos)):
		return false
	return true


func _words() -> void:
	var host: bool = s.ss == null or s.ss.authority()
	for w in cfg.get("words", []):
		var id := String(w["id"])
		if _said.has(id) or (w.has("start") and String(w["start"]) != String(cfg.get("start", ""))) or not _holds(w.get("when", {})):
			continue
		_said[id] = true
		LogBatch.out("OP TUNNELS %.1f words %s (%.0f m down)" % [s.m.mission_t, id, depth()])
		if w.get("objective") is Array:
			s._cue([0.0, "objective"] + (w["objective"] as Array))
		if not host:
			continue
		for l in w.get("say", []):
			if String(l).begins_with("*"):
				_wing_say.append([String(l).substr(1), s.m.mission_t + WAIT_SAY + 8.0 * (w["say"] as Array).size(), s.m.mission_t + 1.0])
			else:
				s._say(String(l))
	if _wing_say.is_empty() or not host:
		return
	var nx: Array = _wing_say[0]
	if s.m.mission_t < float(nx[2]):
		return
	var who := Game.wing.filter(func(x): return HiveLines.can(x, nx[0]))
	if s.m.mission_t > float(nx[1]) or (not who.is_empty() and HiveLines.say(who.pick_random(), nx[0])):
		_wing_say.pop_front()  # (said, or too late for it)


# --- the surface, and the end --------------------------------------------------------------------------------------------

## Everyone under: nothing of the surface runs. Someone back up there: the raids are on again.
func _surface() -> void:
	var ms := _machines()
	var up: bool = ms.is_empty() or ms.any(func(w): return w.pos.y > float(Terrain.zone_data["waypoints"]["spire_rim"]["y"]) - UNDER)
	if _keep:
		return
	if up != surface_on:
		surface_on = up
		LogBatch.out("OP TUNNELS %.1f the surface %s" % [s.m.mission_t, "on" if up else "off"])
	if up:
		return
	if _far != null and is_instance_valid(_far):
		_far.queue_free()
	_far = null
	var sw = TunnelSwarm.live
	if sw == null or not sw.authority or sw.nav == null:
		return
	if "_raid_wait" in space:
		space._raid_wait = maxf(space._raid_wait, LOOK * 2.0)
		space._raid_size = 0
	for i in sw.nav.act:
		if sw.alive[i] != 0 and sw.nav.a_pos[i].y > -5.0 and not ms.any(func(w): return w.pos.distance_squared_to(sw.nav.a_pos[i]) < 62500.0):
			sw.alive[i] = 0  # (as TunnelSwarm._lose: gone, nobody's kill)
			sw._dead_t[i] = sw._t - TunnelSwarm.LIE_S - 1.0
			sw.nav.a_mode[i] = TunnelNav.M_DEAD
			sw.nav.a_cool[i] = 0.0


## The Superior is dead: no more come, and those in the tunnels drop where they are, over QUIET_S (nobody's kills).
func _still() -> void:
	var sw = TunnelSwarm.live
	if String(cfg.get("win", "")) != "superior" or sw == null or not sw.authority or sw.nav == null:
		return
	sw.director = null
	sw._waiting.clear()
	sw._pending.clear()
	if Game.swarm != null and Game.swarm.authority:
		for mech in sw._mechs:  # (those on the hulls let go too: they bit on through the end)
			Game.swarm.shake_off(int(mech.slot), 99)
	var k := clampf((s.m.mission_t - _dead_at) / QUIET_S, 0.0, 1.0)
	for i in sw.nav.act.duplicate():
		if sw.alive[i] == 0 or fposmod(float(i) * 0.618, 1.0) > k:
			continue
		sw.alive[i] = 0
		sw.nav.kill(i)
		sw.dead_bt[i] = float(Game.swarm._bt) if Game.swarm != null else 0.0
		sw._dead_t[i] = sw._t
		if Net.online():
			Net.send_tun_killed(i)
