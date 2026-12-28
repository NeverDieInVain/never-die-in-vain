class_name LoungeWalk
extends RefCounted
## Lounge pilots walking between rooms (2026-10-10, the Developer: "the generated AI teammates need
## to walk to the briefing, not teleport"). A walker is a ChibiSprite on a list of [area, point]
## legs: it walks each point in turn (round the furniture: route(), the romance walk-over's grid
## search), and on a leg in another area it goes through that area's door (each room is its own
## picture, so it is simply there, just inside the door). It is drawn only while the player is in
## its room (ChibiSprite.set_active), so nobody pops in or out in view: the hub NPC it stands up as
## is the same look at the same spot, and at the end it sits down where the next figure (a briefing
## seat, the hub NPC again) takes over.
##
## Used for (scripts/lounge.gd, scripts/lounge_roster.gd):
##   * primed: the picked pilots (generated, Zero wing) get up from the hub, out through the briefing
##     room door, in, and down the aisle to their seats (a newcomer picked: from their briefing seat);
##   * stood down / re-picked: the dropped ones walk back to their hub seats;
##   * after a sortie: the survivors walk back in up the hangar stairs to their seats.
## Multiplayer: every machine walks them itself from the same synced prime / WING / sortie state.

const SPEED := 125.0
const GRID := 16.0
## The lobby's doors walkers use (H3c, from the layout data: LobbyLayout):
static var HUB_LANE := LobbyLayout.door_lane("lounge", "briefing", 110.0)  # in the lobby, in front of the briefing room door (LoungeCast)
static var HUB_DOOR := LobbyLayout.door_in("lounge", "briefing")  # inside its doorway
static var BRIEF_IN: Array = LobbyLayout.pts("briefing", "brief_in", [Vector2(765, 925), Vector2(765, 860)])  # through the briefing room's door
static var STAIRS := LobbyLayout.door_lane("hangar", "lounge", 40.0)  # just inside the hangar's door from the lobby (pilots back from a sortie)
static var HALL_STAIRS := LobbyLayout.door_lane("lounge", "hangar", 40.0)  # just inside the lobby's HANGAR blast door

var L  # the lounge
var walkers: Array = []  # [{spr, legs, area, pos, id, kind, done}]


func _init(lounge) -> void:
	L = lounge


## A walkable route from a to b on an area's floor, round the furniture (the lounge's nav grid:
## LoungeNav, an A* over the floor, smoothed to the corners). a / b may be in a seat (off the floor):
## the route starts / ends at the nearest clear floor and steps into it.
static func route(lounge, area: String, a: Vector2, b: Vector2) -> Array:
	return lounge.nav.path(area, a, b)


## route() as walk legs ([area, point]); a door within the area (LoungeNav.JUMP) is a leg into the
## doorway "between" (another area for a moment) and out of the far one: walkers go through it like
## any door.
static func route_legs(lounge, area: String, a: Vector2, b: Vector2) -> Array:
	return _tag_path(area, route(lounge, area, a, b))


static func _tag_path(area: String, pts: Array) -> Array:
	var out := []
	var jump := false
	for p in pts:
		if p == LoungeNav.JUMP:
			jump = true
			continue
		if jump:
			out.append(["between", p])
			jump = false
		out.append([area, p])
	return out


## From a briefing room seat's aisle to the seat: down the gap beside the chair (x + 72), never
## through the chairs (LoungeCast._seat_pts).
func seat_pts(seat: int) -> Array:
	return brief_seat_pts(L.MAPS["briefing"]["seats"][seat][0])


## The way to a briefing seat from the lane behind the rows. The hub: up the gap beside the chair (x + 72). A layout
## with "brief_aisle" / "brief_gap" (the base: desk rows with no gaps): the front row along the gap between the rows
## from the aisle at the side, the back row straight up from the lane.
static func brief_seat_pts(s: Vector2) -> Array:
	var aisle := LobbyLayout.pt("briefing", "brief_aisle", Vector2.INF)
	if aisle != Vector2.INF:
		var gap := LobbyLayout.pt("briefing", "brief_gap", aisle)
		if s.y < gap.y:
			return [aisle, Vector2(aisle.x, gap.y), Vector2(s.x, gap.y), s]
		return [Vector2(s.x, aisle.y), s]
	if s.y < 600.0:  # the front row: up the aisle beside the back-row chair
		return [Vector2(s.x + 72, 780), Vector2(s.x + 72, 620), s]
	return [Vector2(s.x + 72, 780), s]


## Out of the rows to the lane behind them, from `at` in the briefing room (none if already behind them).
static func brief_out(at: Vector2) -> Array:
	var aisle := LobbyLayout.pt("briefing", "brief_aisle", Vector2.INF)
	if aisle != Vector2.INF:
		return [Vector2(at.x, LobbyLayout.pt("briefing", "brief_gap", aisle).y), Vector2(aisle.x, LobbyLayout.pt("briefing", "brief_gap", aisle).y), aisle] if at.y < aisle.y else []
	return [Vector2(_lane_x(at.x), at.y), Vector2(_lane_x(at.x), 780)] if at.y < 800.0 else []


func _tag(area: String, pts: Array) -> Array:
	return pts.map(func(p): return [area, p])


## Legs from (area, at) to briefing seat `seat`.
func to_seat(area: String, at: Vector2, seat: int) -> Array:
	var legs := []
	if area == "lounge":
		legs += route_legs(L, "lounge", at, HUB_LANE)
		legs.append(["lounge", HUB_DOOR])
		legs += _tag("briefing", BRIEF_IN)
	elif area == "briefing":
		legs += _tag("briefing", brief_out(at))
	else:
		legs += _tag("briefing", BRIEF_IN)
	return legs + _tag("briefing", seat_pts(seat))


## Legs from (area, at) to a hub seat's spot.
func to_hub(area: String, at: Vector2, to: Vector2) -> Array:
	var legs := []
	var from := at
	if area == "briefing":
		legs += _tag("briefing", [Vector2(_lane_x(at.x), at.y), Vector2(_lane_x(at.x), 860.0)] if at.y < 800.0 else [Vector2(765, 860)])
		legs += _tag("briefing", [BRIEF_IN[1], BRIEF_IN[0]])
		legs += _tag("lounge", [HUB_DOOR, HUB_LANE])
		from = HUB_LANE
	elif area != "lounge":
		legs.append(["lounge", HALL_STAIRS])
		from = HALL_STAIRS
	return legs + route_legs(L, "lounge", from, to)


## The gap between the chairs nearest x (LoungeCast._lane_x).
static func _lane_x(x: float) -> float:
	var best := 612.0
	for lx in [612.0, 757.0, 922.0, 1067.0]:
		if absf(lx - x) < absf(best - x):
			best = lx
	return best


## Start (or redirect) `spr` walking the legs from (area, at); done() when it gets there.
## seat: [area, index] the walk ends in (held for them on the way: LoungeSeats), or [] for none.
func walk(spr: ChibiSprite, area: String, at: Vector2, legs: Array, id: String, kind: String, done: Callable, delay := 0.0, seat := []) -> Dictionary:
	stop(spr)
	var w := {"spr": spr, "legs": legs, "area": area, "pos": at, "id": id, "kind": kind, "done": done, "n": legs.size(), "wait": delay, "seat": seat}
	if delay <= 0.0:
		spr.chibi.sitting = false
	spr.chibi.using = false
	spr.position = at
	spr.set_meta("area", area)
	walkers.append(w)
	print("WALK %s %s from %s %s: %d legs -> %s" % [kind, id, area, at, legs.size(), str(legs[legs.size() - 1]) if not legs.is_empty() else "-"])
	return w


func stop(spr: Node) -> Dictionary:
	for w in walkers:
		if w["spr"] == spr:
			walkers.erase(w)
			return w
	return {}


func walking(id: String, kind := "") -> Dictionary:
	for w in walkers:
		if w["id"] == id and (kind == "" or w["kind"] == kind):
			return w
	return {}


## Everyone of a kind straight to the end of their walk (the briefing's starting: they must be seated).
func finish_all(kind: String) -> void:
	for w in walkers.duplicate():
		if w["kind"] == kind:
			var last: Array = w["legs"][w["legs"].size() - 1] if not w["legs"].is_empty() else [w["area"], w["pos"]]
			w["area"] = last[0]
			w["pos"] = last[1]
			w["legs"] = []
			_arrive(w)


func update(dt: float) -> void:
	for w in walkers.duplicate():
		var spr: ChibiSprite = w["spr"]
		if not is_instance_valid(spr):
			walkers.erase(w)
			continue
		if float(w["wait"]) > 0.0:  # (still in their chair: they get up one after another)
			w["wait"] = float(w["wait"]) - dt
			spr.set_active(w["area"] == L.area and L.in_view(w["pos"]))
			if float(w["wait"]) > 0.0:
				continue
			spr.chibi.sitting = false
		var step := SPEED * dt
		var legs: Array = w["legs"]
		while step > 0.0 and not legs.is_empty():
			var leg: Array = legs[0]
			if leg[0] != w["area"]:  # through the door
				w["area"] = leg[0]
				w["pos"] = leg[1]
				legs.pop_front()
				continue
			var to: Vector2 = leg[1]
			var d: float = (w["pos"] as Vector2).distance_to(to)
			if d <= step:
				w["pos"] = to
				legs.pop_front()
				step -= d
			else:
				# (round anyone in the way, or a moment's wait: LoungeNav.steer; never stuck for good)
				var np: Vector2 = L.nav.steer(spr, w["area"], w["pos"], to, step, dt)
				if np.distance_to(w["pos"]) > 0.01:
					spr.face(np - w["pos"])
				w["pos"] = np
				step = 0.0
		spr.position = w["pos"]
		spr.set_meta("area", w["area"])
		spr.chibi.move = 0.5
		spr.set_active(w["area"] == L.area and L.in_view(w["pos"]))
		if legs.is_empty():
			_arrive(w)


func _arrive(w: Dictionary) -> void:
	walkers.erase(w)
	var spr: ChibiSprite = w["spr"]
	spr.position = w["pos"]
	spr.set_meta("area", w["area"])
	spr.chibi.move = 0.0
	print("WALK %s %s arrived: %s %s" % [w["kind"], w["id"], w["area"], w["pos"]])
	(w["done"] as Callable).call()


# --- test: -- --lounge-test-mates=<dir> (test saves): LASERJAGD primed from the hub, the picked
# pilots walk to their briefing seats; one re-picked (the dropped one walks back, the new one over);
# stood down (all walk back to the hub); then two survivors walk in up the hangar stairs. Every
# 0.5 s: each roster pilot is ONE figure (no hub figure left behind, no double, no pop). ---

static func test_steps(L) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var put := func(a: String, p: Vector2): L._go_area(a, p); L.pos = p; L.me.position = p
	var bad := []
	var ids_of := func() -> Array: return L.mates.keys().map(func(sl): return String(L.mates[sl].get_meta("member", "")))
	# One figure per pilot: hub figure + newcomer figure + mate + walker, for every roster pilot.
	var census := func(tag: String):
		var n := {}
		for x in L.roster_npcs.npcs + L.roster_npcs.brief:
			if is_instance_valid(x["spr"]):
				n[String(x["member"]["id"])] = int(n.get(String(x["member"]["id"]), 0)) + 1
		for sl in L.mates:
			var id := String(L.mates[sl].get_meta("member", ""))
			n[id] = int(n.get(id, 0)) + 1
		for w in L.walk.walkers:
			if not L.mates.values().has(w["spr"]):
				n[String(w["id"])] = int(n.get(String(w["id"]), 0)) + 1
		for id in n:
			if int(n[id]) != 1:
				bad.append("%s: %s x%d" % [tag, id, n[id]])
	var sample := func(tag: String, secs: float):
		for k in int(secs / 0.5):
			at.call(0.5, func(): census.call(tag))
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		L._pick_mission("hunt_laser")
		put.call("lounge", Vector2(1200, 400) if LobbyLayout.is_base() else Vector2(1000, 450)))
	at.call(1.6, func():
		print("MATES TEST hub: ", L.roster_npcs.roll())
		L._shot("mates_hub"))
	at.call(0.2, func():
		L._host_prime(true)
		print("MATES TEST primed: picked %s" % str(ids_of.call()))
		for w in L.walk.walkers:
			print("MATES TEST walk %s (%s): %s" % [w["id"], w["kind"], str(w["legs"])]))
	at.call(1.5, func(): L._shot("mates_leaving_hub"))
	sample.call("to briefing", 6.0)
	at.call(0.1, func(): put.call("briefing", BRIEF_IN[1] if LobbyLayout.is_base() else Vector2(690, 820)))
	at.call(1.0, func(): L._shot("mates_coming_in"))
	sample.call("to briefing", 14.0)
	at.call(0.5, func():
		var ok: bool = L.walk.walkers.is_empty() and not L.mates.is_empty()
		for sl in L.mates:
			var spr: ChibiSprite = L.mates[sl]
			var seat := int(spr.get_meta("seat"))
			var good: bool = spr.chibi.sitting and spr.position == L.MAPS["briefing"]["seats"][seat][0] and spr.visible
			print("MATES TEST seated slot %d %s: seat %d %s" % [sl, spr.get_meta("member"), seat, good])
			ok = ok and good
		L.set_meta("seated_ok", ok)
		L._shot("mates_seated"))
	# Re-pick slot 1 with someone from the hub.
	at.call(0.3, func():
		var picked: Array = ids_of.call()
		for x in L.roster_npcs.npcs:
			var id := String(x["member"]["id"])
			if not picked.has(id) and not x["member"].has("zero"):
				print("MATES TEST re-pick slot 1 -> %s" % id)
				L._wing_pick(1, id)
				break
		print("MATES TEST after re-pick: %s, walking %s" % [str(ids_of.call()), str(L.walk.walkers.map(func(w): return "%s:%s" % [w["id"], w["kind"]]))]))
	sample.call("re-pick", 18.0)
	at.call(0.3, func():
		print("MATES TEST re-pick settled: walking %d, mates %s" % [L.walk.walkers.size(), str(ids_of.call())])
		L.set_meta("repick_ok", L.walk.walkers.is_empty()))
	at.call(0.2, func():
		L._host_prime(false)
		print("MATES TEST stood down: walking home %s" % str(L.walk.walkers.map(func(w): return w["id"]))))
	at.call(1.5, func(): L._shot("mates_walking_out"))
	sample.call("home", 5.0)
	at.call(0.1, func(): put.call("lounge", Vector2(1200, 400) if LobbyLayout.is_base() else Vector2(1000, 450)))
	sample.call("home", 45.0 if LobbyLayout.is_base() else 16.0)  # (the base's rooms are two to three times the hub's)
	at.call(0.3, func():
		var ok: bool = L.walk.walkers.is_empty() and L.mates.is_empty()
		print("MATES TEST home: walking %d, hub %s" % [L.walk.walkers.size(), L.roster_npcs.roll()])
		L.set_meta("home_ok", ok)
		L._shot("mates_home"))
	# Back from a sortie: two survivors up the hangar stairs behind you.
	at.call(0.3, func():
		var two: Array = L.roster_npcs.npcs.filter(func(x): return not x["member"].has("zero")).slice(0, 2)
		PilotGen._slots.clear()
		PilotGen._zero.clear()
		for k in two.size():
			PilotGen._slots[k + 1] = two[k]["member"]
		for k in two.size():
			L.roster_npcs.take(String(PilotGen._slots[k + 1]["id"]))  # (they were out on the sortie)
		put.call("lounge", Vector2(767, 1010))
		L._survivors_walk_in()
		L.roster_npcs.refresh())
	at.call(2.5, func(): L._shot("survivors_stairs"))
	sample.call("survivors", 14.0)
	at.call(0.3, func():
		var ok: bool = L.walk.walkers.is_empty() and L.get_meta("seated_ok", false) and L.get_meta("repick_ok", false) and L.get_meta("home_ok", false) and bad.is_empty()
		for b in bad.slice(0, 12):
			print("MATES TEST figure count: ", b)
		print("MATES TEST survivors home: walking %d, hub %s" % [L.walk.walkers.size(), L.roster_npcs.roll()])
		print("MATES TEST: %s (seated %s, re-pick %s, home %s, one figure each %s)" % ["PASS" if ok else "FAIL", L.get_meta("seated_ok", false),
			L.get_meta("repick_ok", false), L.get_meta("home_ok", false), bad.is_empty()])
		L.get_tree().quit(0 if ok else 1))
	return s
