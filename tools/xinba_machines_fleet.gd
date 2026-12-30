extends Node
## XINBA'S MOD, BUILT IN: every one of his 50 machine ids flown in a light debug scene, one process: on the legs with the triggers
## held, a leg jump, then low flight with boost. Checks the machine is the one asked for, on his classes and with his figures, and
## prints a marker per machine so an error in the log can be pinned to it. Run (tools/xinba_machines.sh fleet):
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/xinba_machines_fleet.tscn -- --xinba=on \
##       --debug-scene=gun_range_beta [--xb-only=j20,f47]
## XBFLEET PASS / FAIL last.

const X := "res://scripts/xinba/"
var fails: Array = []
var ids: Array = []
var n := -1
var t := 0.0
var scene_id := 0
var looked := false
var top := 0.0
var moved := 0.0
var last_pos := Vector3.ZERO
var shots := 0
var fired_on: Node


func check(ok: bool, what: String) -> void:
	if not ok:
		print("XBFLEET FAIL  %s: %s" % [ids[n] if n >= 0 else "-", what])
		fails.append("%s: %s" % [ids[n] if n >= 0 else "-", what])


func _ready() -> void:
	if name != "XbProbe":
		var p = (get_script() as GDScript).new()
		p.name = "XbProbe"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_physics_process(false)
	for r in JSON.parse_string(FileAccess.get_file_as_string("res://tools/xinba/parity_stats.json")):
		ids.append(r["id"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--xb-only="):
			ids = Array(a.get_slice("=", 1).split(","))
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "not a test account")
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	var h := get_node("/root/Xinba/XinbaResearch")
	h.account.sync_native()
	h.account._gates(true)
	Pilots.grant_unlock("tech:" + String(h.account.tech_ids.tsf.get("bmpt", "")), "test")  # (its node leaves the tree while another machine is missing)
	h.account.sync_native()
	_next()


func _next() -> void:
	set_physics_process(false)
	_let_go()
	n += 1
	if n >= ids.size():
		print("XBFLEET %d machines flown" % ids.size())
		print("XBFLEET %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
		get_tree().quit(0 if fails.is_empty() else 1)
		return
	print("XBFLEET == %s" % ids[n])
	var h := get_node("/root/Xinba/XinbaResearch")
	check(not h.account.locked(ids[n]), "locked")
	MechModel.style_default = ids[n]
	t = 0.0
	looked = false
	top = 0.0
	moved = 0.0
	shots = 0
	scene_id = get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file("res://main.tscn")
	set_physics_process(true)


func _let_go() -> void:
	for a in ["fire_l", "fire_r", "jump"]:
		Input.action_release(a)


func _hold(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _is(o, path: String) -> bool:
	return is_instance_valid(o) and o.get_script() != null and o.get_script().resource_path == X + path


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if m == null or m.get_instance_id() == scene_id or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")) or not is_instance_valid(m.get("shield")):
		return
	t += dt
	var p = m.player
	if t < 1.0:
		last_pos = p.pos
		return
	if not looked:
		looked = true
		_look(m)
	p.auto = {"w": 1.0}
	_hold("fire_l", fmod(t, 2.5) < 2.0)
	_hold("fire_r", fmod(t, 2.5) < 2.0)
	if t > 4.0 and t < 5.5:
		p.auto["jump"] = true
	elif t >= 5.5:
		p.auto = {"w": 1.0, "noe": true, "boost": t > 7.0, "turn": 0.15 if t > 8.0 else 0.0}
	top = maxf(top, Vector2(p.vel.x, p.vel.z).length())
	moved += p.pos.distance_to(last_pos)
	last_pos = p.pos
	if t > 9.0:
		_after(m)
		_next()


func _look(m: Node) -> void:
	var h := get_node("/root/Xinba/XinbaResearch")
	var id: String = ids[n]
	check(m.my_tsf() == id, "the sortie asked for %s" % m.my_tsf())
	check(m.player_model.style_id() == id, "it flies as %s" % m.player_model.style_id())
	check(_is(m.player, "performance/Tuning.gd"), "not his flight class")
	check(m.player._abm_id == id, "his flight figures are for '%s'" % m.player._abm_id)
	check(_is(m.weapons, "research/PodKeys.gd") and m.weapons.xb_pilot == h, "not his weapons class")
	check(_is(m.swarm, "research/Xb_swarm.gd") and m.swarm.xb_bonus == h.attack_bonus, "not his BETA class, or not bound")
	check(_is(m.lasers, "performance/PlayerLaser.gd") and _is(m.shield, "performance/Shield.gd"), "not his lasers or shield")
	m.weapons.fired.connect(func(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null, _g = null, _h = null): shots += 1)


func _after(m: Node) -> void:
	check(m.player.alive, "died")
	check(m.player_model.style_id() == ids[n] and m.player._abm_id == ids[n], "changed machine in flight")
	check(moved > 50.0 and top > 50.0, "hardly moved: %.0f m, %.0f m/s" % [moved, top])
	print("XBFLEET ok-line %s: moved %.0f m, top %.0f km/h, %d shots, shield %s bound %s, kills %s" % [ids[n], moved, top * 3.6, shots, m.shield.fitted(), m.shield.xb_bound, Game.stats.get(Net.my_slot, {}).get("kills", 0)])
