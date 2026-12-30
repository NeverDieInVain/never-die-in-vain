extends Node
## XINBA'S MOD, BUILT IN: the J-8 slice's check (scripts/xinba/xinba_content.gd). Test saves only. XINBATEST PASS / FAIL. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/xinba_check.tscn -- --xinba=on      (his content, prices, saves)
##   godot --headless --audio-driver Dummy --path . res://tools/xinba_check.tscn -- --xinba=off     (the game as it was)

const TOP := "res://xinba/"
const BOOM := "res://audio/sfx/slug120b_1.wav"
var fails: Array = []
var finished := false  # (a script error stops a check half-way without a FAIL)


func check(ok: bool, what: String) -> void:
	print("XINBATEST %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func read(p: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(TOP + p))


func _ready() -> void:
	await get_tree().process_frame
	if "--xinba=on" in OS.get_cmdline_user_args():
		await _on()
	else:
		finished = true
		check(Research.tree_ids().is_empty() and Research.currencies.is_empty(), "off: no trees, no currencies")
		check(not TsfCustom.has("j8") and not Equipment.has("guns", "type82"), "off: no J-8, no Type 82")
		check(not Research.style_locked("f15") and not Research.style_locked("t94") and not Research.item_locked("guns", "amws21"), "off: our own machines and guns stay open")
		check(XinbaContent.file(BOOM) == BOOM, "off: the game's own 120 mm sound")
		check(Mods.patches.is_empty() and Mods.mp_key() == "", "off: no patches, the multiplayer key is the plain game's")
	check(finished, "ran to the end")
	print("XINBATEST %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)


func _on() -> void:
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account: %s" % Pilots.ACCOUNT_FILE)
	check(Research.tree_ids() == ["xb_tsf", "xb_guns", "xb_racks"], "his three trees, in his order: %s" % [Research.tree_ids()])
	# every node as his files have it
	var n := 0
	var wrong: Array = []
	for f in ["xb_10_tsf", "xb_20_guns", "xb_30_racks"]:
		for nd: Dictionary in read("data/research/%s.json" % f)["nodes"]:
			n += 1
			var got := Research.node(nd["id"])
			var same: bool = not got.is_empty() and got["cost"].size() == nd["cost"].size() and nd["cost"].keys().all(func(c): return int(got["cost"].get(c, -1)) == int(nd["cost"][c]))
			if not same or got["requires"] != nd["requires"] or not String(got["broken"]) in ["", "xb_rank"]:
				wrong.append("%s %s" % [nd["id"], got])
	check(n == 66 and wrong.is_empty(), "66 nodes, each with his price and what it needs: %d, wrong %s" % [n, wrong])
	# every machine: registered, its model read, its stats his
	var ids := Array(DirAccess.get_directories_at(TOP + "tsf"))
	check(ids.size() == 46, "46 machine folders: %d" % ids.size())
	var bad: Array = []
	for id: String in ids:
		if not FileAccess.file_exists(TOP + "tsf/%s/tsf.json" % id):
			continue
		if not TsfCustom.has(id):
			bad.append(id + " not registered")
			continue
		if TsfCustom.parts_of(id).is_empty() and id != "a10c":  # (the A-10C is drawn on our A-10's model: A10CAirframe.gd)
			bad.append(id + " no model")
		var mo := MechModel.new(Color.WHITE, Color.BLACK, false, {}, 4, id)
		if mo.style_id() != id or mo.find_children("*", "MeshInstance3D", true, false).size() < 10:
			bad.append("%s builds as %s" % [id, mo.style_id()])
		mo.free()
	check(bad.is_empty(), "each registered, its model reads: %s" % [bad])
	bad = []  # (tools/xinba/parity_stats.json: the final figures Codex worked out from the mod on 0.7.12's rules, on its own)
	var want: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/xinba/parity_stats.json"))
	var figures := 0
	for r: Dictionary in want:
		for b: String in ["armour", "move", "flight"]:
			var got: Dictionary = TsfStats.armour_of(r["id"]) if b == "armour" else (TsfStats.move_of(r["id"]) if b == "move" else TsfStats.flight_of(r["id"]))
			for k: String in r[b]:
				figures += 1
				if absf(float(got.get(k, -99)) - float(r[b][k])) > 0.00001:
					bad.append("%s %s %s: %s, his %s" % [r["id"], b, k, got.get(k), r[b][k]])
	check(want.size() == 50 and bad.is_empty(), "50 machines, %d armour, movement and drag figures as in his mod: %s" % [figures, bad])
	# every gun and rack
	bad = []
	for f in DirAccess.get_files_at(TOP + "data/equipment/guns"):
		var id := f.get_basename()
		var g := Equipment.gun(id)
		if not Equipment.has("guns", id):
			bad.append(id + " missing")
			continue
		var sc = load(String(g["model"]))
		var tex := 0
		if sc is PackedScene:
			var nd: Node = sc.instantiate()
			for mi: MeshInstance3D in nd.find_children("*", "MeshInstance3D", true, false) + ([nd] if nd is MeshInstance3D else []):
				for k in mi.mesh.get_surface_count():
					var mt = mi.get_active_material(k)
					tex += int(mt is BaseMaterial3D and mt.albedo_texture != null)
			nd.free()
		if tex == 0 and id != "amws120":  # (his amws120 has no texture)
			bad.append(id + " untextured")
	for f in DirAccess.get_files_at(TOP + "data/equipment/racks"):
		if not Equipment.has("racks", f.get_basename()):
			bad.append(f + " missing")
	check(bad.is_empty(), "13 guns with their models and textures, 7 racks: %s" % [bad])
	var t82: Dictionary = Equipment.gun("type82").get("stats", {})
	check(is_equal_approx(float(t82.get("rate", 0)), 15.0) and is_equal_approx(float(t82.get("dmg", 0)), 2.0), "Type 82: 15 rounds a second, damage 2")
	check(is_equal_approx(float(Equipment.gun("type87v3").get("stats", {}).get("dmg", 0)), 1.67), "his patch to our Type 87 is on")
	check(XinbaContent.file(BOOM) == "res://xinba/audio/sfx/slug120b_1.wav" and load(XinbaContent.file(BOOM)) is AudioStream, "his 120 mm sound, and it loads")
	# what counts as a sortie, and so pays: a mission does, a range or a test scene doesn't
	var rules = load("res://scripts/xinba/research/Pilot.gd")
	for id: String in ["debug_gun_range_beta", "debug_play_line_cull", "training"]:  # (a test scene's mission is "debug_" + its id: DebugScenes)
		check(not rules._xb_report_mission({"id": id, "name": "X"}), "%s doesn't pay" % id)
	check(rules._xb_report_mission({"id": "line_cull", "name": "CULLING OPERATION: THE LINE"}), "line_cull pays")
	# locks, as his mod has them
	check(not Research.style_locked("j8") and not Research.style_locked("f4"), "J-8 and the F-4 are free")
	check(Research.style_locked("j8f") and Research.style_locked("j9") and Research.item_locked("guns", "type82"), "J-8F, J-9 and Type 82 are locked")
	check(Research.style_locked("f15") and Research.style_locked("t94") and Research.item_locked("guns", "amws21"), "his locks on our F-15J, Type-94 and AMWS-21")
	# buying
	check(Research.research("xb_tsf_j8f") != "", "J-8F: refused with 0 SL")
	Research._set_bal("xb_sl", 2249)
	check(Research.research("xb_tsf_j8f") != "" and Research.balance("xb_sl") == 2249, "J-8F: refused one SL short, nothing taken")
	Research._set_bal("xb_sl", 2250)
	check(Research.research("xb_tsf_j8f") == "" and Research.balance("xb_sl") == 0 and not Research.style_locked("j8f"), "J-8F: bought at 2250 SL, open")
	Research._set_bal("xb_sl", 9000)
	check(Research.research("xb_tsf_j8f") != "" and Research.balance("xb_sl") == 9000, "J-8F: not sold twice")
	check(Research.research("xb_tsf_j9") == "" and Research.research("xb_gun_type82") == "" and Research.balance("xb_sl") == 9000 - 3250 - 250, "J-9 and Type 82 bought: %d SL left" % Research.balance("xb_sl"))
	check(LoadoutEditor.hand_items().has("gun:type82"), "the hangar offers the Type 82")
	# a sortie's pay
	var e := Research.earnings({"mission": "seawall", "outcome": "victory", "grade": "A", "kills": 14, "k": {"warrior": 5, "tank": 2, "grappler": 1, "destroyer": 1, "fort": 1, "laser": 1, "heavy_laser": 1}})
	check(int(e.get("xb_sl", 0)) == 60 and int(e.get("xb_ge", 0)) == 7, "a sortie pays 50 + 10 SL and 7 GE: %s" % [e])
	# a modded player's account, read and saved again: nothing of his lost
	var old := {"sorties": 12, "unlocks": {"tech:xb_tsf_j9": {"at": 1, "from": "research"}, "tech:xb_tsf_su27": {"at": 1, "from": "research"}},
		"research": {"bal": {"xb_sl": 4321, "xb_ge": 65}}, "xinba_j8_tree": true,
		"xinba_400": {"version": 2, "en": true, "count": 12, "silverTenths": 4, "premium": 7, "air_slots": {"j9": 2}, "parts": {"j9": {"speed": [2, 2]}},
			"gun_slots": {}, "gun_parts": {}, "last": {}, "recent": ["a"], "j20_blades": true}}
	var f := FileAccess.open(Pilots.ACCOUNT_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	Pilots.load_saves()
	check(Research.balance("xb_sl") == 4321 and Research.balance("xb_ge") == 65 and not Research.style_locked("j9") and Research.style_locked("j8f"), "a modded account: his balances and unlocks are there")
	get_node("/root/Xinba").start()  # (what a restart of the game does)
	await get_tree().process_frame
	var xp := get_node("/root/Xinba/XinbaResearch")
	check(xp.started and is_instance_valid(xp.board), "his controllers run: research and board")
	var ac = xp.account
	check(ac.native and ac.level("j9", "speed") == 2 and ac.slots("j9") == 2 and ac.remaining() == 7 and int(ac.data.silver) == 4321, "his ledger reads it: J-9's 2 speed parts, 7 premium sorties, balances")
	Pilots.save_account()
	var back: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE))
	var kept: Array = ["xinba_400", "xinba_j8_tree", "research", "unlocks"].filter(func(k): return JSON.stringify(back.get(k), "", true) != JSON.stringify(JSON.parse_string(JSON.stringify(old[k])), "", true))
	check(kept.is_empty(), "saved again: upgrades, abilities and unlocks unchanged %s" % [kept])
	# his ledger's own purchases: an upgrade (50 GE), refused when short; then a sortie settled once
	check(ac.part("j9", "armor", "buy") and int(ac.data.gold) == 15 and Research.balance("xb_ge") == 15 and ac.slots("j9") == 3, "an upgrade bought for 50 GE, on the game's own balance")
	check(not ac.part("j9", "armor", "buy") and int(ac.data.gold) == 15, "the next refused at 15 GE")
	check(is_equal_approx(ac.factor("j9", "armor"), 1.05), "one armour part: x1.05")
	ac.begin_sortie()
	Research.pay({"xb_sl": 60, "xb_ge": 7})
	var row := [1, "TEST", true, 14, 0, 0, 0, 0, "", 0, 0, 1]
	var paid: bool = ac.settle([row], 1, "tok1", [5, 2, 1, 1, 1, 1, 1], true)
	# 60 SL = 50 for finishing + 10 for kills; premium: 10.0 x1.5 = 15.0, his 200 for coming home alive x2 = 400; 0.4 carried over
	check(paid and Research.balance("xb_sl") == 4321 + 415 and int(ac.data.silverTenths) == 4 and Research.balance("xb_ge") == 22 and ac.remaining() == 6, "a premium sortie settled: +415 SL, +7 GE, 6 premium left: %s" % [ac.data.last])
	check(not ac.settle([row], 1, "tok1", [], true) and Research.balance("xb_sl") == 4736, "not settled twice")
	check(Mods.mp_key() != "", "a multiplayer key of its own: only games with it on join each other")
	finished = true
