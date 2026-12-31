class_name OpFlights
extends Node
## A GAME OPERATION's TSF FLIGHTS (list item 8, the Developer 2026-12-21: the old builder's placed TSF groups in the MISSION
## BUILDER): EDIT MAP > ADD > TSF FLIGHT puts down a friendly AI flight of 2 to 4 machines (scripts/custom_missions/placements.gd,
## the mission's "op_flights"). No new AI: each machine is the game's own AI wingman (Wingman: its fight, its skill by class,
## its wing loadout, Livery.with_wing_loadout, in the AI's own TSF, MechModel.AI_STYLE unless data/tsf_models.json names
## another) flying on the flight's own lead point (Story.Lead through a FlightNav, as THE RELIEF FLIGHT's and THE OTHER
## FLIGHT's do: Story.leader_for). The lead point does what its ORDERS say; the machines do the rest as any flight's:
##   "hold":   down at its point from the start, fighting what comes (the lead out of NOE: Wingman's fight on its flanks).
##   "patrol": from the start of the fight it flies its "route" round and round on the deck; BETA in reach (ENGAGE_R) and it
##             sets down where it is and fights; clear of them for CLEAR_S s and it flies on. One point: it flies there and holds.
##   "escort": it keeps station off the player's flight (the flight's lead: Story.flight_lead), flying with it while it moves
##             and setting down beside it while it stops (a fight, a hold).
##   "attack": it flies at its "target", a herd of the player's (its mass, wherever it's got to), sets down when it's in reach
##             and fights it; the herd gone, it holds where it is.
## Every machine makes the flight at the load, the same from the mission's list: the host flies Wingman nodes, the guests put
## RemotePilot puppets on them (main_net sends every AI Wingman's state). OtherWing.owns() covers these slots (not the player's
## flight: supply, the roster, the debrief's losses, the acting SL). Silent on the radio (their own barks as any AI's).
## THE CAP: Place.MAX_FLIGHTS (2) flights of 4 at most, slots SLOT0..SLOT0+7 (47-54): an allied AI TSF costs ~0.75 ms a frame in
## a fight (perf notes), so 8 is ~6 ms, what THE OTHER FLIGHT and THE RELIEF FLIGHT cost the game's own sorties together.
## A takeover (scripts/op_takeover.gd) takes a machine out of its flight: taken(slot).
## TEST: OPFLIGHT log lines (the flights, each change of what a flight's doing, each loss); --opflog: every 10 s each flight's
## lead, what it's doing and its machines alive.

const TsfFit := preload("res://scripts/custom_missions/tsf_fit.gd")
const SLOT0 := 47
const PER := 4
const MAX := 2
const COL := Color(0.62, 0.6, 0.78)  # (the radar's other wings' violet: OtherWing.owns)
const RADIO_COL := Color(0.78, 0.7, 1.0)
const SPEED := 110.0  # m/s on the deck (~400 km/h)
const AGL := 28.0
const ENGAGE_R := 650.0  # m: BETA this near the lead (FlightNav.HOT_ARM_R): a patrol sets down to fight
const CLEAR_R := 900.0
const CLEAR_S := 10.0
const ESCORT_OFF := Vector3(260.0, 0.0, 240.0)  # its station off the flight's lead: right of it, behind it (its own frame)
const ESCORT_FAST := 20.0  # m/s: the flight's lead faster than this, the escort flies with it
const ESCORT_NEAR := 180.0  # m from its station: there
const ESCORT_FAR := 400.0  # m from its station while it's down: it flies again
const ATTACK_IN := 300.0  # m past the herd's edge: in reach, it sets down
const ATTACK_CLOSE := 100.0  # (in again after a lull: this far past its edge; 0.5 of its size in (a test) lost both of a pair to latches)
const TICK := 0.25
const PASS_R := 220.0  # m from a patrol point: past it, on to the next
const SLOTS := [[0.0, 0.0, 0.0], [-80.0, 0.0, 70.0], [80.0, 0.0, 70.0], [0.0, 0.0, 140.0]]  # (THE RELIEF FLIGHT's formation)
const FLANKS := [[0.0, 0.0, -40.0], [-70.0, 0.0, 0.0], [70.0, 0.0, 0.0], [0.0, 0.0, 60.0]]
const CLASSES := ["VETERAN", "PILOT", "PILOT", "ROOKIE"]
const CALLSIGNS := ["TSURUGI", "HOMURA", "OBORO", "SHIGURE", "MOZU", "FUKURO"]

static var live: OpFlights = null

var s  # Story
var m
var host := true
## [{id, cs, slot0, n, orders, home: Vector3, yaw, route: [Vector3], target: group, lead: Story.Lead, nav: FlightNav,
##   pilots: [Wingman / RemotePilot], members, state: "down" / "fly" / "fight" / "lost", leg, clear_t, think}]
var flights: Array = []
var taken := {}  # slot -> the human slot that took it over (op_takeover.gd): out of its flight
var _fight := false
var _log_t := 0.0
var _plog := "--opflog" in OS.get_cmdline_user_args()


## The names a placed flight can be given (the builder's CALLSIGN: the Developer 2026-12-27, a player's ask): these and every flight
## name of the game's radio, a mod's too.
static func names() -> Array:
	var out: Array = CALLSIGNS.duplicate()
	for c in (Radio.callsigns().get("flights", {}) as Dictionary).get("choices", []):
		if not String(c) in out:
			out.append(String(c))
	return out


static func wanted(mission: Dictionary) -> bool:
	return mission.get("op_flights") is Array and not (mission["op_flights"] as Array).is_empty()


static func owns(slot) -> bool:
	var sl := int(slot)
	return sl >= SLOT0 and sl < SLOT0 + PER * MAX


## The lead point a machine of these flies on (Story.leader_for), null: not one of theirs.
func lead_of(slot: int):
	for f in flights:
		if slot >= int(f["slot0"]) and slot < int(f["slot0"]) + int(f["n"]):
			return f["lead"]
	return null


## A flight's label for a slot ("TSURUGI-2"), "" none.
func label_of(slot: int) -> String:
	for f in flights:
		if slot >= int(f["slot0"]) and slot < int(f["slot0"]) + int(f["n"]):
			return "%s-%d" % [f["cs"], slot - int(f["slot0"]) + 1]
	return ""


func setup(story, mission: Dictionary) -> void:
	s = story
	m = story.m
	host = Net.is_host()
	live = self
	name = "OpFlights"
	var used := {Radio.flight_for(m.mission_data, String(m.mission_data.get("id", ""))): true}
	if s.ss != null and s.ss.other != null:
		used[String(s.ss.other.cs)] = true
	var chosen := {}
	var also: Array = []
	var k := 0
	for e in mission["op_flights"]:  # (a name somebody chose is never given to another flight by itself)
		if e is Dictionary and String(e.get("callsign", "")) != "":
			chosen[String(e["callsign"])] = true
	for e in mission["op_flights"]:
		if k >= MAX or not (e is Dictionary and e.get("at") is Array):
			continue
		var cs := "TSURUGI"
		for c in CALLSIGNS:
			if not used.has(c) and not chosen.has(c):
				cs = c
				break
		var own := String(e.get("callsign", ""))
		if own != "" and not used.has(own):  # (your own flight's name, or the one before's: it takes a free one)
			cs = own
		used[cs] = true
		var at: Array = e["at"]
		var home := Vector3(float(at[0]), 0.0, float(at[1]))
		home.y = Terrain.height(home.x, home.z)
		var route: Array[Vector3] = []
		for q in e.get("route", []):
			if q is Array and q.size() == 2:
				route.append(Vector3(float(q[0]), 0.0, float(q[1])))
		var lead = Story.Lead.new()
		var nav: FlightNav = lead.navi("OPFLIGHT", "%s's lead" % cs)
		nav.alt = AGL
		nav.log = false
		var f := {"id": String(e.get("id", "flight")), "cs": cs, "slot0": SLOT0 + k * PER, "n": clampi(int(e.get("count", 4)), 2, PER),
			"orders": String(e.get("orders", "hold")), "home": home, "yaw": -deg_to_rad(float(e.get("face", 0.0))), "route": route,
			"target": String(e.get("target", "")), "lead": lead, "nav": nav, "pilots": [], "members": [], "state": "down", "leg": 0,
			"clear_t": 0.0, "think": 0.0, "fit": e, "speed": float(e.get("speed", SPEED))}  # ("speed": a mission maker's, on a patrol or to an attack)
		f["members"] = _members(k, also)
		also.append_array(f["members"])
		_spawn(f)
		flights.append(f)
		k += 1
	LogBatch.out("OPFLIGHT %d flight%s: %s" % [flights.size(), "" if flights.size() == 1 else "s", ", ".join(PackedStringArray(flights.map(func(f):
		return "%s FLIGHT (%s, %d TSFs, slots %d-%d) %s at (%.0f, %.0f)%s" % [f["cs"], f["id"], f["n"], f["slot0"], int(f["slot0"]) + int(f["n"]) - 1, f["orders"],
			(f["home"] as Vector3).x, (f["home"] as Vector3).z, (" on %s" % f["target"]) if f["target"] != "" else ((" (%d points)" % (f["route"] as Array).size()) if not (f["route"] as Array).is_empty() else "")])))])


## Its pilots: PilotGen's, seeded (every machine the same), clear of the flying pilots', the other flight's and the flights' before.
func _members(k: int, also: Array) -> Array:
	if s.ss != null:
		return ReliefFlight._make_members(m, s.ss, 61 + k * 13, also)
	var out := []
	var seed := int((m.mission_data.get("sortie_roll", {}) as Dictionary).get("seed", 1)) * 53 + 61 + k * 13
	for i in PER:
		out.append(PilotGen.generate(seed, 200 + i, {}))
	return out


## Its machines at the load, standing on their flanks round its point (the lead point down there: they fight what comes).
func _spawn(f: Dictionary) -> void:
	var lead = f["lead"]
	var home: Vector3 = f["home"]
	var yaw: float = f["yaw"]
	lead.pos = home
	lead.yaw = yaw
	lead.noe = false
	lead.agl = 0.0
	lead.vel = Vector3.ZERO
	var b := Basis(Vector3.UP, yaw)
	var liv := Livery.normalize({})
	for i in int(f["n"]):
		var slot := int(f["slot0"]) + i
		var fl: Array = FLANKS[i]
		var at := home + b * Vector3(float(fl[0]), 0.0, float(fl[2]) - 60.0)
		at.y = Terrain.height(at.x, at.z)
		var label := "%s-%d" % [f["cs"], i + 1]
		var mb: Dictionary = f["members"][i]
		m.hud.names[slot] = [label, String(mb["callsign"])]
		Radio.CAST[str(slot)] = {"name": "%s  %s" % [label, String(mb["callsign"])], "col": RADIO_COL, "look": mb["look"], "gen": true, "voice": String(mb["voice"])}
		PilotVoice.preload_bank(String(mb["voice"]))
		var l2 := TsfFit.fitted(Livery.with_wing_loadout(liv.duplicate(true), i + 1), f["fit"])  # (its position's fit: THE WING'S OWN LOADOUTS)
		if host:
			var wm := Wingman.new()
			wm.slot = slot
			wm.flight = "op"  # (THE TSF CHOICE: MechModel.style_for)
			wm.died.connect(_on_died)
			var so: Array = SLOTS[i]
			wm.setup(str(slot), Vector3(float(so[0]), float(so[1]), float(so[2])), at, COL, l2)
			wm.yaw = yaw
			wm.label = label
			wm.flank = Vector3(float(fl[0]), float(fl[1]), float(fl[2]))
			var cl := String((f["fit"] as Dictionary).get("class", CLASSES[i]))
			TsfFit.toughen(wm, f["fit"])
			if cl in PilotRanks.ids():
				wm.set_skill(PilotRanks.skill(cl))
				wm.pilot_class = cl
			if String(f["orders"]) == "attack" and s.groups.has(String(f["target"])):
				wm.hunt_nest = int(s.groups[String(f["target"])])  # (that herd's BETA first: Wingman._pick_target, as THE OTHER FLIGHT's lead hunts its Laser-class)
			m.world_root.add_child(wm)
			Game.wing.append(wm)
			f["pilots"].append(wm)
		else:
			var rp := RemotePilot.new()
			rp.flight = "op"
			rp.setup(slot, COL, l2)
			rp.callsign = str(slot)
			rp.pos = at
			rp.position = at
			m.world_root.add_child(rp)
			Game.wing.append(rp)
			m.remotes[slot] = rp
			f["pilots"].append(rp)


func _exit_tree() -> void:
	if live == self:
		live = null
	for f in flights:
		for i in int(f["n"]):
			Radio.CAST.erase(str(int(f["slot0"]) + i))


func _on_died(slot: int, why: String) -> void:
	for f in flights:
		if slot >= int(f["slot0"]) and slot < int(f["slot0"]) + int(f["n"]):
			LogBatch.out("OPFLIGHT %.1f %s-%d lost: %s (%d of %d left)" % [m.mission_t, f["cs"], slot - int(f["slot0"]) + 1, why, _alive_n(f), int(f["n"])])


func _alive_n(f: Dictionary) -> int:
	var n := 0
	for w in f["pilots"]:
		if is_instance_valid(w) and bool(w.alive) and not taken.has(int(w.slot)):
			n += 1
	return n


# --- the lead points (the host) ---

func _process(dt: float) -> void:
	if s == null or not host or dt <= 0.0:
		return
	if not _fight:
		_fight = not String(s.beat.get("id", "start_")).begins_with("start_")
	for f in flights:
		_tick(f, dt)
	if _plog:
		_log_t += dt
		if _log_t >= 10.0:
			_log_t = 0.0
			for f in flights:
				var ld = f["lead"]
				var shots := 0
				for w in f["pilots"]:
					if is_instance_valid(w) and w is Wingman:
						shots += int(w.shots)
				LogBatch.out("OPFLIGHT %.1f %s lead at (%.0f, %.0f) %s, %s, %d of %d up, BETA in reach: %s, %d rounds fired" % [m.mission_t, f["cs"], ld.pos.x, ld.pos.z,
					f["state"], "NOE" if ld.noe else "down", _alive_n(f), int(f["n"]), "hunting" if _hunting(ld.pos, ENGAGE_R) else ("a mass" if _contact(ld.pos, ENGAGE_R) else "none"), shots])
				if String(f["target"]) != "" and s.groups.has(String(f["target"])):
					var tb: Array = s.swarm.nest_blobs(int(s.groups[String(f["target"])]))
					if not tb.is_empty():
						LogBatch.out("OPFLIGHT %.1f %s's target %s: %d alive, its mass %.0f m off" % [m.mission_t, f["cs"], f["target"], Scan.alive_n(s.swarm, tb[0]), FlightNav.flat(tb[0]["pos"], ld.pos)])


func _tick(f: Dictionary, dt: float) -> void:
	if f["state"] == "lost":
		return
	f["think"] = float(f["think"]) - dt
	var think: bool = float(f["think"]) <= 0.0
	if think:
		f["think"] = TICK
		if _alive_n(f) == 0:
			_to(f, "lost", "every machine down")
			_down(f, f["lead"].pos)
			return
	if not _fight:
		return  # (down at its point till the fight's started)
	match String(f["orders"]):
		"patrol":
			_patrol(f, dt, think)
		"escort":
			_escort(f, dt, think)
		"attack":
			_attack(f, dt, think)


func _patrol(f: Dictionary, dt: float, think: bool) -> void:
	var ld = f["lead"]
	var route: Array = f["route"]
	if route.is_empty():
		return
	if f["state"] == "fight":
		if think:
			if _hunting(ld.pos, CLEAR_R):
				f["clear_t"] = 0.0
			else:
				f["clear_t"] = float(f["clear_t"]) + TICK
				if float(f["clear_t"]) >= CLEAR_S:
					_to(f, "fly", "clear: on with its patrol, point %d of %d" % [int(f["leg"]) + 1, route.size()])
		return
	if f["state"] == "down" and route.size() == 1 and int(f["leg"]) > 0:
		return  # (one point: there, it holds)
	if think and f["state"] == "fly" and _hunting(ld.pos, ENGAGE_R):
		_to(f, "fight", "BETA in reach: down to fight")
		_down(f, ld.pos)
		return
	if f["state"] != "fly":
		_to(f, "fly", "off on its patrol")
	var nav: FlightNav = f["nav"]
	if route.size() == 1:
		var d1: float = nav.fly(route[0], float(f["speed"]), dt, true, AGL, 1.5, 5.0, true, "dir", "patrol")
		if d1 < 150.0:
			f["leg"] = 1
			_to(f, "down", "at its point: it holds there")
			_down(f, ld.pos)
		return
	# (point by point, flown through at speed: on to the next within PASS_R, or once it's inside her turning circle, FlightNav.passed)
	var to: Vector3 = route[int(f["leg"]) % route.size()]
	var d: float = nav.fly(to, float(f["speed"]), dt, true, AGL, 1.5, 5.0, false, "dir", "patrol")
	if d < PASS_R or nav.passed:
		f["leg"] = (int(f["leg"]) + 1) % route.size()
		LogBatch.out("OPFLIGHT %.1f %s FLIGHT at point %d (%.0f m off): on to point %d of %d" % [m.mission_t, f["cs"], (int(f["leg"]) + route.size() - 1) % route.size() + 1, d,
			int(f["leg"]) + 1, route.size()])


func _escort(f: Dictionary, dt: float, think: bool) -> void:
	var ld = f["lead"]
	var fl = s.flight_lead()
	if fl == null:
		return
	var st: Vector3 = fl.pos + Basis(Vector3.UP, float(fl.yaw)) * ESCORT_OFF
	st.y = 0.0
	var fast: bool = Vector2(fl.vel.x, fl.vel.z).length() > ESCORT_FAST
	var d := FlightNav.flat(ld.pos, st)
	if f["state"] == "fly":
		(f["nav"] as FlightNav).fly(st, maxf(SPEED, Vector2(fl.vel.x, fl.vel.z).length() * 1.15), dt, true, AGL, 1.5, 5.0, not fast, "dir", "escort")
		if think and not fast and d < ESCORT_NEAR:
			_to(f, "down", "beside the flight: down with it")
			_down(f, ld.pos)
	elif think and (fast or d > ESCORT_FAR):
		_to(f, "fly", "with the flight (%.0f m off its station, the flight at %.0f km/h)" % [d, Vector2(fl.vel.x, fl.vel.z).length() * 3.6])


func _attack(f: Dictionary, dt: float, think: bool) -> void:
	var ld = f["lead"]
	var hm := _mass(String(f["target"]))
	if hm.is_empty():
		if f["state"] != "down":
			_to(f, "down", "%s gone: it holds where it is" % f["target"])
			_down(f, ld.pos)
		f["orders"] = "hold"
		return
	var mass: Vector3 = hm[0]
	# (the first time in: off its edge, down where its BETA come at them; after a lull, at its edge: never in among it, where two TSFs are pulled down)
	var reach: float = float(hm[1]) + (ATTACK_IN if not f.get("closer", false) else ATTACK_CLOSE)
	if f["state"] == "fly":
		var d: float = (f["nav"] as FlightNav).fly(mass, float(f["speed"]), dt, true, AGL, 1.5, 5.0, false, "dir", "attack")
		if think and d < reach:
			_to(f, "fight", "in reach of %s (%.0f m off its mass): down to fight it" % [f["target"], d])
			_down(f, ld.pos)
			f["closer"] = true  # (the next time in, closer still: it presses the herd till it's gone)
		return
	if f["state"] == "down":
		_to(f, "fly", "off to attack %s at (%.0f, %.0f), %.0f m" % [f["target"], mass.x, mass.z, FlightNav.flat(ld.pos, mass)])
		return
	if think:
		# (down and fighting: in closer once nothing's come at them for a while and the mass is still off: it presses the herd)
		if _hunting(ld.pos, ENGAGE_R):
			f["clear_t"] = 0.0
		else:
			f["clear_t"] = float(f["clear_t"]) + TICK
			if float(f["clear_t"]) >= CLEAR_S and FlightNav.flat(ld.pos, mass) > reach + 100.0:
				_to(f, "fly", "nothing on them and %s %.0f m off: in closer" % [f["target"], FlightNav.flat(ld.pos, mass)])


## A herd's mass (its story group's first formation, any of it alive): [where, its half-extent m]; [] gone.
func _mass(group: String) -> Array:
	if not s.groups.has(group) or s.swarm == null:
		return []
	var bl: Array = s.swarm.nest_blobs(int(s.groups[group]))
	if bl.is_empty() or Scan.alive_n(s.swarm, bl[0]) <= 0:
		return []
	var p: Vector3 = bl[0]["pos"]
	return [Vector3(p.x, 0.0, p.z), maxf(float(bl[0].get("rx", 100.0)), float(bl[0].get("rz", 100.0)))]


## BETA in reach of p: a herd's mass within r of its edge, or awake ones about (FlightNav's own tests). The log's.
func _contact(p: Vector3, r: float) -> bool:
	return FlightNav.beta_near(p, Vector3.ZERO, r) or bool(FlightNav.herd_at(p, r)[0])


## BETA out of their mass and hunting within r of p (a mass that stays put isn't a fight: the flight flies on past it).
func _hunting(p: Vector3, r: float) -> bool:
	return s.swarm != null and Scan.any(s.swarm, p, r)


## The lead point down where it is (THE RELIEF FLIGHT's _land): its machines drop to their feet on its flanks and fight.
func _down(f: Dictionary, at: Vector3) -> void:
	var ld = f["lead"]
	ld.noe = false
	ld.agl = 0.0
	ld.vel = Vector3.ZERO
	ld.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	f["clear_t"] = 0.0


func _to(f: Dictionary, st: String, why: String) -> void:
	if f["state"] == st:
		return
	f["state"] = st
	f["clear_t"] = 0.0
	if st == "fly":
		(f["nav"] as FlightNav).alt = maxf((f["nav"] as FlightNav).alt, 4.0)
	LogBatch.out("OPFLIGHT %.1f %s FLIGHT %s: %s (%d up)" % [m.mission_t, f["cs"], st.to_upper(), why, _alive_n(f)])
