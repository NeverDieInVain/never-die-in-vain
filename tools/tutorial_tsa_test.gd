extends Node
## NO TUTORIAL IN A TSA (GitHub issue 20): flies the tutorials headless with a machine picked and checks what's flown (tools/tutorial_tsa.sh
## starts it, each copy with a user folder of its own; it refuses to run on real saves).
##   --tt-pick=a10k | f15 | custom_a10 (a custom machine built on the A-10)   --tt-mission=<tutorial>, or another mission (the pick is flown)
##   --tt-role=solo | host | guest (co-op: each checks its own machine and what it draws of the other's; --tt-other=<the other's pick>)
## TUTTSA lines; "TUTTSA PASS" or "TUTTSA FAIL (n)" last.

const CUSTOM := "tt_a10"

var role := "solo"
var pick := "a10k"
var other := ""
var mission := "training"
var fails := 0
var told := false
var started := false


func _arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return d


func _ok(cond: bool, what: String) -> void:
	print("TUTTSA %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		fails += 1


func _end() -> void:
	print("TUTTSA %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _ready() -> void:
	if name != "TtProbe":  # (under the root, so it outlives the scene changes)
		var p = (get_script() as GDScript).new()
		p.name = "TtProbe"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	if not OS.get_user_data_dir().contains("tutorial_tsa"):
		print("TUTTSA FAIL refuses to run on real saves: %s" % OS.get_user_data_dir())
		get_tree().quit(2)
		return
	role = _arg("tt-role", role)
	pick = _id(_arg("tt-pick", pick))
	other = _id(_arg("tt-other"))
	mission = _arg("tt-mission", mission)
	Pilots.create("TEST " + role, "TEST", Chibi.default_look())
	Game.mission_id = mission
	Game.set_tsf_model(pick)
	_ok(MechModel.player_style() == pick, "picked %s: at the base it's %s" % [pick, MechModel.player_style()])
	if role == "solo":
		get_tree().change_scene_to_file("res://main.tscn")
	else:
		Net.lounge_msg.connect(func(slot: int, kind: String, data: Dictionary):  # (the lobby's part: IsoNet)
			if kind == "livery":
				Net.liveries[slot] = String(data.get("tsf", "")))
		get_tree().change_scene_to_file("res://menu.tscn")
	started = true
	_fly()


## "custom_a10": a custom machine whose base is the A-10, registered as Xinba's A-10C is (A10CAirframe).
func _id(s: String) -> String:
	if s != "custom_a10":
		return s
	if not TsfCustom.has(CUSTOM):
		var why := TsfCustom.register({"format": 1, "id": CUSTOM, "name": "TEST A-10", "base": "f4", "rig": {}})
		_ok(why == "", "the custom machine registered %s" % why)
		TsfCustom.reg[CUSTOM]["base"] = "a10k"
		TsfCustom.reg[CUSTOM]["rig"] = (MechModel.RIGS["a10k"] as Dictionary).duplicate(true)
	return CUSTOM


func _process(_dt: float) -> void:
	if not started or role == "solo" or not Net.online() or Net.in_sortie():
		return
	if not told and Net.roster.size() > 1:
		told = true
		await get_tree().create_timer(1.0).timeout
		Net.tell_tsf(Pilots.livery())
		if role == "host":
			while Net.liveries.size() < 2:
				await get_tree().process_frame
			await get_tree().create_timer(1.0).timeout
			if not Net.in_sortie():
				Net.begin()


func _until(f: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t0 > secs * 1000.0:
			return false
		await get_tree().physics_frame
	return true


func _fly() -> void:
	var up := func() -> bool:
		var s = get_tree().current_scene
		return s != null and s.has_method("my_tsf") and s.is_node_ready() and is_instance_valid(s.get("weapons")) and s.get("mission_t") > 0.5
	if not await _until(up, 150.0):
		_ok(false, "the mission never started")
		_end()
		return
	var m = get_tree().current_scene
	var p: PilotMech = m.player
	var w: Weapons = m.weapons
	var sim := Training.is_sim(mission)
	var want := MechModel.AI_STYLE if sim and MechModel.is_a10(pick) else pick
	_ok(Game.mission_id == mission and (m.training != null) == sim, "flying %s, a tutorial: %s" % [Game.mission_id, m.training != null])
	_ok(m.player_model.style_id() == want, "picked %s, flies %s (wanted %s)" % [pick, m.player_model.style_id(), want])
	var tsa := MechModel.is_a10(want)
	_ok(p.tsa_low == tsa and (w.a10 != null) == tsa, "a TSA's limits %s, its rotaries %s" % [p.tsa_low, w.a10 != null])
	if sim:
		var rot := (w.guns["pintles"] as Array).filter(func(g): return String(g.get("name", "")) == String(A10Guns.GUN["name"])).size()
		var f := Training.fit_for(mission)
		_ok(rot == 0 and w.pintle_load == String(f["pylons"]), "the pylons are the programme's: %s, %d guns, %d rotaries" % [w.pintle_load, (w.guns["pintles"] as Array).size(), rot])
	if role != "solo":
		var ok := false
		for k in m.remotes:
			var r = m.remotes[k]
			var rw := MechModel.AI_STYLE if sim and MechModel.is_a10(other) else other
			ok = true
			_ok(r.model.style_id() == rw and not (MechModel.is_a10(other) and A10Guns.watch.has(k)), "the other (slot %d) picked %s, told us %s, drawn as %s" % [k, other, Net.style_of(k), r.model.style_id()])
			_ok(Net.style_of(k) == other, "their pick came as it is: %s" % Net.style_of(k))
		_ok(ok, "the other player's machine is here")
		_ok(MechModel.wire_style().get_slice("~", 0) == pick, "still told as our pick: %s" % MechModel.wire_style())
	if sim:
		await _moves(m, p)
		m.restore_mech()  # (a lost machine comes back: the same one)
		_ok(m.player_model.style_id() == want, "restored: %s" % m.player_model.style_id())
	if role == "solo":
		get_tree().change_scene_to_file("res://scenes/chibi_lobby.tscn")  # (the base)
		await _until(func(): return get_tree().current_scene != null and not get_tree().current_scene.has_method("my_tsf"), 30.0)
		_ok(MechModel.style_default == pick and MechModel.player_style() == pick and MechModel.default_style() == pick, "back from it, mission still %s: the pick is %s" % [Game.mission_id, MechModel.player_style()])
		var cf := ConfigFile.new()
		cf.load(Game._settings_file)
		_ok(String(cf.get_value("display", "tsf_model_f4", "")) == pick, "saved: %s" % cf.get_value("display", "tsf_model_f4", ""))
	else:
		await get_tree().create_timer(4.0).timeout  # (the other end's checks)
	_end()


## The pivot, the spin and the four hard dashes, each asked for as the keys do, and in TUTORIAL 2 the steps that wait on them passing.
func _moves(m, p: PilotMech) -> void:
	var tr: Training = m.training
	var idle := func() -> bool: return p.pivot_t < 0.0 and p.hd_phase == HardDash.PHASE_NONE and p.hd_cd <= 0.0
	var steps := mission == "training_moves"
	var no := [p.vaults_refused, p.hd_refused]
	if steps:
		await _until(func(): return tr.order[tr.step] == "mv_pivot", 60.0)
	var n0 := p.pivot_count
	for i in 3:
		await _until(idle, 6.0)
		p.start_pivot(1.0)
		await _until(func(): return p.pivot_count > n0 + i, 4.0)
	_ok(p.pivot_count - n0 == 3, "three pivots: %d" % (p.pivot_count - n0))
	if steps:
		_ok(await _until(func(): return tr.order[tr.step] == "mv_spin", 15.0), "step after the pivots: %s" % tr.order[tr.step])
	await _until(idle, 6.0)
	var s0 := p.spin_count
	p.start_spin(1.0)
	_ok(await _until(func(): return p.spin_count > s0, 4.0), "a spin: %d" % (p.spin_count - s0))
	if steps:
		_ok(await _until(func(): return tr.order[tr.step] == "mv_dash", 15.0), "step after the spin: %s" % tr.order[tr.step])
	for k in [HardDash.K_FWD, HardDash.K_BACK, HardDash.K_LEFT, HardDash.K_RIGHT]:
		await _until(idle, 8.0)
		await _until(func(): return not p.overheated and p.heat < 30.0, 15.0)
		var d0 := p.hd_count
		p._hd_start(k)
		_ok(await _until(func(): return p.hd_count > d0, 3.0), "hard dash %s" % HardDash.NAMES[k])
	if steps:
		_ok(await _until(func(): return tr.order[tr.step] == "mv_vdash", 20.0), "step after the dashes: %s" % tr.order[tr.step])
	_ok(no == [p.vaults_refused, p.hd_refused], "none refused: %s -> %s" % [no, [p.vaults_refused, p.hd_refused]])
