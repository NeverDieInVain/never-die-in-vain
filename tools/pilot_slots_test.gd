extends Node
## PILOT SLOTS AND THE CAMPAIGN (Pilots, scripts/pilots_page.gd, 0.7.8): saves from before the slots converted, the four slots (signed
## up, picked, renamed, killed, retired), the campaign from a new game to its end and again, the two bases never writing to each
## other, the mission board of each, hosting. Then the real screens (--flow): the main menu's buttons pressed, into the base and
## back. Test saves only. --pics=<dir> (windowed): the menu, CAMPAIGN, PILOTS, a callsign, the base's board on both sides.
## Usage: godot --headless --audio-driver Dummy --path . res://tools/pilot_slots_test.tscn -- --pilot-slots [--flow] [--pics=<dir>]
## --copy-real-save: only says how this machine's own saves come out of the conversion (on a copy).
## Prints SLOTS ... lines and PILOT SLOTS TEST PASS / FAIL (n problems).

var probs: Array = []
var checks := 0
var shots := ""
var tree: SceneTree


func _ok(cond: bool, what: String) -> void:
	checks += 1
	print("SLOTS %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	tree = get_tree()
	if not Pilots._testing or not Pilots._slots_test or not Pilots.PILOT_FILE.contains("test_"):
		print("PILOT SLOTS TEST FAIL (not on the test saves: pass -- --pilot-slots)")
		tree.quit(1)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			shots = a.substr(7)
			DirAccess.make_dir_recursive_absolute(shots)
	if "--copy-real-save" in OS.get_cmdline_user_args():  # (a copy of this machine's own saves: how they came out, nothing more)
		print("SLOTS real save: flying slot %d; slots %s; campaign %s; backed up %s; room %d" % [Pilots.slot + 1,
			range(Pilots.SLOTS).map(func(i): return "-" if Pilots.pilot_in(i).is_empty() else "%s (%d sorties)" % [Pilots.pilot_in(i).get("callsign", ""), int(Pilots.pilot_in(i).get("sorties", 0))]),
			Pilots.campaign_state(), _files(Pilots.BACKUP), Pilots.room_of(String(Pilots.me.get("id", "-")))])
		tree.quit()
		return
	_conversions()
	_slots()
	_campaign()
	_board()
	_hosting()
	if "--flow" in OS.get_cmdline_user_args() or shots != "":
		await _flow()
	print("PILOT SLOTS TEST %s (%d checks, %d problems)%s" % ["PASS" if probs.is_empty() else "FAIL", checks, probs.size(), (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	tree.quit()


# --- helpers ---

func _wipe() -> void:
	for n in Pilots.SAVES:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Pilots.save_file(n)))
	for d in [Pilots.BACKUP, "retired_pilots", "old_campaigns"]:
		for f in _files(d):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Pilots._save_dir(d).path_join(f)))
	Pilots.story_so_far = false


func _files(d: String) -> Array:
	return Array(DirAccess.get_files_at(Pilots._save_dir(d)))


func _read(n: String) -> Dictionary:
	return Pilots._load(Pilots.save_file(n), {})


## The saves as an older version left them, then this one's start.
func _old(saves: Dictionary) -> void:
	_wipe()
	for n in saves:
		Pilots._save(Pilots.save_file(n), saves[n])
	Pilots.load_saves()


func _pilot(cs: String, name := "AOI SAEKI", more := {}) -> Dictionary:
	var p := {"name": name, "callsign": cs, "look": Chibi.default_look(), "alive": true, "sorties": 5, "kills": 90, "laser_kills": 3, "rank": "2ND LT.",
		"class": "ROOKIE", "class_done": {}, "created": "2026-12-01", "id": "id-" + cs, "tsf": Livery.normalize(Livery.DEFAULT)}
	p.merge(more, true)
	return p


func _prog(done: Array, tried := []) -> Dictionary:
	var d := {}
	for id in done:
		d[id] = {"attempted": "2026-12-01", "completed": "2026-12-01"}
	for id in tried:
		d[id] = {"attempted": "2026-12-01"}
	return d


func _new_pilot(name: String, cs: String) -> void:
	Pilots.create(name, cs, Chibi.default_look())


# --- old saves ---

func _conversions() -> void:
	_old({})
	var st := Pilots.campaign_state()
	_ok(not Pilots.has_pilot() and not st["started"] and not st["done"] and st["next"] == "prologue_01" and _files(Pilots.BACKUP).is_empty()
		and not FileAccess.file_exists(Pilots.save_file("campaign_base")), "a new install: nothing to convert, the campaign not started")

	var acc := {"pilots_lost": 0, "sorties": 0}
	_old({"account": acc, "server": {"rooms": {}, "hall": [], "story_progress": _prog(["prologue_01"], ["tutorial_02"])}})
	st = Pilots.campaign_state()
	_ok(st["started"] and not st["done"] and st["next"] == "tutorial_02" and not Pilots.has_pilot(), "half-way through the prologue: the campaign carries on at PROLOGUE II")
	_ok(_files(Pilots.BACKUP).size() == 2 and _read("server").has("story_progress"), "... the old files backed up (%s), and nothing taken out of them" % [_files(Pilots.BACKUP)])
	Pilots.continue_campaign()
	Pilots.sync_stand_in()
	_ok(Pilots.campaign and Pilots.is_stand_in() and Pilots.next_prologue() == "tutorial_02", "... CONTINUE: as Kirishima, PROLOGUE II next")
	Pilots.enter_sorties()
	_ok(not Pilots.campaign and not Pilots.has_pilot(), "... and out of it: no pilot of my own yet")

	acc = {"pilots_lost": 1, "sorties": 9, "prologue_done": true, "unlocks": {"card:x": {"at": 1}}}
	var server := {"rooms": {"3": {"pilot": "AOI SAEKI", "id": "id-WRAITH", "state": "claimed"}}, "hall": [{"name": "OLD", "id": "x"}], "story_progress": _prog(Pilots.PROLOGUE), "story_done": {"story_01": "2026-12-01"}}
	_old({"account": acc, "server": server, "pilot": _pilot("WRAITH")})
	_ok(Pilots.slot == 0 and String(Pilots.me["callsign"]) == "WRAITH" and Pilots.campaign_state()["done"] and Pilots.room_of("id-WRAITH") == 3
		and Pilots.has_unlock("card:x") and int(Pilots.account["sorties"]) == 9, "the prologue done, a pilot: slot 1, their room and the account as they were, the campaign finished")
	_ok(Pilots.other_slots().is_empty() and (_read("campaign_base").get("hall", [1]) as Array).is_empty() and (_read("campaign_base")["rooms"] as Dictionary).is_empty(), "... the other slots empty, the campaign's base with its progress only")

	_old({"account": {"pilots_lost": 0, "sorties": 12}, "server": {"rooms": {}, "hall": []}, "pilot": _pilot("WRAITH")})
	st = Pilots.campaign_state()
	_ok(Pilots.has_pilot() and not st["started"] and not st["done"], "a pilot made online first, no prologue: the campaign's still there to start")
	Pilots.new_campaign()
	Pilots.sync_stand_in()
	_ok(Pilots.is_stand_in() and Pilots.next_prologue() == "prologue_01", "... NEW GAME starts it (it never used to come)")
	Pilots.enter_sorties()
	_ok(String(Pilots.me.get("callsign", "")) == "WRAITH", "... the pilot is there after it")

	_old({"account": {"pilots_lost": 0, "sorties": 12}, "pilot": _pilot("WRAITH", "AOI SAEKI", {"mp_callsign": "BINGUS TOKEN"})})
	_ok(String(Pilots.me["callsign"]) == "BINGUS TOKEN" and not Pilots.me.has("mp_callsign") and Pilots.session_callsign() == "BINGUS TOKEN" and not _read("pilot").has("mp_callsign"),
		"two callsigns: the multiplayer one stays, everywhere")
	_old({"account": {"pilots_lost": 0, "sorties": 12}, "pilot": _pilot("WRAITH", "AOI SAEKI", {"mp_callsign": ""})})
	_ok(String(Pilots.me["callsign"]) == "WRAITH", "an empty multiplayer callsign: the other one stays")
	_old({"account": {"pilots_lost": 0, "sorties": 12}, "pilot": _pilot("AOI SAEKI")})
	_ok(String(Pilots.me["callsign"]) != "AOI SAEKI" and bool(Pilots.me.get("callsign_prompt", false)), "a callsign that was the name: one assigned (%s), asked about at the base" % Pilots.me["callsign"])

	_old({"account": acc.merged({"prologue_done": false}, true), "server": {"rooms": {}, "hall": [], "story_progress": _prog(Pilots.PROLOGUE)}})
	_ok(Pilots.campaign_state()["done"] and bool(Pilots.account.get("new_pilot_due", false)) and not Pilots.has_pilot(), "all three flown but never marked done: finished, a new pilot due")

	_old({"account": {"pilots_lost": 1, "sorties": 3}, "pilot": _pilot("WRAITH", "AOI SAEKI", {"alive": false, "tsf": Livery.normalize({"main": "#123456"})})})
	_ok(not Pilots.has_pilot() and Pilots.account.has(Pilots.LAST_TSF), "a dead pilot: the slot is empty, their paint kept for the next")

	_old({"account": {"pilots_lost": 0, "sorties": 3}, "server": {"rooms": {}, "hall": [], "story_done": {"story_01": "2026-10-01"}}})
	_ok(Pilots.campaign_state()["started"] and Pilots.campaign_state()["next"] == "prologue_01", "a very old save's FIREFLIES record: started, the prologue to fly")

	# (once only: what the campaign does after it isn't overwritten by the next start)
	_old({"account": {"pilots_lost": 0, "sorties": 0}, "server": {"rooms": {}, "hall": [], "story_progress": _prog(["prologue_01"])}})
	Pilots.new_campaign()
	Pilots.load_saves()
	_ok(not Pilots.campaign_state()["started"] and _files(Pilots.BACKUP).size() == 2, "converted once: a NEW GAME after it stays new at the next start")


# --- the slots ---

func _slots() -> void:
	_old({})
	_new_pilot("AOI SAEKI", "WRAITH")
	var first := String(Pilots.me["id"])
	Pilots.claim(5, Pilots.me)
	Pilots.select_slot(1)
	_ok(not Pilots.has_pilot() and Pilots.other_slots() == [0] and String(Pilots.pilot_in(0)["callsign"]) == "WRAITH", "slot 2 picked: empty, slot 1's pilot is the other one")
	_ok(Pilots.taken_callsigns().has("WRAITH") and Pilots.check_new_pilot("SOMEONE ELSE", "WRAITH") != "" and Pilots.check_new_pilot("SOMEONE ELSE", "MOCHI") == "", "their callsign is taken for a new one")
	_new_pilot("REN KUDO", "MOCHI")
	Pilots.claim(6, Pilots.me)
	Pilots.select_slot(3)
	_new_pilot("YUI HARADA", "BINGUS TOKEN")
	_ok(FileAccess.file_exists(Pilots.save_file("pilot_2")) and FileAccess.file_exists(Pilots.save_file("pilot_4")) and not FileAccess.file_exists(Pilots.save_file("pilot_3")), "a file a slot")
	Pilots.load_saves()
	_ok(Pilots.slot == 3 and String(Pilots.me["callsign"]) == "BINGUS TOKEN" and Pilots.other_slots() == [0, 1], "started again: the same one flying, the others there")
	_ok(PilotGen._taken()["callsign"].has("MOCHI"), "no recruit is given a resting pilot's callsign")
	_ok(Pilots.taken_callsigns(1).has("BINGUS TOKEN") and not Pilots.taken_callsigns(1).has("MOCHI"), "a callsign asked for slot 2: its own isn't taken, the one flying's is")

	# a sortie each, one of them dying on it
	Pilots.finish_mission(true, 10, 0, "", "TEST", "victory")
	var kills4 := int(Pilots.me["kills"])
	Pilots.select_slot(1)
	var entry := Pilots.finish_mission(false, 4, 0, "Laser strike", "TEST", "withdrawn")
	Pilots.memorialise(entry.duplicate(true))
	_ok(not Pilots.has_pilot() and String(entry["callsign"]) == "MOCHI" and Pilots.other_slots() == [0, 3] and int(Pilots.pilot_in(3)["kills"]) == kills4, "killed: only that slot is empty")
	_ok(String(Pilots.server["rooms"]["6"]["state"]) == "sealed" and String(Pilots.server["rooms"]["5"]["state"]) == "claimed" and (Pilots.server["hall"] as Array).size() == 1, "... their room sealed, the other's not, their name on the wall")
	Pilots.load_saves()
	_ok(Pilots.slot == 1 and not Pilots.has_pilot() and Pilots.other_slots() == [0, 3], "... and so at the next start")
	_new_pilot("SORA MINE", "KITE")
	_ok(String(Pilots.me["callsign"]) == "KITE" and String(_read("pilot_2")["callsign"]) == "KITE", "the next one signs up in that slot")

	Pilots.rename_slot(0, "Osprey Test")
	_ok(String(Pilots.pilot_in(0)["callsign"]) == "OSPREY TEST" and String(_read("pilot")["callsign"]) == "OSPREY TEST" and String(Pilots.me["callsign"]) == "KITE", "renamed while resting: saved in their own file")
	Pilots.rename_slot(1, "LANTERN")
	_ok(String(Pilots.me["callsign"]) == "LANTERN" and Pilots.session_callsign() == "LANTERN" and String(_read("pilot_2")["callsign"]) == "LANTERN", "renamed while flying")

	_ok(Pilots.retire(0) and Pilots.pilot_in(0).is_empty() and not FileAccess.file_exists(Pilots.save_file("pilot")) and Pilots.room_of(first) == 0 and not (_read("server")["rooms"] as Dictionary).has("5"), "retired: the slot and the room are free")
	var kept := _files("retired_pilots")
	_ok(kept.size() == 1 and String(kept[0]).begins_with("OSPREY TEST") and (Pilots.server["hall"] as Array).size() == 1, "... their file kept (%s), nobody on the wall for it" % [kept])
	_ok(Pilots.retire(1) and not Pilots.has_pilot() and not Pilots.retire(1), "the one flying retired: nobody flies, and an empty slot can't be")
	Pilots.load_saves()
	_ok(Pilots.other_slots() == [3] and not Pilots.has_pilot(), "... and so at the next start")


# --- the campaign ---

func _campaign() -> void:
	_old({})
	_new_pilot("AOI SAEKI", "WRAITH")
	Pilots.claim(5, Pilots.me)
	var sorties := FileAccess.get_file_as_string(Pilots.SERVER_FILE)
	var mine := FileAccess.get_file_as_string(Pilots.PILOT_FILE)
	Pilots.new_campaign()
	Pilots.sync_stand_in()
	_ok(Pilots.campaign and Pilots.is_stand_in() and not Pilots.whole_pool() and Pilots.other_slots().is_empty() and (Pilots.server["rooms"] as Dictionary).is_empty(), "a new campaign: Kirishima, a base of its own, the curated callsigns")
	Pilots.select_slot(2)
	_ok(Pilots.slot == 0 and Pilots.campaign, "no slots in there")
	for id in ["prologue_01", "tutorial_02"]:
		Pilots.story_launched(id)
		Pilots.story_result(id, true, "done")
	Pilots.story_launched("story_01")
	Pilots.story_result("story_01", false, "")
	Pilots.save_server()
	_ok(Pilots.next_prologue() == "story_01" and (_read("campaign_base")["story_progress"] as Dictionary).size() == 3, "two flown, FIREFLIES tried: kept in the campaign's base")
	_ok(FileAccess.get_file_as_string(Pilots.save_file("server")) == sorties and FileAccess.get_file_as_string(Pilots.save_file("pilot")) == mine, "... the sorties' base and pilot untouched by it")
	Pilots.enter_sorties()
	_ok(String(Pilots.me.get("callsign", "")) == "WRAITH" and Pilots.base_story_state("prologue_01") == "new" and Pilots.room_of(String(Pilots.me["id"])) == 5 and Pilots.whole_pool(), "back to the sorties: the pilot and their base")
	Pilots.claim(6, Pilots.me)
	Pilots.load_saves()
	var st := Pilots.campaign_state()
	_ok(not Pilots.campaign and st["started"] and st["next"] == "story_01", "started again: on the sorties' side, the campaign where it was left")

	# its end, with a pilot of my own
	Pilots.continue_campaign()
	Pilots.sync_stand_in()
	_ok(Pilots.prologue_pending() and Pilots.is_stand_in() and (Pilots.server["rooms"] as Dictionary).is_empty(), "CONTINUE: Kirishima again")
	Game.mission_id = "story_01"
	Pilots.story_result("story_01", true, "fireflies")
	Pilots.finish_prologue()
	_ok(not Pilots.campaign and String(Pilots.me.get("callsign", "")) == "WRAITH" and Pilots.story_so_far and not Pilots.account.has("new_pilot_due") and not Pilots.prologue_pending(), "FIREFLIES done: back to my own pilot, who's told that's the story so far")
	LoungeCast.on_return({"returned": true, "kia": {}, "kills_by_slot": {4: 7}, "prologue": true})
	_ok((_read("server")["hall"] as Array).size() == 8 and (_read("campaign_base").get("hall", []) as Array).is_empty(), "... the flight's names on the sorties' base's wall")
	_ok(Pilots.campaign_state()["done"], "the campaign is finished")

	# flown again
	Pilots.story_so_far = false
	Pilots.enter_campaign(true)
	Pilots.sync_stand_in()
	_ok(Pilots.is_stand_in() and Pilots.next_prologue() == "", "flown again: as Kirishima, with nothing left to unlock")
	Pilots.finish_prologue()
	_ok(not Pilots.campaign and not Pilots.campaign_replay and String(Pilots.me.get("callsign", "")) == "WRAITH", "... and back")

	# a new game over it
	Pilots.new_campaign()
	Pilots.sync_stand_in()
	_ok(Pilots.next_prologue() == "prologue_01" and not Pilots.campaign_state()["done"] and Pilots.is_stand_in() and _files("old_campaigns").size() == 1, "NEW GAME again: from the start, the last one's file set aside (%s)" % [_files("old_campaigns")])
	_ok(String(_read("pilot")["callsign"]) == "WRAITH" and (_read("server")["hall"] as Array).size() == 8, "... the sortie pilot and their base as they were")

	# quit between the debrief and the base; and no pilot of my own
	for id in Pilots.PROLOGUE:
		Pilots.story_result(id, true, "done")
	Pilots.enter_sorties()
	Pilots.retire(0)
	Pilots.continue_campaign()
	_ok(not Pilots.campaign and not Pilots.has_pilot() and bool(Pilots.account.get("new_pilot_due", false)) and Pilots.campaign_state()["done"], "quit after FIREFLIES' debrief, then CONTINUE: finished, a new pilot due")
	_new_pilot("SORA MINE", "KITE")
	_ok(not Pilots.account.has("new_pilot_due") and String(_read("pilot")["callsign"]) == "KITE", "... who signs up in the slot")


# --- the mission board ---

func _board() -> void:
	_old({})
	var b := MissionBoard.new(null)
	var open := func() -> Array: return MissionBoard.BOARD_TABS.map(func(t): return t[0]).filter(b.tab_open)
	var can := func() -> Array: return MissionBoard.all_missions().filter(func(m): return b.prologue_lock(m) == "").map(func(m): return MissionBoard.mission_category(m))
	_new_pilot("AOI SAEKI", "WRAITH")
	var tabs: Array = open.call()
	var cats: Array = can.call()
	_ok(not "story" in tabs and "sortie" in tabs and "training" in tabs and tabs.size() == MissionBoard.BOARD_TABS.size() - 1 and not "story" in cats and "sortie" in cats and "training" in cats, "a sortie pilot's board: %s, none of the campaign's missions" % [tabs])
	Pilots.new_campaign()
	Pilots.sync_stand_in()
	tabs = open.call()
	cats = can.call()
	_ok(tabs == ["story", "training"] and cats.count("story") == 1 and not "sortie" in cats and "training" in cats, "the campaign's: %s, one mission of the story open" % [tabs])
	for id in Pilots.PROLOGUE:
		Pilots.story_result(id, true, "done")
	Pilots.finish_prologue()
	Pilots.enter_campaign(true)
	Pilots.sync_stand_in()
	_ok((can.call() as Array).count("story") == 3 and b.prologue_lock(MissionBoard.load_mission("story_alarm")) == "COMING LATER", "flown again: all three open, THE ALARM still to come")
	Pilots.enter_sorties()


# --- online ---

func _hosting() -> void:
	_old({})
	_new_pilot("AOI SAEKI", "WRAITH")
	Pilots.select_slot(1)
	_new_pilot("REN KUDO", "BINGUS TOKEN")
	Net.port = 29871
	var err := Net.host("REN KUDO")
	Net.rename(String(Pilots.me["name"]), Pilots.session_callsign())
	_ok(err == OK and Pilots.session_callsign() == "BINGUS TOKEN", "hosting: the same callsign as offline (%s)" % Pilots.session_callsign())
	_ok(Net._free_callsign(2, "WRAITH", "SOME GUEST") == "WRAITH", "a guest may go by a resting pilot's callsign")
	_ok(Net._free_callsign(2, "BINGUS TOKEN", "SOME GUEST") != "BINGUS TOKEN", "... but not by mine")
	_ok(not Pilots.retire(0), "no retiring while online")
	Net.leave()
	_ok(Pilots.session_callsign() == "BINGUS TOKEN" and Net.role == "solo", "left: still theirs")


# --- the real screens ---

func _shot(n: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(shots.path_join(n + ".png"))


func _wait(s: float) -> void:
	await tree.create_timer(s).timeout


func _to_menu() -> Control:
	tree.change_scene_to_file("res://menu.tscn")
	await _wait(2.5)
	return tree.current_scene as Control


func _press(root: Node, text: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree() and not (b as Button).disabled:
			(b as Button).pressed.emit()
			return true
	return false


func _is_base(n: Node) -> bool:
	return n != null and n.get("enlist") != null


func _base() -> Node:
	for k in 40:
		await _wait(0.5)
		if _is_base(tree.current_scene):
			break
	await _wait(3.0)
	return tree.current_scene


func _flow() -> void:
	get_parent().remove_child.call_deferred(self)  # (out of the scene that's about to go)
	await tree_exited
	tree.root.add_child(self)
	_old({})
	var m := await _to_menu()
	_ok(String(m._pilot.text).begins_with("No pilot of your own") and (m._pages["main"].get_child(0) as Button).text == "CAMPAIGN", "the menu on a new install: '%s'" % m._pilot.text)
	await _shot("menu_new")
	_press(m, "CAMPAIGN")
	await _wait(0.3)
	_ok(not m._camp_go.visible and m._camp_new.text == "NEW GAME", "CAMPAIGN on a new install: NEW GAME only")
	await _shot("campaign_new")
	_press(m, "NEW GAME")
	var L = await _base()
	_ok(_is_base(L) and Pilots.campaign and Pilots.is_stand_in() and Game.mission_id == "prologue_01", "NEW GAME: the base, as Kirishima, PROLOGUE I picked (%s)" % Game.mission_id)
	L.board.open()
	await _wait(0.6)
	_ok(L.board.tab == "story", "its board opens on the story")
	await _shot("board_campaign")
	L._close_panel()

	# FIREFLIES over, no pilot of my own: the card and the enlist, the whole pool
	for id in Pilots.PROLOGUE:
		Pilots.story_result(id, true, "done")
	Game.mission_id = "story_01"
	Pilots.finish_prologue()
	Pilots.last_mission = {"returned": true, "kia": {}, "kills_by_slot": {}, "prologue": true}
	tree.change_scene_to_file(LobbyLayout.scene())
	L = await _base()
	_ok(not Pilots.campaign and not Pilots.has_pilot() and MissionBoard.mission_category(MissionBoard.load_mission(Game.mission_id)) == "sortie", "after FIREFLIES: the sorties' base, a sortie on its board (%s)" % Game.mission_id)
	for k in 30:
		if L.creator_on and L.panel != null:
			break
		await _wait(0.5)
	_ok(L.panel != null, "a new pilot reports in: the enlist")
	L.enlist.enlist_name = "AOI"
	L.enlist.open_callsign_step()
	await _wait(0.3)
	_ok(L.enlist.cs_picker.whole, "... with the whole list of callsigns")
	L.enlist.cs_picker.pick("WRAITH")
	L.enlist.cs_confirm.pressed.emit()
	await _wait(1.0)
	_ok(Pilots.has_pilot() and L._sub != null and L._sub.text.contains("story so far"), "signed up, and told that's the story so far")
	L.board.open()
	await _wait(0.6)
	_ok(L.board.tab == "sortie" and L.board.prologue_lock(L.mission) == "", "the board opens on the sorties")
	await _shot("board_sorties")
	L._close_panel()

	# PILOTS: two more, then the page driven
	var looks := [Chibi.random_look(RandomNumberGenerator.new()), Chibi.random_look(RandomNumberGenerator.new())]
	for i in 2:
		looks[i]["officer"] = false
		looks[i]["body"] = ["male", "female"][i]
		if Set4Pilot.on():
			Set4Pilot.set_hair(looks[i], 2)
	Pilots.select_slot(1)
	Pilots.create("REN KUDO", "MOCHI", looks[0])
	Pilots.me.merge({"sorties": 14, "kills": 1312, "rank": "1ST LT."}, true)
	Pilots.save_pilot()
	Pilots.select_slot(2)
	Pilots.create("YUI HARADA", "BINGUS TOKEN", looks[1])
	Pilots.select_slot(1)
	m = await _to_menu()
	_ok(String(m._pilot.text).contains("MOCHI"), "the menu names who flies: '%s'" % m._pilot.text)
	await _shot("menu")
	_press(m, "CAMPAIGN")
	await _wait(0.3)
	_ok(m._camp_go.visible and m._camp_go.text == "FLY THE PROLOGUE AGAIN", "CAMPAIGN, finished: flying it again")
	await _shot("campaign_done")
	m._camp_new.pressed.emit()
	_ok(m._camp_new.text.begins_with("PRESS AGAIN") and Pilots.campaign_state()["done"], "NEW GAME asks twice")
	m._show_page("multi")
	_ok(m.callsign_btn.text.contains("MOCHI"), "MULTIPLAYER names them too: '%s'" % m.callsign_btn.text)
	await _shot("multiplayer")
	var pg = m.pilots_page
	pg.open()
	await _wait(1.5)
	await _shot("pilots")
	if DisplayServer.get_name() != "headless":  # (no window there to fit)
		_ok(tree.root.get_visible_rect().encloses(Rect2(pg._panel.position, pg._panel.size * pg._panel.scale)), "PILOTS fits the window")
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		for c in pg.cards:
			for k in ["fly", "callsign", "retire"]:
				var b: Button = c[k]
				if not b.disabled and not pg.is_ancestor_of(b.get_node_or_null(b.get_focus_neighbor(side))):
					_ok(false, "the arrow keys leave PILOTS from %s" % k)
	(pg.cards[0]["fly"] as Button).pressed.emit()
	_ok(Pilots.slot == 0 and m._pilot.text.contains("WRAITH"), "FLY THIS PILOT: slot 1 flies")
	pg.open_callsign(0)
	await _wait(0.5)
	await _shot("callsign")
	pg.picker.pick("MOCHI")
	pg._callsign_done(0)
	_ok(String(Pilots.me["callsign"]) == "WRAITH" and pg._cs_err.text != "", "CALLSIGN: another slot's is refused")
	pg.picker.pick("LANTERN")
	pg._callsign_done(0)
	_ok(String(Pilots.me["callsign"]) == "LANTERN" and pg._cards_box.visible and m._pilot.text.contains("LANTERN"), "... a free one taken")
	await _wait(0.3)
	(pg.cards[2]["retire"] as Button).grab_focus()
	(pg.cards[2]["retire"] as Button).pressed.emit()
	_ok(not Pilots.pilot_in(2).is_empty() and (pg.cards[2]["retire"] as Button).text.begins_with("PRESS AGAIN"), "RETIRE asks twice")
	await _wait(0.3)
	await _shot("pilots_retire")
	(pg.cards[2]["retire"] as Button).pressed.emit()
	await _wait(0.3)
	_ok(Pilots.pilot_in(2).is_empty() and (pg.cards[2]["cs"] as Label).text == "EMPTY", "... then they're gone from their card")
	(pg.cards[3]["fly"] as Button).pressed.emit()
	L = await _base()
	_ok(_is_base(L) and Pilots.slot == 3 and L.panel != null, "NEW PILOT: the base, the enlist open")
	await _wait(1.0)
	await _shot("enlist")
	_ok(_press(L, "FLY ANOTHER PILOT"), "... with FLY ANOTHER PILOT on it")
	await _wait(0.4)
	await _shot("fly_another")
	_ok(_press(L, "\"LANTERN\"   AOI   %s, 0 sorties" % PilotRanks.name("ROOKIE")), "... who there is")
	await _wait(1.0)
	_ok(Pilots.slot == 0 and String(Pilots.me.get("callsign", "")) == "LANTERN" and L.panel == null and not L.creator_on, "... and they walk the base instead")

	# killed, then home: the card offers the other one
	var entry := Pilots.finish_mission(false, 4, 0, "Laser strike", "TEST", "withdrawn")
	Pilots.last_mission = {"returned": false, "kia": entry}
	tree.change_scene_to_file(LobbyLayout.scene())
	L = await _base()
	await _shot("kia")
	_ok(not Pilots.has_pilot() and _press(L, "FLY ANOTHER PILOT"), "killed: the card offers the other pilot")
	await _wait(0.4)
	_ok(_press(L, "<  BACK") and Pilots.slot == 0, "... BACK goes to the card")
	m = await _to_menu()
	_ok(String(m._pilot.text).begins_with("Slot 1 is empty"), "the menu says so: '%s'" % m._pilot.text)
	await _shot("menu_empty_slot")
	_press(m, "SORTIES")
	L = await _base()
	_ok(_is_base(L) and L.panel != null and not Pilots.campaign, "SORTIES with an empty slot: the enlist")
