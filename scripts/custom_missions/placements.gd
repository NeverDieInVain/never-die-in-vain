extends RefCounted
## GAME OPERATIONS' PLACEMENTS (the Developer 2026-12-19: "we still want to be able to plonk down units, say "Beta wave spawns
## here and here", but it should all still use the original games systems"; "the critical part is that it plays, look and feels
## like a pre-existing mission from the game"): an operation's "place" change is what the player moved, added or removed on the
## compiled sortie, written into the game's own mission data. Allied ground units are Allies groups, BETA herds are sleeping
## Swarm formations, defences are Defences positions, and spawn points are the wave director's ("spawns", WaveDirector._placed).
## Nothing runs that a stock sortie doesn't run.
##   "place": {"add": {"<new id>": {"kind": "ally" | "herd" | "defence" | "spawn", ...}},
##             "update": {"<id>": {fields}}, "remove": ["<id>", ...]}
## A stock item's id comes from placeables(): "ally:<name>", "herd:<n>", "defence:<n>". An added one keeps the player's own id.
## Coordinates are whole metres [x, z]: x east, z south, the playable map within +-13000.
##   ally:    {"type": ALLY_TYPES, "at", "count" 1-12, "face" deg (0 north), "orders": ALLY_ORDERS, "reserve": false, "from": [x, z]}:
##            "reserve" waits in the mission's "allies_later" till an event's ["ally_spawn", "op_<id>"] (BEACHHEAD's landing force's
##            cue); "from": it drives in from there in column first (Allies' "route"), then forms up at "at"
##            A CONVOY (0.7.12): "orders": "convoy" with "route" (1 to MAX_ROUTE points): it drives from "at" through them in column and
##            stops at the last, fighting as it goes but never stopping for it; "waits": true: parked at "at" till an event's
##            ["ally_order", "op_<id>", "drive"] ("stop" halts it on the road, "drive" sends it on). Events see how much of it got
##            there ("arrive"). A "patrol" may have a "route" too: round and round it. DRIVERS only (a howitzer is towed).
##   herd:    {"at", "count" 10-2000, "mix": HERDS key, "reserve": false, "grappler" / "warrior" / "destroyer": share 0-0.6 (over
##            the mix's: Tank-class fills the rest), "tank": share 0-1 (0: none; the other classes fill the rest), "classes": {"<a mod's BETA class>": share of its base's, 0-1}, "lasers": 0-16
##            Laser-class with it (on top of count), "spread": 0.4-3 (its footprint, x its size's)}: asleep till something comes near, as the stock
##            herds are; its story group is "op_<id>" (events: "wake", "advance"). "reserve": parked off the map in the wave
##            director's pool till an event's ["release", "op_<id>"], then launched from its point as the director launches a wave
##            HERD ORDERS (list item 8, the old builder's herd routes; scripts/op_herds.gd runs them), a herd of the player's own:
##            "orders": "wait" (the default: as above), "hold" (awake from the start, standing at its point) or "advance" (awake,
##            from the start of the fight its mass walks "route", [[x, z], ...] 1 to MAX_ROUTE points, at OpHerds.MARCH m/s, then
##            holds at the last). A reserve with orders keeps them from when its event brings it on (hold: where it formed up).
##            PER-HERD RAMPS (list item 8, the old builder's "ramp" / "repeat_s"), any orders: "ramp": {"add" RAMP_ADD, "every" s
##            RAMP_EVERY, "max" count+1..HERD_COUNT}: once it's on, every "every" s up to "add" more join it while it has fewer than
##            "max" alive (its own reserve of max - count, a second formation stowed far out: OpHerds); "repeat_s" REPEAT_S: every
##            so often a fresh copy at its point (its dead back whole there, its route again)
##   defence: {"prefab": DEFENCES, "at", "facing" deg}
##   spawn:   {"at", "pace": "" (every pace) or one of the mission's paces, or the operation's own (op_director.gd)}
## THE BIG ONES (list item 47, moistbobo: "was it a deliberate choice to not allow placing lasers / heavy lasers and fort classes"):
##   laser:   {"at", "count" 1-16, "asleep": false}: a lone Laser-class group (a swarm formation of them alone, as LASERJAGD's
##            nests and the old builder's laser sites), up and firing from the start; "asleep": not there (no sight lines)
##            till an event's ["wake", "op_<id>"] (an asleep formation isn't woken by anyone coming near); story group "op_<id>"
##   heavy:   {"at", "face" deg (none: toward the flight's start)}: one Heavy Laser-class (the mission's "heavy_lasers"). An event
##            sees it as "heavy:op_<id>" ("loss": killed)
##   fort:    {"at", "count" 1-3, "face" deg, "awake": false}: Fort-class (the mission's "forts", FORT_GAP m apart side by side),
##            asleep till a pilot comes within FORT_WAKE_R unless "awake" (then it hunts at once). An event sees them as
##            "fort:op_<id>" ("loss": how many of them have been killed)
##   big:     {"at", "beta": BetaBig's id, "face" deg (none: toward the flight's start), "asleep": false}: a BIG BETA, one of the
##            prototypes for modders (data/beta_big.json) or a mod's own (the mission's "big_beta"); "asleep": till a pilot comes
##            within FORT_WAKE_R. BetaBig.MAX_PLACED at most. No "reserve": they're made with the mission. An event sees a Fort-Laser as
##            "fort:op_<id>", like a Fort-class; the others it can't see.
##   generator: {"at", "count" GEN_COUNT, "rate" GEN_RATE, "tank" / "grappler" / "warrior" / "destroyer" / "classes" as a herd's (none:
##            all Tank-class), "total" GEN_TOTAL (none: no end), "off": false, "hole": true} (the Developer 2026-12-24: "constantly
##            churns out beta at a steady rate ... for things like hive tunnel points"): a hole that keeps "count" BETA round it: as
##            they die others come up, about "rate" a minute (scripts/op_generators.gd). "off": nothing there till an event's
##            ["waves", "op_<id>", "on"]. MAX_GENERATORS at most. The mission's "op_generators" list.
## The mission's own "lasers": false / "forts": false take the mission's own away, never the player's placed ones.
## THE FORWARD COMMAND POST (list item 37, ARCADE RESPAWNS):
##   flight:  {"at", "count" FLIGHT_COUNT, "face" deg, "orders": FLIGHT_ORDERS, "route" (patrol: 1 to MAX_ROUTE points, flown
##            round and round), "target" (attack: a herd of yours, its id)} (list item 8, the old builder's placed TSF groups): a
##            friendly AI flight of the game's own AI (scripts/op_flights.gd), standing at its point at the start. HOLD: it stays
##            and fights what comes; PATROL: flies its route in a loop, setting down to fight what it meets; ESCORT: flies with
##            the player's flight and fights where it fights; ATTACK: flies to that herd and fights it. MAX_FLIGHTS at most
##            (each AI TSF ~0.75 ms a frame in a fight). The mission's "op_flights" list.
##   start:   {"at", "face" deg (0 north)}: THE START POINT (the players' Discord 2026-12-22: "let us pick where to start the
##            missions (let me orbital drop anywhere)"; the Developer: "Build all three"): the flight starts here, already in its
##            machines, in place of the mission's own pad, hangar or carrier; with "insertion": "orbital" the drop lands here. One
##            at most. Not a unit: Variant._open_at moves the mission's start (Story.start_of keeps each TSF clear of buildings).
##   fcp:     {"at", "face" deg (0 north)}: a one-bay reloading frame where any pilot stands still to be refitted and, with
##            respawns on, a lost pilot's fresh TSF comes out (the nearest to where they fell: scripts/op_respawn.gd); the
##            mission's "fcp" list. At most MAX_FCP. Its command bunker and mast stand FCP_BACK m behind the bay and the BETA hunt
##            them (a Defences "command" position of FCP_HP): destroyed, the post is out for good. An event sees it as
##            "post:op_<id>" ("loss"), and any defence work of the player's the same way ("Let FOB be a lose condition").
##   farp:    {"at", "face" deg, "service": "full" (the default) | "none"} (the players' Discord 2026-12-23, "FARP can actual work as
##            Forward Arming and Refueling Point"): the forward command post's frame and refit with a fuel bowser and an
##            ammunition truck by it, in the mission's "fcp" list with "farp": true (OpRespawn). No respawned pilot comes out of
##            it. BETA hunt its ammunition dump, FCP_BACK m behind (FCP_HP, "post:op_<id>"). "none": it only stands there. At
##            most MAX_FARP.
##   supply:  {"at", "face" deg, "load": SUPPLY_LOADS, "refill_s": Resupply.REFILL_S} (the Developer 2026-12-23: "unlimited
##            refuel/restock locker pods but on a cooldown"): a supply container (rifles or melee gear on its rack) or a fuel
##            tank, there and intact from the start (Resupply._place_pods; the mission's "supply_pods" list). "refill_s": that long
##            after something's first taken from it, it's full again, for ever; left out, it's used once. At most Resupply.PODS_MAX.
##   enemy_tsf: {"at", "count" 1-12, "class": TSF_CLASSES, "face" deg, "orders": TSF_ORDERS, "route" (patrol, route), "runs": true,
##            "reserve": false} (the Developer 2026-12-23: "the enemy TSF intercept feature as a placeable event"): a group of hostile
##            TSFs, INTERCEPT's own (scripts/tsf_fight.gd: UNKNOWN, red). They fight the players' flight and TSF FLIGHTs, and the BETA that
##            come at them. HOLD: landed at its point till it sees one of yours; PATROL: round its route; ROUTE: flies it once and is
##            gone at its end; ATTACK: comes for the flight. "runs": half of them down, the rest run for it. "reserve": not there till
##            an event's ["tsf_spawn", "op_<id>"]. MAX_TSF machines in all. The mission's story "tsf_fight" ("groups").
##   flight, enemy_tsf: "loadout", "armour", "essential", a flight's "class", and its "callsign" (its name on the radio and the HUD): what they fly and how much they take (tsf_fit.gd)
##   respawn: {"at", "face" deg}: a RESPAWN POINT (the players' Discord 2026-12-21, "spawn points for TSFs for respawning mission
##            modes"): where a respawned pilot's fresh TSF comes out, as an FCP's bay but bare: no frame, no refit. A respawn
##            goes to the nearest FCP or respawn point to where the pilot fell (OpRespawn._spawn_for); the mission's
##            "respawn_points" list. At most MAX_RESPAWN. Only with "respawns" (or a "pvp" mode) on.
##   pod_drop: {"at"}: a POD DROP POINT (the Developer 2026-12-22: "add a safe / pod drop feature for mission builder where the AI
##            dumps player pods"): an AI pilot with an ejected pilot's pod takes it to the nearest one the BETA aren't at, and a
##            pod set down there is saved, a player's carry too (PodCarry.points). Nothing is built. The mission's "pod_points"
##            list. At most MAX_POD_DROP.
## THE BIG ONES COME AGAIN (the same Discord ask: "specific spawn points for laser class (and maybe other strains e.g. fort, HL)";
## the Developer 2026-12-21: "Build both"), the player's own only:
##   laser, heavy, fort: "repeat_s" REPEAT_S: once killed, a fresh one at its spot that long after (a Laser-class group: its dead
##            whole again, the time from its first loss), when no pilot is near the spot (scripts/op_strains.gd).
##   herd, laser: "height" HEIGHT: it comes on that many m over the ground, falls and lands (BetaDrop, a player 2026-12-23); an event's
##              ["teleport", "op_<id>", [x, z](, height)] puts it somewhere else, on the ground or falling.
##   heavy, fort: "reserve": true: not there at the start; an event's ["raise", "op_<id>"] brings it up (the editor's ARRIVES).
##   All of them go into the mission's "op_strains" list (OpStrains: the host decides, every machine raises it).

const MAP_HALF := 13000
const ALLY_TYPES := ["mbt", "ifv", "spg", "howitzer", "mlrs", "truck", "jeep", "a10"]
## A-10s as THE SEAWALL's Thunderbolts stand (the Developer 2026-12-20: "3 A10's that slowly fly in and park on the wall like
## the real mission"): a long way apart along a line, with that mission's deeper drums.
const A10_SPACING := 380.0
const A10_AMMO_K := 2.2
const ALLY_ORDERS := ["hold", "advance", "patrol", "convoy"]
const DRIVERS := ["mbt", "ifv", "spg", "mlrs", "truck", "jeep"]  # (the ones that can drive a route)
const DEFENCES := ["strongpoint", "bunker", "pillbox", "hmg", "autocannon", "heavy", "mortar", "rockets", "mortar_battery", "heavy_battery", "command", "ammo"]
const HERDS := {  # (the stock herds' own mixes, rounded: THE SEAWALL's beach and THE LINE's columns)
	"light": {"tank": 0.9, "warrior": 0.06, "destroyer": 0.04},
	"mixed": {"tank": 0.74, "grappler": 0.19, "warrior": 0.04, "destroyer": 0.03},
	"heavy": {"tank": 0.64, "grappler": 0.24, "destroyer": 0.08, "warrior": 0.04},
}
const HERD_COUNT := [10, 2000]
const HERD_ORDERS := ["wait", "hold", "advance"]  # (OpHerds)
const MAX_ROUTE := 8  # points on a herd's route
## A herd's keys only the player's own herds take (the mission's own move with its story, never on orders of the player's).
const OWN_HERD_KEYS := ["orders", "route", "ramp", "repeat_s", "height"]
const RAMP_ADD := [10, 500]
const RAMP_EVERY := [15, 600]
const REPEAT_S := [60, 1800]
## A herd's (or the waves', Variant._waves) own say on its classes: each a share of it, the rest Tank-class (the Developer
## 2026-12-20: "more control for beta herd spawning density and composition").
const CLASS_KEYS := ["grappler", "warrior", "destroyer"]
const CLASS_MAX := 0.6
const SPREAD := [0.4, 3.0]
const ALLY_COUNT := [1, 12]
const KINDS := ["ally", "herd", "defence", "spawn", "laser", "heavy", "fort", "fcp", "flight", "respawn", "pod_drop", "start", "farp", "supply", "enemy_tsf", "big", "generator"]
const GEN_COUNT := [10, 300]  # BETA kept round a generator
const GEN_RATE := [6, 600]  # a minute
const GEN_TOTAL := [10, 20000]
const MAX_GENERATORS := 8
const GEN_MIX := {"tank": 1.0}
const Generators := preload("res://scripts/op_generators.gd")
const TsfFit := preload("res://scripts/custom_missions/tsf_fit.gd")
const TSF_ORDERS := ["hold", "patrol", "route", "attack"]
const TSF_CLASSES := ["ROOKIE", "PILOT", "VETERAN", "ACE", "KENSEI"]
const MAX_TSF := 12  # (TsfFight.N_MAX, its slots)
const STRAIN_OWN_KEYS := ["repeat_s", "reserve", "height"]  # (laser, heavy, fort: the player's own only)
const FLIGHT_ORDERS := ["hold", "patrol", "escort", "attack"]
const FLIGHT_COUNT := [2, 4]
const CALLSIGN_MAX := 12  # letters of a flight's "callsign"
const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")
const MAX_FLIGHTS := 2  # (8 AI TSFs at most: perf notes, an allied AI TSF ~0.75 ms a frame in a fight)
const MAX_FCP := 4
const FCP_HP := 12000.0  # (a line's own dugout is 120: gone in seconds under a wave. Measured with a herd of 600 right on top of it, nobody helping: 3,000 lasted 14 s)
const FCP_BACK := 24.0  # m behind the bay
const MAX_FARP := 4
const FARP_SERVICE := ["full", "none"]
const SUPPLY_LOADS := ["rifles", "melee", "fuel"]
const MAX_RESPAWN := 8
const MAX_POD_DROP := 8
const MAX_ADDS := 64
const PLAYERS_ALWAYS := ["spawn", "start"]  # (no "min_players": a spawn point is its wave set's, and a mission has one start)
## THE BIG ONES' limits (perf: every machine walks every Laser-class each tick, near or far; each Fort-class and Heavy Laser-class is its own simulated body).
const LASER_COUNT := [1, 32]
const FORT_COUNT := [1, 3]
const MAX_LASERS := 128  # (every placed Laser-class: the groups' and the herds'; 32 till 2026-12-23, the Developer: "raise to 128 with notes on performance impacts")
const LASERS_LIGHT := 32  # (more than this: laser_warning)
const MAX_FORTS := 6
const MAX_HEAVY := 4
const FORT_WAKE_R := 1200.0  # (a raised Heavy Laser-class's guard's: main_core spawn_heavy_late)
const FORT_GAP := 140.0
const HERD_WAKE_R := 1200.0  # m from a placed herd's edge: a pilot this near wakes it (asleep and unseen till then)
const Waves := preload("res://scripts/custom_missions/waves.gd")  # (clusters: the live cap's warning)
const PilotSays := preload("res://scripts/pilot_says.gd")  # (PILOT SAYS: a generic line in a wingman's own voice)
const PackAudio := preload("res://scripts/custom_missions/pack_audio.gd")  # (a pack's own music, lines and sounds)


## The compiled mission's items a player can move or remove, in the order the editor lists them:
## [{"id", "kind", "at": [x, z], "locked": the story needs it (move it, don't remove it), and the kind's own fields}].
## The director's pool, parked herds off the map, Laser-class groups and the scripted traffic aren't offered.
static func placeables(m: Dictionary) -> Array:
	var out := []
	if m.get("tunnels") is Dictionary:
		return out  # (a tunnel map: its formations are only the leaps' spares, asleep out where nobody goes: op_tunnels.gd)
	var story_text := _story_text(m)
	for a in m.get("allies", []):
		if not (a is Dictionary and a.get("at") is Array and ALLY_TYPES.has(String(a.get("type", ""))) and String(a.get("name", "")) != ""):
			continue
		out.append({"id": "ally:" + String(a["name"]), "kind": "ally", "type": String(a["type"]), "at": _xz(a["at"]),
			"count": int(a.get("count", 1)), "face": int(a.get("face", 0)), "orders": String(a.get("orders", "hold")),
			"locked": story_text.contains("\"%s\"" % String(a["name"]))})
	var groups: Dictionary = (m.get("story", {}) as Dictionary).get("groups", {})
	var pooled := {}
	for e in ((m.get("story", {}) as Dictionary).get("director", {}) as Dictionary).get("pool", []):
		pooled[int(groups.get(String(e.get("group", "")), -2))] = true
	var named := {}
	for g in groups:
		named[int(groups[g])] = true
	var fl: Array = m.get("formations", [])
	for i in fl.size():
		var f = fl[i]
		if not (f is Dictionary and f.has("wx") and f.has("z")) or float(f.get("lasers", 0.0)) > 0.0 or int(f.get("count", 0)) <= 0:
			continue
		if absf(float(f["wx"])) >= MAP_HALF or absf(float(f["z"])) >= MAP_HALF or pooled.has(int(f.get("nest", -1))):
			continue
		out.append({"id": "herd:%d" % i, "kind": "herd", "at": _xz([f["wx"], f["z"]]), "count": int(f["count"]),
			"mix": _mix_name(f.get("mix", {})), "locked": named.has(int(f.get("nest", -1)))})
	var pos: Array = (m.get("defences", {}) as Dictionary).get("positions", []) if m.get("defences") is Dictionary else []
	for i in pos.size():
		var d = pos[i]
		if d is Dictionary and d.get("at") is Array:
			out.append({"id": "defence:%d" % i, "kind": "defence", "prefab": String(d.get("prefab", "")), "at": _xz(d["at"]),
				"facing": int(d.get("facing", 0)), "locked": false})
	return out


## The START POINT the player placed: {"at": [x, z], "face": degrees}, {} for none.
static func start_point(pl) -> Dictionary:
	if not (pl is Dictionary and pl.get("add", {}) is Dictionary):
		return {}
	for id in pl.get("add", {}):
		var it = pl["add"][id]
		if it is Dictionary and str(it.get("kind", "")) == "start":
			var whole: Dictionary = it.duplicate()
			if pl.get("update", {}) is Dictionary and pl.get("update", {}).get(id) is Dictionary:
				whole.merge(pl["update"][id], true)
			if whole.get("at") is Array and (whole["at"] as Array).size() == 2:
				return {"at": whole["at"], "face": float(whole.get("face", 0.0))}
	return {}


## Where the flight stands when its story starts, [x, z] ([]: the mission doesn't say).
static func flight_start(m: Dictionary) -> Array:
	var st: Dictionary = m.get("story", {})
	var pts: Dictionary = st.get("points", {})
	var p = pts.get(str(st.get("start", "start")), pts.get("start"))
	return [roundi(float(p[0])), roundi(float(p[1]))] if p is Array and p.size() >= 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int) else []


## The paces a placed spawn point can be kept to: the mission's own, as its director names them, then the operation's own wave
## sets (op_director.gd: the director's "op").
static func paces(m: Dictionary) -> Array:
	var dr: Dictionary = (m.get("story", {}) as Dictionary).get("director", {}) if (m.get("story", {}) as Dictionary).get("director") is Dictionary else {}
	return (dr.get("pace", {}) as Dictionary).keys() + (dr.get("op", {}) as Dictionary).keys()


## The operation's own wave sets (op_director.gd), as the compiled mission has them.
static func wave_sets(m: Dictionary) -> Array:
	var dr: Dictionary = (m.get("story", {}) as Dictionary).get("director", {}) if (m.get("story", {}) as Dictionary).get("director") is Dictionary else {}
	return (dr.get("op", {}) as Dictionary).keys()


## The shape of a "place" change, before any mission is compiled: "" or what's wrong, in the menu's words.
static func check_shape(pl) -> String:
	if not pl is Dictionary:
		return "\"place\" must be an object"
	for k in pl:
		if not k in ["add", "update", "remove"]:
			return "Unknown part of \"place\": %s" % k
	var add = pl.get("add", {})
	var upd = pl.get("update", {})
	var rem = pl.get("remove", [])
	if not (add is Dictionary and upd is Dictionary and rem is Array):
		return "\"place\" needs add and update as objects, remove as a list"
	if add.size() > MAX_ADDS:
		return "At most %d placed items" % MAX_ADDS
	for id in add:
		var it = add[id]
		if not it is Dictionary or not KINDS.has(str(it.get("kind", ""))):
			return "%s needs a kind: %s" % [id, ", ".join(KINDS)]
		if String(id).contains(":"):
			return "A placed item's name can't contain \":\" (%s)" % id
		var e := _check_fields(String(it["kind"]), it, true)
		if e != "":
			return "%s: %s" % [id, e]
		if upd.get(id) is Dictionary:
			e = _check_fields(String(it["kind"]), upd[id], false)
			if e != "":
				return "%s: %s" % [id, e]
		var whole: Dictionary = (it as Dictionary).duplicate()
		if upd.get(id) is Dictionary:
			whole.merge(upd[id], true)
		e = _check_orders(whole)
		if e != "":
			return "%s: %s" % [id, e]
	var big := {"laser": 0, "fort": 0, "heavy": 0, "fcp": 0, "flight": 0, "respawn": 0, "pod_drop": 0, "start": 0, "farp": 0, "supply": 0, "enemy_tsf": 0, "big": 0, "generator": 0}
	for id in add:
		var it: Dictionary = (add[id] as Dictionary).duplicate()
		if upd.get(id) is Dictionary:
			it.merge(upd[id], true)
		match String(it["kind"]):
			"laser":
				big["laser"] += int(it.get("count", 1))
			"herd":
				big["laser"] += int(it.get("lasers", 0))
			"fort":
				big["fort"] += int(it.get("count", 1))
			"enemy_tsf":
				big["enemy_tsf"] += int(it.get("count", 4))
			"heavy", "big", "generator":
				big[String(it["kind"])] += 1
			"fcp", "farp", "supply":
				big[String(it["kind"])] += 1
			"respawn":
				big["respawn"] += 1
			"pod_drop":
				big["pod_drop"] += 1
			"start":
				big["start"] += 1
			"flight":
				big["flight"] += 1
				var tg := String(it.get("target", ""))
				if tg != "" and not (add.get(tg) is Dictionary and String(add[tg].get("kind", "")) == "herd"):
					return "%s: no herd of yours called %s to attack" % [id, tg]
	if big["fcp"] > MAX_FCP:
		return "At most %d forward command posts" % MAX_FCP
	if big["farp"] > MAX_FARP:
		return "At most %d FARPs" % MAX_FARP
	if big["supply"] > Resupply.PODS_MAX:
		return "At most %d supply containers" % Resupply.PODS_MAX
	if big["respawn"] > MAX_RESPAWN:
		return "At most %d respawn points" % MAX_RESPAWN
	if big["start"] > 1:
		return "Only one start point"
	if big["pod_drop"] > MAX_POD_DROP:
		return "At most %d pod drop points" % MAX_POD_DROP
	if big["flight"] > MAX_FLIGHTS:
		return "At most %d TSF flights" % MAX_FLIGHTS
	if big["enemy_tsf"] > MAX_TSF:
		return "At most %d enemy TSFs in all" % MAX_TSF
	if big["laser"] > MAX_LASERS:
		return "At most %d placed Laser-class in all" % MAX_LASERS
	if big["fort"] > MAX_FORTS:
		return "At most %d placed Fort-class in all" % MAX_FORTS
	if big["heavy"] > MAX_HEAVY:
		return "At most %d placed Heavy Laser-class" % MAX_HEAVY
	if big["big"] > BetaBig.MAX_PLACED:
		return "At most %d big BETA" % BetaBig.MAX_PLACED
	if big["generator"] > MAX_GENERATORS:
		return "At most %d BETA generators" % MAX_GENERATORS
	for id in upd:
		if not upd[id] is Dictionary:
			return "%s: an update must be an object" % id
		var kind := String(add[id]["kind"]) if add.has(id) else String(id).get_slice(":", 0)
		if not KINDS.has(kind):
			return "No such item to change: %s" % id
		var e := _check_fields(kind, upd[id], false, add.has(id))
		if e != "":
			return "%s: %s" % [id, e]
	for id in rem:
		if not (id is String):
			return "\"remove\" lists ids"
	return ""


## Against the compiled stock mission: every id there and removable. "" or what's wrong.
static func check_targets(m: Dictionary, pl: Dictionary) -> String:
	var stock := {}
	for p in placeables(m):
		stock[p["id"]] = p
	var add: Dictionary = pl.get("add", {})
	for id in pl.get("update", {}):
		if not add.has(id) and not stock.has(id):
			return "%s isn't in this mission (a fresh seed can change what's there: fix the seed)" % id
	for id in pl.get("remove", []):
		if add.has(id):
			return "%s is one of yours: leave it out of add instead" % id
		if not stock.has(id):
			return "%s isn't in this mission" % id
		if bool(stock[id]["locked"]):
			return "%s is part of the mission's story: move it instead" % id
	var has_dir := ((m.get("story", {}) as Dictionary).get("director") is Dictionary)
	for id in add:
		if String(add[id]["kind"]) == "enemy_tsf" and own_tsfs(m):
			return "%s: this mission has enemy TSFs of its own. Put yours on another mission" % id
		if String(add[id]["kind"]) == "spawn" and not has_dir:
			return "%s: this map has no waves of its own: give it a wave set (WAVES)" % id  # (ASHFALL, SADO ISLAND: OpDirector; a reserve herd gets a director made for it, for_reserves)
	var pc := paces(m)
	for id in add:
		if String(add[id]["kind"]) == "spawn" and String(add[id].get("pace", "")) != "" and not pc.has(String(add[id]["pace"])):
			return "%s: this mission has no pace called %s" % [id, add[id]["pace"]]
	return ""


## INTERCEPT: a mission whose story is a fight with enemy TSFs of its own (TsfFight's one group, its beats waiting on it).
static func own_tsfs(m: Dictionary) -> bool:
	var tf = (m.get("story", {}) as Dictionary).get("tsf_fight")
	return tf is Dictionary and not tf.has("groups")


## Does this placed item give a TSF its rounds back?
static func rearms(it) -> bool:
	if not it is Dictionary:
		return false
	match str(it.get("kind", "")):
		"fcp":
			return true
		"farp":
			return str(it.get("service", "full")) != "none"
		"supply":
			return str(it.get("load", "rifles")) != "fuel"
	return false


## A defence position of the player's own, "op_<id>" to the events (Defences.lost_of).
static func _position(m: Dictionary, id, d: Dictionary) -> void:
	d["id"] = "op_" + String(id)
	if not m.get("defences") is Dictionary:
		# (the map's own standing line is built only when the mission brings no defences: main.gd. It stays, with yours.)
		var own = SortieGen._json("res://data/zones/%s.json" % String(m.get("zone", ""))).get("defences") if bool(m.get("zone_defences", true)) else null
		m["defences"] = (own as Dictionary).duplicate(true) if own is Dictionary else {}
	if not m["defences"].get("positions") is Array:
		m["defences"]["positions"] = []
	m["defences"]["positions"].append(d)


## No trees where a TSF is stood by the player (Terrain.apply_clearings: "trees": only if there are any).
static func clear_trees(m: Dictionary, at: Array, r: float) -> void:
	if not m.get("clearings") is Array:
		m["clearings"] = []
	m["clearings"].append({"c": [float(at[0]), float(at[1])], "r": r, "edge": 30.0, "seed": 5, "trees": true})


const ALLY_SPEED := [2, 34]  # m/s: a ground unit's "speed", never over its own top speed (a truck's, a jeep's, a rocket launcher's: its "road_speed")
const FLIGHT_SPEED := [60, 200]  # m/s: a TSF flight's, on a patrol or to an attack (OpFlights.SPEED if left out)
const TEXT_KEYS := ["kind", "type", "prefab", "orders", "mix", "pace", "target", "service", "load", "class", "beta"]


## Every field a placed item of this kind takes.
static func fields_of(kind: String) -> Array:
	var of := {"ally": ["kind", "type", "at", "count", "face", "orders", "reserve", "from", "route", "waits", "speed"], "herd": ["kind", "at", "count", "mix", "reserve", "spread", "tank", "lasers", "classes"] + CLASS_KEYS,
		"defence": ["kind", "prefab", "at", "facing"], "spawn": ["kind", "at", "pace"], "laser": ["kind", "at", "count", "asleep", "repeat_s", "height"], "heavy": ["kind", "at", "face", "repeat_s", "reserve"],
		"fort": ["kind", "at", "count", "face", "awake", "repeat_s", "reserve"], "fcp": ["kind", "at", "face"], "flight": ["kind", "at", "count", "face", "orders", "route", "target", "callsign", "speed"] + TsfFit.FIELDS,
		"respawn": ["kind", "at", "face"], "pod_drop": ["kind", "at"], "start": ["kind", "at", "face"],
		"farp": ["kind", "at", "face", "service"], "supply": ["kind", "at", "face", "load", "refill_s"],
		"enemy_tsf": ["kind", "at", "count", "class", "face", "orders", "route", "runs", "reserve", "loadout", "armour", "essential"],
		"big": ["kind", "at", "beta", "face", "asleep"],
		"generator": ["kind", "at", "count", "rate", "tank", "grappler", "warrior", "destroyer", "classes", "total", "off", "hole"]}
	of["herd"] = of["herd"] + OWN_HERD_KEYS
	return of.get(kind, []) + (["min_players"] if of.has(kind) and not kind in PLAYERS_ALWAYS else [])


static func _check_fields(kind: String, it: Dictionary, adding: bool, own := true) -> String:
	var need := {"ally": ["type", "at"], "herd": ["at", "count"], "defence": ["prefab", "at"], "spawn": ["at"], "laser": ["at", "count"], "heavy": ["at"], "fort": ["at"], "fcp": ["at"], "flight": ["at"], "respawn": ["at"], "enemy_tsf": ["at"], "pod_drop": ["at"], "start": ["at"], "farp": ["at"], "supply": ["at"], "big": ["beta", "at"], "generator": ["at", "count", "rate"]}
	if adding:
		for k in need[kind]:
			if not it.has(k):
				return "needs \"%s\"" % k
	var allowed := {kind: fields_of(kind)}
	for k in it:
		if not k in allowed[kind]:
			return "%s %s has no \"%s\"" % ["an" if kind in ["ally", "enemy_tsf"] else "a", kind, k]
		if k in TEXT_KEYS and not it[k] is String:
			return "\"%s\" must be text" % k
		if kind == "herd" and not own and k in OWN_HERD_KEYS:
			return "only your own herds take \"%s\" (the mission's own move with its story)" % k
		if k == "speed":
			var sr: Array = FLIGHT_SPEED if kind == "flight" else ALLY_SPEED
			if not own:
				return "only your own units take \"speed\""
			if not (it[k] is float or it[k] is int) or float(it[k]) < sr[0] or float(it[k]) > sr[1]:
				return "\"speed\" must be %d to %d (metres a second)" % sr
		if kind == "ally" and not own and (k in ["route", "waits"] or (k == "orders" and String(it[k]) == "convoy")):
			return "only your own units drive a route (the mission's own move with its story)"
		if k == "min_players":
			if not own:
				return "only your own units take \"min_players\""
			var me: String = load("res://scripts/custom_missions/player_scale.gd").check_min(it[k])
			if me != "":
				return me
		if kind in ["laser", "heavy", "fort"] and not own and k in STRAIN_OWN_KEYS:
			return "only your own take \"%s\"" % k
	if it.has("at"):
		var at = it["at"]
		if not (at is Array and at.size() == 2 and (at[0] is float or at[0] is int) and (at[1] is float or at[1] is int)):
			return "\"at\" must be [x, z] in metres"
		if absf(float(at[0])) >= MAP_HALF or absf(float(at[1])) >= MAP_HALF:
			return "\"at\" is off the map (within %d of the middle)" % MAP_HALF
	if it.has("from"):
		var fr = it["from"]
		if not (fr is Array and fr.size() == 2 and (fr[0] is float or fr[0] is int) and (fr[1] is float or fr[1] is int)) \
				or absf(float(fr[0])) >= MAP_HALF or absf(float(fr[1])) >= MAP_HALF:
			return "\"from\" must be [x, z] on the map"
	if it.has("type") and not ALLY_TYPES.has(String(it["type"])):
		return "no unit type %s (%s)" % [it["type"], ", ".join(ALLY_TYPES)]
	var ords: Array = HERD_ORDERS if kind == "herd" else (FLIGHT_ORDERS if kind == "flight" else (TSF_ORDERS if kind == "enemy_tsf" else ALLY_ORDERS))
	if kind == "flight" and it.has("count") and not ((it["count"] is int or it["count"] is float) and int(it["count"]) >= FLIGHT_COUNT[0] and int(it["count"]) <= FLIGHT_COUNT[1]):
		return "a flight is %d to %d TSFs" % FLIGHT_COUNT
	if it.has("class") and not TSF_CLASSES.has(String(it["class"])):
		return "no class %s (%s)" % [it["class"], ", ".join(TSF_CLASSES)]
	if it.has("callsign") and not (it["callsign"] is String and it["callsign"] != "" and OwnRadio.clean(it["callsign"], CALLSIGN_MAX) == it["callsign"]):
		return "\"callsign\" is a flight's name, %d letters at most" % CALLSIGN_MAX
	var fe := TsfFit.check(it)
	if fe != "":
		return fe
	if it.has("beta") and BetaBig.get_def(String(it["beta"])).is_empty():
		return "no big BETA called %s (%s)" % [String(it["beta"]).left(40), ", ".join(BetaBig.ids())]
	if it.has("target") and not it["target"] is String:
		return "\"target\" is the id of a herd of yours"
	if it.has("orders") and not ords.has(String(it["orders"])):
		return "no orders %s (%s)" % [it["orders"], ", ".join(ords)]
	if it.has("route"):
		var rt = it["route"]
		if not (rt is Array and rt.size() >= 1 and rt.size() <= MAX_ROUTE):
			return "\"route\" is a list of 1 to %d points, [[x, z], ...]" % MAX_ROUTE
		for q in rt:
			if not (q is Array and q.size() == 2 and (q[0] is float or q[0] is int) and (q[1] is float or q[1] is int)) \
					or absf(float(q[0])) >= MAP_HALF or absf(float(q[1])) >= MAP_HALF:
				return "each point of \"route\" is [x, z] on the map"
	if it.has("ramp"):
		var rp = it["ramp"]
		if not (rp is Dictionary and rp.keys().all(func(k): return k in ["add", "every", "max"]) and ["add", "every", "max"].all(func(k): return rp.get(k) is float or rp.get(k) is int)):
			return "\"ramp\" is {\"add\", \"every\", \"max\"}, three numbers"
		if int(rp["add"]) < RAMP_ADD[0] or int(rp["add"]) > RAMP_ADD[1]:
			return "a ramp's \"add\" is %d to %d BETA" % RAMP_ADD
		if float(rp["every"]) < RAMP_EVERY[0] or float(rp["every"]) > RAMP_EVERY[1]:
			return "a ramp's \"every\" is %d to %d seconds" % RAMP_EVERY
		if int(rp["max"]) > HERD_COUNT[1]:
			return "a ramp's \"max\" is at most %d BETA" % HERD_COUNT[1]
	if it.has("repeat_s") and not ((it["repeat_s"] is float or it["repeat_s"] is int) and float(it["repeat_s"]) >= REPEAT_S[0] and float(it["repeat_s"]) <= REPEAT_S[1]):
		return "\"repeat_s\" is %d to %d seconds" % REPEAT_S
	if it.has("height") and not _is_height(it["height"]):
		return "\"height\" is %d to %d metres above the ground (left out: it comes on the ground)" % BetaDrop.HEIGHT
	if it.has("service") and not FARP_SERVICE.has(String(it["service"])):
		return "no service %s (%s)" % [it["service"], ", ".join(FARP_SERVICE)]
	if it.has("load") and not SUPPLY_LOADS.has(String(it["load"])):
		return "no load %s (%s)" % [it["load"], ", ".join(SUPPLY_LOADS)]
	if it.has("refill_s") and not ((it["refill_s"] is float or it["refill_s"] is int) and float(it["refill_s"]) >= Resupply.REFILL_S[0] and float(it["refill_s"]) <= Resupply.REFILL_S[1]):
		return "\"refill_s\" is %d to %d seconds (left out: it's used once)" % Resupply.REFILL_S
	if it.has("prefab") and not DEFENCES.has(String(it["prefab"])):
		return "no defence %s" % it["prefab"]
	if it.has("mix") and not HERDS.has(String(it["mix"])):
		return "no herd mix %s (%s)" % [it["mix"], ", ".join(HERDS.keys())]
	if it.has("count"):
		var lim: Array = {"herd": HERD_COUNT, "laser": LASER_COUNT, "fort": FORT_COUNT, "generator": GEN_COUNT}.get(kind, ALLY_COUNT)
		if not (it["count"] is float or it["count"] is int) or int(it["count"]) < lim[0] or int(it["count"]) > lim[1]:
			return "count must be %d to %d" % lim
	for r in [["rate", GEN_RATE, "BETA a minute"], ["total", GEN_TOTAL, "BETA (left out: no end)"]]:
		if it.has(r[0]) and not ((it[r[0]] is float or it[r[0]] is int) and float(it[r[0]]) >= r[1][0] and float(it[r[0]]) <= r[1][1]):
			return "\"%s\" is %d to %d %s" % [r[0], r[1][0], r[1][1], r[2]]
	for k in ["face", "facing"]:
		if it.has(k) and not (it[k] is float or it[k] is int):
			return "\"%s\" must be degrees" % k
	for k in CLASS_KEYS:
		if it.has(k) and not ((it[k] is float or it[k] is int) and float(it[k]) >= 0.0 and float(it[k]) <= CLASS_MAX):
			return "\"%s\" is a share of the herd, 0 to %.1f" % [k, CLASS_MAX]
	var e := check_shares(it, "herd")
	if e == "" and it.has("classes"):  # (a mod's own BETA classes; the mission's own herd's mix isn't known here)
		e = BetaClasses.check(it["classes"], "herd", remix(GEN_MIX if kind == "generator" else HERDS.get(str(it.get("mix", "mixed")), HERDS["mixed"]), it) if adding else {}, int(it.get("lasers", 0)))
	if e != "":
		return e
	if it.has("lasers") and not ((it["lasers"] is float or it["lasers"] is int) and int(it["lasers"]) >= 0 and int(it["lasers"]) <= LASER_COUNT[1]):
		return "\"lasers\" is how many Laser-class go with the herd, 0 to %d" % LASER_COUNT[1]
	for k in ["awake", "asleep", "waits", "runs", "off", "hole"]:
		if it.has(k) and not it[k] is bool:
			return "\"%s\" must be true or false" % k
	if it.has("spread") and not ((it["spread"] is float or it["spread"] is int) and float(it["spread"]) >= SPREAD[0] and float(it["spread"]) <= SPREAD[1]):
		return "\"spread\" is %.1f to %.1f" % SPREAD
	if it.has("reserve") and not it["reserve"] is bool:
		return "\"reserve\" must be true or false"
	if it.has("pace") and not it["pace"] is String:
		return "\"pace\" must be a pace's name, or \"\" for all"
	return ""


static func _is_height(v) -> bool:
	return (v is float or v is int) and float(v) >= BetaDrop.HEIGHT[0] and float(v) <= BetaDrop.HEIGHT[1]


## A herd or Laser-class group with a "height": up there, drawn by nobody, till BetaDrop lets it fall. f: its formation.
static func _drops(m: Dictionary, id, it: Dictionary, f: Dictionary) -> void:
	if not it.has("height"):
		return
	if not m.get("op_drops") is Array:
		m["op_drops"] = []
	m["op_drops"].append({"group": "op_" + String(id), "height": float(it["height"]), "reserve": bool(it.get("reserve", false)), "asleep": bool(it.get("asleep", false))})
	f["asleep"] = true
	f.erase("wake_r")


## A whole herd's orders (its add with its update over it): an advancing herd needs a route, and only it has one. A flight's:
## a patrol needs its route, an attack its target, and only they have them.
static func _check_orders(it: Dictionary) -> String:
	if String(it.get("kind", "")) == "flight":
		var fo := String(it.get("orders", "hold"))
		if fo == "patrol" and not it.get("route") is Array:
			return "a patrolling flight needs a \"route\""
		if fo != "patrol" and it.has("route"):
			return "only a patrolling flight (\"orders\": \"patrol\") has a \"route\""
		if fo == "attack" and String(it.get("target", "")) == "":
			return "an attacking flight needs a \"target\": a herd of yours"
		if fo != "attack" and it.has("target"):
			return "only an attacking flight (\"orders\": \"attack\") has a \"target\""
		if it.has("speed") and not fo in ["patrol", "attack"]:
			return "only a flight on a patrol or an attack has a \"speed\""
		return ""
	if String(it.get("kind", "")) == "ally":
		var ao := String(it.get("orders", "hold"))
		if ao == "convoy" and not it.get("route") is Array:
			return "a convoy needs a \"route\""
		if it.has("route") and not ao in ["convoy", "patrol"]:
			return "only a convoy or a patrol has a \"route\""
		if it.has("route") and not DRIVERS.has(String(it.get("type", ""))):
			return "%s can't drive a route (%s)" % [it.get("type", ""), ", ".join(DRIVERS)]
		if ao != "convoy" and it.has("waits"):
			return "only a convoy (\"orders\": \"convoy\") \"waits\""
		if it.has("speed") and not DRIVERS.has(String(it.get("type", ""))):
			return "%s can't be given a \"speed\" (%s)" % [it.get("type", ""), ", ".join(DRIVERS)]
		return ""
	if String(it.get("kind", "")) == "enemy_tsf":
		var to := String(it.get("orders", "hold"))
		if to in ["patrol", "route"] and not it.get("route") is Array:
			return "a group of enemy TSFs with \"orders\": \"%s\" needs a \"route\"" % to
		if not to in ["patrol", "route"] and it.has("route"):
			return "only enemy TSFs on a patrol or a route have a \"route\""
		return ""
	if String(it.get("kind", "")) != "herd":
		return ""
	var o := String(it.get("orders", "wait"))
	if o == "advance" and not it.get("route") is Array:
		return "an advancing herd needs a \"route\""
	if o != "advance" and it.has("route"):
		return "only an advancing herd (\"orders\": \"advance\") has a \"route\""
	if it.get("ramp") is Dictionary and int(it["ramp"].get("max", 0)) <= int(it.get("count", 0)):
		return "a ramp's \"max\" must be more than the herd's \"count\""
	return ""


## A herd's or a wave's class shares (CLASS_KEYS, and "tank": 0 = no Tank-class, the others fill it): "" or what's wrong.
## what: "herd" / "wave", for the message.
static func check_shares(s: Dictionary, what: String) -> String:
	if s.has("tank") and not ((s["tank"] is float or s["tank"] is int) and float(s["tank"]) >= 0.0 and float(s["tank"]) <= 1.0):
		return "\"tank\" is a share of the %s, 0 to 1" % what
	var named := 0.0
	for k in CLASS_KEYS:
		if s.get(k) is float or s.get(k) is int:
			named += float(s[k])
	if not s.has("tank"):
		if named > 0.95:
			return "the Grappler-, Warrior- and Destroyer-class shares add up to more than the %s" % what
	elif float(s["tank"]) + named > 1.001:
		return "the class shares add up to more than the %s" % what
	elif float(s["tank"]) <= 0.0 and named <= 0.0 and CLASS_KEYS.all(func(k): return s.has(k)):
		return "a %s with no Tank-class needs another class in it" % what
	return ""


## The change, on the compiled mission (check_shape / check_targets have passed).
static func apply(m: Dictionary, pl: Dictionary) -> void:
	var stock := {}
	for p in placeables(m):
		stock[p["id"]] = p
	var add: Dictionary = pl.get("add", {})
	var upd: Dictionary = pl.get("update", {})
	var drop_def := {}
	for id in pl.get("remove", []):
		if not stock.has(id) or bool(stock[id]["locked"]):
			continue
		match String(stock[id]["kind"]):
			"ally":
				m["allies"] = (m["allies"] as Array).filter(func(a): return not (a is Dictionary and "ally:" + String(a.get("name", "")) == id))
			"herd":
				m["formations"][int(String(id).get_slice(":", 1))]["count"] = 0  # (left in its place: the indices stay the director's)
			"defence":
				drop_def[int(String(id).get_slice(":", 1))] = true
	for id in upd:
		if add.has(id) or not stock.has(id):
			continue
		var u: Dictionary = upd[id]
		match String(stock[id]["kind"]):
			"ally":
				for a in m["allies"]:
					if a is Dictionary and "ally:" + String(a.get("name", "")) == id:
						_ally_fields(a, u)
						a.erase("route")  # (moved: it drives straight to its new place, not the stock route's end)
			"herd":
				_herd_fields(m["formations"][int(String(id).get_slice(":", 1))], u)
			"defence":
				_defence_fields(m["defences"]["positions"][int(String(id).get_slice(":", 1))], u)
	if not drop_def.is_empty():
		var kept := []
		var pos: Array = m["defences"]["positions"]
		for i in pos.size():
			if not drop_def.has(i):
				kept.append(pos[i])
		m["defences"]["positions"] = kept
	var nest := 0
	for f in m.get("formations", []):
		nest = maxi(nest, int(f.get("nest", -1)) + 1)
	var extra := []  # (a herd's ramp formation, appended after it)
	for id in add:
		var it: Dictionary = (add[id] as Dictionary).duplicate(true)
		if upd.has(id):
			it.merge(upd[id], true)
		match String(it["kind"]):
			"ally":
				var a := {"name": "op_" + String(id), "type": String(it["type"]), "count": 1, "orders": "hold", "face": 0.0, "own": true}
				_ally_fields(a, it)
				if it.has("speed"):
					a["speed"] = float(it["speed"])  # (Allies: capped at its own top, a wheeled one's at its "road_speed")
				if a["type"] == "a10":
					a["spacing"] = A10_SPACING
					a["ammo_k"] = A10_AMMO_K
				if it.get("from") is Array:
					a["route"] = [[float(it["from"][0]), float(it["from"][1])]]  # (Allies: in column from there, then forms up at "at")
				if it.get("route") is Array:
					_drives(a, it)
				if bool(it.get("reserve", false)):
					if not m.get("allies_later") is Dictionary:
						m["allies_later"] = {}
					m["allies_later"]["op_" + String(id)] = [a]  # (StorySortie's "ally_spawn" brings it on)
				else:
					if not m.get("allies") is Array:
						m["allies"] = []
					m["allies"].append(a)
			"herd":
				var f := {"count": 40, "mix": HERDS["mixed"].duplicate(), "drift": 0.0, "dust": 1.0, "asleep": true, "nest": nest}
				_herd_fields(f, it)
				var ords := String(it.get("orders", "wait"))
				if not bool(it.get("reserve", false)) and ords != "wait":
					f["asleep"] = false  # (HOLDS / ADVANCES: up and seen from the start; OpHerds walks an advancing one's route)
				elif not bool(it.get("reserve", false)):
					f["wake_r"] = HERD_WAKE_R  # (WHEN DISTURBED: Swarm._wake_if_near; a reserve waits in the pool for its event)
				_drops(m, id, it, f)
				if ords != "wait" or it.has("ramp") or it.has("repeat_s"):
					if not m.get("op_herds") is Array:
						m["op_herds"] = []
					var oh := {"id": String(id), "group": "op_" + String(id), "orders": ords, "reserve": bool(it.get("reserve", false)),
						"at": [float(it["at"][0]), float(it["at"][1])], "count": int(f["count"])}
					if it.get("route") is Array:
						oh["route"] = (it["route"] as Array).map(func(q): return [float(q[0]), float(q[1])])
					if it.has("repeat_s"):
						oh["repeat_s"] = float(it["repeat_s"])
					if it.get("ramp") is Dictionary and int(it["ramp"]["max"]) > int(f["count"]):
						# (its growth: a second formation of the same mix, max - count strong, in a nest of its own (not the
						# herd's story group: its losses and "loss" events count the herd as placed), parked far out and stowed
						# at the start on every machine; OpHerds brings them up a few at a time)
						var ex := {"count": int(it["ramp"]["max"]) - int(f["count"]), "mix": (f["mix"] as Dictionary).duplicate(), "rx": f["rx"], "rz": f["rz"],
							"drift": 0.0, "dust": 1.0, "asleep": true, "nest": nest + 1}
						var pk := _park_far(m, it["at"])
						if f.has("classes"):
							ex["classes"] = (f["classes"] as Dictionary).duplicate()
						ex["wx"] = pk.x
						ex["z"] = pk.y
						extra.append(ex)
						oh["ramp"] = {"add": int(it["ramp"]["add"]), "every": float(it["ramp"]["every"]), "max": int(it["ramp"]["max"])}
						oh["extra_nest"] = nest + 1
					m["op_herds"].append(oh)
				if bool(it.get("reserve", false)):
					# (parked as the director's own are, far out past its point: WaveDirector.release brings it on)
					var dr: Dictionary = m["story"]["director"]
					var park := _park_far(m, it["at"])
					f["wx"] = park.x
					f["z"] = park.y
					if not dr.get("pool") is Array:
						dr["pool"] = []
					dr["pool"].append({"group": "op_" + String(id), "kind": "reserve_op_" + String(id), "d": 0, "tier": -1})
					if bool(m.get("_op_director_made", false)) and not it.has("orders"):
						# (a map with no line of its own: "it attacks" is at the flight. It walked to the middle of the map: a fresh agent's report, 2026-12-23)
						dr["pool"][-1]["chase"] = true
					if not dr.get("reserves") is Dictionary:
						dr["reserves"] = {}
					dr["reserves"]["op_" + String(id)] = [float(it["at"][0]), float(it["at"][1])]
				m["formations"].append(f)
				m["story"]["groups"]["op_" + String(id)] = nest  # (its own story group: the events' "wake" / "advance" / "unlurk")
				nest += 1
				for ex in extra:
					m["formations"].append(ex)
					nest += 1
				extra.clear()
			"generator":
				# (its herd is Generators.extra bigger than it keeps: those wait to come up. Not a story group: its dead come back)
				var keep := int(it["count"])
				var gr := clampf(sqrt(keep) * 9.0, 35.0, 160.0)
				var gf := {"wx": float(it["at"][0]), "z": float(it["at"][1]), "rx": gr, "rz": gr, "count": keep + Generators.extra(keep),
					"mix": remix(GEN_MIX, it), "drift": 0.0, "dust": 1.0, "asleep": false, "nest": nest}
				if it.has("classes"):
					gf["classes"] = (it["classes"] as Dictionary).duplicate()
				m["formations"].append(gf)
				if not m.get("op_generators") is Array:
					m["op_generators"] = []
				m["op_generators"].append({"id": String(id), "nest": nest, "at": [gf["wx"], gf["z"]], "keep": keep, "rate": float(it["rate"]),
					"total": int(it.get("total", 0)), "off": bool(it.get("off", false)), "hole": bool(it.get("hole", true))})
				nest += 1
			"defence":
				var d := {"prefab": String(it["prefab"]), "facing": 0.0}
				_defence_fields(d, it)
				_position(m, id, d)
			"spawn":
				if not m["story"].get("director") is Dictionary:
					continue  # (a map with no waves of its own, and MINIMUM PLAYERS kept every wave set away)
				var dr: Dictionary = m["story"]["director"]
				if not dr.get("spawns") is Array:
					dr["spawns"] = []
				dr["spawns"].append({"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])], "pace": String(it.get("pace", ""))})
			"laser":
				# (a formation of Laser-class alone, as the old builder's laser sites: Waves.configure)
				var n := clampi(int(it.get("count", 4)), LASER_COUNT[0], LASER_COUNT[1])
				var lf := {"wx": float(it["at"][0]), "z": float(it["at"][1]), "rx": 45.0, "rz": 45.0, "count": 0, "mix": {},
					"lasers": n, "laser_spread": 40.0 + 8.0 * n, "drift": 0.0, "asleep": bool(it.get("asleep", false)), "nest": nest}
				_drops(m, id, it, lf)
				m["formations"].append(lf)
				m["story"]["groups"]["op_" + String(id)] = nest  # (events: "wake")
				if it.has("repeat_s"):
					_strain(m, {"id": String(id), "unit": String(id), "kind": "laser", "nest": nest, "x": float(it["at"][0]), "z": float(it["at"][1]),
						"repeat_s": float(it["repeat_s"])})
				nest += 1
			"heavy":
				# (main_core._spawn_heavy_lasers: in the list's order on every machine; no "first": up from the start)
				var h := {"x": float(it["at"][0]), "z": float(it["at"][1]), "own": "%s#0" % id}  # (own: whose it is, for the events' "heavy:op_<id>")
				if it.has("face"):
					h["yaw"] = -float(it["face"])  # (a Godot yaw: 0 north, 90 west; "face" is the map's 0 north, 90 east)
				if it.has("repeat_s") or bool(it.get("reserve", false)):
					h["op"] = String(id)  # (OpStrains finds its body by this: main_core._spawn_heavy)
					var sh := h.duplicate()
					sh.merge({"id": String(id), "unit": String(id), "kind": "heavy", "repeat_s": float(it.get("repeat_s", 0.0)), "reserve": bool(it.get("reserve", false))})
					_strain(m, sh)
				if not bool(it.get("reserve", false)):
					if not m.get("heavy_lasers") is Array:
						m["heavy_lasers"] = []
					m["heavy_lasers"].append(h)
			"fort":
				# (main_core._spawn_forts: each its place in the list as its net id, the same on every machine; no "goal":
				# never one THE SEAWALL's "fort_go" sends; asleep: woken by a pilot within wake_r, FortClass's own)
				var n := clampi(int(it.get("count", 1)), FORT_COUNT[0], FORT_COUNT[1])
				var f := deg_to_rad(float(it.get("face", 0.0)))
				var side := Vector2(cos(f), sin(f))  # (to its right: "face" 0 is north, -z)
				if not m.get("forts") is Array:
					m["forts"] = []
				for k in n:
					var p := Vector2(float(it["at"][0]), float(it["at"][1])) + side * (float(k) - 0.5 * float(n - 1)) * FORT_GAP
					var fd := {"x": p.x, "z": p.y, "wake_r": 0.0 if bool(it.get("awake", false)) else FORT_WAKE_R, "own": "%s#%d" % [id, k]}  # (own: whose it is, for the events' "fort:op_<id>")
					if it.has("face"):
						fd["yaw"] = -float(it["face"])  # (none: toward the flight's start, main_core's own)
					if it.has("repeat_s") or bool(it.get("reserve", false)):
						fd["op"] = "%s#%d" % [id, k]  # (OpStrains finds its body by this: main_core._spawn_forts)
						var sf := fd.duplicate()
						sf.merge({"id": String(id), "unit": fd["op"], "kind": "fort", "repeat_s": float(it.get("repeat_s", 0.0)), "reserve": bool(it.get("reserve", false))})
						_strain(m, sf)
					if not bool(it.get("reserve", false)):
						m["forts"].append(fd)
			"big":
				# (BetaBig.spawn_all: each its place in the list as its net id, the same on every machine)
				var bb := {"class": String(it["beta"]), "at": [float(it["at"][0]), float(it["at"][1])], "wake_r": FORT_WAKE_R if bool(it.get("asleep", false)) else 0.0}
				if it.has("face"):
					bb["yaw"] = -float(it["face"])
				if BetaBig.is_fort(bb["class"]):
					bb["own"] = "%s#0" % id  # (whose it is, for the events' "fort:op_<id>")
				if not m.get("big_beta") is Array:
					m["big_beta"] = []
				m["big_beta"].append(bb)
			"fcp", "farp":
				# (OpRespawn: the bay's stand mark and which way the frame faces, every machine the same)
				var farp := String(it["kind"]) == "farp"
				if not m.get("fcp") is Array:
					m["fcp"] = []
				var ff := deg_to_rad(float(it.get("face", 0.0)))
				m["fcp"].append({"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])], "face": float(it.get("face", 0.0))})
				if farp:
					m["fcp"][-1].merge({"farp": true, "service": String(it.get("service", "full")) != "none"})
				_position(m, id, {"prefab": "ammo" if farp else "command", "at": [float(it["at"][0]) - sin(ff) * FCP_BACK, float(it["at"][1]) + cos(ff) * FCP_BACK],
					"facing": float(it.get("face", 0.0)), "hp": FCP_HP, "mast": not farp})
				clear_trees(m, it["at"], 45.0)
			"supply":
				# (Resupply: a container or fuel tank on the ground from the start, every machine the same)
				if not m.get("supply_pods") is Array:
					m["supply_pods"] = []
				var sp := {"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])], "face": float(it.get("face", 0.0)), "load": String(it.get("load", "rifles"))}
				if it.has("refill_s"):
					sp["refill_s"] = float(it["refill_s"])
				m["supply_pods"].append(sp)
				clear_trees(m, it["at"], 25.0)
			"respawn":
				# (OpRespawn: a bare respawn point, every machine the same)
				if not m.get("respawn_points") is Array:
					m["respawn_points"] = []
				m["respawn_points"].append({"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])], "face": float(it.get("face", 0.0))})
			"pod_drop":
				# (PodCarry.points: where a carried pod goes, every machine the same)
				if not m.get("pod_points") is Array:
					m["pod_points"] = []
				m["pod_points"].append({"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])]})
			"enemy_tsf":
				# (TsfFight's groups, each with its own slots in this order, the same on every machine: the host flies them)
				if not m["story"].get("tsf_fight") is Dictionary:
					m["story"]["tsf_fight"] = {"groups": []}
				var tg := {"id": "op_" + String(id), "at": [float(it["at"][0]), float(it["at"][1])], "count": int(it.get("count", 4)),
					"class": String(it.get("class", "PILOT")), "face": float(it.get("face", 0.0)), "orders": String(it.get("orders", "hold")),
					"runs": bool(it.get("runs", true)), "reserve": bool(it.get("reserve", false))}
				if it.get("route") is Array:
					tg["route"] = (it["route"] as Array).map(func(q): return [float(q[0]), float(q[1])])
				TsfFit.copy(it, tg)
				m["story"]["tsf_fight"]["groups"].append(tg)
			"flight":
				# (a friendly AI flight: scripts/op_flights.gd flies it, the same list on every machine)
				if not m.get("op_flights") is Array:
					m["op_flights"] = []
				var fl := {"id": String(id), "at": [float(it["at"][0]), float(it["at"][1])], "count": clampi(int(it.get("count", 4)), FLIGHT_COUNT[0], FLIGHT_COUNT[1]),
					"face": float(it.get("face", 0.0)), "orders": String(it.get("orders", "hold"))}
				if it.get("route") is Array:
					fl["route"] = (it["route"] as Array).map(func(q): return [float(q[0]), float(q[1])])
				if String(it.get("target", "")) != "":
					fl["target"] = "op_" + String(it["target"])  # (the herd's story group)
				TsfFit.copy(it, fl)
				if it.has("callsign"):
					fl["callsign"] = String(it["callsign"])
				if it.has("speed"):
					fl["speed"] = float(it["speed"])
				m["op_flights"].append(fl)
	LogBatch.out("OPERATION placed on %s: %d added, %d changed, %d removed" % [m.get("id", ""), add.size(), upd.size(), (pl.get("remove", []) as Array).size()])


## A unit's route in Allies' own words: its "route" driven first, then its place ("at"). A convoy starts where it's put (or comes in
## from its "from"), drives through its points and stops at the last, still in column.
static func _drives(a: Dictionary, it: Dictionary) -> void:
	var way: Array = []
	if it.get("from") is Array:
		way.append([float(it["from"][0]), float(it["from"][1])])
	way.append([float(it["at"][0]), float(it["at"][1])])
	for q in it["route"]:
		way.append([float(q[0]), float(q[1])])
	if String(it.get("orders", "hold")) == "patrol":
		a["route"] = way  # (round and round: Allies' "patrol")
		return
	var end: Array = way.pop_back()
	var last: Array = way.back()
	a["orders"] = "hold"
	a["route"] = way
	a["at"] = end
	a["formation"] = "column"
	a["face"] = rad_to_deg(atan2(-(end[0] - last[0]), -(end[1] - last[1])))
	if bool(it.get("waits", false)):
		a["waits"] = true


## A placed Laser-class group, Heavy Laser-class or Fort-class that comes again or arrives on an event (OpStrains).
static func _strain(m: Dictionary, e: Dictionary) -> void:
	if not m.get("op_strains") is Array:
		m["op_strains"] = []
	m["op_strains"].append(e)


## Far out past a point, off the playable map (14500 m out on its bearing from the middle): where a reserve herd is parked
## (the director's own are) and a ramp's stowed formation waits.
static func _park_far(m: Dictionary, at) -> Vector2:
	var out := Vector2(float(at[0]), float(at[1]))
	if out.length() < 1000.0:
		var dv: Array = (((m.get("story", {}) as Dictionary).get("director", {}) as Dictionary).get("dir", [0.0, -1.0]))
		out = Vector2(float(dv[0]), float(dv[1])) * 1000.0
	return (out.normalized() * 14500.0).clamp(Vector2(-14500.0, -14500.0), Vector2(14500.0, 14500.0))


## THE LIVE AI CAP (list item 42, moistbobo: "it places herds in ways that it reaches the AI cap pretty easily"): at most
## Swarm.MAX_ACTIVE BETA think one by one at once (a mission's pace may set less, "active_cap": THE SEAWALL's fight 200), and
## HUMAN_RESERVE of those places only go to BETA within HUMAN_CLOSE_R of a human. Past it the rest wait in the mass: the far
## fights (the army, the AI) stall first. The builder warns; the custom mission's ACTIVE BETA (ch: its changes) raises it.
static func live_cap(m: Dictionary, ch := {}) -> int:
	if Swarm.own_cap(ch) > 0:
		return Swarm.own_cap(ch)
	var cap := Swarm.MAX_ACTIVE
	for p in (((m.get("story", {}) as Dictionary).get("director", {}) as Dictionary).get("pace", {}) as Dictionary).values():
		if p is Dictionary and p.has("active_cap"):
			cap = mini(cap, int(p["active_cap"]))
	return cap


## Herds of the player's that would wake together with others (each within WAKE_LINK m of another, none held back by a
## time or an event), more BETA between them than live_cap: one line, or "". m: the stock mission (Variant.stock).
const WAKE_LINK := 1500.0
static func crowd_warning(m: Dictionary, pl: Dictionary, ch := {}) -> String:
	var gone: Array = pl.get("remove", [])
	var upd: Dictionary = pl.get("update", {})
	var herds := []
	for p in placeables(m):
		if String(p["kind"]) != "herd" or gone.has(p["id"]):
			continue
		var u: Dictionary = upd.get(p["id"], {})
		var at = u.get("at", p["at"])
		herds.append({"id": "", "at": Vector2(float(at[0]), float(at[1])), "n": int(u.get("count", p["count"]))})
	var add: Dictionary = pl.get("add", {})
	for id in add:
		var it: Dictionary = add[id]
		if not String(it.get("kind", "")) in ["herd", "laser", "generator"] or bool(it.get("reserve", false)) or not it.get("at") is Array:
			continue
		var n0 := maxi(int(it.get("count", 0)), int((it.get("ramp", {}) as Dictionary).get("max", 0)) if it.get("ramp") is Dictionary else 0)  # (a growing herd at its most)
		herds.append({"id": String(id), "at": Vector2(float(it["at"][0]), float(it["at"][1])), "n": n0 + int(it.get("lasers", 0))})
	var cap := live_cap(m, ch)
	for c in Waves.clusters(herds, WAKE_LINK):
		var mine := PackedStringArray()
		var n := 0
		for h in c:
			n += int(h["n"])
			if String(h["id"]) != "":
				mine.append(String(h["id"]))
		if c.size() > 1 and not mine.is_empty() and n > cap:
			return "%s%s (%d BETA) are close enough to wake together. Only %d BETA think at once, %d of them kept for BETA near the pilots; the rest wait in the mass. Spread them %d m or more apart, or hold some back (ATTACKS AT)." % [
				", ".join(mine), " and the mission's own herds near them" if mine.size() < c.size() else "", n, cap, Swarm.HUMAN_RESERVE, int(WAKE_LINK)]
	return ""


## Many Laser-class placed: what they cost, one line, or "" (the MISSION BUILDER's panel and op_audit's warnings).
static func laser_warning(pl: Dictionary) -> String:
	var n := 0
	for it in (pl.get("add", {}) as Dictionary).values():
		if it is Dictionary:
			n += int(it.get("count", 1)) if String(it.get("kind", "")) == "laser" else int(it.get("lasers", 0))
	return "" if n <= LASERS_LIGHT else "%d Laser-class placed. More than %d cost frame rate on every pilot's PC, near or far, and most on a weak one." % [n, LASERS_LIGHT]


static func _ally_fields(a: Dictionary, u: Dictionary) -> void:
	if u.has("type"):
		a["type"] = String(u["type"])
	if u.has("at"):
		a["at"] = [float(u["at"][0]), float(u["at"][1])]
	if u.has("count"):
		a["count"] = float(int(u["count"]))
	if u.has("face"):
		a["face"] = float(u["face"])
	if u.has("orders"):
		a["orders"] = String(u["orders"])


static func _herd_fields(f: Dictionary, u: Dictionary) -> void:
	if u.has("at"):
		f["wx"] = float(u["at"][0])
		f["z"] = float(u["at"][1])
	if u.has("count"):
		f["count"] = int(u["count"])
		var rx := clampf(sqrt(float(f["count"])) * 14.0, 45.0, 700.0)  # (the stock herds' extents for their sizes)
		f["rx"] = rx
		f["rz"] = maxf(45.0, rx * 0.6)
	if u.has("mix"):
		f["mix"] = (HERDS[String(u["mix"])] as Dictionary).duplicate()
	if u.has("tank") or CLASS_KEYS.any(func(k): return u.has(k)):
		f["mix"] = remix(f.get("mix", HERDS["mixed"]), u)
	if u.has("classes"):
		f["classes"] = (u["classes"] as Dictionary).duplicate()  # (Swarm._cls_plan)
	if not f.has("rx"):
		f["rx"] = 45.0
		f["rz"] = 45.0
	if u.has("spread"):
		f["rx"] = float(f["rx"]) * float(u["spread"])
		f["rz"] = float(f["rz"]) * float(u["spread"])
	if int(u.get("lasers", 0)) > 0:
		# (Laser-class with the herd, on top of its count, scattered over half its width; a formation with "lasers" isn't
		# spread out by the swarm's FORM_SPREAD, so the herd is made that much wider here: the same ground as without)
		f["lasers"] = int(u["lasers"])
		f["rx"] = float(f["rx"]) * Swarm.FORM_SPREAD
		f["rz"] = float(f["rz"]) * Swarm.FORM_SPREAD
		f["laser_spread"] = float(f["rx"]) * 0.5


## A swarm mix with the shares `u` sets ("grappler", "warrior", "destroyer"), the rest Tank-class. With "tank" (0-1: 0 none)
## the Tank-class share is set too, and the classes `u` doesn't name fill what's left (as the mix had them); the named ones
## scaled to fit if they can't.
static func remix(mix: Dictionary, u: Dictionary) -> Dictionary:
	var out := mix.duplicate()
	for k in CLASS_KEYS:
		if u.has(k):
			out[k] = float(u[k])
	if u.has("tank"):
		var t := clampf(float(u["tank"]), 0.0, 1.0)
		var named := 0.0
		var free := 0.0
		for k in out:
			if k != "tank":
				if u.has(k):
					named += float(out[k])
				else:
					free += float(out[k])
		var room := maxf(0.0, 1.0 - t - named)
		for k in out:
			if k != "tank" and not u.has(k):
				out[k] = float(out[k]) * room / free if free > 0.0 else 0.0
		var sum := 0.0
		for k in out:
			if k != "tank":
				sum += float(out[k])
		if sum > 0.0 and (sum > 1.0 - t or (t <= 0.0 and free <= 0.0)):
			for k in out:
				if k != "tank":
					out[k] = float(out[k]) * (1.0 - t) / sum  # (more named than there's room for; or none Tank-class and nothing else to fill it)
			sum = 1.0 - t
		out["tank"] = maxf(0.0, 1.0 - sum)  # (t, unless the classes left can't make up the rest: Tank-class does)
		return out
	var rest := 0.0
	for k in out:
		if k != "tank":
			rest += float(out[k])
	if rest > 1.0:
		for k in out:
			out[k] = float(out[k]) / rest
		rest = 1.0
	out["tank"] = maxf(0.0, 1.0 - rest)
	return out


static func _defence_fields(d: Dictionary, u: Dictionary) -> void:
	if u.has("prefab"):
		d["prefab"] = String(u["prefab"])
	if u.has("at"):
		d["at"] = [float(u["at"][0]), float(u["at"][1])]
	if u.has("facing"):
		d["facing"] = float(u["facing"])
		d.erase("front")


## Everything but the allies list itself: an ally named in it is one the story orders about.
static func _story_text(m: Dictionary) -> String:
	var t := ""
	for k in m:
		if k != "allies" and k != "formations":
			t += JSON.stringify(m[k])
	return t


static func _xz(at) -> Array:
	return [int(round(float(at[0]))), int(round(float(at[1])))]


static func _mix_name(mix) -> String:
	if not mix is Dictionary:
		return "mixed"
	var g := float(mix.get("grappler", 0.0))
	var d := float(mix.get("destroyer", 0.0))
	return "heavy" if g >= 0.22 or d >= 0.06 else ("mixed" if g >= 0.1 else "light")


# --- the events (scripts/story_events.gd): a doc's "events" list, checked against the same rules the story runs ---

const WHEN := ["t", "beat", "reached", "enter", "loss", "kills", "saved", "civ_dead", "arrive", "superior", "gates", "depth", "objectives", "key"]
const TUNNEL_WHEN := ["superior", "gates", "depth"]  # (a tunnel map's: BLACK MARROW, op_tunnels.gd)
const TUNNEL_DO := ["say", "urgent", "pilotsay", "objective", "music", "music_out", "packsay", "sound", "win", "lose", "surge", "obj_add", "obj_done", "obj_fail"]  # (what works with no open ground)
const COUNTS := ["t", "kills", "saved", "civ_dead", "loss", "arrive", "gates", "depth", "key"]  # (what a "show" row can count, or the key it waits for)
const KEYS := 4  # (the MISSION KEYs: KeyBinds "mission_key_1" on)
const WHO := ["player", "flight", "beta"]
## The cues an event may fire: the story's own, with what a placed mission can name. Voiced lines only from the mission's bank.
const DO := {"say": 1, "urgent": 1, "objective": 1, "wake": 1, "advance": 1, "release": 1, "ally_spawn": 1, "ally_order": 2, "supply_drop": 0,
	"barrage": 0, "bombers": 0, "alarm": 0, "music": 1, "music_out": 0, "win": 0, "lose": 0, "packsay": 2, "sound": 1, "waves": 2, "raise": 1, "mark": 1, "unmark": 0, "tsf_spawn": 1, "teleport": 2, "surge": 0,
	"obj_add": 1, "obj_done": 1, "obj_fail": 1, "pilotsay": 1}  # (obj_*: the mission's own objectives, objectives.gd)
const MARK_R := [50.0, 3000.0]
const MARK_LABEL := 24
const SHOW_MAX := 24  # letters of a "show" row's words
const EVENT_KEYS := ["id", "after", "when", "do", "every", "times", "show", "chance", "one_of"]
## CP's lines from INTERCEPT, for any mission with enemy TSFs in it (recorded with it, and naming no place).
const TSF_LINES := ["st_ic_cp_challenge", "st_ic_cp_weapons", "st_ic_cp_break", "st_ic_cp_clear", "st_ic_cp_second", "st_ic_cp_abort"]
## PLAY MUSIC's tracks (the Developer 2026-12-20: "a music track controller to play specific music tracks at certain mission stage
## triggers"): [path, name, from s, loop from s, loop to s, dB], each as the game's own stories play it (its loop and level);
## a loop to of 0 loops the whole track (StoryEvents.setup). An event's ["music", path(, from, loop from, loop to, dB)] is the
## story's own music cue: the track playing fades out under it, and ["music_out"(, s)] brings the mission's own music back.
const MUSIC := [
	["res://audio/music/running_out_of_time_1.mp3", "RUNNING OUT OF TIME", 0.0, 0.0, 162.5, 0.0],
	["res://audio/music/running_out_of_time_2.mp3", "RUNNING OUT OF TIME (II)", 2.78, 23.427, 115.735, 7.0],
	["res://audio/music/last_stand_1.mp3", "LAST STAND", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/last_stand_2.mp3", "LAST STAND (II)", 0.0, 99.98, 181.105, 3.0],
	["res://audio/music/brass_and_steel.mp3", "BRASS AND STEEL", 0.0, 0.0, 199.4, 0.0],
	["res://audio/music/break_the_heavens.mp3", "BREAK THE HEAVENS", 0.0, 0.0, 237.4, -2.0],
	["res://audio/music/were_going_under.mp3", "WE'RE GOING UNDER", 0.0, 0.0, 222.1, -1.0],
	["res://audio/music/decisive_final_hit.mp3", "DECISIVE FINAL HIT", 0.0, 0.0, 177.0, -2.4],
	["res://audio/music/ndiv_city_is_breached.mp3", "THE CITY IS BREACHED", 0.0, 0.0, 152.7, 0.0],
	["res://audio/music/burn_the_horizon_1.mp3", "BURN THE HORIZON", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/the_shore_is_burning_1.mp3", "THE SHORE IS BURNING", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/landfall.mp3", "LANDFALL", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/hl_dread.mp3", "DREAD", 0.0, 0.0, 111.0, 0.0],
	["res://audio/music/siege_pulse.mp3", "SIEGE PULSE", 0.0, 0.0, 0.0, -3.0],
	["res://audio/music/rescue_1.mp3", "RESCUE", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/rescue_2.mp3", "RESCUE (II)", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/le_poids_du_silence.mp3", "LE POIDS DU SILENCE", 0.0, 0.0, 0.0, 0.0],
	["res://audio/music/neverdieinvain2.mp3", "NEVER DIE IN VAIN", 0.0, 0.0, 0.0, 0.0],
	["res://audio/lounge_music/NDIV-Battle1.mp3", "BATTLE I", 0.0, 0.0, 0.0, 0.0],
	["res://audio/lounge_music/NDIV-Battle2.mp3", "BATTLE II", 0.0, 0.0, 0.0, 0.0],
	["res://audio/lounge_music/NDIV-Battle3.mp3", "BATTLE III", 0.0, 0.0, 171.4, 0.0],
	["res://audio/lounge_music/Phrygian_Assault.mp3", "PHRYGIAN ASSAULT", 0.0, 0.0, 0.0, 0.0],
]


## MUSIC's tracks this game has (an exported build can leave some out).
static func music() -> Array:
	var out: Array = MUSIC.filter(func(t): return ResourceLoader.exists(String(t[0])))
	for f in PackAudio.files():  # (the enabled mission packs' own audio: data/custom_missions/<mod id>/audio/)
		out.append([f[0], f[1], 0.0, 0.0, 0.0, 0.0])
	return out
const MAX_EVENTS := 128


## An event's values are what they should be before anything reads them: text where a name goes, numbers where a number does.
static func _event_types(e: Dictionary) -> String:
	if not e.get("id") is String or String(e["id"]) == "":
		return "Every event needs an id"
	var id := String(e["id"])
	if not e.get("after", []) is Array:
		return "%s: \"after\" is a list of event ids" % id
	var num := func(v) -> bool: return v is float or v is int
	for a in e.get("after", []):
		if not a is String:
			return "%s: \"after\" is a list of event ids" % id
	if e.has("times") and not (num.call(e["times"]) and float(e["times"]) >= 1.0):
		return "%s: \"times\" is a number, 1 or more" % id
	if e.has("chance") and not (num.call(e["chance"]) and float(e["chance"]) == floorf(float(e["chance"])) and float(e["chance"]) >= 1.0 and float(e["chance"]) <= 99.0):
		return "%s: \"chance\" is a whole number, 1 to 99 (in 100)" % id
	for k in ["show", "one_of"]:
		if e.has(k) and not (e[k] is String and String(e[k]).strip_edges() != "" and String(e[k]).length() <= SHOW_MAX):
			return "%s: \"%s\" is text, 1 to %d letters" % [id, k, SHOW_MAX]
	var w = e.get("when", {})
	if w is Dictionary:
		if w.has("superior") and not (w["superior"] is String and w["superior"] == "dead"):
			return "%s: \"superior\" must be \"dead\"" % id
		if w.has("objectives") and not (w["objectives"] is String and w["objectives"] == "done"):
			return "%s: \"objectives\" must be \"done\"" % id
		if w.has("key") and not (num.call(w["key"]) and float(w["key"]) == floorf(float(w["key"])) and float(w["key"]) >= 1.0 and float(w["key"]) <= KEYS):
			return "%s: \"key\" is a MISSION KEY's number, 1 to %d" % [id, KEYS]
		for k in ["t", "kills", "saved", "civ_dead", "gates", "depth"]:
			if w.has(k) and not (num.call(w[k]) and float(w[k]) >= 0.0):
				return "%s: \"%s\" must be a number, 0 or more" % [id, k]
		for k in ["beat", "reached"]:
			if w.has(k) and not w[k] is String:
				return "%s: \"%s\" must be a stage's id" % [id, k]
		if w.get("enter") is Dictionary:
			var en: Dictionary = w["enter"]
			if not en.get("who", "player") is String:
				return "%s: \"enter\" who is player, flight, beta or ally:<name>" % id
			if not (en.get("at") is Array and (en["at"] as Array).size() == 2 and num.call(en["at"][0]) and num.call(en["at"][1])):
				return "%s: \"enter\" needs \"at\": [x, z]" % id
			if en.has("r") and not (num.call(en["r"]) and float(en["r"]) > 0.0):
				return "%s: \"enter\" \"r\" is a distance in metres" % id
		if w.get("loss") is Dictionary and (not w["loss"].get("of", "") is String or not num.call(w["loss"].get("pct", 100.0))):
			return "%s: \"loss\" needs \"of\" (ally:<name>, group:<name>, post:<name>, fort:<name>, heavy:<name>, tsf:<name>, tsf or flight) and \"pct\"" % id
		if w.has("arrive") and not (w["arrive"] is Dictionary and w["arrive"].get("of", "") is String and num.call(w["arrive"].get("pct", 100.0)) \
				and float(w["arrive"].get("pct", 100.0)) >= 1.0 and float(w["arrive"].get("pct", 100.0)) <= 100.0):
			return "%s: \"arrive\" needs \"of\" (ally:op_<a convoy> or tsf:op_<enemy TSFs>) and \"pct\", 1 to 100" % id
	if e.get("do", []) is Array:
		for c in e.get("do", []):
			if c is Array and not c.is_empty() and DO.has(str(c[0])):
				for i in range(1, mini(int(DO[str(c[0])]), c.size() - 1) + 1):
					if not c[i] is String and not (str(c[0]) == "waves" and i == 2) and not (str(c[0]) == "mark" and c[i] is Array) and not (str(c[0]) == "teleport" and i == 2):
						return "%s: %s takes text, not %s" % [id, c[0], str(c[i])]
	return ""


## A tunnel map's conditions and actions are its own, and what needs open ground has no place there.
static func _tunnel_events(list: Array, m: Dictionary) -> String:
	var here: bool = m.get("tunnels") is Dictionary
	for e in list:
		var w: Dictionary = e.get("when", {})
		for k in w:
			if not String(k) in ["objectives", "key"] and here != (String(k) in TUNNEL_WHEN) and (not here or String(k) in ["saved", "civ_dead", "arrive"]):
				return "%s: \"%s\" %s" % [e["id"], k, "has nothing to count on a tunnel map" if here else "is for a tunnel map: BLACK MARROW"]
		if here and w.get("enter") is Dictionary and not String(w["enter"].get("who", "player")) in ["player", "flight"]:
			return "%s: on a tunnel map \"enter\" is for player or flight" % e["id"]
		if here and w.get("loss") is Dictionary and String(w["loss"].get("of", "")) != "flight":
			return "%s: on a tunnel map \"loss\" is for flight" % e["id"]
		for c in e.get("do", []):
			if here and not String(c[0]) in TUNNEL_DO:
				return "%s: %s needs open ground, and this map is all underground" % [e["id"], c[0]]
			if here and String(c[0]) == "surge" and not (m["tunnels"] as Dictionary).has("swarm"):
				return "%s: surge needs BETA in the tunnels (\"tunnel_beta\" is 0)" % e["id"]
			if not here and String(c[0]) == "surge":
				return "%s: surge is for a tunnel map: BLACK MARROW" % e["id"]
	return ""


## "" or what's wrong with an "events" list. m: the compiled mission (its lines, groups, beats and allies), or {} for the
## shape alone.
static func check_events(list, m: Dictionary, pl: Dictionary = {}) -> String:
	if not list is Array:
		return "\"events\" must be a list"
	if list.size() > MAX_EVENTS:
		return "At most %d events" % MAX_EVENTS
	var ids := {}
	for e in list:
		var te := _event_types(e) if e is Dictionary else "Every event needs an id"
		if te != "":
			return te
		var id := String(e["id"])
		if ids.has(id):
			return "Two events called %s" % id
		for k in e:
			if not k in EVENT_KEYS:
				return "%s: an event has no \"%s\"" % [id, k]
		for a in e.get("after", []):
			if not ids.has(String(a)):
				return "%s: \"after\" names %s, which must come earlier in the list" % [id, a]
		ids[id] = true
		var w = e.get("when", {})
		if not w is Dictionary:
			return "%s: \"when\" must be an object" % id
		for k in w:
			if not k in WHEN:
				return "%s: no condition \"%s\" (%s)" % [id, k, ", ".join(WHEN)]
		if w.get("enter") is Dictionary:
			var who := String(w["enter"].get("who", "player"))
			if not (who in WHO or who.begins_with("ally:") or who.begins_with("tsf:")):
				return "%s: \"enter\" who is player, flight, beta, ally:<name> or tsf:<name>" % id
			var at = w["enter"].get("at")
			if not (at is Array and at.size() == 2):
				return "%s: \"enter\" needs \"at\": [x, z]" % id
		elif w.has("enter"):
			return "%s: \"enter\" must be an object" % id
		if w.has("loss") and not (w["loss"] is Dictionary and String(w["loss"].get("of", "")) != ""):
			return "%s: \"loss\" needs \"of\" (ally:<name>, group:<name>, post:<name>, fort:<name>, heavy:<name>, tsf:<name>, tsf or flight) and \"pct\"" % id
		var acts = e.get("do", [])
		if not acts is Array or acts.is_empty():
			return "%s: \"do\" lists the cues it fires" % id
		for c in acts:
			if not (c is Array) or c.is_empty() or not DO.has(str(c[0])):
				return "%s: no action %s (%s)" % [id, str(c[0]) if c is Array and not c.is_empty() else str(c), ", ".join(DO.keys())]
			if c.size() - 1 < int(DO[String(c[0])]):
				return "%s: %s needs %d more" % [id, c[0], int(DO[String(c[0])]) - (c.size() - 1)]
		if e.has("every") and not ((e["every"] is float or e["every"] is int) and float(e["every"]) >= 5.0):
			return "%s: \"every\" is at least 5 seconds" % id
		if e.has("show") and not e.has("every") and not COUNTS.any(func(k): return w.has(k)):
			return "%s: \"show\" puts what it's waiting for on the HUD: its \"when\" needs one of %s" % [id, ", ".join(COUNTS)]
		if e.has("chance") and e.has("one_of"):
			return "%s: \"chance\" or \"one_of\", not both" % id
		for o in (list if e.has("one_of") else []):
			if o is Dictionary and str(o.get("one_of", "")) == String(e["one_of"]) and (e.get("after", []) as Array).has(o.get("id", "")):
				return "%s waits for %s, but only one of \"%s\" happens" % [id, o["id"], e["one_of"]]
	if m.is_empty():
		return ""
	var te := _tunnel_events(list, m)
	if te != "":
		return te
	var st: Dictionary = m.get("story", {})
	var beats := {}
	for b in st.get("beats", []):
		beats[String(b.get("id", ""))] = true
	var groups: Dictionary = st.get("groups", {})
	var allies := {}
	for a in m.get("allies", []):
		allies[String(a.get("name", ""))] = true
	groups = groups.duplicate()
	var posts := {}
	var tsfs := {}
	var forts := {}
	var heavies := {}
	var convoys := {}
	var gens := {}
	for id in (pl.get("add", {}) as Dictionary):
		if String(pl["add"][id].get("kind", "")) in ["fcp", "farp", "defence"]:
			posts["op_" + String(id)] = true
		if String(pl["add"][id].get("kind", "")) == "ally":
			allies["op_" + String(id)] = true
			if String(_whole(pl, id).get("orders", "")) == "convoy":
				convoys["op_" + String(id)] = true
		if String(pl["add"][id].get("kind", "")) == "enemy_tsf":
			tsfs["op_" + String(id)] = true
		if fort_like(_whole(pl, id)):
			forts["op_" + String(id)] = true
		if String(pl["add"][id].get("kind", "")) == "heavy":
			heavies["op_" + String(id)] = true
		if String(pl["add"][id].get("kind", "")) == "generator":
			gens["op_" + String(id)] = true
		if String(pl["add"][id].get("kind", "")) in ["herd", "laser"]:
			groups["op_" + String(id)] = -1
	var text := JSON.stringify(st)
	for e in list:
		var id := String(e["id"])
		var w: Dictionary = e.get("when", {})
		for k in ["beat", "reached"]:
			if w.has(k) and not beats.has(String(w[k])):
				return "%s: this mission has no beat %s" % [id, w[k]]
		var refs := []
		if w.get("enter") is Dictionary:
			refs.append(String(w["enter"].get("who", "")))
		if w.get("loss") is Dictionary:
			refs.append(String(w["loss"].get("of", "")))
		if w.get("arrive") is Dictionary:
			var ar := String(w["arrive"].get("of", ""))
			if not ((ar.begins_with("ally:") and convoys.has(ar.substr(5))) or (ar.begins_with("tsf:") and tsfs.has(ar.substr(4))) or (ar == "tsf" and not tsfs.is_empty())):
				return "%s: \"arrive\" is about a convoy of yours (ally:op_<its id>) or your enemy TSFs (tsf:op_<their id>), not %s" % [id, ar]
		for c in e["do"]:
			match String(c[0]):
				"wake", "advance":
					refs.append("group:" + String(c[1]))
				"ally_spawn":
					var aid := String(c[1]).trim_prefix("op_")
					if not String(c[1]).begins_with("op_") and (m.get("allies_later", {}) as Dictionary).has(String(c[1])):
						continue  # (one of the mission's own reserves, sooner than its story brings it: Variant._own_reserves_early)
					if not (pl.get("add", {}) as Dictionary).has(aid) or String(pl["add"][aid].get("kind", "")) != "ally" or not bool(pl["add"][aid].get("reserve", false)):
						return "%s: ally_spawn names a placed reserve unit (op_<its id>) or one of the mission's own reserves (%s), not %s" % [id, ", ".join((m.get("allies_later", {}) as Dictionary).keys()), c[1]]
				"waves":
					# (the operation's own waves, op_director.gd: one of its wave sets, or "mission" (the mission's own), on or off)
					if String(c[1]) != "mission" and not wave_sets(m).has(String(c[1])) and not gens.has(String(c[1])):
						return "%s: waves names one of your wave sets (%s), a BETA generator of yours (op_<its id>) or mission, not %s" % [id, ", ".join(PackedStringArray(wave_sets(m))), c[1]]
					if not str(c[2]) in ["on", "off"]:
						return "%s: waves is on or off, not %s" % [id, c[2]]
				"raise":
					# (a placed reserve Heavy Laser-class or Fort-class comes up: OpStrains.raise)
					var qid := String(c[1]).trim_prefix("op_")
					if not (pl.get("add", {}) as Dictionary).has(qid) or not String(pl["add"][qid].get("kind", "")) in ["heavy", "fort"] or not bool(pl["add"][qid].get("reserve", false)):
						return "%s: raise names a placed Heavy Laser-class or Fort-class that arrives later (op_<its id>), not %s" % [id, c[1]]
				"release":
					var rid := String(c[1]).trim_prefix("op_")
					if not (pl.get("add", {}) as Dictionary).has(rid) or String(pl["add"][rid].get("kind", "")) != "herd" or not bool(pl["add"][rid].get("reserve", false)):
						return "%s: release names a placed reserve herd (op_<its id>), not %s" % [id, c[1]]
				"teleport":
					# (one of the maker's own BETA groups, somewhere else: BetaDrop.teleport)
					var mid := String(c[1]).trim_prefix("op_")
					if not (pl.get("add", {}) as Dictionary).has(mid) or not String(pl["add"][mid].get("kind", "")) in ["herd", "laser"]:
						return "%s: teleport names a herd or Laser-class group of yours (op_<its id>), not %s" % [id, c[1]]
					if not (c[2] is Array and c[2].size() == 2 and (c[2] as Array).all(func(v): return (v is float or v is int) and absf(float(v)) < MAP_HALF)):
						return "%s: teleport's place is [x, z], within %d m of the map's middle" % [id, MAP_HALF]
					if c.size() > 3 and not _is_height(c[3]):
						return "%s: teleport's height is %d to %d metres above the ground (left out: on the ground)" % [id, BetaDrop.HEIGHT[0], BetaDrop.HEIGHT[1]]
				"tsf_spawn":
					var tid := String(c[1]).trim_prefix("op_")
					if not tsfs.has("op_" + tid) or not bool(_whole(pl, tid).get("reserve", false)):
						return "%s: tsf_spawn names enemy TSFs that arrive later (op_<their id>), not %s" % [id, c[1]]
				"ally_order":
					refs.append("ally:" + String(c[1]))
					if c.size() > 2 and str(c[2]) in ["drive", "stop"] and not convoys.has(String(c[1])):
						return "%s: only a convoy of yours is told to %s, not %s" % [id, c[2], c[1]]
				"music":
					if PackAudio.valid_path(c[1]):
						continue  # (a mission pack's own file: with no pack, no music, never an error)
					if not str(c[1]).begins_with("res://audio/") or str(c[1]).contains("..") or not ResourceLoader.exists(str(c[1])):
						return "%s: no music track %s (%s)" % [id, c[1], ", ".join(PackedStringArray(music().map(func(t): return String(t[0]))))]
				"packsay":
					if String(c[1]).strip_edges() == "" or String(c[2]).strip_edges() == "" or String(c[2]).length() > PackAudio.CAPTION_MAX:
						return "%s: packsay needs a speaker and a caption of at most %d letters" % [id, PackAudio.CAPTION_MAX]
					var oe := PackAudio.OwnRadio.check_line(c)
					if oe != "":
						return "%s: %s" % [id, oe]
					if c.size() > 3 and String(c[3]) != "" and PackAudio.OwnRadio.sound_of(c) == "" and not PackAudio.valid_path(c[3]):
						return "%s: packsay's clip is res://data/custom_missions/<mod id>/audio/<file>.ogg, .mp3 or .wav, not %s" % [id, c[3]]
				"sound":
					if not PackAudio.valid_path(c[1]):
						return "%s: sound's clip is res://data/custom_missions/<mod id>/audio/<file>.ogg, .mp3 or .wav, not %s" % [id, c[1]]
					if c.size() > 2 and not (c[2] is String or (c[2] is Array and c[2].size() == 2)):
						return "%s: sound's place is a point name or [x, z]" % id
				"objective":
					# (a place after the words: the marker goes there with them)
					if c.size() > 2 and c[2] is Array:
						if not (c[2].size() == 2 and (c[2] as Array).all(func(v): return (v is float or v is int) and absf(float(v)) <= 13000.0)):
							return "%s: objective's place is [x, z], within 13000 m of the map's middle" % id
						if c.size() > 3 and not ((c[3] is float or c[3] is int) and float(c[3]) >= MARK_R[0] and float(c[3]) <= MARK_R[1]):
							return "%s: objective's ring is %d to %d m" % [id, int(MARK_R[0]), int(MARK_R[1])]
					elif c.size() > 2 and not c.slice(2).all(func(v): return v is String):
						return "%s: after its words, objective takes a place [x, z] and its ring, or a second line and a note as text" % id
				"mark":
					# (a waypoint on the pilots' HUDs and maps: StoryEvents)
					if c[1] is Array:
						if not (c[1].size() == 2 and (c[1] as Array).all(func(v): return (v is float or v is int) and absf(float(v)) <= 13000.0)):
							return "%s: mark's place is [x, z], within 13000 m of the map's middle" % id
					elif str(c[1]).begins_with("ally:"):
						refs.append(str(c[1]))  # (the mark goes with it)
					elif not (st.get("points", {}) as Dictionary).has(str(c[1])):
						return "%s: mark's place is [x, z], a unit of yours (ally:op_<its id>) or one of this mission's places, not %s" % [id, c[1]]
					if c.size() > 2 and (not c[2] is String or String(c[2]).length() > MARK_LABEL):
						return "%s: mark's name is at most %d letters" % [id, MARK_LABEL]
					if c.size() > 3 and not ((c[3] is float or c[3] is int) and float(c[3]) >= MARK_R[0] and float(c[3]) <= MARK_R[1]):
						return "%s: mark's ring is %d to %d m" % [id, int(MARK_R[0]), int(MARK_R[1])]
				"pilotsay":
					if not PilotSays.lines().has(String(c[1])):
						return "%s: pilotsay has no line %s (%s)" % [id, c[1], ", ".join(PackedStringArray(PilotSays.lines().keys()))]
				"say", "urgent":
					if not text.contains("\"%s\"" % String(c[1])) and not _op_lines().has(String(c[1])) and Radio.grid_line(String(c[1])).is_empty() \
							and not (String(c[1]) in TSF_LINES and not tsfs.is_empty()):
						return "%s: %s isn't one of this mission's voiced lines" % [id, c[1]]
		for r in refs:
			if r.begins_with("ally:") and not allies.has(r.substr(5)):
				return "%s: no allied unit %s" % [id, r.substr(5)]
			if r.begins_with("group:") and not groups.has(r.substr(6)):
				return "%s: no BETA group %s" % [id, r.substr(6)]
			if r.begins_with("post:") and not posts.has(r.substr(5)):
				return "%s: no command post or defence of yours called %s" % [id, r.substr(5)]
			if r.begins_with("fort:") and not forts.has(r.substr(5)):
				return "%s: no Fort-class of yours called %s" % [id, r.substr(5)]
			if r.begins_with("heavy:") and not heavies.has(r.substr(6)):
				return "%s: no Heavy Laser-class of yours called %s" % [id, r.substr(6)]
			if r.begins_with("tsf:") and not tsfs.has(r.substr(4)):
				return "%s: no enemy TSFs of yours called %s" % [id, r.substr(4)]
			if r == "tsf" and tsfs.is_empty():
				return "%s: there are no enemy TSFs of yours on the map" % id
	return ""


## Can events and markers name it as "fort:op_<id>"? A Fort-class, or a BIG BETA that is one (the Fort-Laser).
static func fort_like(it: Dictionary) -> bool:
	var kind := String(it.get("kind", ""))
	return kind == "fort" or (kind == "big" and BetaBig.is_fort(String(it.get("beta", ""))))


## A placed item as it stands: its add with its update over it.
static func _whole(pl: Dictionary, id) -> Dictionary:
	var it: Dictionary = (pl["add"][id] as Dictionary).duplicate()
	if pl.get("update") is Dictionary and pl["update"].get(id) is Dictionary:
		it.merge(pl["update"][id], true)
	return it


## The generic CP lines any operation may use (data/radio_lines_operations.json), recorded ones only.
static var _op_line_ids := {}
static func _op_lines() -> Dictionary:
	if _op_line_ids.is_empty():
		var d = Mods.read_json("res://data/radio_lines_operations.json") if FileAccess.file_exists("res://data/radio_lines_operations.json") else null
		if d is Dictionary:
			for k in (d.get("lines", {}) as Dictionary):
				if d["lines"][k] is Dictionary and not bool(d["lines"][k].get("_unrecorded", false)):
					_op_line_ids[String(k)] = true
	return _op_line_ids
