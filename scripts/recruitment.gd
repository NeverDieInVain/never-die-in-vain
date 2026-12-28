class_name Recruitment
extends RefCounted
## RECRUITMENT (the Developer 2026-10-22, docs/two_flight_wing.md): the base's AI pilots are a wing of two
## flights, at most max_ai() of them (7: Zero wing counted only once recruited) besides the player. Command keeps the floor
## (data/pilot_roster.json "size": PilotGen.ensure) and assigns a transfer-in lead when nobody living is
## credible (THE FLIGHT LEAD); every other vacancy is filled by the player from a short list of CANDIDATES
## on the MISSION BOARD's RECRUITMENT tab (scripts/board_wing_tabs.gd).
##
##   Recruitment.vacancies()        7 - the living AI pilots (0: nobody can be recruited)
##   Recruitment.candidates()       the list ({} pilots, generated, with a "record" line), the roster's
##   Recruitment.refresh()          (host) a fresh list after every base sortie (SortiesFlown.seq), only
##                                  while there's a vacancy; the unpicked are posted elsewhere
##   Recruitment.recruit(id)        (host) a candidate onto the roster: a newcomer (welcomed at the next
##                                  sortie briefing), in the flight that's short (FlightTwo.organise)
##   Recruitment.take_for_command() (host) PilotGen.ensure's floor takes the first candidate first
##   Recruitment.zero_at_base()     THE CAPTAIN'S WINGMATES (the Developer 2026-12-21): Kagari, Tsukikage and Hayabusa,
##                                  alive and not recruited; recruit(their id) takes a vacancy like any candidate
##                                  (PilotGen.zero_flies), release(id) (host) sends one back to the base
##
## The list lives in the roster (Pilots.server["pilot_roster"]["cands"], "cands_at": the base sortie it was
## made after), written by the host only and synced with the server record: every machine sees the same
## people. Seeded (the roster seed, each candidate a recruit number): the same save offers the same pilots.
## Co-op: a guest who leads the primed sortie may ask the host ("recruit" lounge message: host_request).
## Data: data/two_flight_wing.json "wing" / "recruitment".

const PATH := "res://data/two_flight_wing.json"
static var _cfg := {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d = Mods.read_json(PATH) if FileAccess.file_exists(PATH) else null
		_cfg = d if d is Dictionary else {}
	return _cfg


## The wing's full strength: living AI pilots of the two flights (Zero wing counted only once recruited:
## FlightTwo.in_wing), the player not.
static func max_ai() -> int:
	return int(cfg().get("wing", {}).get("max_ai", 7))


static func strength() -> int:
	return FlightTwo.wing().size()


static func vacancies() -> int:
	return maxi(0, max_ai() - strength())


## The most living GENERATED pilots the roster may keep (PilotGen._trim): the strength less Zero wing in the flights,
## never under the command floor.
static func max_generated() -> int:
	var zl := FlightTwo.wing().filter(func(m): return m.has("zero")).size()
	return maxi(PilotGen.target_size(), max_ai() - zl)


static func candidates() -> Array:
	var c = PilotGen.roster().get("cands", [])
	return c if c is Array else []


## Host: the list made fresh when it's stale (a base sortie since it was made) and there's a vacancy. Returns
## whether it changed (the caller saves / syncs).
static func refresh(force := false) -> bool:
	if Net.role == "client":
		return false
	var r := PilotGen.roster()
	if r.is_empty():
		return false
	var seq := SortiesFlown.seq()
	var have := candidates()
	if not force and int(r.get("cands_at", -1)) == seq and (not have.is_empty() or vacancies() == 0):
		return false
	if not force and vacancies() == 0:
		if have.is_empty():
			return false
		r["cands"] = []  # (no vacancy: nobody waiting on the list; a fresh one when there's room again)
		r["cands_at"] = seq
		return true
	var n := int(cfg().get("recruitment", {}).get("candidates", 3))
	var out := []
	r["cands"] = []  # (the old list's names freed before the new one is drawn)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["cands", int(r.get("seed", 0)), seq, int(r.get("next", 0))]) & 0x7fffffffffffffff
	var vet := rng.randi_range(0, n - 1) if rng.randf() < float(cfg().get("recruitment", {}).get("veteran_chance", 0.2)) else -1
	for i in n:
		var p := _make(r, i == vet)
		out.append(p)
		r["cands"] = out
	r["cands_at"] = seq
	LogBatch.out("RECRUIT candidates after base sortie %d: %s" % [seq, ", ".join(out.map(func(p): return "%s %s %s" % [p["callsign"], p["rank"], PilotRanks.of(p)]))])
	return true


## One candidate: recruit number r["next"] (seeded), their class from the player's (the usual recruits'
## odds), an age, a service record line; a transfer with a record if `veteran`.
static func _make(r: Dictionary, veteran: bool) -> Dictionary:
	var seed := int(r["seed"])
	var k := int(r["next"])
	var p := PilotGen.generate(seed, k, PilotGen._taken())
	r["next"] = k + 1
	p["class"] = PilotRanks.recruit_class(seed, k, PilotRanks.player_class())
	p["class_done"] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed * 69069 + k * 1103515245 + 7) & 0x7fffffffffffffff
	if veteran:
		p["rank"] = "1ST LT."
		p["class"] = "VETERAN" if PilotRanks.index(PilotRanks.of(p)) < PilotRanks.index("VETERAN") else PilotRanks.of(p)
		p["sorties"] = rng.randi_range(6, 14)
		p["kills"] = int(p["sorties"]) * rng.randi_range(15, 30)
		var units: Array = PilotGen.rules().get("lead_transfer", {}).get("units", [{"en": "Western Army TSF battalion", "ja": ""}])
		var u: Dictionary = units[rng.randi() % units.size()]
		var lines: Array = cfg().get("recruitment", {}).get("records", {}).get("transfer", ["Transferred in from the {unit}."])
		p["transfer"] = {"from": String(u.get("en", "")), "from_ja": String(u.get("ja", "")), "lead": false,
			"line": String(lines[rng.randi() % lines.size()]).format({"unit": String(u.get("en", ""))}), "date": Time.get_date_string_from_system()}
		p["record"] = String(p["transfer"]["line"])
	PilotGen.ensure_age(p)
	if not p.has("record"):
		p["record"] = service_line(p, rng)
	return p


## A candidate's one-line service record (1998), by where they're from and their class.
static func service_line(p: Dictionary, rng: RandomNumberGenerator) -> String:
	var rc: Dictionary = cfg().get("recruitment", {})
	var o := String(p.get("origin", "jp"))
	var grp := "jp" if o == "jp" else ("kr" if o == "kr" else "abroad")
	var by: Dictionary = (rc.get("records", {}) as Dictionary).get(grp, {})
	var cls := PilotRanks.of(p)
	var lines: Array = by.get(cls, by.get("PILOT" if PilotRanks.index(cls) >= PilotRanks.index("PILOT") else "ROOKIE", []))
	if lines.is_empty():
		return ""
	var schools: Array = rc.get("schools", ["training school"])
	return String(lines[rng.randi() % lines.size()]).format({"school": String(schools[rng.randi() % schools.size()]),
		"origin": String((rc.get("origins", {}) as Dictionary).get(o, "abroad"))})


## Host: put candidate `id` on the roster. "" = done, else why not.
static func recruit(id: String) -> String:
	if Net.role == "client":
		return "THE HOST RECRUITS"
	if vacancies() <= 0:
		return "NO VACANCY"
	var z := PilotGen.by_id(id)  # (THE CAPTAIN'S WINGMATES: a living Zero wing pilot's id, "zero:kagari")
	if z.has("zero"):
		return _recruit_zero(z)
	var r := PilotGen.roster()
	var p := {}
	for c in candidates():
		if String(c.get("id", "")) == id:
			p = c
	if p.is_empty():
		return "NOT ON THE LIST"
	(r["cands"] as Array).erase(p)
	p["new"] = true  # (seated in the briefing room, welcomed at the next sortie briefing: docs/pilot_gen.md)
	p["recruited"] = Time.get_date_string_from_system()
	p.erase("flight")
	(r["members"] as Array).append(p)
	FlightTwo.organise()
	Pilots.save_server()
	LogBatch.out("RECRUIT %s -> flight %d (%d of %d, %d vacancies left)" % [PilotGen.describe(p), int(p.get("flight", 0)), strength(), max_ai(), vacancies()])
	return ""


## THE CAPTAIN'S WINGMATES (the Developer 2026-12-21: "kagari, tsuki hayabusa all quite popular and people want them in their
## general multiplayer sorties ... can you add them so they can be recruited"): the living Zero wing pilots not recruited, in
## roster order. The RECRUITMENT tab lists them in their own group ([] with PilotGen.ZERO_RECRUIT off). The dead never come
## back (PilotGen.kia takes them off the roster).
static func zero_at_base() -> Array:
	if not PilotGen.ZERO_RECRUIT:
		return []
	return PilotGen.living().filter(func(m): return m.has("zero") and not PilotGen.zero_flies(m))


## Host: a Zero wing pilot into the sorties ("flies" on her roster member; nothing else of hers changes, and she isn't a
## newcomer: she's the captain's own). FlightTwo.organise gives her a flight: Tsukikage / Hayabusa flight 1 (their slots 02 /
## 03), Kagari flight 1 when she's the base's senior lead (01), else flight 2, where she can lead.
static func _recruit_zero(m: Dictionary) -> String:
	if not PilotGen.ZERO_RECRUIT:
		return "NOT ON THE LIST"
	if PilotGen.zero_flies(m):
		return "ALREADY IN THE WING"
	m["flies"] = true
	m.erase("flight")
	FlightTwo.organise()
	Pilots.save_server()
	LogBatch.out("RECRUIT %s (the captain's own, flies %02d only) -> flight %d (%d of %d, %d vacancies left)" % [String(m["callsign"]),
		int(PilotGen.ZERO[String(m["zero"])]["slot"]), int(m.get("flight", 0)), strength(), max_ai(), vacancies()])
	return ""


## Host: BACK TO THE BASE: a recruited Zero wing pilot leaves the flights and waits at the base again (her vacancy opens; her
## record and flight history stay hers). Not while she's out (airborne with flight 2, or on someone's sortie). "" or why not.
static func release(id: String) -> String:
	if Net.role == "client":
		return "THE HOST DECIDES"
	var m := PilotGen.by_id(id)
	if not PilotGen.zero_flies(m):
		return "NOT IN THE WING"
	var out := PilotGen.out_ids()
	if out.has(id):
		return "OUT WITH " + String(out[id])
	m.erase("flies")
	m.erase("flight")
	FlightTwo.organise()
	Pilots.save_server()
	LogBatch.out("RECRUIT %s back to the base (%d of %d, %d vacancies)" % [String(m["callsign"]), strength(), max_ai(), vacancies()])
	return ""


## Host: PilotGen.ensure's floor (command's own assignment) takes the first candidate, if there is one ({} = none).
static func take_for_command() -> Dictionary:
	var c := candidates()
	if c.is_empty():
		return {}
	var p: Dictionary = c[0]
	c.remove_at(0)
	return p


## Host: a guest's "recruit" (the leader of the primed sortie only). Returns "" or why not.
static func host_request(slot: int, data: Dictionary, leader: int) -> String:
	if Net.role == "client":
		return "not the host"
	if slot != leader or leader <= 0:
		return "THE HOST RECRUITS (or the sortie's leader)"
	return recruit(String(data.get("id", "")).substr(0, 32))


## The recruits command assigned that haven't been welcomed yet (the tab's ASSIGNED BY COMMAND rows).
static func assigned() -> Array:
	return PilotGen.generated().filter(func(m): return String(m.get("assigned", "")) != "" and bool(m.get("new", false)))
