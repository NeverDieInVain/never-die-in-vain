extends Node
## XINBA'S MOD, BUILT IN: a real sortie with it on, everything of his unlocked on a test account. Checks that the sortie's machine,
## weapons, BETA, lasers and shield are his classes and that his controllers have bound them, holds the triggers, and reports. Run:
##   godot --headless --audio-driver Dummy --path . res://tools/xinba_sortie.tscn -- --xinba=on --debug-scene=play_seawall \
##       --xb-tsf=su47e [--xb-guns=type82,a97] [--xb-racks=xb_p100] [--xb-secs=20]
## XBSORTIE PASS / FAIL last. (tools/xinba_sorties.sh runs a set of them.)

const X := "res://scripts/xinba/"
var fails: Array = []
var t := 0.0
var secs := 20.0
var tsf := "su47e"
var guns: PackedStringArray = []
var held := 0
var looked := false
var begun := false


func _arg(n: String, dflt: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return dflt


func check(ok: bool, what: String) -> void:
	print("XBSORTIE %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _ready() -> void:
	if get_tree().current_scene == self or get_parent() != get_tree().root or name != "XbProbe":
		var p = (get_script() as GDScript).new()
		p.name = "XbProbe"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	secs = float(_arg("xb-secs", "20"))
	tsf = _arg("xb-tsf", "su47e")
	guns = _arg("xb-guns", "").split(",", false)
	await get_tree().process_frame
	if _arg("xb-bench", "") != "" and not XinbaContent.on():  # (tools/xinba_speed.py: the plain game's side of a pair)
		get_tree().change_scene_to_file("res://main.tscn")
		queue_free()
		return
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	Pilots.grant_unlock("tech:xb_tsf_bmpt", "test")  # (in the tree only once all the others are owned)
	get_node("/root/Xinba").start()  # (as after a restart)
	await get_tree().process_frame
	var h := _host()
	check(h != null and h.started, "his research controller runs")
	h.account.sync_native()
	h.account._gates(true)
	check(not h.account.locked(tsf), "%s is unlocked" % tsf)
	MechModel.style_default = tsf
	get_tree().change_scene_to_file("res://main.tscn")
	if _arg("xb-bench", "") != "":  # (only the machine: the benchmark flies it)
		queue_free()
		return
	begun = true


func _host() -> Node:
	return get_node_or_null("/root/Xinba/XinbaResearch")


func _is(o, path: String) -> bool:
	return is_instance_valid(o) and o.get_script() != null and o.get_script().resource_path == X + path


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if not begun or m == null or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")):
		return
	t += dt
	if t > 3.0 and not looked:
		looked = true
		_look(m)
	if t > 4.0:
		held += 1  # (the triggers: held 2 s, let go 0.5 s)
		for a in ["fire_l", "fire_r"]:
			if InputMap.has_action(a):
				if held % 150 < 120:
					Input.action_press(a)
				else:
					Input.action_release(a)
	if t > secs:
		set_physics_process(false)
		if _arg("xb-dump", "") != "":
			_dump(m, _arg("xb-dump", ""))
		if _arg("xb-cost", "") != "":
			_cost(m)
		_done(m)


## --xb-dump=<file>: every value of the sun, the sky and air, the view and the world's shader materials now (his lighting, two ways).
func _dump(m: Node, file: String) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	for pair: Array in [["sun", m.sun], ["env", m.env], ["vp", m.world_vp]]:
		for p: Dictionary in (pair[1] as Object).get_property_list():
			if p.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_COLOR, TYPE_BASIS]:
				f.store_line("%s %s %s" % [pair[0], p.name, pair[1].get(p.name)])
	var seen := {}
	for mi: MeshInstance3D in m.world_vp.find_children("*", "MeshInstance3D", true, false):
		var mat = mi.get_active_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null
		if mat is ShaderMaterial and mat.shader != null and not seen.has(mat):
			seen[mat] = true
			for u: Dictionary in mat.shader.get_shader_uniform_list():
				var v = mat.get_shader_parameter(u.name)
				if typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR3, TYPE_COLOR]:
					f.store_line("mat %s %s %s" % [mat.shader.resource_path.get_file(), u.name, v])


## --xb-cost=1: what each of his own per-frame steps takes, us a call (called 300 times here and now, on top of the frame's own).
func _cost(m: Node) -> void:
	var h := _host()
	var sp = h.get_node("SpecialWeapons")
	var pm = m.player_model
	var w = m.weapons
	var hud = m.hud
	var dt := 1.0 / 60.0
	var steps := {
		"P _guard": func(): h._guard(),
		"P original_paint.update": func(): h.original_paint.update(h, m),
		"P hulls.update": func(): h.hulls.update(pm),
		"P quad.guns.instrument": func(): h.quad.guns.instrument(m, h, hud),
		"P hulls._apply": func(): h.hulls._apply(pm, true),
		"P detail_paint.apply_model": func(): h.detail_paint.apply_model(h, pm),
		"P bmpt.active, mounted": func(): return h.bmpt.active(pm) or h.bmpt.T4.mounted(pm),
		"P quad.update": func(): h.quad.update(m, dt),
		"P range_filter.observe": func(): h.range_filter.observe(m),
		"T attack_bonus.tick": func(): h.attack_bonus.tick(m, dt),
		"T tally": func(): h.tally.start(h, m); h.tally.tick(sp.coop),
		"T weapons.xb_fit": func(): w.xb_fit(),
		"T rack_ui.tick": func(): h.rack_ui.tick(m),
		"T handgear.finish": func(): h.handgear.finish(h, m, w),
		"T fit.sync": func(): h.fit.sync(h, m, w),
		"T handgear.prepare": func(): h.handgear.prepare(h, m, w, dt),
		"T quad.physics": func(): h.quad.physics(m, dt),
		"T center_jet.tick": func(): h.center_jet.tick(m, sp.coop, dt),
		"T recovery.tick": func(): h.recovery.tick(m, dt, sp.coop, true),
	}
	for n in get_tree().root.find_children("*", "", true, false):
		var g = n.get_script()
		if n == h or n == self or g == null or not String(g.resource_path).begins_with(X):
			continue
		var nm := "%s %s" % [String(g.resource_path).get_file(), n.name]
		if n.is_processing() and n.has_method("_process"):
			steps["P node " + nm] = func(): n._process(dt)
		if n.is_physics_processing() and n.has_method("_physics_process") and n != m.player and not n.is_class("CharacterBody3D"):
			steps["T node " + nm] = func(): n._physics_process(dt)
	var out: Array = []
	for k: String in steps:
		var c: Callable = steps[k]
		c.call()
		var t0 := Time.get_ticks_usec()
		for i in 300:
			c.call()
		out.append([(Time.get_ticks_usec() - t0) / 300.0, k])
	out.sort_custom(func(a, b): return a[0] > b[0])
	for r in out:
		if r[0] >= 1.0:
			print("XBCOST %7.1f us  %s" % r)
	print("XBCOST his steps: %.0f us" % out.reduce(func(s, r): return s + r[0], 0.0))


func _look(m: Node) -> void:
	var h := _host()
	var p = m.player
	check(_is(p, "performance/Tuning.gd"), "the player's machine is Tuning")
	check(m.player_model.style_id() == tsf, "it flies the %s (%s)" % [tsf, m.player_model.style_id()])
	check(_is(m.weapons, "research/PodKeys.gd") and m.weapons.xb_pilot == h, "the weapons are PodKeys")
	check(_is(m.swarm, "research/Xb_swarm.gd") and m.swarm.xb_bonus == h.attack_bonus, "the BETA are Xb_swarm, with his attack bonus")
	check(_is(m.lasers, "performance/PlayerLaser.gd"), "the lasers are PlayerLaser (bound: %s)" % m.lasers.xb_bound)
	check(_is(m.shield, "performance/Shield.gd"), "the shield is Shield (bound: %s)" % m.shield.xb_bound)
	for n in ["SpecialWeapons", "J20Link", "J20Net", "WingFit", "TacInput", "TacOrders", "Cocoon", "Foil", "SovietRack"]:
		check(h.get_node_or_null(n) != null, "%s runs" % n)
	var bonus: bool = not h.attack_bonus.gains.is_empty() or not h.attack_bonus.melee.is_empty()  # (nobody with one, e.g. the BMPT alone: never bound, AttackBonus.tick)
	var forts := 0
	for f in m.find_children("*", "", true, false):
		if f is FortClass or f is HeavyLaser:
			forts += 1
			check((_is(f, "research/Xb_fort_class.gd") or _is(f, "research/Xb_heavy_laser.gd")) and (f.xb_bonus == h.attack_bonus or not bonus), "%s is his%s" % [f.name, ", bound" if bonus else ""])
			if forts >= 3:
				break
	print("XBSORTIE speed figures: ", p.get("_abm") if p.get("_abm") != null else "(none)")


func _done(m: Node) -> void:
	var w = m.weapons
	print("XBSORTIE at %.0f s: alive %s, stats %s" % [t, m.player.alive, Game.stats.get(Net.my_slot, {})])
	check(is_instance_valid(w), "the weapons are still there")
	print("XBSORTIE %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)
