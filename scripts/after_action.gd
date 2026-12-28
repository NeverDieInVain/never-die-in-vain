class_name AfterAction
extends Node
## AFTER-ACTION (the Developer, 2026-10-10: "If you die in a sortie, the game can simulate or roll
## for an outcome, with KIA of other teammates, or withdrawal"). When the LAST human pilot of a
## SORTIE dies (solo: you; co-op: the last of you: while another human flies, the sortie goes on
## for real), the rest of it is resolved honestly from the state at that moment instead of the AI
## wing simply surviving:
##
##   snapshot(main)   the real state: the stage (how deep), each living AI wingman's machine (hull,
##                    jump units, downed / pinned, Tank-class on the hull, out of it), propellant
##                    against the run to the line, rounds, the BETA round them, the objective's
##                    Laser-class left, the threat tier, the pilot's experience
##   resolve(snap, seed)   pure and deterministic (data/after_action.json): the flight's call (break
##                    off, or press on: rare) and per wingman KIA (a cause) or extracted, and whether
##                    the objective still fell (rarer). Seeded from the sortie seed and the moment.
##                    THE FAIRER ROLL ("fair", the Developer 2026-12-16): softer odds, the pilot's CLASS counts, and
##                    each wingman's last stand earns kills (and the rounds for them) on the debrief and the record
##   the sequence     after SIGNAL LOST, CP and the wing on the radio over the black, a DATALINK
##                    board of the flight (hud.aa): CP asks for a report, the flight's call, each
##                    loss (their own scream, or CP calling a slot that never answers; CP's "signal
##                    lost"), the objective's word, the survivors across the line (or nobody)
##   then the debrief each wingman's fate (KIA + cause / EXTRACTED), the grade from the resolved
##                    outcome (MissionStatus). The KIA are real: PilotGen (Hall of Heroes, the roster
##                    and its recruits, Zero wing's record) as any death.
##
## Never a story mission with its own ending (FIREFLIES, the Minamida Line...): only sorties (a
## modular sortie, an operation, the demo sortie); never the simulator or a premade pilot's prologue.
## The AI wing is frozen out of the world's fight when it's resolved (the roll is its fate, not
## the next 30 s of simulation on top of it).
##
## Multiplayer: the host (or solo) resolves and sends the result (Net.sortie_ev "after_action");
## every machine plays the sequence from it; the KIA travel as any death (Net.send_died), the
## debrief's rows are the host's.
##
## Tests: --aa-die-at=<stage>[:<s>] (the test pilot dies s seconds into that stage), --aa-seed=<n>
## (force the roll's seed), --aa-sweep=<n> (re-roll the same snapshot n times: the distribution),
## --aa-test (after the debrief: back to base, the records checked against the resolution, quit).

const RULES_PATH := "res://data/after_action.json"
const PARTS := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
const FREEZE := true

static var _rules := {}

var m
var res := {}
var active := false  # the sequence is running (the debrief not yet up)
var finished := false
var _steps: Array = []
var _i := 0
var _t := 0.0  # s since the start
var _step_t := 0.0  # s since the current step became due
var _wait_t := 0.0
var _applied := {}  # slot -> true: its fate is on the record
var _status := {}  # slot -> [text, colour key]
var _log := true


static func rules() -> Dictionary:
	if _rules.is_empty():
		var v = Mods.read_json(RULES_PATH)
		_rules = v if v is Dictionary else {}
	return _rules


## Does this mission resolve the rest after the last human's death? Sorties only.
## withdrawn: the player went home alone and the flight fought on (StorySortie solo): a PLAYTESTING start rolls it too.
static func applies(main, withdrawn := false) -> bool:
	if main.training != null or main.showcase != null or (Game.debug_flight and not withdrawn) or not Pilots.persona.is_empty():
		return false
	if main.story != null and not main.story.sortie:
		return false  # (a story keeps its own ending: FIREFLIES, the Minamida Line)
	if bool(main.mission_data.get("simulation", false)) or bool(main.mission_data.get("tutorial", false)):
		return false
	if preload("res://scripts/custom_missions/variant.gd").flying(main.mission_data):
		return false  # (a GAME OPERATION flown with the wing: off the record, no fates: MissionBoard's ORDERS)
	return true


# --- the state at the moment ---

static func _stage(main) -> String:
	if main.story != null:
		return String(main.story.beat.get("stage", ""))
	return "kill" if main.swarm.lasers_alive() > 0 else "exit"


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func snapshot(main) -> Dictionary:
	var R := rules()
	var stage := _stage(main)
	var roll: Dictionary = main.mission_data.get("sortie_roll", {})
	var left := 0
	var total := 0
	var done: bool = main._objective_done()
	if main.story != null and main.story.ss != null and main.story.ss.evac != null:
		# REFUGEE EXTRACTION: the objective is the town's people: how many are still to get out.
		var ev = main.story.ss.evac
		total = ev.total
		left = ev.still_to_go()
	elif main.story != null and main.story.ss != null:
		var ni := int(main.story.groups.get(main.story.ss.obj_group, -1))
		for c in main.swarm.lasers:
			if int(main.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
				total += 1
				if Swarm.balive(c):
					left += 1
	else:
		total = main.swarm.lasers.size()
		left = main.swarm.lasers_alive()
	var line := Vector3.INF
	var extract := Vector3.INF
	if main.story != null:
		if main.story.points.has("line"):
			line = main.story.points["line"]
		if main.story.points.has("extract"):
			extract = main.story.points["extract"]
	if line == Vector3.INF:
		line = extract
	var beyond: bool = stage in R.get("beyond_line", [])
	var burn: float = main.player.burn_scale if main.player != null else 1.0
	var lead_alive := false
	var wing := []
	for w in Game.wing:
		if not (w is Wingman) or Net.is_human(int(w.slot)) or w.story_tough or int(w.slot) > Net.MAX_PILOTS:
			continue  # (a sortie's cast pilot the story never kills, THE CAPTAIN'S WING's Kurenai: not rolled)
		if int(w.slot) == 1 and w.alive:
			lead_alive = true
		if w.undying:
			continue  # (a MERC ACE, list item 39: never lost, not rolled)
		if not w.alive:
			continue
		var hp := 0.0
		for pn in PARTS:
			hp += clampf(float(w.parts.get(pn, 0.0)) / float(PilotMech.PART_MAX[pn]), 0.0, 1.0)
		hp /= PARTS.size()
		var depth_km := _flat(w.pos, line) / 1000.0 if beyond and line != Vector3.INF else 0.0
		var need := 0.0
		if beyond and line != Vector3.INF:
			need = _flat(w.pos, line) / 100.0 * PilotMech.NOE_BURN * burn * 1.25
		# (every living BETA in reach: the ones hunting and the herd's mass going past alike; with the
		# attention budget most of a herd round you isn't hunting you, but it's there: Swarm.near_all)
		var na: PackedInt32Array = main.swarm.near_all(w.pos, float(R["kia"].get("density_r", 350.0)))
		var dn := na[1]
		var inside := false
		var nr: Array = main.swarm.nearest(w.pos)
		if int(nr[1]) >= 0 and float(nr[0]) < 0.0:
			inside = true
		var gm := PilotGen.flying(int(w.slot))
		wing.append({"slot": int(w.slot), "cs": String(w.callsign), "hp": snappedf(hp, 0.01), "jump_lost": bool(w.jump_lost),
			"downed": bool(w.downed), "pinned": bool(w.pinned), "latched": int(w.latched), "phase": String(w.phase),
			"sd": String(w.panic) in ["sd", "sdeject"] or w._sd_t >= 0.0, "prop": snappedf(float(w.propellant), 0.1), "need": snappedf(need, 0.1),
			"ammo": snappedf(w.ammo_frac(), 0.01), "near": na[0], "destroyers": dn, "inside": inside,
			"depth_km": snappedf(depth_km, 0.01), "sorties": int(gm.get("sorties", 0)), "kills": int(gm.get("kills", 0)),
			"zero": gm.has("zero"), "class": String(w.pilot_class), "name": PilotGen.name_of(int(w.slot))})
	# THE CAPTAIN'S WING: Capt. Kurenai up and leading: the flight's call is hers (and the flight isn't leaderless).
	var cap := {}
	var sc = main.story.ss.captain if main.story != null and main.story.ss != null else null
	if sc != null and sc.leads():
		cap = {"cs": sc.cs, "slot": sc.slot, "line": sc.line("aa_withdraw")}
		lead_alive = true
	var lz: int = main.swarm.lasers_alive()
	for hl in HeavyLaser.all:
		if is_instance_valid(hl) and hl.state != "dead":
			lz += 1
	return {"stage": stage, "tier": String(roll.get("tier", "hard")), "threat": int(roll.get("threat", 0)), "lasers_alive": lz,
		"objective": {"done": done, "left": left, "total": total}, "lead_alive": lead_alive, "wing": wing,
		"t": snappedf(float(main.mission_t), 0.1), "sortie_seed": int(roll.get("seed", 0)), "captain": cap}


## The roll's seed: the sortie's own seed and the moment (deterministic for the same death).
static func seed_for(main, snap: Dictionary) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aa-seed="):
			return int(a.substr(10))
	var s := int(snap.get("sortie_seed", 0))
	if s == 0:
		s = hash(String(main.mission_data.get("id", Game.mission_id)))
	return absi(hash([s, int(float(snap["t"]) * 10.0), "after_action"]))


# --- the roll (pure) ---

static func _risk(w: Dictionary, snap: Dictionary, K: Dictionary, depth: float, lfrac: float) -> float:
	var r := float(K["base"]) + float(K["depth"]) * depth
	r += minf(float(w["depth_km"]) * float(K["depth_km"]), float(K["depth_km_cap"]))
	r += float(K["hull"]) * (1.0 - float(w["hp"]))
	if bool(w["jump_lost"]):
		r += float(K["jump_lost"])
	if bool(w["pinned"]):
		r += float(K["pinned"])
	elif bool(w["downed"]):
		r += float(K["downed"])
	r += minf(int(w["latched"]) * float(K["latched_each"]), float(K["latched_cap"]))
	if String(w["phase"]) != "mech":
		r += float(K["ejected"]) + float(K["ejected_depth"]) * depth
	if bool(w.get("sd", false)):
		r += float(K["self_destruct_armed"])
	var need := float(w["need"])
	if need > 0.0:
		r += float(K["fuel"]) * clampf((need - float(w["prop"])) / need, 0.0, 1.0)
	r += float(K["ammo"]) * (1.0 - float(w["ammo"]))
	r += float(K["density"]) * minf(float(w["near"]) / float(K["density_full"]), 1.0)
	if bool(w["inside"]):
		r += float(K["inside_formation"])
	r += minf(int(w["destroyers"]) * float(K["destroyer_each"]), float(K["destroyer_cap"]))
	r += float(K["lasers"]) * lfrac * depth
	r += float(K["tier"].get(String(snap["tier"]), 0.0))
	var sorties := float(K["zero_sorties"]) if bool(w["zero"]) else float(w["sorties"])
	r += float(K["veteran"]) * minf(sorties / float(K["veteran_full"]), 1.0)
	if not bool(snap.get("lead_alive", true)):
		r += float(K["leaderless"])
	return r


## lasers_up: any Laser-class (or Heavy Laser-class) still alive on the map; a cause with "needs": "lasers" (LASER STRIKE)
## is never rolled without one (the Developer 2026-11-02 #1: "01 died to laser strike after all lasers were dead and
## carpet bombing was underway": its flat base share was drawn with every Laser-class down).
static func _cause(w: Dictionary, R: Dictionary, depth: float, lfrac: float, rng: RandomNumberGenerator, lasers_up := true) -> Array:
	if String(w["phase"]) != "mech":
		return [String(R.get("ejected_cause", "EATEN ALIVE")), String(R.get("ejected_scream", "eaten"))]
	if bool(w.get("sd", false)):
		return ["SELF-DESTRUCT", "sd"]
	var K: Dictionary = R["kia"]
	var need := float(w["need"])
	var short := clampf((need - float(w["prop"])) / need, 0.0, 1.0) if need > 0.0 else 0.0
	var dens := minf(float(w["near"]) / float(K["density_full"]), 1.0) + (0.5 if bool(w["inside"]) else 0.0)
	var names := []
	var ws := []
	var sum := 0.0
	for c in R["causes"]:
		if String(c).begins_with("_"):
			continue
		var d: Dictionary = R["causes"][c]
		if String(d.get("needs", "")) == "lasers" and not lasers_up:
			continue
		var x := float(d.get("base", 0.0)) + float(d.get("lasers", 0.0)) * lfrac * depth + float(d.get("density", 0.0)) * dens
		x += float(d.get("downed", 0.0)) * (1.0 if bool(w["downed"]) or bool(w["pinned"]) else 0.0)
		x += float(d.get("latched", 0.0)) * int(w["latched"]) + float(d.get("destroyers", 0.0)) * int(w["destroyers"])
		x += float(d.get("fuel", 0.0)) * short + float(d.get("jump_lost", 0.0)) * (1.0 if bool(w["jump_lost"]) else 0.0)
		if x > 0.0:
			names.append(String(c))
			ws.append(x)
			sum += x
	var k := rng.randf() * sum
	for i in names.size():
		k -= float(ws[i])
		if k <= 0.0:
			return [names[i], String(R["causes"][names[i]].get("scream", ""))]
	return ["OVERRUN", "panic"]


## The deaths that can come with no BETA near. Any other has them on you: never with nothing killed first (rounds left),
## whoever was near at the snapshot.
const FAR_CAUSES := ["LASER STRIKE", "OUT OF PROPELLANT", "JUMP UNIT LOST"]


## One wingman's last stand (data "fair" / "kills"): [kills, rounds fired, hits]. cause: "" for one who got out.
static func _last_stand(w: Dictionary, cause: String, press: bool, F: Dictionary, full: float, rng: RandomNumberGenerator) -> Array:
	var L: Dictionary = F.get("kills", {})
	var close := cause != "" and not (cause in FAR_CAUSES)
	if L.is_empty() or String(w["phase"]) != "mech" or (int(w["near"]) <= 0 and not press and not close):
		return [0, 0, 0]
	var C: Dictionary = L["class"]
	var span: Array = C.get(String(w.get("class", "")), C["ROOKIE"])
	var k := lerpf(float(L["contact_min"]), 1.0, minf(float(w["near"]) / full, 1.0))
	if press:
		k = maxf(k, float(L["press_contact"]))
	k *= clampf(float(w["ammo"]), 0.0, 1.0)
	if bool(w["downed"]) or bool(w["pinned"]):
		k *= float(L["downed_k"])
	if cause != "":
		k *= rng.randf_range(float(L["kia_k"][0]), float(L["kia_k"][1]))
	var kills := roundi(rng.randf_range(float(span[0]), float(span[1])) * k)
	if close and float(w["ammo"]) > 0.0:
		kills = maxi(kills, 1)
	var shots := roundi(kills * rng.randf_range(float(L["rounds"][0]), float(L["rounds"][1])))
	return [kills, shots, roundi(shots * rng.randf_range(float(L["accuracy"][0]), float(L["accuracy"][1])))]


## The resolution: {seed, stage, press, completed, objective_done, survivors, fates: [{slot, cs, name,
## kia, cause, scream, risk, kills, shots, hits}]} (fates in the order they're told: the most exposed first).
## No "fair" in the rules: the odds as they were before it, and no kills.
static func resolve(snap: Dictionary, seed: int, R: Dictionary = {}) -> Dictionary:
	if R.is_empty():
		R = rules()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var krng := RandomNumberGenerator.new()  # (the kills' own draws: tuning them never changes who lives)
	krng.seed = hash([seed, "kills"])
	var K: Dictionary = R["kia"]
	var F: Dictionary = R.get("fair", {})
	var P: Dictionary = R["press"]
	var stage := String(snap["stage"])
	var depth := float(R["stage_depth"].get(stage, R["stage_depth"]["_default"]))
	var obj: Dictionary = snap["objective"]
	var done := bool(obj["done"])
	var lfrac := 0.0 if done or int(obj["total"]) <= 0 else float(obj["left"]) / float(obj["total"])
	var wing: Array = snap["wing"]
	# The flight's call: break off (almost always), or press on to finish it without you.
	var press := false
	var cap: Dictionary = snap.get("captain", {})
	var wd := bool(snap.get("withdrawn", false))
	if wd and not done and int(obj["total"]) > 0 and not wing.is_empty():
		# (you went home alone, the flight was still on task: it presses on, a pilot short, unless its own tanks say no; the
		# Developer 2026-11-20: "harsh but fair")
		press = true
		for w in wing:
			if float(w["need"]) > 0.0 and float(w["prop"]) < float(w["need"]):
				press = false
	# (THE CAPTAIN'S WING: Kurenai makes the call, and she won't trade the flight for one bad day: she breaks off)
	if not wd and not done and int(obj["total"]) > 0 and not wing.is_empty() and cap.is_empty():
		var short := 0.0
		for w in wing:
			if float(w["need"]) > 0.0 and float(w["prop"]) < float(w["need"]):
				short = 1.0  # (someone's at bingo: nobody goes further in)
		var pc := float(P["chance"].get(stage, 0.0)) * pow(1.0 - lfrac, float(P["lasers_pow"])) * (wing.size() / 3.0) * (1.0 - short)
		press = rng.randf() < pc
	# Each wingman, the most exposed first; every loss shakes the rest.
	var order := []
	for w in wing:
		order.append([_risk(w, snap, K, depth, lfrac), w])
	order.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]["slot"]) < int(b[1]["slot"])))
	var lost := 0
	var fates := []
	for i in order.size():
		var w: Dictionary = order[i][1]
		var r := float(order[i][0]) * float(F.get("scale", 1.0)) + lost * float(F.get("cascade", K["cascade"]))
		r += float((F.get("class", {}) as Dictionary).get(String(w.get("class", "")), 0.0))
		if press:
			r += float(P["risk"])
		if wd:
			r += float(K.get("withdrawn_short", 0.04))  # (a pilot short: the gap you left)
		if i == order.size() - 1 and lost == order.size() - 1 and order.size() > 1:
			r += float(K["alone"])
		if bool(w.get("sd", false)):
			r = float(K["max"])  # (the charge is already running)
		r = clampf(r, float(K["min"]), float(K["max"]) if bool(w.get("sd", false)) else float(F.get("max", K["max"])))
		var kia := rng.randf() < r
		var f := {"slot": int(w["slot"]), "cs": String(w["cs"]), "name": String(w.get("name", "")), "kia": kia, "risk": snappedf(r, 0.001),
			"cause": "", "scream": ""}
		if kia:
			lost += 1
			var c := _cause(w, R, depth, lfrac, rng, int(snap.get("lasers_alive", 1)) > 0)
			f["cause"] = c[0]
			f["scream"] = c[1] if rng.randf() < float(R.get("scream_share", 0.6)) else ""
		var ls := _last_stand(w, String(f["cause"]), press, F, float(K["density_full"]), krng)
		f["kills"] = ls[0]
		f["shots"] = ls[1]
		f["hits"] = ls[2]
		fates.append(f)
	var survivors := wing.size() - lost
	var completed := false
	if press and survivors > 0:
		var sc := (float(P["success_base"]) + float(P["success_per_survivor"]) * survivors) * pow(1.0 - lfrac, float(P["success_lasers_pow"]))
		completed = rng.randf() < minf(sc, float(P["success_max"]))
	return {"seed": seed, "stage": stage, "press": press, "completed": completed, "withdrawn": wd, "objective_done": done or completed,
		"survivors": survivors, "lost": lost, "fates": fates, "lasers_left": int(obj["left"]), "lasers_total": int(obj["total"]), "captain": cap}


static func summary(res: Dictionary) -> String:
	var parts := []
	for f in res.get("fates", []):
		parts.append("%02d %s, +%d kills" % [int(f["slot"]), ("KIA (%s, p %.2f)" % [f["cause"], float(f["risk"])]) if bool(f["kia"]) else ("EXTRACTED (p %.2f)" % float(f["risk"])), int(f.get("kills", 0))])
	var call := "PRESSED ON" if bool(res.get("press", false)) else "BROKE OFF"
	if not (res.get("captain", {}) as Dictionary).is_empty():
		call += " (%s's call)" % String(res["captain"]["cs"])
	var obj := "OBJECTIVE COMPLETED BY THE WING" if bool(res.get("completed", false)) else ("objective already done" if bool(res.get("objective_done", false)) else "objective NOT done")
	return "stage %s, %s, %s: %s" % [res.get("stage", "?"), call, obj, ", ".join(parts)]


# --- the run ---

## Host / solo: the last human is dead. Snapshot, roll, send, play.
## withdrawn: the player went home alone (StorySortie._solo_settle): the flight presses on without them.
static func trigger(main, withdrawn := false) -> AfterAction:
	if not applies(main, withdrawn) or main.after_action != null:
		return null
	var snap := snapshot(main)
	snap["withdrawn"] = withdrawn
	if (snap["wing"] as Array).is_empty():
		LogBatch.out("AA no living AI wingmen at %.1f s: nothing to resolve" % main.mission_t)
		return null
	var seed := seed_for(main, snap)
	var r := resolve(snap, seed)
	LogBatch.out("AA SNAPSHOT %s" % JSON.stringify(snap))
	LogBatch.out("AA RESOLVE seed %d: %s" % [seed, summary(r)])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aa-sweep="):
			sweep(snap, int(a.substr(11)), seed)
	var aa := AfterAction.new()
	aa.name = "AfterAction"
	main.add_child(aa)
	aa.begin(main, r)
	if Net.online() and Net.is_host():
		Net.send_sortie_ev("after_action", r)
	return aa


## A client: the host resolved it.
static func from_host(main, r: Dictionary) -> void:
	if main.after_action != null:
		return
	LogBatch.out("AA from the host: %s" % summary(r))
	var aa := AfterAction.new()
	aa.name = "AfterAction"
	main.add_child(aa)
	aa.begin(main, r)


func begin(main, r: Dictionary) -> void:
	m = main
	res = r
	active = true
	m.after_action = self
	m.aa_objective = 1 if bool(res.get("objective_done", false)) else 0
	if m.story != null and m.story.ss != null and bool(res.get("completed", false)):
		m.story.ss.hunt_done = true  # (they finished it: the record says so)
	if m.story != null and m.story.ss != null and m.story.ss.evac != null:
		# (REFUGEE EXTRACTION: the flight broke off: the town abandoned; it stayed and held: the rest got out
		# or died in the streets; the ledger on the debrief either way)
		m.story.ss.evac.after_action(bool(res.get("completed", false)), int(res.get("seed", 0)))
	m.hud.reset_in = -1.0
	m.radio.aa_pass = true
	_build()
	if _log:
		LogBatch.out("AA %.1f the after-action begins (%d steps)" % [m.mission_t, _steps.size()])


func _line(id: String) -> bool:
	return m.radio.EVENTS.has(id) or m.radio.CALLS.has(id)


func _scream_id(f: Dictionary) -> String:
	var s := String(f.get("scream", ""))
	if s == "":
		return ""
	var id := "%s_0%d" % [s, int(f["slot"])]
	return id if m.radio.EVENTS.has(id) else ""


func _lost_id(slot: int) -> String:
	var gm := PilotGen.flying(slot)
	if gm.has("zero") or gm.is_empty():
		var z := "down_0%d" % slot
		if m.radio.EVENTS.has(z) and not PilotRadio.silenced(z):
			return z
	return "st_sj_aa_cp_lost%d" % slot


## The sequence, from the resolution alone (every machine builds the same one).
func _build() -> void:
	var P: Dictionary = rules()["present"]
	_steps = []
	_steps.append(["wait", float(P["start"])])
	_steps.append(["board"])
	_steps.append(["say", "st_sj_aa_cp_report"])
	var fates: Array = res.get("fates", [])
	var sl := 99
	for f in fates:
		sl = mini(sl, int(f["slot"]))
	var press := bool(res.get("press", false))
	var cap: Dictionary = res.get("captain", {})
	if not cap.is_empty() and String(cap.get("line", "")) != "":
		# THE CAPTAIN'S WING: Kurenai leads: the call is hers, whoever flies 01 / 02 / 03; one of the
		# flight acknowledges (a generated pilot's own "ack" bark; Zero wing's Three: "Breaking off!").
		_steps.append(["say", String(cap["line"])])
		_steps.append(["status_all", "WITHDRAWING", "amber"])
		var ack := -1
		for f in fates:
			if PilotGen.covers("%02d" % int(f["slot"])) or int(f["slot"]) == 3:
				ack = int(f["slot"])
				break
		if ack > 0:
			_steps.append(["ack", ack, "st_sj_aa_03_fallback" if ack == 3 else ""])
		_steps.append(["say", "st_sj_cp_ack_rtb"])
	elif press:
		_steps.append(["say", "st_sj_aa_0%d_press" % sl])
		_steps.append(["status_all", "PRESSING THE ATTACK", "amber"])
	else:
		_steps.append(["say", "st_sj_01_recall" if sl == 1 else "st_sj_aa_0%d_fallback" % sl])
		_steps.append(["status_all", "WITHDRAWING", "amber"])
		_steps.append(["say", "st_sj_cp_ack_rtb"])
	for f in fates:
		if not bool(f["kia"]):
			continue
		var slot := int(f["slot"])
		var sc := _scream_id(f)
		if sc != "":
			_steps.append(["say", sc])
		else:
			_steps.append(["say", "st_sj_aa_cp_call%d" % slot])
			_steps.append(["pause", 2.0])
		_steps.append(["kia", slot])
		_steps.append(["pause", float(P["kia_gap"])])
		_steps.append(["say", _lost_id(slot)])
	if press:
		if bool(res.get("completed", false)):
			_steps.append(["say", "st_sj_cp_lasers_down"])
		elif int(res.get("survivors", 0)) > 0:
			_steps.append(["say", "st_sj_cp_abort"])
	if int(res.get("survivors", 0)) > 0:
		_steps.append(["say", "st_sj_aa_cp_across"])
		_steps.append(["status_alive", "EXTRACTED", "cyan"])
	else:
		_steps.append(["say", "st_sj_aa_cp_nobody"])
	_steps.append(["pause", float(P["tail"])])
	_steps.append(["end"])


func _physics_process(dt: float) -> void:
	if not active or m == null:
		return
	_t += dt
	_step_t += dt
	var P: Dictionary = rules()["present"]
	while active and _i < _steps.size():
		var s: Array = _steps[_i]
		var kind := String(s[0])
		if kind == "wait":
			if _t < float(s[1]):
				return
		elif kind == "pause":
			if _step_t < float(s[1]):
				return
		elif kind == "say" or kind == "kia" or kind == "ack" or kind == "end":
			# ("end" too: the last line, CP's "nobody's answering" / "across the line", plays out before the
			# debrief closes the radio; the tail alone was shorter than the clip and cut it. Never past wait_max.)
			# The radio first (a scream plays out before the signal goes): a line waits for the air to clear (never for ever), then the gap.
			var busy: bool = not m.radio.current.is_empty() or not m.radio.queue.is_empty()
			if busy and _wait_t < float(P["wait_max"]):
				_wait_t += dt
				return
			if _step_t < float(P["gap"]) + _wait_t:
				return
		_do(s)
		_i += 1
		_step_t = 0.0
		_wait_t = 0.0
	if _i >= _steps.size() and active:
		_finish()


func _do(s: Array) -> void:
	match String(s[0]):
		"board":
			for f in res.get("fates", []):
				_status[int(f["slot"])] = ["IN CONTACT", "cyan"]
			_hud()
		"say":
			var id := String(s[1])
			if not _line(id):
				LogBatch.out("AA %.1f no line %s" % [m.mission_t, id])
				return
			if _log:
				LogBatch.out("AA %.1f radio %s" % [m.mission_t, id])
			m.radio.event(id, true, true)
		"status_all":
			for f in res.get("fates", []):
				if not _applied.has(int(f["slot"])):
					_status[int(f["slot"])] = [String(s[1]), String(s[2])]
			_hud()
		"status_alive":
			for f in res.get("fates", []):
				if not bool(f["kia"]):
					_status[int(f["slot"])] = [String(s[1]), String(s[2])]
			_hud()
		"ack":
			# [ack, slot, Zero wing's line]: a generated pilot's own "ack" take, else that line
			if PilotRadio.say_cat(int(s[1]), "ack", -1, "pg_aa_ack_%02d" % int(s[1])):
				if _log:
					LogBatch.out("AA %.1f radio %02d acknowledges (its generated pilot's ack)" % [m.mission_t, int(s[1])])
			elif String(s[2]) != "" and _line(String(s[2])):
				if _log:
					LogBatch.out("AA %.1f radio %s (%02d acknowledges)" % [m.mission_t, s[2], int(s[1])])
				m.radio.event(String(s[2]), true, true)
		"kia":
			_kill(int(s[1]))
		"end":
			pass


func _fate(slot: int) -> Dictionary:
	for f in res.get("fates", []):
		if int(f["slot"]) == slot:
			return f
	return {}


## A KIA goes on the record (host: the wingman dies for good; a client: the host's death message
## does it).
func _kill(slot: int) -> void:
	if _applied.has(slot):
		return
	_applied[slot] = true
	var f := _fate(slot)
	var cause := String(f.get("cause", "OVERRUN"))
	_status[slot] = ["SIGNAL LOST - %s" % cause, "red"]
	_hud()
	if _log:
		LogBatch.out("AA %.1f KIA %02d %s: %s" % [m.mission_t if m != null else 0.0, slot, String(f.get("name", "")), cause])
	if not Net.is_host():
		return
	var w = m._wingman(slot)
	if w == null or not w.alive:
		return
	w.alive = false
	w.cause = cause
	w.latched = 0
	PilotGen.on_died(slot, cause)
	Net.send_died(slot, cause)


## The sequence is over (or skipped): every fate applied, the debrief.
func _finish() -> void:
	finish_now()
	if m.story != null:
		m.story._debrief_now()
	else:
		m._results_t = 0.01


## Everything on the record now (the end, R pressed, leaving): no more lines.
func finish_now() -> void:
	if finished:
		return
	finished = true
	active = false
	for f in res.get("fates", []):
		if bool(f["kia"]):
			_kill(int(f["slot"]))
		else:
			_status[int(f["slot"])] = ["EXTRACTED", "cyan"]
		if Net.is_host():  # (the last stand's tally: the debrief's rows are the host's, and the pilots' records read it)
			for k in ["kills", "shots", "hits"]:
				if int(f.get(k, 0)) > 0:
					Game.add_stat(int(f["slot"]), k, float(f[k]))
	_hud()
	m.hud.debrief_note = note()
	if m.story != null and m.story.ss != null and m.story.ss.solo_note() != "":
		m.hud.debrief_note += "; " + m.story.ss.solo_note()
	LogBatch.out("AA %.1f done: %s" % [m.mission_t, summary(res)])


## R on the SIGNAL LOST screen during it: straight to the debrief, everything applied.
func skip() -> void:
	if not active:
		return
	LogBatch.out("AA %.1f skipped (R)" % m.mission_t)
	_finish()


## LASERJAGD: the hunt done (by you before you fell, or by them after), the sky was open: the bombers
## came for the front (what the hunt was for). The carpet's own count if it fell while you flew.
func _bomb_note() -> String:
	if not bool(res.get("objective_done", false)) or m.story == null or m.story.ss == null or m.story.ss.evac != null or m.bombing == null:
		return ""
	if m.bombing.carpet_bombs > 0 and m.bombing.is_done():
		return "the bombers carpeted the front: %d BETA destroyed" % m.bombing.carpet_kills
	if not (m.mission_data.get("wave_line", {}) as Dictionary).is_empty():
		return "the sky was open: the bombers carpeted the front"
	return ""


## The debrief's word on it.
func note() -> String:
	var bits := []
	if bool(res.get("withdrawn", false)):
		bits.append("you withdrew alone")
	bits.append("AFTER-ACTION: the flight %s" % ("pressed on" if bool(res.get("press", false)) else "broke off and withdrew"))
	if bool(res.get("completed", false)):
		bits.append("the objective fell without you")
	elif bool(res.get("press", false)):
		bits.append("the attack failed")
	if _bomb_note() != "":
		bits.append(_bomb_note())
	var bag := 0
	var lost := []
	for f in res.get("fates", []):
		bag += int(f.get("kills", 0))
		if bool(f["kia"]):
			lost.append("%02d %s" % [int(f["slot"]), DeathCause.sentence(String(f["cause"]))])
	bits.append(("lost: " + ", ".join(lost)) if not lost.is_empty() else "everyone else got out")
	if bag > 0:
		bits.append("the wing killed %d more BETA after you were gone" % bag)
	return "; ".join(bits).to_upper()


## The debrief row's status for a resolved survivor ("" = not resolved).
func row_status(slot: int) -> String:
	var f := _fate(slot)
	if f.is_empty() or bool(f["kia"]):
		return ""
	return "EXTRACTED"


func _hud() -> void:
	var rows := []
	for f in res.get("fates", []):
		var slot := int(f["slot"])
		var st: Array = _status.get(slot, ["", "cyan"])
		rows.append([slot, String(f.get("name", "")), String(st[0]), String(st[1])])
	m.hud.aa = {"rows": rows, "t0": m.hud.t}
	m.hud.aa_rev += 1


# --- tests ---

## The distribution: the same snapshot rolled n times (seeds from base on).
static func sweep(snap: Dictionary, n: int, base: int) -> Dictionary:
	var per := {}
	var press := 0
	var comp := 0
	var withdrawn := 0
	var total_loss := 0
	var lost_sum := 0
	var kill_sum := 0
	for k in n:
		var r := resolve(snap, absi(hash([base, k])))
		if bool(r["press"]):
			press += 1
		if bool(r["completed"]):
			comp += 1
		elif int(r["survivors"]) > 0:
			withdrawn += 1
		if int(r["survivors"]) == 0:
			total_loss += 1
		lost_sum += int(r["lost"])
		for f in r["fates"]:
			var s := int(f["slot"])
			if not per.has(s):
				per[s] = 0
			kill_sum += int(f.get("kills", 0))
			if bool(f["kia"]):
				per[s] += 1
	var ks := per.keys()
	ks.sort()
	var cols := []
	for s in ks:
		cols.append("%02d KIA %.0f%%" % [s, 100.0 * per[s] / n])
	var out := {"stage": snap["stage"], "n": n, "kia": per, "press": press, "completed": comp, "withdrawn": withdrawn, "total_loss": total_loss, "mean_lost": float(lost_sum) / n, "mean_kills": float(kill_sum) / n}
	LogBatch.out("AA SWEEP stage %s n %d: %s | pressed %.0f%% | objective completed %.0f%% | withdrew (some out, not done) %.0f%% | nobody out %.0f%% | mean lost %.2f of %d | mean kills %.1f" % [
		snap["stage"], n, ", ".join(cols), 100.0 * press / n, 100.0 * comp / n, 100.0 * withdrawn / n, 100.0 * total_loss / n, float(lost_sum) / n, (snap["wing"] as Array).size(), float(kill_sum) / n])
	return out
