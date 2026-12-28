extends RefCounted
## SCALE TO PLAYERS and MINIMUM PLAYERS (the Developer 2026-12-24, "build it, with minimum players"): a custom mission that fits itself to
## how many are flying it. Two things of the file's "changes", each optional and each on its own:
##   "scale_players": n   how many players it's built for (1 to 8). With fewer the herds and waves shrink, with more they grow.
##   "min_players": n     on a placed unit (its "place" entry) or a wave set of the maker's: it's only there with n players or more (2 to 8)
##
## WHO COUNTS: the players who launched. Never AI wingmen, nor anyone who picked WATCH (the AI flies their TSF: watch_along.gd). Fixed at
## the launch: nothing changes when someone joins or drops mid-fight.
## WHICH MACHINE: the host counts, once (Net.begin), and its word goes out with the launch (Net._begin). Every machine puts it in the
## sortie's roll as the variant's "players" (stamp) before the mission is compiled, and a late joiner is sent that roll (join_run.gd). So
## all of them compile the same mission. No "players" in the roll (the board, the briefing room, the builder): the mission as it's written.
##
## THE FACTOR: the square root of players / built for, so gentler than one for one: an AI wingman still flies in each empty place of the
## flight, and fewer players should have a hard time of it, not an easy one. Built for 4: 1 player x0.5, 2 x0.71, 3 x0.87, 5 x1.12, 6 x1.22,
## 7 x1.32, 8 x1.41. Never above x2, the most WAVE SIZE goes to.
## WHAT IT CHANGES (fit, fit_stock): how many BETA are in the maker's herds, generators and wave sets and in the mission's own herds and
## waves, how many of them come at once, and the events' "kills". A herd or a wave never shrinks under FLOOR, and one that's smaller to
## begin with stays as it is: with those it's how many come at once that shrinks. The ceilings are the builder's own (HERD_COUNT, OpDirector.RANGE ...).
## WHAT IT DOESN'T: Laser-, Heavy Laser- and Fort-class, big BETA, enemy TSFs (one more or less of those is a different fight: MINIMUM
## PLAYERS is for them), the player's side, times, places, and the kill goals the mission's own story speaks of in its briefing.

const Place := preload("res://scripts/custom_missions/placements.gd")
const OpDirector := preload("res://scripts/custom_missions/op_director.gd")
const Objectives := preload("res://scripts/custom_missions/objectives.gd")

const PLAYERS := [1, 8]  # (Net.MAX_PILOTS)
const MIN_PLAYERS := [2, 8]
const FLOOR := 300  # (no pack under ~300: the Developer's rule for the BETA's scale)
const MOST := 2.0
const AWAKE_MOST := 2000  # (the mission's own waves grown: BETA awake on the map at once, Swarm.CAP_MOST)

static var launched := 0  # how many the last launch on this machine counted (0: none yet)


static func _int_in(v, r: Array) -> bool:
	return (v is int or v is float) and float(v) == floorf(float(v)) and float(v) >= r[0] and float(v) <= r[1]


## The two fields' values, for variant.gd, placements.gd and op_director.gd: "" or what's wrong.
static func check_scale(v) -> String:
	return "" if _int_in(v, PLAYERS) else "\"scale_players\" must be %d to %d, the players it's built for (left out: it doesn't scale)" % PLAYERS


static func check_min(v) -> String:
	return "" if _int_in(v, MIN_PLAYERS) else "\"min_players\" must be %d to %d (left out: always there)" % MIN_PLAYERS


static func built_for(ch: Dictionary) -> int:
	return int(ch["scale_players"]) if _int_in(ch.get("scale_players"), PLAYERS) else 0


static func min_of(it) -> int:
	return int(it["min_players"]) if it is Dictionary and _int_in(it.get("min_players"), MIN_PLAYERS) else 0


## Does the number of players change this mission at all?
static func used(ch: Dictionary) -> bool:
	return built_for(ch) > 0 or not minimums(ch).is_empty()


## What has a minimum: a unit's id, or "set:" and a wave set's -> how many players.
static func minimums(ch: Dictionary) -> Dictionary:
	var out := {}
	var pl = ch.get("place")
	if pl is Dictionary and pl.get("add") is Dictionary:
		for id in pl["add"]:
			if min_of(Place._whole(pl, id)) > 0:
				out[String(id)] = min_of(Place._whole(pl, id))
	var ss := OpDirector.sets_of(ch.get("director"))
	for k in ss:
		if min_of(ss[k]) > 0:
			out["set:" + String(k)] = min_of(ss[k])
	return out


static func factor(ch: Dictionary, n: int) -> float:
	var b := built_for(ch)
	return minf(snappedf(sqrt(float(maxi(n, 1)) / float(b)), 0.01), MOST) if b > 0 else 1.0


## The mission's own waves: WAVE SIZE and this together never go past MOST.
static func wave_factor(ch: Dictionary, n: int) -> float:
	var k := factor(ch, n)
	return maxf(1.0, minf(k, MOST / maxf(float(ch.get("wave_size", 1.0)), 0.01))) if k > 1.0 else k


## So many BETA, scaled: never under FLOOR (or what it was, if that's less), never over `most`.
static func size(v: int, k: float, most: int) -> int:
	if k == 1.0:
		return v
	return maxi(roundi(v * k), mini(v, FLOOR)) if k < 1.0 else maxi(v, mini(roundi(v * k), most))


# --- the launch -----------------------------------------------------------------------------------

## The host's count of a group about to launch: its players, less those who picked WATCH.
static func count(group: Array) -> int:
	var Watch = load("res://scripts/watch_along.gd")
	var n := 0
	for s in group:
		if not (Watch.wants if int(s) == Net.my_slot else Watch.others.has(int(s))):
			n += 1
	return clampi(n, 1, PLAYERS[1])


## n players launch mission `id`, on every machine that flies it: into its roll, where the compiled mission reads it.
static func stamp(id: String, n: int) -> void:
	launched = clampi(n, 1, PLAYERS[1])
	var r = SortieGen.rolls.get(id)
	if not r is Dictionary or not r.get("variant") is Dictionary:
		return
	if used(r["variant"]):
		r["variant"]["players"] = launched
		LogBatch.out("PLAYERS %d launched %s: %s" % [launched, id, "built for %d, x%s" % [built_for(r["variant"]), str(factor(r["variant"], launched))] if built_for(r["variant"]) > 0 else "minimums only"])
	else:
		r["variant"].erase("players")


# --- the mission for n players --------------------------------------------------------------------

## The changes as n players fly them (a copy). m: the compiled mission they go on, before the operation's own waves and units are in it
## (Variant.stock's will do too): the kill counts follow its own BETA as well. Nothing in m changes.
static func fit(ch: Dictionary, n: int, m: Dictionary = {}) -> Dictionary:
	var out := ch.duplicate(true)
	out.erase("scale_players")
	var k := factor(ch, n)
	var gone := {}  # a unit's "op_<id>", or "set:<name>"
	var shares: Array = []  # how much each herd and wave there really changed by
	var foes := false
	var gone_beta := false
	var pl = out.get("place")
	if pl is Dictionary:
		for id in (pl.get("add", {}) as Dictionary).keys():
			var it := Place._whole(pl, id)
			var kind := String(it.get("kind", ""))
			if min_of(it) > n:
				gone["op_" + String(id)] = true
				gone_beta = gone_beta or kind in ["herd", "generator"]
				pl["add"].erase(id)
				if pl.get("update") is Dictionary:
					pl["update"].erase(id)
				continue
			it.erase("min_players")
			if kind == "herd":
				shares.append(_herd(it, k))
			elif kind == "generator":
				shares.append(_generator(it, k))
			foes = foes or kind == "enemy_tsf"
			pl["add"][id] = it
			if pl.get("update") is Dictionary:
				pl["update"].erase(id)  # (in the add now)
		for id in pl.get("add", {}):  # (none in a mission that only moves or removes the game's units)
			var it: Dictionary = pl["add"][id]
			if String(it["kind"]) == "flight" and gone.has("op_" + String(it.get("target", ""))):
				it["orders"] = "hold"  # (what it was to attack isn't there)
				it.erase("target")
		for id in pl.get("update", {}):
			var u: Dictionary = pl["update"][id]
			if String(id).begins_with("herd:") and u.has("count"):
				var was := int(u["count"])
				u["count"] = size(was, k, Place.HERD_COUNT[1])
				shares.append(float(u["count"]) / maxf(was, 1.0))
	var ss := OpDirector.sets_of(out.get("director"))
	for name in ss.keys():
		if min_of(ss[name]) > n:
			gone["set:" + String(name)] = true
			gone_beta = true
			ss.erase(name)
			if pl is Dictionary:
				for id in (pl.get("add", {}) as Dictionary).keys():
					if String(pl["add"][id]["kind"]) == "spawn" and String(pl["add"][id].get("pace", "")) == String(name):
						pl["add"].erase(id)
		else:
			(ss[name] as Dictionary).erase("min_players")
	if k != 1.0:
		shares.append_array(_sets(out, ch, k))
		shares.append_array(_stock_shares(m, ch, n))
	if out.get("events") is Array:
		if not gone.is_empty():
			out["events"] = _events(out["events"], gone, foes)
		_kills(out, ch, m, shares, gone_beta)
	if not gone.is_empty() and not Objectives.list(out).is_empty():
		# (twice: first those nothing can get done, taking WHEN ALL OBJECTIVES DONE as something that comes, or one of them would hold up
		# the part of the mission after it and take that with it; then as it really is without them)
		var all := can_happen(ch, m)
		Objectives.fit(out, ch.get("events", []), gone, all, can_happen(out, m, {}, true))
		Objectives.fit(out, ch.get("events", []), gone, all, can_happen(out, m))
	return out


## A herd's numbers. Returns how much of itself is left (or it grew by).
static func _herd(it: Dictionary, k: float) -> float:
	var was := int(it.get("count", 0))
	var now := size(was, k, Place.HERD_COUNT[1])
	if k == 1.0 or was <= 0:
		return 1.0
	it["count"] = now
	var share := float(now) / float(was)
	if it.get("ramp") is Dictionary:
		# (what joins it, and how many it grows to, in step with it; still more than it starts with)
		var rp: Dictionary = it["ramp"]
		var top := int(rp["max"])
		rp["max"] = maxi(mini(maxi(roundi(top * share), now + Place.RAMP_ADD[0]), Place.HERD_COUNT[1]), now)
		rp["add"] = clampi(roundi(float(rp["add"]) * share), Place.RAMP_ADD[0], Place.RAMP_ADD[1])
		if int(rp["max"]) <= now:
			it.erase("ramp")  # (as big as a herd gets already)
		share = minf(share, float(rp["max"]) / maxf(top, 1.0))
	return share


## A BETA GENERATOR: how fast they come up and how many there are in all. What it keeps round it (at most 300) only grows.
static func _generator(it: Dictionary, k: float) -> float:
	if k == 1.0:
		return 1.0
	it["count"] = size(int(it["count"]), k, Place.GEN_COUNT[1])
	it["rate"] = clampi(roundi(float(it["rate"]) * k), Place.GEN_RATE[0], Place.GEN_RATE[1])
	if int(it.get("total", 0)) <= 0:
		return k  # (they never run out: as fast as they come)
	var was := int(it["total"])
	it["total"] = size(was, k, Place.GEN_TOTAL[1])
	return float(it["total"]) / float(was)


## The maker's wave sets: each wave's size, how many come at once, and (growing) all they keep ready within POOL_BETA_MAX.
static func _sets(out: Dictionary, ch: Dictionary, k: float) -> Array:
	var ss := OpDirector.sets_of(out.get("director"))
	if ss.is_empty():
		return []
	var from := OpDirector.sets_of(ch.get("director"))
	var kk := k
	while true:
		for name in ss:
			var p := OpDirector.full(from[name])
			ss[name]["size"] = size(int(p["size"]), kk, OpDirector.RANGE["size"][1])
			ss[name]["max_alive"] = size(int(p["max_alive"]), kk, OpDirector.RANGE["max_alive"][1])
			if int(p.get("max_total", 0)) > 0:
				ss[name]["max_total"] = maxi(int(p["max_total"]), mini(roundi(int(p["max_total"]) * kk), OpDirector.RANGE["max_total"][1]))  # (every BETA on the map counts there: less would keep them all away)
		if kk <= 1.0 or OpDirector.pool_beta(out["director"]) <= OpDirector.POOL_BETA_MAX:
			break
		kk = maxf(1.0, kk - 0.05)
	var shares := []
	for name in ss:
		var p := OpDirector.full(from[name])
		shares.append(k if int(p["waves"]) <= 0 else float(ss[name]["size"]) / maxf(float(p["size"]), 1.0))
	return shares


## The changes as a test run's panel and report read them: as fit, with every event in its place in the list (EVENT 3 is still 3). One that
## can't happen with n players is there as it was written: test_log.gd says why it didn't.
static func flown(ch: Dictionary, n: int, m: Dictionary) -> Dictionary:
	var out := fit(ch, n, m)
	if out.get("events") is Array:
		var by := {}
		for e in out["events"]:
			by[String(e["id"])] = e
		out["events"] = (ch["events"] as Array).map(func(e): return by.get(String(e["id"]), e))
	return out


# --- the mission's own BETA -----------------------------------------------------------------------

## Its herds and its waves' formations: nest -> [formation]. One nest's formations stand as one herd. (The operation's own aren't in it.)
static func _nests(m: Dictionary) -> Dictionary:
	var st: Dictionary = m.get("story", {}) if m.get("story") is Dictionary else {}
	var own := {}
	for e in ((st.get("director", {}) as Dictionary).get("pool", []) if st.get("director") is Dictionary else []):
		if e is Dictionary and e.has("op"):
			own[int((st.get("groups", {}) as Dictionary).get(String(e.get("group", "")), -1))] = true
	var out := {}
	if m.get("tunnels") is Dictionary:
		return out  # (a tunnel map's BETA aren't herds: tunnels())
	var i := 0
	for f in m.get("formations", []):
		i += 1
		if f is Dictionary and int(f.get("count", 0)) > 0 and not (f.has("nest") and own.has(int(f["nest"]))):
			(out.get_or_add(int(f["nest"]) if f.has("nest") else -i, []) as Array).append(f)
	return out


static func _nest_factor(fs: Array, k: float) -> float:
	var all := 0
	for f in fs:
		all += int(f["count"])
	return maxf(k, minf(1.0, float(FLOOR) / maxf(all, 1.0))) if k < 1.0 else k


static func has_waves(m: Dictionary) -> bool:
	var dr = (m.get("story", {}) as Dictionary).get("director") if m.get("story") is Dictionary else null
	return dr is Dictionary and dr.get("pace") is Dictionary and (dr["pace"] as Dictionary).keys().any(func(p): return not (dr.get("op", {}) as Dictionary).has(p))


static func _stock_shares(m: Dictionary, ch: Dictionary, n: int) -> Array:
	var k := wave_factor(ch, n)
	var out := []
	for fs in _nests(m).values():
		out.append(_nest_factor(fs, k))
	if has_waves(m):
		out.append(k)
	if m.get("tunnels") is Dictionary:
		out.append(_tunnel_factor(ch, n))
	return out


## BLACK MARROW: how many BETA live in its tunnels (the change "tunnel_beta"), for the players in the roll. x2 of the mission's own at most.
static func tunnels(ch: Dictionary) -> Dictionary:
	if built_for(ch) <= 0 or not ch.get("players") is int:
		return ch
	var out := ch.duplicate()
	out["tunnel_beta"] = _tunnel_beta(ch) * _tunnel_factor(ch, int(ch["players"]))
	return out


static func _tunnel_beta(ch: Dictionary) -> float:
	return clampf(float(ch.get("tunnel_beta", 1.0)), 0.0, MOST)


static func _tunnel_factor(ch: Dictionary, n: int) -> float:
	var k := factor(ch, n)
	return maxf(1.0, minf(k, MOST / maxf(_tunnel_beta(ch), 0.01))) if k > 1.0 else k


## The mission's own herds and waves for n players (m changes): each herd's size with the ground it covers, and how many come at once.
static func fit_stock(m: Dictionary, ch: Dictionary, n: int) -> void:
	var k := wave_factor(ch, n)
	if k == 1.0:
		return
	for fs in _nests(m).values():
		var kf := _nest_factor(fs, k)
		for f in fs:
			f["count"] = maxi(1, roundi(int(f["count"]) * kf))
			for a in ["rx", "rz"]:
				if f.has(a):
					f[a] = float(f[a]) * sqrt(kf)
	if not has_waves(m):
		return
	# The BETA of the maker's that stand about take their part of what the map may have awake: that part doesn't shrink, or the
	# mission's own waves would wait for good behind them.
	var stand := 0
	var pl = ch.get("place")
	if pl is Dictionary:
		for id in pl.get("add", {}):
			if String(pl["add"][id].get("kind", "")) in ["herd", "generator"]:
				stand += int(Place._whole(pl, id).get("count", 0))
	var pace: Dictionary = m["story"]["director"]["pace"]
	for p in pace.values():
		if not p is Dictionary:
			continue
		var all := [p]
		if p.get("stream") is Dictionary:
			all.append(p["stream"])
			for r in (p["stream"]["ramp"] if p["stream"].get("ramp") is Array else []):
				if r is Dictionary:
					all.append(r)
		for d in all:
			if d.has("max_alive"):
				d["max_alive"] = size(int(d["max_alive"]), k, AWAKE_MOST)
			if d.has("max_total"):
				var was := int(d["max_total"])
				d["max_total"] = size(was, k, AWAKE_MOST) if k > 1.0 else mini(was, size(was, k, AWAKE_MOST) + roundi(stand * (1.0 - k)))


## A launched mission's numbers in the log, so two machines' can be laid side by side.
static func numbers(m: Dictionary) -> String:
	return "PSNUM %s" % JSON.stringify({"players": m.get("op_players", 0), "beta": _all(m), "kills": ((m["story"].get("events", []) as Array).map(func(e): return (e.get("when", {}) as Dictionary).get("kills", 0))),
		"events": (m["story"].get("events", []) as Array).map(func(e): return e["id"]), "forts": (m.get("forts", []) as Array).size(), "sets": (m["story"].get("director", {}) as Dictionary).get("op", {})})


static func _all(m: Dictionary) -> Array:
	return (m.get("formations", []) as Array).map(func(f): return int(f.get("count", 0)))


# --- the events -----------------------------------------------------------------------------------

## What a condition is about, if it's a unit: "op_<id>", "tsf" (all of them) or "".
static func _about(w: Dictionary) -> String:
	for c in ["loss", "arrive", "enter"]:
		if w.get(c) is Dictionary:
			var of := str(w[c].get("who" if c == "enter" else "of", ""))
			if of == "tsf":
				return of
			if of.contains(":op_"):
				return of.get_slice(":", 1)
	return ""


## The unit or wave set an action is about, as `gone` has it, or "".
static func _names(c: Array) -> String:
	if c.size() < 2:
		return ""
	match String(c[0]):
		"wake", "advance", "bombers", "release", "raise", "ally_spawn", "tsf_spawn", "teleport", "ally_order":
			return "op_" + String(c[1]).trim_prefix("op_") if c[1] is String else ""
		"waves":
			return String(c[1]) if String(c[1]).begins_with("op_") else "set:" + String(c[1])
		"mark":
			return String(c[1]).get_slice(":", 1) if c[1] is String and String(c[1]).begins_with("ally:op_") else ""
	return ""


## The events with these units and wave sets not there. An event that waits on one (its loss, its arrival) can't happen, so it's taken out,
## and so is one that only comes after such events. One that comes after others too waits for those. An action on one is left out; the
## event still happens, so what comes after it does too.
static func _events(list: Array, gone: Dictionary, foes: bool) -> Array:
	var out := []
	var off := {}
	for e0 in list:
		var e: Dictionary = e0
		var w: Dictionary = e.get("when", {})
		var of := _about(w)
		var no := gone.has(of) or (of == "tsf" and not foes)
		if e.get("after") is Array and not (e["after"] as Array).is_empty():
			e["after"] = (e["after"] as Array).filter(func(a): return not off.has(String(a)))
			no = no or (e["after"] as Array).is_empty()
		if no:
			off[String(e["id"])] = true
			continue
		var acts: Array = e.get("do", [])
		var left := acts.filter(func(c): return not gone.has(_names(c)))
		if left.is_empty() and not acts.is_empty():
			e.erase("show")  # (nothing comes of it: nothing to count down to)
		e["do"] = left
		out.append(e)
	return out


## The events' "kills": times the smallest share any herd or wave there was left with (or grew by), so whichever of them an event could
## count on before, it still can. With units gone and no BETA that keep coming, a count that needs nearly all that's left, or more, goes
## down to the same part of them as it was of all.
static func _kills(out: Dictionary, ch: Dictionary, m: Dictionary, shares: Array, gone_beta: bool) -> void:
	var share: float = shares.min() if not shares.is_empty() else 1.0
	var have := total(out, m) if gone_beta else -1
	var had := total(ch, m) if gone_beta else -1
	for e in out["events"]:
		var w = e.get("when")
		if not w is Dictionary or not (w.get("kills") is int or w.get("kills") is float):
			continue
		var was := int(w["kills"])
		var now := was * share
		if have > 0 and now > have * 0.9:
			now = have * (minf(1.0, float(was) / float(had)) if had > 0 else 0.9)
		if roundi(now) != was:
			w["kills"] = maxi(1, int(now) if now < 100.0 else int(now / 10.0) * 10)


## All the BETA of a mission with these changes, or -1 when there's no end to them. (Its big ones and Laser-class aren't counted.)
static func total(ch: Dictionary, m: Dictionary) -> int:
	if m.get("tunnels") is Dictionary:
		return -1  # (the Hive keeps sending them)
	if has_waves(m) and (not ch.get("director") is Dictionary or bool(ch["director"].get("mission_waves", true)) or _switches(ch, "mission")):
		return -1
	var n := 0
	for fs in _nests(m).values():
		for f in fs:
			n += int(f["count"])
	var ss := OpDirector.sets_of(ch.get("director"))
	for name in ss:
		var c := of_set(ss[name])
		if c < 0:
			return -1
		n += c
	var pl = ch.get("place")
	if pl is Dictionary:
		for id in pl.get("add", {}):
			var c := of_unit(Place._whole(pl, id))
			if c < 0:
				return -1
			n += c
	return n


static func _switches(ch: Dictionary, k: String) -> bool:
	return ch.get("events") is Array and (ch["events"] as Array).any(func(e): return (e.get("do", []) as Array).any(func(c): return c.size() > 2 and String(c[0]) == "waves" and String(c[1]) == k and str(c[2]) == "on"))


## How many BETA one of the maker's units, or wave sets, is good for (-1: they keep coming).
static func of_unit(it: Dictionary) -> int:
	match String(it.get("kind", "")):
		"herd":
			return -1 if it.has("repeat_s") else maxi(int(it.get("count", 0)), int(it["ramp"].get("max", 0)) if it.get("ramp") is Dictionary else 0)
		"generator":
			return -1 if int(it.get("total", 0)) <= 0 else int(it["total"]) + int(it.get("count", 0))
	return 0


static func of_set(p: Dictionary) -> int:
	var f := OpDirector.full(p)
	return -1 if int(f["waves"]) <= 0 else int(f["waves"]) * int(f["size"])


# --- can it be won -------------------------------------------------------------------------------

## The events that can happen at all, luck aside: id -> true. Each needs the ones it comes after, the unit it's about on the map, and
## enough BETA for its kills, of what's there from the start and what the events before it bring on. on: filled with the units that come.
static func can_happen(ch: Dictionary, m: Dictionary, on := {}, goals_done := false) -> Dictionary:
	var evs: Array = ch.get("events", []) if ch.get("events") is Array else []
	var pl: Dictionary = ch.get("place", {}) if ch.get("place") is Dictionary else {}
	var units := {}
	for id in pl.get("add", {}):
		units["op_" + String(id)] = Place._whole(pl, id)
		if not bool(units["op_" + String(id)].get("reserve", false)) and not bool(units["op_" + String(id)].get("off", false)):
			on["op_" + String(id)] = true
	var ss := OpDirector.sets_of(ch.get("director"))
	for k in ss:
		units["set:" + String(k)] = ss[k]
		if bool(ss[k].get("start", true)):
			on["set:" + String(k)] = true
	var bare := {"place": {}, "events": evs}
	if ch.get("director") is Dictionary:
		bare["director"] = {"mission_waves": bool(ch["director"].get("mission_waves", true))}
	var base := total(bare, m)
	var done := {}
	var more := true
	while more:
		more = false
		var beta := base
		for u in on:
			if beta >= 0 and units.has(u):
				var c := of_set(units[u]) if String(u).begins_with("set:") else of_unit(units[u])
				beta = -1 if c < 0 else beta + c
		for e in evs:
			var id := String(e.get("id", ""))
			if done.has(id) or (e.get("after", []) as Array).any(func(a): return not done.has(String(a))):
				continue
			var w: Dictionary = e.get("when", {})
			if w.has("kills") and beta >= 0 and int(w["kills"]) > beta:
				continue
			if w.has("objectives") and not goals_done and not Objectives.all_can(ch, done):
				continue
			var of := _about(w)
			if of == "tsf":
				if not on.keys().any(func(u): return units.has(u) and String(units[u].get("kind", "")) == "enemy_tsf"):
					continue
			elif of != "" and not on.has(of):
				continue
			done[id] = true
			more = true
			for c in e.get("do", []):
				var u := _names(c)
				if String(c[0]) in ["release", "raise", "ally_spawn", "tsf_spawn"] or (String(c[0]) == "waves" and str(c[2]) == "on"):
					on[u] = true
	return done


## Can one of these events win it, or its objectives?
static func wins(ch: Dictionary, m: Dictionary) -> bool:
	var done := can_happen(ch, m)
	if Objectives.wins_by_all(ch) and Objectives.all_can(ch, done):
		return true
	return (ch.get("events", []) as Array).any(func(e): return done.has(String(e.get("id", ""))) and (e.get("do", []) as Array).any(func(c): return String(c[0]) == "win"))


## What n players get, in a line for TEST: "2 players: herds and waves x0.71, without FORT-CLASS." names: a unit's key -> its name.
static func says(ch: Dictionary, n: int, names: Callable) -> String:
	var bits := PackedStringArray()
	if built_for(ch) > 0:
		bits.append("herds and waves as you made them" if factor(ch, n) == 1.0 else "herds and waves x%s" % str(factor(ch, n)))
	var ms := minimums(ch)
	var out := PackedStringArray()
	for id in ms:
		if int(ms[id]) > n:
			out.append(names.call(id))
	if not out.is_empty():
		bits.append("without " + (", ".join(out) if out.size() <= 4 else "%d of your units and wave sets" % out.size()))
	return "%d player%s: %s." % [n, "" if n == 1 else "s", ", ".join(bits) if not bits.is_empty() else "everything there"]


static func tag(n: int) -> String:
	return "%d+ PLAYERS" % n
