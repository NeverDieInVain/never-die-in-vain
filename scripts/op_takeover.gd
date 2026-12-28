class_name OpTakeover
extends Node
## TAKEOVER for GAME OPERATIONS (list item 8, the Developer 2026-12-21: the old builder's "Allow player takeover", Tab to pick
## a machine, hold T to take control, in the MISSION BUILDER). CHANGE ORDERS > TAKEOVER (the file's "takeover": true,
## scripts/custom_missions/variant.gd; CO-OP only) with TSF FLIGHTs on the map (scripts/op_flights.gd).
##
## WHEN: once your own TSF is lost (destroyed, the pilot killed, ejected), never while you're still flying one: the old builder
## took a seat from its spectator view, and here the spectator view is where a lost pilot is. A swap mid-fight while alive
## would be a way out of every bad spot (the game is never a power fantasy, memory difficulty-philosophy). After the death's
## black (OpRespawn.SPECTATE_AFTER) the prompt is up while a machine is free: TAB picks the next one (the spectating view rides
## in it), hold T (HOLD_S) takes it. You fly on in that machine where it stands, as its pilot (the flight's generated pilot:
## its name and face; a player voice of their build, as a reserve pilot's), in your own hangar loadout, with its damage and
## its fuel. Its place in its flight is gone (OpFlights.taken): a machine can be taken once.
## WITH RESPAWNS: whichever comes first. A takeover while a reserve TSF is on its way calls that one off and gives the respawn
## back (the count as it was before the loss); a respawn first and the prompt goes (you're flying again).
## MULTIPLAYER (docs/architecture/NET_RULES.md): the host decides. A guest asks (sortie event "tko" {a: the AI slot}, guest ->
## host: the slot from the sender, Net._sortie_ev's list); the host checks the asker is a human, down, and the machine is one of
## the flights', alive and free, then tells every machine ("tko" {k: "take", a, h, x, z, yaw, pf, pt}, host -> all). Every
## machine takes the AI machine out of the world (hidden, as THE OTHER FLIGHT's retired ones: OtherWing._hide) and the taker's
## game puts its pilot in a fresh machine there (OpRespawn._respawn_me); every other game rebuilds the taker's RemotePilot once
## its state says alive (OpRespawn's _await), its figure in that pilot's look.
## Cost: nothing while alive; dead, a look over the flights' machines each frame.
## TEST: TAKEOVER log lines; --tko-test=S: S s after my loss, take the first free machine (no keys).

const HOLD_S := 1.0
const ASK_WAIT := 3.0  # s a guest waits for the host's word before it may ask again
const AMBER := Color(1.0, 0.68, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)

static var live: OpTakeover = null

var m  # main
var taken := {}  # AI slot -> the human slot that took it (every machine, on the host's word)
var sel := -1  # the AI slot picked
var _hold := 0.0
var _asked := -1.0  # (a guest) when it asked
var _box: Control
var _big: Label
var _sub: Label
var _test_s := -1.0
var _shot := ""
var n_taken := 0
var _next := false
var _watched := -1


static func wanted(mission: Dictionary) -> bool:
	return bool(mission.get("takeover", false)) and OpFlights.wanted(mission) and not PvpMatch.wanted(mission)


## Down, with a machine free to take: the operation goes on for me (OpRespawn.mine_coming).
static func mine_possible() -> bool:
	if live == null or not is_instance_valid(live) or live.m == null or live.m.player == null:
		return false
	return not live.m.player.alive and live.m.hud.results.is_empty() and not live.candidates().is_empty()


func setup(main, _mission: Dictionary) -> void:
	m = main
	live = self
	name = "OpTakeover"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tko-test="):
			_test_s = float(a.substr(11))
		elif a.begins_with("--tko-shot="):
			_shot = a.substr(11)  # (a windowed run: a picture of the prompt 2 s after it's up, then quit)
	_box = Control.new()
	_box.name = "TakeoverHud"
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.hud.get_parent().add_child(_box)
	_big = _label(24, AMBER)
	_sub = _label(16, CYAN)
	Net.sortie_ev.connect(_on_ev)
	LogBatch.out("TAKEOVER on: %d machine%s in the TSF flights to take" % [candidates().size(), "" if candidates().size() == 1 else "s"])


func _exit_tree() -> void:
	if live == self:
		live = null
	if _box != null and is_instance_valid(_box):
		_box.queue_free()


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_box.add_child(l)
	return l


## The machines free to take: the flights' own, alive, on their feet in the fight, not taken (Wingman on the host, its
## RemotePilot on a guest).
func candidates() -> Array:
	var out := []
	for w in Game.wing:
		if not is_instance_valid(w) or not OpFlights.owns(w.slot) or taken.has(int(w.slot)):
			continue
		if not bool(w.alive) or String(w.phase) != "mech" or bool(w.downed) or int(w.latched) > 0 or not (w as Node3D).visible:
			continue
		if w.get("pinned") != null and bool(w.pinned):
			continue
		out.append(w)
	out.sort_custom(func(a, b): return int(a.slot) < int(b.slot))
	return out


func _machine(slot: int):
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == slot:
			return w
	return null


func _process(dt: float) -> void:
	if m == null or m.player == null:
		return
	var p = m.player
	var c := candidates() if not p.alive else []
	var up: bool = not p.alive and m.hud.results.is_empty() and m.dead_t >= OpRespawn.SPECTATE_AFTER and not c.is_empty()
	if not up:
		_big.visible = false
		_sub.visible = false
		_hold = 0.0
		sel = -1
		_watched = -1
		return
	var slots := c.map(func(w): return int(w.slot))
	if m.spectate != null and m.spectate.active and m.spectate.target != null and is_instance_valid(m.spectate.target) and slots.has(int(m.spectate.target.slot)):
		sel = int(m.spectate.target.slot)  # (watching one of them: that's the one)
	if not slots.has(sel):
		sel = int(slots[0])
	var picked := false
	if _next:
		_next = false
		sel = int(slots[(slots.find(sel) + 1) % slots.size()])
		_hold = 0.0
		picked = true
	if m.spectate != null and m.spectate.active and _watched != sel:
		_watched = sel
		_watch(sel)  # (the view rides in the one picked: once a pick, so Space can still go round the others)
	if picked:
		m.free_cam.follow_watched()  # (from the free camera: behind the one picked)
	var asking: bool = _asked >= 0.0 and m.mission_t - _asked < ASK_WAIT
	var typing: bool = (m.comms != null and m.comms.typing) or TypingGuard.active() or (m.pause_menu != null and m.pause_menu.is_open)
	if Input.is_action_pressed("weapon_toggle") and not asking and not typing:
		_hold += dt
		if _hold >= HOLD_S:
			_hold = 0.0
			_ask(sel)
	else:
		_hold = 0.0
	if _test_s >= 0.0 and m.dead_t >= _test_s + OpRespawn.SPECTATE_AFTER and not asking:
		_test_s = -1.0
		LogBatch.out("TAKEOVER test: taking %s" % _label_of(sel))
		_ask(sel)
	var lb := _label_of(sel)
	_big.text = "TAKE OVER %s" % lb if not asking else "TAKING OVER %s..." % lb
	var keys := "%s  NEXT (%d FREE)     HOLD %s  TAKE CONTROL" % [KeyBinds.short("tactical_map"), slots.size(), KeyBinds.short("weapon_toggle")]
	_sub.text = keys if _hold <= 0.0 else "%s   %s" % [keys, "|".repeat(int(_hold / HOLD_S * 10.0)).rpad(10, ".")]
	_big.visible = true
	_sub.visible = true
	var vs: Vector2 = _box.size
	# (under the respawn countdown when there's one, OpRespawn._box_tick: 292-372 px spectating)
	var y := (376.0 if m.spectate != null and m.spectate.active else maxf(vs.y * 0.32, 222.0) + 84.0)
	_big.size = Vector2(vs.x, 34)
	_sub.size = Vector2(vs.x, 28)
	_big.position = Vector2(0, y)
	_sub.position = Vector2(0, y + 34)
	if _shot != "" and m.dead_t >= OpRespawn.SPECTATE_AFTER + 2.0:
		var path := _shot
		_shot = ""
		_take_shot(path)


## The prompt's keys while it's up: TAB the next machine, T (held: _process) not the pintles of a lost machine.
func _unhandled_input(event: InputEvent) -> void:
	if _big == null or not _big.visible or (m.pause_menu != null and m.pause_menu.is_open) or TypingGuard.active():
		return
	if event.is_action_pressed("tactical_map"):
		_next = true
		get_viewport().set_input_as_handled()
	elif event.is_action("weapon_toggle"):
		get_viewport().set_input_as_handled()


func _take_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)  # (the window's own: the HUD with the world)
	LogBatch.out("TAKEOVER shot %s" % path)
	get_tree().quit()


func _watch(slot: int) -> void:
	var w = _machine(slot)
	if w != null and m.spectate != null and m.spectate.active:
		m.spectate._switch(w)


func _label_of(slot: int) -> String:
	var lb: String = OpFlights.live.label_of(slot) if OpFlights.live != null else ""
	return lb if lb != "" else "TSF %d" % slot


func _ask(slot: int) -> void:
	if Net.is_host():
		_grant(Net.my_slot, slot)
		return
	_asked = m.mission_t
	Net.send_sortie_ev("tko", {"a": slot})
	LogBatch.out("TAKEOVER %.1f asked the host for %s" % [m.mission_t, _label_of(slot)])


# --- the host decides ---

func _grant(h: int, a: int) -> void:
	var hm = m.player if h == Net.my_slot else m.remotes.get(h)
	if hm == null or not is_instance_valid(hm) or bool(hm.alive) and String(hm.phase) == "mech":
		LogBatch.out("TAKEOVER refused slot %d: not down" % h)
		return
	var w = _machine(a)
	if w == null or not candidates().has(w):
		LogBatch.out("TAKEOVER refused slot %d: %d isn't free to take" % [h, a])
		return
	var pt := {}
	for k in w.parts:
		var mx := float((w.PART_MAX as Dictionary).get(k, 0.0))
		if mx > 0.0:
			pt[String(k)] = snappedf(clampf(float(w.parts[k]) / mx, 0.0, 1.0), 0.01)
	var d := {"k": "take", "a": a, "h": h, "x": snappedf(w.pos.x, 0.1), "z": snappedf(w.pos.z, 0.1), "yaw": snappedf(float(w.yaw), 0.001),
		"pf": snappedf(clampf(float(w.propellant) / 100.0, 0.0, 1.0), 0.01), "pt": pt}
	var rsp = OpRespawn.live
	if rsp != null and rsp.due.has(h):
		# (a reserve TSF on its way: called off, the respawn given back)
		rsp.due.erase(h)
		if rsp.per != OpRespawn.UNLIMITED and rsp.left.has(h):
			rsp.left[h] = int(rsp.left[h]) + 1
	if rsp != null:
		d["left"] = int(rsp.left.get(h, rsp.per))
	Net.send_sortie_ev("tko", d)
	_apply(d)


func _on_ev(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind != "tko" or not d is Dictionary:
		return
	if Net.is_host():
		if from_slot != Net.my_slot and Net.is_human(from_slot) and (d.get("a") is int or d.get("a") is float):
			_grant(from_slot, int(d["a"]))  # (the asker from the sender: Net._sortie_ev)
		return
	if String(d.get("k", "")) != "take":
		return
	var a := int(OpRespawn._num(d.get("a"), -1.0))
	var h := int(OpRespawn._num(d.get("h"), -1.0))
	var x := OpRespawn._num(d.get("x"), INF)
	var z := OpRespawn._num(d.get("z"), INF)
	if not OpFlights.owns(a) or h < 1 or h > Net.MAX_PILOTS or absf(x) > 30000.0 or absf(z) > 30000.0:
		return
	var pt := {}
	if d.get("pt") is Dictionary:
		for k in (d["pt"] as Dictionary).keys().slice(0, 16):
			pt[String(k).left(24)] = clampf(OpRespawn._num(d["pt"][k], 1.0), 0.0, 1.0)
	_apply({"a": a, "h": h, "x": x, "z": z, "yaw": OpRespawn._num(d.get("yaw"), 0.0), "pf": clampf(OpRespawn._num(d.get("pf"), 1.0), 0.0, 1.0), "pt": pt,
		"left": clampi(int(OpRespawn._num(d.get("left"), -2.0)), -2, 99)})


# --- every machine ---

func _apply(d: Dictionary) -> void:
	var a := int(d["a"])
	var h := int(d["h"])
	if taken.has(a):
		return
	taken[a] = h
	n_taken += 1
	if OpFlights.live != null:
		OpFlights.live.taken[a] = h
	var lb := _label_of(a)
	var w = _machine(a)
	if w != null:
		# (out of the world, as THE OTHER FLIGHT's retired machines: OtherWing._hide; never freed, nothing's left pointing at nothing)
		(w as Node3D).visible = false
		w.process_mode = Node.PROCESS_MODE_DISABLED
		Game.wing.erase(w)
		if m.spectate != null and m.spectate.active and m.spectate.target == w and h != Net.my_slot:
			if m.spectate.candidates().is_empty():
				m.spectate.stop()
			else:
				m.spectate.cycle(1)  # (watching it: on to another; the taker's own view goes into its new machine below)
	var at := Vector3(float(d["x"]), 0.0, float(d["z"]))
	at.y = Terrain.ground_top(at.x, at.z)
	var r := _pilot_of(a)
	var rsp = OpRespawn.live
	LogBatch.out("TAKEOVER %.1f slot %d took %s at (%.0f, %.0f): fuel %d%%, damage %s" % [m.mission_t, h, lb, at.x, at.z, roundi(float(d["pf"]) * 100.0),
		JSON.stringify(d["pt"])])
	if h == Net.my_slot:
		_asked = -1.0
		if rsp == null:
			return
		rsp.my_due = -1.0
		m.free_cam.want = false  # (a watcher who takes a machine over flies it: scripts/watch_along.gd)
		if int(d.get("left", -2)) >= -1:
			rsp.my_left = int(d["left"])
		rsp._respawn_me(at, float(d["yaw"]), r, lb)
		var p = m.player
		for k in d["pt"]:
			if p.parts.has(k):
				p.parts[k] = float(p.full_parts().get(k, p.parts[k])) * float(d["pt"][k])
		p.propellant = p.prop_cap() * float(d["pf"])
		return
	if rsp != null and m.remotes.has(h):
		if not rsp._looks0.has(h):
			rsp._looks0[h] = Net.looks.get(h)
		if r.get("look") is Dictionary:
			Net.looks[h] = r["look"]
		rsp._await[h] = true  # (rebuilt once its own state says it's back: OpRespawn._process)
	m.hud.toast("%s TOOK OVER %s" % [rsp._cs_of(h) if rsp != null else "0%d" % h, lb], 3.0)


## The machine's own pilot, flown by whoever takes it (every machine the same: OpFlights' members, PilotGen's, seeded): its name,
## rank and face; a player voice of its build (the pilot's own lines have takes in those: OpRespawn._reserve).
func _pilot_of(a: int) -> Dictionary:
	var mb := {}
	if OpFlights.live != null:
		for f in OpFlights.live.flights:
			var i := a - int(f["slot0"])
			if i >= 0 and i < (f["members"] as Array).size():
				mb = f["members"][i]
	if mb.is_empty():
		return {}
	var look: Dictionary = (mb.get("look", {}) as Dictionary).duplicate(true)
	var body := "male" if String(look.get("body", "female")) == "male" else "female"
	var voices: Array = Pilots.PLAYER_VOICES.get(body, [])
	var vk := String(voices[a % voices.size()]) if not voices.is_empty() else String(mb.get("voice", ""))
	look["voice"] = vk
	return {"given": String(mb.get("given", "")), "surname": String(mb.get("surname", "")), "rank": String(mb.get("rank", "2ND LT.")),
		"callsign": String(mb.get("callsign", "")), "voice": vk, "look": look}
