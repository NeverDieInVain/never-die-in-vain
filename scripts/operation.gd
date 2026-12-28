class_name Operation
extends Node
## A multi-phase operation: a mission whose JSON has an "operation" block (e.g.
## data/missions/op_three_nests.json). The wing punches through the advance waves, then takes
## out one Laser-class nest after another along a route; each nest's herd sleeps (not drawn, not
## simulated) until the nest before it falls. After the last nest CP pulls the wing back to a
## rally point at a safe distance and the bombers carpet every nest's remnants while the wing
## watches. Then the debrief.
##
## Driven from main.gd (like Training): update() every physics tick, on_laser_killed() for each
## Laser-class, call_bombers() when the last one dies, autopilot() for --auto=full. The radio
## calls for each phase and the nest data are in the mission JSON; the ambient barks (fatigue,
## fuel, ammo, losses, relief, dark humour) come from real state, rate-limited, and only ever go
## out when the radio is quiet and nobody is in real trouble.
##
## Optional blocks (LASERJAGD, data/missions/hunt_laser.json):
##   "wings": other flights hitting their own nests at the same time, NOT simulated: a timeline
##     of their radio calls ([t, id, status, fx]), their status on the HUD and in the debrief, and
##     a cheap far-off beam or flash in their direction. A wing with "fails" loses (its remaining
##     calls come fast once our own nest falls), and "divert" then sends us to its nest.
##   "commit_t": the bombers' commit point (mission seconds). Every nest dead by then, or the
##     strike is aborted: a failure (CP's "abort_call", the debrief says STRIKE ABORTED).
##   "regiment": an allied ground unit being overrun on the way in (the mission's "allies"
##     groups and the formation rolling onto them, "blob"): their open-channel calls, CP's order
##     to ignore them, and the consequences. Nobody near them: scripted attrition (host) until
##     they're gone. A pilot at their side fighting: the real fight, CP and the lead order you
##     back, and they're saved if the wave is broken (survivors fall back to "retreat_to").
##   Nests may list "wrecks" ([x, z, yaw]): dead TSF dropped in as the nest wakes.
##   --help-regiment (with --auto=full): the ace autopilot goes to the regiment's aid first.

const WAKE_R := 4500.0  # a sleeping nest wakes if a pilot barges this close anyway
const SLEEP_R := 2500.0  # formations left this far behind every pilot (past their edge) go back to sleep
const AMBIENT_GAP := 22.0  # seconds between ambient barks
const SEQ_LIFE := 25.0  # a queued call nobody had air time for is dropped after this

var m  # main.gd
var p: PilotMech
var radio: Radio
var hud: Hud
var swarm: Swarm
var lasers: LaserNet
var bombing: Bombing
var mission: Dictionary
var data: Dictionary  # the mission's "operation" block
var nests: Array = []  # {name, name_ja, centre, total, assault_r, calls...}
var nest := 0  # the nest being worked on (nests.size() once they're all down)
var state := "transit"  # transit -> assault (per nest) -> retreat -> hold
var rally := Vector3.ZERO
var rally_r := 700.0
var _seq: Array = []  # queued calls: {id, due, until, then}
var _amb_t := -100.0  # mission time of the last ambient bark
var _amb_check := 0.0
var _last_kill_t := 0.0
var _losses_seen := 0  # wingmates already mourned at a phase change
var _first_boom := false
var _watch_said := false
var _ace_fight := false
var _ace_hold_t := 0.0
var _tree_block_t := 0.0
# LASERJAGD's extras (see the header).
var commit_t := -1.0
var aborted := false
var _window_said := false
var wings: Array = []  # {name, target, events, next, status, fails}
var _divert_done := false
var reg: Dictionary = {}
var reg_state := ""  # "" -> "called" -> "saved" | "lost"
var reg_pos := Vector3.ZERO
var reg_units: Array = []
var _reg_alive0 := 0  # alive when they called
var _reg_flank: Dictionary = {}
var _reg_flank_n := 1
var _reg_help_t := 0.0
var _reg_near_t := 0.0  # how long you've been at their side (CP and the lead's patience)
var _reg_next_loss := 0.0
var _reg_said := {}
var _help_mode := false
var _ap_helping := false
var _fx: MeshInstance3D
# --proplog (or --radiolog): the propellant budget, logged at each phase of the run.
var _plog := false
var _pl := {"last": -1.0, "cruise_km": 0.0, "cruise_burn": 0.0, "cruise_s": 0.0, "boost_s": 0.0, "fight_s": 0.0, "fight_burn": 0.0, "hover_s": 0.0, "at": {}}
var _pl_dead := false
var _bingo_said := false
var _pl_t := 0.0
var _fx_mat: StandardMaterial3D
var _fx_t := 0.0
var _fx_len := 1.0


func setup(main_node, p_mission: Dictionary) -> void:
	m = main_node
	p = m.player
	radio = m.radio
	hud = m.hud
	swarm = m.swarm
	lasers = m.lasers
	bombing = m.bombing
	mission = p_mission
	data = mission["operation"]
	lasers.cluster = true  # far nests cost one sight line each
	hud.objective_title = "OPERATION  作戦  -  OBJECTIVE"
	hud.debrief_sub = "%s   作戦終了" % String(mission.get("name", "")).trim_prefix("OPERATION: ")
	hud.bomb_safe_text = "OUTSIDE THE DROP ZONE"
	# The launch chatter is this operation's own.
	radio.SCRIPT.clear()
	for row in data.get("radio_script", []):
		var id := String(row[1])
		if radio.EVENTS.has(id):
			radio.SCRIPT.append([float(row[0]), id, radio.EVENTS[id][0], radio.EVENTS[id][1]])
	for i in data["nests"].size():
		var n: Dictionary = (data["nests"][i] as Dictionary).duplicate()
		var bl: Array = swarm.nest_blobs(i)
		var c := Vector3.ZERO
		for b in bl:
			c += b["pos"]
		n["centre"] = c / maxf(bl.size(), 1)
		n["total"] = swarm.nest_lasers(i).size()
		nests.append(n)
	var r: Array = data["rally"]
	rally = Vector3(float(r[0]), Terrain.height(float(r[0]), float(r[1])), float(r[1]))
	rally_r = float(data.get("rally_r", 700.0))
	bombing.detonated.connect(_on_boom)
	bombing.finished.connect(_on_bombs_done)
	swarm.killed.connect(func(_k, _pos): _last_kill_t = m.mission_t)
	Net.op_phase.connect(_on_net_phase)
	commit_t = float(data.get("commit_t", -1.0))
	for w in data.get("wings", []):
		var t: Array = w["target"]
		wings.append({"name": String(w["name"]), "target": Vector3(float(t[0]), 0.0, float(t[1])), "events": (w["events"] as Array).duplicate(true),
			"next": 0, "status": "EN ROUTE", "fails": bool(w.get("fails", false))})
	reg = data.get("regiment", {})
	if not reg.is_empty():
		_reg_setup()
	_help_mode = "--help-regiment" in OS.get_cmdline_user_args()
	_plog = "--proplog" in OS.get_cmdline_user_args() or radio._log
	for a in OS.get_cmdline_user_args():
		if a == "--nest=done":
			# Tests: every nest down at once (the fall-back to the rally point, its marker).
			_test_skip_to(nests.size() - 1)
			for l in swarm.nest_lasers(nest):
				Swarm.set_balive(l, false)
				swarm._hide(l)
		elif a.begins_with("--nest="):
			_test_skip_to(int(a.substr(7)) - 1)
	_hud()


## Test hook (--nest=N): the nests before N are already down and the wing starts 4 km short of
## nest N, on the line from the one before.
func _test_skip_to(k: int) -> void:
	k = clampi(k, 0, nests.size() - 1)
	if k == 0:
		return
	for i in k:
		swarm.wake_nest(i)
		for l in swarm.nest_lasers(i):
			Swarm.set_balive(l, false)
			swarm._hide(l)
	var from: Vector3 = nests[k - 1]["centre"]
	var to: Vector3 = nests[k]["centre"]
	var at := to + (from - to).normalized() * 4000.0
	at.y = Terrain.height(at.x, at.z) + 9.0
	var delta := at - p.pos
	p.pos += delta
	p.prev_pos = p.pos
	p.yaw = atan2(-(to - at).x, -(to - at).z)
	p.yaw_target = p.yaw
	p.vel = Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * 95.0
	for w in Game.wing:
		w.pos += delta
	nest = k
	swarm.wake_nest(k)
	_spawn_wrecks(k)
	if not reg.is_empty():
		reg_state = "lost"  # (skipped past it)
	for w in wings:
		if w["fails"]:
			w["next"] = (w["events"] as Array).size()
			w["status"] = "LOST"


# --- phases ---

const STATES := ["transit", "assault", "retreat", "hold", "abort"]


func update(dt: float) -> void:
	_sequence()
	if _plog:
		_prop_track(dt)
	# Bingo: the lead tells you straight away (not an ambient bark that waits for a quiet moment).
	if not _bingo_said and p.alive and p.propellant < PilotMech.BINGO and nest < nests.size():
		_bingo_said = true
		_queue("op_fuel_01", 0.5, 30.0)
	_wings_tick()
	_fx_tick(dt)
	if not reg.is_empty():
		_regiment_tick(dt)
	if aborted:
		return
	_commit_tick()
	_divert_tick()
	if Net.is_host():
		# The host decides every phase change and sends it in one small reliable message.
		if nest < nests.size():
			if swarm.nest_lasers(nest).is_empty():
				_nest_cleared()
				Net.send_op_phase(nest, STATES.find(state))
			elif state == "transit" and _wing_dist(nests[nest]["centre"]) < float(nests[nest].get("assault_r", 2600.0)):
				_assault()
				Net.send_op_phase(nest, STATES.find(state))
		elif state == "retreat" and _flat(rally) < rally_r:
			_hold()
			Net.send_op_phase(nest, STATES.find(state))
	if bombing.active:
		# Each nest's remnant wakes (to be seen burning) shortly before its flight of bombers is
		# over it: the last nest first. Until then they sleep, so only ~one herd is ever awake.
		var eta := float(data.get("bomb_eta", 90.0))
		var stagger := float(data.get("bomb_stagger", 14.0))
		for k in nests.size():
			if bombing.t >= eta + k * stagger - 20.0:
				swarm.wake_nest(nests.size() - 1 - k)
	if nest < nests.size():
		# A nest further on wakes early if someone barges in on it.
		for i in range(nest + 1, nests.size()):
			if _wing_dist(nests[i]["centre"]) < WAKE_R:
				swarm.wake_nest(i)
	_hud()
	_amb_check -= dt
	if _amb_check <= 0.0:
		_amb_check = 1.0
		_ambient()
		_sleep_behind()
		_summary()


## What the wing has left far behind (the advance waves once Nest 1 is reached, the remnants of
## cleared nests) goes back to sleep, so only about one herd is ever awake at once. The bombers
## wake the nests again for the carpet.
func _sleep_behind() -> void:
	if state == "retreat" or state == "hold":
		return
	for b in swarm.blobs:
		var bn := int(b.get("nest", -1))
		if (bn >= 0 and bn < nest) or (bn < 0 and (nest >= 1 or state == "assault")):
			if not b.get("asleep", false) and _wing_dist(b["pos"]) > SLEEP_R + maxf(float(b["rx"]), float(b["rz"])):
				swarm.sleep_blob(b)


func _flat(at: Vector3) -> float:
	return Vector2(at.x - p.pos.x, at.z - p.pos.z).length()


## Nearest pilot in the wing (me, the AI wingmen, the other humans) to a point.
func _wing_dist(at: Vector3) -> float:
	var d := _flat(at)
	for w in Game.wing:
		if w.alive:
			d = minf(d, Vector2(at.x - w.pos.x, at.z - w.pos.z).length())
	return d


func _hold() -> void:
	state = "hold"
	_prop_mark("rally")
	_queue("op_rally", 0.5, 30.0)


## Client: the host's phase change. Catch up through anything in between (a lost nest-clear
## would otherwise leave this machine a nest behind).
func _on_net_phase(n: int, s: int) -> void:
	if Net.is_host():
		return
	while nest < mini(n, nests.size()):
		_nest_cleared()
	var want: String = STATES[clampi(s, 0, STATES.size() - 1)]
	if want == "assault" and state == "transit":
		_assault()
	elif want == "hold" and state == "retreat":
		_hold()
	elif want == "abort" and not aborted:
		_abort()


## Close enough to the nest: CP calls it in, and the wing has something to say about more lasers.
func _assault() -> void:
	state = "assault"
	_prop_mark("assault %d" % nest)
	var n: Dictionary = nests[nest]
	_queue(String(n["call_assault"]), 0.0, 30.0)
	for id in n.get("react_assault", []):
		_queue(String(id), 1.5, 15.0)
	# Your pilot, if the tank's been draining: more of them, on what's left.
	if nest > 0 and p.propellant < 60.0:
		_queue("op_more_me", 2.0, 15.0, true)


## Every Laser-class in this nest is dead: the next one, or (the last) fall back for the bombers.
func _nest_cleared() -> void:
	var n: Dictionary = nests[nest]
	_prop_mark("nest %d down" % nest)
	nest += 1
	_ace_fight = false
	var lost := _losses()
	if nest < nests.size():
		state = "transit"
		swarm.wake_nest(nest)
		_spawn_wrecks(nest)
		# A flight that's going to fail and hasn't yet: what's left of its story comes now.
		for w in wings:
			var ev: Array = w["events"]
			if w["fails"] and int(w["next"]) < ev.size():
				for k in range(int(w["next"]), ev.size()):
					ev[k][0] = m.mission_t + 3.0 + (k - int(w["next"])) * 7.0
		_queue(String(n["call_clear"]), 0.5, 30.0)
		if lost > _losses_seen:
			# Someone didn't make it out of that nest: the wing carries it into the next.
			for id in ["op_loss_01", "op_loss_03"]:
				_queue(id, 2.0, 20.0)
			_queue("op_loss_me", 2.0, 20.0, true)
		else:
			for id in n.get("react_clear", []):
				_queue(String(id), 2.0, 20.0)
		_queue("op_wake_02", 12.0, 25.0)
	else:
		state = "retreat"
		_queue(String(n["call_clear"]), 0.0, 40.0)
		# CP designates the rally point on the map: the area marker shows as the line goes out.
		var mark := "op_rally_mark_a" if randf() < 0.5 else "op_rally_mark_b"
		if radio.EVENTS.has(mark) and not (mark in data.get("no_barks", [])):
			hud.designate(mark, 45.0)  # (till then: the plain diamond on it)
			_queue(mark, 0.3, 45.0)
		# The flights still at it finish theirs now (the strike goes in on all of them).
		for w in wings:
			var ev: Array = w["events"]
			for k in range(int(w["next"]), ev.size()):
				ev[k][0] = minf(float(ev[k][0]), m.mission_t + 4.0 + (k - int(w["next"])) * 6.0)
		if Net.is_host() and not bombing.active:
			var seed := randi()
			Net.send_bombing(seed)
			m._call_bombers(seed)
	_losses_seen = lost


## The bombers: one flight per nest, the last nest (where the wing just was) first.
func call_bombers(seed: int) -> void:
	var zones := []
	for i in range(nests.size() - 1, -1, -1):
		for b in swarm.nest_blobs(i):
			zones.append([b["pos"], Vector2(float(b["rx"]), float(b["rz"]))])
	bombing.start_multi(zones, seed, float(data.get("bomb_eta", 90.0)), float(data.get("bomb_stagger", 14.0)))


func _on_boom(_at: Vector3) -> void:
	if _first_boom:
		return
	_first_boom = true
	_queue("op_bombers_03", 2.5, 15.0)
	_queue("op_bombers_me", 3.0, 15.0, true)


func _on_bombs_done() -> void:
	if _watch_said:
		return
	_watch_said = true
	_prop_mark("bombs done")
	_queue("op_watch_01" if _losses() == 0 else "op_watch_01b", 4.0, 12.0)


func _losses() -> int:
	var n := 0
	for w in Game.wing:
		if not w.alive:
			n += 1
	return n


# --- HUD ---

func _hud() -> void:
	var alive_n := 0
	var total := 0
	if nest < nests.size():
		var n: Dictionary = nests[nest]
		var live: Array = swarm.nest_lasers(nest)
		alive_n = live.size()
		total = int(n["total"])
		hud.waypoint = _centre(live) if not live.is_empty() else n["centre"]
		hud.laser_text = "%s  LASER %d/%d" % [n["name"], alive_n, total]
		if _ap_helping:
			hud.waypoint = reg_pos  # (--help-regiment: the autopilot's detour)
		var km := _flat(hud.waypoint) / 1000.0
		if state == "transit":
			hud.objective = ("DEPLOY - PUNCH THROUGH TO %s" if nest == 0 else "ADVANCE TO %s") % n["name"]
			if not data.get("divert", {}).is_empty() and nest > int(data["divert"].get("after_nest", 0)) and not _divert_done:
				hud.objective = "STAND BY FOR ORDERS"
			hud.objective_key = "%.1f km   %s" % [km, n.get("where", "")]
			hud.objective_note = "%d LASER-CLASS  -  STAY UNDER THE CEILING" % alive_n
		else:
			hud.objective = "%s: KILL THE LASER-CLASS" % n["name"]
			hud.objective_key = "%d OF %d LEFT   %.1f km" % [alive_n, total, km]
			hud.objective_note = "JUMP MODE IN  -  CANNONS ON THEM"
		if commit_t > 0.0:
			var left := maxi(ceili(commit_t - m.mission_t), 0)
			hud.laser_text += "   STRIKE COMMIT %d:%02d" % [left / 60, left % 60]
		if not wings.is_empty():
			hud.objective_note = "STAY LOW  -  " + "   ".join(wings.map(func(w): return "%s: %s" % [w["name"], w["status"]]))
		hud.set_marker("route")
	else:
		hud.waypoint = rally
		hud.set_marker("near", rally_r, false, "RALLY")  # (stay in the rally area, out of the drop zone)
		hud.laser_text = "ALL NESTS CLEAR"
		var km := _flat(rally) / 1000.0
		var eta := bombing.eta()
		if state == "retreat":
			hud.objective = "FALL BACK TO THE RALLY POINT"
			hud.objective_key = "%.1f km" % km
		else:
			hud.objective = "HOLD AT THE RALLY POINT"
			hud.objective_key = "WATCH THE BOMBING RUN"
		hud.objective_note = ("BOMBERS IN %d:%02d" % [ceili(eta) / 60, ceili(eta) % 60]) if eta > 0.0 else ("BOMBS FALLING" if bombing.active else "")
		hud.bomb_go_text = "LEAVE THE DROP ZONE  -  RALLY %.1f km" % km


func _centre(list: Array) -> Vector3:
	var c := Vector3.ZERO
	for l in list:
		c += Swarm.bpos(l) if Swarm.bdet(l) else (swarm.blobs[Swarm.bblob(l)]["pos"] as Vector3) + Swarm.boff(l)
	return c / maxf(list.size(), 1)


## Per-nest kill calls (main.gd's own laser_down_N assume a single herd).
func on_laser_killed() -> void:
	if nest >= nests.size():
		return
	var left: int = swarm.nest_lasers(nest).size()
	if left == 0:
		return  # the nest-clear call says it
	var id := "laser_down_%d" % left if left <= 3 else ("op_lz_half" if left == int(nests[nest]["total"]) / 2 else "")
	if id != "":
		# A cannon round can take out several at once: only the latest count goes out, and it
		# doesn't cut off the one before it.
		radio.queue = radio.queue.filter(func(q): return not (String(q[0]).begins_with("laser_down_") or String(q[0]).begins_with("op_lz_")))
		radio.event(id, true)


# --- the radio: queued calls and ambient barks ---

## Queue a call to go out `delay` seconds from now, as soon as the radio is quiet (dropped if
## there's no gap for `life` seconds). `me`: your own pilot, in your voice.
func _queue(id: String, delay: float, life := SEQ_LIFE, me := false, then := "") -> void:
	if not radio.EVENTS.has(id) or id in data.get("no_barks", []):
		return
	_seq.append({"id": id, "due": m.mission_t + delay, "until": m.mission_t + delay + life, "me": me, "then": then})


func _sequence() -> void:
	if _seq.is_empty():
		return
	var now: float = m.mission_t
	_seq = _seq.filter(func(q): return now <= float(q["until"]))
	# Between two lines (the fight chatter never really stops in a nest): the operation's calls
	# go to the front of the queue.
	if not radio.current.is_empty() or radio.mourning:
		return
	for i in _seq.size():
		var q: Dictionary = _seq[i]
		if now < float(q["due"]):
			continue
		var id := String(q["id"])
		if radio.crisis and not Radio.is_crisis(id):
			return  # in real trouble: it waits (and may go stale)
		_seq.remove_at(i)
		if not radio.speaker_ok(String(radio.EVENTS[id][0])):
			return  # that pilot can't answer any more
		radio.long_age[id] = true  # (the plot: it may wait behind a death's lines, not go stale in 6 s)
		if q["me"]:
			m._me(id, 9999.0)
		else:
			radio.event(id, true)
		if not radio.queue.is_empty() and radio.queue[radio.queue.size() - 1][0] == id:
			radio.queue_ahead(radio.queue.pop_back(), radio.tier(id))  # (to the front, but behind a death's lines)
		if radio._log:
			LogBatch.out("OP %.1f %s (%s)" % [now, id, state])
		if String(q["then"]) != "":
			_queue(String(q["then"]), 0.5, 12.0)
		return


## One ambient bark at a time, from what is really going on: never while the radio is busy,
## never while anyone's in real trouble, and only now and then.
func _ambient() -> void:
	var now: float = m.mission_t
	if now - _amb_t < AMBIENT_GAP or not _seq.is_empty():
		return
	if not radio.current.is_empty() or not radio.queue.is_empty() or radio.crisis or radio.mourning:
		return
	if not p.alive or p.phase != "mech" or p.downed or p.latched > 0 or bombing.active:
		return
	var transit := state == "transit" and nest > 0
	var calm: bool = swarm.near(p.pos, 300.0).size() < 6
	var ammo: float = m.weapons._ammo_fraction()
	var pick := ""
	var me := false
	var then := ""
	if p.propellant < 18.0 and _free("op_fuel_01"):
		pick = "op_fuel_01"
	elif p.propellant < 35.0 and _free("op_fuel_me"):
		pick = "op_fuel_me"
		me = true
	elif ammo < 0.4 and _free("op_ammo_me"):
		pick = "op_ammo_me"
		me = true
	elif transit and ammo < 0.6 and _free("op_ammo_02"):
		pick = "op_ammo_02"
	elif state == "transit" and nest == nests.size() - 1 and _flat(nests[nest]["centre"]) < 6500.0 and _free("op_plateau_02"):
		pick = "op_plateau_02"
	elif transit and calm and now - _last_kill_t > 30.0 and _free("op_quiet_02"):
		pick = "op_quiet_02"
	elif transit and calm and nest == nests.size() - 1 and _losses() == 0 and _free("op_humour_03") and radio.speaker_ok("02"):
		pick = "op_humour_03"
		then = "op_humour_02"
	elif calm and now > 300.0 and _free("op_tired_03"):
		pick = "op_tired_03"
	elif calm and now > 420.0 and _free("op_tired_me"):
		pick = "op_tired_me"
		me = true
	if pick == "":
		return
	_amb_t = now
	_queue(pick, 0.0, 6.0, me, then)


## Not said yet, and its speaker can still talk.
func _free(id: String) -> bool:
	return radio.EVENTS.has(id) and not radio.event_said(id) and not m._me_said.has(id) \
		and radio.speaker_ok(String(radio.EVENTS[id][0]))


# --- LASERJAGD: the other flights, the commit point, the divert, the regiment ---

## The other flights' timelines: their calls go out (queued, when there's air), their status
## changes, and now and then a beam or a flash far off in their direction.
func _wings_tick() -> void:
	for w in wings:
		var ev: Array = w["events"]
		while int(w["next"]) < ev.size() and m.mission_t >= float(ev[int(w["next"])][0]):
			var e: Array = ev[int(w["next"])]
			w["next"] = int(w["next"]) + 1
			_queue(String(e[1]), 0.0, 45.0)
			if e.size() > 2:
				w["status"] = String(e[2])
			if e.size() > 3:
				_far_fx(w["target"], String(e[3]))
			if radio._log:
				LogBatch.out("OP %.1f WING %s: %s (%s)" % [m.mission_t, w["name"], e[1], w["status"]])


## Our nest is down and the failing flight is gone: CP sends us to its nest.
func _divert_tick() -> void:
	var dv: Dictionary = data.get("divert", {})
	if dv.is_empty() or _divert_done or nest <= int(dv.get("after_nest", 0)) or nest >= nests.size():
		return
	for w in wings:
		if w["name"] == String(dv.get("wing", "")) and (w["status"] != "LOST" or int(w["next"]) < (w["events"] as Array).size()):
			return
	_divert_done = true
	_prop_mark("divert")
	var d := 1.0
	for id in dv.get("calls", []):
		_queue(String(id), d, 40.0)
		d += 0.5
	if radio._log:
		LogBatch.out("OP %.1f DIVERT to %s" % [m.mission_t, nests[nest]["name"]])


## The bombers' commit point: a minute's warning, then (nests still alive) the strike is off.
func _commit_tick() -> void:
	if commit_t < 0.0 or nest >= nests.size():
		return
	var left: float = commit_t - m.mission_t
	if left <= 60.0 and not _window_said:
		_window_said = true
		_queue(String(data.get("window_call", "")), 0.0, 20.0)
	if left <= 0.0 and Net.is_host():
		_abort()
		Net.send_op_phase(nest, STATES.find("abort"))


func _abort() -> void:
	aborted = true
	_prop_mark("abort")
	state = "abort"
	_seq.clear()
	_queue(String(data.get("abort_call", "")), 0.5, 40.0)
	hud.debrief_title = "STRIKE ABORTED"
	_summary()
	m._results_t = 20.0
	if radio._log:
		LogBatch.out("OP %.1f STRIKE ABORTED (nest %d of %d still up)" % [m.mission_t, nest + 1, nests.size()])


## The debrief's line: every flight's result, the regiment's fate.
func _summary() -> void:
	if wings.is_empty() and reg.is_empty():
		return
	var parts := [String(mission.get("name", "")).trim_prefix("OPERATION: ")]
	parts.append("%s: %s" % [m.radio.flight_label() if m.radio != null else "TAKA", "NESTS DOWN" if nest >= nests.size() else "%d/%d NESTS" % [nest, nests.size()]])
	for w in wings:
		parts.append("%s: %s" % [w["name"], w["status"]])
	if not reg.is_empty():
		var a := _reg_alive()
		parts.append("%s: %s" % [reg.get("name", "ALLIES"), "LOST" if a == 0 else ("%d OF %d OUT" % [a, reg_units.size()] if reg_state == "saved" else "%d OF %d LEFT" % [a, reg_units.size()])])
	hud.debrief_sub = "   ".join(parts)


## Dead TSF where a nest's flight went down (dropped in as it wakes: no cost before).
func _spawn_wrecks(k: int) -> void:
	if k >= nests.size() or nests[k].get("_wrecked", false):
		return
	nests[k]["_wrecked"] = true
	var i := 0
	for w in nests[k].get("wrecks", []):
		i += 1
		var mm := MechModel.new(Color(0.62, 0.58, 0.5), Color(0.17, 0.2, 0.28), false, {}, i, MechModel.style_for({"role": "wreck"}))
		m.world_root.add_child(mm)
		mm.position = Vector3(float(w[0]), Terrain.height(float(w[0]), float(w[1])), float(w[1]))
		mm.rotation.y = deg_to_rad(float(w[2]) if w.size() > 2 else 0.0)
		mm.wreck(true)


## A beam or a flash far off toward another flight's fight: one mesh, placed a few km out on
## the bearing (the view doesn't reach their real distance), for a moment.
func _far_fx(target: Vector3, kind: String) -> void:
	if _fx == null:
		_fx = MeshInstance3D.new()
		_fx.mesh = BoxMesh.new()
		_fx_mat = StandardMaterial3D.new()
		_fx_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fx_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fx_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_fx.material_override = _fx_mat
		_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.world_root.add_child(_fx)
	var d := Vector3(target.x - p.pos.x, 0.0, target.z - p.pos.z)
	var dist := maxf(d.length(), 1.0)
	d /= dist
	var at := p.pos + d * minf(dist, 3600.0)
	at.y = Terrain.height(at.x, at.z)
	if kind == "beam":
		# A Laser-class beam going up off the horizon (they shoot at flyers: slanted, long).
		var tilt := Basis(d.cross(Vector3.UP).normalized(), 0.35)
		_fx.transform = Transform3D(tilt.scaled(Vector3(4.0, 700.0, 4.0)), at + tilt * Vector3(0, 350.0, 0))
		_fx_mat.albedo_color = Color(1.0, 0.45, 0.3, 1.0)
		_fx_len = 0.7
	else:
		_fx.transform = Transform3D(Basis().scaled(Vector3(90.0, 45.0, 90.0)), at + Vector3(0, 20.0, 0))
		_fx_mat.albedo_color = Color(1.0, 0.75, 0.4, 1.0)
		_fx_len = 0.5
	_fx_t = _fx_len
	_fx.visible = true


func _fx_tick(dt: float) -> void:
	if _fx == null or _fx_t <= 0.0:
		return
	_fx_t -= dt
	_fx_mat.albedo_color.a = clampf(_fx_t / _fx_len, 0.0, 1.0)
	_fx.visible = _fx_t > 0.0


func _reg_setup() -> void:
	var a: Array = reg["at"]
	reg_pos = Vector3(float(a[0]), Terrain.height(float(a[0]), float(a[1])), float(a[1]))
	for g in m.allies.groups:
		if String(g["name"]) in reg.get("groups", []):
			reg_units.append_array(g["units"])
	var bi := int(reg.get("blob", -1))
	if bi >= 0 and bi < swarm.blobs.size():
		_reg_flank = swarm.blobs[bi]
		_reg_flank_n = maxi((_reg_flank["creatures"] as Array).size(), 1)


func _reg_alive() -> int:
	var n := 0
	for u in reg_units:
		if u.alive:
			n += 1
	return n


func _flank_frac() -> float:
	if _reg_flank.is_empty():
		return 1.0
	var n := 0
	for c in _reg_flank["creatures"]:
		if Swarm.balive(c):
			n += 1
	return float(n) / _reg_flank_n


func _reg_say(key: String, delay := 0.0, urgent := false) -> void:
	var id := String(reg.get("calls", {}).get(key, ""))
	if id == "" or _reg_said.has(key):
		return
	_reg_said[key] = true
	if urgent:
		radio.event(id, true, true)  # it cuts in: an open channel, someone screaming for help
	else:
		_queue(id, delay, 30.0)


## The overrun regiment: the call, the order, and what happens to them.
func _regiment_tick(dt: float) -> void:
	if reg_state == "saved" or reg_state == "lost":
		return
	var now: float = m.mission_t
	var alive := _reg_alive()
	if reg_state == "":
		if _flat(reg_pos) < float(reg.get("call_r", 5000.0)) and p.alive and alive > 0:
			reg_state = "called"
			_reg_alive0 = alive
			var at: Array = reg.get("attrition", [45.0, 13.0])
			_reg_next_loss = now + float(at[0])
			_reg_say("call", 0.0, true)
			_reg_say("react", 3.0)
			_reg_say("order", 5.0)
			_reg_say("lead", 6.0)
			if radio._log:
				LogBatch.out("OP %.1f REGIMENT calls (%d of %d alive)" % [now, alive, reg_units.size()])
		return
	# The wave keeps rolling onto them (host; a formation would otherwise halt and turn on the
	# wing the moment a pilot came within reach): its centre stops on top of them.
	if Net.is_host() and not _reg_flank.is_empty() and not _reg_flank.get("asleep", false):
		var fp: Vector3 = _reg_flank["pos"]
		var to := Vector3(reg_pos.x - fp.x, 0.0, reg_pos.z - fp.z)
		if to.length() > 90.0:
			swarm.move_formation(_reg_flank, fp + to.normalized() * minf(float(reg.get("wave_speed", 12.0)) * dt, to.length() - 90.0))
	var near := p.alive and _flat(reg_pos) < float(reg.get("help_r", 1300.0))
	if near:
		_reg_near_t += dt
		_reg_help_t += dt
		_reg_say("help", 0.5)
		if _reg_near_t > 10.0:
			_reg_say("reprimand", 0.0)
		if _reg_near_t > 25.0:
			_reg_say("back", 0.0)
	if alive == 0:
		reg_state = "lost"
		_reg_say("lost", 6.0)
		if radio._log:
			LogBatch.out("OP %.1f REGIMENT LOST" % now)
		return
	if _reg_help_t > 5.0 and _flank_frac() < float(reg.get("saved_frac", 0.3)):
		reg_state = "saved"
		_reg_say("saved", 0.5)
		for g in reg.get("groups", []):
			m.allies.order(String(g), "retreat", reg.get("retreat_to"))
		if radio._log:
			LogBatch.out("OP %.1f REGIMENT SAVED: %d of %d out (wave at %.0f%%)" % [now, alive, reg_units.size(), _flank_frac() * 100.0])
		return
	# Nobody at their side: they die one vehicle at a time (host; the allies sync the wrecks).
	if Net.is_host() and not near and now >= _reg_next_loss:
		_reg_next_loss = now + float(reg.get("attrition", [45.0, 13.0])[1])
		var live := reg_units.filter(func(u): return u.alive)
		m.allies._destroy(live.pick_random(), "overrun")
		alive -= 1
	var lost := _reg_alive0 - alive
	if alive == 1:
		_reg_say("last", 0.0, true)
	elif lost >= 3:
		_reg_say("tanks", 0.0)
	elif lost >= 2:
		_reg_say("fight", 0.0)
	elif lost >= 1 and not near:
		_reg_say("again", 0.0)


# --- the propellant log (--proplog) ---

## Burn bookkeeping: NOE transit (per km, boost share) and the fights (per minute).
func _prop_track(dt: float) -> void:
	var burnt: float = maxf(float(_pl["last"]) - p.propellant, 0.0) if float(_pl["last"]) >= 0.0 else 0.0
	if float(_pl["last"]) < 0.0:
		_prop_mark("start")
	_pl["last"] = p.propellant
	if not p.alive:
		if not _pl_dead:
			_pl_dead = true
			_prop_mark("DEAD (%s)" % p.cause)
		return
	if state == "transit" and p.noe:
		_pl["cruise_km"] += Vector2(p.vel.x, p.vel.z).length() * dt / 1000.0
		_pl["cruise_burn"] += burnt
		_pl["cruise_s"] += dt
		if p.boosting:
			_pl["boost_s"] += dt
	elif not p.noe and (state == "assault" or _ap_helping or _reg_near_t > 0.0 and reg_state == "called"):
		_pl["fight_s"] += dt
		_pl["fight_burn"] += burnt
		if p.hover:
			_pl["hover_s"] += dt
	if nest < nests.size() and not (_pl["at"] as Dictionary).has(nest) and _flat(nests[nest]["centre"]) < 1300.0:
		_pl["at"][nest] = true
		_prop_mark("at nest %d" % nest)
	_pl_t += dt
	if _pl_t >= 30.0:
		_pl_t = 0.0
		_prop_mark("tick")


func _prop_mark(tag: String) -> void:
	if not _plog:
		return
	var km: float = _pl["cruise_km"]
	var fm: float = float(_pl["fight_s"]) / 60.0
	LogBatch.out("PROPLOG %.1f %-14s prop %5.1f%%  | NOE %.1f km %.1f%% (%.2f%%/km, boost %.0f%% of %.0f s) | fight %.1f min %.1f%% (%.1f%%/min, hover %.0f s) | scale %.2f" % [
		m.mission_t, tag, p.propellant, km, _pl["cruise_burn"], float(_pl["cruise_burn"]) / maxf(km, 0.01),
		100.0 * float(_pl["boost_s"]) / maxf(float(_pl["cruise_s"]), 0.01), _pl["cruise_s"],
		fm, _pl["fight_burn"], float(_pl["fight_burn"]) / maxf(fm, 0.01), _pl["hover_s"], p.burn_scale])


# --- the ace autopilot for the whole operation (--auto=full) ---

## Flies the operation like a good pilot: NOE between nests (boost in long burns on the heat
## gauge, through main._gate_boost), hops Destroyer lines and obstacles, drops into hover at
## each nest and fights through to the Laser-class with the cannons, then runs for the rally
## point, lands and turns to watch the bombers.
func autopilot(a: Dictionary) -> Dictionary:
	# --help-regiment: go to the overrun regiment's aid first (fight there till it's decided).
	var helping := _help_mode and nest == 0 and state == "transit" and not reg.is_empty() and reg_state in ["", "called"] and _reg_near_t < 90.0  # (it gives up after 90 s)
	if helping != _ap_helping:
		_ap_helping = helping
		_ace_fight = false
		_hud()
	var wp: Vector3 = hud.waypoint
	var to := wp - p.pos
	var dist := Vector2(to.x, to.z).length()
	if nest < nests.size() and dist < 1300.0:
		_ace_fight = true
	var mode := "fight" if _ace_fight else "approach"
	if nest >= nests.size():
		mode = "approach" if dist > 260.0 and _ace_hold_t <= 0.0 else "watch"
	m._ace_phase = mode
	var steer_to := wp
	match mode:
		"approach":
			if p.hover:
				p.set_hover(false)
			a["noe"] = true
			a["w"] = 1.0
			# Boost on the long legs only, and never into the reserve: the nests need the hover.
			a["boost"] = p.heat < (85.0 if m._auto_boost else 35.0) and dist > 4000.0 and nest == 0 and p.propellant > 75.0
			var hs := Vector2(p.vel.x, p.vel.z).length()
			if (nest >= nests.size() and dist < 1400.0 and hs > 25.0) or (nest < nests.size() and dist < 2000.0 and hs > 110.0):
				a["w"] = -1.0  # running in to the rally point, or into a nest at a fighting pace: brake
				a["boost"] = false
			var hv := Vector3(p.vel.x, 0, p.vel.z)
			var dline := swarm.destroyer_ahead(p.pos, hv.normalized(), 900.0) if hv.length() > 1.0 else INF
			var top: float = m._obstacle_top(hv, 900.0)
			var need := maxf(30.0 if dline < INF else 0.0, top - p.ground_h + 12.0)
			a["jump"] = p.agl < need and lasers.margin > 12.0
			if top > p.ground_h and p.agl < top - p.ground_h + 4.0 and lasers.margin <= 12.0:
				_tree_block_t = 0.8  # can't hop it under the ceiling: swerve
			a["descend"] = (need <= 0.0 and p.agl > 9.0) or lasers.level >= 2
			a["fire"] = not swarm.near(p.pos, 400.0).is_empty()
		"fight":
			a["noe"] = false
			if not p.hover and p.propellant > 15.0:
				p.set_hover(true)
			var hvf := Vector3(p.vel.x, 0, p.vel.z)
			a["w"] = 1.0 if dist > 120.0 and hvf.length() < 75.0 else 0.0  # fast enough that they can't catch you, slow enough to miss the trees
			a["d"] = 1.0 if fmod(m.mission_t, 2.6) < 0.08 and p.propellant > 35.0 else 0.0  # jink now and then, fuel allowing
			var dline := (hvf.length() > 1.0 and swarm.destroyer_ahead(p.pos, hvf.normalized(), maxf(250.0, hvf.length() * 3.0)) < INF) or swarm.destroyer_charging(p.pos)
			p.hover_alt = 4.0
			var tree_top: float = m._obstacle_top(hvf, maxf(180.0, hvf.length() * 3.0))
			if tree_top > p.ground_h:
				p.hover_alt = maxf(p.hover_alt, tree_top - p.ground_h + 6.0)
			# Under the laser ceiling: in the hills one hop can put you in a nest's sight...
			var room: float = lasers.ceiling - p.ground_h - 4.0
			p.hover_alt = clampf(p.hover_alt, 2.0, maxf(room, 2.0))
			if lasers.level >= 2:
				p.hover_alt = 2.0
			if tree_top > p.ground_h and tree_top - p.ground_h + 6.0 > p.hover_alt + 1.0:
				_tree_block_t = 0.8  # trees ahead we can't clear under the ceiling: swerve round them
			# ...except over a Destroyer's charge: nothing low survives that, and the hop is
			# over long before a Laser-class finishes charging.
			if dline:
				p.hover_alt = clampf(room, 20.0, 26.0)  # a Destroyer stands 16 m
				if room < 20.0:
					a["d"] = 1.0 if fmod(m.mission_t, 0.5) < 0.05 else 0.0  # no sky to hop into: shove aside
			if p.latched >= 2 or (p.latched >= 1 and p.propellant > 40.0):
				# Tank-class on the hull: hard shoves to throw them off, before there are enough
				# of them to drag the machine down.
				a["d"] = (1.0 if fmod(m.mission_t, 0.8) < 0.4 else -1.0) if fmod(m.mission_t, 0.4) < 0.05 else 0.0
			if lasers.charge > 0.3:
				p.hover_alt = 2.0  # a Laser-class is charging on us: down, whatever else is coming
			a["jump"] = a.get("d", 0.0) != 0.0  # D (or A) + Space: the shove is a jet dash that way
			var tgt: Dictionary = {}
			for l in swarm.nest_lasers(nest):
				if Swarm.bpos(l).distance_to(p.pos) < 650.0:
					tgt = l
			if tgt.is_empty():
				tgt = swarm.nearest_active(p.pos + Vector3(to.x, 0, to.z).normalized() * 60.0, 220.0)
			m.weapons.use_pintles = not tgt.is_empty() and Swarm.bkind(tgt) in ["laser", "grappler", "destroyer"]
			if not tgt.is_empty():
				var tp: Vector3 = Swarm.bpos(tgt) + Vector3(0, 1.5, 0)
				steer_to = tp
				var dd := tp - (p.pos + Vector3(0, 13.0, 0))
				p.aim_pitch = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-40), deg_to_rad(30))
				a["fire"] = true
			else:
				p.aim_pitch = 0.0
				a["fire"] = false
		"watch":
			# At the rally point: down on the legs, turned to the last nest, watching.
			_ace_hold_t = 1.0
			a["noe"] = false
			if p.hover:
				p.set_hover(false)
			a["w"] = 0.0
			a["fire"] = false
			p.aim_pitch = deg_to_rad(8.0)
			steer_to = nests[nests.size() - 1]["centre"]
	var d2 := steer_to - p.pos
	_tree_block_t -= get_physics_process_delta_time()
	if _tree_block_t > 0.0 and mode != "watch":
		d2 = d2.rotated(Vector3.UP, 0.8)
	a["turn"] = clampf(wrapf(atan2(-d2.x, -d2.z) - p.yaw, -PI, PI), -0.6, 0.6)
	if hud.results.size() > 0 and m.quit_at <= 0.0:
		m.quit_at = m.mission_t + 6.0
	return a
