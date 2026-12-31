extends Node
## (tools/custom_xp_test.gd starts it: it names the game's autoloads.)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var kills := 50
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kills="):
			kills = int(a.get_slice("=", 1))
	if not Pilots.has_pilot() or Pilots.is_stand_in():
		Pilots.create("XP TESTER", "TESTER", Chibi.default_look())  # (test runs use test saves)
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	var before := PilotRanks.xp(Pilots.me)
	var t := 0.0
	while t < 200.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if m == null or not is_instance_valid(m):
			break
		if m.mission_t > 10.0 and not m._rewards_done:
			var st: Dictionary = Game.stats.get(Net.my_slot, {"kills": 0.0, "shots": 0.0, "hits": 0.0, "dmg": 0.0, "lasers": 0.0})
			st["kills"] = float(kills)
			Game.stats[Net.my_slot] = st
		if m._rewards_done:
			break
	var got := PilotRanks.xp(Pilots.me) - before
	print("XP TEST: %s: %d kills, +%d XP, record %s, stand-in %s" % ["PASS" if (got > 0) == (kills >= 15) else "FAIL", kills, got, str((Pilots.me.get("class_done", {}) as Dictionary).get("custom_xp")), Pilots.is_stand_in()])
	get_tree().quit()
