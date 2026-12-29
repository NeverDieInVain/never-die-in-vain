extends Node
## A MOD'S OWN MISSIONS' check (scripts/mods.gd "--- a mod's own missions ---"): the example's mission board tab and main menu entry,
## the lists they show, the multiplayer key without the mission files, and "missions" that can't be used. The board itself, drawn:
## --board-reveal-test=<dir> with --mods=example_big_beta. Prints MODMISSIONS PASS / FAIL. Run (headless):
##   godot --headless --audio-driver Dummy --path . res://tools/mod_missions_check.tscn -- --mods-dir=<repo>/mods_example --mods=example_big_beta,example_beta_class

const Ops := preload("res://scripts/custom_missions/variant.gd")
const ID := "example_big_beta"
const OWN := "res://data/operations/example_big_beta.json"

var fails: Array = []


func check(ok: bool, what: String) -> void:
	print("MODMISSIONS %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _bad(v: Variant) -> Array:
	var m := {"id": "bad", "set_bad": [], "missions": {}}
	Mods._read_missions(m, v)
	return [m["set_bad"].size(), m["missions"]]


func _ready() -> void:
	check(Mods.active.size() == 2 and Mods.mission_tabs.size() == 1 and Mods.mission_tabs[0]["id"] == ID and Mods.mission_tabs[0]["menu"], "two mods loaded, one with a tab: %s" % [Mods.mission_tabs])
	check(Ops.shelves(ID) == [["BIG BETA", [OWN]]], "its list has its own mission only: %s" % [Ops.shelves(ID)])
	check(Ops.shelves()[1][1].size() == 2, "the whole list still has both mods': %s" % [Ops.shelves()[1]])
	check(Ops.check(Ops.load_doc(OWN)) == "", "the mission can be flown")
	# --- the multiplayer key ---
	check(not Array(Mods.data_files()).any(func(f): return String(f).begins_with("data/operations/")), "mission files aren't in the key: %s" % [Mods.data_files()])
	check(Mods.mp_key() != "", "the mods' new BETA still are: '%s'" % Mods.mp_key())
	# --- "missions" that can't be used ---
	for v in ["words", {"menu": true}, {"tab": 3}, {"tab": " "}, {"tab": "X", "menu": "yes"}, {"tab": "A NAME THAT IS FAR TOO LONG"}]:
		check(_bad(v) == [1, {}], "left out, with a reason: %s" % [v])
	check(_bad({}) == [0, {}] and _bad({"tab": " NORTH "}) == [0, {"tab": "NORTH", "menu": false}], "none, and one with no \"menu\"")
	# --- too many, and one with no missions ---
	var was := Mods.active.duplicate()
	var plain: Dictionary = {"id": "plain", "file": "", "missions": {"tab": "PLAIN", "menu": false}}
	Mods._files_cache[""] = [FileAccess.get_modified_time(""), PackedStringArray(["data/x.json"])]
	Mods.active.append(plain)
	for i in Mods.MISSION_TABS_MAX:
		var p := "none_%d" % i
		Mods._files_cache[p] = [FileAccess.get_modified_time(p), PackedStringArray(["data/operations/%s.json" % p])]
		Mods.active.append({"id": p, "file": p, "missions": {"tab": p, "menu": false}})
	Mods._mission_tabs_setup()
	check(Mods.mission_tabs.map(func(t): return t["id"]) == [ID, "none_0", "none_1"] and Mods.problems.has("plain") and Mods.problems.has("none_2"), "three tabs at most, the rest told why: %s" % [Mods.problems])
	Mods.active = was
	Mods._mission_tabs_setup()
	# --- the main menu ---
	Pilots._slots_test = true  # (a test run's menu flies a mission straight away: not this one)
	var menu = load("res://menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	var b := menu.find_child("mod_" + ID, true, false) as Button
	check(b != null and b.text == "BIG BETA", "the main menu has its entry")
	if b != null:
		var ops = menu.get_node("GameOperations")
		var listed := func() -> Array: return ops.pages[ops.FILES].find_children("*", "Button", true, false).filter(func(x): return not x.is_queued_for_deletion()).map(func(x): return x.text)
		b.pressed.emit()
		await get_tree().process_frame
		var l: Array = listed.call()
		check(menu._page == ops.FILES and l.size() == 2, "it opens its missions alone, and BACK: %s" % [l])
		menu.get_node("CustomMissions").open()
		await get_tree().process_frame
		check(listed.call().size() > 4, "CUSTOM MISSIONS has them all: %d buttons" % listed.call().size())
	print("MODMISSIONS %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit()
