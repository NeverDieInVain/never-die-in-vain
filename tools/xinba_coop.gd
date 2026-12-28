extends Node
## XINBA'S MOD, BUILT IN: CO-OP, the tactical orders, wingmen, recovery and the end of a sortie, flown for real and headless by one copy
## (solo) or two on this machine (tools/xinba_coop.sh starts them, each with a user folder of its own). It never calls his functions to
## make something happen: keys, clicks and the game's own mission do; it reads his state and says what it saw.
##   --xc-role=host|guest|solo  --xc-tsf=j20  --xc-gun=rail99  --xc-rack=pod16  --xc-pintle=dualsword  --xc-do=fire,rack,swords,tac,leave,wait
## XCOOP lines; XCOOP SUMMARY {json} last.

var role := "solo"
var tsf := ""
var acts: PackedStringArray = []
var t := 0.0
var begun := false
var off := false
var sum := {"active": false, "members": {}, "fails": []}
var before := {}
var lt := 0.0
var step := 0
var step_t := 0.0
var done_seen := false
var tac_i := 0
var tac_t := 0.0
var tac_log: Array = []


func _arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return d


func say(s: String) -> void:
	print("XCOOP %s %.1f  %s" % [role, t, s])


func check(ok: bool, what: String) -> void:
	say("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		sum.fails.append(what)


func h() -> Node:
	return get_node_or_null("/root/Xinba/XinbaResearch")


func _ready() -> void:
	if name != "XcProbe":
		var p = (get_script() as GDScript).new()
		p.name = "XcProbe"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -20000  # (before his controllers read the frame)
	role = _arg("xc-role", "solo")
	tsf = _arg("xc-tsf", "")
	acts = _arg("xc-do", "wait").split(",", false)
	off = not "--xinba=on" in OS.get_cmdline_user_args()
	get_tree().root.size = Vector2i(1600, 900)  # (headless: the window starts too small for the map)
	await get_tree().process_frame
	if not OS.get_user_data_dir().contains("xinba_coop") or Pilots.ACCOUNT_FILE == "user://account.json":
		print("XCOOP FAIL refuses to run on real saves: %s" % OS.get_user_data_dir())
		get_tree().quit(2)
		return
	if not off:
		for tid: String in Research.tree_ids():
			for nd: String in Research.trees[tid]["nodes"]:
				Pilots.grant_unlock("tech:" + nd, "test")
	Pilots.create("TEST " + role, "TEST", Chibi.default_look())
	if not off:
		if _arg("xc-wing") != "":
			_wingfit()
		get_node("/root/Xinba").start()
		await get_tree().process_frame
		var ac = h().account
		ac.sync_native()
		ac._gates(true)
		if tsf == "j20" or tsf == "f47":  # (his own purchases, on the test account)
			Research._set_bal("xb_ge", 1000)
			ac.sync_native()
			if tsf == "j20":
				check(ac.buy_j20_blades(), "the four blades bought")
			else:
				check(ac.fit_formation(true, true), "the formation bought and fitted")
		if _arg("xc-ammo") != "":
			check(h().ammunition.choose(_arg("xc-ammo")), "120 mm: %s" % _arg("xc-ammo"))
	var liv: Dictionary = Pilots.livery().duplicate(true)
	for k in ["gun", "rack", "pintle"]:
		var v := _arg("xc-" + k)
		if v != "":
			liv["rifle" if k == "gun" else k] = v
			if k == "gun":
				liv["rifle_l"] = v
	if tsf != "":
		liv["style"] = tsf
		MechModel.style_default = tsf
	Pilots.set_livery(liv)
	say("fit asked %s, kept %s" % [liv, Pilots.livery()])
	if not off:
		before = _money()
	if role != "solo":  # (the lobby's part, IsoNet._on_msg: the others' machine and guns, for the mission)
		Net.lounge_msg.connect(func(slot: int, kind: String, data: Dictionary):
			if kind == "livery":
				Net.liveries[slot] = String(data.get("tsf", "")))
	get_tree().change_scene_to_file("res://main.tscn" if role == "solo" else "res://menu.tscn")
	begun = true


func _wingfit() -> void:
	const FILE := "user://Xinba_WingFit_0711.json"
	check(not FileAccess.file_exists(FILE), "no wing fit file before (user folder %s)" % OS.get_user_data_dir())
	var want := _arg("xc-wing").split(":")
	var o := {}
	for r in PilotGen.ensure():
		o[str(PilotGen.roster().get("seed", 0)) + "/" + String(r["id"])] = {"frame": want[0], "gun": want[1], "rack": want[2]}
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(o))
	f.close()
	say("wing fits for %d pilots: %s" % [o.size(), want])


func _money() -> Dictionary:
	var ac = h().account
	return {"silver": int(ac.data.silver), "gold": int(ac.data.gold), "count": int(ac.data.count), "bal_sl": Research.balance("xb_sl"), "bal_ge": Research.balance("xb_ge"), "last": ac.data.last.duplicate(true)}


func _aim(m: Node, far := 380.0) -> bool:
	var p = m.player
	var best := INF
	var at := Vector3.INF
	var big = null
	for b in m.swarm.blobs:  # (the biggest mass awake: strays running at us are poor targets for a blast)
		if not b.get("asleep", false) and (big == null or b["creatures"].size() > big["creatures"].size()):
			big = b
	if big == null:
		return false
	for c in big["creatures"]:
		if not c is Dictionary or c.is_empty() or not Swarm.balive(c):
			continue
		var q: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else m.swarm._where_c(c)
		var d := Vector2(q.x - p.pos.x, q.z - p.pos.z).length()
		if d < best:
			best = d
			at = q
	sum["mass"] = big["creatures"].size()
	if not at.is_finite():
		return false
	if best > far + 150.0 or best < far * 0.3:  # (stood off from the nearest BETA, facing it: each copy moves only its own machine)
		var away: Vector3 = Vector3(p.pos.x - at.x, 0, p.pos.z - at.z).normalized()
		var to: Vector3 = at + away * far + Vector3(-away.z, 0, away.x) * 40.0 * float(Net.my_slot)
		p.pos = Vector3(to.x, Terrain.ground(to), to.z)
		p.prev_pos = p.pos
		p.vel = Vector3.ZERO
	var y: float = Terrain.ground(Vector3(at.x, 0, at.z)) + 6.0
	var dv: Vector3 = Vector3(at.x, y, at.z) - (p.pos + Vector3(0, 13, 0))
	p.yaw = atan2(-dv.x, -dv.z)
	p.yaw_target = p.yaw
	p.aim_pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
	return true


## The lounge's part, which a start from the menu skips: my machine and guns told to the other copy; the host starts once it has theirs.
var told := false
var _said := ""
func _process(_dt: float) -> void:
	if begun and role != "solo" and not Net.in_sortie():
		var now := "in the lobby: role %s, slots %s, my mods key '%s', turned away: '%s' %s" % [Net.role, Net.roster.keys(), Mods.mp_key(), Net.reject_reason, Net.mods_theirs]
		if now != _said:
			_said = now
			say(now)
	if not begun or role == "solo" or not Net.online() or Net.in_sortie():
		return
	if not told and Net.roster.size() > 1:
		told = true
		Net.tell_tsf(Pilots.livery())
		say("told: %s" % String(Net.liveries[Net.my_slot]).right(60))
	if told and role == "host" and Net.liveries.size() > 1:
		begun = false
		await get_tree().create_timer(1.0).timeout
		begun = true
		if not Net.in_sortie():
			say("liveries %s: starting" % [Net.liveries.keys()])
			Net.begin()


func _hold(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if not begun or m == null or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")):
		return
	t += dt
	if not done_seen and not m.hud.results.is_empty():
		done_seen = true
		_debrief(m)
		return
	if done_seen or off:
		return
	var x = h()
	var co = x.get_node("SpecialWeapons").coop
	if co.active and not sum.active:
		sum.active = true
		sum.members = co.members.duplicate()
		say("ACTIVE epoch %d members %s j20 %s; I fly %s, gun %s" % [co.epoch, co.members, co.j20_enabled, m.player_model.style_id(), str(m.weapons.guns.arms[0].get("gs", {}).get("xb_id", "stock"))])
	lt += dt
	if lt > 5.0:
		lt = 0.0
		var rk = m.weapons.get("pauldron")
		say("tick: active %s alive %s remotes %s tally %s stats %s rack %s wing %s" % [co.active, m.player.alive, m.remotes.keys(), x.tally.totals, _kills(), "%s %d/%d" % [rk.id, rk.left, rk.cap] if rk != null else "-", m.get("wing").size() if m.get("wing") is Array else Game.wing.size()])
		var jn = x.get_node("J20Net")
		say("  styles %s; j20 rigs %s received %s; formation tier %s boosted %d; smoke %s; BETA %d" % [_styles(m), jn.rigs.keys(), jn._received, x.get_node("TacOrders").formation_tier, x.get_node("TacOrders")._boosted.size(), Game.chaff.clouds.map(func(c): return [snappedf(c.centre.x, 1.0), "stops a sight line through it: %s, one 1500 m off: %s" % [Game.chaff.blocks(c.centre + Vector3(1500, 0, 0), c.centre - Vector3(1500, 0, 0)), Game.chaff.blocks(c.centre + Vector3(1500, 0, 1500), c.centre + Vector3(-1500, 0, 1500))]]), _herd(m)])
	if role != "solo" and not co.active:
		return
	if m.player.phase != "mech" or not m.player.input_enabled:
		return
	step_t += dt
	var act := acts[step] if step < acts.size() else "wait"
	match act:
		"fire":
			_aim(m)
			var ph: bool = fmod(step_t, 2.5) < 1.9
			_hold("fire_l", ph)
			_hold("fire_r", ph)
			_next(25.0)
		"rack":
			_aim(m, 700.0)
			_hold("rack_fire", fmod(step_t, 6.0) > 1.0 and fmod(step_t, 6.0) < 4.5)
			_next(30.0)
		"swords":
			_aim(m, 25.0)
			if step_t < 0.5 or (step_t > 3.0 and step_t < 3.5):  # (H + both buttons: the rifles to the hips; then 5 + both: the two swords)
				_hold("holster" if step_t < 1.0 else "sword", true)
				_hold("fire_l", true)
				_hold("fire_r", true)
			elif step_t < 6.0:
				for k in ["holster", "sword", "fire_l", "fire_r"]:
					_hold(k, false)
			else:
				_hold("fire_l", fmod(step_t, 0.8) < 0.15)
				_hold("fire_r", fmod(step_t, 0.8) < 0.15)
			if int(step_t) != int(step_t - dt):
				var lk = x.get_node("J20Link")
				say("swords: drawn %s dual %s act %s/%s motion '%s' four %s segments %d" % [m.sword.drawn, m.sword.dual(), m.sword.act, m.sword.act2, lk._motion, lk._four, lk.segments.size()])
			_next(25.0)
		"sonic":  # (its speed set by hand: under the limit, then over it, three times 1.5 s apart: his 3 s cooldown stops the second)
			m.player.vel = Vector3(0, 0, -300.0 if fmod(step_t, 1.5) < 0.75 else -350.0)
			_next(4.5)
		"box":
			_box(m, x)
		"wreck":
			_wreck(m, x)
		"tac":
			_tac(m, x, dt)
		"leave":
			say("LEAVING now")
			step += 1
			Net.leave()
			get_tree().quit()


## The supply drop: stood by a container that has landed till its door opens; the missile rack before and after.
func _box(m: Node, x: Node) -> void:
	var rs = x.get_node("TacOrders").fx.rs
	for d in rs.drops:
		if d.state == "landed" or d.state == "open":
			var at: Vector3 = d.pos
			if not sum.has("box"):
				sum["box"] = [m.weapons.pauldron.left if m.weapons.pauldron != null else -1, rs.missile_units.duplicate()]
				say("BOX %s at %s: rack %s, units %s" % [d.state, at, sum.box[0], sum.box[1]])
			m.player.pos = Vector3(at.x + 9.0, Terrain.ground(at + Vector3(9, 0, 0)), at.z)
			m.player.vel = Vector3.ZERO
			break
	if step_t > 20.0:
		say("BOX after: rack %s, units %s, states %s" % [m.weapons.pauldron.left if m.weapons.pauldron != null else -1, rs.missile_units, rs.drops.map(func(d): return d.state)])
	_next(20.0)


## A wingman's wreck (--kia=<slot>@t): stood by it, his 4 s; the rounds of both.
func _wreck(m: Node, x: Node) -> void:
	var r = x.recovery
	for row in r.rows:
		if row.kind == "wreck":
			if not sum.has("wreck"):
				sum["wreck"] = [r.stock.get(row.id), r.Ammo.room(m.weapons), r.Ammo.available(m.weapons)]
				say("WRECK %s at %s: stock %s, my room %s, I hold %s, fuel %.1f" % [row.id, row.pos, sum.wreck[0], sum.wreck[1], sum.wreck[2], m.player.propellant])
			m.player.pos = Vector3(row.pos.x + 12.0, Terrain.ground(row.pos + Vector3(12, 0, 0)), row.pos.z)
			m.player.vel = Vector3.ZERO
			if step_t > 11.5 and not sum.has("wreck2"):
				sum["wreck2"] = true
				say("WRECK after %s: stock %s, room %s, I hold %s, fuel %.1f, opened %s" % [row.id, r.stock.get(row.id), r.Ammo.room(m.weapons), r.Ammo.available(m.weapons), m.player.propellant, r.opened])
			break
	_next(12.0)


func _herd(m: Node) -> int:
	var n := 0
	for b in m.swarm.blobs:
		for c in b["creatures"]:
			if c is Dictionary and not c.is_empty() and Swarm.balive(c):
				n += 1
	return n


func _styles(m: Node) -> Dictionary:
	var o := {}
	for w in Game.wing:
		if is_instance_valid(w) and w.get("model") != null:
			o[w.slot] = [w.model.style_id(), w.model.livery.get("rifle", ""), w.model.livery.get("pintle", ""), w.alive]
	for k in m.remotes:
		if is_instance_valid(m.remotes[k]) and m.remotes[k].get("model") != null:
			o["r%d" % k] = [m.remotes[k].model.style_id(), m.remotes[k].model.livery.get("rifle", ""), m.remotes[k].alive]
	return o


func _mass(m: Node) -> Vector3:
	var big = null
	for b in m.swarm.blobs:
		if not b.get("asleep", false) and (big == null or b["creatures"].size() > big["creatures"].size()):
			big = b
	return big["pos"] if big != null else m.player.pos


func _kills() -> Dictionary:
	var o := {}
	for s in Game.stats:
		o[s] = int(Game.stats[s].get("kills", 0))
	return o


func _next(after: float) -> void:
	if step_t > after:
		for a in ["fire_l", "fire_r", "rack_fire"]:
			_hold(a, false)
		say("end of %s" % acts[step])
		step += 1
		step_t = 0.0


func _key(down: bool) -> void:
	for e in InputMap.action_get_events("tactical_map"):
		if e is InputEventKey:
			var k: InputEventKey = e.duplicate()
			k.pressed = down
			Input.parse_input_event(k)
			return


func _click(at: Vector2) -> void:
	for d in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = d
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)


## Each order by the map: the key held, the order's button clicked, then a point on the map. Again at once (its cooldown), then the next.
func _tac(m: Node, x: Node, dt: float) -> void:
	var o = x.get_node("TacOrders")
	tac_t += dt
	if tac_i == 0 and tac_t <= dt * 1.5:
		_aim(m, 700.0)
	if tac_i >= 5:
		_next(0.0)
		return
	if tac_t < 0.05 and not o.map.is_open():
		_key(true)
	if tac_t > 0.6 and tac_t - dt <= 0.6:
		if not o.map.is_open() or o.screen.cells.size() != 5:
			check(false, "the map opens on its key (open %s, cells %d, its area %s, window %s)" % [o.map.is_open(), o.screen.cells.size(), o.map.map_rect(), get_tree().root.size])
			tac_i = 5
			return
		var want: Array = [0, 2, 3, 4, 1]
		var kind: int = want[tac_i]
		var pts: int = o.points
		if role != "guest" and pts < o.COST[kind]:
			_click(o.screen.cells[kind].get_center())
			check(o.selected < 0 and o.points == pts, "order %d refused with %d points: '%s'" % [kind, pts, o.tip])
			o.points = 3  # (test only: filled so each can be tried in one flight; the first two are flown on his 2)
		var cp: int = o.points
		_click(o.screen.cells[kind].get_center())
		var at: Vector2 = o.map.map_rect().get_center() + Vector2(o.map.map_rect().size.x * 0.12, -o.map.map_rect().size.y * 0.1)
		if kind == 0 or kind == 1:  # (guns and smoke: at the herd, where it's on the map)
			var hp: Vector2 = o.map.project(_mass(m))
			if o.map.map_rect().grow(-20.0).has_point(hp) and not o.screen.strip.has_point(hp):
				at = hp
		if kind != 3:
			_click(at)
		sum["herd"] = _herd(m)
		say("ORDER %d: BETA %d; his budget %d, now %d (cost %d); cooldown %d s; tip '%s'; zones %s; host %s" % [kind, sum.herd, pts, o.points, cp - o.points, o.left(kind), o.tip, o.zones, o.host])
		var c2: int = o.points
		_click(o.screen.cells[kind].get_center())
		say("  again at once: points %d -> %d, selected %d, tip '%s'" % [c2, o.points, o.selected, o.tip])
		tac_log.append([kind, cp - o.points])
	if tac_t > 1.2 and tac_t - dt <= 1.2:
		_key(false)
	if tac_t > 28.0 or (tac_t > 1.4 and role == "guest"):
		var rs = o.fx.rs
		say("  after: BETA %d; zones %s; clouds %s; drops %s; missile units %s; wing %s; kills %s" % [_herd(m), o.zones.keys(), Game.chaff.clouds.map(func(c): return [c.get("_xb_cover", false), snappedf(Game.chaff.radius(c), 1.0)]), rs.drops.map(func(d): return d.state) if rs != null else "-", rs.missile_units if rs != null else "-",
			o.fx.formation.keys().map(func(w): return [w.slot, w.order_mode, w.story_settle, snappedf(w.pos.distance_to(w.story_post), 1.0)]), _kills()])
		tac_i += 1
		tac_t = 0.0


func _debrief(m: Node) -> void:
	say("RESULTS screen; tally %s stats %s" % [h().tally.totals if not off else "-", _kills()])
	for i in 6:
		await get_tree().create_timer(1.0, true, false, true).timeout
		if not off:
			say("money %s (before %s)" % [_money(), before])
	sum["before"] = before
	sum["after"] = _money() if not off else {}
	print("XCOOP SUMMARY %s" % JSON.stringify(sum))
	get_tree().quit()
