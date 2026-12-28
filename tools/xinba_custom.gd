extends Node
## XINBA'S MOD, BUILT IN: a custom mission flown from the menu's page with his mod on, headless, on a test account:
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/xinba_custom.tscn -- --xinba=on
## The page's own FLY MISSION, his machine and guns in it, the triggers held 20 s, and back to the menu. XBCUSTOM PASS / FAIL last.

const X := "res://scripts/xinba/"
const PLAN := "res://data/ndiv_quick_contact.json"
var fails: Array = []


func check(ok: bool, what: String) -> void:
	print("XBCUSTOM %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _ready() -> void:
	if name != "XbCustom":  # (over scene changes: a child of the root)
		var p = (get_script() as GDScript).new()
		p.name = "XbCustom"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	if not Pilots.has_pilot():
		Pilots.create("Test Pilot", "TEST", {})
	Pilots.grant_unlock("test:none", "test")
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	var h = get_node("/root/Xinba/XinbaResearch")
	for cat: String in ["tsf", "guns"]:
		for k: String in h.account.tech_ids[cat]:
			Pilots.grant_unlock("tech:" + String(h.account.tech_ids[cat][k]), "test")
	h.account.sync_native()
	h.account._gates(true)
	Pilots.set_livery({"rifle": "type82", "rifle_l": "type82", "pintle": "t87"})
	Pilots._slots_test = true  # (or the menu goes straight into a mission: a run with arguments)
	get_tree().change_scene_to_file("res://menu.tscn")
	await get_tree().scene_changed
	for i in 60:
		await get_tree().process_frame
	var page = get_tree().current_scene.get_node("CustomMissions")
	page.select(PLAN)
	check(page.fly != null and not page.launch.disabled, "the plan is read: %s" % page.details.text.replace("\n", " / "))
	page.start(true)
	var m = null
	for i in 60 * 120:
		await get_tree().physics_frame
		m = get_tree().current_scene
		if m != null and m.scene_file_path == "res://custom_mission.tscn":
			if m.is_node_ready() and is_instance_valid(m.get("weapons")) and is_instance_valid(m.get("shield")) and m.get("director") != null:
				break
	check(m != null and m.get("director") != null, "the custom mission loads")
	if m == null or m.get("director") == null:
		_done()
		return
	for i in 180:
		await get_tree().physics_frame
	for w: Array in [[m.weapons, "weapons"], [m.swarm, "BETA"], [m.shield, "shield"]]:
		check(String(w[0].get_script().resource_path).begins_with(X), "the %s are his: %s" % [w[1], w[0].get_script().resource_path])
	print("XBCUSTOM flies %s with %s, status %s" % [m.player_model.style_id(), m.player_model.livery.rifle, m.director.status])
	m.player.invuln = true
	var was: int = m.weapons.guns.arms[1].left
	Input.action_press("fire_r")
	for i in 60 * 20:
		await get_tree().physics_frame
	Input.action_release("fire_r")
	check(int(m.weapons.guns.arms[1].left) != was, "it fires: %d -> %d" % [was, m.weapons.guns.arms[1].left])
	check(is_instance_valid(m) and m.director.status in ["running", "passed", "failed", "complete", "finished"], "the mission runs its course: %s" % m.director.status)
	get_tree().change_scene_to_file("res://menu.tscn")
	await get_tree().scene_changed
	for i in 30:
		await get_tree().process_frame
	check(get_tree().current_scene.scene_file_path == "res://menu.tscn", "back at the menu")
	_done()


func _done() -> void:
	print("XBCUSTOM " + ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)
