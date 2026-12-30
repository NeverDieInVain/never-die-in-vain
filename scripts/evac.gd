class_name Evac
extends Node3D
## REFUGEE EXTRACTION's evacuation (docs/sortie_modules.md): the town, its people and the ways out,
## run under the sortie's story beats (scripts/story_sortie.gd hands it the mission's "evac" block,
## its cues and its exits). Every civilian is counted: IN TOWN (still in their streets), WAITING at
## the muster (the bus station / Minato's quay), ON THE ROAD (aboard a convoy), OUT (past the exit,
## behind the army's line), KILLED, LEFT BEHIND (the town given up with them still in it).
##
##   CROWDS: clumps of 40-120 walk from the districts to the muster (EvacCrowd draws them, k people
##     a figure); they run from BETA close by; each clump and the waiting crowd is a registered
##     target (Allies' registry: the BETA hunt them as they hunt the army) whose hits kill people.
##   CONVOYS: buses and army trucks (Allies vehicles, "bus" / "truck") parked in the lot on the road
##     out; each leaves on its time with whoever's waiting (up to its seats) and drives the route to
##     the exit (a bridge down: the detour). A vehicle destroyed kills everyone aboard. The last
##     convoy (evac_last) waits for the stragglers and takes everyone left, standing room only.
##   SHIPS (Minato): three ships at the quay take whoever's on it when they cast off (evac_ships).
##   BY SEA (cfg "by": "sea": the coast's port, the Developer 2026-10-22: "the refugee mission by the coast
##     is nonsensical, there is a bus exporting people, but also the ship ... they should just go by ship"):
##     no convoys at all. The crowds walk from the town down to the quay (the muster); ship after ship comes
##     alongside its berth, takes them up the gangways (SEA_BOARD people a second a ship, none while BETA
##     are on the quay), backs off and sails; past SEA_OUT_R m out they're OUT. The flight holds the streets
##     to the quay and the quay. The last call (evac_last "ships") and evac_ships are the last ships' sailing.
##   SECTORS: each way in, the square and the road are watched once a second: contact, then
##     BREAKING (BETA in among the houses): evacuation control calls it, the HUD flashes it, and
##     the beats' "evac_hot" waypoint goes to the worst one.
##
## Cues (StorySortie forwards): evac_start, evac_cam <muster|town|...> label status, evac_alerts on,
## evac_breakdown, evac_bridge [group cap], evac_trapped, evac_last ["ships"], evac_ships, evac_follow on,
## evac_close, evac_abandon, spot_road, evac_verdict[_bd|_tr|_last|_ships]; lines said only when
## they're true: evac_calm line r (nothing awake within r of the town), evac_left_say line (anyone
## left behind), evac_boarding_say line (the last convoy still loading).
## Untils: evac_released frac, evac_t s, convoy_rolling, convoy_out, ships_out, trapped_done,
## breakdown_done, town_empty.
## Multiplayer: the host runs it all; clients get the counts, the crowds and the ships once a second
## (Net.sortie_ev "evac") and the moments ("evac_fx": lines, insets, the bridge, the horn); the
## vehicles are Allies' (their own state stream). Game.sortie_live / Game.sortie_outcome hold the
## facts for other systems (the generated pilots' banter, the records).

const NET_EVERY := 1.0
const OUT_R := 75.0
const CLUMP_MIN := 40
const CLUMP_MAX := 120
## (REFUGEE v3, the Developer 2026-10-23: "they are just too slow and take forever to board": the town's people hurry
## (a brisk 3.3 m/s, 2.4 before), a panicked run 5.8 (4.8))
const WALK := 3.3
const RUN := 5.8
const FLEE_R := 150.0
## A crowd this far from you (and not in the zoom inset) is stepped every CROWD_FAR_EVERY ticks with the time gathered: the
## same walk, a few metres at a time where nobody sees it. ~70 crowds a tick were ~0.6 ms in THE SEAWALL's large town (perf pass
## 2026-12-04). One with BETA clinging, or fleeing, keeps every tick.
const CROWD_FAR := 500.0
const CROWD_FAR_EVERY := 3
const CROWD_MID := 200.0
const LOT_ROW := 15.0
## People killed by one BETA blow on a crowd (fractions add up per crowd): a Soldier-class bite is
## one person every few bites (the crowd scatters from it), a claw several, a trample a score.
## "tank": a Tank-class's leap in among them, every 8 s or so (LEAP_CD): as many as it used to gnaw in that time.
const HIT_PEOPLE := {"warrior": 0.35, "tank": 4.0, "grappler": 4.0, "destroyer": 14.0, "destroyer_clip": 3.0, "ram": 2.0, "gnaw": 0.5, "fort": 5.0}

## The registry's view of a crowd (Allies.register: duck-typed like a vehicle).
class Crowd extends RefCounted:
	var slot := 0
	var pos := Vector3.ZERO
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := true
	var radius := 9.0
	var exposed := false
	var people := true  # (no hull: a Tank-class's leap lands among them and bites, it doesn't hold on: Swarm._fly)
	var ev
	var c: Dictionary

	func ally_hit(_part: String, amount: float, kind: String) -> void:
		ev._crowd_hit(c, amount, kind)

	func ally_latched(count: int) -> void:
		ev._touch(c)
		c["latched"] = count


var s  # Story
var m  # main.gd
var cfg: Dictionary
var authority := true
var crowd: EvacCrowd
var cam: EventCam
var net: ArmyNet = null  # the civilians, faint under the radio
## REFUGEE v3 (scripts/evac_pressure.gd): the lulls, the events, the screams, the ship killer.
var pressure: EvacPressure = null
var stops: EvacStops = null  # (THE SEAWALL: shelter -> bus stop -> bus, cfg "stops": scripts/evac_stops.gd)
var traffic: CivTraffic = null  # (REFUGEE (NEW)'s fleeing cars: cfg "traffic", scripts/civ_traffic.gd)
var voices: TownVoices = null  # (REFUGEE (NEW)'s megaphone and crowd voices: cfg "voices", scripts/town_voices.gd)

var town_name := "THE TOWN"
var total := 0
var saved := 0
var dead := 0
var left := 0
var in_town := 0
var waiting := 0
var released := 0  # people who've left in a vehicle or a ship
var k := 1  # people per figure
var duration := 450.0
var clock := -1.0
var complete := false
var abandoned := false
var closed := false
var held := false  # (the town was held: whoever was still in it as the evacuation closed is safe, not left behind; every machine, by its own cue)

var routes := {}  # name -> PackedVector3Array (on the ground): the roads out as driven (EvacPaths.route)
var paths: EvacPaths  # the town's ground plan: where people walk and buses drive (scripts/evac_paths.gd)
var layout := {}  # EvacPaths.plan: the square, the queue, the districts, the truck
var route_now := "main"
var exit_pt := Vector3.ZERO
var muster := Vector3.ZERO
var lot := Vector3.ZERO
var centre := Vector3.ZERO
var districts: Array = []
var axes := {}  # name -> {to: Vector3, from: Vector3, name, side}
var convoys: Array = []
var clumps: Array = []  # every crowd (the muster's is clumps[0])
var ships: Array = []
var by_sea := false  # (cfg "by": "sea": ship after ship from the quay, no convoys: see BY SEA above)
var corridor := PackedVector3Array()  # (by sea: the way down from the town to the quay, on foot)
var _next_clump_id := 1
var _release_acc := 0.0
var _rate := 0.0
var _walk_k := 1.0  # (the grade's / town's crowd pace: walk_k)
var _sea_board_k := 1.0  # (by sea: the grade's / town's gangway pace, board_k)
var _early_go := true  # (by road: the next convoy goes as soon as it's full, the grade's early_go)
var _next_size := 60
var _rng := RandomNumberGenerator.new()

var alerts_on := false
var alert_text := ""
var alert_t := -100.0
var _sectors: Array = []  # {name, at, side, level, said_t, burned}
var _sector_t := 0.0
var _hot := Vector3.ZERO
var _say_t := {}  # line group -> mission t last said
var _line_t := {}  # evac line id -> mission t last said (a group's next take: never the one just said)
const URGENT_REPEAT := 45.0  # s: an urgent call's same words again no sooner (the square called by two groups 4 s apart)
var _sayq_t := -1.0  # (the frame of the last line put at the head of the story's queue, and how many: lines said
var _sayq_n := 0  # together keep their order: "the north's breaking!" before the SL's "on me, we plug it!")
var _first_said := false  # (the first convoy's departure: evacuation control and its driver say it)
var _net_t := 0.0
var _check_t := 0.0
var _smoke_t := 0.0
var _road_watch := -1.0
var _follow := false
var _last_called := false
var _last_t := -1.0
var _last_mode := ""  # "convoy" | "ships"
var _last_rolling := false
var _last_out := false
var _last_fate := ""  # out | lost | none
var bd := {}  # the breakdown: {cv, pt, state: armed|broken|fixed|lost|none, left}
var trapped := {}  # {c, state: trapped|out|dead|none, clear_t}
var _ships_state := ""  # "" | sailing | out
var _ships_t := 0.0
var _bridge_idx := -1
var _army: Array = []  # [units, at, name, overrun]
var _siren: AudioStreamPlayer3D = null
var _horn: AudioStreamPlayer3D = null
var _crowd_snd: AudioStreamPlayer3D = null
var _scatter_cd := 0.0  # the square's crowd, louder the more are waiting
var _log := true
var _first_hit := {}  # convoy id -> true (its first loss has been shown)
# Vehicles burning in the lot, grouped: the first LOT_ALERT_SINGLE losses of a spell are alerts of their own, the
# rest within LOT_FOLD_WINDOW of each other fold into one "LOT OVERRUN" alert whose count updates (at most one
# alert per LOT_FOLD_GAP; the host's alert text is what clients get, so the wire is unchanged).
const LOT_ALERT_SINGLE := 2
const LOT_FOLD_WINDOW := 20.0
const LOT_FOLD_GAP := 8.0
var _lot_lost := 0
var _lot_last_t := -100.0
var _lot_shown := 0
var _lot_shown_t := -100.0
var _muster_hit_t := -100.0
var _crowd_hit_t := -100.0
var _half_said := false
var _lost_convoys := 0
var _out_convoys := 0
## Every convoy gone (burned in the lot or on the road) with people still to go and nothing left to take
## them: nothing left to hold for. StorySortie sends the flight home on it (the pack's rtb_lost: the
## withdrawal, FAILURE - WITHDRAWN "THE CONVOYS WERE LOST"). Clients: the host's word ("la").
var lost_all := false
var _no_transport := false  # (the last call found nothing queued to put anyone on)
var _ships_exit := false  # (the exit is the ships: they're a way out until they've sailed)
var _burn_at := -1.0  # (tests, --evac-burn-at=<mission s> | <beat>:<s into it>: every convoy vehicle not yet out burns then)
var _burn_beat := ""
## The army's ammunition truck at the lot: land beside it to rearm (the AI flight cycles through it
## too). Lose it and nobody rearms: one more thing the BETA can take.
var ammo_truck = null
## The evacuation PLAIN (cfg "plain": THE SEAWALL, the Developer 2026-11-04 "remove refugee leftovers"): the people, the
## convoys, the crowds and the ledger only; no ammunition truck, no convoy escort, no sector calls, no road watch, no
## defend detours, no pair sent on town jobs, no square / lot / exit marks.
var plain := false
var _rearm_t := 0.0
var _rearm_cd := 0.0
var _ai_rearm_t := 0.0
var _ace := "--sortie-ace" in OS.get_cmdline_user_args()
const REARM_R := 40.0
const REARM_S := 5.0
const REARM_CD := 45.0
## Low on rounds (a share of a load): the truck's holo marker comes up, the minimap's crate blinks,
## and the first time anyone in the flight gets this low the SL (or CP) tells them where it is.
const LOW_AMMO := 0.4
const REMIND_AT := 0.35
var _ammo_holo: WaypointMarker = null
var _truck_reminded := false
var _low_chk_t := 0.0


static var live: Evac = null  # (this mission's: TargetId marks its crowds)


func setup(story, p_cfg: Dictionary) -> void:
	live = self
	s = story
	m = story.m
	cfg = p_cfg
	name = "Evac"
	authority = Net.is_host()
	_rng.seed = hash(str(cfg.get("c", [])) + str(m.mission_data.get("sortie_roll", {}).get("seed", 0)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--evac-attack-at="):
			_attack_at = float(a.substr(17))
	var kn: Dictionary = cfg.get("knobs", {})
	town_name =String(cfg.get("name", "THE TOWN"))
	total = roundi(float(cfg.get("civilians", 1500)) * float(kn.get("civ_k", 1.0)))
	duration = float(cfg.get("duration", 450.0)) * float(kn.get("time_k", 1.0))
	k = maxi(1, ceili(float(total) / float(cfg.get("fig_budget", 760))))
	exit_pt = _v3(cfg.get("exit", [0, 0]))
	centre = _v3(cfg.get("c", [0, 0]))
	# The town on its real ground (the props: footprints, trees, the streets): the square where it's
	# open, the roads out round the buildings and along the roads, the queue on the road out, the
	# districts' streets. Same zone, same plan on every machine.
	var t_plan := Time.get_ticks_msec()
	by_sea = String(cfg.get("by", "")) == "sea"
	paths = EvacPaths.new()
	var ckey := _cache_key()
	var cached := BuildCache.fetch("evac", ckey) if ckey != "" else {}
	if not cached.is_empty():  # (the grids, the plan and the ways from a load before: the same as worked out here)
		paths.restore(Game.props, cached["grid"])
		layout = cached["layout"]
	elif by_sea:
		paths.build(Game.props, Vector2(centre.x, centre.z), plan_half(cfg))
		# (no roads out to plan: the one "route" is the lot's short way down to the quay, for the plan's sake;
		# the corridor (the way the people walk, town to quay) is what the flight holds and the maps show)
		var sea_cfg := cfg.duplicate()
		sea_cfg["routes"] = {"main": [cfg.get("lot", cfg["c"]), cfg.get("muster", cfg["c"])]}
		layout = paths.plan(sea_cfg, 0, 1)
	else:
		paths.build(Game.props, Vector2(centre.x, centre.z), plan_half(cfg))
		layout = paths.plan(cfg, _convoy_count(), (cfg.get("mix", ["bus", "bus", "evac_truck"]) as Array).size())
	muster = _g(layout["muster"])
	lot = _g(layout["lot"])
	for rn in layout["routes"]:
		var pts := PackedVector3Array()
		for q in layout["routes"][rn]:
			pts.append(_g(q))
		routes[rn] = pts
	for d in layout["districts"]:
		districts.append(_g(d))
	if by_sea:
		for q in paths.walk_path(Vector2(centre.x, centre.z), layout["muster"]):
			corridor.append(_g(q))
		routes["main"] = corridor  # (the Destroyer-class watch, the element's maps: the way to the quay is the "road" here)
	var stops_on := bool(cfg.get("stops", false))
	if not stops_on:
		paths.drive = null  # (the roads are planned: only the crowds' grid is kept; by bus stop it's dropped once the stops' routes are)
	if not cached.is_empty():
		_town_paths = cached["town"]
	else:
		if not stops_on:
			_town_paths_build()  # (by bus stop nobody walks to the square)
		if ckey != "":
			BuildCache.store("evac", ckey, {"grid": paths.pack(), "layout": layout, "town": _town_paths})
	if _log:
		LogBatch.out("EVAC plan: %s grids %d ms, plan %d ms (%d x %d cells); square (%.0f, %.0f) %.0f m open, routes %s" % [town_name, paths.build_ms,
			Time.get_ticks_msec() - t_plan - paths.build_ms, paths.n, paths.n, muster.x, muster.z, paths.clearance(layout["muster"], false),
			", ".join(routes.keys().map(func(rn): return "%s %d pts" % [rn, (routes[rn] as PackedVector3Array).size()]))])
	for ax in cfg.get("axes", {}):
		var a: Dictionary = cfg["axes"][ax]
		axes[ax] = {"to": _v3(a["to"]), "from": _v3(a["from"]), "name": String(a.get("name", ax)), "side": String(a.get("side", "N"))}
	crowd = EvacCrowd.new()
	add_child(crowd)
	cam = EventCam.new()
	add_child(cam)
	cam.setup(s)
	# (the grade's knobs, a town's own over them (SortieGen: "grade_knobs"): waiting0 the share already at the
	# square when the flight arrives, release_k the share of the evacuation's length the town empties over,
	# walk_k how fast its crowds walk to the square)
	waiting = roundi(total * float(kn.get("waiting0", cfg.get("waiting0", 0.2))))
	in_town = total - waiting
	shelter_on = bool(cfg.get("shelters", false))
	_shelter_run = float(cfg.get("shelter_run", RUN))
	_shelter_out_s = float(cfg.get("shelter_out_s", SHELTER_OUT_S))
	if shelter_on:
		_shelters_build()
	_rate = float(in_town) / maxf(duration * float(kn.get("release_k", 0.6)), 60.0)  # (v3: 0.6 of it, 0.72 before: they're out of their homes sooner)
	_walk_k = float(kn.get("walk_k", 1.0))
	_sea_board_k = float(kn.get("board_k", 1.0))  # (REFUGEE v3: by sea, the grade's say on the gangways' pace)
	_early_go = bool(kn.get("early_go", true))  # (by road: a full convoy goes before its time; S: only in a lull)
	_next_size = _rng.randi_range(CLUMP_MIN, CLUMP_MAX)
	var mc := _new_clump(muster, waiting, "muster", [], 0.0)
	mc["id"] = 0
	_next_clump_id = 1
	if stops_on:
		# (no square: its clump stays empty and out of the world; the stops' queues and the buses instead)
		crowd.clump_free(int(mc["h"]), false)
		mc["state"] = "gone"
		stops = EvacStops.new()
		var skey := ckey + "_stops" if ckey != "" else ""
		var sc := BuildCache.fetch("evac", skey) if skey != "" else {}
		if sc.is_empty() and paths.drive == null:
			paths.drive = paths._grid(paths.dblk, EvacPaths.OPEN_DRIVE)  # (the evacuation's cache without the stops': the driving grid again)
		var sd := stops.build(self, _shelter_pts, sc)
		if sc.is_empty() and skey != "" and EvacStops.drop_arg < 0.0:
			BuildCache.store("evac", skey, sd)
		paths.drive = null
	elif not by_sea:
		_plan_convoys()
	if "--evaccam=crowd" in OS.get_cmdline_user_args() and authority:
		# (tests: the crowd camera's screenshot run: a street of people walking in from the first frame)
		for i in districts.size():
			var d: Vector3 = districts[i]
			var n := mini(90, in_town)
			in_town -= n
			_new_clump(d, n, "walk", _walk(d, _muster_spot()), WALK)
	plain = bool(cfg.get("plain", false))
	if not plain:
		_spawn_ammo()
	if cfg.get("voices") is String:
		voices = TownVoices.new()
		voices.name = "TownVoices"
		add_child(voices)
		voices.setup(self, String(cfg["voices"]))
	if cfg.get("traffic") is Dictionary:
		traffic = CivTraffic.new()
		traffic.setup(self, cfg["traffic"])
	if by_sea and cfg.has("port"):
		_sea_spawn()
	elif cfg.has("port") and int(cfg.get("ships", 0)) > 0:
		_spawn_ships()
	_ships_exit = by_sea or String((m.mission_data.get("sortie_roll", {}).get("picks", {}) as Dictionary).get("exit", "")) == "ships"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--evac-burn-at="):
			var v := a.trim_prefix("--evac-burn-at=")
			if ":" in v:
				_burn_beat = v.get_slice(":", 0)
				v = v.get_slice(":", 1)
			_burn_at = float(v)
	if not plain:
		_build_sectors()
	_hot = _v3(cfg.get("hold", cfg.get("c", [0, 0])))
	s.points["evac_hot"] = _hot
	s.points["evac_last"] = lot
	s.points["evac_breakdown"] = _v3(cfg.get("breakdown", cfg.get("c", [0, 0])))
	_sound_setup()
	if Game.allies != null:
		Game.allies.unit_destroyed.connect(_on_unit_destroyed)
	Net.sortie_ev.connect(_on_net)
	for w in Game.wing:
		if w is Wingman:
			w.died.connect(func(_sl, _why): _music_dip(8.0))  # (one of the flight: the music falls away longer)
	_army_setup()
	var pool := ArmyNet.pool_for(["cv_"])
	if not pool.is_empty():
		net = ArmyNet.new(m.radio, pool)
		add_child(net)
	pressure = EvacPressure.new()
	add_child(pressure)
	pressure.setup(self)
	_live()
	if _log:
		LogBatch.out("EVAC setup: %s, %d civilians (%d a figure), %d waiting, %d convoys (%d seats), %d ships, %.0f s, routes %s%s" % [town_name, total, k, waiting,
			convoys.size(), _seats(), ships.size(), duration, str(routes.keys()),
			(" - BY SEA: %d berths, %d sailings of %d (%d seats), the way to the quay %.0f m" % [_sea_berths, ships.size(), int(cfg.get("ship_cap", 400)),
				ships.size() * int(cfg.get("ship_cap", 400)), _pl_len(corridor)]) if by_sea else ""])


## The city's points the BETA pour for (THE SEAWALL's breach: SeawallSite.pour, its lures): the bus stops' queues by bus stop (where
## the people are, the Developer 2026-12-05: the killing you see), else the square and the districts.
func city_pts() -> Array:
	if stops != null and not stops.stops.is_empty():
		return stops.stops.map(func(st): return st["spot"])
	var pts: Array = [muster]
	pts.append_array(districts)
	return pts


## The place the people wait at: the square, or (by sea) the quay.
func sq_name() -> String:
	return "THE QUAY" if by_sea else ("THE BUS STOPS" if stops != null else "THE SQUARE")


static func _pl_len(pl: PackedVector3Array) -> float:
	var d := 0.0
	for i in pl.size() - 1:
		d += Vector2(pl[i + 1].x - pl[i].x, pl[i + 1].z - pl[i].z).length()
	return d


## THE EVACUATION'S CACHE (perf: THE SEAWALL's load, the Developer 2026-11-21 "cache the evacuation routes": its grids, plan and
## the town's ways to the square took ~1.3 s, the same every load): the marked grids, EvacPaths.plan's layout and the town's
## ways kept in the build cache (BuildCache), the key everything they're worked out from: the town's block, the convoys, the
## ground (the terrain, the zone), every prop as it stands at setup (footprints, trees, what's broken), and the scripts' text.
const CACHE_CODE := 1
const CACHE_SCRIPTS := ["res://scripts/evac.gd", "res://scripts/evac_stops.gd", "res://scripts/evac_paths.gd", "res://scripts/terrain.gd", "res://scripts/props_damage.gd"]


func _cache_key() -> String:
	var p = Game.props
	if p == null or not BuildCache.enabled() or "--no-city-cache" in OS.get_cmdline_user_args():
		return ""
	var T = Terrain
	var parts: Array = [cfg, total, _convoy_count(), by_sea, T.zone, T.loaded_version, T.relief_on, T.sea_level, T.road_a1, T.road_p1,
		T.road_a2, T.road_p2, T.road_ph, T.road_x0, T.micro_step, T.micro_z0, T.micro_z1, T.heights, T.flat, T.zone_map, T.zone_data]
	parts += [p.tree_solids, p.prop_hx, p.prop_hz, p.prop_yaw, p.prop_kind, p.prop_size, p.broken, p.solids, p.lanes, p._roof_ids]
	return BuildCache.digest(BuildCache.code_key("evac", CACHE_CODE, CACHE_SCRIPTS) + parts)


## How far round the town's centre its ground plan (EvacPaths) reaches: the town and its edge, the
## square, the lot and the districts with room round them.
static func plan_half(town: Dictionary) -> float:
	var c := Vector2(float(town["c"][0]), float(town["c"][1]))
	var far := float(town.get("r", 300.0)) + 280.0
	var pts: Array = [town.get("muster", town["c"]), town.get("lot", town["c"]), town.get("trapped", town["c"])]
	pts.append_array(town.get("districts", []))
	for q in pts:
		far = maxf(far, c.distance_to(Vector2(float(q[0]), float(q[1]))) + 160.0)
	return minf(far, 950.0)


func _g(q: Vector2) -> Vector3:
	return Vector3(q.x, Terrain.height(q.x, q.y), q.y)


func _v3(q) -> Vector3:
	var x := float(q[0])
	var z := float(q[1])
	return Vector3(x, Terrain.height(x, z), z)


# --- convoys ---

func _cap_of(type: String) -> int:
	return int(cfg.get("bus_cap", 60)) if type == "bus" else int(cfg.get("truck_cap", 40))  # (bus / evac_truck)


func _seats() -> int:
	var n := 0
	for cv in convoys:
		for c in cv["caps"]:
			n += int(c)
	return n


## How many convoys the town needs: its people over a convoy's seats, plus the last (reserved).
func _convoy_count() -> int:
	var cap := 0
	for t in cfg.get("mix", ["bus", "bus", "evac_truck"]):
		cap += _cap_of(String(t))
	return clampi(ceili(float(total) / float(maxi(cap, 1))) + 1, 3, int(cfg.get("convoys_max", 16)))  # (THE SEAWALL: only the buses that were ever coming: most never get out)


## The convoys, queued in rows on the road out from the lot (EvacPaths.plan: the first away furthest
## down it, the last at the lot; each spot on clear ground). Every machine spawns the same Allies
## vehicles in the same order: the host's state stream drives them everywhere.
func _plan_convoys() -> void:
	var mix: Array = cfg.get("mix", ["bus", "bus", "evac_truck"])
	var cap := 0
	for t in mix:
		cap += _cap_of(String(t))
	var ship_seats := int(cfg.get("ships", 0)) * int(cfg.get("ship_cap", 0))
	var n := _convoy_count()
	var regular := n - 1
	var queue: Array = layout.get("queue", [])
	for i in n:
		var units := []
		var caps := []
		for j in mix.size():
			var spot: Array = queue[i][j] if i < queue.size() and j < (queue[i] as Array).size() else [Vector2(lot.x, lot.z), Vector2(0, -1)]
			var at: Vector2 = spot[0]
			var dv: Vector2 = spot[1]
			var face := rad_to_deg(atan2(-dv.x, -dv.y))
			var gi: int = Game.allies.spawn_group({"type": String(mix[j]), "count": 1, "at": [at.x, at.y], "face": face, "name": "evac_c%d_%d" % [i + 1, j], "orders": "hold"}) if Game.allies != null else -1
			if gi < 0:
				continue
			var vu = Game.allies.groups[gi]["units"][0]
			var hk := float((cfg.get("knobs", {}) as Dictionary).get("bus_hp", 1.0))  # (the grade's: how much a bus takes)
			vu.hp *= hk
			vu.hp_max *= hk
			units.append(vu)
			caps.append(_cap_of(String(mix[j])))
		var t := 22.0 + float(i) * (duration - 40.0) / maxf(float(regular - 1), 1.0)
		convoys.append({"id": i + 1, "units": units, "caps": caps, "aboard": units.map(func(_u): return 0), "out": units.map(func(_u): return false),
			"state": "wait", "t": t, "last": i >= regular, "route": "main", "dep_t": -1.0})
	if _log:
		LogBatch.out("EVAC convoys: %d (%d regular, the last reserved), %d a convoy, ships %d seats" % [n, regular, cap, ship_seats])


func _depart(cv: Dictionary, load: int) -> void:
	cv["state"] = "road"
	cv["dep_t"] = clock
	_last_dep = clock
	cv["route"] = route_now
	var pts0: PackedVector3Array = routes.get(route_now, routes.get("main"))
	var units: Array = cv["units"]
	var alive_n := 0
	for u in units:
		if u.alive:
			alive_n += 1
	if alive_n == 0:
		cv["state"] = "lost"  # (burned in the lot: nothing to leave in)
		return
	var left_load := load
	var lead = null
	var vi := 0
	for j in units.size():
		var u = units[j]
		if not u.alive:
			continue
		var share := ceili(float(left_load) / maxf(alive_n - vi, 1))
		if not bool(cv["last"]):
			share = mini(share, int(cv["caps"][j]))
		cv["aboard"][j] = share
		left_load -= share
		vi += 1
		var pts := _route_from(pts0, u.pos)  # (from where it's queued, on down the road)
		pts.append(_park_spot(int(cv["id"]) * 3 + j, pts0))
		Game.allies.drive(u, pts, lead, 24.0, 15.0 if not bool(cv["last"]) else 16.0)
		lead = u
	released += load - maxi(left_load, 0)
	waiting = maxi(waiting - (load - maxi(left_load, 0)), 0)
	_muster_figs()
	if _log:
		LogBatch.out("EVAC %.1f convoy %d leaves%s with %d aboard (%d vehicles, route %s); waiting %d, in town %d" % [m.mission_t, cv["id"], " (THE LAST)" if cv["last"] else "",
			load, vi, route_now, waiting, in_town])
	if not bool(cv["last"]):
		if not _first_said:
			# The first away: evacuation control calls it and its driver answers (said when it happens:
			# the town beat used to script them ~20 s after the convoy had gone, a second "moving out" with nothing moving).
			_first_said = true
			_say_t["go"] = m.mission_t
			_say("st_rf_ev_first")
			_say("st_rf_dr_go_a")
		else:
			_say_throttled("go", ["st_rf_dr_go_a", "st_rf_dr_go_b", "st_rf_dr_go_c"], 30.0)


## (REFUGEE v3: "take forever to board": the next convoy in line goes as soon as it's full, EARLY_GAP s after the one
## before at least, not on its time with a full square waiting; in a lull (EvacPressure) as soon as it's LULL_FILL full)
const EARLY_GAP := 18.0
const LULL_FILL := 0.4
var _last_dep := -100.0


func _convoys_tick(dt: float) -> void:
	var next_up := true  # (only the first convoy still waiting goes early)
	for cv in convoys:
		match String(cv["state"]):
			"wait":
				if bool(cv["last"]):
					continue
				if next_up and clock >= 0.0 and clock < float(cv["t"]) and clock - _last_dep >= EARLY_GAP and not closed and (_early_go or (pressure != null and pressure.in_lull())):
					var cap0 := 0
					for j in (cv["units"] as Array).size():
						if cv["units"][j].alive:
							cap0 += int(cv["caps"][j])
					if cap0 > 0 and (waiting >= cap0 or (pressure != null and pressure.in_lull() and waiting >= cap0 * LULL_FILL)):
						if _log:
							LogBatch.out("EVAC %.1f convoy %d goes early (%.0f s ahead of its time): %d waiting%s" % [m.mission_t, cv["id"], float(cv["t"]) - clock, waiting,
								" (a lull)" if pressure != null and pressure.in_lull() else ""])
						_depart(cv, mini(cap0, waiting))
						next_up = false
						continue
				next_up = false
				if clock >= float(cv["t"]):
					var cap := 0
					for j in (cv["units"] as Array).size():
						if cv["units"][j].alive:
							cap += int(cv["caps"][j])
					if cap <= 0:
						cv["state"] = "lost"
						continue
					# Full enough, or it's waited long enough: off it goes (never empty).
					if waiting >= cap * 0.6 or (clock >= float(cv["t"]) + 25.0 and waiting > 0):
						_depart(cv, mini(cap, waiting))
					elif clock >= float(cv["t"]) + 25.0 and waiting <= 0 and in_town <= 0 and _walking_people() <= 0:
						cv["state"] = "spare"  # (nobody left to come: not while crowds are still walking to the square)
			"road":
				var all_done := true
				var any_out := false
				for j in (cv["units"] as Array).size():
					var u = cv["units"][j]
					if bool(cv["out"][j]):
						any_out = true
						continue
					if not u.alive:
						continue
					all_done = false
					if Vector2(u.pos.x - exit_pt.x, u.pos.z - exit_pt.z).length() < OUT_R or (u.parked and u.wi >= u.route.size() - 1):
						cv["out"][j] = true
						any_out = true
						saved += int(cv["aboard"][j])
						cv["aboard"][j] = 0
						Game.allies.retire(u)
				if all_done:
					cv["state"] = "out" if any_out else "lost"
					if any_out:
						_out_convoys += 1
						if _log:
							LogBatch.out("EVAC %.1f convoy %d OUT: saved %d of %d" % [m.mission_t, cv["id"], saved, total])
						_say_throttled("out", ["st_rf_ev_out_a", "st_rf_ev_out_b"], 40.0)
	_breakdown_tick(dt)


## The rest of a road out from where a vehicle is: on from its nearest point (the one after, if
## that's behind it).
func _route_from(route: PackedVector3Array, pos: Vector3) -> PackedVector3Array:
	var i := _nearest_idx(route, pos)
	if i < route.size() - 1:
		var to_next := Vector2(route[i + 1].x - route[i].x, route[i + 1].z - route[i].z)
		if to_next.dot(Vector2(pos.x - route[i].x, pos.z - route[i].z)) > 0.0:
			i += 1
	return route.slice(i)


## Where a vehicle parks behind the line (spread round the exit; on clear ground).
func _park_spot(slot_i: int, route: PackedVector3Array) -> Vector3:
	var dir := (exit_pt - route[route.size() - 2]).normalized() if route.size() > 1 else Vector3.FORWARD
	dir.y = 0.0
	var right := Vector3(-dir.z, 0, dir.x)
	var slot := slot_i % 12
	var park := exit_pt + right * (float(slot % 6) - 2.5) * 12.0 + dir * (float(slot / 6) * 16.0 + 20.0)
	for k in 6:
		var q := park + dir * (k * 9.0)
		if paths == null or paths.spot_clear(Vector2(q.x, q.z), 3.0):
			park = q
			break
	return Vector3(park.x, Terrain.height(park.x, park.z), park.z)


func _road_aboard() -> int:
	var n := stops.aboard() if stops != null else 0  # (aboard a bus at a stop or on its way)
	for cv in convoys:
		if String(cv["state"]) == "road":
			for a in cv["aboard"]:
				n += int(a)
	for sh in ships:
		if String(sh["state"]) == "sailing" or (by_sea and String(sh["state"]) in ["berth", "backing"]):
			n += int(sh["load"])
	return n


func _on_unit_destroyed(u) -> void:
	if not authority:
		return
	if u == ammo_truck:
		if closed:
			return  # (the flight's gone: "no more rearming, save your rounds!" over the way home, over the silence for the convoys)
		_alert("THE AMMUNITION TRUCK IS GONE - NO MORE REARMING")
		_say("st_rf_02_truck", true)
		if _log:
			var nb: Dictionary = Scan.nearest(Game.swarm, u.pos, 300.0) if Game.swarm != null else {}
			LogBatch.out("EVAC %.1f the ammunition truck DESTROYED at (%.0f, %.0f)%s" % [m.mission_t, u.pos.x, u.pos.z,
				(", a %s at (%.0f, %.0f)" % [String(Swarm.bkind_or(nb, "?")), Swarm.bpos(nb).x, Swarm.bpos(nb).z]) if not nb.is_empty() else ""])
		return
	if stops != null and stops.on_destroyed(u):
		return
	for cv in convoys:
		var j: int = (cv["units"] as Array).find(u)
		if j < 0:
			continue
		var lost := int(cv["aboard"][j])
		cv["aboard"][j] = 0
		dead += lost
		if lost > 0 and pressure != null:
			pressure.scream_at(u.pos, lost)
		if _log:
			LogBatch.out("EVAC %.1f convoy %d vehicle %d DESTROYED (%s): %d aboard killed; dead %d" % [m.mission_t, cv["id"], j, cv["state"], lost, dead])
		var lbl := "CONVOY %d - %s %d" % [int(cv["id"]), "BUS" if String(u.type) == "bus" else "TRUCK", j + 1]
		if lost > 0:
			_alert("%s HIT - %d ABOARD" % [lbl, lost])
			if not _first_hit.has(cv["id"]):
				_first_hit[cv["id"]] = true
				_cam(u.pos, lbl, "UNDER ATTACK", 6.0, null, "CONTACT LOST")
			_say_throttled("hit", ["st_rf_dr_hit_a", "st_rf_dr_hit_b", "st_rf_dr_hit_c"], 14.0, true)
			_say_throttled("lost", ["st_rf_ev_lost_a", "st_rf_ev_lost_b"], 30.0)
			_say_throttled("bus", ["st_rf_02_bus", "st_rf_03_bus", "st_rf_01_bus"], 35.0)
			_poke_net(true)
			_music_dip()
		elif not closed:  # (the evacuation's over: the empty spares burning in the lot over the way home are no news)
			if m.mission_t - _lot_last_t > LOT_FOLD_WINDOW:
				_lot_lost = 0
				_lot_shown = 0
			_lot_lost += 1
			_lot_last_t = m.mission_t
			if _lot_lost <= LOT_ALERT_SINGLE:
				_alert("%s DESTROYED IN THE LOT" % lbl)
		return
	for a in _army:
		if (a["units"] as Array).has(u) and not bool(a["overrun"]):
			var alive_n := 0
			for v in a["units"]:
				if v.alive:
					alive_n += 1
			if alive_n * 2 < (a["units"] as Array).size() + 0:
				a["overrun"] = true
				if closed:
					return  # (the flight's gone: no inset, no "it's up to you now" over the way home)
				_alert("%s OVERRUN" % String(a.get("label", "ARMY POSITION")))
				_cam(a["at"], "ARMOUR - %s" % String(a["name"]).to_upper(), "UNDER ATTACK", 6.0, null, "POSITION LOST")
				_say(String(a.get("line", "st_rf_ao_overrun")), true)  # (REFUGEE v3's relief column: its own CO's)
				_poke_net(true)


# --- crowds ---

func _new_clump(at: Vector3, people: int, state: String, path: Array, speed: float) -> Dictionary:
	var c := {"id": _next_clump_id, "pos": at, "path": path, "wi": 0, "people": people, "state": state, "speed": speed, "yaw": 0.0,
		"flee_t": 0.0, "latched": 0, "lat_acc": 0.0, "chk_t": 0.0, "proxy": null, "tgt": at, "ci": clumps.size()}  # (ci: its place in clumps, its row's: _cs_*)
	_next_clump_id += 1
	var gait := 0.0 if state in ["muster", "trapped", "stop"] else (1.0 if speed < RUN else 1.8)
	c["h"] = crowd.clump_new(at, _figs_of(state, people), int(c["id"]) * 31 + 7, gait, 0.85 if state in ["muster", "trapped", "stop"] else 1.15)
	if authority and Game.allies != null and people > 0:
		var p := Crowd.new()
		p.ev = self
		p.c = c
		p.pos = at
		p.sim_pos = at
		p.radius = 14.0 if state == "muster" else 9.0
		Game.allies.register(p)
		c["proxy"] = p
	clumps.append(c)
	return c


func _figs(people: int) -> int:
	return ceili(float(maxi(people, 0)) / float(k))


## A clump's figures by its state: a bus stop's queue is drawn with a few, each a share of it (EvacStops.figs_for).
func _figs_of(state: String, people: int) -> int:
	return EvacStops.figs_for(people) if state == "stop" else _figs(people)


func _free_clump(c: Dictionary, dead_too: bool) -> void:
	_touch(c)
	crowd.clump_free(int(c["h"]), dead_too)
	c["state"] = "gone"
	if c["proxy"] != null:
		c["proxy"].alive = false
		Game.allies.unregister(c["proxy"])
		c["proxy"] = null


func _muster_figs() -> void:
	var mc: Dictionary = clumps[0]
	mc["people"] = waiting
	crowd.clump_figs(int(mc["h"]), _figs(waiting), false)


func _spawn_from_town(people: int, running: bool) -> void:
	var sp := (RUN if running else WALK * _walk_k) * _rng.randf_range(0.85, 1.15)
	in_town -= people
	# Down their streets to the square (EvacPaths: round the houses, keeping to the streets): one of the ways
	# worked out at setup (_town_paths), the last step to its own spot in the square (open ground).
	if not _town_paths.is_empty():
		var tp: Array = _town_paths[_rng.randi_range(0, _town_paths.size() - 1)]
		var way: Array = (tp[1] as Array).duplicate()
		way.append(_muster_spot())
		_new_clump(tp[0], people, "walk", way, sp)
		return
	var d: Vector3 = districts[_rng.randi_range(0, districts.size() - 1)]
	d += Vector3(_rng.randf_range(-25, 25), 0, _rng.randf_range(-25, 25))
	var start := _walk_snap(d)
	_new_clump(start, people, "walk", _walk_muster(start), sp)


## THE TOWN'S WAYS TO THE SQUARE, worked out once at setup (perf, 2026-11-04: each crowd's own A* across the grid cost
## 30-40 ms in THE SEAWALL's rescaled Shiomi, a hitch every crowd that set off): TOWN_PATHS_PER starts round each
## district (as the crowds' own were: up to 25 m off its middle, snapped to the streets), each to the square's middle.
const TOWN_PATHS_PER := 3
var _town_paths: Array = []  # [start, [waypoints to the square's middle]]


func _town_paths_build() -> void:
	if paths == null or districts.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([town_name, "town_paths"])
	for d in districts:
		for k in TOWN_PATHS_PER:
			var start := _walk_snap(d + Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(-25, 25)))
			_town_paths.append([start, _walk(start, _walk_snap(muster))])
	if _log:
		LogBatch.out("EVAC the town's ways to the square: %d, worked out in %d ms" % [_town_paths.size(), Time.get_ticks_msec() - t0])


## A crowd's way from p to the square, onto the nearest of the ways worked out at setup (the town's): a
## short search to that way's nearest point within MUSTER_JOIN_R, then the rest of it (THE CITY OVERRUN, perf 2026-11-12: a
## crowd that had run from the BETA searched the whole grid to the square, 20-78 ms each in THE SEAWALL's Shiomi (the square
## lies off the grid's corner), a 50 ms hitch every second or two once the streets were full of them). None near: the full search.
const MUSTER_JOIN_R := 420.0
func _walk_muster(p: Vector3) -> Array:
	var best: Array = []
	var bi := -1
	var bd := MUSTER_JOIN_R * MUSTER_JOIN_R
	for tp in _town_paths:
		var way: Array = tp[1]
		for i in way.size():
			var q: Vector3 = way[i]
			var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
			if d < bd:
				bd = d
				bi = i
				best = way
	if bi < 0:
		return _walk(p, _muster_spot())
	# (straight onto it if the way's clear, as it mostly is from a street: no search at all)
	var out: Array = [best[bi]] if paths != null and paths.clear_walk(Vector2(p.x, p.z), Vector2(best[bi].x, best[bi].z)) else _walk(p, best[bi])
	out.append_array(best.slice(bi + 1))
	out.append(_muster_spot())
	return out


## A crowd's run from the BETA: straight down whichever way is clear nearest `dir` (turned up to ~90 degrees either way),
## 70 m or failing that 35 m; none clear: they stay where they are (THE CITY OVERRUN, perf 2026-11-12: the search it was,
## to a point that could fall in a walled-in yard, flooded the whole grid, 100-240 ms).
const RUN_TURNS := [0.0, 0.45, -0.45, 0.9, -0.9, 1.5, -1.5]
func _run_from(p: Vector3, dir: Vector3) -> Array:
	if paths == null:
		return [p + dir * 70.0]
	var a := Vector2(p.x, p.z)
	for l in [70.0, 35.0]:
		var k := _rng.randf_range(-0.2, 0.2)
		for t in RUN_TURNS:
			var d := dir.rotated(Vector3.UP, float(t) + k)
			var b := a + Vector2(d.x, d.z) * float(l)
			if paths.clear_walk(a, b):
				return [_g(b)]
	return [p]


## A point in the square for a crowd to make for (spread over it, on open ground).
func _muster_spot() -> Vector3:
	var r := EvacPaths.MUSTER_CLEAR * 0.7
	return _walk_snap(muster + Vector3(_rng.randf_range(-r, r), 0, _rng.randf_range(-r, r)))


func _walk_snap(p: Vector3) -> Vector3:
	if paths == null:
		return p
	return _g(paths.snap(Vector2(p.x, p.z), false))


## A crowd's way from a to b on foot (waypoints on the ground; straight if there's no plan).
func _walk(a: Vector3, b: Vector3) -> Array:
	if paths == null:
		return [b]
	var out := []
	var pl := paths.walk_path(Vector2(a.x, a.z), Vector2(b.x, b.z))
	for i in range(1, pl.size()):
		out.append(_g(pl[i]))
	if out.is_empty():
		out.append(b)
	return out


## THE SHELTERS (cfg "shelters", the Developer 2026-11-06: "instead of immediate evac have people move to various underground civil
## bunker/shelters where they wait, then once the proper evac is issued at the point of a wall breach they then try to make it out to
## busses, but it will be much too late for most of them by that point"). From the air raid the town's people walk from their
## districts to the nearest shelter and go below (still "in town" on the ledger, out of the world). At "evac_start" they all come
## back up (SHELTER_OUT s) to the bus stop on the street outside (cfg "stops": scripts/evac_stops.gd, the Developer 2026-12-05).
const SHELTER_IN_S := 210.0  # s the town takes to get below
const SHELTER_OUT_S := 110.0  # s it takes to come back up
const SHELTER_PATHS := 3
const SHELTER_GLB := "res://assets/seawall/shelter.glb"
const SHELTER_FRONT := 9.0  # m out from its middle: its stair's foot
var shelter_on := false
var shelter_left := 0  # people still to set off for one
var shelter_walking := 0
var _shelter_pts: Array = []
var _shelter_in: Array = []  # [start, way to its nearest shelter's door]
var _shelter_acc := 0.0
var _shelter_run := RUN  # m/s up out of a shelter (cfg "shelter_run"; THE SEAWALL 6.3, the Developer 2026-11-22 "people run")
var _shelter_out_s := SHELTER_OUT_S  # s the town takes to come back up (cfg "shelter_out_s")



# Assign the same materials and LOD center to both meshes. No per-frame script work.
func _shelter_detail(building: Node3D, companion: PackedScene) -> void:
	if companion == null:
		return
	var child := companion.instantiate() as Node3D
	var near_meshes := building.find_children("*", "MeshInstance3D", true, false)
	var far_meshes := child.find_children("*", "MeshInstance3D", true, false)
	if near_meshes.size() != 1 or far_meshes.size() != 1:
		child.free()
		return
	var close := near_meshes[0] as MeshInstance3D
	var distant := far_meshes[0] as MeshInstance3D
	if close.mesh.get_surface_count() != 3 or distant.mesh.get_surface_count() != 2 or not close.get_aabb().is_equal_approx(distant.get_aabb()):
		child.free()
		return
	for i in 2:
		distant.set_surface_override_material(i, close.get_active_material(i))
	distant.visibility_range_begin = 165.0
	distant.visibility_range_begin_margin = 6.0
	building.add_child(child)
	close.visibility_parent = close.get_path_to(distant)

func _shelters_build() -> void:
	shelter_left = in_town
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([town_name, "shelters"])
	var want: Array = districts.duplicate()
	for q in districts:
		want.append((q as Vector3).lerp(muster, 0.5))
	for q in want:
		var p := _walk_snap(q as Vector3 + Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30)))
		var far := true
		for o in _shelter_pts:
			far = far and Vector2(p.x - o.x, p.z - o.z).length() > 160.0
		if far:
			_shelter_pts.append(p)
	if Game.props != null:
		Game.props.roof_at(0.0, 0.0, 0.0)  # (THE ROOFS worked out now, not at the first machine over 10 m)
	var glb = load(SHELTER_GLB)
	var companion := load("res://assets/seawall/shelter_far.glb") as PackedScene
	var doors: Array = []
	for p in _shelter_pts:
		# (the Developer 2026-11-06: "dont plonk em in roads you may need to remove houses": each stands where a house stood, nearest
		# the point chosen, facing the way out to the street; none in reach: no shelter here)
		var id: int = Game.props.small_building_near(p, 220.0) if Game.props != null else -1
		if id < 0:
			continue
		var c: Vector3 = (Game.props.tree_solids[id] as AABB).get_center()
		Game.props.remove_building(id)
		var door := _walk_snap(c)
		var to_door := Vector3(door.x - c.x, 0.0, door.z - c.z)
		if to_door.length() < 6.0:
			to_door = Vector3(muster.x - c.x, 0.0, muster.z - c.z)
			door = _walk_snap(c + to_door.normalized() * 22.0)
		if glb != null:
			var n: Node3D = glb.instantiate()
			n.position = Vector3(c.x, Terrain.height(c.x, c.z), c.z)
			n.rotation.y = atan2(to_door.x, to_door.z) + PI
			_shelter_detail(n, companion)
			add_child(n)
		doors.append(door)
	if doors.is_empty():
		doors = _shelter_pts.duplicate()
	_shelter_pts = doors
	for d in districts:
		for k in SHELTER_PATHS:
			var start := _walk_snap(d + Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-70, 70)))
			var best: Vector3 = _shelter_pts[0]
			for p in _shelter_pts:
				if start.distance_squared_to(p) < start.distance_squared_to(best):
					best = p
			_shelter_in.append([start, _walk(start, best)])
	if _log:
		LogBatch.out("EVAC the shelters: %d for %d people: %s" % [_shelter_pts.size(), in_town, str(_shelter_pts.map(func(q): return [roundi(q.x), roundi(q.z)]))])


func _shelters_tick(dt: float) -> void:
	if shelter_left <= 0 or clock >= 0.0 or _shelter_in.is_empty():
		return
	_shelter_acc += float(total) / SHELTER_IN_S * dt
	if _shelter_acc < _next_size:
		return
	var n := mini(shelter_left, _next_size)
	_shelter_acc = maxf(_shelter_acc - n, 0.0)
	_next_size = _rng.randi_range(CLUMP_MIN, CLUMP_MAX)
	shelter_left -= n
	in_town -= n
	shelter_walking += n
	var tp: Array = _shelter_in[_rng.randi_range(0, _shelter_in.size() - 1)]
	var c := _new_clump(tp[0], n, "walk", (tp[1] as Array).duplicate(), WALK * _walk_k * _rng.randf_range(0.9, 1.2))
	c["below"] = true


## THE CROWDS' TICK IN C++ (stage 3 of docs/multicore_plan.md, 2026-12-08; native/swarm/src/crowd_step.cpp). Each clump
## has a row beside its Dictionary, by its place in clumps (ci): where it is (_cs_pos), where it is walking to (_cs_tgt:
## its path's next point, or the square), its speed, timers and yaw (_cs_fv, CS_F doubles) and its state's code, head
## count, the Tank-class on it and a queue's milling (_cs_iv, CS_I ints). The Dictionary stays what every other reader
## reads: a step writes its "pos" and "yaw" back. The row alone carries the tick's own timers (flee_t, chk_t, lat_acc,
## ldt) between the ticks the GDScript doesn't run; they go back into the Dictionary before it does (_row_out).
## A row is read from its Dictionary (_row_in) when it isn't good (_cs_ok 0): a new clump, a clump whose tick the
## GDScript just ran, and any clump something else wrote (_touch: a blow, a Tank-class latching, a queue's count or its
## milling, the close). One call a tick (CrowdStep.step) over the list says what became of each clump: nothing, a step
## (applied here: the Dictionary, its proxy in the allies' registry, its figures), or its whole tick is the GDScript's
## (_clump_tick, in clump order: whatever draws a random number, makes a path or changes the ledger).
## --crowd-native=off: every tick the GDScript's (with --crowd-list=off: the walk as it was). --crowd-parity: the
## GDScript's tick runs for real for every clump and the C++ beside it on the rows: each row against its Dictionary
## before the tick (nothing wrote it unseen) and after (the same place, yaw, timers, state), exactly.
static var _cs_want := not ("--crowd-native=off" in OS.get_cmdline_user_args())
const CS_F := 6  # _cs_fv: speed, flee_t, chk_t, lat_acc, ldt, yaw
const CS_I := 4  # _cs_iv: state, people, latched, flags (1 panic, 2 was_panic)
const CS_STATE := {"walk": 1, "flee": 2, "trapped": 3, "stop": 4, "gone": 5, "left": 6}
const CS_GAIT := [0.0, 0.0, 0.0, 1.0, 1.8, 2.0]  # by CrowdStep's Act (3 walking, 4 running, 5 fleeing)
const CS_SPREAD := [0.0, 0.0, 0.0, 1.15, 1.5, 2.0]
var _cs = null  # CrowdStep (null: the GDScript's tick)
var _cs_tried := false
var _cs_pos := PackedVector3Array()
var _cs_tgt := PackedVector3Array()
var _cs_fv := PackedFloat64Array()
var _cs_iv := PackedInt32Array()
var _cs_ok := PackedByteArray()
var _cs_env := PackedFloat64Array()
var _cs_pn := PackedInt64Array([0, 0, 0, 0, 0, 0])  # (--crowd-parity) ticks, clumps stepped or passed in C++, deferred, rows checked before, different, steps
var _ck_us := 0
var _cs_cur := -1  # (--crowd-parity) the clump whose GDScript tick is running
var _cs_self := false  # (--crowd-parity) ... and it wrote itself through _touch


func _cs_ready() -> bool:
	if not _cs_tried:
		_cs_tried = true
		if _cs_want and ClassDB.class_exists("CrowdStep"):
			_cs = ClassDB.instantiate("CrowdStep")
			_cs_env.resize(18)
		LogBatch.out("EVAC CROWDS: %s" % ("native (C++)" if _cs != null else ("GDScript" if _cs_want else "GDScript (--crowd-native=off)")))
	return _cs != null


## Something outside the crowds' tick is about to write this clump: its row is read again before its next tick (and the
## timers only the row had go back into its Dictionary first).
func _touch(c: Dictionary) -> void:
	var i: int = c.get("ci", -1)
	if _crowd_par and i == _cs_cur:
		_cs_self = true  # (--crowd-parity: the clump whose GDScript tick is running wrote itself: no tick of the C++'s)
	if i >= 0 and i < _cs_ok.size() and _cs_ok[i] != 0:
		_cs_ok[i] = 0
		_row_out(i, c)


func _row_in(i: int, c: Dictionary) -> void:
	_cs_pos[i] = c["pos"]
	var path = c["path"]
	var wi := int(c["wi"])
	_cs_tgt[i] = path[wi] if wi < path.size() else muster
	var o := i * CS_F
	_cs_fv[o] = float(c["speed"])
	_cs_fv[o + 1] = float(c["flee_t"])
	_cs_fv[o + 2] = float(c["chk_t"])
	_cs_fv[o + 3] = float(c["lat_acc"])
	_cs_fv[o + 4] = float(c.get("ldt", 0.0))
	_cs_fv[o + 5] = float(c["yaw"])
	var q := i * CS_I
	_cs_iv[q] = int(CS_STATE.get(String(c["state"]), 0))
	_cs_iv[q + 1] = int(c["people"])
	_cs_iv[q + 2] = int(c["latched"])
	_cs_iv[q + 3] = (1 if bool(c.get("panic", false)) else 0) | (2 if bool(c.get("was_panic", false)) else 0)
	_cs_ok[i] = 1
	if _crowd_par:
		_lz_check(i, c, "as its row is read")
		_lz_set(c)


## The timers only the row had, back into the Dictionary (before the GDScript runs this clump's tick, or something writes it).
## --crowd-parity: the Dictionary's timers are the GDScript tick's own, every tick; what they would be without it (written
## only here and by the ticks handed back) is kept beside them ("_lz") and checked wherever the C++'s way reads them
## (_lz_check: as a row is read, before a tick handed back): a write-back missed is a difference.
func _row_out(i: int, c: Dictionary) -> void:
	var o := i * CS_F
	if _crowd_par:
		c["_lz"] = PackedFloat64Array([_cs_fv[o + 1], _cs_fv[o + 2], _cs_fv[o + 3], _cs_fv[o + 4]])
		return
	c["flee_t"] = _cs_fv[o + 1]
	c["chk_t"] = _cs_fv[o + 2]
	c["lat_acc"] = _cs_fv[o + 3]
	c["ldt"] = _cs_fv[o + 4]


func _lz_set(c: Dictionary) -> void:
	c["_lz"] = PackedFloat64Array([float(c["flee_t"]), float(c["chk_t"]), float(c["lat_acc"]), float(c.get("ldt", 0.0))])


func _lz_check(i: int, c: Dictionary, when: String) -> void:
	if not c.has("_lz"):
		return
	var lz: PackedFloat64Array = c["_lz"]
	if lz[0] != float(c["flee_t"]) or lz[1] != float(c["chk_t"]) or lz[2] != float(c["lat_acc"]) or lz[3] != float(c.get("ldt", 0.0)):
		_cs_bad("clump %d's timers %s: without the GDScript tick its Dictionary would hold %s, it holds flee_t %s chk_t %s lat_acc %s ldt %s" % [i, when, str(lz),
			str(c["flee_t"]), str(c["chk_t"]), str(c["lat_acc"]), str(c.get("ldt", 0.0))])


## (--crowd-parity) A row against its Dictionary: "" the same, else what differs.
## (outs: only what a tick of the C++'s writes: its place, yaw and timers; another clump's tick wrote the rest this tick)
func _row_diff(i: int, c: Dictionary, outs := false) -> String:
	var bad := ""
	if _cs_pos[i] != (c["pos"] as Vector3):
		bad += " pos %s / %s" % [str(_cs_pos[i]), str(c["pos"])]
	var o := i * CS_F
	var fk := ["speed", "flee_t", "chk_t", "lat_acc", "ldt", "yaw"]
	for j in range(1 if outs else 0, CS_F):
		var dv := float(c.get(fk[j], 0.0))
		if _cs_fv[o + j] != dv:
			bad += " %s %s / %s" % [fk[j], str(_cs_fv[o + j]), str(dv)]
	if outs:
		return bad
	var path = c["path"]
	var wi := int(c["wi"])
	var tg: Vector3 = path[wi] if wi < path.size() else muster
	if _cs_tgt[i] != tg:
		bad += " tgt %s / %s" % [str(_cs_tgt[i]), str(tg)]
	var q := i * CS_I
	var iw := [int(CS_STATE.get(String(c["state"]), 0)), int(c["people"]), int(c["latched"]), (1 if bool(c.get("panic", false)) else 0) | (2 if bool(c.get("was_panic", false)) else 0)]
	for j in CS_I:
		if _cs_iv[q + j] != iw[j]:
			bad += " %s %d / %d" % [["state", "people", "latched", "panic"][j], _cs_iv[q + j], iw[j]]
	return bad


func _cs_bad(what: String) -> void:
	_cs_pn[4] += 1
	if _cs_pn[4] <= 16:
		LogBatch.out("CROWD PARITY DIFF tick %d: %s" % [Engine.get_physics_frames(), what])


## The crowds' tick through CrowdStep for the n_ix clumps of the list; _ix_b takes the ones still in play (how many: returned).
func _cs_tick(dt: float, n_ix: int) -> int:
	var n := clumps.size()
	if _cs_ok.size() < n:
		var was := _cs_ok.size()
		_cs_pos.resize(n)
		_cs_tgt.resize(n)
		_cs_fv.resize(n * CS_F)
		_cs_iv.resize(n * CS_I)
		_cs_ok.resize(n)
		for j in range(was, n):
			_cs_ok[j] = 0
	for ki in n_ix:
		var i: int = _ix[ki]
		if _cs_ok[i] == 0:
			_row_in(i, clumps[i])
		elif _crowd_par:
			_cs_pn[3] += 1
			var bad := _row_diff(i, clumps[i])
			if bad != "":
				_cs_bad("clump %d's row before its tick (row / Dictionary):%s" % [i, bad])
				_row_in(i, clumps[i])
	var sw = Game.swarm
	var pl = m.player if m != null else null
	var e := _cs_env
	e[0] = dt
	e[1] = Engine.get_physics_frames()
	e[2] = 1.0 if pl != null else 0.0
	if pl != null:
		var pp: Vector3 = pl.pos
		e[3] = pp.x
		e[4] = pp.z
	var zoom: bool = sw != null and sw.zoom_mag > 1.0
	e[5] = 1.0 if zoom else 0.0
	if zoom:
		var za: Vector3 = sw._zoom_at
		var zf: Vector3 = sw._zoom_fwd
		e[6] = za.x
		e[7] = za.y
		e[8] = za.z
		e[9] = zf.x
		e[10] = zf.y
		e[11] = zf.z
		e[12] = sw._zoom_cos
	e[13] = pressure.walk_k() if pressure != null else 1.0
	e[14] = CROWD_MID
	e[15] = CROWD_FAR
	e[16] = CROWD_FAR_EVERY
	e[17] = RUN
	var pq := Hitch.ts()  # (--cpuprof: evac.cs_step the C++ pass, evac.cs_defer the ticks handed back, evac.cs_put the steps written)
	var acts: PackedByteArray = _cs.step(_ix, _cs_pos, _cs_tgt, _cs_fv, _cs_iv, _cs_ok, e)
	Hitch.lap_s("evac.cs_step", pq)
	var d_us := 0
	var keep := 0
	if _crowd_par:
		# (the GDScript's tick for real, every clump; the rows' answers beside it)
		_cs_pn[0] += 1
		for ki in n_ix:
			var i: int = _ix[ki]
			var a := acts[ki]
			var c: Dictionary = clumps[i]
			var st := String(c["state"])
			if st == "gone" or st == "left":
				if a != 0:
					_cs_bad("clump %d is %s: the C++ answered %d" % [i, st, a])
				continue
			_ix_b[keep] = i
			keep += 1
			if a == 0:
				_cs_bad("clump %d is %s: the C++ took it for gone" % [i, st])
			if a == 2:
				# (as the C++'s way hands a tick back: the row's timers written back first; they must be the Dictionary's)
				if _cs_ok[i] != 0:
					_cs_ok[i] = 0
					_row_out(i, c)
				_lz_check(i, c, "before the tick handed back")
			_cs_cur = i
			_cs_self = false
			_clump_tick(i, c, st, dt)
			_cs_cur = -1
			if a == 2 or a == 0:
				_cs_pn[2] += 1
				_cs_ok[i] = 0
				_lz_set(c)  # (the tick handed back wrote them)
				continue
			_cs_pn[1] += 1
			if _cs_self:
				_cs_bad("clump %d (%s, the C++ answered %d): its GDScript tick wrote it through _touch" % [i, st, a])
				continue
			var bad := _row_diff(i, c, _cs_ok[i] == 0)
			if a >= 3:
				_cs_pn[5] += 1
				var fc: Dictionary = crowd.clumps[int(c["h"])]
				if fc["alive"] and (float(fc["gait"]) != float(CS_GAIT[a]) or float(fc["spread"]) != float(CS_SPREAD[a]) or (fc["pos"] as Vector3) != _cs_pos[i] or float(fc["yaw"]) != _cs_fv[i * CS_F + 5]):
					bad += " figures' gait %.2f spread %.2f / %.2f %.2f" % [float(CS_GAIT[a]), float(CS_SPREAD[a]), float(fc["gait"]), float(fc["spread"])]
			if bad != "":
				_cs_bad("clump %d (%s, the C++ answered %d) after its tick (row / Dictionary):%s" % [i, st, a, bad])
				_cs_ok[i] = 0
		return keep
	for ki in n_ix:
		var a := acts[ki]
		if a == 0:
			continue
		var i: int = _ix[ki]
		_ix_b[keep] = i
		keep += 1
		if a == 1:
			continue
		var c: Dictionary = clumps[i]
		if a == 2:
			if _cs_ok[i] != 0:
				_cs_ok[i] = 0
				_row_out(i, c)
			if pq != 0:
				var dq := Time.get_ticks_usec()
				_clump_tick(i, c, String(c["state"]), dt)
				d_us += Time.get_ticks_usec() - dq
			else:
				_clump_tick(i, c, String(c["state"]), dt)
			continue
		var p := _cs_pos[i]
		var yw := _cs_fv[i * CS_F + 5]
		c["pos"] = p
		c["yaw"] = yw
		var px = c["proxy"]
		if px != null:
			px.pos = p
			px.sim_pos = p
		crowd.clump_set(int(c["h"]), p, yw, CS_GAIT[a], CS_SPREAD[a])
	if pq != 0:
		Hitch.add_s("evac.cs_defer", d_us)
	return keep


## THE CLUMPS STILL IN PLAY (stage 3 of docs/multicore_plan.md, 2026-12-08). Evac.clumps keeps every clump ever made: a
## clump that boarded, went below or died stays in it as "gone" (its place is its handle everywhere), so by THE SEAWALL's
## breach the walks over it (the crowds' tick, the people on foot for the HUD) were mostly a walk of the gone. _ix is the
## places (from 1: 0 is the square's crowd) of every clump not yet seen "gone" or "left", in order; both are for good on
## the host, so the crowds' tick drops them from it as it meets them and nothing is ever put back. The host's only (a
## client's clumps follow the host's picture: its walks are whole, and the list starts over if it ever takes over).
## --crowd-list=off: the whole walks, as before. --crowd-parity: every walk checks that whatever the list leaves out the
## whole walk would have passed over (CROWD PARITY PASS / FAIL at the end, with EvacCrowd's own lists).
static var _ix_on := not ("--crowd-list=off" in OS.get_cmdline_user_args())
static var _crowd_par := "--crowd-parity" in OS.get_cmdline_user_args()
var _ix := PackedInt32Array()
var _ix_b := PackedInt32Array()
var _ix_seen := 1  # the clumps before this place are in _ix or were dropped from it
var _ix_pn := PackedInt64Array([0, 0, 0, 0])  # (--crowd-parity) walks checked, clumps checked, different, the most clumps left out


func _ix_sync() -> void:
	if _ix_seen < 1 or _ix_seen > clumps.size():
		_ix.clear()
		_ix_seen = 1
		_cs_ok.fill(0)
	while _ix_seen < clumps.size():
		_ix.append(_ix_seen)
		_ix_seen += 1


## (--crowd-parity) The list against the whole walk: every place it leaves out is a clump the walk passes over (skip: the
## states it passes over), and its places are in order.
func _ix_check(skip: Array, what: String) -> void:
	_ix_pn[0] += 1
	var k := 0
	var out := 0
	for i in range(1, clumps.size()):
		_ix_pn[1] += 1
		if k < _ix.size() and _ix[k] == i:
			k += 1
			continue
		out += 1
		if not (String(clumps[i]["state"]) in skip):
			_ix_pn[2] += 1
			if _ix_pn[2] <= 12:
				LogBatch.out("CROWD PARITY DIFF tick %d: %s: clump %d (%s) is not on the list" % [Engine.get_physics_frames(), what, i, String(clumps[i]["state"])])
	if k != _ix.size():
		_ix_pn[2] += 1
		if _ix_pn[2] <= 12:
			LogBatch.out("CROWD PARITY DIFF tick %d: %s: the list is out of order or holds a place twice (%d of %d matched)" % [Engine.get_physics_frames(), what, k, _ix.size()])
	_ix_pn[3] = maxi(_ix_pn[3], out)


func _crowds_tick(dt: float) -> void:
	if shelter_on:
		_shelters_tick(dt)
	if stops != null:
		stops.tick(dt)  # (up out of the shelters to the stops, the queues, the buses)
	elif clock >= 0.0 and not closed and in_town > 0:
		_release_acc += _rate * dt
		if _release_acc >= _next_size or (_last_called and in_town > 0):
			var n := mini(in_town, _next_size if not _last_called else CLUMP_MAX)
			_spawn_from_town(n, _last_called)
			_release_acc = maxf(_release_acc - n, 0.0)
			_next_size = _rng.randi_range(CLUMP_MIN, CLUMP_MAX)
	var _lq := Hitch.ts()  # (--cpuprof: evac.cloop, the walk of the clumps on its own; evac.cchk its checks for BETA close by)
	_ck_us = 0
	# (the walk: every clump from 1 as it was, or the list's; the clumps made during it are next tick's, as ever)
	var n_cl := clumps.size()
	var n_ix := 0
	var keep := 0
	if _ix_on:
		_ix_sync()
		if _crowd_par:
			_ix_check(["gone", "left"], "the crowds' tick")
		n_ix = _ix.size()
		_ix_b.resize(n_ix)
	var ki := 0
	var i := 0
	var native := _ix_on and _cs_ready()
	if native:
		keep = _cs_tick(dt, n_ix)
	while not native:
		if _ix_on:
			if ki >= n_ix:
				break
			i = _ix[ki]
			ki += 1
		else:
			i += 1
			if i >= n_cl:
				break
		var c: Dictionary = clumps[i]
		var st := String(c["state"])
		if st == "gone" or st == "left":
			continue
		if _ix_on:
			_ix_b[keep] = i
			keep += 1
		_clump_tick(i, c, st, dt)
	if _ix_on:
		# (the list for the next walk: what it kept, then the clumps made since it began)
		_ix_b.resize(keep)
		for j in range(n_ix, _ix.size()):
			_ix_b.append(_ix[j])
		var was := _ix
		_ix = _ix_b
		_ix_b = was
	if _lq != 0:
		Hitch.add_s("evac.cchk", _ck_us)
		Hitch.lap_s("evac.cloop", _lq)
	# The muster's crowd: milling, panicking when the BETA are close.
	var mc: Dictionary = clumps[0]
	if String(mc["state"]) == "muster":
		mc["chk_t"] = float(mc["chk_t"]) - dt
		if float(mc["chk_t"]) <= 0.0:
			mc["chk_t"] = 0.5
			_crowd_check(mc)
		if int(mc["latched"]) > 0:
			mc["lat_acc"] = float(mc["lat_acc"]) + dt * int(mc["latched"])
			if float(mc["lat_acc"]) >= 1.0:
				_crowd_hit(mc, 0.0, "gnaw")
				mc["lat_acc"] = 0.0
		var panic := float(mc["flee_t"]) > 0.0
		mc["flee_t"] = maxf(float(mc["flee_t"]) - dt, 0.0)
		_scatter_cd = maxf(_scatter_cd - dt, 0.0)
		if panic and waiting > 60 and _scatter_cd <= 0.0 and Game.swarm != null:
			# The square breaks: part of the crowd bolts into the streets (to come back when it's quiet).
			var near: Dictionary = Scan.nearest(Game.swarm, muster, 160.0)
			if not near.is_empty():
				_scatter_cd = 6.0
				var n := mini(roundi(waiting * 0.3), CLUMP_MAX)
				waiting -= n
				_muster_figs()
				var away := Vector3(muster.x - Swarm.bpos(near).x, 0, muster.z - Swarm.bpos(near).z).normalized()
				away = away.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
				# (into the town's streets, not out across the open ground: the square lies on the town's edge by the road out,
				# and away from BETA coming through the town was out into the fields; THE SEAWALL 2026-12-05 #15, the Developer:
				# "civs seem to be fleeing out the city into the wild and being eaten"). The nearest turn whose end is no further
				# from the town's middle than the square; none: straight away as before.
				var md := Vector2(muster.x - centre.x, muster.z - centre.z).length() + 40.0
				for t in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
					var aw := away.rotated(Vector3.UP, t)
					if Vector2(muster.x + aw.x * 160.0 - centre.x, muster.z + aw.z * 160.0 - centre.z).length() < md:
						away = aw
						break
				var start := _walk_snap(muster + away * 15.0)
				var c := _new_clump(start, n, "flee", _walk(start, _walk_snap(muster + away * 160.0)), RUN)
				c["flee_t"] = 6.0
				c["away"] = true
				if _log:
					LogBatch.out("EVAC %.1f the square breaks: %d run for the streets" % [m.mission_t, n])
		if panic != bool(mc.get("was_panic", false)):
			mc["was_panic"] = panic
			crowd.clump_set(int(mc["h"]), muster, float(mc["yaw"]), 1.6 if panic else 0.0, 1.35 if panic else 0.85)


## One clump's tick (the walk's body, as it always was): its far ticks skipped, the Tank-class on it, its check for BETA
## close by, a queue's milling, its step along its way and what happens where the way ends.
func _clump_tick(i: int, c: Dictionary, st: String, dt: float) -> void:
	if int(c["people"]) <= 0 and st != "stop":
		_free_clump(c, true)
		return
	var cdt := dt
	var pd := Vector2((c["pos"] as Vector3).x - m.player.pos.x, (c["pos"] as Vector3).z - m.player.pos.z).length() if m != null and m.player != null else 0.0
	if int(c["latched"]) <= 0 and st != "flee" and pd > CROWD_MID and not (Game.swarm != null and Game.swarm.in_zoom(c["pos"])):
		# (CROWD_MID..CROWD_FAR every 2nd tick, further every CROWD_FAR_EVERY-th: by bus stop, the Performance session 2026-12-05)
		c["ldt"] = float(c.get("ldt", 0.0)) + dt
		if (Engine.get_physics_frames() + i) % (CROWD_FAR_EVERY if pd > CROWD_FAR else 2) != 0:
			return
		cdt = float(c["ldt"])
	c["ldt"] = 0.0
	# Tank-class clinging to a crowd: they die where they stand.
	if int(c["latched"]) > 0:
		c["lat_acc"] = float(c["lat_acc"]) + cdt * int(c["latched"])
		if float(c["lat_acc"]) >= 1.0:
			_crowd_hit(c, 0.0, "gnaw")
			c["lat_acc"] = 0.0
	c["chk_t"] = float(c["chk_t"]) - cdt
	if float(c["chk_t"]) <= 0.0:
		c["chk_t"] = 0.4 + _rng.randf() * 0.2
		var _cq := Hitch.ts()
		_crowd_check(c)
		if _cq != 0:
			_ck_us += Time.get_ticks_usec() - _cq
	if st == "stop":
		# (a bus stop's queue stands where it is: drawn again only when it starts or stops milling)
		var pk := bool(c.get("panic", false))
		if pk != bool(c.get("was_panic", false)):
			c["was_panic"] = pk
			crowd.clump_set(int(c["h"]), c["pos"], float(c["yaw"]), 1.6 if pk else 0.0, 1.35 if pk else 0.9)
		return
	var pos: Vector3 = c["pos"]
	var gait := 1.0
	var spread := 1.15
	match st:
		"walk", "flee":
			var tgt: Vector3 = c["path"][int(c["wi"])] if int(c["wi"]) < (c["path"] as Array).size() else muster
			var to := Vector3(tgt.x - pos.x, 0, tgt.z - pos.z)
			var sp := float(c["speed"]) * (pressure.walk_k() if pressure != null else 1.0)  # (a lull: they run for it)
			if st == "flee":
				c["flee_t"] = float(c["flee_t"]) - cdt
				sp = RUN * 1.1
				gait = 2.0
				spread = 2.0
				if float(c["flee_t"]) <= 0.0:
					c["state"] = "walk"
			elif sp >= RUN:
				gait = 1.8
				spread = 1.5
			if to.length() < 4.0:
				c["wi"] = int(c["wi"]) + 1
				if int(c["wi"]) >= (c["path"] as Array).size():
					if bool(c.get("below", false)):
						# (down the stair: the ledger's "in town", out of the world till the order)
						in_town += int(c["people"])
						shelter_walking -= int(c["people"])
						c["below"] = false
						_free_clump(c, false)
						return
					if c.has("stop"):
						if bool(c.get("away", false)):
							# (they ran from the queue: back to it once it's clear there, till then they stay where they ran to; not for
							# long: the buses are there, they go back for them anyway, EvacStops.HOLD_MAX)
							c["hold_t"] = float(c.get("hold_t", 0.0)) + cdt
							if stops.can_return(c) or float(c["hold_t"]) > EvacStops.HOLD_MAX:
								c["hold_t"] = 0.0
								c["away"] = false
								c["path"] = [stops.spot_of(c) + Vector3(_rng.randf_range(-4.0, 4.0), 0.0, _rng.randf_range(-4.0, 4.0))]
								c["wi"] = 0
								c["state"] = "walk"
							else:
								c["wi"] = (c["path"] as Array).size() - 1
							return
						stops.join(c)  # (at the stop: into the queue)
						_free_clump(c, false)
						return
					if bool(c.get("away", false)) or Vector2(pos.x - muster.x, pos.z - muster.z).length() > EvacPaths.MUSTER_CLEAR + 12.0:
						# (they ran from something: now on to the square, round the houses)
						c["away"] = false
						c["path"] = _walk_muster(pos)
						c["wi"] = 0
						return
					# At the muster: they join the crowd waiting there.
					waiting += int(c["people"])
					_arrived += int(c["people"])
					_free_clump(c, false)
					_muster_figs()
					return
			else:
				var step := to.normalized() * minf(sp * cdt, to.length())
				pos += step
				c["yaw"] = atan2(-step.x, -step.z)
		"trapped":
			gait = 0.0
			spread = 0.8
			_trapped_tick(c, cdt)
	c["pos"] = pos
	if c["proxy"] != null:
		c["proxy"].pos = pos
		c["proxy"].sim_pos = pos
	crowd.clump_set(int(c["h"]), pos, float(c["yaw"]), gait, spread)


## Who's near a crowd: exposed to the BETA (the registry), and running from the ones close by.
func _crowd_check(c: Dictionary) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var pos: Vector3 = c["pos"]
	# (a bus stop's people, a street from their stop: they run only from what's on top of them, EvacStops.WALK_FLEE_R)
	var rr := (FLEE_R if not c.has("stop") and String(c["state"]) != "stop" else EvacStops.WALK_FLEE_R) if String(c["state"]) != "muster" else 160.0
	# (by bus stop: off EvacStops' grid of the BETA, not a scan of every one of them per crowd)
	var near: Dictionary = Scan.nearest(sw, pos, rr) if stops == null else stops.near_beta(pos, rr)
	if c["proxy"] != null:
		c["proxy"].exposed = not near.is_empty() or float(sw.nearest(pos)[0]) < 650.0 or not (Scan.nearest(sw, pos, 420.0) if stops == null else stops.near_beta(pos, 420.0)).is_empty()
	if near.is_empty():
		return
	var bp: Vector3 = Swarm.bpos(near)
	match String(c["state"]):
		"walk":
			# Away from it (down the streets, round the houses), then on to the square (by bus stop: back to their stop).
			c["state"] = "flee"
			c["flee_t"] = 3.5
			var away := Vector3(pos.x - bp.x, 0, pos.z - bp.z).normalized()
			var to_m := Vector3(muster.x - pos.x, 0, muster.z - pos.z).normalized()
			var dir := (away * 0.7 + to_m * 0.5).normalized() if not c.has("stop") else away
			# (a bus stop's people: a straight dash of EvacStops.RUN_D m, no search; they're on their stop's street)
			c["path"] = _run_from(pos, dir) if not c.has("stop") else [stops.run_to(pos, dir)]
			c["wi"] = 0
			c["away"] = true
		"muster":
			c["flee_t"] = 3.0


## THE MARCH in the town (REFUGEE (NEW)'s Fort-class: "it drives into the town unless 4 TSFs bring it down"): twice a second
## a Fort-class on its legs (not dead, not slumped) crushes the people of every crowd within FORT_KILL_R of it, and
## near the quay it stops the gangways like any BETA there (_sea_blocked).
const FORT_KILL_R := 75.0
var _fort_t := 0.0
var _fort_in := false
var _fort_log_t := 0.0


func _fort_tick(dt: float) -> void:
	_fort_t -= dt
	if _fort_t > 0.0 or not authority or closed:
		return
	_fort_t = 0.5
	var any_in := false
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and not f.down:
			any_in = _fort_one(f) or any_in
	if any_in and not _fort_in:
		_alert("FORT-CLASS IN THE TOWN")
	_fort_in = any_in


## One Fort-class on the town (the host's, every 0.5 s): the crowds under it, the sea route it blocks. True if it's in.
func _fort_one(f: FortClass) -> bool:
	var fp: Vector3 = f.pos
	var fd := Vector2(fp.x - centre.x, fp.z - centre.z).length()
	_fort_log_t -= 0.5
	if _log and _fort_log_t <= 0.0 and f.marching:
		_fort_log_t = 30.0
		LogBatch.out("EVAC %.1f the Fort-class %.0f m from the town's middle%s" % [m.mission_t, fd, " (fighting)" if f.target != null else ""])
	var inside := fd < float(cfg.get("r", 380.0)) + 80.0
	if inside and not _fort_in and _log:
		LogBatch.out("EVAC %.1f the Fort-class walks into the town at (%.0f, %.0f)" % [m.mission_t, fp.x, fp.z])
	for c in clumps.duplicate():
		if int(c["people"]) > 0 and Vector2(fp.x - c["pos"].x, fp.z - c["pos"].z).length() < FORT_KILL_R:
			_crowd_hit(c, 0.0, "fort")
	if by_sea and Vector2(fp.x - muster.x, fp.z - muster.z).length() < SEA_BLOCK_R + 60.0 and not _sea_blocked:
		_sea_blocked = true
		_sea_block_t = 0.5
	return inside


## UNDERFOOT (the Developer 2026-11-03, player-debug 10-33-41 #5: "should be able to step on people (need to watch FF)"):
## a TSF on the ground over a crowd crushes the people under its feet (left flat, as the Grappler-class's), again each
## time it has moved STOMP_STEP on: friendly fire on the misconduct ladder (Misconduct.host_crush). Human pilots only.
const STOMP_EVERY := 0.2  # s
const STOMP_AGL := 3.0  # m: on its feet (a landing's touchdown too)
const STOMP_R := 4.5  # m: what its feet cover
const STOMP_STEP := 4.0  # m it moves before it crushes again where it stands
var _stomp_t := 0.0
var _stomp_at := {}  # slot -> where it last crushed


func _stomp_tick(dt: float) -> void:
	_stomp_t += dt
	if _stomp_t < STOMP_EVERY or clumps.is_empty():
		return
	_stomp_t = 0.0
	var feet := []  # [slot, pos, counts as its friendly fire]
	var p = m.player
	if p != null and p.alive and p.phase == "mech" and p.agl < STOMP_AGL:
		feet.append([Net.my_slot, p.pos, true])
	for w in s.flight.values():
		# (the human pilots only: the AI wing's feet keep off the crowds)
		if w != null and w.alive and w.phase == "mech" and w.agl < STOMP_AGL and w.slot != Net.my_slot and Net.online() and Net.is_human(w.slot):
			feet.append([w.slot, w.pos, true])
	for f in feet:
		var at: Vector3 = f[1]
		var last: Vector3 = _stomp_at.get(f[0], Vector3.INF)
		if last != Vector3.INF and Vector2(at.x - last.x, at.z - last.z).length() < STOMP_STEP:
			continue
		for c in clumps.duplicate():
			if int(c["people"]) <= 0 or String(c["state"]) in ["gone", "left"]:
				continue
			var cr := 14.0 if String(c["state"]) in ["muster", "stop"] else 9.0  # (its proxy's radius: where its figures stand)
			var d := Vector2(at.x - c["pos"].x, at.z - c["pos"].z).length()
			if d > cr + STOMP_R * 0.5:
				continue
			var n := maxi(1, roundi(float(c["people"]) * minf(STOMP_R * STOMP_R / (cr * cr), 1.0)))
			var before := dead
			_crowd_hit(c, float(n) * 10.0, "stomp")
			var killed := dead - before
			if killed <= 0:
				continue
			_stomp_at[f[0]] = at
			if m.misconduct != null and bool(f[2]):
				m.misconduct.host_crush(int(f[0]), killed, at)
			if _log_stomp:
				LogBatch.out("EVAC %.1f UNDERFOOT slot %d crushed %d (crowd %d, %d left)" % [m.mission_t, int(f[0]), killed, int(c["id"]), int(c["people"])])
var _log_stomp := true
var _stomp_test := "--stomp-test" in OS.get_cmdline_user_args()  # (tests: at 20 s the player set down on a walking crowd, then walked through it)
var _st_c := {}


func _stomp_test_tick() -> void:
	if _st_c.is_empty():
		for c in clumps:
			if int(c["people"]) > 30 and String(c["state"]) != "muster":
				_st_c = c
				LogBatch.out("STOMP TEST: the player set down on a crowd of %d at (%.0f, %.0f)" % [int(c["people"]), c["pos"].x, c["pos"].z])
				break
		if _st_c.is_empty():
			return
	if clock > 26.0:
		return
	var p = m.player
	var at: Vector3 = _st_c["pos"] + Vector3((clock - 20.0) * 3.0 - 6.0, 0.0, 0.0)  # (walking through it at 3 m/s)
	at.y = Terrain.height(at.x, at.z)
	p.pos = at
	p.vel = Vector3.ZERO


## A BETA attack on a crowd (Allies routes Swarm hits on its registry here): people die.
func _crowd_hit(c: Dictionary, amount: float, kind: String) -> void:
	if not authority or String(c["state"]) == "gone":
		return
	_touch(c)
	if closed:
		_left_hit(c, kind)  # (everyone's already on the ledger, out, dead or left behind: the ones left standing still die)
		return
	if String(c["state"]) == "left":
		return
	c["hit_acc"] = float(c.get("hit_acc", 0.0)) + float(HIT_PEOPLE.get(kind, maxf(amount / 10.0, 0.3)))
	# (the square's / the quay's crowd: no more than are really waiting there: its figure count is refreshed only now and
	# then while the ships board, and its stale head count was killed again - the dead over the town's total, a REFUGEE v3 find)
	var n := mini(int(floor(float(c["hit_acc"]))), int(c["people"]) if String(c["state"]) != "muster" else mini(int(c["people"]), waiting))
	if n <= 0:
		return
	c["hit_acc"] = float(c["hit_acc"]) - n
	c["people"] = int(c["people"]) - n
	dead += n
	if pressure != null:
		pressure.scream_at(c["pos"], n)  # (the dying heard where they fall)
		pressure.feed(c["pos"], kind)  # (THE FEEDING: a Soldier- or Tank-class stops to eat)
	var flat := kind == "grappler"  # (THE PANCAKES: a Grappler-class crushes them flat)
	if String(c["state"]) == "stop":
		stops.on_hit(c, n, kind, flat or kind == "stomp")  # (a bus stop's queue: off the queue, figures fall where they stood)
		_poke_net(false)
		return
	if kind == "tsf" or kind == "stomp":
		# A TSF's rounds (scripts/misconduct.gd), or its feet (_stomp_tick: crushed flat): the people fall all the
		# same, but it's not the BETA in the square (evac control's own reaction is the misconduct ladder's).
		if String(c["state"]) == "muster":
			waiting = maxi(waiting - n, 0)
			crowd.clump_figs(int(c["h"]), _figs(waiting), true, kind == "stomp")
		else:
			crowd.clump_figs(int(c["h"]), _figs(int(c["people"])), true, kind == "stomp")
			if int(c["people"]) <= 0:
				_free_clump(c, true)
		_poke_net(false)
		return
	if String(c["state"]) == "muster":
		waiting = maxi(waiting - n, 0)
		crowd.clump_figs(int(c["h"]), _figs(waiting), true, flat)
		if m.mission_t - _muster_hit_t > 25.0:
			if m.mission_t - _muster_hit_t > 120.0:
				_cam(muster, "EVAC CONTROL - %s" % town_name, "BETA ON THE QUAY" if by_sea else "BETA IN THE SQUARE", 6.0)
			_muster_hit_t = m.mission_t
			_alert("BETA ON THE QUAY - THE CROWD" if by_sea else "BETA IN THE SQUARE - THE CROWD")
			_say_throttled("square", ["st_rf_ev_square"], 30.0, true)
			_hot = muster
	else:
		crowd.clump_figs(int(c["h"]), _figs(int(c["people"])), true, flat)
		if m.mission_t - _crowd_hit_t > 20.0:
			_crowd_hit_t = m.mission_t
			_alert("CIVILIANS UNDER ATTACK")
	if int(c["people"]) <= 0 and String(c["state"]) != "muster":
		_free_clump(c, true)
	_poke_net(false)


## THE PEOPLE LEFT STANDING (THE SEAWALL, the Developer 2026-11-09: "hard as fuck civvies here tanking grapplers": once the evacuation
## closed, the crowds still on the streets were "left behind" with no head count, so a BETA standing over them killed nobody and the
## KILLED figure hardly moved): each blow of any class now takes at least one figure of a left crowd, who fall as ever (red, screams,
## the pancake under a Grappler-class), and the people they stand for go from the "left" ledger to "dead". Host only.
func _left_hit(c: Dictionary, kind: String) -> void:
	if kind in ["tsf", "stomp"]:
		return  # (our own fire and feet: not the BETA's doing, nothing moves on the ledger)
	var h := int(c["h"])
	var figs := crowd.fig_count(h)
	if figs <= 0:
		if String(c["state"]) == "left":
			_free_clump(c, true)
		return
	var hit := maxi(1, ceili(float(HIT_PEOPLE.get(kind, 1.0)) / 4.0))  # (figures a blow takes: a bite or a claw one, a trample or a Destroyer-class's step a few)
	var nf := mini(hit, figs)
	var ppl := mini(nf * k, left)
	left -= ppl
	dead += ppl
	crowd.clump_figs(h, figs - nf, true, kind == "grappler")
	if pressure != null:
		pressure.scream_at(c["pos"], ppl)
		pressure.feed(c["pos"], kind)
	if figs - nf <= 0 and String(c["state"]) == "left":
		_free_clump(c, true)
	_poke_net(false)


# --- the moments: breakdown, bridge, trapped, the last convoy, the ships ---

func _breakdown_arm() -> void:
	var bp := _v3(cfg.get("breakdown", cfg.get("c", [0, 0])))
	var main: PackedVector3Array = routes.get("main", PackedVector3Array())
	var bi := _nearest_idx(main, bp)
	if not main.is_empty():
		bp = main[bi]  # (on the road the convoys really drive: they stop where they are)
	var pick = null
	for cv in convoys:
		if String(cv["state"]) != "road":
			continue
		var lead = _lead_of(cv)
		if lead != null and _nearest_idx(main, lead.pos) <= bi:
			pick = cv
			break
	if pick == null:
		for cv in convoys:
			if String(cv["state"]) == "wait" and not bool(cv["last"]):
				_depart(cv, mini(waiting, _cap_alive(cv)))
				pick = cv
				break
	if pick == null:
		bd = {"state": "none"}
		return
	bd = {"cv": pick, "pt": bp, "state": "armed", "left": float(cfg.get("breakdown_s", 70.0)), "t": 0.0}
	if _log:
		LogBatch.out("EVAC %.1f breakdown armed: convoy %d breaks down at (%.0f, %.0f)" % [m.mission_t, pick["id"], bp.x, bp.z])


func _breakdown_tick(dt: float) -> void:
	if bd.is_empty() or String(bd["state"]) in ["fixed", "lost", "none"]:
		return
	var cv: Dictionary = bd["cv"]
	var lead = _lead_of(cv)
	if lead == null or String(cv["state"]) == "lost":
		bd["state"] = "lost"
		_alert("THE BROKEN-DOWN CONVOY IS LOST")
		return
	bd["t"] = float(bd["t"]) + dt
	s.points["evac_breakdown"] = lead.pos
	match String(bd["state"]):
		"armed":
			if lead.pos.distance_to(bd["pt"]) < 40.0 or float(bd["t"]) > 60.0:
				for u in cv["units"]:
					if u.alive:
						Game.allies.halt(u, true)
				bd["state"] = "broken"
				_alert("CONVOY %d BROKEN DOWN" % int(cv["id"]))
				_cam(lead.pos, "CONVOY %d" % int(cv["id"]), "BROKEN DOWN", 6.0, lead)
				# (said when it happens: the beat's cues used to call it up to a minute before, the convoy still rolling)
				_say("st_rf_dr_breakdown", true)
				_say("st_rf_ev_breakdown")
				_say("st_rf_01_breakdown")
				if _log:
					LogBatch.out("EVAC %.1f convoy %d BROKEN DOWN at (%.0f, %.0f)" % [m.mission_t, cv["id"], lead.pos.x, lead.pos.z])
		"broken":
			# The crew work only while nothing's on them.
			var busy: bool = Game.swarm != null and not Scan.nearest(Game.swarm, lead.pos, 90.0).is_empty()
			if not busy:
				bd["left"] = float(bd["left"]) - dt
			m.hud.evac_note = "REPAIR %d%%%s" % [roundi(100.0 * (1.0 - float(bd["left"]) / float(cfg.get("breakdown_s", 70.0)))), " - BETA ON THEM" if busy else ""]
			if float(bd["left"]) <= 0.0:
				for u in cv["units"]:
					if u.alive:
						Game.allies.halt(u, false)
				bd["state"] = "fixed"
				m.hud.evac_note = ""
				if _log:
					LogBatch.out("EVAC %.1f convoy %d moving again" % [m.mission_t, cv["id"]])


func _lead_of(cv: Dictionary):
	for j in (cv["units"] as Array).size():
		if cv["units"][j].alive and not bool(cv["out"][j]):
			return cv["units"][j]
	return null


func _cap_alive(cv: Dictionary) -> int:
	var n := 0
	for j in (cv["units"] as Array).size():
		if cv["units"][j].alive:
			n += int(cv["caps"][j])
	return n


func _nearest_idx(pts: PackedVector3Array, p: Vector3) -> int:
	var best := 0
	var bd2 := INF
	for i in pts.size():
		var d := Vector2(pts[i].x - p.x, pts[i].z - p.z).length()
		if d < bd2:
			bd2 = d
			best = i
	return best


const BRIDGE_R := 90.0
var _bridge_watch := {}  # {g: the charge's group, t, cap}


func _bridge_tick(dt: float) -> void:
	if _bridge_watch.is_empty() or Game.swarm == null:
		return
	_bridge_watch["t"] = float(_bridge_watch["t"]) + dt
	var bp := _v3(cfg.get("bridge", cfg.get("c", [0, 0])))
	var alive := 0
	var there := false
	var gi = s.groups.get(String(_bridge_watch["g"]))
	if gi != null:
		for b in Game.swarm.nest_blobs(int(gi)):
			for cr in b["creatures"]:
				if Swarm.balive(cr):
					alive += 1
					if Vector2(Swarm.bpos(cr).x - bp.x, Swarm.bpos(cr).z - bp.z).length() < BRIDGE_R:
						there = true
	var capped := float(_bridge_watch["t"]) >= float(_bridge_watch["cap"])
	if alive == 0 or there or capped:
		var why := "the charge is dead: it holds" if alive == 0 else ("the charge is on it" if there else "%.0f s" % float(_bridge_watch["t"]))
		_bridge_watch = {}
		if _log:
			LogBatch.out("EVAC %.1f the bridge watch: %s" % [m.mission_t, why])
		if alive > 0:
			_bridge()
			if Net.online():
				_send_fx({"k": "bridge"})
			_say("st_rf_ev_bridge", true)
			_say("st_rf_01_detour")


## The bridge goes: a blast and a column of dust where it was; anything on it goes with it; every
## convoy that hasn't crossed takes the detour (and every one after).
func _bridge() -> void:
	var bp := _v3(cfg.get("bridge", cfg.get("c", [0, 0])))
	if Game.bombing != null:
		Game.bombing.explosion(bp + Vector3(0, 2, 0), 0.9, true)
		for i in 4:
			Game.bombing.burn_puff(bp + Vector3(_rng.randf_range(-25, 25), 4.0 + i * 6.0, _rng.randf_range(-25, 25)), 2.2)
	if String(s.beat.get("id", "")) == "comp_br" and m.hud != null:
		# (every machine: the beat's own text was about the charge on its way)
		m.hud.objective = "THE BRIDGE IS DOWN - COVER THE DETOUR"
		m.hud.objective_key = "THE CONVOYS ARE ON THE FIELD ROAD: GET OVER THERE"
	if not authority:
		return
	route_now = "alt" if routes.has("alt") else "main"
	var main: PackedVector3Array = routes.get("main", PackedVector3Array())
	_bridge_idx = _nearest_idx(main, bp)
	var alt: PackedVector3Array = routes.get(route_now, main)
	for cv in convoys:
		if String(cv["state"]) != "road":
			continue
		for j in (cv["units"] as Array).size():
			var u = cv["units"][j]
			if not u.alive or bool(cv["out"][j]):
				continue
			if Vector2(u.pos.x - bp.x, u.pos.z - bp.z).length() < 32.0:
				Game.allies._hurt(u, 999.0, "destroyer")  # (on it when it went)
				continue
			if _nearest_idx(main, u.pos) <= _bridge_idx and route_now == "alt":
				var pts := _route_from(alt, u.pos)
				pts.append(u.route[u.route.size() - 1])
				Game.allies.drive(u, pts, null if j == 0 else cv["units"][j - 1], 24.0, 15.0)
				cv["route"] = "alt"
	if _log:
		LogBatch.out("EVAC %.1f BRIDGE DOWN at (%.0f, %.0f): the convoys take the %s route" % [m.mission_t, bp.x, bp.z, route_now])
	_alert("THE BRIDGE IS DOWN - CONVOYS ON THE DETOUR")


func _trapped_start() -> void:
	var tp := _g(layout["trapped"]) if layout.has("trapped") else _v3(cfg.get("trapped", cfg.get("c", [0, 0])))
	var n := mini(maxi(in_town, 0), 150)
	if n < 20:
		n = mini(waiting, 80)  # (everyone's left the streets: a group that went back for someone)
		waiting -= n
		_muster_figs()
	else:
		in_town -= n
	if n <= 0:
		trapped = {"state": "none"}
		return
	var c := _new_clump(tp, n, "trapped", _walk_muster(tp), RUN)
	trapped = {"c": c, "state": "trapped", "clear_t": 0.0, "t": 0.0}
	_alert("CIVILIANS TRAPPED - %d PEOPLE" % n)
	_cam(tp, "STREET CAMERA - %s" % town_name, "CIVILIANS TRAPPED", 6.0)
	if _log:
		LogBatch.out("EVAC %.1f %d civilians TRAPPED at (%.0f, %.0f)" % [m.mission_t, n, tp.x, tp.z])


func _trapped_tick(c: Dictionary, dt: float) -> void:
	if trapped.is_empty() or trapped.get("c") != c:
		return
	trapped["t"] = float(trapped["t"]) + dt
	var sw = Game.swarm
	var clear: bool = sw != null and Scan.nearest(sw, c["pos"], 130.0).is_empty() and _mass_edge(c["pos"]) > 200.0
	trapped["clear_t"] = float(trapped["clear_t"]) + dt if clear else 0.0
	if _log and fmod(float(trapped["t"]), 10.0) < dt and sw != null:
		var na: Dictionary = Scan.nearest(sw, c["pos"], 400.0)
		LogBatch.out("EVAC %.1f trapped street: %d people, nearest hunting BETA %s, nearest mass %.0f m, clear %.1f s" % [m.mission_t, int(c["people"]),
			("%.0f m" % (c["pos"] as Vector3).distance_to(Swarm.bpos(na))) if not na.is_empty() else "> 400 m", _mass_edge(c["pos"]), float(trapped["clear_t"])])
	if float(trapped["clear_t"]) >= 5.0 and float(trapped["t"]) > 12.0:
		c["state"] = "walk"
		c["speed"] = RUN
		trapped["state"] = "out"
		_alert("THE TRAPPED CIVILIANS ARE RUNNING FOR %s" % sq_name())
		if _log:
			LogBatch.out("EVAC %.1f the trapped civilians are out (%d)" % [m.mission_t, c["people"]])


func _last_call(mode: String) -> void:
	_last_called = true
	_last_t = clock
	_last_mode = mode
	_board_said = {}
	if by_sea:
		_last_mode = "ships"  # (by sea every call is the ships': no convoy to call)
		if authority and _log:
			LogBatch.out("EVAC %.1f SEA THE LAST CALL: everyone to the quay; %d waiting, %d in town, %d walking; %d ships alongside, %d coming in" % [m.mission_t, waiting, in_town,
				_walking_people(), _sea_alongside().size(), ships.filter(func(x): return String(x["state"]) == "inbound").size()])
		return
	if not authority:
		return  # (a client: only that it's called, for the boarding countdown on its HUD: the host runs the rest)
	if stops != null:
		# (by bus stop: no last convoy. Everyone still below comes up at once (EvacStops' release x3), every bus loads what it can)
		_last_mode = "stops"
		_last_rolling = true
		if _log:
			LogBatch.out("EVAC %.1f THE LAST CALL by bus stop: %d queuing, %d in town, %d walking; %s" % [m.mission_t, waiting, in_town, _walking_people(), stops.log_line()])
		return
	if mode == "ships":
		# (the ships are the way out now: the convoy held back for a last run goes as any other, with whoever
		# reaches the lot; it used to sit there, empty, while people who missed the ships were left behind)
		for cv in convoys:
			if bool(cv["last"]) and String(cv["state"]) == "wait":
				cv["last"] = false
				cv["t"] = minf(float(cv["t"]), clock)
		return
	var any := false
	for cv in convoys:
		if String(cv["state"]) == "wait":
			if _cap_alive(cv) <= 0:
				cv["state"] = "lost"  # (burned where it was queued: it isn't the last convoy, nothing is going in it)
				continue
			cv["last"] = true
			any = true
	if not any:
		_last_rolling = true
		_last_out = true
		_last_fate = "none"
		_no_transport = true
		_alert("NO TRANSPORT LEFT")
	elif _log:
		LogBatch.out("EVAC %.1f BOARDING the last convoy: %d at the buses, %d still coming; rolls in %.0f s at the latest" % [m.mission_t, waiting, in_town + _walking_people(), board_left()])


const LAST_HOLD := 10.0
## The last convoy's boarding (the Developer 2026-10-21, report #17: "it's not clear what's happening, the
## loading phase takes too long": 55 s of HOLD WHILE THEY LOAD, no count, no clock, the waiting crowd
## climbing while the buses sat there). It goes when everyone's in, or at LAST_MAX s with whoever's aboard
## (LAST_CAP: even with nobody at the lot yet), and the HUD counts it down: BOARDING n AT THE BUSES, m STILL
## COMING, ROLLS IN 0:ss (the objective's note and the evacuation panel; hud.evac "board"). Evacuation
## control and the driver call the boarding as it goes (_board_tick), only while it's true. Whoever is still
## walking in when it rolls is left behind: shorter is harder, not kinder.
const LAST_MAX := 40.0
const LAST_CAP := 60.0
var _rolled_t := -1.0  # (the evacuation clock the last convoy rolled at: the until "rolled_for")
var _board_said := {}  # boarding line id -> true (once each per call)


## Seconds until the last convoy rolls at the latest (-1: not boarding: not called, ships, or gone).
func board_left() -> float:
	if not _last_called or _last_mode in ["ships", "stops"] or _last_rolling or closed or stops != null:
		return -1.0
	var el := clock - _last_t
	var left_s := maxf(LAST_MAX, LAST_HOLD) - el
	if left_s <= 0.0 and waiting <= 0:
		left_s = LAST_CAP - el  # (nobody at the lot yet: it waits for the first of them, LAST_CAP at most)
	return maxf(left_s, 0.0)


## The boarding's calls (host): people still walking in, twenty seconds, ten. Each once, only while it's
## true (the convoy still loading, people at the lot or on their way).
func _board_tick(walking_people: int) -> void:
	var left_s := board_left()
	if left_s < 0.0 or clock - _last_t < 12.0:
		return
	if not _board_said.has("still") and walking_people + in_town > 40 and left_s > 22.0:
		_board_said["still"] = true
		_say("st_rf_ev_board")
	elif not _board_said.has("20") and left_s <= 20.0 and left_s > 12.0 and waiting + walking_people > 0:
		_board_said["20"] = true
		_say("st_rf_ev_board_20")
	elif not _board_said.has("10") and left_s <= 10.0 and left_s > 4.0 and waiting > 0:
		_board_said["10"] = true
		_say("st_rf_dr_board_10")


## The objective's note while the last convoy boards (every machine: the counts are the host's).
func _board_hud() -> void:
	var left_s := board_left() if authority else (_next_cache if _last_called and not _last_rolling and _last_mode != "ships" and not closed else -1.0)
	var mine := String(m.hud.objective_note).begins_with("BOARDING")
	if left_s < 0.0:
		if mine:
			m.hud.objective_note = ""
		return
	if m.hud.objective_note != "" and not mine:
		return  # (the laser advisory's note, a timer: theirs)
	# (the people on foot: the panel's count of this tick, _hud: one walk of the clumps for both)
	m.hud.objective_note = "BOARDING: %d AT THE BUSES - %d STILL COMING - ROLLS IN 0:%02d" % [waiting, in_town + (_hud_walk if _hud_ok else _walking_people()), int(ceilf(left_s))]
	if _hud_par and _hud_ok and _hud_walk != _walking_people():
		_hud_pn[1] += 1
		if _hud_pn[1] <= 12:
			LogBatch.out("EVAC HUD PARITY DIFF tick %d (%.2f): the BOARDING note's people on foot %d, the old way %d" % [Engine.get_physics_frames(), m.mission_t, _hud_walk, _walking_people()])


func _last_tick() -> void:
	if not _last_called or _last_mode in ["ships", "stops"] or _last_rolling or stops != null:
		return
	var walking := 0
	var walking_people := 0
	for i in _walk_list("the last call"):
		if String(clumps[i]["state"]) in ["walk", "flee"]:
			walking += 1
			walking_people += int(clumps[i]["people"])
	_board_tick(walking_people)
	# (never before LAST_HOLD s: the call goes out first, evacuation control, CP, "we don't move until
	# everyone's aboard"; with the square already empty it used to roll in the same frame, the call's talk skipped)
	# (after LAST_MAX s it goes with whoever's aboard; never empty while people are still on their way to it:
	# it used to leave with 0 aboard and 650 still walking in, "the last of them are boarding" over an empty lot)
	var late := clock - _last_t > LAST_MAX and (waiting > 0 or walking == 0 or clock - _last_t > LAST_CAP)
	if ((in_town <= 0 and walking == 0) or late) and clock - _last_t >= LAST_HOLD:
		var lasts := convoys.filter(func(cv): return bool(cv["last"]) and String(cv["state"]) == "wait")
		_last_rolling = true
		_rolled_t = clock
		if _log:
			LogBatch.out("EVAC %.1f BOARDING over after %.0f s: %d aboard, %d still coming (%s)" % [m.mission_t, clock - _last_t, waiting, in_town + walking_people,
				"everyone's in" if in_town <= 0 and walking == 0 else "time"])
		if waiting <= 0:
			# Nobody at the lot (the rest dead or cut off in the streets): nothing goes. It used to send every
			# convoy still parked out empty, a "LAST CONVOY ROLLING" inset over a dozen empty buses, then an escort.
			for cv in lasts:
				cv["state"] = "spare"
			_last_out = true
			_last_fate = "none"
			_alert("NOBODY LEFT AT THE LOT")
			if _log:
				LogBatch.out("EVAC %.1f the last convoy: nobody at the lot, nothing goes (%d convoys stay)" % [m.mission_t, lasts.size()])
			return
		# As many as it takes (standing room only: a convoy's seats and then some), the rest stay: not twelve
		# convoys with a handful each.
		var per := 0
		for t in cfg.get("mix", ["bus", "bus", "evac_truck"]):
			per += _cap_of(String(t))
		var need := clampi(ceili(float(waiting) / maxf(per * 1.25, 1.0)), 1, maxi(lasts.size(), 1))
		var each := ceili(float(waiting) / float(need))
		for k in lasts.size():
			if k < need:
				_depart(lasts[k], mini(each, waiting))
			else:
				lasts[k]["state"] = "spare"
				lasts[k]["last"] = false
		lasts = lasts.slice(0, need)
		if not lasts.is_empty():
			var u = _lead_of(lasts[0])
			if u != null:
				_cam(u.pos, "THE LAST CONVOY", "ROLLING", 6.0, u)


func _last_status() -> void:
	if not _last_rolling or _last_out or _last_mode in ["ships", "stops"] or stops != null:
		return
	var lasts := convoys.filter(func(cv): return bool(cv["last"]))
	var pending := false
	var any_out := false
	for cv in lasts:
		if String(cv["state"]) in ["road", "wait"]:
			pending = true
		if String(cv["state"]) == "out":
			any_out = true
	if not pending:
		_last_out = true
		_last_fate = "out" if any_out else "lost"
		if _log:
			LogBatch.out("EVAC %.1f the last convoy: %s" % [m.mission_t, _last_fate.to_upper()])
	elif _follow:
		var u = null
		for cv in lasts:
			if String(cv["state"]) == "road":
				u = _lead_of(cv)
				if u != null:
					break
		if u != null:
			s.points["evac_last"] = u.pos
			var behind: Vector3 = u.pos - u.vel.normalized() * 50.0 if u.vel.length() > 1.0 else u.pos
			if String(_esc.get("state", "")) == "blocked":
				# (stopped for what's on the road: the flight goes on ahead and clears it)
				var fwd := Vector3(-sin(u.yaw), 0, -cos(u.yaw))
				behind = u.pos + fwd * 110.0
				s.points["evac_last"] = Vector3(behind.x, Terrain.height(behind.x, behind.z), behind.z)
			s._lead_to = Vector3(behind.x, 0, behind.z)


# --- the last convoy's run: stop-start, an ambush, a stall, the open road ---
## The escort (exit "last") is ~3 km at a bus's pace: three minutes that must be tense, not a drive.
## The run is paced by where the last convoy is on its road (a share of it) and what's round it:
##   ROAD (from "road" on): BETA on the road ahead of the lead bus and it stops (the driver calls it,
##     the SL sends the flight ahead); clear for ESC_CLEAR s and it goes again ("Road's clear!"); it
##     won't wait more than ESC_WAIT s (it goes through them).
##   AMBUSH: a pack (the pack's "last_ambush" group) comes out of the fields onto the road ahead.
##   STALL: the lead bus's engine dies; the crew get it going only while nothing's within 90 m.
##   OPEN: the road's clear for ESC_OPEN m round it: the drivers floor it (ESC_FAST m/s) until
##     something's on the road again.
##   HALFWAY / LINE: evacuation control and CP count them home.
## The grade's evac knobs: "escort_ambush" (the pack's size x; 0: no ambush), "escort_stall" (false:
## none). Log: EVAC ESCORT lines.
const ESC_EVENTS := [{"at": 0.1, "do": "road"}, {"at": 0.28, "do": "ambush"}, {"at": 0.45, "do": "halfway"}, {"at": 0.56, "do": "stall"},
	{"at": 0.68, "do": "open"}, {"at": 0.86, "do": "line"}]
const ESC_BASE := 15.0  # m/s: a loaded bus on a bad road
const ESC_FAST := 21.0  # flat out on an open road
const ESC_SLOW := 9.0  # creeping through them
const ESC_CLEAR := 2.5
const ESC_WAIT := 22.0
const ESC_OPEN := 320.0
const ESC_STALL := 14.0
var _esc := {}  # {i: next event, road: bool, state: roll|blocked|stall, t, clear_t, fast, said: {}}
var _cum := {}  # route name -> PackedFloat32Array: metres along it at each point


func _route_len(rn: String) -> PackedFloat32Array:
	if not _cum.has(rn):
		var pts: PackedVector3Array = routes.get(rn, routes.get("main", PackedVector3Array()))
		var c := PackedFloat32Array()
		var acc := 0.0
		for i in pts.size():
			if i > 0:
				acc += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
			c.append(acc)
		_cum[rn] = c
	return _cum[rn]


## How far down its road (a share) a vehicle on it is.
func _progress(u, rn: String) -> float:
	var pts: PackedVector3Array = routes.get(rn, routes.get("main", PackedVector3Array()))
	var c := _route_len(rn)
	if pts.size() < 2 or c[c.size() - 1] <= 0.0:
		return 0.0
	var i := _nearest_idx(pts, u.pos)
	return clampf(c[i] / c[c.size() - 1], 0.0, 1.0)


func _escort_units() -> Array:
	var out := []
	for cv in convoys:
		if bool(cv["last"]) and String(cv["state"]) == "road":
			for j in (cv["units"] as Array).size():
				if cv["units"][j].alive and not bool(cv["out"][j]):
					out.append(cv["units"][j])
	return out


func _esc_pace(units: Array, top: float) -> void:
	for u in units:
		if top <= 0.0:
			Game.allies.halt(u, true)
		else:
			if u.top <= 0.0:
				Game.allies.halt(u, false)
			u.top = top


func _escort_tick(dt: float) -> void:
	if not _follow or not _last_rolling or _last_out or _last_mode == "ships" or Game.swarm == null:
		return
	var units := _escort_units()
	if units.is_empty():
		return
	var lead = units[0]
	var rn := String(convoys.filter(func(cv): return bool(cv["last"]) and String(cv["state"]) == "road")[0]["route"])
	var kn: Dictionary = cfg.get("knobs", {})
	if _esc.is_empty():
		_esc = {"i": 0, "road": false, "state": "roll", "t": 0.0, "clear_t": 0.0, "fast": false, "stalled": false, "said": {}}
		_esc_pace(units, ESC_BASE)
		if _log:
			LogBatch.out("EVAC %.1f ESCORT the last convoy rolls (%d vehicles, route %s, %.0f m)" % [m.mission_t, units.size(), rn, _route_len(rn)[_route_len(rn).size() - 1]])
	var f := _progress(lead, rn)
	_esc["t"] = float(_esc["t"]) + dt
	var fwd := Vector3(-sin(lead.yaw), 0, -cos(lead.yaw))
	var ahead: Dictionary = Scan.nearest(Game.swarm, lead.pos + fwd * 90.0, 95.0)
	if ahead.is_empty() and _mass_near(lead.pos + fwd * 90.0, 60.0):
		ahead = {"kind": "herd"}  # (a formation's mass rolling over the road, not broken off yet)
	# The scripted beats, as the convoy reaches them.
	while int(_esc["i"]) < ESC_EVENTS.size() and f >= float(ESC_EVENTS[int(_esc["i"])]["at"]):
		var ev: Dictionary = ESC_EVENTS[int(_esc["i"])]
		_esc["i"] = int(_esc["i"]) + 1
		_escort_event(String(ev["do"]), lead, fwd, kn)
	match String(_esc["state"]):
		"roll":
			_esc["calm_t"] = float(_esc.get("calm_t", 0.0)) - dt
			if bool(_esc["road"]) and not ahead.is_empty() and float(_esc["calm_t"]) <= 0.0:
				_esc["state"] = "blocked"
				_esc["t"] = 0.0
				_esc["clear_t"] = 0.0
				_esc_pace(units, 0.0)
				_esc_say("stop", "st_rf_dr_stop", 20.0)
				_esc_say("ahead", "st_rf_01_ahead", 35.0)
				_alert("BETA ON THE ROAD AHEAD - THE LAST CONVOY HAS STOPPED")
				s.points["evac_last"] = lead.pos + fwd * 90.0
				if _log:
					LogBatch.out("EVAC %.1f ESCORT blocked at %.0f%%: a %s on the road ahead" % [m.mission_t, f * 100.0, ahead.get("kind", "?")])
			elif bool(_esc.get("slow", false)) and float(_esc["calm_t"]) <= 0.0:
				_esc["slow"] = false
				_esc_pace(units, ESC_BASE)  # (through them: back up to speed)
			elif bool(_esc["fast"]) and Scan.nearest(Game.swarm, lead.pos, 200.0).size() > 0:
				_esc["fast"] = false
				_esc_pace(units, ESC_BASE)
			elif not bool(_esc["fast"]) and f >= 0.68 and Scan.nearest(Game.swarm, lead.pos, ESC_OPEN).is_empty():
				_esc["fast"] = true
				_esc_pace(units, ESC_FAST)
				_esc_say("fast", "st_rf_dr_fast", 40.0)
				if _log:
					LogBatch.out("EVAC %.1f ESCORT the road's open at %.0f%%: flat out" % [m.mission_t, f * 100.0])
			elif ahead.is_empty() and not Scan.nearest(Game.swarm, lead.pos - fwd * 140.0, 150.0).is_empty():
				_esc_say("behind", "st_rf_03_behind", 45.0)  # (the tide catching them up from behind)
		"blocked":
			_esc["clear_t"] = float(_esc["clear_t"]) + dt if ahead.is_empty() else 0.0
			if float(_esc["clear_t"]) >= ESC_CLEAR or float(_esc["t"]) >= ESC_WAIT:
				var through := float(_esc["t"]) >= ESC_WAIT and float(_esc["clear_t"]) < ESC_CLEAR
				_esc["state"] = "roll"
				_esc["calm_t"] = 15.0 if through else 6.0  # (moving again: not stopped again at once for the same ones)
				_esc["slow"] = through
				_esc_pace(units, ESC_SLOW if through else ESC_BASE)
				_esc_say("go", "st_rf_dr_through_them" if through else "st_rf_dr_clear", 15.0, true)
				if _log:
					LogBatch.out("EVAC %.1f ESCORT %s after %.0f s" % [m.mission_t, "going through them" if through else "the road's clear: moving", float(_esc["t"])])
		"stall":
			var busy: bool = not Scan.nearest(Game.swarm, lead.pos, 90.0).is_empty()
			if not busy:
				_esc["stall_left"] = float(_esc["stall_left"]) - dt
			m.hud.evac_note = "THE LAST CONVOY: ENGINE %d%%%s" % [roundi(100.0 * (1.0 - float(_esc["stall_left"]) / ESC_STALL)), " - BETA ON THEM" if busy else ""]
			if float(_esc["stall_left"]) <= 0.0:
				_esc["state"] = "roll"
				m.hud.evac_note = ""
				_esc_pace(units, ESC_BASE)
				_esc_say("restart", "st_rf_dr_moving", 0.0, true)
				if _log:
					LogBatch.out("EVAC %.1f ESCORT the engine's caught: moving" % m.mission_t)


## Is a formation's mass (living, not yet broken off) within r of p's edge?
## Distance to the nearest formation edge that still has anyone in it (Swarm.nearest counts every
## awake formation, a wiped-out or wholly broken-off one too: the trapped street never came clear with
## the dead pack's empty formation parked on it, and "it's gone quiet" never was). Which formations
## still hold anyone: looked at once a second.
var _live_blobs := {}  # blob index -> true
var _live_t := -1.0


func _mass_edge(p: Vector3) -> float:
	var sw = Game.swarm
	if sw == null:
		return INF
	if m.mission_t - _live_t >= 1.0 or _live_t < 0.0:
		_live_t = m.mission_t
		_live_blobs = {}
		for i in sw.blobs.size():
			var b: Dictionary = sw.blobs[i]
			if b.get("asleep", false) or b.get("gone", false):
				continue
			if Scan.massed(sw, b):  # (THE BETA STORE stage 3: the native walk of the formation's rows)
				_live_blobs[i] = true
	var best := INF
	for i in _live_blobs:
		var b: Dictionary = sw.blobs[i]
		var d := Vector2(p.x - b["pos"].x, p.z - b["pos"].z)
		var e := Vector2(d.x / float(b["rx"]), d.y / float(b["rz"])).length()
		best = minf(best, (e - 1.0) * minf(float(b["rx"]), float(b["rz"])))
	return best


func _mass_near(p: Vector3, r: float) -> bool:
	for b in Game.swarm.blobs:
		if b.get("asleep", false):
			continue
		var d := Vector2(p.x - b["pos"].x, p.z - b["pos"].z)
		var e := Vector2(d.x / float(b["rx"]), d.y / float(b["rz"])).length()
		if (e - 1.0) * minf(float(b["rx"]), float(b["rz"])) > r:
			continue
		if Scan.massed(Game.swarm, b):
			return true
	return false


func _escort_event(what: String, lead, fwd: Vector3, kn: Dictionary) -> void:
	match what:
		"road":
			_esc["road"] = true
		"ambush":
			var k := float(kn.get("escort_ambush", 1.0))
			if k <= 0.0 or not (s.groups as Dictionary).has("last_ambush"):
				return
			# Onto the road ~380 m ahead of the lead bus, out of the fields on the flank's side (the pack lies
			# out on the flank axis: "advance" brings it in from 600 m that way).
			var at: Vector3 = lead.pos + fwd * 380.0
			s.points["evac_ambush"] = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
			s._cue([m.mission_t, "wake", "last_ambush"])
			s._cue([m.mission_t, "advance", "last_ambush", "evac_ambush", 19.0, 600.0])
			_alert("CONTACT - THE FIELDS BESIDE THE ROAD")
			_esc_say("ambush", "st_rf_02_ambush", 0.0, true)
			if _log:
				LogBatch.out("EVAC %.1f ESCORT ambush: a pack out of the fields onto the road at (%.0f, %.0f)" % [m.mission_t, at.x, at.z])
		"halfway":
			_esc_say("halfway", "st_rf_ev_halfway", 0.0)
		"stall":
			if not bool(kn.get("escort_stall", true)) or String(_esc["state"]) != "roll":
				return
			_esc["state"] = "stall"
			_esc["stall_left"] = ESC_STALL
			_esc_pace(_escort_units(), 0.0)
			_alert("THE LAST CONVOY'S LEAD BUS HAS STALLED")
			_esc_say("stall", "st_rf_dr_breakdown", 0.0, true)
			_esc_say("stall_sl", "st_rf_01_breakdown", 0.0)
			if _log:
				LogBatch.out("EVAC %.1f ESCORT the lead bus stalls" % m.mission_t)
		"open":
			pass  # (the open road: the "roll" state's check from here on)
		"line":
			_esc_say("line", "st_rf_ev_line", 0.0)
			_esc_say("line_cp", "st_rf_cp_eta", 0.0)


func _esc_say(key: String, id: String, gap: float, urgent := false) -> void:
	var said: Dictionary = _esc.get("said", {})
	if m.mission_t - float(said.get(key, -1000.0)) < gap or (gap <= 0.0 and said.has(key)):
		return
	if m.mission_t - float(_line_t.get(id, -1.0e9)) < PilotRadio.REPEAT_GAP:
		return  # (the escort's stop / go: the same words again within 2 min stay unsaid; the HUD alert carries it)
	said[key] = m.mission_t
	_esc["said"] = said
	_say(id, urgent)


# --- the ammunition truck ---

func _spawn_ammo() -> void:
	if Game.allies == null:
		return
	var main: PackedVector3Array = routes.get("main", PackedVector3Array([lot, exit_pt]))
	var dir := Vector3(main[1].x - main[0].x, 0, main[1].z - main[0].z).normalized() if main.size() > 1 else Vector3.FORWARD
	# ~650 m down the road out and off it, on clear ground (EvacPaths.plan): out of the town's fight
	# (a short hop back to rearm), not in a charge's path down the road.
	var at := _g(layout.get("ammo", Vector2(lot.x, lot.z)))
	if by_sea:
		# (no road out: ~650 m behind the town toward the line, by the coast road, out of the town's fight as by
		# road; by the lot it was in the way of everything going for the streets and burned early)
		var back := Vector2(exit_pt.x - lot.x, exit_pt.z - lot.z).normalized()
		var spot := Vector2(lot.x, lot.z) + back * 650.0
		# (pulled onto the nearest road, parked on its verge on the town's side: not out on a bare field,
		# "resupply truck in the middle of nowhere", the Developer 2026-10-23 #6)
		var rn := paths.road_near(spot, 700.0)
		if not rn.is_empty():
			var nrm: Vector2 = rn[1]
			if nrm.dot(Vector2(lot.x, lot.z) - (rn[0] as Vector2)) < 0.0:
				nrm = -nrm
			spot = (rn[0] as Vector2) + nrm * (float(rn[2]) + 7.0)
		at = _g(paths.open_spot(spot, 6.0, true, 60.0) if paths.inside(spot) else spot)
		if _log:
			LogBatch.out("EVAC ammo truck (by sea) at (%.0f, %.0f)%s" % [at.x, at.z, " on the road's verge" if not rn.is_empty() else " (no road near: open ground)"])
	var gi: int = Game.allies.spawn_group({"type": "evac_truck", "count": 1, "at": [at.x, at.z], "face": rad_to_deg(atan2(-dir.x, -dir.z)), "name": "evac_ammo", "orders": "hold"})
	if gi >= 0:
		ammo_truck = Game.allies.groups[gi]["units"][0]
	s.points["evac_ammo"] = at


## The player rearms by standing still beside the truck; the AI flight tops up when it's low and
## the truck's in reach (and nothing's at it). Each machine rearms its own pilot.
func _rearm_tick(dt: float) -> void:
	if _ace and _player_ammo_frac() < 0.15 and m.weapons != null:
		# (tests, --sortie-ace: chaining every stage, not difficulty: the test pilot never runs the
		# flight dry; real players rearm at the truck)
		_rearm_player()
		LogBatch.out("SORTIE TEST %.1f: (ace) the test pilot rearmed" % m.mission_t)
	if ammo_truck == null:
		return
	_rearm_cd = maxf(_rearm_cd - dt, 0.0)
	var p = m.player
	if not ammo_truck.alive:
		m.hud.radar_marks = []
		if _ammo_holo != null:
			_ammo_holo.hide_all()
		for w in FlightNav.Rearm.of("truck"):
			FlightNav.Rearm.back(w, "the ammunition truck's gone")
		return
	var frac := _player_ammo_frac()
	var d := Vector2(p.pos.x - ammo_truck.pos.x, p.pos.z - ammo_truck.pos.z).length()
	var still: bool = p.alive and p.phase == "mech" and p.agl < 4.0 and Vector2(p.vel.x, p.vel.z).length() < 4.0
	_truck_marks(dt, frac, d, still)
	if authority:
		_truck_reminder(dt)
	if d < REARM_R and still and _rearm_cd <= 0.0 and frac < 0.95:
		_rearm_t += dt
		m.hud.evac_note = "REARMING %d%%" % roundi(100.0 * _rearm_t / REARM_S)
		if _rearm_t >= REARM_S:
			_rearm_player()
			_rearm_t = 0.0
			_rearm_cd = REARM_CD
			m.hud.evac_note = "REARMED"
	else:
		_rearm_t = 0.0
		if frac < 0.4 and d < 3000.0 and _rearm_cd <= 0.0:
			var brg := fposmod(rad_to_deg(atan2(ammo_truck.pos.x - p.pos.x, -(ammo_truck.pos.z - p.pos.z))), 360.0)
			m.hud.evac_note = "AMMO TRUCK %03d / %d M ON THE ROAD OUT: LAND BESIDE IT TO REARM" % [roundi(brg) % 360, roundi(d)]
		elif m.hud.evac_note.begins_with("AMMO TRUCK") or m.hud.evac_note.begins_with("REARM"):
			m.hud.evac_note = ""
	if not authority:
		return
	_ai_rearm_tick(dt)


## The AI flight at the truck, through the shared resupply approach (FlightNav.Rearm): one low on rounds (under
## AI_REARM_AT) within AI_REARM_FAR m, nothing at the truck, at most AI_REARM_N of them at a time, walks there
## (her post moved beside it); beside it (REARM_R) and standing still REARM_S s, she's rearmed and goes back to
## the flight. (It used to be a top-up from 1600 m away, nobody going anywhere.)
const AI_REARM_AT := 0.35
const AI_REARM_FAR := 1600.0
const AI_REARM_N := 2
var _ai_at := {}  # Wingman -> s standing beside the truck


func _ai_rearm_tick(dt: float) -> void:
	var out := FlightNav.Rearm.of("truck")
	for w in out:
		var d := Vector2(w.pos.x - ammo_truck.pos.x, w.pos.z - ammo_truck.pos.z).length()
		if d < REARM_R and w.agl < 4.0 and Vector2(w.vel.x, w.vel.z).length() < 4.0:
			_ai_at[w] = float(_ai_at.get(w, 0.0)) + dt
			if float(_ai_at[w]) >= REARM_S:
				_ai_at.erase(w)
				w.ammo["rifle"] = [int(w.rmag), int(w.rmag)]
				w.spare_mags = [w.spare_cap(0), w.spare_cap(1)]  # (one gun carried: both hips', Weapons.HIP_MAGS)
				FlightNav.Rearm.back(w, "rearmed at the ammunition truck")
				if _log:
					LogBatch.out("EVAC %.1f %s rearmed at the ammunition truck" % [m.mission_t, w.callsign])
		else:
			_ai_at.erase(w)
	_ai_rearm_t -= dt
	if _ai_rearm_t > 0.0:
		return
	_ai_rearm_t = 3.0
	FlightNav.Rearm.tick()
	if Game.swarm != null and not Scan.nearest(Game.swarm, ammo_truck.pos, 220.0).is_empty():
		return
	var n := out.size()
	for w in Game.wing:
		if n >= AI_REARM_N:
			break
		if w is Wingman and w.alive and w.phase == "mech" and not w.downed and w.panic == "" and not FlightNav.Rearm.is_out(w) and not OtherWing.owns(w.slot) 				and w.ammo_frac() < AI_REARM_AT and w.pos.distance_to(ammo_truck.pos) < AI_REARM_FAR:
			var from := Vector3(w.pos.x - ammo_truck.pos.x, 0, w.pos.z - ammo_truck.pos.z)
			var side := from.normalized() if from.length() > 1.0 else Vector3(1, 0, 0)
			var at: Vector3 = ammo_truck.pos + side * 18.0
			FlightNav.Rearm.send(w, at, atan2(side.x, side.z), "truck")
			n += 1
			if _log:
				LogBatch.out("EVAC %.1f %s (rounds %.0f%%) goes to the ammunition truck, %.0f m" % [m.mission_t, w.callsign, w.ammo_frac() * 100.0, from.length()])


## The truck on the minimap (always, while it lives) and, while you're low on rounds, a landing spot
## beside it in the world (a WaypointMarker of its own: amber, green once you're on it, standing still).
func _truck_marks(dt: float, frac: float, d: float, still: bool) -> void:
	var low: bool = frac < LOW_AMMO and _rearm_cd <= 0.0 and m.player.alive and m.player.phase == "mech" and not closed
	m.hud.radar_marks = [{"pos": ammo_truck.pos, "label": "AMMO TRUCK", "hot": low}]
	if not low:
		if _ammo_holo != null:
			_ammo_holo.hide_all()
		return
	if _ammo_holo == null:
		_ammo_holo = WaypointMarker.new()
		add_child(_ammo_holo)
		_ammo_holo.designate()
	# The near side of the truck, the way you're coming in from.
	var from := Vector3(m.player.pos.x - ammo_truck.pos.x, 0, m.player.pos.z - ammo_truck.pos.z)
	var side := from.normalized() if from.length() > 1.0 else Vector3(1, 0, 0)
	var at: Vector3 = ammo_truck.pos + side * 18.0
	at.y = Terrain.height(at.x, at.z)
	_ammo_holo.show_spot(at, 22.0, d < REARM_R and still, d, dt)


## The first time anyone in the flight is low on rounds (the host looks every 2 s: the player, the AI
## wingmen, the humans' reports), the flight lead says where the truck is (CP if the lead isn't the
## Zero wing's AI on the net); the HUD notes the bearing to each pilot who's low.
func _truck_reminder(dt: float) -> void:
	_low_chk_t -= dt
	if _truck_reminded or _low_chk_t > 0.0 or closed or clock < 0.0:
		return
	_low_chk_t = 2.0
	var low := ""
	if m.player.alive and m.player.phase == "mech" and _player_ammo_frac() < REMIND_AT:
		low = "you"
	for w in Game.wing:
		if low == "" and w is Wingman and w.alive and w.phase == "mech" and w.ammo_frac() < REMIND_AT:
			low = w.callsign
	if low == "" and s.ss != null:
		for sl in s.ss.reports:
			if float(s.ss.reports[sl][1]) < REMIND_AT:
				low = "slot %d" % int(sl)
	if low == "":
		return
	_truck_reminded = true
	var who: Array = s.ss.sl() if s.ss != null else [-1, false]
	var sl_ai: bool = int(who[0]) == 1 and bool(who[1]) and not PilotGen.covers("01")
	_say("st_rf_01_ammo" if sl_ai else "st_rf_cp_ammo", true)
	_alert("AMMO TRUCK ON THE ROAD OUT - LAND BESIDE IT TO REARM")
	if _log:
		LogBatch.out("EVAC %.1f low on rounds (%s): the %s reminds the flight where the ammunition truck is" % [m.mission_t, low, "SL" if sl_ai else "CP"])


## Can the flight still rearm (the truck's alive)? Then running dry isn't a recall (StorySortie._dry).
func can_rearm() -> bool:
	return ammo_truck != null and ammo_truck.alive  # (closed or not: the truck's still there to land by)


## The autopilot (--auto=story): where to go to rearm, or INF (not dry enough / no truck).
var _ap_rearming := false


func ap_rearm() -> Vector3:
	if ammo_truck == null or not ammo_truck.alive:
		return Vector3.INF
	var f := _player_ammo_frac()
	if f < 0.4 and _rearm_cd <= 0.0:
		_ap_rearming = true
	elif f > 0.9 or _rearm_cd > 0.0:
		_ap_rearming = false
	return ammo_truck.pos if _ap_rearming else Vector3.INF


func _player_ammo_frac() -> float:
	if m.weapons == null:
		return 1.0
	var n := 0
	var full := 0
	for g in m.weapons.guns.get("arms", []):
		if g.has("mag"):
			n += Weapons.rounds_total(g)
			full += int(g.get("ammo", 0))
	return float(n) / maxf(full, 1.0)


func _rearm_player() -> void:
	for g in m.weapons.guns.get("arms", []):
		if g.has("mag"):
			var mag := int(g["mag"])
			g["spare"] = maxi(int(g["spare"]), maxi(int(g.get("ammo", 0)) / mag - 1, 0))
			if int(g["left"]) <= 0 and float(g.get("reload", 0.0)) <= 0.0:
				g["left"] = mag
	m.weapons._racks_synced = false
	m.weapons._low_warned = false
	_say_throttled("rearm", ["st_rf_ao_rearm"], 60.0)
	if _log:
		LogBatch.out("EVAC %.1f the player rearmed at the ammunition truck" % m.mission_t)


# --- the ships (Minato) ---

func _spawn_ships() -> void:
	var port: Dictionary = cfg["port"]
	var berths: Array = port.get("berths", [])
	var n := mini(int(cfg.get("ships", 3)), berths.size())
	for i in n:
		var b := Vector3(float(berths[i][0]), 0.0, float(berths[i][1]))
		var node := _ship_mesh(i)
		add_child(node)
		Sea.hull(node, 6.9, 37.5)  # (WATER v2: foam round her, her wake under way; visual only)
		var path: Array = []
		for q in port.get("sail", []):
			path.append(Vector3(float(q[0]) + (i - 1) * 90.0, 0.0, float(q[1])))
		var yaw := atan2(-(path[0].x - b.x), -(path[0].z - b.z)) if not path.is_empty() else 0.0
		ships.append({"node": node, "pos": b, "yaw": yaw, "path": path, "wi": 0, "speed": 0.0, "state": "berth", "load": 0, "cap": int(cfg.get("ship_cap", 400)), "delay": i * 9.0})
		_place_ship(ships[i])


## An evacuation ship (~78 m, bow toward -z, its waterline at the node's origin): the Blender model
## (tools/blender/evac_ship.py -> assets/naval/evac_ship/evac_ship.glb, the Developer 2026-10-25 "a better
## ship model"): a 1990s coastal passenger-cargo ferry, flared and sheered hull with a bulb, forecastle,
## hatches and a deck crane, the foremast, a four-deck superstructure, the wheelhouse and radar mast, the
## funnel in its company band, lifeboats in davits; ~2,100 triangles, vertex colours, three liveries
## (EvacShip_0..2, by i, as the old builder's). The same size, frame and node as before (the sinking, the
## Heavy Laser-class's aim and Sea.hull act on the node). Missing GLB: the old SurfaceTool ship.
const SHIP_GLB := "res://assets/naval/evac_ship/evac_ferry.glb"  # (hard-edged, GPT's side elevation projected on: tools/blender/evac_ferry_hard.py; the older ship beside it)
static var _ship_glb: Dictionary = {}
static var _ship_from := ""  # the file it came from (Game.army_model: ARMY & CIVILIAN MODELS)


func _ship_mesh(i: int) -> Node3D:
	if (_ship_glb.is_empty() or _ship_from != Game.army_model(SHIP_GLB)) and ResourceLoader.exists(SHIP_GLB):
		_ship_glb = {}
		_ship_from = Game.army_model(SHIP_GLB)
		var root: Node = (load(_ship_from) as PackedScene).instantiate()
		for n in root.find_children("EvacShip_*", "MeshInstance3D", true, false):
			_ship_glb[String(n.name)] = (n as MeshInstance3D).mesh
		root.free()
	var key := "EvacShip_0"  # (one ferry, its own painted texture)
	if _ship_glb.has(key):
		var mi := MeshInstance3D.new()
		mi.mesh = _ship_glb[key]
		if _ship_glb.has(key + "_far"):
			var ship_root := Node3D.new()
			var proxy := MeshInstance3D.new()
			proxy.mesh = _ship_glb[key + "_far"]
			mi.visibility_range_end = 1500.0
			proxy.visibility_range_begin = 1500.0
			proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ship_root.add_child(mi)
			ship_root.add_child(proxy)
			return ship_root
		return mi
	return _ship_mesh_old(i)


## The old ship (before 2026-10-25): a lofted hull and boxes, ~1,000 triangles (the fallback).
func _ship_mesh_old(i: int) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := Color(0.16, 0.17, 0.2) if i != 1 else Color(0.42, 0.1, 0.08)
	var white := Color(0.82, 0.82, 0.78)
	var red := Color(0.38, 0.1, 0.08)
	var deck := Color(0.3, 0.33, 0.3)
	var dark := Color(0.06, 0.07, 0.08)
	var band: Color = [Color(0.85, 0.65, 0.12), Color(0.1, 0.3, 0.6), Color(0.9, 0.9, 0.86)][i % 3]
	# Hull sections bow to stern: [z, half beam at the deck, deck height, half beam at the waterline]
	var secs := [[-39.0, 0.3, 6.6, 0.0], [-36.0, 3.2, 6.3, 1.2], [-31.0, 5.6, 6.0, 3.6], [-24.0, 6.8, 5.6, 5.8],
		[-12.0, 7.0, 5.2, 6.6], [12.0, 7.0, 5.2, 6.6], [24.0, 6.8, 5.4, 6.2], [31.0, 6.0, 5.8, 5.0], [35.0, 4.8, 6.0, 3.2], [36.0, 3.8, 6.0, 0.6]]
	for k in secs.size() - 1:
		var a: Array = secs[k]
		var b: Array = secs[k + 1]
		for sd in [-1.0, 1.0]:
			var ka := Vector3(0.0, -2.6, a[0])
			var kb := Vector3(0.0, -2.6, b[0])
			var wa := Vector3(sd * a[3], 0.0, a[0])
			var wb := Vector3(sd * b[3], 0.0, b[0])
			var sa := Vector3(sd * lerpf(a[3], a[1], 0.12), 0.7, a[0])  # boot stripe top
			var sb := Vector3(sd * lerpf(b[3], b[1], 0.12), 0.7, b[0])
			var da := Vector3(sd * a[1], a[2], a[0])
			var db := Vector3(sd * b[1], b[2], b[0])
			_squad(st, ka, kb, wb, wa, red, sd)
			_squad(st, wa, wb, sb, sa, dark, sd)
			_squad(st, sa, sb, db, da, hull, sd)
			_squad(st, da, db, Vector3(0.0, b[2] - 0.15, b[0]), Vector3(0.0, a[2] - 0.15, a[0]), deck, -sd)  # deck
			var ra := da + Vector3(0, 1.1, 0)
			var rb := db + Vector3(0, 1.1, 0)
			_squad(st, da, db, rb, ra, hull, sd)  # bulwark
			_squad(st, da, db, rb, ra, hull, -sd)
	_sbox(st, Vector3(0, 3.5, 35.6), Vector3(7.4, 6.0, 0.6), hull)  # the transom
	# Superstructure aft of midships: three decks stepping in, window bands, bridge wings.
	for d in 3:
		var y0 := 5.2 + d * 3.0
		var w := 11.0 - d * 1.6
		var l := 24.0 - d * 5.0
		var zc := 14.0 + d * 1.5
		_sbox(st, Vector3(0, y0 + 1.5, zc), Vector3(w, 3.0, l), white)
		for sd in [-1.0, 1.0]:
			_sbox(st, Vector3(sd * (w * 0.5 + 0.03), y0 + 1.8, zc), Vector3(0.08, 0.7, l - 2.0), dark)  # windows
		_sbox(st, Vector3(0, y0 + 1.8, zc - l * 0.5 - 0.03), Vector3(w - 1.5, 0.7, 0.08), dark)
	_sbox(st, Vector3(0, 15.0, 10.5), Vector3(15.5, 0.4, 3.0), white)  # bridge wings
	_sbox(st, Vector3(0, 14.4, 9.0), Vector3(7.0, 1.0, 0.1), dark)  # bridge windows
	# Funnel with its band, mast, lifeboats.
	_sbox(st, Vector3(0, 17.5, 21.0), Vector3(3.6, 5.0, 4.6), hull)
	_sbox(st, Vector3(0, 18.6, 21.0), Vector3(3.7, 1.2, 4.7), band)
	_sbox(st, Vector3(0, 20.1, 21.0), Vector3(3.4, 0.2, 4.4), dark)
	_sbox(st, Vector3(0, 13.0, -8.0), Vector3(0.6, 17.0, 0.6), Color(0.3, 0.3, 0.3))  # mast
	_sbox(st, Vector3(0, 19.0, -8.0), Vector3(6.0, 0.3, 0.3), Color(0.3, 0.3, 0.3))
	for sd in [-1.0, 1.0]:
		for k in 2:
			_sbox(st, Vector3(sd * 6.2, 9.4, 8.0 + k * 9.0), Vector3(2.0, 1.4, 6.5), Color(0.9, 0.45, 0.1))  # lifeboats
			_sbox(st, Vector3(sd * 5.8, 10.6, 8.0 + k * 9.0), Vector3(0.25, 1.4, 0.25), Color(0.3, 0.3, 0.3))
	# Forward: two cargo hatches and a derrick.
	for k in 2:
		_sbox(st, Vector3(0, 6.2, -26.0 + k * 11.0), Vector3(7.0, 1.0, 7.5), deck.darkened(0.2))
		_sbox(st, Vector3(0, 6.75, -26.0 + k * 11.0), Vector3(6.2, 0.15, 6.8), Color(0.25, 0.32, 0.22))
	_sbox(st, Vector3(0, 9.0, -20.5), Vector3(0.5, 6.0, 0.5), band)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = PropDetail.vc("metal", 3.0, true, 900.0)  # (the props' surface detail: scripts/prop_detail.gd)
	return mi


## A hull quad, wound so its normal faces outward on side `sd` (generate_normals).
static func _squad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, sd: float) -> void:
	var order := [a, b, c, a, c, d] if sd < 0.0 else [a, c, b, a, d, c]
	for q in order:
		st.set_color(col)
		st.add_vertex(q)


static func _sbox(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz * 0.5
	var v := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	for fc in [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]:
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(c + (v[fc[q]] as Vector3))


func _place_ship(sh: Dictionary) -> void:
	var shown := not String(sh["state"]) in ["wait", "gone", "spare"] or (String(sh["state"]) == "net" and not String(sh.get("net_state", "")) in ["wait", "gone", "spare"])
	(sh["node"] as Node3D).visible = shown
	if not shown:
		return
	var p: Vector3 = sh["pos"]
	var sea := Terrain.sea_level if Terrain.has_sea() else 0.0
	var bob := sin(m.mission_t * 0.6 + float(sh["delay"])) * 0.25
	var sk := float(sh.get("sink", 0.0))  # (REFUGEE v3: sunk by the Heavy Laser-class: settling by the stern, listing, going under)
	(sh["node"] as Node3D).position = Vector3(p.x, sea + bob - 15.0 * sk * sk, p.z)
	(sh["node"] as Node3D).rotation = Vector3(-0.12 * sk, float(sh["yaw"]), sin(m.mission_t * 0.4 + float(sh["delay"])) * 0.01 + 0.45 * sk)


var _ships_load := -1  # (the host: how many the ships took)


func _ships_sail() -> void:
	if by_sea:
		_sea_sail_all()
		return
	if ships.is_empty() or _ships_state != "":
		return
	_ships_state = "sailing"
	_ships_t = 0.0
	if authority:
		var load := mini(waiting, ships.size() * int(cfg.get("ship_cap", 400)))
		var each := ceili(float(load) / ships.size())
		var left_load := load
		for sh in ships:
			sh["load"] = mini(each, left_load)
			left_load -= int(sh["load"])
		waiting -= load
		released += load
		_ships_load = load
		_muster_figs()
		if _log:
			LogBatch.out("EVAC %.1f the ships cast off with %d aboard; %d left on the quay" % [m.mission_t, load, waiting])
	for sh in ships:
		sh["state"] = "sailing"
	if _horn != null:
		_horn.position = ships[0]["pos"] + Vector3(0, 20, 0)
		_horn.play()
	_cam(ships[0]["pos"], "%s - THE QUAY" % town_name, "SHIPS UNDER WAY", 7.0, null, "", 140.0)


func _ships_tick(dt: float) -> void:
	if by_sea:
		if authority:
			_sea_tick(dt)
		else:
			for sh in ships:
				_place_ship(sh)
		return
	if _ships_state == "sailing":
		_ships_t += dt
	for sh in ships:
		if String(sh["state"]) == "sailing":
			if _ships_t < float(sh["delay"]):
				_place_ship(sh)
				continue
			sh["speed"] = minf(float(sh["speed"]) + dt * 0.5, 10.0)
			var path: Array = sh["path"]
			if int(sh["wi"]) < path.size():
				var tgt: Vector3 = path[int(sh["wi"])]
				var to := Vector3(tgt.x - sh["pos"].x, 0, tgt.z - sh["pos"].z)
				if to.length() < 40.0:
					sh["wi"] = int(sh["wi"]) + 1
				else:
					var want := atan2(-to.x, -to.z)
					sh["yaw"] = lerp_angle(float(sh["yaw"]), want, minf(dt * 0.15, 1.0))
					var fwd := Vector3(-sin(float(sh["yaw"])), 0, -cos(float(sh["yaw"])))
					sh["pos"] = sh["pos"] + fwd * float(sh["speed"]) * dt
			if int(sh["wi"]) >= 1 and authority and int(sh["load"]) >= 0:
				saved += int(sh["load"])
				sh["load"] = -1
				sh["state"] = "out"
		_place_ship(sh)
	if _ships_state == "sailing" and ships.all(func(x): return String(x["state"]) != "sailing"):
		_ships_state = "out"


# --- by sea (the coast's port: ship after ship from the quay, no convoys) ---
## See BY SEA in the head. The berths are the port's (cfg port.berths); sailings: as many ships as the town
## needs at ship_cap each, plus one (the stragglers), taken by the berths in turn (ship j to berth j % n).
## The first n are alongside when the flight arrives; when one sails the next for its berth comes in from
## SEA_IN_D m out. A ship sails full, or with whoever's aboard once nobody's left to come; never empty.
## The last call (evac_last "ships"): everyone left runs for the quay, the gangways take them faster and
## standing room (SEA_STAND x the seats); no early sailing but a full one; evac_ships casts every ship
## alongside off (an inbound one takes on what it can for SEA_FINAL_S s, then goes too).
## Danger: the ships themselves can't be reached; the people on the quay and on the way down to it can
## (Crowd proxies, as ever). BETA within SEA_BLOCK_R m of the quay and the gangways stop: nobody boards
## (evacuation control calls it), the crowd on the quay piles up and breaks. Host: all of it; the clients
## get each ship's place, state and load in the evac state ("sh").
## (REFUGEE v3, the Developer 2026-10-23: "take forever to board": 4.2 a second a ship (1.6 before: a full ship took 4 1/2
## minutes); the last call 7.5 (3.4); a lull x EvacPressure.board_k on top. A ship on its time waits for a crowd still
## coming down the street to it (SEA_WAIT_WALK of the quay))
const SEA_BOARD := 4.2  # people a second up one ship's gangways (the quay never empties at once: the crowd there is what the BETA go for)
const SEA_WAIT := 100.0  # s alongside: a ship SEA_PART full with nobody on the quay (or coming) sails (the convoys' "on its time")
const SEA_WAIT_WALK := 320.0
const SEA_PART := 0.35
const SEA_BOARD_LAST := 7.5  # (the last call: everyone running, no queue)
const SEA_STAND := 1.25  # the last ships take standing room
const SEA_IN_D := 850.0  # m out to sea an inbound ship starts from (cfg "sea_in_d" over it: REFUGEE (NEW)'s next ship stands closer in)
const SEA_CRUISE := 11.0  # m/s
const SEA_BACK_D := 120.0  # m a ship backs off its berth before it turns for the sea
const SEA_BACK_V := 6.0
const SEA_OUT_R := 300.0  # m off its berth: clear of the pier heads, the people aboard are OUT
const SEA_BLOCK_R := 95.0
const SEA_FINAL_S := 15.0
var _sea_berths := 0
var _sea_in_d := SEA_IN_D
var _sea_blocked := false
var _sea_block_t := 0.0
var _sea_figs_t := 0.0
var _sea_final := false
var _sea_sailed := 0  # sailings so far (the log, the lines)
var _arrived := 0  # people who walked in to the square / the quay (the verdict)
var _obj_quay := false  # (by sea: an objective naming the quay or the ships was up: the verdict)
var _obj_seen := {}
var _sea_verdict_done := false


## By sea, the QA's verdict once every ship is out (tools/qa_sweep.py refugee_coast_ship): no bus or truck
## spawned for the evacuation, crowds walked down to the quay, ships took them out, an objective named the
## quay, the second element took jobs of its own. EVAC SEA VERDICT PASS / FAIL.
func _sea_verdict() -> void:
	if _sea_verdict_done or not by_sea or not authority:
		return
	_sea_verdict_done = true
	var buses := 0
	if Game.allies != null:
		for u in Game.allies.vehicles:
			if u != null and String(u.type) in ["bus", "evac_truck"] and u != ammo_truck:
				buses += 1
	var jobs := 0
	for j in _el_n:
		if String(j) in ["cut", "push", "flank", "cover", "town"]:
			jobs += int(_el_n[j])
	var shipped := 0
	for sh in ships:
		if String(sh["state"]) in ["out", "gone"]:
			shipped += 1
	var el_need := String(m.mission_data.get("sortie_roll", {}).get("type", "refugee")) == "refugee"  # (REFUGEE (NEW) has no second element of the flight: SHIDEN instead)
	var ok := buses == 0 and convoys.is_empty() and _arrived > 0 and shipped >= 2 and saved > 0 and _obj_quay and (jobs > 0 or _el_dissolved or not el_need)
	LogBatch.out("EVAC SEA VERDICT %s: buses/trucks %d, convoys %d; walked in to the quay %d; sailings out %d of %d, saved %d, dead %d, left %d of %d; objectives seen %s (the quay named: %s); the second element's jobs %s" % [
		"PASS" if ok else "FAIL", buses, convoys.size(), _arrived, shipped, ships.size(), saved, dead, left, total, str(_obj_seen.keys()), _obj_quay, str(_el_n)])


func _sea_spawn() -> void:
	var port: Dictionary = cfg["port"]
	var berths: Array = port.get("berths", [])
	# Alongside the harbour's own piers (ZoneProps._harbour: the same shore, the same three piers), not
	# off their ends: the authored berths were 80-120 m out past the pier heads in open water.
	var pb := _sea_pier_berths()
	if not pb.is_empty():
		berths = pb
	_sea_berths = mini(maxi(int(cfg.get("ships", 3)), 1), berths.size())
	_sea_in_d = float(cfg.get("sea_in_d", SEA_IN_D))
	if _sea_berths <= 0:
		return
	var cap := int(cfg.get("ship_cap", 400))
	var n := clampi(ceili(float(total) / float(maxi(cap, 1))) + 2, _sea_berths, 12)  # (+2: the early part-loads, the stragglers)
	for j in n:
		var bi := j % _sea_berths
		var b := Vector3(float(berths[bi][0]), 0.0, float(berths[bi][1]))
		var node := _ship_mesh(j)
		add_child(node)
		Sea.hull(node, 6.9, 37.5)  # (WATER v2: foam round her, her wake under way; visual only)
		var path: Array = []
		for q in port.get("sail", []):
			path.append(Vector3(float(q[0]) + (bi - 1) * 90.0, 0.0, float(q[1])))
		# (alongside bow in, toward the land: forward (-sin yaw, -cos yaw) = -the sea's way)
		var first := j < _sea_berths
		var at := b if first else b + Vector3(_sea_dir.x, 0, _sea_dir.y) * _sea_in_d
		ships.append({"node": node, "pos": at, "yaw": _sea_yaw(), "path": path, "wi": 0, "speed": 0.0, "state": "berth" if first else "wait", "load": 0, "cap": cap,
			"delay": j * 3.7, "berth": bi, "bpos": b, "id": j + 1, "acc": 0.0, "t": 0.0, "moved": 0.0})
		_place_ship(ships[j])


var _sea_dir := Vector2(0, -1)  # (the way out to sea from the town: ZoneProps._sea_dir's)


func _sea_yaw() -> float:
	return atan2(_sea_dir.x, _sea_dir.y)  # (bow toward the land)


## The berths alongside the harbour's piers (ZoneProps._harbour's layout: the shore straight out from the
## town's centre toward the sea, three piers 170 m long at -0.45 r, 0, +0.45 r, skipped where the water at
## the tip is under 2 m): each ship 22 m off its pier's side (clear of the fishing boats tied up at 12 m),
## its middle 95 m out. [] if the town has no sea next to it.
func _sea_pier_berths() -> Array:
	var c := Vector2(centre.x, centre.z)
	var r := float(cfg.get("r", 380.0))
	var best := Vector2.ZERO
	var most := 0
	for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var n := 0
		for k in range(1, 9):
			if Terrain.zone_at(c.x + d.x * r * 0.3 * k, c.y + d.y * r * 0.3 * k).b > 0.5:
				n += 1
		if n > most:
			most = n
			best = d
	if best == Vector2.ZERO:
		return []
	_sea_dir = best
	var shore := c
	for k in 200:
		shore = c + best * (k * 10.0)
		if Terrain.zone_at(shore.x, shore.y).b > 0.5:
			break
	var side := Vector2(-best.y, best.x)
	var out := []
	for k in [-1, 0, 1]:
		var base: Vector2 = shore + side * (k * r * 0.45)
		var tip: Vector2 = base + best * 170.0
		if Terrain.water_depth(tip.x, tip.y) < 2.0:
			continue
		var b: Vector2 = base + best * 95.0 + side * 22.0
		out.append([b.x, b.y])
	return out


func _sea_alongside() -> Array:
	return ships.filter(func(x): return String(x["state"]) == "berth")


## Host, every frame: the gangways, the sailings, the ships coming in and going out.
func _sea_tick(dt: float) -> void:
	_sea_block_t -= dt
	if _sea_block_t <= 0.0 and Game.swarm != null:
		_sea_block_t = 0.5
		var was := _sea_blocked
		_sea_blocked = not (Scan.nearest(Game.swarm, muster, SEA_BLOCK_R) as Dictionary).is_empty() and not closed
		if _sea_blocked and not was and clock >= 0.0:
			_alert("BETA ON THE QUAY - BOARDING STOPPED")
			_say_throttled("gangway", ["st_rf_ev_gangway"], 30.0, true)
			if _log:
				LogBatch.out("EVAC %.1f SEA the gangways stop: BETA on the quay (%d waiting)" % [m.mission_t, waiting])
	if not _first_said and clock >= 15.0 and not closed:
		# (the first boarding called when it's under way, as the first convoy is by road: _depart)
		_first_said = true
		_say_t["go"] = m.mission_t
		_say("st_rf_ev_ships")  # "Everyone to the quay! Get on the ships! As many as they'll take!"
	var boarded := 0
	var rate := (SEA_BOARD_LAST if _last_called else SEA_BOARD) * (pressure.board_k() if pressure != null else 1.0) * _sea_board_k
	var nobody := waiting <= 0 and in_town <= 0 and _walking_people() <= 0  # (once a frame, not a ship)
	var coming := _walking_near(muster, SEA_WAIT_WALK) > 0
	for sh in ships:
		var st := String(sh["state"])
		sh["t"] = float(sh["t"]) + dt
		match st:
			"berth":
				var cap := int(sh["cap"]) if not _last_called else ceili(int(sh["cap"]) * SEA_STAND)
				if clock >= 0.0 and not closed and not _sea_blocked and waiting > 0 and int(sh["load"]) < cap:
					sh["acc"] = float(sh["acc"]) + rate * dt
					var n := mini(mini(int(sh["acc"]), waiting), cap - int(sh["load"]))
					if n > 0:
						sh["acc"] = float(sh["acc"]) - n
						sh["load"] = int(sh["load"]) + n
						waiting -= n
						released += n
						boarded += n
				var go := int(sh["load"]) >= cap
				if not go and int(sh["load"]) > 0 and nobody and float(sh["t"]) > 12.0 and not (_last_called and not _sea_final):
					go = true  # (nobody left to come: off it goes with whoever's aboard)
				if not go and not _last_called and waiting <= 0 and not coming and float(sh["t"]) >= SEA_WAIT and int(sh["load"]) >= int(SEA_PART * int(sh["cap"])) and _sea_has_next(sh):
					go = true  # (on its time: nobody on the quay, part full, another ship for its berth: it goes)
				if not go and _sea_final and float(sh["t"]) > SEA_FINAL_S:
					go = true  # (came in after the last call: what it could take, then away)
				if not go and closed:
					go = true  # (the evacuation's over: whoever's aboard sails)
				if go and (int(sh["load"]) > 0 or _sea_final or closed):
					_sea_depart(sh)
			"inbound":
				var to := Vector3(sh["bpos"].x - sh["pos"].x, 0, sh["bpos"].z - sh["pos"].z)
				var d := to.length()
				var v := clampf(d * 0.05, 1.6, SEA_CRUISE)
				if d <= v * dt + 0.5:
					sh["pos"] = sh["bpos"]
					sh["state"] = "berth"
					sh["t"] = 0.0
					sh["acc"] = 0.0
					if not closed:
						_say_throttled("ship_in", ["st_rf_ev_ship_in"], 45.0)
						_alert("SHIP %d ALONGSIDE - TO THE QUAY" % int(sh["id"]))
					if _log:
						LogBatch.out("EVAC %.1f SEA ship %d alongside berth %d (%d waiting on the quay)" % [m.mission_t, int(sh["id"]), int(sh["berth"]) + 1, waiting])
				else:
					sh["pos"] = sh["pos"] + to / d * v * dt
			"backing":
				sh["speed"] = minf(float(sh["speed"]) + dt * 0.6, SEA_BACK_V)
				var back := Vector3(sin(float(sh["yaw"])), 0, cos(float(sh["yaw"])))  # (astern)
				sh["pos"] = sh["pos"] + back * float(sh["speed"]) * dt
				sh["moved"] = float(sh["moved"]) + float(sh["speed"]) * dt
				if float(sh["moved"]) >= SEA_BACK_D:
					sh["state"] = "sailing"
					sh["speed"] = 0.0
			"sailing", "out":
				sh["speed"] = minf(float(sh["speed"]) + dt * 0.8, 11.0)
				var path: Array = sh["path"]
				if int(sh["wi"]) < path.size():
					var tgt: Vector3 = path[int(sh["wi"])]
					var to2 := Vector3(tgt.x - sh["pos"].x, 0, tgt.z - sh["pos"].z)
					if to2.length() < 40.0:
						sh["wi"] = int(sh["wi"]) + 1
					else:
						sh["yaw"] = lerp_angle(float(sh["yaw"]), atan2(-to2.x, -to2.z), minf(dt * 0.25, 1.0))
						var fwd := Vector3(-sin(float(sh["yaw"])), 0, -cos(float(sh["yaw"])))
						sh["pos"] = sh["pos"] + fwd * float(sh["speed"]) * dt
				else:
					sh["state"] = "gone"
				if st == "sailing" and Vector2(sh["pos"].x - sh["bpos"].x, sh["pos"].z - sh["bpos"].z).length() > SEA_OUT_R:
					saved += int(sh["load"])
					sh["state"] = "out"
					_out_convoys += 1
					if _log:
						LogBatch.out("EVAC %.1f SEA ship %d OUT of the harbour with %d aboard: saved %d of %d" % [m.mission_t, int(sh["id"]), int(sh["load"]), saved, total])
					sh["load"] = 0
					if not closed:
						_say_throttled("out", ["st_rf_ev_ship_out"], 40.0)
		_place_ship(sh)
	if boarded > 0:
		_sea_figs_t -= dt
		if _sea_figs_t <= 0.0 or waiting <= 0:
			_sea_figs_t = 0.4
			_muster_figs()
	if _sea_final and _ships_state == "sailing" and ships.all(func(x): return not String(x["state"]) in ["berth", "inbound", "backing", "sailing"]):
		_ships_state = "out"
		_sea_verdict()
		if _log:
			LogBatch.out("EVAC %.1f SEA every ship out: saved %d, dead %d, left %d of %d" % [m.mission_t, saved, dead, left, total])


## A ship alongside casts off: backs off its berth, turns for the sea; the next for its berth comes in.
func _sea_depart(sh: Dictionary) -> void:
	sh["state"] = "backing"
	sh["speed"] = 0.0
	sh["moved"] = 0.0
	sh["t"] = 0.0
	_sea_sailed += 1
	if _horn != null:
		_horn.position = (sh["pos"] as Vector3) + Vector3(0, 20, 0)
		_horn.play()
	if not closed:
		_say_throttled("go", ["st_rf_ev_ship_full"], 30.0)
		_alert("SHIP %d CASTING OFF - %d ABOARD" % [int(sh["id"]), int(sh["load"])])
	if _log:
		LogBatch.out("EVAC %.1f SEA ship %d casts off from berth %d with %d aboard (sailing %d); %d waiting on the quay, %d in town, %d walking" % [m.mission_t, int(sh["id"]),
			int(sh["berth"]) + 1, int(sh["load"]), _sea_sailed, waiting, in_town, _walking_people()])
	if _sea_final or closed:
		return
	for nx in ships:
		if String(nx["state"]) == "wait" and int(nx["berth"]) == int(sh["berth"]):
			nx["state"] = "inbound"
			nx["t"] = 0.0
			nx["pos"] = (nx["bpos"] as Vector3) + Vector3(_sea_dir.x, 0, _sea_dir.y) * _sea_in_d
			nx["yaw"] = _sea_yaw()
			if _log:
				LogBatch.out("EVAC %.1f SEA ship %d coming in for berth %d (%.0f m out)" % [m.mission_t, int(nx["id"]), int(nx["berth"]) + 1, _sea_in_d])
			break


func _sea_has_next(sh: Dictionary) -> bool:
	for nx in ships:
		if String(nx["state"]) == "wait" and int(nx["berth"]) == int(sh["berth"]):
			return true
	return false


## evac_ships by sea: every ship alongside casts off now; one still coming in within 250 m takes what it can for SEA_FINAL_S s and goes, one further out turns back out to sea.
func _sea_sail_all() -> void:
	if _sea_final:
		return
	_sea_final = true
	_ships_state = "sailing"
	_ships_load = 0
	for sh in ships:
		match String(sh["state"]):
			"berth":
				if authority:
					_ships_load += int(sh["load"])
					_sea_depart(sh)
			"wait":
				sh["state"] = "spare"  # (never needed: it doesn't come)
			"inbound":
				if Vector2(sh["bpos"].x - sh["pos"].x, sh["bpos"].z - sh["pos"].z).length() > 250.0:
					sh["state"] = "out"  # (too far out to be any use: it turns back out to sea, empty)
					sh["speed"] = 2.0
	if authority:
		_muster_figs()
		if _log:
			LogBatch.out("EVAC %.1f SEA the last ships cast off: %d aboard them; %d left on the quay" % [m.mission_t, _ships_load, waiting])
	var lead := ships.filter(func(x): return String(x["state"]) in ["backing", "inbound"])
	_cam((lead[0]["pos"] if not lead.is_empty() else muster) as Vector3, "%s - THE QUAY" % town_name, "THE LAST SHIPS UNDER WAY", 7.0, null, "", 140.0)


## Seconds till the next ship is alongside (-1: none coming).
func _sea_next() -> float:
	var best := INF
	for sh in ships:
		if String(sh["state"]) == "inbound":
			var d := Vector2(sh["bpos"].x - sh["pos"].x, sh["bpos"].z - sh["pos"].z).length()
			best = minf(best, d / SEA_CRUISE + 8.0)
	return best if best < INF else -1.0


## The HUD's ships line (by sea): the ships alongside and their loads, the next one coming.
func sea_line() -> String:
	var al: Array = []
	for sh in ships:
		var st := String(sh["state"]) if String(sh["state"]) != "net" else String(sh.get("net_state", ""))
		if st == "berth":
			al.append("SHIP %d %d/%d" % [int(sh["id"]), int(sh["load"]), int(sh["cap"])])
	var t := "LOADING: " + ("  ".join(al) if not al.is_empty() else "NO SHIP ALONGSIDE")
	if _sea_blocked and not al.is_empty():
		t = "BOARDING STOPPED - BETA ON THE QUAY"
	return t


# --- the evacuation's places on the maps and in the world ---
## The Developer's 0.6.7 reports #7 / #9 ("what's the yellow evac symbol here for, am I supposed to go with
## the buses or be in the town", "I'm following the buses, I should be at the quay?"): every place the
## evacuation has is marked and named for what it is, in cyan (friendly; the waypoint stays amber, the
## BETA red): on the minimap and the tactical map (Hud.radar_lines, Hud.line_marks "evac") and, for the
## place the people wait at, a bracket in the world with its name.
##   BY SEA: THE QUAY - EVAC POINT (the world too), the way down to it from the town (an arrow), the ships
##     alongside / coming in with their loads (maps), the way out to sea (maps).
##   BY ROAD: THE SQUARE - WAITING FOR THE BUSES (the world too), THE LOT - THE BUSES, the road out (an arrow) and
##     EXIT - SAFE BEHIND THE LINE (maps).
## Once a second on every machine (the clients have the same plan; the ships' states are the host's).
var _marks_t := 0.0


func _marks_tick(dt: float) -> void:
	_marks_t -= dt
	if _marks_t > 0.0 or m.hud == null or plain:
		return
	_marks_t = 1.0
	var lm: Array = (m.hud.line_marks as Array).filter(func(k): return not bool(k.get("evac", false)))
	var rl: Array = (m.hud.radar_lines as Array).filter(func(k): return not bool(k.get("evac", false)))
	if not closed and clock >= 0.0:
		var cy := Color(0.45, 0.85, 1.0, 0.85)
		if by_sea:
			lm.append({"pos": muster, "label": "THE QUAY - EVAC POINT", "short": "QUAY", "col": "cyan", "solo": true, "evac": true})
			if corridor.size() >= 2:
				rl.append({"pts": _pl2(corridor), "col": cy, "w": 2.5, "arrow": true, "evac": true})
			var sail: Array = (cfg.get("port", {}) as Dictionary).get("sail", [])
			if not sail.is_empty():
				var sp := PackedVector2Array([Vector2(muster.x, muster.z)])
				for q in sail.slice(0, 2):
					sp.append(Vector2(float(q[0]), float(q[1])))
				rl.append({"pts": sp, "col": Color(cy, 0.4), "w": 1.5, "arrow": true, "evac": true})
			# (the ships: a ring each, one line for all of them at the berths: the piers are too close for a label each)
			var loads: Array = []
			var mid := Vector3.ZERO
			for sh in ships:
				var st := String(sh["state"]) if String(sh["state"]) != "net" else String(sh.get("net_state", ""))
				if st == "berth":
					loads.append("%d %d/%d" % [int(sh["id"]), int(sh["load"]), int(sh["cap"])])
					mid += sh["pos"]
				if st in ["berth", "inbound"]:
					lm.append({"pos": sh["pos"], "label": "" if st == "berth" else "SHIP %d COMING IN" % int(sh["id"]), "col": "cyan", "solo": true, "world": false, "mini": false, "evac": true})
			if not loads.is_empty():
				mid /= float(loads.size())
				lm.append({"pos": mid + Vector3(_sea_dir.x, 0, _sea_dir.y) * 140.0, "label": "SHIPS LOADING: " + "  ".join(loads), "col": "cyan", "solo": true, "world": false, "mini": false, "evac": true, "dot": false})
		else:
			lm.append({"pos": muster, "label": "THE SQUARE - WAITING FOR THE BUSES", "short": "SQUARE", "col": "cyan", "solo": true, "evac": true})
			lm.append({"pos": lot, "label": "THE LOT - THE BUSES", "short": "BUSES", "col": "cyan", "solo": true, "world": false, "evac": true})
			lm.append({"pos": exit_pt, "label": "EXIT - SAFE BEHIND THE LINE", "short": "EXIT", "col": "cyan", "solo": true, "world": false, "evac": true})
			var rd: PackedVector3Array = routes.get(route_now, routes.get("main", PackedVector3Array()))
			if rd.size() >= 2:
				rl.append({"pts": _pl2(rd), "col": cy, "w": 2.0, "arrow": true, "evac": true})
	m.hud.line_marks = lm
	m.hud.radar_lines = rl


static func _pl2(pl: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pl:
		out.append(Vector2(q.x, q.z))
	return out


# --- sectors: who's breaking ---

func _build_sectors() -> void:
	for ax in axes:
		_sectors.append({"name": String(axes[ax]["name"]), "at": axes[ax]["to"], "side": String(axes[ax]["side"]), "level": 0, "said_t": -100.0, "burned": false, "axis": ax})
	_sectors.append({"name": sq_name(), "at": muster, "side": "square", "level": 0, "said_t": -100.0, "burned": false, "axis": ""})
	var main: PackedVector3Array = routes.get("main", PackedVector3Array())
	if main.size() > 2 and not by_sea:  # (by sea: the way to the quay is the quay's own watch and the crowds')
		_sectors.append({"name": "THE ROAD", "at": main[main.size() / 2], "side": "road", "level": 0, "said_t": -100.0, "burned": false, "axis": ""})


func _sectors_tick() -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var worst := -1
	var worst_d := INF
	var hot := Vector3.INF
	for sc in _sectors:
		var at: Vector3 = sc["at"]
		var near: Dictionary = Scan.nearest(sw, at, 700.0)
		var dn: float = at.distance_to(Swarm.bpos(near)) if not near.is_empty() else INF
		var mass: float = _mass_edge(at)
		var lvl := 0
		if dn < 230.0:
			lvl = 2
		elif dn < 700.0 or mass < 1100.0:
			lvl = 1
		# (not once the evacuation's closed: on the way out / home "the north side's breaking!" and the SL's "on me,
		# we plug it!" were still called over a town that's been left)
		if lvl == 2 and int(sc["level"]) < 2 and m.mission_t - float(sc["said_t"]) > 30.0 and alerts_on and not closed:
			sc["said_t"] = m.mission_t
			_alert("%s IS BREAKING" % String(sc["name"]))
			var line: String = {"N": "st_rf_ev_north", "E": "st_rf_ev_east", "S": "st_rf_ev_south", "W": "st_rf_ev_west", "square": "st_rf_ev_square", "road": "st_rf_ev_road"}.get(String(sc["side"]), "")
			if line != "":
				_say_throttled("sector", [line], 9.0, true)
			_say_throttled("breaking", ["st_rf_01_breaking"], 40.0)
			if not bool(sc["burned"]) and String(sc["side"]) != "road":
				sc["burned"] = true  # (the streets there start to burn)
		sc["level"] = lvl
		if lvl > worst or (lvl == worst and dn < worst_d):
			worst = lvl
			worst_d = dn
			hot = Swarm.bpos(near) if not near.is_empty() and lvl >= 1 else at
	if worst >= 1 and hot != Vector3.INF:
		_hot = hot
	s.points["evac_hot"] = Vector3(_hot.x, Terrain.height(_hot.x, _hot.z), _hot.z)


func _road_watch_tick() -> void:
	if _road_watch < 0.0 or Game.swarm == null:
		return
	if m.mission_t > _road_watch:
		_road_watch = -1.0
		return
	var main: PackedVector3Array = routes.get(route_now, routes.get("main", PackedVector3Array()))
	for c in Scan.awake_of(Game.swarm, Scan.M_DESTROYER):  # (THE BETA STORE stage 3: the living Destroyer-class picked out natively)
		if not Swarm.balive(c) or Swarm.bkind(c) != "destroyer":
			continue
		var p: Vector3 = Swarm.bpos(c)
		var cum := _route_len(route_now if routes.has(route_now) else "main")
		for i in main.size():
			if i < cum.size() and cum[i] > 2000.0:
				break  # (the road's first 2 km: the stretch the convoys are on; the route's points are dense now)
			if Vector2(p.x - main[i].x, p.z - main[i].z).length() < 520.0:
				_road_watch = -1.0
				_alert("DESTROYER-CLASS CHARGE - THE ROAD")
				_say("st_rf_02_charge", true)
				_hot = p
				if _log:
					LogBatch.out("EVAC %.1f Destroyer-class charge on the road at (%.0f, %.0f)" % [m.mission_t, p.x, p.z])
				return


# --- the convoy under attack: the flight goes to it ---
## The Developer (playtest): "buses were being taken out but the order was to hold in the town, meaning
## we couldn't help"; "teammates didn't really do much as no BETA got that close". While the flight holds
## the town (a hold beat), a convoy on the road with BETA on it (any of its vehicles within DEF_R m of an
## awake one) and within DEF_REACH m of the lead: evacuation control calls it ("BETA on the road!"), the
## SL takes the flight to it ("cover both sides of the convoy!"): Story.set_detour, the lead in at NOE to
## the convoy's lead vehicle and fighting over it, the objective PROTECT THE CONVOY, the marker on it. Once
## nothing's within DEF_R m of it for DEF_QUIET s (the driver: "road's clear!"), or it's out or lost, or
## DEF_MAX s: back to the town's post (the SL: "spread out on the edge of town!"), DEF_CD s before another.
## And when the town's been quiet (nothing awake within SWEEP_TOWN_R m of the post) for SWEEP_IDLE s with a
## convoy on the road: the flight sweeps the road with it ("sweep") until there's contact at the town again
## (or a convoy's attacked: it's the attack then). Host: the state's "df" tells the clients (their HUD).
## Log: EVAC DEFEND lines.
const DEF_R := 280.0
## (the Developer 2026-10-21: "a lot more aggressive and reactive": the flight is sent when a BETA is DEF_WARN m
## off a convoy, not DEF_R: from 280 m the buses were gone before the flight was a kilometre nearer; the
## attack is over as before, nothing within DEF_R for DEF_QUIET s)
const DEF_WARN := 650.0
const DEF_REACH := 3500.0
const DEF_QUIET := 10.0
const DEF_MAX := 120.0
const DEF_CD := 25.0
## THE SQUARE (the Developer 2026-10-21: "your squad needs to be a lot more aggressive and reactive with
## threats"): BETA in among the crowd at the muster (an awake one within SQ_R m of it, people there or walking
## in) with nobody of the flight (the lead, an AI wingman) within SQ_COVER m: the flight goes to it the same way
## ("square": PROTECT THE CROWD, the marker on the square), a convoy under attack first.
const SQ_R := 220.0
const SQ_WARN := 500.0  # m: an awake BETA this close to the square (and coming) sends the flight
const SQ_COVER := 380.0
const SWEEP_IDLE := 45.0
const SWEEP_TOWN_R := 1100.0
var _def := {}  # {kind: attack | sweep, cv, t, quiet, k0: the flight's kills at the start, log_t}
var _def_cd := 0.0
var _town_quiet := 0.0
var _client_def := ""  # (a client: the host's detour kind as last told)


func _def_orders(kind: String, cv_id: int, route: String) -> Dictionary:
	var road := "THE FIELD ROAD" if route == "alt" else "THE ROAD OUT"
	if kind == "attack":
		return {"pt": "evac_convoy", "objective": "PROTECT THE CONVOY", "key": "CONVOY %d - %s" % [cv_id, road],
			"label": "CONVOY %d" % cv_id, "r": 250.0}
	if kind == "square" and by_sea:
		return {"pt": "evac_convoy", "objective": "BETA ON THE QUAY - PROTECT THE CROWD", "key": "THE PEOPLE WAITING FOR THE SHIPS",
			"label": "THE QUAY - EVAC POINT", "r": 220.0}
	if kind == "square":
		return {"pt": "evac_convoy", "objective": "BETA IN THE SQUARE - PROTECT THE CROWD", "key": "THE PEOPLE WAITING FOR THE BUSES",
			"label": "THE SQUARE", "r": 220.0}
	return {"pt": "evac_convoy", "objective": "COVER THE CONVOYS ON THE ROAD", "key": "THE TOWN'S QUIET - WITH CONVOY %d" % cv_id,
		"label": "CONVOY %d" % cv_id, "r": 300.0}


## May the flight leave its post for a convoy now? (holding the town: a hold beat, not the last convoy's
## or the ships' own, nobody down being covered, the evacuation still running)
func _defend_ok(modes := ["hold"]) -> bool:
	if closed or s.beat.is_empty():
		return false
	if not String((s.beat.get("lead", {}) as Dictionary).get("mode", "")) in modes:
		return false
	if not String(s.beat.get("stage", "")) in ["threat", "comp", "exit"]:
		return false  # (not before the threat's come: the flight takes up its posts first)
	var id := String(s.beat.get("id", ""))
	if id.begins_with("exit_last") or id.begins_with("exit_ships"):
		return false
	return not s._cover


func _flight_kills() -> int:
	var n := 0
	for sl in Game.stats:
		n += int(Game.stats[sl].get("kills", 0))
	return n


## Any of the convoy's vehicles with something awake within r m of it: the nearest such BETA's
## distance (INF: none).
func _convoy_threat(cv: Dictionary, r: float) -> float:
	var best := INF
	for j in (cv["units"] as Array).size():
		var u = cv["units"][j]
		if not u.alive or bool(cv["out"][j]):
			continue
		var nr: Dictionary = Scan.nearest(Game.swarm, u.pos, r)
		if not nr.is_empty():
			best = minf(best, _flat2(u.pos, Swarm.bpos(nr)))
	return best


## Tests: --evac-attack-at=<s>: at that evacuation clock a pack (Tank- and Warrior-class, brought from the
## awake waves) comes out of the fields at the first convoy on the road, 150 m off it: a convoy attack on cue.
var _attack_at := -1.0


func _test_attack() -> void:
	if _attack_at < 0.0 or clock < _attack_at:
		return
	for cv in convoys:
		var u = _lead_of(cv)
		if String(cv["state"]) != "road" or bool(cv["last"]) or u == null:
			continue
		_attack_at = -1.0
		var fwd := Vector3(sin(u.yaw), 0, cos(u.yaw)) if "yaw" in u else Vector3.FORWARD
		var side := Vector3(-fwd.z, 0, fwd.x)
		var n := 0
		for i in 20:
			var at: Vector3 = u.pos + side * (150.0 + randf() * 40.0) + fwd * randf_range(-40.0, 80.0)
			var c: Dictionary = Game.swarm.story_bring("tank" if i < 14 else "warrior", at, u.pos - at)
			if not c.is_empty():
				n += 1
		if _log:
			LogBatch.out("EVAC %.1f TEST ATTACK: %d BETA brought 150 m off convoy %d at (%.0f, %.0f)" % [m.mission_t, n, int(cv["id"]), u.pos.x, u.pos.z])
		return


func _defend_tick() -> void:
	if Game.swarm == null:
		return
	_test_attack()
	var hold := _v3(cfg.get("hold", cfg.get("c", [0, 0])))
	var town_contact: bool = not (Scan.nearest(Game.swarm, hold, SWEEP_TOWN_R) as Dictionary).is_empty() or _mass_edge(hold) < SWEEP_TOWN_R
	_town_quiet = 0.0 if town_contact else _town_quiet + 1.0
	if not _def.is_empty():
		var cv: Dictionary = _def["cv"]
		_def["t"] = float(_def["t"]) + 1.0
		if s.detour.is_empty() or s.detour.has("op_mark"):
			_defend_end("the beat moved on")
			return
		if String(_def["kind"]) == "square":
			var sq := _square_threat(SQ_WARN)
			_def["quiet"] = float(_def["quiet"]) + 1.0 if sq == INF else 0.0
			if float(_def["quiet"]) >= DEF_QUIET:
				_defend_end("the square clear")
			elif float(_def["t"]) >= DEF_MAX:
				_defend_end("%.0f s" % DEF_MAX)
			elif _log and m.mission_t - float(_def["log_t"]) >= 5.0:
				_def["log_t"] = m.mission_t
				LogBatch.out("EVAC %.1f DEFEND square: BETA %s, lead %.0f m, you %.0f m, nearest wingman %.0f m; the flight's kills +%d" % [m.mission_t,
					("%.0f m off it" % sq) if sq < INF else "none near", _flat2(s.lead.pos, muster), _flat2(m.player.pos, muster), _wing_near(muster), _flight_kills() - int(_def["k0"])])
			return
		var u = _lead_of(cv)
		if u == null or String(cv["state"]) != "road":
			_defend_end("convoy %d %s" % [int(cv["id"]), "out" if String(cv["state"]) == "out" else "lost"])
			return
		s.points["evac_convoy"] = u.pos
		var thr := _convoy_threat(cv, DEF_WARN)
		if String(_def["kind"]) == "sweep":
			if thr < INF:
				_defend_start("attack", cv)  # (the sweep found them on it)
				return
			if town_contact:
				_defend_end("contact at the town")
				return
			if _flat2(u.pos, hold) > DEF_REACH:
				_defend_end("convoy %d past reach" % int(cv["id"]))
				return
		else:
			_def["quiet"] = float(_def["quiet"]) + 1.0 if thr == INF else 0.0
			if float(_def["quiet"]) >= DEF_QUIET:
				_defend_end("convoy %d clear" % int(cv["id"]))
				return
		if float(_def["t"]) >= DEF_MAX:
			_defend_end("%.0f s" % DEF_MAX)
			return
		if _log and m.mission_t - float(_def["log_t"]) >= 5.0:
			_def["log_t"] = m.mission_t
			var ws := []
			for w in Game.wing:
				if w.alive:
					ws.append("%s %.0f m" % [String(w.callsign), _flat2(w.pos, u.pos)])
			LogBatch.out("EVAC %.1f DEFEND %s convoy %d at (%.0f, %.0f): BETA %s, lead %.0f m, you %.0f m, wing %s; the flight's kills +%d" % [m.mission_t, String(_def["kind"]),
				int(cv["id"]), u.pos.x, u.pos.z, ("%.0f m off it" % thr) if thr < INF else "none near", _flat2(s.lead.pos, u.pos), _flat2(m.player.pos, u.pos), ", ".join(ws),
				_flight_kills() - int(_def["k0"])])
		return
	_def_cd -= 1.0
	if not _defend_ok():
		_town_quiet = 0.0  # (the quiet counts from the hold: not the transit, not the flight taking up its posts)
		# (the square is defended from a complication's own fight too: the bridge variant had the lot and the square
		# overrun while the flight covered the detour a kilometre off, tools/sortie/pace_audit.py)
		if _def_cd <= 0.0 and _defend_ok(["fight"]) and String(s.beat.get("id", "")) != "comp_lz" and _square_call():  # (not off the Laser-class hunt)
			_defend_start("square", {"id": 0, "route": "main", "square": true})
		return
	if _def_cd > 0.0:
		return
	var pick = null
	var pick_d := INF
	for cv in convoys:
		if String(cv["state"]) != "road" or bool(cv["last"]):
			continue
		var u = _lead_of(cv)
		if u == null or _flat2(u.pos, s.lead.pos) > DEF_REACH:
			continue
		if _convoy_threat(cv, DEF_WARN) < INF and _flat2(u.pos, s.lead.pos) < pick_d and not el_covers(cv):  # (Two and Three on it already: theirs)
			pick = cv
			pick_d = _flat2(u.pos, s.lead.pos)
	if pick != null:
		_defend_start("attack", pick)
		return
	if _square_call():
		_defend_start("square", {"id": 0, "route": "main", "square": true})
		return
	if _town_quiet >= SWEEP_IDLE:
		# (the town quiet: the convoy on the road nearest the town, within reach)
		for cv in convoys:
			if String(cv["state"]) != "road" or bool(cv["last"]):
				continue
			var u = _lead_of(cv)
			if u != null and _flat2(u.pos, hold) < DEF_REACH * 0.8 and _flat2(u.pos, hold) < pick_d:
				pick = cv
				pick_d = _flat2(u.pos, hold)
		if pick != null:
			_defend_start("sweep", pick)


## Awake BETA among the crowd at the square (people there or on their way): the nearest's distance (INF: none).
func _square_threat(r := SQ_R) -> float:
	if waiting <= 0 and _walking_people() <= 0:
		return INF
	var nr: Dictionary = Scan.nearest(Game.swarm, muster, r)
	return INF if nr.is_empty() else _flat2(muster, Swarm.bpos(nr))


## The square needs the flight: BETA closing on the crowd and nobody of the flight near it, the lead within reach.
func _square_call() -> bool:
	return _square_threat(SQ_WARN) < INF and _flat2(s.lead.pos, muster) > SQ_COVER and _wing_near(muster) > SQ_COVER and _flat2(muster, s.lead.pos) < DEF_REACH


## The nearest living AI wingman to a point (m; INF: none).
func _wing_near(at: Vector3) -> float:
	var best := INF
	for w in Game.wing:
		if w is Wingman and w.alive:
			best = minf(best, _flat2(w.pos, at))
	return best


func _defend_start(kind: String, cv: Dictionary) -> void:
	var was := String(_def.get("kind", ""))
	_def = {"kind": kind, "cv": cv, "t": 0.0, "quiet": 0.0, "k0": _flight_kills() if was == "" else int(_def.get("k0", 0)), "log_t": -100.0}
	if kind == "square":
		s.points["evac_convoy"] = muster
		s.set_detour(_def_orders(kind, 0, "main"))
		_alert("BETA ON THE QUAY" if by_sea else "BETA IN THE SQUARE")
		_say_throttled("sq_ev", ["st_rf_ev_square"], 40.0, true)  # "The square! BETA in the square! Everyone run!"
		_say_throttled("sq_sl", ["st_rf_01_breaking"], 40.0)  # "They're breaking through! Both of you on me, we plug it!"
		if _log:
			LogBatch.out("EVAC %.1f DEFEND start square: BETA %.0f m off the crowd (%d waiting), %.0f m from the lead, %.0f m from you, nearest wingman %.0f m" % [m.mission_t,
				_square_threat(SQ_WARN), waiting, _flat2(muster, s.lead.pos), _flat2(muster, m.player.pos), _wing_near(muster)])
		return
	var u = _lead_of(cv)
	s.points["evac_convoy"] = u.pos
	s.set_detour(_def_orders(kind, int(cv["id"]), String(cv["route"])))
	var road := "THE FIELD ROAD" if String(cv["route"]) == "alt" else "THE ROAD OUT"
	if kind == "attack":
		_alert("CONVOY %d UNDER ATTACK - %s" % [int(cv["id"]), road])
		_say_throttled("def_ev", ["st_rf_ev_road"], 20.0, true)  # "BETA on the road! They're cutting off the convoys!"
		_say_throttled("def_sl", ["st_rf_01_escort"], 30.0)  # "Cover both sides of the convoy! Anything that gets near the buses, shoot it!"
		if not _first_hit.has(cv["id"]):
			_cam(u.pos, "CONVOY %d" % int(cv["id"]), "UNDER ATTACK", 5.0, u)
	else:
		_alert("THE TOWN'S QUIET - SWEEP THE ROAD")
		_say_throttled("def_sl", ["st_rf_01_escort"], 30.0)
	if _log:
		LogBatch.out("EVAC %.1f DEFEND start %s: convoy %d at (%.0f, %.0f) on %s, %.0f m from the lead, %.0f m from you%s" % [m.mission_t, kind, int(cv["id"]), u.pos.x, u.pos.z, road,
			_flat2(u.pos, s.lead.pos), _flat2(u.pos, m.player.pos), (" (the sweep found them on it)" if was == "sweep" else (" (the town quiet %.0f s)" % _town_quiet if kind == "sweep" else ""))])


func _defend_end(why: String) -> void:
	var kind := String(_def.get("kind", ""))
	var k := _flight_kills() - int(_def.get("k0", 0))
	var t := float(_def.get("t", 0.0))
	_def = {}
	_def_cd = DEF_CD if why != "the beat moved on" else 0.0  # (a new hold beat: still under attack, it's taken up again at once)
	_town_quiet = 0.0
	s.set_detour({})
	if kind == "attack" and why.ends_with("clear"):
		_say("st_rf_dr_clear")  # "Road's clear! We're going, hold on!"
	if not closed and why != "the beat moved on" and String((s.beat.get("lead", {}) as Dictionary).get("mode", "")) == "hold":
		_say_throttled("posts", ["st_rf_01_posts"], 60.0)  # "Spread out on the edge of town! Keep your eyes on the road and the square!"
	if _log:
		LogBatch.out("EVAC %.1f DEFEND end (%s): %s %.0f s, the flight's kills +%d" % [m.mission_t, why, kind, t, k])


static func _flat2(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- the second element: Two and Three on their own jobs ---
## The Developer 2026-10-21 (REFUGEE playtest, report #16/#17: "your squad needs to be a lot more aggressive and
## reactive"; the AI wing killed 22 to the player's 120 over the town's defence, all three glued round the SL's post).
## While the flight holds the town, the wing works as two ELEMENTS: the SL (and the player, who flies on her) holds
## the post and takes the detours as before; TWO and THREE (AI wingmen in slots 2 and 3, both alive and flying) are
## the second element, flown on a point of their own (el_lead: Story.leader_for hands it to them, their usual HOLD /
## ENGAGE fight round it) and sent where the threat is that the SL isn't covering. Once a second (_element_tick),
## its job, by priority:
##   COVER   one of the two down, pinned, stunned or crawling with Tank-class: the other stands over them. At once.
##   CUT     awake BETA within EL_WARN m of people the SL isn't within EL_COVERED m of (a convoy on the road, the
##           crowd at the square while there's one, a crowd walking in) or of a way into the town (the sectors): the
##           pair goes between them, EL_CUT m out from the people toward the BETA (the point moves with a convoy),
##           in at NOE, down and fighting there. Done once nothing's within EL_WARN of the people for EL_QUIET s
##           (or EL_MAX s). Picked by how close the BETA are to the people, plus EL_TRAVEL x how far the pair has to
##           go (one they can reach first). A worse one (EL_SWITCH x the score) takes it over, but only after
##           EL_COMMIT s on this one (or a far worse one, EL_SWITCH_NOW x): never run ragged between the streets.
##           A way into the town counts only EL_SIDE_COVERED m or more from the SL (nearer, it's her element's fight:
##           the player's). Overwhelmed out there (EL_SWARM_N or more within EL_SWARM_R m of their point) the pair
##           falls back onto the people themselves till it thins (under half that): they hold, they don't die in
##           the open for nothing.
##   PUSH    nothing to cut, a broken-off BETA within EL_PUSH_R of the post that the SL's element isn't fighting
##           (EL_PUSH_SL m off her), out of the herds' mass, under an open sky: the pair goes out to meet it
##           EL_PUSH_STAND m short (thin them before they reach the town).
##   FLANK   the SL's element in contact (awake BETA within EL_FLANK_R m of her) and nothing above: the pair takes the
##           flank, EL_FLANK_OFF m out to her side (the town's side of her) and EL_FLANK_FWD m forward, and rakes them
##           from there (the SL's "Two, Three, take the flank! I'll hold the front!"); it moves with her and the
##           threat, and ends EL_QUIET s after the contact. Not while she's off on a detour (the town's theirs then).
##   TOWN    the SL off on a detour (the convoy, the square): the pair holds the post she left.
##   SCREEN  the town quiet (nothing awake near the post for EL_SCREEN_QUIET s): out on the road with the nearest
##           convoy within EL_SCREEN_R of the post.
##   WITH    none of that (or the hold's over, the flight's covering the downed player, the Laser-class hunt, one of
##           the two dead or done): back on the SL, flown as before.
## LASER-CLASS: a ceiling under EL_SKY m over the ground at the pair's point is the lasers' open ground: they fall
## back on the SL at once (an emergency; the SL's "Low! Use the buildings and close in!"), and no PUSH or SCREEN goes
## there; a CUT still does (the people come first) unless its point is under that ceiling too.
## Orders (ORDER PACE, the Developer 2026-10-16): the pair's spotter calls the contact at once (its side of the town),
## the SL gives the order, Two takes it ("On it! Three, with me!"), and only once it's been said and the beat after
## does each of the two take it up (Wingman.order: Two first, Three after), the pair's point waiting meanwhile. COVER
## and the laser fall-back are emergencies: at once. Back WITH the SL: Two calls it (once the job's done) and the pair
## takes it up the same way.
## Risk: nothing about the machines changes (guns, aim, armour as ever): the pair fights on its own, out from the SL,
## nearer the BETA (EL_CUT 140 m from the people, not a 330 m standoff off the post) and pays for it.
## The SL's convoy detour leaves a convoy the pair's already on to them (_defend_tick: el_covers): one element each; a
## convoy she's gone for before they got there is hers, and the pair holds the post she left (TOWN).
## Host only (the wingmen are the host's; the clients see them as ever); its lines go out as evacuation control's do
## (evac_fx "say"): nothing new on the wire. --wingel=off: the old single flight (the A/B). Log: EVAC ELEMENT lines.
const EL_WARN := 700.0
const EL_COVERED := 420.0
const EL_SIDE_COVERED := 550.0
const EL_SWARM_N := 18
const EL_SWARM_R := 180.0
const EL_CUT := 140.0
const EL_QUIET := 6.0
const EL_MAX := 100.0
const EL_SWITCH := 0.6
const EL_SWITCH_NOW := 0.3
const EL_COMMIT := 12.0  # s on a cut before a worse one may take it over (the overrun town: every street is worse)
const EL_TRAVEL := 0.15  # the score's metres per metre the pair has to go
const EL_DWELL := 10.0  # s at least on a low job (TOWN / SCREEN / WITH) before another low one
const EL_PUSH_R := 950.0
const EL_PUSH_STAND := 160.0
const EL_PUSH_MASS := 280.0  # m: a push point this near the herds' mass isn't one (the pair would be in it)
const EL_PUSH_SL := 550.0  # m: a BETA nearer the SL than this is her element's fight (the pair doesn't take the player's)
const EL_SCREEN_R := 1500.0
const EL_SCREEN_QUIET := 10.0
const EL_FLANK_R := 800.0
const EL_FLANK_OFF := 240.0
const EL_FLANK_FWD := 80.0
const EL_FLANK_MASS := 150.0  # m: a flank point this near the herds' mass isn't one
const EL_SKY := 25.0
const EL_AMMO := 0.18  # either of the two this low on rounds: no new job (back on the SL, the truck's there)
static var el_off := "--wingel=off" in OS.get_cmdline_user_args()
var el_lead := Story.Lead.new()
var _el := {"job": "with", "key": "", "t": 0.0, "quiet": 0.0, "pt": Vector3.INF, "x": Vector3.INF, "k0": 0, "cv": null}
var _el_on := {}  # Wingman -> true: flown on el_lead (taken the order up)
var _el_tk := {}  # the pair's last order (OrderPace ticket)
var _el_next := {}  # a job ordered, waiting for its ticket: the pair's point holds where it was meanwhile
var _el_alt := 0.0
var _el_log_t := -100.0
var _el_n := {}  # job -> times taken (the log, the audit)
var _el_dissolved := false  # (one of the two gone: the pair is done for the sortie)


## Story.leader_for: the point a wingman of the second element flies on (null: the flight's own lead).
func lead_for(wm) -> Variant:
	return el_lead if _el_on.has(wm) else null


## The two (Two and Three, AI, flying), or [] when there's no second element now.
func _el_pair() -> Array:
	if el_off or not authority or _el_dissolved:
		return []
	var r := [null, null]
	for w in Game.wing:
		if w is Wingman and not OtherWing.owns(w.slot) and int(w.slot) in [2, 3]:
			r[int(w.slot) - 2] = w
	if r[0] == null or r[1] == null or int(m.radio.leader_slot) in [2, 3]:
		return []
	for w in r:
		if not w.alive or w.phase != "mech":
			_el_dissolved = true  # (one's gone: the other flies on the SL from now on)
			if _log:
				LogBatch.out("EVAC %.1f ELEMENT dissolved: %s %s" % [m.mission_t, w.callsign, "dead" if not w.alive else "out of the machine"])
			return []
	return r


## May the pair be off the SL now? (the town's defence: a hold or fight beat of the threat / complication / exit, not the
## Laser-class hunt, not the flight covering the downed player, the evacuation running)
func _el_able(pair: Array) -> bool:
	if pair.is_empty() or closed or clock < 0.0 or s.beat.is_empty() or s._cover:
		return false
	if not String((s.beat.get("lead", {}) as Dictionary).get("mode", "")) in ["hold", "fight"]:
		return false
	if not String(s.beat.get("stage", "")) in ["threat", "comp", "exit"]:
		return false
	var id := String(s.beat.get("id", ""))
	if id.ends_with("_end") or id == "comp_lz":
		return false
	for w in pair:
		if w.jump_lost or w.flamed_out or w.panic != "" or w.berserk or w.story_park or w.puppet != null or w.haf or w.scripted and not w.tac_scripted:
			return false
	return true


## Under the Laser-class's open ground here (their ceiling under EL_SKY m over it)?
func _el_sky_low(p: Vector3) -> bool:
	return WingElement.sky_low(p, EL_SKY)


## One walk of the awake BETA a second for all the pair's questions (Game.swarm.nearest_active walks them all per
## point: a dozen points would be a dozen walks): each query [name, point, r] -> [distance, where, how many] of the
## nearest awake one within r (flat) and how many there are, or absent. A box round the queries skips the rest with
## four compares.
func _el_scan(qs: Array) -> Dictionary:
	return WingElement.scan(qs)  # (shared with THE CAPTAIN'S WING's element: scripts/wing_element.gd)


## The people (and the ways into the town) the pair may be sent to: [key, kind, point, weight, convoy]. Not one the SL's
## detour is on (her element's), nor anything she's within EL_COVERED m of.
func _el_cands() -> Array:
	var lead_p: Vector3 = s.lead.pos
	var det_cv = _def.get("cv") if not _def.is_empty() and String(_def.get("kind", "")) != "sweep" else null
	var out: Array = []
	for cv in convoys:
		if String(cv["state"]) != "road" or (det_cv != null and not det_cv.has("square") and int(det_cv["id"]) == int(cv["id"])):
			continue
		var u = _lead_of(cv)
		if u != null:
			out.append(["convoy%d" % int(cv["id"]), "convoy", u.pos, 0.8, cv])
	if (waiting > 0 or _walking_people() > 0) and not (det_cv != null and det_cv.has("square")):
		out.append(["square", "square", muster, 0.8, null])
	for i in range(1, clumps.size()):
		var c: Dictionary = clumps[i]
		if String(c["state"]) in ["walk", "flee", "trapped"] and int(c["people"]) > 0:
			out.append(["crowd%d" % int(c["id"]), "crowd", c["pos"], 0.9, null])
	for sc in _sectors:
		if String(sc["side"]) in ["N", "E", "S", "W"]:
			out.append([String(sc["side"]), "side", sc["at"], 1.0, null])
	return out.filter(func(cd): return _flat2(cd[2], lead_p) >= (EL_SIDE_COVERED if String(cd[1]) == "side" else EL_COVERED))


func _el_cut_point(p: Vector3, x: Vector3) -> Vector3:
	var to := Vector3(x.x - p.x, 0, x.z - p.z)
	var d := to.length()
	if d < 1.0:
		return p
	return p + to / d * clampf(d * 0.5, 50.0, EL_CUT)


## The pair's jobs (see the section's head), once a second with the evacuation's checks.
func _element_tick() -> void:
	var pair := _el_pair()
	var able := _el_able(pair)
	var job := String(_el["job"])
	_el["t"] = float(_el["t"]) + 1.0
	if not able:
		if job != "with" or not _el_on.is_empty():
			_el_set("with", {}, "off" if pair.is_empty() else "stood down", true)
		return
	# The pair's point now (a convoy moves).
	if _el["cv"] != null:
		var u = _lead_of(_el["cv"])
		if u != null and String(_el["cv"]["state"]) == "road":
			_el["pt"] = u.pos
		else:
			_el_set("with", {}, "convoy %s" % ("out" if String(_el["cv"]["state"]) == "out" else "lost"))
			return
		# (the SL's detour has taken their convoy before they got there: hers now, the pair holds the post she left)
		var dcv = _def.get("cv") if not _def.is_empty() else null
		if dcv != null and not dcv.has("square") and int(dcv["id"]) == int(_el["cv"]["id"]) and not el_covers(_el["cv"]):
			_el_set("town", {"key": "town", "pt": _v3(cfg.get("hold", cfg.get("c", [0, 0])))}, "the SL's taken convoy %d" % int(dcv["id"]))
			return
	# COVER: one of the two in trouble (at once).
	for w in pair:
		if w.downed or w.pinned or w.stun_t > 0.0 or w.latched >= 3:
			if job != "cover" or String(_el["key"]) != String(w.callsign):
				_el_set("cover", {"key": String(w.callsign), "pt": w.pos}, "%s %s" % [w.callsign, "down" if w.downed else ("pinned" if w.pinned else ("knocked flat" if w.stun_t > 0.0 else "swarmed"))], true)
			else:
				_el["pt"] = w.pos
			return
	if job == "cover":
		_el_set("with", {}, "%s back up" % String(_el["key"]))
		return
	# THE LASER-CLASS: their open ground where the pair is: back on the SL (at once).
	if job in ["cut", "push", "flank", "screen", "town"] and not _el_on.is_empty() and _el_sky_low(el_lead.pos):
		_say_throttled("el_lasers", ["st_rf_01_lasers"], 45.0, true)  # "Low! Use the buildings and close in! Climb and they'll burn you!"
		_el_set("with", {}, "the Laser-class's open ground", true)
		return
	var low := false
	for w in pair:
		low = low or w.ammo_frac() < EL_AMMO
	var hold := _v3(cfg.get("hold", cfg.get("c", [0, 0])))
	# Every question this second in one walk of the awake BETA.
	var cands: Array = [] if low else _el_cands()
	var qs: Array = []
	for cd in cands:
		qs.append([cd[0], cd[2], EL_WARN])
	if job == "cut":
		qs.append(["@job", _el["pt"], EL_WARN])
		if _el["x"] != Vector3.INF:
			qs.append(["@swarm", _el_cut_point(_el["pt"], _el["x"]), EL_SWARM_R])
	elif job == "push":
		qs.append(["@job", _el["x"], 250.0])
	if not low:
		qs.append(["@hold", hold, EL_PUSH_R])
		qs.append(["@sl", s.lead.pos, EL_FLANK_R])
	var near := _el_scan(qs)
	var pick := {}
	var best := INF
	var from: Vector3 = el_lead.pos if not _el_on.is_empty() else (pair[0].pos + pair[1].pos) * 0.5
	for cd in cands:
		if near.has(cd[0]):
			var sc_v := float(near[cd[0]][0]) * float(cd[3]) + EL_TRAVEL * _flat2(from, cd[2])
			if sc_v < best:
				best = sc_v
				pick = {"key": cd[0], "kind": cd[1], "pt": cd[2], "x": near[cd[0]][1], "d": near[cd[0]][0], "cv": cd[4], "score": sc_v}
	if not pick.is_empty() and _el_sky_low(_el_cut_point(pick["pt"], pick["x"])):
		pick = {}  # (the people come first, but not into the lasers' open ground)
	# CUT: the worst threat to people the SL isn't on.
	if job == "cut":
		var nr = near.get("@job")
		_el["quiet"] = float(_el["quiet"]) + 1.0 if nr == null else 0.0
		if nr != null:
			_el["x"] = nr[1]
		var sw_n := int((near.get("@swarm", [0, 0, 0]) as Array)[2])
		if not bool(_el.get("back", false)) and sw_n >= EL_SWARM_N:
			_el["back"] = true
			if _log:
				LogBatch.out("EVAC %.1f ELEMENT cut %s: overwhelmed (%d BETA within %.0f m of the pair's point): back onto the people" % [m.mission_t, String(_el["key"]), sw_n, EL_SWARM_R])
		elif bool(_el.get("back", false)) and sw_n < EL_SWARM_N / 2:
			_el["back"] = false
		if not pick.is_empty() and String(pick["key"]) != String(_el["key"]) and (float(pick["score"]) < EL_SWITCH_NOW * float(_el.get("score", INF)) \
				or float(pick["score"]) < EL_SWITCH * float(_el.get("score", INF)) and float(_el["t"]) >= EL_COMMIT):
			_el_set("cut", pick, "worse: %s %.0f m off it" % [pick["key"], pick["d"]])
			return
		if float(_el["quiet"]) >= EL_QUIET:
			_el_set("with", {}, "%s clear" % String(_el["key"]))
		elif float(_el["t"]) >= EL_MAX:
			_el_set("with", {}, "%.0f s" % EL_MAX)
		elif nr != null:
			_el["score"] = float(nr[0]) * 0.9 + EL_TRAVEL * _flat2(from, _el["pt"])
		return
	if not pick.is_empty():
		_el_set("cut", pick, "%s: BETA %.0f m off it" % [pick["key"], pick["d"]])
		return
	# PUSH: a broken-off BETA out from the post, out of the mass, under an open sky.
	if job == "push":
		var nr2 = near.get("@job")
		if nr2 == null or _flat2(nr2[1], hold) > EL_PUSH_R * 1.2:
			_el["quiet"] = float(_el["quiet"]) + 1.0
		else:
			_el["quiet"] = 0.0
			_el["x"] = nr2[1]
			_el["pt"] = _el_push_point(nr2[1], hold)
		if float(_el["quiet"]) >= EL_QUIET or float(_el["t"]) >= EL_MAX or low or _mass_edge(_el["pt"]) < EL_PUSH_MASS * 0.6:
			_el_set("with", {}, "the push done")
		return
	var np = near.get("@hold")
	if np != null and _flat2(np[1], s.lead.pos) > EL_PUSH_SL:
		var pp := _el_push_point(np[1], hold)
		if _mass_edge(pp) > EL_PUSH_MASS and not _el_sky_low(pp):
			_el_set("push", {"key": "push", "pt": pp, "x": np[1]}, "BETA %.0f m out from the post" % float(np[0]))
			return
	# FLANK: the SL's element in contact: out to her side, raking them from there.
	var ns = near.get("@sl")
	if job == "flank":
		if not _def.is_empty():
			_el_set("town", {"key": "town", "pt": hold}, "the SL off on a detour")
			return
		_el["quiet"] = float(_el["quiet"]) + 1.0 if ns == null else 0.0
		if ns != null:
			_el["x"] = ns[1]
			_el["pt"] = _el_flank_point(ns[1], float(_el["side"]))
		if float(_el["quiet"]) >= EL_QUIET or float(_el["t"]) >= EL_MAX or low:
			_el_set("with", {}, "the SL's contact over")
		return
	if ns != null and not low and _def.is_empty() and (job != "with" or float(_el["t"]) >= 4.0):  # (not while the SL's off on a detour: then the town's theirs)
		var sd := _el_flank_side(ns[1])
		var fp := _el_flank_point(ns[1], sd)
		if _mass_edge(fp) > EL_FLANK_MASS and not _el_sky_low(fp):
			_el_set("flank", {"key": "flank", "pt": fp, "x": ns[1], "side": sd}, "the SL in contact, BETA %.0f m off her" % float(ns[0]))
			return
	if float(_el["t"]) < EL_DWELL:
		return  # (a low job, or back on the SL, holds a while: no ping-pong between them)
	# TOWN: the SL's off on a detour: the pair holds her post.
	if not _def.is_empty() and _flat2(s.lead.pos, hold) > EL_COVERED:
		if job != "town":
			_el_set("town", {"key": "town", "pt": hold}, "the SL off on a detour")
		return
	# SCREEN: the town quiet: out on the road with the nearest convoy to the town.
	if not low and _town_quiet >= EL_SCREEN_QUIET:
		var sc_cv = null
		var sc_d := EL_SCREEN_R
		for cv in convoys:
			if String(cv["state"]) != "road":
				continue
			var u = _lead_of(cv)
			if u != null and _flat2(u.pos, hold) < sc_d and _flat2(u.pos, s.lead.pos) > EL_COVERED:
				sc_cv = cv
				sc_d = _flat2(u.pos, hold)
		if sc_cv != null and not _el_sky_low(_lead_of(sc_cv).pos):
			if job != "screen" or int(_el["cv"]["id"]) != int(sc_cv["id"]):
				_el_set("screen", {"key": "convoy%d" % int(sc_cv["id"]), "pt": _lead_of(sc_cv).pos, "cv": sc_cv}, "convoy %d on the road, %.0f m out" % [int(sc_cv["id"]), sc_d])
			return
	if job != "with":
		_el_set("with", {}, "nothing doing")


## The flank's side of the SL: the town's (her right or her left, whichever is nearer the town's centre).
func _el_flank_side(x: Vector3) -> float:
	var lp: Vector3 = s.lead.pos
	var d := Vector3(x.x - lp.x, 0, x.z - lp.z).normalized()
	var perp := Vector3(-d.z, 0, d.x)
	return 1.0 if perp.dot(Vector3(centre.x - lp.x, 0, centre.z - lp.z)) >= 0.0 else -1.0


func _el_flank_point(x: Vector3, side: float) -> Vector3:
	var lp: Vector3 = s.lead.pos
	var d := Vector3(x.x - lp.x, 0, x.z - lp.z)
	if d.length() < 1.0:
		return lp
	d = d.normalized()
	return lp + Vector3(-d.z, 0, d.x) * side * EL_FLANK_OFF + d * EL_FLANK_FWD


func _el_push_point(x: Vector3, hold: Vector3) -> Vector3:
	var to := Vector3(hold.x - x.x, 0, hold.z - x.z)
	var d := to.length()
	return x + (to / d * minf(EL_PUSH_STAND, d * 0.5) if d > 1.0 else Vector3.ZERO)


## A new job for the pair: its calls, its order (ORDER PACE) and, once each takes it up, the pair on its point.
## now: an emergency (COVER, the lasers, stood down): at once, no order.
func _el_set(job: String, d: Dictionary, why: String, now := false) -> void:
	var was := String(_el["job"])
	var pair := _el_pair()
	var k0 := _el_kills(pair)
	_el = {"job": job, "key": String(d.get("key", "")), "t": 0.0, "quiet": 0.0, "pt": d.get("pt", Vector3.INF), "x": d.get("x", Vector3.INF),
		"k0": k0, "cv": d.get("cv"), "score": float(d.get("score", INF)), "kind": String(d.get("kind", "")), "side": float(d.get("side", 1.0))}
	_el_n[job] = int(_el_n.get(job, 0)) + 1
	if _log:
		LogBatch.out("EVAC %.1f ELEMENT %s -> %s%s (%s)%s" % [m.mission_t, was, job, (" " + String(_el["key"])) if String(_el["key"]) != "" and String(_el["key"]) != job else "", why,
			"" if pair.is_empty() else "; 02 %.0f m, 03 %.0f m from its point, the SL %.0f m" % [_flat2(pair[0].pos, _el["pt"]) if _el["pt"] != Vector3.INF else -1.0,
				_flat2(pair[1].pos, _el["pt"]) if _el["pt"] != Vector3.INF else -1.0, _flat2(s.lead.pos, _el["pt"]) if _el["pt"] != Vector3.INF else -1.0]])
	if pair.is_empty():
		_el_on.clear()
		OrderPace.cancel(_el_tk, "the pair's gone")
		_el_next = {}
		return
	if job == "with":
		if was in ["cut", "push", "flank", "screen", "town"] and not now:
			_say_throttled("el_back", ["st_rf_02_rejoin"], 30.0)  # "Clear here! Two and Three, coming back to you!"
		if now:
			OrderPace.cancel(_el_tk, why)
			_el_next = {}
			_el_on.clear()
			return
		_el_tk = OrderPace.merge(_el_tk, "the second element back on the SL")
		for w in pair:
			var wr: Wingman = w
			wr.order(_el_tk, func() -> void: _el_on.erase(wr))
		_el_next = {}
		return
	if now:
		OrderPace.cancel(_el_tk, why)
		_el_next = {}
		if _el_on.is_empty():
			_el_lead_from(pair)
		for w in pair:
			_el_on[w] = true
		return
	# The calls: the spotter's contact (its side of the town), the SL's order, Two taking it.
	if job in ["cut", "push"]:
		var x: Vector3 = _el["x"]
		var side := _el_side(x) if String(_el.get("kind", "")) != "side" else String({"N": "north", "E": "east", "S": "south", "W": "west"}[String(_el["key"])])
		var spot: Wingman = pair[0] if _flat2(pair[0].pos, x) <= _flat2(pair[1].pos, x) else pair[1]
		_say_throttled("el_spot", ["st_rf_0%d_%s" % [int(spot.slot), side]], 20.0, true)
	var sl_line := ""
	match String(_el.get("kind", "")) if job == "cut" else job:
		"convoy", "screen":
			sl_line = "st_rf_01_pair_road"  # "Two, Three: the road! Get between them and the buses!"
		"square", "crowd":
			sl_line = "st_rf_01_pair_square"  # "Two, Three: the square! Don't let them reach the people!"
		"side", "push", "flank":
			sl_line = "st_rf_01_split"  # "They're coming from two sides! Two, Three, take the flank! I'll hold the front!"
		"town":
			sl_line = "st_rf_01_pair_town"  # "Two, Three: hold the town till we're back!"
	if sl_line != "" and int(m.radio.leader_slot) == 1:
		_say_throttled("el_sl_" + sl_line, [sl_line], 25.0)
	_say_throttled("el_ack", ["st_rf_02_on_it"], 25.0)  # "On it! Three, with me!"
	_el_tk = OrderPace.merge(_el_tk, "the second element: %s %s" % [job, String(_el["key"])])
	_el_next = {"tk": _el_tk}
	for w in pair:
		var wr: Wingman = w
		wr.order(_el_tk, func() -> void:
			if _el_on.is_empty():
				_el_lead_from(_el_pair())
			_el_on[wr] = true)


func _el_lead_from(pair: Array) -> void:
	_el_alt = WingElement.lead_from(el_lead, pair, s.lead.yaw, s.lead.noe)


## The way the pair's spotter calls a contact: the side of the town the BETA are on.
func _el_side(x: Vector3) -> String:
	var b := fposmod(rad_to_deg(atan2(x.x - centre.x, -(x.z - centre.z))), 360.0)
	return ["north", "east", "south", "west"][int(fposmod(b + 45.0, 360.0) / 90.0) % 4]


func _el_kills(pair: Array) -> int:
	var n := 0
	for w in pair:
		n += int((Game.stats.get(w.slot, {}) as Dictionary).get("kills", 0))
	return n


## Every frame (host): the pair's point flown to its job's (in at NOE, then on the legs, as the SL's detour).
func _element_move(dt: float) -> void:
	if _el_on.is_empty():
		return
	var to_p: Vector3 = _el["pt"]
	if String(_el["job"]) == "cut" and _el["x"] != Vector3.INF and not bool(_el.get("back", false)):
		to_p = _el_cut_point(_el["pt"], _el["x"])
	elif String(_el["job"]) == "screen" and _el["cv"] != null:
		var u = _lead_of(_el["cv"])
		if u != null:
			var fwd := Vector3(sin(u.yaw), 0, cos(u.yaw)) if "yaw" in u else Vector3.FORWARD
			to_p = u.pos + Vector3(-fwd.z, 0, fwd.x) * 70.0 - fwd * 40.0  # (off its side, a little behind it: the pair rides with it)
	if not _el_next.is_empty() and OrderPace.pending(_el_next["tk"]):
		to_p = Vector3.INF  # (the order's still being given: the pair carries on where it was)
	if to_p == Vector3.INF:
		to_p = el_lead.pos
	_el_alt = WingElement.fly(el_lead, to_p, _el_alt, dt)  # (in at NOE from further than WingElement.NOE_GAP, then on the legs)
	if _log and m.mission_t - _el_log_t >= 10.0 and String(_el["job"]) != "with":
		_el_log_t = m.mission_t
		var pair := _el_pair()
		if pair.size() == 2:
			LogBatch.out("EVAC %.1f ELEMENT %s %s: its point %.0f m off the job's, 02 %.0f m / 03 %.0f m from it (%s / %s), BETA %s; the pair's kills +%d" % [m.mission_t,
				String(_el["job"]), String(_el["key"]), _flat2(el_lead.pos, to_p), _flat2(pair[0].pos, el_lead.pos), _flat2(pair[1].pos, el_lead.pos), pair[0].tac, pair[1].tac,
				("%.0f m off the people" % _flat2(_el["pt"], _el["x"])) if _el["x"] != Vector3.INF else "none", _el_kills(pair) - int(_el["k0"])])


## (--pace-audit) the second element's job now: "-" none (the flight as one), else job[:key].
func el_tag() -> String:
	if el_off or (_el_on.is_empty() and String(_el["job"]) == "with"):
		return "-" if _el_dissolved or el_off else "with"
	return String(_el["job"]) + (":" + String(_el["key"]) if String(_el["key"]) != "" and String(_el["key"]) != String(_el["job"]) else "")


## Is the pair on that convoy already (the SL's detour leaves it to them)?
func el_covers(cv: Dictionary) -> bool:
	if String(_el["job"]) != "cut" or _el["cv"] != cv or _el_on.size() < 2:
		return false
	for w in _el_on:
		if _flat2(w.pos, el_lead.pos) > 300.0:
			return false
	return true


## --eltrace (tests: tools/sortie/el_map.py draws it): the town once (ELMAP: the post, the square, the centre, the road
## out), then every ELTRACE_EVERY s an ELTRACE line: the pair's job and point, its threat, the SL's point, the player,
## the AI wing (callsign, where, HOLD / ENGAGE), the convoys on the road and the awake BETA within ELTRACE_R m of the town
## (every one, one walk of them: a test flag, never on in a game).
static var _eltrace := "--eltrace" in OS.get_cmdline_user_args()
const ELTRACE_EVERY := 2.0
const ELTRACE_R := 2600.0
var _eltrace_t := 0.0
var _eltrace_map := false


func _el_trace(dt: float) -> void:
	_eltrace_t -= dt
	if _eltrace_t > 0.0 or clock < 0.0 or Game.swarm == null:
		return
	_eltrace_t = ELTRACE_EVERY
	var xz := func(v: Vector3) -> String: return "%.0f,%.0f" % [v.x, v.z] if v != Vector3.INF else "-"
	if not _eltrace_map:
		_eltrace_map = true
		var rt: Array = []
		var main: PackedVector3Array = routes.get("main", PackedVector3Array())
		for i in range(0, main.size(), maxi(main.size() / 60, 1)):
			rt.append(xz.call(main[i]))
		LogBatch.out("ELMAP town=%s hold=%s muster=%s centre=%s lot=%s route=%s" % [town_name.replace(" ", "_"), xz.call(_v3(cfg.get("hold", cfg.get("c", [0, 0])))), xz.call(muster),
			xz.call(centre), xz.call(lot), ";".join(rt)])
	var ws: Array = []
	for w in Game.wing:
		if w is Wingman and w.alive and not OtherWing.owns(w.slot):
			ws.append("%s:%s:%s" % [w.callsign, xz.call(w.pos), w.tac if w.tac != "" else ("noe" if w.noe else "-")])
	var cvs: Array = []
	for cv in convoys:
		if String(cv["state"]) == "road":
			var u = _lead_of(cv)
			if u != null:
				cvs.append("%d:%s" % [int(cv["id"]), xz.call(u.pos)])
	var bs: Array = []
	var r2 := ELTRACE_R * ELTRACE_R
	for c in Game.swarm._active:
		var cp: Vector3 = Swarm.bpos(c)
		if Swarm.balive(c) and (cp.x - centre.x) * (cp.x - centre.x) + (cp.z - centre.z) * (cp.z - centre.z) < r2:
			bs.append(xz.call(cp))
	var tp: Vector3 = _el["pt"]
	if String(_el["job"]) == "cut" and _el["x"] != Vector3.INF:
		tp = _el_cut_point(_el["pt"], _el["x"])
	LogBatch.out("ELTRACE t=%.1f beat=%s job=%s key=%s on=%d el=%s pt=%s thr=%s lead=%s p=%s w=%s cv=%s sq=%d b=%s" % [m.mission_t, String(s.beat.get("id", "")), String(_el["job"]),
		String(_el["key"]) if String(_el["key"]) != "" else "-", _el_on.size(), xz.call(el_lead.pos), xz.call(tp), xz.call(_el["x"]), xz.call(s.lead.pos),
		xz.call(m.player.pos) if m.player != null else "-", ";".join(ws) if not ws.is_empty() else "-", ";".join(cvs) if not cvs.is_empty() else "-", waiting,
		";".join(bs) if not bs.is_empty() else "-"])


# --- the army on the outskirts ---

func _army_setup() -> void:
	if Game.allies == null:
		return
	for g in Game.allies.groups:
		if String(g["name"]).begins_with("army_") and not (g["units"] as Array).is_empty():
			var c := Vector3.ZERO
			for u in g["units"]:
				c += u.pos
			c /= (g["units"] as Array).size()
			var side := "THE OUTSKIRTS"
			var best := INF
			for ax in axes:
				var d: float = c.distance_to(axes[ax]["to"])
				if d < best:
					best = d
					side = String(axes[ax]["name"])
			_army.append({"units": g["units"], "at": c, "name": side, "overrun": false})


# --- the tick ---

var _prof_on := "--prof" in OS.get_cmdline_user_args()
var _pf_us := 0
var _pf_n := 0
var _pf_t := 0.0


func tick(dt: float) -> void:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	_tick(dt)
	if _prof_on:
		_pf_us += Time.get_ticks_usec() - t0
		_pf_n += 1
		_pf_t += dt
		if _pf_t >= 2.0:
			var live := 0
			for c in crowd.clumps:
				if c["alive"]:
					live += (c["figs"] as Array).size()
			LogBatch.out("PROF evac: tick %.3f ms, crowd draw %.3f ms/frame, %d figures alive, %d corpses, %d crowds, %d convoys on the road" % [_pf_us / 1000.0 / maxi(_pf_n, 1),
				crowd.prof_ms(), live, crowd.corpse_count(), clumps.filter(func(c): return String(c["state"]) in ["walk", "flee", "trapped"]).size(),
				convoys.filter(func(cv): return String(cv["state"]) == "road").size()])
			_pf_us = 0
			_pf_n = 0
			_pf_t = 0.0


## The last human pilot is down and the flight breaks off (scripts/after_action.gd calls this): the
## town is abandoned with whoever's still in it; the ledger goes on the debrief as it stands.
func after_action(held := false, seed := 0) -> void:
	if closed:
		return
	if held and authority:
		# The wing stayed and held the town without you: everyone still to go got out or died trying
		# (decided once, seeded: a client is sent the counts).
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var rest := still_to_go()
		var got := roundi(rest * rng.randf_range(0.45, 0.8))
		saved += got + _road_aboard()
		dead += rest - got
		in_town = 0
		waiting = 0
		for i in range(1, clumps.size()):
			if String(clumps[i]["state"]) in ["walk", "flee", "trapped"]:
				_touch(clumps[i])
				clumps[i]["people"] = 0
		if stops != null:
			stops.held()
		for cv in convoys:
			if String(cv["state"]) == "road":
				for j in (cv["aboard"] as Array).size():
					cv["aboard"][j] = 0
				cv["state"] = "out"
	_close(not held)
	debrief_now()
	if _log:
		LogBatch.out("EVAC %.1f the after-action: %s" % [m.mission_t, "the wing held the town without you" if held else "the flight's gone, the town abandoned"])


## People not yet out of the town (the after-action's objective: how much of it is left).
func still_to_go() -> int:
	return in_town + waiting + _walking_people()


## Nothing left to take the people still in the town: no convoy queued with a vehicle alive, none on
## the road, the ships (when they're the exit) sailed; at least one convoy lost (burned in the lot
## counts); and people still to go (everyone out, the spare buses still parked, is the evacuation done).
## Never once the last convoy has rolled (people walking in after it, the empty spares burning in the
## lot: they were left behind by it, not by every convoy burning); only before, or when the last call
## found nothing to put anyone on.
func _all_lost() -> bool:
	if stops != null:
		return not closed and clock >= 0.0 and not stops.buses.is_empty() and stops.lost_buses >= stops.buses.size() and still_to_go() > 0  # (every bus burned)
	if closed or clock < 0.0 or convoys.is_empty():
		return false
	if _last_rolling and not _no_transport:
		return false  # (the last convoy has gone: whoever missed it is left behind, its own verdict says how it went)
	if _ships_exit and not ships.is_empty() and _ships_state != "out":
		return false
	var gone := 0
	for cv in convoys:
		match String(cv["state"]):
			"road":
				return false
			"wait", "spare":
				if _cap_alive(cv) > 0:
					return false
				gone += 1
			"lost":
				gone += 1
	return gone > 0 and still_to_go() > 0


## Tests (--evac-burn-at=<s>): every convoy vehicle not yet out burns where it is (the BETA in the lot).
func _test_burn() -> void:
	var n := 0
	if stops != null:
		for b in stops.buses:  # (by bus stop: every bus not lost yet, loaded or not)
			if b["u"].alive:
				Game.allies._destroy(b["u"], "test burn")
				n += 1
	for cv in convoys:
		if String(cv["state"]) in ["wait", "spare", "road"]:
			for j in (cv["units"] as Array).size():
				var u = cv["units"][j]
				if u.alive and not bool(cv["out"][j]):
					Game.allies._destroy(u, "test burn")
					n += 1
	if _log:
		LogBatch.out("EVAC %.1f TEST every convoy burns: %d vehicles" % [m.mission_t, n])


func _tick(dt: float) -> void:
	if clock < 0.0 and String(s.beat.get("stage", "")) in ["threat", "comp", "exit"]:
		# (started part-way: --beat, a debug scene: the evacuation's already under way)
		cue([0.0, "evac_start"])
		alerts_on = true
	if clock >= 0.0:
		clock += dt
	var _hq := Hitch.t()  # (--cpuprof / --hitchlog: the evacuation's parts, evac.*: THE SEAWALL's wave-launch hitch hunt 2026-11-04)
	if authority:
		_lot_fold_tick()
		_crowds_tick(dt)
		_hq = Hitch.lap2("evac.crowds", _hq)
		if _stomp_test and clock > 20.0:
			_stomp_test_tick()
		_stomp_tick(dt)
		_hq = Hitch.lap2("evac.stomp", _hq)
		_convoys_tick(dt)
		_last_tick()
		_last_status()
		_hq = Hitch.lap2("evac.convoys", _hq)
		_check_t -= dt
		if _check_t <= 0.0:
			_check_t = 1.0
			if not plain:
				_sectors_tick()
				_road_watch_tick()
				_defend_tick()
				_element_tick()  # (the second element's job: Two and Three)
			if by_sea:
				var ob := String(m.hud.objective) if "objective" in m.hud else String(s.beat.get("objective", ""))
				if ob != "" and not _obj_seen.has(ob):
					_obj_seen[ob] = true
					if "QUAY" in ob or "SHIP" in ob:
						_obj_quay = true
			if not _half_said and saved * 2 >= total and total > 0:
				_half_said = true
				_say("st_rf_ev_half")
			if _burn_at >= 0.0 and (m.mission_t >= _burn_at if _burn_beat == "" else (String(s.beat.get("id", "")) == _burn_beat and s.beat_t >= _burn_at)):
				_burn_at = -1.0
				_test_burn()
		# (every frame: the beat's next line ("this is the last convoy!") mustn't go out in the second between)
		if not lost_all and _all_lost():
			lost_all = true
			_alert("EVERY CONVOY IS LOST")
			if _log:
				LogBatch.out("EVAC %.1f ALL CONVOYS LOST: %d still to go (waiting %d, in town %d, walking %d), nothing left to take them; convoys %s" % [m.mission_t,
					still_to_go(), waiting, in_town, _walking_people(), ",".join(convoys.map(func(cv): return "%d:%s" % [cv["id"], String(cv["state"]).substr(0, 2)]))])
	else:
		_client_tick(dt)
	_hq = Hitch.lap2("evac.checks", _hq)
	if authority and not plain:
		_escort_tick(dt)
		_bridge_tick(dt)
		_element_move(dt)
		if _eltrace:
			_el_trace(dt)
	_ships_tick(dt)
	_hq = Hitch.lap2("evac.escort", _hq)
	if pressure != null:
		pressure.tick(dt)
	_hq = Hitch.lap2("evac.pressure", _hq)
	if traffic != null:
		traffic.tick(dt)
	_hq = Hitch.lap2("evac.traffic", _hq)
	_fort_tick(dt)
	_hq = Hitch.lap2("evac.fort", _hq)  # (evac.rest's parts, perf pass 2026-12-05)
	_marks_tick(dt)
	_hq = Hitch.lap2("evac.marks", _hq)
	_rearm_tick(dt)
	_hq = Hitch.lap2("evac.rearm", _hq)
	_smoke(dt)
	_hq = Hitch.lap2("evac.smoke", _hq)  # (evac.rest's three, stage 3 of docs/multicore_plan.md)
	_hud()
	_hq = Hitch.lap2("evac.hud", _hq)
	_board_hud()
	_hq = Hitch.lap2("evac.board", _hq)
	_net_t -= dt
	if authority and _net_t <= 0.0:
		_net_t = NET_EVERY
		_live()
		if Net.online():
			Net.send_sortie_ev("evac", _state())
		if _log and fmod(m.mission_t, 20.0) < NET_EVERY:
			LogBatch.out("EVAC %.0f clock %.0f: out %d, road %d, waiting %d, in town %d, dead %d, left %d of %d; convoys %s; crowds %d" % [m.mission_t, clock, saved, _road_aboard(),
				waiting, in_town, dead, left, total, ",".join(convoys.map(func(cv): return "%d:%s" % [cv["id"], String(cv["state"]).substr(0, 2)])), clumps.filter(func(c): return String(c["state"]) in ["walk", "flee", "trapped"]).size()])
			if Hitch.cpuprof:
				LogBatch.out("EVAC %.0f CLUMPS %d in all, %d not gone, %d figure handles" % [m.mission_t, clumps.size(), clumps.filter(func(c): return String(c["state"]) != "gone").size(), crowd.clumps.size()])
			if stops != null:
				# (the ledger adds up: everyone in exactly one bucket)
				var sum := saved + _road_aboard() + waiting + in_town + _walking_people() + dead + left
				LogBatch.out("EVAC %.0f STOPS %s; walking %d; LEDGER %d of %d %s" % [m.mission_t, stops.log_line(), _walking_people(), sum, total, "OK" if sum == total else "OFF BY %d" % (sum - total)])
			if by_sea:
				var cs := {}
				for i in range(1, clumps.size()):
					var st := String(clumps[i]["state"])
					if st in ["walk", "flee", "trapped"]:
						cs[st] = int(cs.get(st, 0)) + int(clumps[i]["people"])
				LogBatch.out("EVAC %.0f SEA ships %s; the quay %s; walking %s" % [m.mission_t, ",".join(ships.map(func(x): return "%d:%s %d" % [int(x["id"]), String(x["state"]).substr(0, 2), int(x["load"])])),
					"BLOCKED (BETA on it)" if _sea_blocked else "open", str(cs)])


## Smoke on the horizon where they come from, and over the streets that broke.
func _smoke(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0 or Game.bombing == null:
		return
	_smoke_t = 2.2
	var cam_p: Vector3 = m.player.pos if m.player != null else centre
	for ax in axes:
		var f: Vector3 = axes[ax]["from"]
		if cam_p.distance_to(f) < 9000.0:
			Game.bombing.burn_puff(f + Vector3(_rng.randf_range(-120, 120), 30.0, _rng.randf_range(-120, 120)), 3.5)
	for sc in _sectors:
		if bool(sc["burned"]):
			var at: Vector3 = sc["at"]
			Game.bombing.burn_puff(at.lerp(centre, 0.35) + Vector3(_rng.randf_range(-60, 60), 8.0, _rng.randf_range(-60, 60)), 1.6)


## THE PANEL'S COUNTS, NOT EVERY TICK (stage 3 of docs/multicore_plan.md, 2026-12-08): the panel's Dictionary is still made
## every tick (its clocks, the alert's age and the lull are per tick as ever), but what takes a walk to count (the people on
## foot: every clump; the people aboard: every bus, convoy and ship; by sea the ships' line) and the crowd murmur's place
## (the nearest stop with a queue) are counted 0.1 s apart (_hud_every), or at once when the ledger moves (anyone out, dead, left,
## waiting, in town; a clump made; the quay blocked; the evacuation closed). _board_hud's note reads the same count: one
## walk of the clumps for both. --evac-hud-every=<s>: the gap (0: every tick, the old way). --evac-hud-parity: every tick
## the old panel made too and compared, key by key (EVAC HUD PARITY PASS / FAIL at the end).
static var _hud_every := _arg_f("--evac-hud-every=", 0.1)
static var _hud_par := "--evac-hud-parity" in OS.get_cmdline_user_args()
var _hud_t := 0.0
var _hud_sig := PackedInt64Array()
var _hud_road := 0
var _hud_walk := 0
var _hud_sea := ""
var _hud_wq := 0
var _hud_ok := false  # the counts above are this tick's panel's (_board_hud reads _hud_walk)
var _hud_pn := PackedInt64Array([0, 0, 0])  # (--evac-hud-parity) ticks compared, different, counts taken


static func _arg_f(key: String, dflt: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return dflt


func _hud() -> void:
	_hud_ok = false
	if plain and clock < 0.0:
		m.hud.evac = {}  # (THE SEAWALL: no evacuation panel until it's ordered, "evac_start")
		return
	if _hud_every <= 0.0:
		_hud_old()
		return
	_hud_t -= get_physics_process_delta_time()
	var sig := PackedInt64Array([saved, dead, left, waiting, in_town, shelter_walking, clumps.size(), _road_n, total, 1 if closed else 0, 1 if _sea_blocked else 0,
		1 if authority else 0, 1 if (_crowd_snd != null and _crowd_snd.playing) else 0])
	if _hud_t <= 0.0 or sig != _hud_sig or (m.hud.evac as Dictionary).is_empty():
		_hud_t = _hud_every
		_hud_sig = sig
		_hud_pn[2] += 1
		_hud_road = _road_aboard() if authority else _road_n
		_hud_walk = _walking_people()
		_hud_sea = sea_line() if by_sea else ""
		if _crowd_snd != null and _crowd_snd.playing and not closed and stops != null and m.player != null:
			# (by bus stop: the murmur at the stop nearest you with a queue, as loud as that queue)
			_crowd_snd.position = stops.focus(m.player.pos) + Vector3(0, 3, 0)
			_hud_wq = stops.near(_crowd_snd.position, 30.0)
	_hud_ok = true
	if _crowd_snd != null and _crowd_snd.playing and not closed:
		_crowd_snd.volume_db = lerpf(-24.0, 0.0, clampf(float(_hud_wq if stops != null and m.player != null else waiting) / 600.0, 0.0, 1.0))
	m.hud.evac = {"town": town_name, "total": total, "held": held, "saved": saved, "dead": dead, "left": left, "road": _hud_road, "waiting": waiting, "in_town": in_town + _hud_walk,
		"clock": clock, "alert": alert_text if m.mission_t - alert_t < 6.0 else "", "alert_t": m.mission_t - alert_t, "closed": closed, "abandoned": abandoned,
		"ships": _ships_state, "next": _next_convoy(), "board": _last_called and not _last_rolling and _last_mode != "ships" and not closed,
		"sea": by_sea, "sea_line": _hud_sea, "where": sq_name(), "lull": pressure.lull_left if pressure != null and not closed else 0.0}
	if _hud_par:
		var now: Dictionary = m.hud.evac
		var snd_p := _crowd_snd.position if _crowd_snd != null else Vector3.ZERO
		var snd_v := _crowd_snd.volume_db if _crowd_snd != null else 0.0
		_hud_old()
		var was: Dictionary = m.hud.evac
		m.hud.evac = now
		_hud_pn[0] += 1
		var bad := ""
		for k in was:
			if not now.has(k) or typeof(now[k]) != typeof(was[k]) or now[k] != was[k]:
				bad += " %s: %s, the old way %s;" % [k, str(now.get(k)), str(was[k])]
		if now.size() != was.size():
			bad += " %d keys, the old way %d;" % [now.size(), was.size()]
		if _crowd_snd != null and (_crowd_snd.position != snd_p or _crowd_snd.volume_db != snd_v):
			bad += " the murmur at %s %.2f dB, the old way %s %.2f dB;" % [str(snd_p), snd_v, str(_crowd_snd.position), _crowd_snd.volume_db]
		if bad != "":
			_hud_pn[1] += 1
			if _hud_pn[1] <= 12:
				LogBatch.out("EVAC HUD PARITY DIFF tick %d (%.2f):%s" % [Engine.get_physics_frames(), m.mission_t, bad])


func _exit_tree() -> void:
	if live == self:
		live = null
	if _crowd_par and not authority:
		LogBatch.out("CROWD PARITY (guest) %s: the host's crowds found by id %d times and compared with the walk, %d different" % [
			"PASS" if _cid_pn[1] == 0 and _cid_pn[0] > 0 else "FAIL", _cid_pn[0], _cid_pn[1]])
	elif _crowd_par:
		var cs_ok: bool = _cs_pn[4] == 0 and (_cs_pn[0] > 0 or _cs == null)
		LogBatch.out("CROWD PARITY %s: the clumps' list: %d walks and %d clumps checked (%d left out at most), %d different; %s; the C++ tick: %s" % [
			"PASS" if _ix_pn[2] == 0 and _ix_pn[0] > 0 and crowd.par_ok() and cs_ok else "FAIL", _ix_pn[0], _ix_pn[1], _ix_pn[3], _ix_pn[2], crowd.par_line(),
			("%d ticks, %d clump ticks answered in C++ (%d of them steps) and compared, %d deferred to the GDScript, %d rows checked before their tick, %d different" % [
			_cs_pn[0], _cs_pn[1], _cs_pn[5], _cs_pn[2], _cs_pn[3], _cs_pn[4]]) if _cs != null else "not run (GDScript)"])
	if _hud_par:
		LogBatch.out("EVAC HUD PARITY %s: %d ticks compared (the panel key by key, the murmur's place and volume, the BOARDING note), %d different; the counts taken on %d of them" % [
			"PASS" if _hud_pn[1] == 0 and _hud_pn[0] > 0 else "FAIL", _hud_pn[0], _hud_pn[1], _hud_pn[2]])


## The panel as it was made before 2026-12-08, everything counted every tick (--evac-hud-every=0, and --evac-hud-parity's other side).
func _hud_old() -> void:
	var road := _road_aboard() if authority else _road_n
	if _crowd_snd != null and _crowd_snd.playing and not closed:
		var wq := waiting
		if stops != null and m.player != null:
			# (by bus stop: the murmur at the stop nearest you with a queue, as loud as that queue)
			_crowd_snd.position = stops.focus(m.player.pos) + Vector3(0, 3, 0)
			wq = stops.near(_crowd_snd.position, 30.0)
		_crowd_snd.volume_db = lerpf(-24.0, 0.0, clampf(float(wq) / 600.0, 0.0, 1.0))
	m.hud.evac = {"town": town_name, "total": total, "held": held, "saved": saved, "dead": dead, "left": left, "road": road, "waiting": waiting, "in_town": in_town + _walking_people(),
		"clock": clock, "alert": alert_text if m.mission_t - alert_t < 6.0 else "", "alert_t": m.mission_t - alert_t, "closed": closed, "abandoned": abandoned,
		"ships": _ships_state, "next": _next_convoy(), "board": _last_called and not _last_rolling and _last_mode != "ships" and not closed,
		"sea": by_sea, "sea_line": sea_line() if by_sea else "", "where": sq_name(), "lull": pressure.lull_left if pressure != null and not closed else 0.0}


## Seconds to the next convoy's departure (-1: none due: the last is called, or none left).
var _next_cache := -1.0


func _next_convoy() -> float:
	if not authority:
		return _next_cache
	if by_sea:
		return _sea_next() if not closed else -1.0
	if _last_called:
		return board_left()  # (the last convoy boarding: its clock; the clients' HUD reads it from here too)
	if clock < 0.0 or closed:
		return -1.0
	var best := INF
	for cv in convoys:
		if String(cv["state"]) == "wait" and not bool(cv["last"]):
			best = minf(best, float(cv["t"]) - clock)
	return maxf(best, 0.0) if best < INF else -1.0


func _walking_people() -> int:
	var n := 0
	if _ix_on and authority:
		_ix_sync()
		for i in _ix:
			if String(clumps[i]["state"]) in ["walk", "flee", "trapped"]:
				n += int(clumps[i]["people"])
		if _crowd_par:
			_ix_check(["gone", "left"], "the people on foot")
			if n != _walking_people_all():
				_ix_pn[2] += 1
				if _ix_pn[2] <= 12:
					LogBatch.out("CROWD PARITY DIFF tick %d: the people on foot %d, the whole walk %d" % [Engine.get_physics_frames(), n, _walking_people_all()])
		return n
	return _walking_people_all()


func _walking_people_all() -> int:
	var n := 0
	for i in range(1, clumps.size()):
		if String(clumps[i]["state"]) in ["walk", "flee", "trapped"]:
			n += int(clumps[i]["people"])
	return n


## The places to walk for a count of the people on their way (stage 3 E, 2026-12-09): the host's list of the clumps not
## yet seen "gone" or "left" (_ix), else every clump from 1, as before. Only for walks that pass over "gone" and "left"
## anyway (--crowd-parity checks that what the list leaves out is one or the other).
var _all_ix := PackedInt32Array()
func _walk_list(what: String) -> PackedInt32Array:
	if _ix_on and authority:
		_ix_sync()
		if _crowd_par:
			_ix_check(["gone", "left"], what)
		return _ix
	if _all_ix.size() != maxi(clumps.size() - 1, 0):
		_all_ix.resize(maxi(clumps.size() - 1, 0))
		for k in _all_ix.size():
			_all_ix[k] = k + 1
	return _all_ix


## People on foot within r of a point (on their way, not trapped).
func _walking_near(p: Vector3, r: float) -> int:
	var n := 0
	for i in _walk_list("the people near"):
		var c: Dictionary = clumps[i]
		if String(c["state"]) in ["walk", "flee"] and Vector2(c["pos"].x - p.x, c["pos"].z - p.z).length() < r:
			n += int(c["people"])
	return n


## The folded lot alert: "LOT OVERRUN: n VEHICLES LOST", refreshed as the count climbs (at most every LOT_FOLD_GAP).
func _lot_fold_tick() -> void:
	if _lot_lost <= LOT_ALERT_SINGLE or _lot_lost == _lot_shown or m.mission_t - _lot_shown_t < LOT_FOLD_GAP or closed:
		return
	_lot_shown = _lot_lost
	_lot_shown_t = m.mission_t
	_alert("LOT OVERRUN: %d VEHICLES LOST" % _lot_lost)


func _alert(text: String) -> void:
	alert_text = text
	alert_t = m.mission_t
	if authority and Net.online():
		_send_fx({"k": "alert", "text": text})
	if _log:
		LogBatch.out("EVAC %.1f ALERT %s" % [m.mission_t, text])


# --- cues and exits ---

func cue(c: Array) -> bool:
	match String(c[1]):
		"civ_cars":
			# [t, "civ_cars", n]: the next n of the fleeing cars off down the road (scripts/civ_traffic.gd; the host's)
			if traffic != null:
				traffic.burst(int(c[2]) if c.size() > 2 else 4)
		"evac_start":
			if clock < 0.0:
				clock = 0.0
				if shelter_on:
					# (everyone not below yet, and everyone who is, all still "in town" on the ledger: the order's for all of them)
					shelter_left = 0
					_rate = float(in_town) / _shelter_out_s
					_early_go = false
				if stops != null and authority:
					stops.start()
			if _siren != null and not _siren.playing:
				_siren.play()
			if _crowd_snd != null and not _crowd_snd.playing:
				_crowd_snd.play()
		"air_raid":
			# [t, "air_raid"]: the city's sirens from the start, before any evacuation order (THE SEAWALL, the Developer's playtest
			# 2026-11-06, #4: "have some air raid sirens going off in the city"): heard right across the bay
			if _siren != null:
				_siren.unit_size = 1100.0
				_siren.max_distance = 14000.0
				if not _siren.playing:
					_siren.play()
		"evac_cam":
			var what := String(c[2]) if c.size() > 2 else "muster"
			var at := muster if what == "muster" else centre
			if what == "muster" and stops != null:
				at = stops.focus(m.player.pos if m.player != null else centre)  # (no square: the stop nearest you with a queue)
			_cam_local(at, String(c[3]) if c.size() > 3 else town_name, String(c[4]) if c.size() > 4 else "", 7.0, null, "", 70.0)
		"evac_alerts":
			alerts_on = bool(c[2])
		"raze":
			# [t, "raze", r]: THE RAZE (scripts/evac_pressure.gd): every Destroyer-class within r m of the town levels it as it
			# goes; 0 stops it. The host's.
			if pressure != null:
				pressure.raze_r = float(c[2]) if c.size() > 2 else 3000.0
		"evac_breakdown":
			if authority:
				_breakdown_arm()
		"evac_bridge":
			# [t, "evac_bridge"]: down now. [t, "evac_bridge", group, cap s]: down when that group's charge gets
			# there (a living one within BRIDGE_R of it), or at the cap with any of it still alive; all of it
			# dead first and the bridge holds. It used to go 9 s after the charge woke, ~800 m short of it.
			if c.size() > 2:
				if authority and _bridge_watch.is_empty() and route_now != "alt":
					_bridge_watch = {"g": String(c[2]), "t": 0.0, "cap": float(c[3]) if c.size() > 3 else 40.0}
			else:
				_bridge()
		"evac_trapped":
			if authority:
				_trapped_start()
		"evac_last":
			_last_call(String(c[2]) if c.size() > 2 else "convoy")  # (a client: only the boarding countdown)
		"evac_ships":
			_ships_sail()
			if authority and Net.online():
				_send_fx({"k": "ships"})
		"evac_follow":
			_follow = bool(c[2])
		"evac_net_last":
			# [t, "evac_net_last", take]: that take on the army net now, then the net goes dead (every machine).
			if net != null:
				net.last(String(c[2]))
		"evac_close":
			# [t, "evac_close"(, true)]: true: the town was held (THE SEAWALL's wall still up): those still in it are safe
			held = c.size() > 2 and bool(c[2]) and not closed
			_close(false)
		"evac_abandon":
			_close(true)
		"spot_road":
			_road_watch = m.mission_t + 45.0
		"evac_boarding_say":
			# [t, "evac_boarding_say", line]: only while the last convoy is still loading (not rolled, people at the lot).
			if authority and _last_called and not _last_rolling and waiting > 0:
				_say(String(c[2]), true)
		"evac_left_say":
			# [t, "evac_left_say", line(, else line(, urgent))]: the line only if anyone was left behind when the
			# evacuation closed ("there are still people in the town!" over a town that's empty is nonsense);
			# else the other one, if given. The host decides.
			if authority:
				var lid := String(c[2]) if left > 0 else (String(c[3]) if c.size() > 3 else "")
				if lid != "":
					_say(lid, c.size() > 4 and bool(c[4]))
		"evac_calm":
			# [t, "evac_calm", line, r]: the line only if it's true: nothing awake within r m of the town's
			# centre ("it's gone quiet" while the tide still streams in is nonsense). The host decides; its
			# _say reaches the clients.
			if authority and Game.swarm != null:
				var r := float(c[3]) if c.size() > 3 else 1200.0
				var calm: bool = (Scan.nearest(Game.swarm, centre, r) as Dictionary).is_empty() and _mass_edge(centre) > r
				if _log:
					LogBatch.out("EVAC %.1f calm check (%.0f m): %s" % [m.mission_t, r, "quiet: %s" % String(c[2]) if calm else "not quiet: no %s" % String(c[2])])
				if calm:
					_say(String(c[2]))
		"evac_verdict", "evac_verdict_bd", "evac_verdict_tr", "evac_verdict_last", "evac_verdict_ships":
			if authority:
				_verdict(String(c[1]))
		_:
			return false
	return true


func until(u: Dictionary, to: String) -> String:
	if u.has("evac_released") and total > 0 and float(released + dead) / float(total) >= float(u["evac_released"]):
		return to
	if u.has("evac_t") and clock >= float(u["evac_t"]):
		return to
	if u.has("convoy_rolling") and (_last_rolling or _last_mode == "ships"):
		return to
	if u.has("convoy_out") and _last_out:
		return to
	if u.has("ships_out") and (_ships_state == "out" or ships.is_empty()):
		return to
	if u.has("trapped_done") and (trapped.is_empty() or String(trapped.get("state", "")) != "trapped" or int(trapped["c"]["people"]) <= 0):
		if not trapped.is_empty() and trapped.has("c") and int(trapped["c"]["people"]) <= 0:
			trapped["state"] = "dead"
		return to
	if u.has("breakdown_done") and (bd.is_empty() or String(bd.get("state", "")) in ["fixed", "lost", "none"]):
		return to
	if u.has("town_empty") and in_town <= 0 and waiting <= 0 and _walking_people() <= 0 and s.beat_t >= float(u.get("wall_lost_after", 0.0)):
		return to
	if u.has("evac_out") and _all_out():
		return to  # (GAME OPERATIONS' EVACUATION: UNTIL EVERYONE IS OUT, list item 44)
	if u.has("rolled_for") and _last_rolling and _last_mode != "ships" and _rolled_t >= 0.0 and clock - _rolled_t >= float(u["rolled_for"]):
		return to  # (the last convoys gone that long: nothing left to hold the town for; the fall-back's stragglers are left)
	if u.has("wall_lost") and SeawallSite.current != null and SeawallSite.current.breaches() >= int(u["wall_lost"]) and s.beat_t >= float(u.get("wall_lost_after", 0.0)):
		return to  # (THE SEAWALL: that many of the wall's segments breached: the wall is lost)
	if u.has("breach_to") and SeawallSite.current != null and SeawallSite.current.breaches() >= 1:
		return String(u["breach_to"])  # (THE SEAWALL: the first hole in the wall: that beat, the city's fight)
	if u.has("road_clear") and (not authority or _road_aboard() <= 0):
		return to  # (every convoy out or lost, the ships out: nobody left between the town and the line)
	return ""


## UNTIL EVERYONE IS OUT (list item 44, GAME OPERATIONS' "evac_all": THE SEAWALL's hold waits on it): nobody left in the
## town, at its stops, walking to them or on the road out (the dead aren't waited for); or nothing left to take them (every
## bus lost, the stops' evacuation). The host's (Story._next).
func _all_out() -> bool:
	if in_town + waiting + _walking_people() + _road_aboard() <= 0:
		return true
	if stops != null and not stops.buses.is_empty():
		for b in stops.buses:
			if b["u"].alive and String(b["state"]) != "lost":
				return false
		return true
	return false


func _close(abandon: bool) -> void:
	if closed:
		return
	closed = true
	abandoned = abandon
	complete = not abandon
	if authority:
		var stuck := in_town + waiting + _walking_people()
		left += stuck
		in_town = 0
		waiting = 0
		if not clumps.is_empty():
			if clumps[0]["proxy"] != null:
				clumps[0]["proxy"].exposed = true  # (still standing there: the BETA come for them)
			# (the square's crowd is counted left behind now: they stand there, but nothing more is taken off the
			# ledger for them. Its count used to stay up and the BETA "killed" them again: dead + left over the total)
			clumps[0]["people"] = 0
		if stops != null:
			stops.close()  # (the queues' people are in `stuck`; the buses with anyone aboard go)
		for i in range(1, clumps.size()):
			var c: Dictionary = clumps[i]
			if String(c["state"]) in ["walk", "flee", "trapped", "stop"]:
				_touch(c)
				c["people"] = 0
				c["state"] = "left"  # (they stay where they are: nobody's coming)
				crowd.clump_set(int(c["h"]), c["pos"], float(c["yaw"]), 0.0, 0.9)
				if c["proxy"] != null:
					c["proxy"].exposed = true
		if _log:
			LogBatch.out("EVAC %.1f %s: out %d, on the road %d, dead %d, left behind %d of %d" % [m.mission_t, "ABANDONED" if abandon else "CLOSED", saved, _road_aboard(), dead, left, total])
	if _crowd_snd != null:
		var tc := create_tween()
		tc.tween_property(_crowd_snd, "volume_db", -60.0, 8.0)
		tc.tween_callback(_crowd_snd.stop)
	if _siren != null:
		var tw := create_tween()
		tw.tween_property(_siren, "volume_db", -60.0, 6.0)
		tw.tween_callback(_siren.stop)
	_live()


func _verdict(kind: String) -> void:
	match kind:
		"evac_verdict_bd":
			_say("st_rf_dr_moving" if String(bd.get("state", "")) == "fixed" else "st_rf_ev_bd_lost", true)
		"evac_verdict_tr":
			# (nothing if nobody was trapped: the streets were already empty when it came up)
			var ts := String(trapped.get("state", "none"))
			if ts != "none":
				_say("st_rf_ev_trapped_out" if ts == "out" else "st_rf_ev_trapped_dead", true)
		"evac_verdict_last":
			if _last_fate == "out":
				_say("st_rf_dr_through", true)
				_say("st_rf_01_through")
			elif _last_fate == "lost":
				_say("st_rf_ev_last_lost", true)
				_say("st_rf_01_lost")
		"evac_verdict_ships":
			# ("they all made it" only if the ships took anyone: an overrun quay sails them empty)
			if _ships_load != 0:
				_say("st_rf_ev_ships_out", true)
		"evac_verdict":
			if abandoned:
				return
			var f := float(saved + _road_aboard()) / maxf(float(total), 1.0)  # (those still on the road: on their way)
			if held and f < 0.8:
				return  # (the rest are safe behind the wall: "we hardly saved anyone" isn't true)
			_say("st_rf_ev_v_good" if f >= 0.8 else ("st_rf_ev_v_mixed" if f >= 0.5 else "st_rf_ev_v_bad"))


## The objective (MissionStatus): the evacuation ran to its end with the flight there (not withdrawn,
## not abandoned). Under min_saved of the town out it's still done, short of its mark: a PYRRHIC
## VICTORY with the share saved (objective_short), never FAILURE - WITHDRAWN.
## Everyone away with the flight still there (NO END never closes the evacuation) is done as well: a player who held till all
## 15,000 were out could only end it as FAILURE - WITHDRAWN (2026-12-24).
func objective_done(min_saved: float) -> bool:
	return (complete or town_away(min_saved)) and not abandoned


## The evacuation's run and nobody's left to get out (in the town, at its stops, on foot or on the road), at least min_saved of them safe.
func town_away(min_saved: float) -> bool:
	return total > 0 and clock >= 0.0 and float(saved) >= maxf(min_saved, 0.01) * float(total) \
		and in_town + waiting + _walking_people() + (_road_aboard() if authority else _road_n) <= 0


func objective_short(min_saved: float) -> String:
	var out := float(saved + (_road_aboard() if authority else _road_n))  # (the road's: evacuated too, as debrief())
	if held or not objective_done(min_saved) or out >= min_saved * float(total):
		return ""
	return "%d%% SAVED" % roundi(100.0 * out / maxf(float(total), 1.0))


## The civilians' ledger for the debrief (Hud.debrief_evac) and the facts (Game.sortie_outcome).
func debrief() -> Dictionary:
	var road := _road_aboard() if authority else _road_n
	# (those still on the road out at the end are alive and on their way: evacuated (the Developer 2026-11-29: "civs on the road are
	# still alive so count them as evacced"); "road" stays 0 on the ledger)
	var d := {"town": town_name, "total": total, "saved": saved + road, "dead": dead, "left": left + (in_town + waiting + _walking_people() if not closed else 0),
		"road": 0, "convoys_out": _out_convoys, "convoys_lost": _convoys_lost(), "convoys_burned": _convoys_burned(), "lost_all": lost_all,
		"convoys": convoys.size() if stops == null else stops.buses.size(), "last": _last_fate, "ships": _ships_state, "abandoned": abandoned, "complete": complete}
	if held:
		d["held"] = int(d["left"])
		d["left"] = 0
	return d


## The debrief is coming: the ledger on it, the facts kept (Game.sortie_outcome).
func debrief_now() -> void:
	var d := debrief()
	m.hud.debrief_evac = d
	var r: Dictionary = m.mission_data.get("sortie_roll", {})
	Game.sortie_outcome = d.duplicate()
	Game.sortie_outcome["type"] = "refugee"
	Game.sortie_outcome["picks"] = r.get("picks", {})
	Game.sortie_outcome["zone"] = String(r.get("zone", ""))
	if _log:
		LogBatch.out("EVAC DEBRIEF %s" % str(d))
	if pressure != null:
		pressure.report()


func _live() -> void:
	var r: Dictionary = m.mission_data.get("sortie_roll", {})
	Game.sortie_live = {"type": "refugee", "town": town_name, "total": total, "saved": saved, "dead": dead, "left": left, "road": _road_aboard(), "waiting": waiting,
		"in_town": in_town, "clock": clock, "abandoned": abandoned, "complete": complete, "last_convoy": _last_fate, "ships": _ships_state,
		"picks": r.get("picks", {}), "hot": alert_text}


# --- lines, insets, sound ---

func _say(id: String, urgent := false) -> void:
	if not m.radio.EVENTS.has(id):
		return
	_line_t[id] = m.mission_t
	_queue_front(id, urgent)
	if authority and Net.online():
		_send_fx({"k": "say", "id": id, "u": urgent})


## An evac line goes ahead of the story's queued talk (time-critical: dropped after 8 s). Several in the
## same frame keep the order they were said in (each used to go in at the head, so the last said came
## first: the SL's "they're breaking through, on me!" before evacuation control had said where).
func _queue_front(id: String, urgent: bool) -> void:
	if m.mission_t != _sayq_t:
		_sayq_t = m.mission_t
		_sayq_n = 0
	# (each later one of a run gets 5 s more before it's stale: the third of three used to be dropped waiting on the first two)
	s._queue.insert(mini(_sayq_n, s._queue.size()), [m.mission_t, id, urgent, m.mission_t + 8.0 + 5.0 * _sayq_n])
	_sayq_n += 1


## A line the host's story said on its own (a contact call: the story's callouts run on the host only,
## they follow the formations it moves): the clients hear it too.
func relay_say(id: String) -> void:
	if authority and Net.online():
		_send_fx({"k": "say", "id": id, "u": false})


func _say_throttled(group: String, ids: Array, gap: float, urgent := false) -> void:
	if m.mission_t - float(_say_t.get(group, -1000.0)) < gap:
		return
	# (the Developer, 2026-10-11, no repeated barks: "Lead bus, moving out!" four convoys running was a
	# random pick of three. The take said longest ago (never said first); a routine one said within
	# PilotRadio.REPEAT_GAP s stays unsaid rather than come round again; an urgent one is news: said.)
	var pool := ids.duplicate()
	pool.shuffle()
	var id := String(pool[0])
	for x in pool:
		if float(_line_t.get(String(x), -1.0e9)) < float(_line_t.get(id, -1.0e9)):
			id = String(x)
	if m.mission_t - float(_line_t.get(id, -1.0e9)) < (URGENT_REPEAT if urgent else PilotRadio.REPEAT_GAP):
		return
	_say_t[group] = m.mission_t
	_say(id, urgent)


func _cam(at: Vector3, label: String, status: String, secs: float, unit = null, lost := "CONTACT LOST", dist := 55.0) -> void:
	_cam_local(at, label, status, secs, unit, lost, dist)
	if authority and Net.online():
		_send_fx({"k": "cam", "x": at.x, "z": at.z, "label": label, "status": status, "secs": secs, "lost": lost, "dist": dist})


func _cam_local(at: Vector3, label: String, status: String, secs: float, unit = null, lost := "CONTACT LOST", dist := 55.0) -> void:
	if cam != null:
		cam.show(at, label, status, secs, unit, lost, dist)


func _poke_net(death: bool) -> void:
	if net == null:
		return
	if death:
		net.death()
	else:
		net.poke()


## A loss: the music drops away for a breath, then comes back.
func _music_dip(secs := 5.0) -> void:
	if s._music_loop.is_empty() and not m.music.playing:
		return
	m.music_trim = s._music_base - 30.0
	s._trim_to = s._music_base
	s._trim_rate = 30.0 / secs


func _sound_setup() -> void:
	# (the mission's own siren when it names one: THE SEAWALL trials the classic long, drawn-out wail, the Developer 2026-11-08)
	var siren_path := "res://audio/sfx/%s.ogg" % String(cfg.get("siren", "evac_siren"))
	if ResourceLoader.exists(siren_path):
		_siren = AudioStreamPlayer3D.new()
		var st = load(siren_path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_siren.stream = st
		_siren.bus = Game.sfx_bus()
		_siren.unit_size = 220.0
		_siren.max_distance = 4500.0
		_siren.volume_db = -4.0
		_siren.position = muster + Vector3(0, 14, 0)
		add_child(_siren)
	var crowd_path := "res://audio/sfx/evac_crowd.ogg"
	if ResourceLoader.exists(crowd_path):
		_crowd_snd = AudioStreamPlayer3D.new()
		var cs = load(crowd_path)
		if cs is AudioStreamOggVorbis:
			(cs as AudioStreamOggVorbis).loop = true
		_crowd_snd.stream = cs
		_crowd_snd.bus = Game.voice_bus()  # (the crowd's murmur: voices; VOICE ACTING: muted with the setting)
		_crowd_snd.unit_size = 60.0
		_crowd_snd.max_distance = 1400.0
		_crowd_snd.volume_db = -2.0
		_crowd_snd.position = muster + Vector3(0, 3, 0)
		add_child(_crowd_snd)
	var horn_path := "res://audio/sfx/evac_horn.ogg"
	if ResourceLoader.exists(horn_path) and not ships.is_empty():
		_horn = AudioStreamPlayer3D.new()
		_horn.stream = load(horn_path)
		_horn.bus = Game.sfx_bus()
		_horn.unit_size = 400.0
		_horn.max_distance = 9000.0
		_horn.volume_db = 4.0
		add_child(_horn)


# --- network ---

func _state() -> Dictionary:
	var cl := []
	for c in clumps:
		if String(c["state"]) in ["gone"]:
			continue
		cl.append([int(c["id"]), snappedf(c["pos"].x, 0.1), snappedf(c["pos"].z, 0.1), int(c["people"]), String(c["state"]), snappedf(float(c["yaw"]), 0.01)])
	var sh := []
	for x in ships:
		sh.append([snappedf(x["pos"].x, 0.1), snappedf(x["pos"].z, 0.1), snappedf(float(x["yaw"]), 0.01), String(x["state"]), int(x["load"]), int(x["cap"]), snappedf(float(x.get("sink", 0.0)), 0.01)])
	return {"t": clock, "s": saved, "d": dead, "l": left, "w": waiting, "tn": in_town, "rd": _road_aboard(), "r": released, "cl": cl, "sh": sh,
		"c": closed, "ab": abandoned, "hot": [_hot.x, _hot.z], "nx": _next_convoy(), "co": _out_convoys, "cx": _convoys_lost(), "cb": _convoys_burned(), "la": lost_all, "last": [s.points["evac_last"].x, s.points["evac_last"].z],
		"bd": [s.points["evac_breakdown"].x, s.points["evac_breakdown"].z], "lf": _last_fate, "lr": _last_rolling, "so": _ships_state, "sb": _sea_blocked,
		"pr": pressure.state() if pressure != null else [], "sp": stops.state() if stops != null else [],
		"df": [String(_def.get("kind", "")), snappedf((s.points.get("evac_convoy", lot) as Vector3).x, 0.1), snappedf((s.points.get("evac_convoy", lot) as Vector3).z, 0.1),
			int(_def["cv"]["id"]) if not _def.is_empty() else 0, "alt" if not _def.is_empty() and String(_def["cv"]["route"]) == "alt" else "main"]}


var _road_n := 0  # (a client: the host's count of people on the road)
var _client_log_t := -100.0
var _client_sea_log_t := -100.0
var _lost_n := 0  # (a client: the host's count of convoys lost on the road)


func _convoys_lost() -> int:
	if not authority:
		return _lost_n
	return convoys.filter(func(cv): return String(cv["state"]) == "lost" and float(cv["dep_t"]) >= 0.0).size()


## Convoys burned where they were queued, never away (every vehicle of it dead before it left).
var _burned_n := 0  # (a client: the host's count)


func _convoys_burned() -> int:
	if not authority:
		return _burned_n
	return convoys.filter(func(cv): return float(cv["dep_t"]) < 0.0 and (String(cv["state"]) == "lost" or (String(cv["state"]) in ["wait", "spare"] and _cap_alive(cv) <= 0))).size()


func _send_fx(d: Dictionary) -> void:
	Net.send_sortie_ev("evac_fx", d)


func _on_net(kind: String, d: Dictionary, _from: int) -> void:
	if authority:
		return
	match kind:
		"evac":
			clock = float(d.get("t", clock))
			saved = int(d.get("s", 0))
			dead = int(d.get("d", 0))
			left = int(d.get("l", 0))
			waiting = int(d.get("w", 0))
			in_town = int(d.get("tn", 0))
			released = int(d.get("r", 0))
			_road_n = int(d.get("rd", 0))
			_next_cache = float(d.get("nx", -1.0))
			_out_convoys = int(d.get("co", _out_convoys))
			_lost_n = int(d.get("cx", _lost_n))
			_burned_n = int(d.get("cb", _burned_n))
			lost_all = bool(d.get("la", lost_all))
			_ships_state = String(d.get("so", _ships_state))
			closed = bool(d.get("c", false))
			abandoned = bool(d.get("ab", false))
			_last_fate = String(d.get("lf", ""))
			_last_rolling = bool(d.get("lr", false))
			var hot: Array = d.get("hot", [_hot.x, _hot.z])
			_hot = _v3(hot)
			s.points["evac_hot"] = _hot
			s.points["evac_last"] = _v3(d.get("last", [lot.x, lot.z]))
			s.points["evac_breakdown"] = _v3(d.get("bd", [lot.x, lot.z]))
			var df: Array = d.get("df", ["", 0, 0, 0, "main"])
			if df.size() >= 5:
				s.points["evac_convoy"] = _v3([df[1], df[2]])
				var dk := String(df[0])
				if dk != _client_def:
					_client_def = dk
					s.set_detour({} if dk == "" else _def_orders(dk, int(df[3]), String(df[4])))
			_client_clumps(d.get("cl", []))
			if pressure != null:
				pressure.from_state(d.get("pr", []))
			if stops != null:
				stops.from_state(d.get("sp", []))
			if _log and m.mission_t - _client_log_t >= 20.0:
				_client_log_t = m.mission_t
				LogBatch.out("EVAC CLIENT %.0f from the host: clock %.0f, out %d, road %d, waiting %d, in town %d, dead %d, left %d of %d; %d crowds" % [m.mission_t, clock, saved,
					_road_n, waiting, in_town, dead, left, total, clumps.filter(func(c): return String(c["state"]) != "gone").size()])
			var sh: Array = d.get("sh", [])
			_sea_blocked = bool(d.get("sb", false))
			for i in mini(sh.size(), ships.size()):
				var np := Vector3(float(sh[i][0]), 0, float(sh[i][1]))
				if by_sea and String(ships[i].get("net_state", "wait")) in ["wait", "gone", "spare"]:
					ships[i]["pos"] = np  # (it comes into sight where the host has it: no glide in from where it was hidden)
				ships[i]["net"] = np
				ships[i]["net_yaw"] = float(sh[i][2])
				ships[i]["net_state"] = String(sh[i][3])
				if (sh[i] as Array).size() > 5:
					ships[i]["load"] = int(sh[i][4])
					ships[i]["cap"] = int(sh[i][5])
				if (sh[i] as Array).size() > 6:
					ships[i]["sink"] = float(sh[i][6])
				ships[i]["state"] = "net"
			if by_sea and _log and m.mission_t - _client_sea_log_t >= 20.0:
				_client_sea_log_t = m.mission_t
				LogBatch.out("EVAC CLIENT SEA %.0f ships %s; the quay %s; %s" % [m.mission_t, ",".join(ships.map(func(x): return "%d:%s %d" % [int(x["id"]),
					String(x.get("net_state", "?")).substr(0, 2), int(x["load"])])), "BLOCKED" if _sea_blocked else "open", sea_line()])
		"evac_fx":
			match String(d.get("k", "")):
				"say":
					if m.radio.EVENTS.has(String(d.get("id", ""))):
						_queue_front(String(d["id"]), bool(d.get("u", false)))
				"alert":
					alert_text = String(d.get("text", ""))
					alert_t = m.mission_t
				"cam":
					_cam_local(Vector3(float(d["x"]), Terrain.height(float(d["x"]), float(d["z"])), float(d["z"])), String(d.get("label", "")), String(d.get("status", "")),
						float(d.get("secs", 6.0)), null, String(d.get("lost", "")), float(d.get("dist", 55.0)))
				"ships":
					_ships_sail()
				"bridge":
					_bridge()
				"beam":
					# (REFUGEE v3: a Laser-class burning a ship, the host's word)
					if m.lasers != null and pressure != null:
						var ba: Array = d.get("a", [0, 0, 0])
						var bb: Array = d.get("b", [0, 0, 0])
						if bool(d.get("h", false)):
							m.lasers.beam(Vector3(ba[0], ba[1], ba[2]), Vector3(bb[0], bb[1], bb[2]), null, false, HeavyLaser.BEAM_W, HeavyLaser.BEAM_TINT)
						else:
							m.lasers.beam(Vector3(ba[0], ba[1], ba[2]), Vector3(bb[0], bb[1], bb[2]), null, false)


## A client's crowds by the host's id (stage 3 E, 2026-12-09): the report once a second found each by a walk of every
## clump, the gone included (late in THE SEAWALL ~30 live of ~460, each found near the end). The first clump with the id,
## as the walk found; rebuilt when the list has grown other than here. --crowd-list=off: the walk; --crowd-parity: both.
static var _cid_on := not ("--crowd-list=off" in OS.get_cmdline_user_args())
var _cid := {}
var _cid_n := -1
var _cid_pn := PackedInt64Array([0, 0])  # (--crowd-parity) looked up, different


func _cid_index() -> void:
	_cid.clear()
	for x in clumps:
		var k := int(x["id"])
		if not _cid.has(k):
			_cid[k] = x
	_cid_n = clumps.size()


## A client's crowds follow the host's report: new ones appear, the gone go, each eases to where it's said to be.
func _client_clumps(cl: Array) -> void:
	var seen := {}
	if _cid_n != clumps.size() or not _cid_on:
		_cid_index()
	for e in cl:
		var id := int(e[0])
		seen[id] = true
		var c = _cid.get(id) if _cid_on else null
		if _crowd_par or not _cid_on:
			var cw = null
			for x in clumps:
				if int(x["id"]) == id:
					cw = x
					break
			if _crowd_par and _cid_on:
				_cid_pn[0] += 1
				if cw != c:
					_cid_pn[1] += 1
					if _cid_pn[1] <= 12:
						LogBatch.out("CROWD PARITY DIFF tick %d: the host's crowd %d: the index and the walk differ" % [Engine.get_physics_frames(), id])
			c = cw
		var at := Vector3(float(e[1]), 0, float(e[2]))
		if c == null:
			c = _new_clump(at, int(e[3]), String(e[4]), [], 0.0)
			c["id"] = id
			if _cid_on:
				_cid[id] = c
				_cid_n = clumps.size()
		var people := int(e[3])
		var est := String(e[4])
		if est == "stop":
			# (a bus stop's queue: its figures follow the count in _client_tick (EvacStops.figs_tick: boarding thins it without corpses);
			# a fall in it with BETA at the stop is people killed: a figure or more drops where it stood)
			if people < int(c["people"]) and bool(c.get("panic", false)):
				EvacStops.hit_figs(crowd, c, int(c["people"]) - people, false)
				if pressure != null:
					pressure.scream_at(at, int(c["people"]) - people)
		elif est == "left" and String(c["state"]) != "left":
			pass  # (left behind at the close: the host zeroes their count, they stand where they are: not a massacre on the clients)
		elif people < int(c["people"]):
			crowd.clump_figs(int(c["h"]), _figs(people), true)
			if pressure != null and String(e[4]) != "gone":
				pressure.scream_at(at, int(c["people"]) - people)  # (a client hears its own: the crowds it sees die)
		elif people > int(c["people"]):
			crowd.clump_figs(int(c["h"]), _figs(people), false)
		c["people"] = people
		c["state"] = String(e[4])
		c["tgt"] = at
		c["yaw"] = float(e[5])
	for c in clumps:
		if not seen.has(int(c["id"])) and String(c["state"]) != "gone":
			crowd.clump_free(int(c["h"]), false)
			c["state"] = "gone"


func _client_tick(dt: float) -> void:
	_ix_seen = 0  # (a client: no list; it starts over if this machine ever runs the crowds)
	if not _cs_ok.is_empty():
		_cs_ok.fill(0)
	for c in clumps:
		if String(c["state"]) == "gone":
			continue
		var pos: Vector3 = c["pos"]
		var tgt: Vector3 = c["tgt"]
		pos = pos.lerp(Vector3(tgt.x, pos.y, tgt.z), minf(dt * 1.5, 1.0))
		c["pos"] = pos
		var st := String(c["state"])
		var gait := 0.0 if st in ["muster", "trapped", "left", "stop"] else (2.0 if st == "flee" else 1.0)
		if st == "stop":
			gait = 1.6 if bool(c.get("panic", false)) else 0.0
			EvacStops.figs_tick(crowd, c, int(c["people"]), dt)
		crowd.clump_set(int(c["h"]), pos, float(c["yaw"]), gait, 0.85 if gait == 0.0 else 1.2)
	for sh in ships:
		if String(sh["state"]) == "net":
			sh["pos"] = (sh["pos"] as Vector3).lerp(sh["net"], minf(dt * 1.2, 1.0))
			sh["yaw"] = lerp_angle(float(sh["yaw"]), float(sh["net_yaw"]), minf(dt, 1.0))
