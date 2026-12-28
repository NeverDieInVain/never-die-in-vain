extends Node
## THE RESEARCH TREES' check (list item 12, scripts/research.gd), end to end on the example mod: the tree loads through the mod
## system, its gun is locked (and a machine data/tsf_models.json would lock), fake sorties pay into the account, TSF-NET's RESEARCH
## page lays out, draws and takes a click, the nodes are researched in order, then the gun and the machine are offered, and the
## debrief's line. Test saves only. Prints RESEARCHTEST PASS / FAIL. Run (headless, ~20 s):
##   godot --headless --audio-driver Dummy --path . res://tools/research_check.tscn -- --mods-dir=<repo>/mods_example --mods=example_research
## Without --mods (any other argument, e.g. -- --research-nomod): the game's own tree is empty, nothing locked, nothing pays.

var fails: Array = []


class FakeHud:
	var results: Array = []
	var grade := {"id": "victory"}
	var debrief_lines: Array = []


class FakeMain:
	var hud := FakeHud.new()
	var sortie_final := {"grade": "S"}
	var mission_data := {"name": "OPERATION: TEST"}
	func _story_id() -> String:
		return "line_cull"


func check(ok: bool, what: String) -> void:
	print("RESEARCHTEST %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _ready() -> void:
	var modded := "--mods=example_research" in OS.get_cmdline_user_args()
	if not modded:
		check(Research.tree_ids().is_empty() and not Research.has_trees(), "no mod: no tree to show (%s)" % [Research.tree_ids()])
		check(Research.earn_rows.is_empty(), "no mod: nothing earns")
		check(Research.earnings({"mission": "seawall", "outcome": "victory", "grade": "A", "kills": 100, "k": {}}).is_empty(), "no mod: a sortie pays nothing")
		check(LoadoutEditor.hand_items().has("gun:type87v3") and not Research.item_locked("guns", "amws21"), "no mod: every gun open")
		check(not Research.style_locked("t94") and not Research.style_locked("f15"), "no mod: every machine open")
		_end()
		return
	check(Research.tree_ids() == ["ex_rnd"], "the example tree loads through the mod: %s" % [Research.tree_ids()])
	check(Research.currencies.size() == 2 and Research.nodes.size() == 2, "2 currencies, 2 nodes: %s %s" % [Research.currencies.keys(), Research.nodes.keys()])
	check(Research.tree_currencies("ex_rnd") == ["ex_cd", "ex_sp"], "the tree's currencies %s" % [Research.tree_currencies("ex_rnd")])
	check(Research.balance("ex_cd") == 0 and Research.balance("ex_sp") == 0, "a fresh account starts at 0")
	check(Research.layout("ex_rnd") == [["ex_field", 0], ["ex_carbine", 1]], "layout %s" % [Research.layout("ex_rnd")])
	# the locked gun
	check(Equipment.has("guns", "ex_t87_compact"), "the example gun is in the registry")
	check(Research.item_locked("guns", "ex_t87_compact"), "the example gun is locked")
	check(not LoadoutEditor.hand_items().has("gun:ex_t87_compact"), "the hangar doesn't offer it")
	check(not Research.item_locked("guns", "type87v3"), "the default gun is never locked")
	Pilots.me = {"id": "rtest", "tsf": {"rifle": "ex_t87_compact"}}
	check(String(Pilots.livery()["rifle"]) == "type87v3", "a saved livery holding it flies the default: %s" % Pilots.livery()["rifle"])
	Research._style_tech = {"_map": {"t94": "ex_carbine"}}  # (as a mod's data/tsf_models.json "requires_tech": {"t94": "ex_carbine"} would)
	var was := MechModel.style_default
	MechModel.style_default = "t94"
	check(Research.style_locked("t94") and MechModel.style_for({}) == "f4" and MechModel.player_style() == "f4", "a machine tsf_models.json locks is flown as the Gekishin: %s" % MechModel.style_for({}))
	# a fake sortie
	var ctx := {"mission": "hive_landing_horde", "outcome": "victory", "grade": "A", "kills": 200, "k": {"destroyer": 6, "laser": 2, "fort": 1}}
	var e := Research.earnings(ctx)
	check(e == {"ex_cd": 26, "ex_sp": 10}, "sortie 1 earns CD 4+6+6+200x0.05 = 26, SP 3+2+5+2 = 12 -> max 10: %s" % [e])
	var added := Research.pay(e)
	check(added == e and Research.balance("ex_cd") == 26 and Research.balance("ex_sp") == 10, "paid in: %s" % [added])
	check(Research.lines(e) == ["EXAMPLE R&D:  +26 CD  +10 SP"], "debrief line %s" % [Research.lines(e)])
	# research in order
	check(Research.research("ex_carbine") == "NEEDS FIELD ANALYSIS", "CARBINE REFIT waits on FIELD ANALYSIS: %s" % Research.why_not("ex_carbine"))
	check(Research.research("ex_field") == "" and Research.state("ex_field") == "done", "FIELD ANALYSIS researched")
	check(Research.balance("ex_cd") == 16, "CD 26 - 10 = 16: %d" % Research.balance("ex_cd"))
	check(Research.research("ex_carbine") == "NOT ENOUGH CD", "CARBINE REFIT: not enough CD yet (%s)" % Research.why_not("ex_carbine"))
	# the TSF-NET page: opened, laid out, drawn, its RESEARCH button clicked (not enough yet)
	var net := TsfNet.new()
	add_child(net)
	await get_tree().process_frame
	var w := net.open_research()
	var drawn := [0]
	w.client.draw.connect(func(): drawn[0] += 1)
	w.client.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	check(drawn[0] > 0, "the page drew (%d)" % drawn[0])
	var btn := Rect2()
	for row in w.items:
		if String(row.get("node", "")) == "ex_carbine":
			btn = row["btn"]
	check(w != null and w.kind == "research" and w.folder == "ex_rnd" and w.items.size() == 2 and btn.size.x > 0, "TSF-NET RESEARCH page: %d rows" % (w.items.size() if w else -1))
	ResearchPage.click(net, w, btn.get_center())
	check(String(w.entry.get("msg", "")) == "NOT ENOUGH CD" and not bool(w.entry.get("ok", true)), "its button: %s" % [w.entry])
	net.queue_free()
	check(Research.item_locked("guns", "ex_t87_compact"), "the gun still locked")
	var e2 := Research.pay(Research.earnings({"mission": "seawall", "outcome": "pyrrhic", "grade": "B", "kills": 40, "k": {"destroyer": 2}}))
	check(e2 == {"ex_cd": 13, "ex_sp": 1}, "sortie 2 earns CD 4+3+4+2 = 13, SP 1: %s" % [e2])
	check(Research.research("ex_carbine") == "", "CARBINE REFIT researched")
	check(Research.balance("ex_cd") == 9 and Research.balance("ex_sp") == 7, "CD 29 - 20 = 9, SP 11 - 4 = 7: %d %d" % [Research.balance("ex_cd"), Research.balance("ex_sp")])
	check(Research.research("ex_carbine") == "RESEARCHED", "never twice")
	# the gun opened
	check(Pilots.has_unlock("tech:ex_carbine") and Pilots.has_unlock("tech:ex_field"), "tech:ex_field and tech:ex_carbine granted")
	check(not Research.item_locked("guns", "ex_t87_compact"), "the gun is open")
	check(LoadoutEditor.hand_items().has("gun:ex_t87_compact"), "the hangar offers it: %s" % [LoadoutEditor.hand_items()])
	check(String(Pilots.livery()["rifle"]) == "ex_t87_compact", "the saved livery keeps it now")
	check(not Research.style_locked("t94") and MechModel.style_for({}) == "t94", "the locked machine opens with it: %s" % MechModel.style_for({}))
	MechModel.style_default = was
	# the debrief, as main_debrief.gd calls it
	var m := FakeMain.new()
	m.hud.results = [[Net.my_slot, "TEST", true, 60]]
	Game.stats[Net.my_slot] = {"kills": 60.0, "destroyers": 4.0, "lasers": 1.0, "tanks": 50.0}
	Research.debrief(m)
	check(m.hud.debrief_lines.size() == 1 and String(m.hud.debrief_lines[0][0]) == "EXAMPLE R&D:  +23 CD  +3 SP", "debrief() line: %s" % [m.hud.debrief_lines])
	check(Research.balance("ex_cd") == 32 and Research.balance("ex_sp") == 10, "debrief paid in: %d %d" % [Research.balance("ex_cd"), Research.balance("ex_sp")])
	# a second file extends the tree (another mod's), a second tree spends the first one's currency
	var dir := Crash.test_path("rtrees")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f1 := FileAccess.open(dir.path_join("a_more.json"), FileAccess.WRITE)
	f1.store_string(JSON.stringify({"tree": "ex_rnd", "nodes": [{"id": "ex_more", "name": "MORE", "cost": {"ex_sp": 1}, "requires": ["ex_carbine"]}]}))
	f1.close()
	var f2 := FileAccess.open(dir.path_join("b_other.json"), FileAccess.WRITE)
	f2.store_string(JSON.stringify({"tree": "ex_other", "name": "OTHER", "order": 200, "nodes": [{"id": "ex_o1", "cost": {"ex_cd": 5, "nope": 1}}, {"id": "ex_o2", "cost": {"ex_cd": 5}, "requires": ["ghost"]}]}))
	f2.close()
	Research.load_dir(dir)
	check(Research.tree_ids() == ["ex_rnd", "ex_other"] and Research.layout("ex_rnd") == [["ex_field", 0], ["ex_carbine", 1], ["ex_more", 2]], "extended: %s %s" % [Research.tree_ids(), Research.layout("ex_rnd")])
	check(Research.state("ex_more") == "open" and Research.state("ex_o1") == "broken" and Research.state("ex_o2") == "broken", "an unknown currency / node can't be researched: %s %s" % [Research.state("ex_o1"), Research.state("ex_o2")])
	check(Research.lines({"ex_cd": 5, "ex_sp": 1}) == ["EXAMPLE R&D:  +5 CD  +1 SP"], "a shared currency on one debrief line: %s" % [Research.lines({"ex_cd": 5, "ex_sp": 1})])
	# saved on the account
	var j = JSON.parse_string(FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE))
	check(j is Dictionary and int(j["research"]["bal"]["ex_cd"]) == 32 and (j["unlocks"] as Dictionary).has("tech:ex_carbine"), "on the (test) account file %s" % Pilots.ACCOUNT_FILE)
	_end()


func _end() -> void:
	print("RESEARCHTEST %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit()
