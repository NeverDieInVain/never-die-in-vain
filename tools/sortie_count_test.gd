extends Node
## SORTIES COMPLETED and SORTIES FLOWN (PilotRanks.count_sortie / flown): a headless check that a pilot's "sorties" and
## military rank come by completed sorties only, and "flown" (the cooldowns' clock) by every one. The real functions:
## Pilots.finish_mission, PilotGen.finish_sortie and host_report, FlightTwo.land, Romance.breakup_wait; then, with a
## mission up (--home), main's own _return_to_base and _court_martial. Test saves only (any user argument).
## Usage: godot --headless --audio-driver Dummy --path . res://tools/sortie_count_test.tscn -- --sortie-count-test [--home]
## Prints COUNT ... lines and SORTIE COUNT TEST PASS / FAIL (n problems).

const WON := "victory"
const LOST := "withdrawn"
var probs: Array = []
var checks := 0


class FakeHud:
	var grade := {}


## What finish_sortie reads of main: the mission, the grade, its letter.
class FakeMain:
	var mission_data := {"name": "COUNT TEST"}
	var hud := FakeHud.new()
	func class_letter() -> String:
		return "C"


class FakeWing:
	var slot := 1
	var alive := true


func _ok(cond: bool, what: String) -> void:
	checks += 1
	print("COUNT %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	if not Pilots._testing:
		print("SORTIE COUNT TEST FAIL (not on the test saves: pass -- --sortie-count-test)")
		get_tree().quit(1)
		return
	Game.causality = Causality.OFF
	_player()
	_wingman()
	_report()
	_flight_two()
	_clock()
	_kept()
	if "--home" in OS.get_cmdline_user_args():
		await _home()
	print("SORTIE COUNT TEST %s (%d checks, %d problems)%s" % ["PASS" if probs.is_empty() else "FAIL", checks, probs.size(), (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


## [sorties, flown, kills, rank]
func _is(p: Dictionary) -> Array:
	return [int(p.get("sorties", -1)), PilotRanks.flown(p), int(p.get("kills", -1)), String(p.get("rank", "?"))]


func _same(p: Dictionary, want: Array, what: String) -> void:
	_ok(_is(p) == want, "%s: %s%s" % [what, _is(p), "" if _is(p) == want else ", wanted %s" % [want]])


## A record as a save from before "flown" has it.
func _old(p: Dictionary, sorties: int, rank: String) -> void:
	p.erase("flown")
	p.erase(Causality.GIDS)
	p.merge({"sorties": float(sorties), "kills": 0.0, "rank": rank}, true)


func _player() -> void:
	Pilots.create("COUNT", "BASED", Chibi.default_look())
	var acc := int(Pilots.account["sorties"])
	for i in 12:
		Pilots.finish_mission(true, 5, 0, "", "T", ["withdrawn", "total_loss", ""][i % 3], "C", "C")
	_same(Pilots.me, [0, 12, 60, "2ND LT."], "player, 12 failed sorties")
	_ok(int(Pilots.account["sorties"]) == acc + 12, "the account counts every one")
	for i in 3:
		Pilots.finish_mission(true, 1, 0, "", "T", [WON, "pyrrhic", WON][i], "C", "C")
		_ok(String(Pilots.me["rank"]) == ("1ST LT." if i == 2 else "2ND LT."), "player, %d completed: %s" % [i + 1, Pilots.me["rank"]])
	for i in 7:
		Pilots.finish_mission(true, 0, 0, "", "T", WON, "C", "C")
	_same(Pilots.me, [10, 22, 63, "CAPTAIN"], "player, 10 completed")
	_old(Pilots.me, 2, "2ND LT.")
	Pilots.finish_mission(true, 4, 0, "", "T", WON, "C", "", false)
	_same(Pilots.me, [2, 3, 4, "2ND LT."], "player, a completed sortie that doesn't count (the glitch), an old record")
	_old(Pilots.me, 1, "CAPTAIN")
	Pilots.finish_mission(true, 0, 0, "", "T", LOST)
	_same(Pilots.me, [1, 2, 0, "CAPTAIN"], "player, a captain with 1 sortie, a failed one")
	for i in 3:
		Pilots.finish_mission(true, 0, 0, "", "T", WON)
	_same(Pilots.me, [4, 5, 0, "CAPTAIN"], "player, a captain with 4 completed: not demoted")
	_old(Pilots.me, 9, "1ST LT.")
	var e := Pilots.finish_mission(false, 3, 0, "Laser strike", "T", WON)
	_ok(Pilots.me.is_empty() and int(e["sorties"]) == 10 and int(e["kills"]) == 3 and String(e["rank"]) == "CAPTAIN", "player, killed on a completed sortie: it's on their record (%s, %s)" % [e.get("sorties"), e.get("rank")])
	Pilots.create("COUNT", "BASED", Chibi.default_look())
	e = Pilots.finish_mission(false, 3, 0, "Laser strike", "T", "total_loss")
	_ok(int(e["sorties"]) == 0 and int(e["kills"]) == 3, "player, killed on a failed one: the kills only")
	Pilots.create("COUNT", "BASED", Chibi.default_look())


func _gen(i := 0) -> Dictionary:
	PilotGen.ensure(false)
	return PilotGen.living().filter(func(m): return not m.has("zero"))[i]


## A sortie with m in slot 01, home again: the hall entries.
func _fly(m: Dictionary, completed: bool, kills: int, died := "") -> Array:
	var f := FakeMain.new()
	f.hud.grade = {"id": "pyrrhic" if completed else LOST, "completed": completed}
	var w := FakeWing.new()
	w.alive = died == ""
	Game.wing = [w]
	Game.stats = {1: {"kills": kills}}
	PilotGen.begin_sortie(null, false)  # (the last one's dead and glitched forgotten)
	PilotGen._slots = {1: m}
	PilotGen._active = true
	PilotGen.live = true
	if died != "":
		PilotGen.on_died(1, died)
	var dead := PilotGen.finish_sortie(f)
	Game.wing = []
	PilotGen.begin_sortie(null, false)
	return dead


func _wingman() -> void:
	var m := _gen()
	_old(m, 0, "2ND LT.")
	for i in 11:
		_fly(m, false, 3)
	_same(m, [0, 11, 33, "2ND LT."], "wingman, 11 failed sorties")
	for i in 4:
		_fly(m, true, 0)
		_ok(String(m["rank"]) == ("1ST LT." if i == 3 else "2ND LT."), "wingman, %d completed: %s" % [i + 1, m["rank"]])
	for i in 6:
		_fly(m, true, 0)
	_same(m, [10, 21, 33, "CAPT."], "wingman, 10 completed")
	Game.causality = Causality.ALL
	_old(m, 3, "2ND LT.")
	var dead := _fly(m, true, 7, "LASER STRIKE")
	_same(m, [3, 4, 7, "2ND LT."], "wingman, a glitched death on a completed sortie")
	_ok(dead.is_empty() and m.has(Causality.GIDS), "...alive, the GIDS note kept")
	_fly(m, true, 0)
	_same(m, [4, 5, 7, "1ST LT."], "wingman, home from the next")
	Game.causality = Causality.OFF
	_old(m, 2, "CAPT.")
	_fly(m, true, 0)
	_same(m, [3, 3, 0, "CAPT."], "wingman, a captain with 3: not demoted")
	_old(m, 3, "2ND LT.")
	dead = _fly(m, true, 2, "LASER STRIKE")
	_ok(dead.size() == 1 and int(dead[0]["sorties"]) == 4 and String(dead[0]["rank"]) == "1ST LT." and PilotGen.by_id(String(m["id"])).is_empty(), "wingman, killed on a completed sortie: it's on their record (%s)" % [dead.map(func(e): return [e["sorties"], e["rank"]])])
	var z := PilotGen._zero_member("kagari")
	var was := String(z.get("rank", ""))
	z["sorties"] = 20
	PilotRanks.count_sortie(z, true)
	_ok(String(z.get("rank", "")) == was and int(z["sorties"]) == 21, "Zero wing: counted, the rank theirs (%s)" % was)


## Host: a guest's own sortie reported, m flown in it.
func _send(m: Dictionary, ok: bool, alive: bool, kills: int) -> void:
	Pilots.server[PilotGen.AWAY_KEY] = {"t1": {"slot": 2, "ids": [String(m["id"])], "mission": "T"}}
	PilotGen.host_report(2, {"rid": "t1", "letter": "C", "ok": ok, "flawless": false, "pilots": [{"id": String(m["id"]), "alive": alive, "kills": kills, "cause": "Laser strike"}]})


func _report() -> void:
	var m := _gen()
	_old(m, 3, "2ND LT.")
	_send(m, false, true, 9)
	_same(m, [3, 4, 9, "2ND LT."], "host_report, a failed sortie")
	Game.causality = Causality.WING
	_send(m, true, false, 1)
	_same(m, [3, 5, 10, "2ND LT."], "host_report, a glitched death on a completed one")
	Game.causality = Causality.OFF
	_send(m, true, true, 0)
	_same(m, [4, 6, 10, "1ST LT."], "host_report, a completed one")
	_send(m, true, false, 0)
	var h: Dictionary = Pilots.server["hall"][0]
	_ok(String(h.get("id", "")) == String(m["id"]) and int(h["sorties"]) == 5, "host_report, killed on a completed one: it's on their record (%s)" % h.get("sorties"))


func _land(m: Dictionary, completed: bool, kia: bool, kills: int) -> Dictionary:
	FlightTwo.state()["out"] = {"mission": "T", "mid": "t", "grade": "C", "crew": [{"id": String(m["id"]), "cs": String(m["callsign"]), "key": "gen:" + String(m["id"])}],
		"res": {"completed": completed, "lost": int(kia), "grade_id": "pyrrhic" if completed else LOST, "outcome": "", "events": [],
			"fates": [{"id": String(m["id"]), "slot": 1, "cs": String(m["callsign"]), "kia": kia, "cause": "LASER STRIKE" if kia else "", "kills": kills}]}}
	return FlightTwo.land()


func _flight_two() -> void:
	var m := _gen()
	_old(m, 3, "2ND LT.")
	_land(m, false, false, 6)
	_same(m, [3, 4, 6, "2ND LT."], "flight 2, a failed sortie")
	_land(m, true, false, 0)
	_same(m, [4, 5, 6, "1ST LT."], "flight 2, a completed one")
	var d: Array = _land(m, true, true, 0).get("dead_entries", [])
	_ok(d.size() == 1 and int(d[0]["sorties"]) == 5, "flight 2, killed on a completed one: it's on their record")


## The cooldowns go by every sortie flown, an old save's stamps included.
func _clock() -> void:
	_old(Pilots.me, 6, "1ST LT.")
	Pilots.me["romance_past"] = [{"with": "kagari", "ended": "breakup", "sorties": 6.0}]  # (stamped before "flown")
	var lr := LoungeRomance.new(null)
	var r := {"approach_at": {"sorties": 6.0, "t": int(Time.get_unix_time_from_system())}}
	var need := Romance.breakup_wait("kagari")
	_ok(Romance.breakup_wait("") == 1 and need > 1 and lr._approach_cooldown(r) == "cooldown", "the clock: an old save's stamps hold (%d to wait)" % need)
	Pilots.finish_mission(true, 0, 0, "", "T", LOST)
	_ok(int(Pilots.me["sorties"]) == 6 and Romance.breakup_wait("") == 0 and Romance.breakup_wait("kagari") == need - 1 and lr._approach_cooldown(r) == "",
		"the clock: a failed sortie moves it on (%d to wait)" % Romance.breakup_wait("kagari"))
	lr.free()


## "flown" in the files and in the host's record as a guest gets it.
func _kept() -> void:
	Pilots.save_pilot()
	var p: Dictionary = Pilots._load(Pilots.PILOT_FILE, {})
	_ok(p.has("flown") and PilotRanks.flown(p) == 7 and int(p["sorties"]) == 6, "saved and loaded: the player's (%s)" % [_is(p)])
	var m := _gen()
	_old(m, 2, "2ND LT.")
	_fly(m, false, 0)
	Pilots.save_server()
	Pilots.adopt_server(bytes_to_var(var_to_bytes(Pilots.server)))
	_same(PilotGen.by_id(String(m["id"])), [2, 3, 0, "2ND LT."], "the host's record on a guest")
	Pilots.own_server()
	_same(PilotGen.by_id(String(m["id"])), [2, 3, 0, "2ND LT."], "saved and loaded: the roster's")


## A mission up, its end forced: the player "killed" or home, the grade given.
func _home() -> void:
	get_parent().remove_child.call_deferred(self)  # (out of the scene that's about to go)
	await tree_exited
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(self)
	for c in [["glitch", true, "a glitched death on a completed sortie"], ["home", true, "home from a completed one"], ["home", false, "home from a failed one"],
			["arrest", true, "court-martialled, the objective done"], ["kia", true, "killed on a completed one"]]:
		Pilots.create("COUNT", "BASED", Chibi.default_look())
		_old(Pilots.me, 2, "2ND LT.")
		Game.causality = Causality.YOU if c[0] == "glitch" else Causality.OFF
		Game.mission_id = "hunt_laser_v2"
		Pilots.last_mission = {}
		tree.change_scene_to_file("res://main.tscn")
		await tree.scene_changed
		var main = tree.current_scene
		while main.mission_t < 1.0:
			await tree.process_frame
		main.hud.grade = {"id": "pyrrhic" if c[1] else LOST, "completed": c[1], "title": "T", "sub": ""}
		main.player.alive = c[0] in ["home", "arrest"]
		main.misconduct.relieved = c[0] == "arrest"
		main._return_to_base()
		var p: Dictionary = Pilots.me
		if p.is_empty():
			p = Pilots.last_mission.get("kia", {}) if c[0] == "kia" else Pilots.last_mission.get("executed", {}).get("entry", {})
		var counted: bool = c[1] and c[0] in ["home", "kia"]
		_ok(int(p.get("sorties", -1)) == (3 if counted else 2) and String(p.get("rank", "")) == ("1ST LT." if counted else "2ND LT."),
			"main, %s: %s %s" % [c[2], p.get("sorties"), p.get("rank")])
		if not Pilots.me.is_empty():
			_ok(PilotRanks.flown(p) == 3, "...flown %d" % PilotRanks.flown(p))
