extends Node
## A placed TSF FLIGHT's and ENEMY TSFs' loadout, armour and essential in the mission itself (scripts/custom_missions/tsf_fit.gd): what they
## carry, what a hit takes off them, and what would kill them. TSFFIT lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/tsf_fit_test.tscn -- --no-mods --invuln
const OP := "user://tsf_fit_op.json"

var t := 0.0
var fails := 0
var done := false


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var Ops = load("res://scripts/custom_missions/variant.gd")
	var d: Dictionary = Ops.new_doc("open_kitayama")
	d["seed"] = 1
	d["changes"]["place"] = {"add": {
		"plain": {"kind": "flight", "at": [-600, 0], "count": 2},
		"tough": {"kind": "flight", "callsign": "TSURUGI", "at": [600, 0], "count": 2, "class": "ACE", "armour": 2, "essential": true, "loadout": "storm_vanguard"},
		"foe": {"kind": "enemy_tsf", "at": [0, -9000], "count": 1, "armour": 4},
		"boss": {"kind": "enemy_tsf", "at": [500, -9000], "count": 1, "essential": true, "loadout": {"hand_sword": "both", "pintle": "ac57"}}}}
	print("TSFFIT check: %s" % Ops.check(d))
	var f := FileAccess.open(OP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.current_scene.queue_free()
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func ok(yes: bool, what: String) -> void:
	print("TSFFIT %s  %s" % ["PASS" if yes else "FAIL", what])
	fails += 0 if yes else 1


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or done or OpFlights.live == null:
		return
	t += dt
	if t < 1.0:
		return
	done = true
	var by := {}
	for w in Game.wing:
		if w is Wingman and (OpFlights.owns(w.slot) or w.hostile):
			by[int(w.slot)] = w
	ok(by.size() == 6, "%d placed TSFs: slots %s" % [by.size(), by.keys()])
	var plain = by[47]
	ok(OpFlights.live.label_of(47) == "HOMURA-1" and OpFlights.live.label_of(51) == "TSURUGI-1", "the names: %s, %s" % [OpFlights.live.label_of(47), OpFlights.live.label_of(51)])
	var tough = by[51]
	var foe = by[32]
	var boss = by[31]  # (the file is saved with its names in order)
	for w in [plain, tough, foe, boss]:
		print("TSFFIT slot %d %s: %s, class %s" % [w.slot, w.label, Livery.fit_text(w.model.livery), w.pilot_class])
	ok(tough.shield != null and plain.model.livery != tough.model.livery and tough.pilot_class == "ACE", "the tough flight has its shield and its skill")
	ok(Livery.hand_of(boss.model.livery, 0) == "sword" and Livery.hand_of(boss.model.livery, 1) == "sword" and Livery.hand_of(foe.model.livery, 0) == "gun", "the boss has two swords, the other its guns")
	for w in [plain, tough, foe, boss]:
		w.shield = null
		w.melee = null
		var was := float(w.parts["torso"])
		w.take_damage("torso", 20.0, "ram")
		var want: float = {plain.slot: 20.0, tough.slot: 10.0, foe.slot: 5.0, boss.slot: 20.0}[w.slot]
		ok(absf(was - float(w.parts["torso"]) - want) < 0.01, "slot %d: 20 on the hull takes %.1f (%.1f)" % [w.slot, was - float(w.parts["torso"]), want])
	# (AN ENEMY PILOT'S DEATH: nobody of ours mourns it, and it's no loss of the flight's: the Developer 2026-12-27)
	ok(TsfFight.is_hostile(foe) and not PilotRadio.flight_lost(), "before: an enemy, and nobody of the flight lost")
	foe.take_damage("torso", 5000.0, "bomb")
	var rd: Radio = Game.radio
	var said := str(rd.queue) + str(rd.current)
	ok(not foe.alive and not PilotRadio.flight_lost() and not bool(PilotRadio._self._context()["lost"]), "an enemy TSF down: not a loss of the flight's")
	ok(PilotRadio._self.get_parent()._wing_grief(foe, "KILLED") == "" and not ("react_dead" in said or "react_breach" in said or "me_wingdown" in said), "and nobody mourns it")
	for w in [plain, tough, foe, boss]:
		for i in 40:
			w.take_damage(["torso", "l_arm", "legs"][i % 3], 60.0, "ram")
		w.take_damage("torso", 999.0, "destroyer")
		w.take_damage("torso", 500.0, "bomb")
		ok(bool(w.alive) == bool(w.undying), "slot %d after what would kill it: %s, hull %.0f, arm %.0f" % [w.slot, "up" if w.alive else "lost (%s)" % w.cause, w.parts["torso"], w.parts["l_arm"]])
	DirAccess.remove_absolute(OP)
	print("TSF FIT TEST: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(1 if fails > 0 else 0)
