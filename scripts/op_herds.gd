class_name OpHerds
extends Node
## A GAME OPERATION's HERD ORDERS (list item 8, the Developer 2026-12-21: the old builder's herd routes in the MISSION BUILDER):
## a herd the player placed (scripts/custom_missions/placements.gd) with "orders":
##   "wait"    (or none): asleep till a pilot comes near, then it attacks, as every placed herd did before.
##   "hold":    awake from the start, standing at its point; what comes within reach breaks off and hunts, as any herd's do.
##   "advance": awake, and from the start of the fight its mass walks its "route" ([[x, z], ...]) point by point at MARCH m/s,
##              then holds at the last point. A reserve herd ("reserve": true) starts when its event brings it on, from where
##              the director put it down, and walks the route instead of the director's own way in.
## The mass walks as every story herd does: Story._advancing (StoryGroups._advance_groups steps it, near or far), one point at a
## time; its BETA break off on their own at whoever comes in reach. The mission's "op_herds" list (placements.gd apply) is the
## same on every machine; only the host moves anything, and the guests see the masses move through the formations' own sync
## (swarm_net's blob positions), as they see every herd's.
##
## PER-HERD RAMPS (the old builder's "ramp" / "repeat_s"), counted from when the herd is ON (woken, the fight's start for one
## that holds or advances, its event for a reserve):
##   "ramp" {add, every, max}: every `every` s up to `add` more BETA join it while it has fewer than `max` alive. They are its
##              own reserve: a second formation of max - count (placements.gd, a nest of its own), stowed far out at the start
##              on every machine (Swarm.story_stow: dead, quietly). A growth puts that formation down at the herd's mass, or
##              clear of every human's sight behind it (Swarm.clear_spot), brings `add` back there (Swarm.story_revive: a body
##              lying in someone's sight stays a body, a hunter in sight stays at its fight) and walks it on with the herd. Its
##              own dead come back the same way; the herd's own only while its mass is out of everyone's sight.
##   "repeat_s": every so often a fresh copy at its point: the mass back at its point (clear of every human), its dead whole
##              there, its route from the start. It waits while the herd's still a herd in a pilot's sight (a spent one's last
##              few in sight break off on the pilots first, as the director frees a spent wave).
## THE CAP: a herd is never more than HERD_COUNT (2000); nothing grows or comes again while the map has AWAKE_MAX awake BETA
## (the game's own sorties keep theirs under ~1950); revives go GROW_REVIVE a tick (a big one at once is a hitch). The swarm's
## own live cap (Swarm.MAX_ACTIVE) still decides how many of them think at once. Guests: the revived come back on the host's
## word ("brv", Swarm._revive_send), the masses' places by the formation sync.
## Cost: nothing per BETA; one look at each herd every TICK s (a native head count each).
## TEST: OPHERDS log lines (each herd's start, each point it sets off for and reaches, each growth and copy); --ophlog: every
## machine, each herd's mass every 10 s (a guest's should follow the host's). --oph-kill=N@T: at mission time T the host kills N of
## each herd's own (a forced loss, to see a growth or a copy make it up).

const TICK := 0.5
const MARCH := 10.0  # m/s (x the swarm's speed_k): the pace OPERATIONS.md gives the waves' walk in
const GROW_REVIVE := 40  # BETA brought back a tick at most
const AWAKE_MAX := 2000
const SEEN_R := 1600.0  # m from a human: in sight (WaveDirector.RECYCLE_R)
const SPENT_K := 0.12  # a herd with under this share of it still in its mass is spent (WaveDirector.SPENT_K)
const FOLLOW_K := 1.25  # the growth's mass walks this much faster than the herd's, to keep up with it

static var live: OpHerds = null

var s  # Story
## [{id, group, nest, orders, route: [Vector3], reserve, on, leg, launch_t, home: Vector3, count, ramp: {add, every, max} or {},
##   extra_nest (-1 none), repeat_s (0 none), grow_due, grow_left, rep_due, refill}]
var herds: Array = []
var _t := 0.0
var _fight := false  # the fight's started (the story's past its start_ beats)
var _log_t := 0.0
var _plog := "--ophlog" in OS.get_cmdline_user_args()
var _full_said := false
var _kill_n := 0
var _kill_at := -1.0


static func wanted(mission: Dictionary) -> bool:
	return mission.get("op_herds") is Array and not (mission["op_herds"] as Array).is_empty()


func setup(story, mission: Dictionary) -> void:
	s = story
	name = "OpHerds"
	live = self
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--oph-kill="):
			_kill_n = int(a.substr(11).get_slice("@", 0))
			_kill_at = float(a.substr(11).get_slice("@", 1))
	var stowed := 0
	for e in mission["op_herds"]:
		if not e is Dictionary:
			continue
		var g := String(e.get("group", ""))
		if not s.groups.has(g):
			continue
		var route: Array[Vector3] = []
		for q in e.get("route", []):
			if q is Array and q.size() == 2:
				route.append(Vector3(float(q[0]), 0.0, float(q[1])))
		var at: Array = e.get("at", [0.0, 0.0])
		var h := {"id": String(e.get("id", g)), "group": g, "nest": int(s.groups[g]), "orders": String(e.get("orders", "wait")),
			"route": route, "reserve": bool(e.get("reserve", false)), "on": false, "leg": 0, "launch_t": -1.0,
			"home": Vector3(float(at[0]), 0.0, float(at[1])), "count": int(e.get("count", 0)),
			"ramp": e.get("ramp", {}) if e.get("ramp") is Dictionary else {}, "extra_nest": int(e.get("extra_nest", -1)),
			"repeat_s": float(e.get("repeat_s", 0.0)), "grow_due": INF, "grow_left": 0, "rep_due": INF, "refill": false}
		if int(h["extra_nest"]) >= 0:
			for b in s.swarm.nest_blobs(int(h["extra_nest"])):
				stowed += s.swarm.story_stow(b)  # (every machine the same: its growth to come, dead and out of sight)
		herds.append(h)
	LogBatch.out("OPHERDS %d herd%s with orders: %s%s" % [herds.size(), "" if herds.size() == 1 else "s",
		", ".join(PackedStringArray(herds.map(func(h): return "%s %s%s%s%s" % [h["group"], h["orders"],
			(" (%d points)" % (h["route"] as Array).size()) if not (h["route"] as Array).is_empty() else "",
			(", grows +%d every %.0f s to %d" % [int(h["ramp"]["add"]), float(h["ramp"]["every"]), int(h["ramp"]["max"])]) if not (h["ramp"] as Dictionary).is_empty() else "",
			(", again every %.0f s" % float(h["repeat_s"])) if float(h["repeat_s"]) > 0.0 else ""]))),
		("; %d stowed for their growth" % stowed) if stowed > 0 else ""])


func _exit_tree() -> void:
	if live == self:
		live = null


func _process(dt: float) -> void:
	_t += dt
	if _t < TICK or s == null or s.swarm == null:
		return
	var step := _t
	_t = 0.0
	if _plog:
		_log_t += step
		if _log_t >= 10.0:
			_log_t = 0.0
			for h in herds:
				var mb := _main(h)
				if not mb.is_empty():
					var ex := _extra(h)
					LogBatch.out("OPHERDS %.1f %s mass at (%.0f, %.0f), %s, %d alive%s (%s)" % [s.m.mission_t, h["group"], (mb["pos"] as Vector3).x, (mb["pos"] as Vector3).z,
						"asleep" if bool(mb.get("asleep", false)) else "awake", Scan.alive_n(s.swarm, mb),
						(" + %d grown, at (%.0f, %.0f)" % [Scan.alive_n(s.swarm, ex), (ex["pos"] as Vector3).x, (ex["pos"] as Vector3).z]) if not ex.is_empty() else "",
						"host" if Net.is_host() else "guest"])
	if not Net.is_host():
		return
	if not _fight:
		_fight = not String(s.beat.get("id", "start_")).begins_with("start_")
	if _kill_at >= 0.0 and s.m.mission_t >= _kill_at:
		_kill_at = -1.0
		for h in herds:
			var k := 0
			for c in _main(h).get("creatures", []):
				if k >= _kill_n:
					break
				if Swarm.balive(c) and Swarm.bkind(c) != "laser":
					s.swarm._die(c)
					k += 1
			LogBatch.out("OPHERDS %.1f TEST %s: %d of its own killed (--oph-kill)" % [s.m.mission_t, h["group"], k])
	for h in herds:
		_tick(h)


func _tick(h: Dictionary) -> void:
	var main := _main(h)
	if main.is_empty():
		return
	var bi: int = s.swarm.blobs.find(main)
	var now: float = s.m.mission_t
	var out := true  # (a reserve: out on the field now, not back in the director's pool)
	if h["reserve"]:
		# (a reserve: on when the director launches it, and again each time an event brings it on afresh)
		var e := _pool_entry(h)
		out = not e.is_empty() and e["state"] == "out"
		if out and float(e["t"]) != float(h["launch_t"]):
			h["launch_t"] = float(e["t"])
			if h["orders"] != "wait":
				e.erase("roll")  # (its own orders now: the director's regather / roll-on never send it on to the line instead)
				s._advancing.erase(bi)  # (where the director sent it: the route's first point instead, or it holds where it formed up)
			h["leg"] = 0
			_on(h, now, "released at (%.0f, %.0f)" % [(main["pos"] as Vector3).x, (main["pos"] as Vector3).z])
	elif not h["on"]:
		if (h["orders"] == "wait" and bool(main.get("asleep", false))) or (h["orders"] != "wait" and not _fight):
			return
		_on(h, now, "woken" if h["orders"] == "wait" else "the fight's started")
	if not h["on"]:
		return
	if h["refill"]:
		# (a fresh copy: its dead back at its point, a few a tick)
		if s.swarm.story_revive(main, Vector3.ZERO, 0.0, SEEN_R, GROW_REVIVE) < GROW_REVIVE:
			h["refill"] = false
			LogBatch.out("OPHERDS %.1f %s whole again at its point: %d alive" % [now, h["group"], Scan.alive_n(s.swarm, main)])
	if main.has("drop"):
		return  # (in the air: BetaDrop)
	if not (h["ramp"] as Dictionary).is_empty():
		_ramp(h, main, now)
	if float(h["repeat_s"]) > 0.0 and now >= float(h["rep_due"]) and not h["refill"]:
		if _repeat(h, main, bi):
			h["rep_due"] = now + float(h["repeat_s"])
	if out and h["orders"] == "advance":
		_route(h, main, bi, now)


func _on(h: Dictionary, now: float, why: String) -> void:
	if not h["on"]:
		h["grow_due"] = now + float((h["ramp"] as Dictionary).get("every", 0.0))
	h["rep_due"] = now + float(h["repeat_s"])
	h["on"] = true
	LogBatch.out("OPHERDS %.1f %s on (%s): %s" % [now, h["group"], why, h["orders"]])


func _route(h: Dictionary, main: Dictionary, bi: int, now: float) -> void:
	var route: Array = h["route"]
	if s._advancing.has(bi) or int(h["leg"]) > route.size():
		return
	if int(h["leg"]) > 0:
		LogBatch.out("OPHERDS %.1f %s reached point %d (%.0f, %.0f)%s" % [now, h["group"], int(h["leg"]), (main["pos"] as Vector3).x, (main["pos"] as Vector3).z,
			": the last, it holds there" if int(h["leg"]) == route.size() else ""])
	if int(h["leg"]) == route.size():
		h["leg"] = route.size() + 1
		return
	var to: Vector3 = route[int(h["leg"])]
	s._advancing[bi] = [to, MARCH * s.swarm.speed_k, false, 0.0]
	h["leg"] = int(h["leg"]) + 1
	LogBatch.out("OPHERDS %.1f %s on to point %d of %d (%.0f, %.0f), %.0f m off" % [now, h["group"], int(h["leg"]), route.size(), to.x, to.z,
		FlightNav.flat(main["pos"], to)])


## THE RAMP: due every `every` s; a growth brought back over a few ticks; the grown walk with the herd.
func _ramp(h: Dictionary, main: Dictionary, now: float) -> void:
	var rp: Dictionary = h["ramp"]
	var ex := _extra(h)
	if ex.is_empty():
		return
	var xbi: int = s.swarm.blobs.find(ex)
	if int(h["grow_left"]) <= 0 and now >= float(h["grow_due"]):
		var alive: int = Scan.alive_n(s.swarm, main) + Scan.alive_n(s.swarm, ex)
		var room: int = int(rp["max"]) - alive
		if room <= 0:
			h["grow_due"] = now + float(rp["every"])  # (full: it looks again next time)
		elif Scan.awake_count(s.swarm) >= AWAKE_MAX:
			h["grow_due"] = now + float(rp["every"])
			if not _full_said:
				_full_said = true
				LogBatch.out("OPHERDS %.1f %s held: %d BETA awake on the map (%d at most), no herd grows or comes again till fewer" % [now, h["group"], Scan.awake_count(s.swarm), AWAKE_MAX])
		elif Scan.mass_n(s.swarm, ex) > 0 and s.swarm.near_human(ex["pos"], SEEN_R):
			pass  # (its last growth still in its mass in someone's sight: it can't be put down anew; next tick)
		else:
			var mp: Vector3 = main["pos"]
			var at: Vector3 = s.swarm.clear_spot(ex, mp, _away(mp))  # (at the mass when nobody's near it, else out of sight behind it)
			s.swarm.move_formation(ex, at)
			s.swarm.wake_nest(int(h["extra_nest"]))
			h["grow_left"] = mini(int(rp["add"]), room)
			h["grow_due"] = now + float(rp["every"])
			LogBatch.out("OPHERDS %.1f %s grows: +%d at (%.0f, %.0f), %.0f m from its mass (%d alive, up to %d)" % [now, h["group"], int(h["grow_left"]), at.x, at.z,
				FlightNav.flat(at, mp), alive, int(rp["max"])])
	if int(h["grow_left"]) > 0:
		var k := mini(int(h["grow_left"]), GROW_REVIVE)
		var got: int = s.swarm.story_revive(ex, Vector3.ZERO, 0.0, SEEN_R, k)
		if got < k and not s.swarm.near_human(main["pos"], SEEN_R):
			got += s.swarm.story_revive(main, Vector3.ZERO, 0.0, SEEN_R, k - got)  # (none of its own left to come: the herd's dead, out of sight)
		h["grow_left"] = int(h["grow_left"]) - k if got >= k else 0
	# (the grown walk on with the herd: to where its mass is going, or to it)
	if Scan.mass_n(s.swarm, ex) > 0:
		var adv = s._advancing.get(s.swarm.blobs.find(main))
		var to: Vector3 = adv[0] if adv is Array else main["pos"]
		if FlightNav.flat(ex["pos"], to) > 80.0:
			s._advancing[xbi] = [Vector3(to.x, 0.0, to.z), MARCH * s.swarm.speed_k * FOLLOW_K, false, 0.0]


## A FRESH COPY: true once it's done (or can't ever be), false to try again next tick.
func _repeat(h: Dictionary, main: Dictionary, bi: int) -> bool:
	var now: float = s.m.mission_t
	if Scan.awake_count(s.swarm) >= AWAKE_MAX:
		return true  # (the map's full: this one's skipped)
	var up := BetaDrop.height_of(String(h["group"]))
	if up > 0.0 and (main.has("drop") or BetaDrop.live.hunting(main)):
		return false  # (a herd that falls: the copy takes all of it back up, so not while some are at a pilot)
	var mass: int = Scan.mass_n(s.swarm, main)
	var seen: bool = s.swarm.near_human(main["pos"], SEEN_R)
	if seen and float(mass) > float(h["count"]) * SPENT_K:
		return false  # (still a herd, in someone's sight: it comes again once it's spent or out of sight)
	if seen:
		s.swarm.story_charge(main)  # (its last few in the mass break off where they stand: they don't vanish in front of anyone)
		if up > 0.0:
			return false
	if h["reserve"] and h["orders"] == "wait":
		# (a reserve that attacks as the waves do: the director launches it again from its point, its own way: WaveDirector.release)
		var e := _pool_entry(h)
		if e.is_empty():
			return true
		var st0 = e["state"]
		e["state"] = "free"
		if s.ss.director.release(String(h["group"])):
			LogBatch.out("OPHERDS %.1f %s comes again: the director's launched it from its point" % [now, h["group"]])
			return true
		e["state"] = st0
		return false
	var home: Vector3 = h["home"]
	var at: Vector3 = s.swarm.clear_spot(main, home, _away(home)) if up <= 0.0 else home
	if up <= 0.0:
		s.swarm.move_formation(main, at)
		s.swarm.wake_nest(int(h["nest"]))
	s._advancing.erase(bi)
	h["leg"] = 0
	h["refill"] = true
	if up > 0.0 and not BetaDrop.live.drop(bi, home, up):
		# (nobody left in it: a few back in its mass first, the rest while it falls)
		s.swarm.story_revive(main, Vector3.ZERO, 0.0, SEEN_R, GROW_REVIVE)
		BetaDrop.live.drop(bi, home, up)
	if h["reserve"]:
		var e := _pool_entry(h)
		if not e.is_empty():
			e["state"] = "out"  # (on the field again, as if released: the director's spent-wave bookkeeping)
			e["t"] = now
			e.erase("roll")
			h["launch_t"] = now
	LogBatch.out("OPHERDS %.1f %s comes again at (%.0f, %.0f)%s: %d still in its mass" % [now, h["group"], at.x, at.z,
		(" (%.0f m out from its point: a pilot was near)" % FlightNav.flat(at, home)) if FlightNav.flat(at, home) > 5.0 else "", mass])
	return true


## Away from the nearest human, flat (none: no way).
func _away(p: Vector3) -> Vector3:
	var best := INF
	var out := Vector3.ZERO
	for q in s.swarm.humans:
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < best:
			best = d
			out = Vector3(p.x - q.x, 0.0, p.z - q.z)
	return out


## The herd's formation (its nest's first: the one the director launches).
func _main(h: Dictionary) -> Dictionary:
	var bl: Array = s.swarm.nest_blobs(int(h["nest"]))
	return bl[0] if not bl.is_empty() else {}


## Its ramp's formation, {} none.
func _extra(h: Dictionary) -> Dictionary:
	if int(h["extra_nest"]) < 0:
		return {}
	var bl: Array = s.swarm.nest_blobs(int(h["extra_nest"]))
	return bl[0] if not bl.is_empty() else {}


func _pool_entry(h: Dictionary) -> Dictionary:
	if s.ss == null or s.ss.director == null:
		return {}
	for e in s.ss.director.pool:
		if String(e["group"]) == String(h["group"]):
			return e
	return {}
