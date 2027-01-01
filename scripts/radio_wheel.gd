class_name RadioWheel
extends Control
## The player's RADIO WHEEL (the Developer 2026-10-22: "pressing 6 brings up a radio hotwheel. First choice is
## who you are talking to ... or the whole flight, with the various generic bark options"). docs/radio_wheel.md.
##
##   6          the wheel: WHO   0 or your own number the whole flight ("Taka, this is Taka-4."), 1-n a flight slot ("Taka-1, ...")
##   then       WHAT  1 CATCHPHRASE  2 BATTLE CRY  3 RAGE  4 THANKS / NICE KILL  5 COVERING YOU
##                    7 I'M HIT  8 STEADY  9 GRIEF          (6 is the wheel's own key: it always closes it)
##   6 / Esc    close.  Mouse: with the cursor free, hover + click; captured, the wheel scrolls the highlight
##              and the middle button picks it. The game never pauses; flying goes on under it.
##
## The line (data/radio_lines_wheel.json): calls are the radio's own assembled calls (Radio._assemble: the
## callsign clips + the body in the pilot's voice), addressed to the pick; battle cries, rage and grief are
## free-form full takes (no callsign, like every scream). The pilot speaks hands-free.
##
## Anti-spam: COOLDOWN s between barks, BURST_N in BURST_WINDOW s at most; a bark never steps on a story
## line, CP or an order: it waits (HOLD_MAX s at most, then it's dropped) until the air has nothing that matters.
## Generated wingmates answer after it (PilotRadio.queue_reply: a "clear" reply, after the line is out and a
## human beat): who answers and with what is the host's pick (or solo's), so every machine hears the same.
## Co-op: a "rw" sortie event; a client's goes to the host, which checks it and relays it (with the replies) to
## everyone; the others hear it in the speaker's own pilot voice under their callsign ("H<slot>").
##
## FLIGHT ORDERS (the Developer 2026-12-22): 6, 0, 0 while you lead the flight: FOLLOW ME / DEFEND THAT POINT / STAY IN FORMATION /
## SPLIT IN TWO / NO ORDER, to the AI wing (scripts/lead_orders.gd).
##
## DANCE (the Developer 2026-12-23): 6, -, then 1-4: the machine dances (scripts/tsf_dance.gd). Not a call: nothing goes on the air.
##
## THE COMMAND SET (the Developer 2026-10-26: "any calls to command contain just instruction stuff, no grief barks"):
## WHO = 9 (CP) offers only the categories marked "cp_only" (procedural calls: REQUEST SUPPLY, WITHDRAWAL out of
## ammo / bingo / flight lost, REQUEST SUPPORT, REPORT objective done / heavy damage), each only while its condition
## holds (cmd_ok); the flight and the slots never see them. CP answers once the call is out and a human beat on
## (the host's, or solo's, _cp_answer): a withdrawal granted goes down StorySortie.withdraw (the SL's O / 0 call's own
## path: the flight's RTB, rtb_abort, a permitted withdrawal, never desertion), refused only for a real reason
## (support really coming, a timed hold's last seconds, the flight still loaded). Co-op: the client's bark reaches
## the host as any "rw"; the host's answer goes back as "rw" {k: "cp"} (NET_PROTOCOL 83).
##
## Cost when closed: nothing per frame (no _process, no drawing); _input only looks at a key press.

const DATA := "res://data/radio_lines_wheel.json"
const COOLDOWN := 4.0
const BURST_N := 3
const BURST_WINDOW := 25.0
const HOST_GAP := 2.5  # the host refuses a client's bark this soon after its last (a forged flood)
const IDLE_CLOSE := 6.0  # the wheel closes itself after this long untouched
const SILENT_S := 0.6  # an order with no recorded line: its acknowledgement comes this long and a beat after
const HOLD_MAX := 10.0  # a human's bark waits this long for the air (a real person said it: longer than a bark's usual 6 s)
const WHAT_KEYS := [1, 2, 3, 4, 5, 7, 8, 9]
const VOICES := ["bright", "cool", "hero", "deep", "h4", "tsf_m1", "tsf_m2", "tsf_m4", "tsf_m6", "tsf_f1", "tsf_f2", "tsf_f8"]
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const AMBER := Color(1.0, 0.68, 0.2)
const GREY := Color(0.6, 0.6, 0.6, 0.55)
const PANEL := Color(0.02, 0.06, 0.1, 0.72)
const HUMAN_COL := Color(0.45, 1.0, 0.75)

static var eat_five := false  # 5 was picked on the wheel: the sword's 5 ignores it till it's let go
static var _data := {}
static var live: RadioWheel = null  # (this mission's wheel: BarkContext's "cmd" need asks it)

# THE COMMAND SET's conditions (cmd_ok) and CP's answer (_cp_answer).
const WD_DRY := 0.08  # my rounds at or under this share of the load: WITHDRAWAL (OUT OF AMMO) is offered
const SUPPORT_R := 500.0  # REQUEST SUPPORT: SUPPORT_N+ living BETA within SUPPORT_R m (or BETA on the hull)
const SUPPORT_N := 12
const SUPPORT_GAP := 60.0  # s before REQUEST SUPPORT is offered again
const DMG_PART := 0.5  # REPORT HEAVY DAMAGE: a main part under this share, or the torso under DMG_TORSO
const DMG_TORSO := 0.65
const DMG_GAP := 90.0
const DMG_PARTS := ["head", "torso", "back", "l_arm", "r_arm", "l_leg", "r_leg"]
const FINAL_S := 20.0  # a timed hold with this little left: "it's almost over", no withdrawal
const CP_BEAT := Vector2(0.8, 1.4)  # CP answers this long after the call is out (the AI-reacts-after-radio rule)

var main: Node
var radio: Radio
var dance: TsfDance
var step := 0  # 0 closed, 1 WHO, 2 WHAT, 3 KILL ORDER, 4 FLIGHT ORDERS, 5 DANCE
var who := -1  # 0 the flight, n a slot
var hl := -1  # the highlighted item (mouse / wheel)
var _open_t := 0.0
var _font: Font
var _sent := PackedFloat64Array()  # when my last barks went (s, Time)
var _host_last := {}  # slot -> when the host last took a bark from it
var _pending: Array = []  # {at, id, sp, text, stream, key}: barks waiting for the air
var _await := {}  # radio id -> {key, len, plan, started}: barks queued, waiting to go on the air
var _plans := {}  # key -> plan (a client's: the host's relay)
var _seq := 0
var _pick := {}  # category id -> the last variant index said (never the same twice running)
var _rng := RandomNumberGenerator.new()
var _items: Array = []  # [{label, sub, key, val, ok, pos}] (built when it opens or steps)
var _log := "--radiolog" in OS.get_cmdline_user_args() or "--rwlog" in OS.get_cmdline_user_args()
var _test := ""  # --radio-wheel-test / --radio-wheel-mp=send|hear / --radio-wheel-shots=DIR
var _test_t := 0.0
var _test_stage := 0
var _test_seen := {}
var heard: Array = []  # (tests) [slot, category, text] of barks put on the air here


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {"categories": [], "lines": {}}
	return _data


## The wheel's clock: the radio's own (game time: its queue's staleness, a pause, all in step).
func now() -> float:
	return radio.t if radio != null else Time.get_ticks_msec() / 1000.0


func setup(m: Node) -> void:
	main = m
	radio = m.radio
	live = self
	dance = TsfDance.new()
	add_child(dance)
	dance.setup(m)
	_rng.randomize()
	_font = Game.own_font()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)
	# The calls join the radio's own (Radio._assemble builds them; a call is never stepped over: _priority).
	var lines: Dictionary = data()["lines"]
	for id in lines:
		var l: Dictionary = lines[id]
		if l.has("to") and not radio.CALLS.has(id):
			radio.CALLS[id] = l
	_preload(Pilots.flying_voice(), Net.my_slot)
	if Net.online():
		for s in Net.roster:
			if int(s) != Net.my_slot:
				_preload(_voice_of(int(s)), int(s))
	Net.sortie_ev.connect(_on_net)
	radio.line_started.connect(_on_line_started)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radio-wheel-test") or a.begins_with("--radio-wheel-supply") or a.begins_with("--radio-wheel-withdraw") or a.begins_with("--radio-wheel-dmg") or a.begins_with("--radio-wheel-mp=") or a.begins_with("--radio-wheel-shots="):
			_test = a.trim_prefix("--")
	if _test != "":
		set_process(true)
		LogBatch.out("RADIOWHEEL setup: %s voice %s slot %d (%s)" % [_test, Pilots.flying_voice(), Net.my_slot, Net.role])


func _exit_tree() -> void:
	if live == self:
		live = null


## A human pilot's voice key (their lounge look's "voice"; "tsf_m1" if unknown).
func _voice_of(slot: int) -> String:
	var lk = Net.looks.get(slot, {})
	var v := String(lk.get("voice", "")) if lk is Dictionary else ""
	return v if v in VOICES else "tsf_m1"


## Every clip one voice's barks can use, loading in the background now (no disk mid-fight).
func _preload(voice: String, slot: int) -> void:
	var wing := radio.flight_id().to_lower()
	var paths := []
	for id in data()["lines"]:
		var l: Dictionary = data()["lines"][id]
		if l.has("to"):
			paths.append("res://audio/radio/body/%s_%s.wav" % [id, voice])
		paths.append("res://audio/radio/%s_%s.wav" % [id, voice])
	var vk := "me_" + voice
	paths.append("res://audio/radio/cs/%s_%s_to_urgent.wav" % [vk, wing])
	for n in range(1, _wing_size() + 1):
		paths.append("res://audio/radio/cs/%s_%s%d_to_urgent.wav" % [vk, wing, n])
	paths.append("res://audio/radio/cs/%s_%s%d_from_urgent.wav" % [vk, wing, slot])
	var n_req := 0
	for p in paths:
		if ResourceLoader.exists(p) and not ResourceLoader.has_cached(p):
			ResourceLoader.load_threaded_request(p)
			n_req += 1
	if _log:
		LogBatch.out("RADIOWHEEL preload voice %s slot %d: %d clips" % [voice, slot, n_req])


func _wing_size() -> int:
	var n := clampi(int(radio.CS.get("wings", {}).get(radio.flight_id(), {}).get("size", 4)), 1, 9)
	for s in range(n + 1, Net.MAX_PILOTS + 1):
		if Net.is_human(s) or Net.left_flight.has(s):
			n = s  # (WING SIZE 8, list item 26: a human in 05-08 is one of the flight's numbers too)
	return n


# --- the wheel ---

## Can the wheel open now? "" if so, else why not (a toast).
func _refusal() -> String:
	var p = Game.player
	if p == null or not bool(p.alive):
		return "-"
	if radio.closed:
		return "-"
	if (main.comms != null and main.comms.typing) or TypingGuard.active():
		return "-"
	if main.pause_menu != null and main.pause_menu.is_open:
		return "-"
	if main.spectate != null and main.spectate.active:
		return "-"
	if radio.story_only or (radio.crisis and not _in_pod()) or radio.mourning or (Training.is_sim(Game.mission_id) and not (main.training != null and main.training.wheel_ok())):
		return "RADIO: THE NET IS NOT YOURS RIGHT NOW"
	var t := now()
	if t < _tx_until or _mine_waiting():
		return "RADIO: STILL TRANSMITTING"  # (one key, one transmission: the last bark isn't out yet)
	var last := maxf(_sent[_sent.size() - 1] if not _sent.is_empty() else -100.0, _tx_until)
	if t - last < COOLDOWN:
		return "RADIO: KEEP THE NET CLEAR (%.0f s)" % ceilf(COOLDOWN - (t - last))
	var n := 0
	for s in _sent:
		if t - s < BURST_WINDOW:
			n += 1
	if n >= BURST_N:
		return "RADIO: KEEP THE NET CLEAR"
	return ""


func _toast(text: String) -> void:
	if text != "-" and main.hud != null:
		main.hud.toast(text, 1.6)


func open() -> void:
	var why := _refusal()
	if why != "":
		_toast(why)
		return
	var pod := _in_pod()
	step = 2 if pod else 1  # (the pod: one ring, its own calls, to the whole flight)
	who = 0 if pod else -1
	hl = -1
	_open_t = now()
	_build_items()
	visible = true
	set_process(true)
	queue_redraw()
	if _log:
		LogBatch.out("RADIOWHEEL open (%s)" % ("POD" if pod else "WHO"))


func close() -> void:
	step = 0
	visible = false
	if _idle():
		set_process(false)


## Nothing left for _process to do (closed, nothing waiting for the air, no CP answer or supply call due).
func _idle() -> bool:
	return step == 0 and _pending.is_empty() and _test == "" and _supply_at < 0.0 and _cmd_q.is_empty()


## THE POD'S CALLS (the Developer's playtest 2026-11-27 #5, in the landed pod: "let me open radio and scream for help lol"). Ejected,
## the radio is in its crisis (Radio.set_crisis: only the crisis set gets through), which shut the wheel: "THE NET IS NOT YOURS RIGHT
## NOW". In the pod the wheel now opens on one ring of the pilot's own emergency calls, lines the radio already has and lets through a
## crisis (no new takes), each only while it's true: [key, label, sub, the radio's event]. (me_getoff, "get them off me", isn't one of
## them: THE BARK CONTEXT's "latched" need reads the machine's hull, not the pod's, and holds it there.)
const POD_CALLS := [[1, "MAYDAY", "I'M DOWN!", "me_down"], [2, "THEY'RE GETTING IN", "BETA AT THE POD", "me_breach"]]
const POD_CALL := -10  # (WHAT: POD_CALL - i is POD_CALLS[i])


## In the ejected pod, alive, no death under way: the pod's ring.
func _in_pod() -> bool:
	var p = Game.player
	if p == null or not bool(p.alive) or String(p.phase) != "pod":
		return false
	var lr = main.get("last_resort")
	return lr != null and is_instance_valid(lr) and float(lr._death_t) < 0.0


func _pod_call_ok(id: String) -> bool:
	var lr = main.get("last_resort")
	if id == "me_breach" and not (lr != null and int(lr.pod_eaters()) > 0):
		return false  # (true only with BETA at the pod: its gnawers, or any within LastResort.POD_EAT_R)
	return radio.EVENTS.has(id)


## A pod call goes out: the radio's own event (the pilot's voice, the crisis set), under the wheel's anti-spam.
func _pod_call(i: int) -> void:
	var id := String(POD_CALLS[i][3])
	if not _in_pod() or not _pod_call_ok(id):
		return
	_sent.append(now())
	if _sent.size() > 8:
		_sent.remove_at(0)
	_tx_until = now() + maxf(float(radio.line_length(id)), 1.0)
	radio.event(id, true, true)
	if _log:
		LogBatch.out("RADIOWHEEL pod call %s" % id)


func _build_items() -> void:
	_fill_items()
	if PadInput.using:
		pad(1)  # (a controller has no digits: a choice lit from the start)


func _fill_items() -> void:
	_items.clear()
	if _in_pod():
		for i in POD_CALLS.size():
			var pc: Array = POD_CALLS[i]
			_items.append({"label": String(pc[1]), "sub": String(pc[2]), "key": int(pc[0]), "val": POD_CALL - i, "ok": _pod_call_ok(String(pc[3]))})
		_items.append({"label": "BEACON", "sub": "TURN OFF" if Distress.mine_on() else "TURN ON", "key": POD_CALLS.size() + 1, "val": POD_CALL - POD_CALLS.size(), "ok": Distress.can_toggle()})
	elif step == 1:
		var fl: String = radio.flight_label()
		_items.append({"label": "ALL", "sub": fl + " FLIGHT", "key": 0, "val": 0, "ok": true})
		for n in range(1, _wing_size() + 1):
			var st := _slot_state(n)
			var nm: String = main.hud.callsign(n).get_slice("  ", 1) if main.hud != null else ""
			# Your own number is the whole flight too (the Developer 2026-10-22: Taka-4 pressing 6-4 talks to the squad).
			if st == "me":
				_items.append({"label": "%s-%d" % [fl, n], "sub": "YOU: ALL " + fl, "key": n, "val": 0, "ok": true})
				continue
			_items.append({"label": "%s-%d" % [fl, n], "sub": nm if st == "up" else "DOWN", "key": n, "val": n, "ok": st == "up"})
		if _cp_up():
			_items.append({"label": "CP", "sub": "COMMAND POST", "key": CP_KEY, "val": CP, "ok": true})
		_items.append({"label": "DANCE", "sub": "YOUR TSF", "key": DANCE_KEY, "val": DANCE, "ok": true})
		_items.append({"label": "BEACON", "sub": "TURN OFF" if Distress.mine_on() else "TURN ON", "key": BEACON_KEY, "val": BEACON, "ok": Distress.can_toggle()})
	elif step == 5:
		for i in LobbyDance.CLIPS.size():
			_items.append({"label": LobbyDance.NAMES[i], "sub": "", "key": i + 1, "val": i, "ok": true})
		if dance.dancing():
			_items.append({"label": "STOP", "sub": "", "key": 0, "val": -1, "ok": true})
	elif step == 3:
		var cats3: Array = data()["categories"]
		for i in cats3.size():
			if String(cats3[i].get("order", "")) != "":
				_items.append({"label": String(cats3[i]["label"]), "sub": String(cats3[i].get("sub", "")), "key": int(cats3[i]["key"]), "val": i, "ok": true})
	elif step == 4:
		var cats4: Array = data()["categories"]
		for i in cats4.size():
			var fo := String(cats4[i].get("flight_order", ""))
			if fo != "":
				_items.append({"label": String(cats4[i]["label"]), "sub": String(cats4[i].get("sub", "")), "key": int(cats4[i]["key"]), "val": i, "ok": fo != "none" or LeadOrders.mode != ""})
	elif who == CP:
		# THE COMMAND SET: procedural calls only, each while its condition holds (no battle cries or grief to command).
		var cats_cp: Array = data()["categories"]
		for i in cats_cp.size():
			var c: Dictionary = cats_cp[i]
			if not bool(c.get("cp_only", false)):
				continue
			var cmd := String(c.get("cmd", ""))
			if cmd == "":
				if _supply_ok():
					_items.push_front({"label": String(c["label"]), "sub": "ONE SALVO A SORTIE", "key": int(c["key"]), "val": i, "ok": true})
			elif cmd_ok(cmd, Net.my_slot):
				_items.append({"label": String(c["label"]), "sub": String(c.get("sub", "")), "key": int(c["key"]), "val": i, "ok": true})
		if _items.is_empty():
			_items.append({"label": "NOTHING TO SEND", "sub": "NO CALL FITS NOW", "key": -1, "val": -1, "ok": false})
	else:
		var cats: Array = data()["categories"]
		if who <= 0 and _kill_order_open():
			_items.push_front({"label": "KILL ORDER", "sub": "STRIKE / GRIND", "key": 0, "val": KILL_ORDER, "ok": true})
		elif who <= 0 and LeadOrders.open():
			_items.push_front({"label": "FLIGHT ORDERS", "sub": "TO YOUR WING", "key": 0, "val": FLIGHT_ORDERS, "ok": true})
		for i in cats.size():
			var c: Dictionary = cats[i]
			if String(c.get("order", "")) != "" or c.has("flight_order") or bool(c.get("cp_only", false)):
				continue  # (the KILL ORDER's own ring: step 3; the COMMAND set: CP's ring only)
			_items.append({"label": String(c["label"]), "sub": "", "key": int(c["key"]), "val": i, "ok": true})
	# Round the ring: the first at the top, clockwise.
	for i in _items.size():
		var a := -PI * 0.5 + TAU * float(i) / float(_items.size())
		_items[i]["pos"] = Vector2(cos(a), sin(a))


const CP := 99  # (who: the command post)
const DANCE := -4  # (WHO: not a call, the machine's dances: step 5)
const BEACON := -5  # (WHO: not a call, your DISTRESS BEACON's switch: scripts/distress.gd)
const BEACON_KEY := -3  # (the = / + key, drawn as "+")
const DANCE_KEY := -2  # (the - key, drawn as "-": the digits are the flight's, 5-8 a big wing's)
const FLIGHT_ORDERS := -3  # (WHAT: the flight lead's FLIGHT ORDERS ring, scripts/lead_orders.gd; key 0 while no KILL ORDER is up)
const KILL_ORDER := -2  # (WHAT: the flight lead's KILL ORDER ring, THE KILL DOCTRINE: scripts/kill_doctrine.gd)


## Is this pilot the flight's lead with a Laser-class kill's doctrine still to pick (Story.kd_pick_open)?
func _kill_order_open() -> bool:
	var st = main.story
	return st != null and is_instance_valid(st) and st.has_method("kd_pick_open") and bool(st.kd_pick_open())
const CP_KEY := 9  # (WHO's key for CP: the flights are 1-4, a story's up to 7)


## Is there a CP on this mission's net to talk to?
func _cp_up() -> bool:
	return radio.speaker_ok("CP") and _wing_size() < CP_KEY


## The mission's resupply module (LASERJAGD's guns), if it has one.
func _resupply() -> Resupply:
	var st = main.story
	if st == null or not is_instance_valid(st):
		return null
	return st.rs as Resupply


## The emergency supply salvo can be called (Resupply's own rules: its guns, the salvo not used, none on the way).
func _supply_ok() -> bool:
	var rs := _resupply()
	return rs != null and rs.request_available()


## "me", "up" (a living mate, AI or human), "down" (dead / no one in it).
func _slot_state(n: int) -> String:
	if n == Net.my_slot:
		return "me"
	if Net.online() and Net.is_human(n):
		return "up"
	for w in Game.wing:
		if int(w.slot) == n:
			return "up" if bool(w.alive) else "down"
	return "down"


func _choose(i: int) -> void:
	if i < 0 or i >= _items.size() or not bool(_items[i]["ok"]):
		return
	if int(_items[i]["val"]) == (BEACON if step == 1 else POD_CALL - POD_CALLS.size()):
		close()
		Distress.toggle()
		return
	if step == 1 and int(_items[i]["val"]) == DANCE:
		step = 5
		hl = -1
		_open_t = now()
		_build_items()
		queue_redraw()
		return
	if step == 5:
		var di := int(_items[i]["val"])
		close()
		if di < 0:
			dance.stop()
		else:
			dance.start(di)
		return
	if step == 1:
		who = int(_items[i]["val"])
		step = 2
		hl = -1
		_open_t = now()
		_build_items()
		queue_redraw()
		if _log:
			LogBatch.out("RADIOWHEEL who %d (WHAT)" % who)
		return
	var ci := int(_items[i]["val"])
	if ci <= POD_CALL:
		close()
		_pod_call(POD_CALL - ci)
		return
	if step == 2 and ci == KILL_ORDER:
		step = 3
		hl = -1
		_open_t = now()
		_build_items()
		queue_redraw()
		if _log:
			LogBatch.out("RADIOWHEEL KILL ORDER (STRIKE / GRIND)")
		return
	if step == 2 and ci == FLIGHT_ORDERS:
		step = 4
		hl = -1
		_open_t = now()
		_build_items()
		queue_redraw()
		if _log:
			LogBatch.out("RADIOWHEEL FLIGHT ORDERS")
		return
	if step == 4:
		close()
		_flight_order(ci)
		return
	var order := String(data()["categories"][ci].get("order", "")) if step == 3 else ""
	close()
	_bark(ci)
	if order != "":
		# THE KILL DOCTRINE: the flight lead's pick (the host decides: a client sends it, NET_PROTOCOL 82)
		if Net.online() and Net.role == "client":
			Net.send_sortie_ev("kd_pick", {"d": order})
		elif main.story != null and is_instance_valid(main.story):
			main.story.kd_player_pick(order)
		if _log:
			LogBatch.out("RADIOWHEEL KILL ORDER %s" % order.to_upper())


func _input(event: InputEvent) -> void:
	if event is InputEventKey and TypingGuard.active():
		if step != 0:
			close()  # (a line opened over the wheel: it shuts, the digits are the line's)
		return  # (typing: 6 and the digits are letters, not orders)
	if step == 0:
		if ((event is InputEventKey and not event.echo) or event is InputEventMouseButton or event is InputEventAction) and event.pressed and event.is_action_pressed("radio_wheel"):  # (a mouse button too: KEY BINDINGS)
			open()
			if step != 0:
				get_viewport().set_input_as_handled()
		elif eat_five and event is InputEventKey and not event.pressed and event.is_action("sword"):
			eat_five = false
		return
	if event is InputEventAction:  # (the controller's own button for it, pressed again)
		if event.is_action_pressed("radio_wheel"):
			close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if not event.pressed:
			if event.is_action("sword"):
				eat_five = false
			return
		if event.echo:
			get_viewport().set_input_as_handled()
			return
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if event.is_action_pressed("radio_wheel") or k == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		var d := -1
		if k >= KEY_0 and k <= KEY_9:
			d = k - KEY_0
		elif k >= KEY_KP_0 and k <= KEY_KP_9:
			d = k - KEY_KP_0
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			d = DANCE_KEY
		elif k == KEY_EQUAL or k == KEY_KP_ADD:
			d = BEACON_KEY
		if d >= 0 or d == DANCE_KEY or d == BEACON_KEY:
			get_viewport().set_input_as_handled()
			if event.is_action("sword"):
				eat_five = true  # (the sword's key, 5 by default, is read each tick: not this press)
			for i in _items.size():
				if int(_items[i]["key"]) == d:
					_choose(i)
					break
		return
	if event is InputEventMouseMotion and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var h := _item_at(event.position)
		if h != hl:
			hl = h
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var b: int = event.button_index
		if event.is_action_pressed("radio_wheel"):  # (rebound to a mouse button: it closes it too)
			close()
			get_viewport().set_input_as_handled()
		elif b == MOUSE_BUTTON_WHEEL_UP or b == MOUSE_BUTTON_WHEEL_DOWN:
			hl = posmod((hl if hl >= 0 else -1) + (1 if b == MOUSE_BUTTON_WHEEL_DOWN else -1), _items.size())
			_open_t = now()
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif b == MOUSE_BUTTON_MIDDLE and hl >= 0:
			get_viewport().set_input_as_handled()
			_choose(hl)
		elif b == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			var h := _item_at(event.position)
			if h >= 0:
				get_viewport().set_input_as_handled()
				_choose(h)


## The controller (PadInput): d = +1 / -1 the next / last item that can be picked, 0 says the one that's lit.
func pad(d: int) -> void:
	if d == 0 and hl >= 0:
		_choose(hl)
		d = 1 if step != 0 and hl < 0 else 0  # (on to SAY WHAT: its first item lit)
	elif d == 0:
		d = 1
	if d == 0 or _items.is_empty():
		return
	if hl < 0 and d < 0:
		hl = 0
	for i in _items.size():
		hl = posmod(hl + d, _items.size())
		if bool(_items[hl]["ok"]):
			break
	_open_t = now()
	queue_redraw()


## The controller's stick points at a choice (right and down positive, as the screen).
func point(v: Vector2) -> void:
	var best := -1
	var top := -2.0
	for i in _items.size():
		var d := ((_items[i]["pos"] as Vector2) * RING).normalized().dot(v.normalized())
		if d > top:
			top = d
			best = i
	_open_t = now()
	if best != hl:
		hl = best
		queue_redraw()


## The controller's B: back a ring, or shut.
func pad_back() -> void:
	if step <= 1 or _in_pod():
		close()
		return
	step = 2 if step == 3 or step == 4 else 1
	hl = -1
	_open_t = now()
	_build_items()
	queue_redraw()


# --- drawing (only while open, only when something changes) ---

## Left of the reticle, under the roster and objective (over the speed readout while it's up): clear of the aim.
func _centre() -> Vector2:
	var vs := get_viewport_rect().size
	return Vector2(maxf(vs.x * 0.27, RING.x + BOX.x * 0.5 + 16.0), vs.y * 0.6)


const RING := Vector2(190, 118)  # the ring's half-width / half-height (an ellipse: eight boxes never touch)
const BOX := Vector2(138, 32)


func _radius() -> float:
	return RING.y


func _item_rect(i: int) -> Rect2:
	var p: Vector2 = _centre() + (_items[i]["pos"] as Vector2) * RING
	return Rect2(p - BOX * 0.5, BOX)


func _item_at(pos: Vector2) -> int:
	for i in _items.size():
		if _item_rect(i).grow(4).has_point(pos):
			return i
	return -1


func _draw() -> void:
	if step == 0:
		return
	var f := _font
	var c := _centre()
	var r := _radius()
	draw_set_transform(c, 0.0, Vector2(RING.x / RING.y, 1.0))
	draw_circle(Vector2.ZERO, r + 26.0, Color(PANEL, 0.55))
	draw_arc(Vector2.ZERO, r + 26.0, 0.0, TAU, 64, CYAN_DIM, 1.5)
	draw_set_transform(Vector2.ZERO)
	draw_arc(c, 46.0, 0.0, TAU, 40, CYAN_DIM, 1.0)
	var title := "RADIO - WHO?" if step == 1 else ("KILL ORDER - HOW?" if step == 3 else ("ORDERS - WHICH?" if step == 4 else ("DANCE - WHICH?" if step == 5 else "RADIO - SAY WHAT?")))
	draw_string(f, c + Vector2(-60, -4), Lang.t(title.get_slice(" - ", 0)), HORIZONTAL_ALIGNMENT_CENTER, 120, 13, AMBER)
	var sub := title.get_slice(" - ", 1) if step == 1 or step == 5 else (_who_label() + ":")
	draw_string(f, c + Vector2(-60, 14), Lang.t(sub), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, CYAN)
	for i in _items.size():
		var it: Dictionary = _items[i]
		var rr := _item_rect(i)
		var ok := bool(it["ok"])
		var col := CYAN if ok else GREY
		draw_rect(rr, PANEL)
		draw_rect(rr, AMBER if i == hl and ok else (CYAN_DIM if ok else GREY), false, 2.0 if i == hl else 1.0)
		var tx := 8.0 if PadInput.using else 22.0  # (no key numbers on a controller)
		if not PadInput.using:
			draw_string(f, rr.position + Vector2(6, 21), Lang.t(str(it["key"]) if int(it["key"]) >= 0 else ("+" if int(it["key"]) == BEACON_KEY else "-")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, AMBER if ok else GREY)
		var lab := String(it["label"])
		var two := String(it["sub"]) != ""
		draw_string(f, rr.position + Vector2(tx, 14 if two else 21), Lang.t(lab), HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 26, 13 if lab.length() < 16 else 11, col)
		if two:
			draw_string(f, rr.position + Vector2(tx, 27), Lang.who(String(it["sub"]).substr(0, 16)), HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 26, 10, Color(col, 0.75))
	var foot := Lang.t("[6] / [Esc] close")
	if PadInput.using:
		foot = "[%s] %s    [%s] %s" % [PadInput.code_name(JOY_BUTTON_A), Lang.t("PICK"), PadInput.code_name(JOY_BUTTON_B), Lang.t("BACK") if step > 1 and not _in_pod() else Lang.t("CLOSE")]
	draw_string(f, c + Vector2(-140, r + 44), foot, HORIZONTAL_ALIGNMENT_CENTER, 280, 11, CYAN_DIM)


func _who_label() -> String:
	if who <= 0:
		return radio.flight_label() + " FLIGHT"
	if who == CP:
		return "CP"
	return "%s-%d" % [radio.flight_label(), who]


func _process(_dt: float) -> void:
	if step != 0 and now() - _open_t > IDLE_CLOSE:
		close()
	if step != 0 and (Game.player == null or not bool(Game.player.alive)):
		close()
	if step != 0 and not _items.is_empty() and (int(_items[0]["val"]) <= POD_CALL) != _in_pod():
		close()  # (into or out of the pod with it up: the ring on screen isn't that seat's)
	if not _pending.is_empty():
		_pump()
	if _test != "":
		_test_tick()
	if _supply_at >= 0.0 and now() >= _supply_at:
		_supply_call()
	if not _cmd_q.is_empty():
		_cmd_tick()
	if _idle():
		set_process(false)


# --- the bark ---

## THE FLIGHT LEAD'S ORDER picked (scripts/lead_orders.gd): given, and said: a line of mine that fits, or none recorded yet
## (the HUD's text) and a wingman's word for it.
func _flight_order(ci: int) -> void:
	var fo := _order_of(ci)
	var no := LeadOrders.player_give(fo)
	if no != "":
		_toast(no)
		if _log:
			LogBatch.out("RADIOWHEEL FLIGHT ORDER %s refused: %s" % [fo, no])
		return
	who = 0
	if _log:
		LogBatch.out("RADIOWHEEL FLIGHT ORDER %s" % fo)
	_bark(ci)


## A category's flight order: "" is no order (called off), "-" not one of them.
func _order_of(ci: int) -> String:
	var fo := String(data()["categories"][ci].get("flight_order", "-"))
	return "" if fo == "none" else fo


## An order's call is on the air (id), or never will be ("", or none to say): the AI may take it up (host / solo).
func _order_out(cat_id: String, id: String) -> void:
	if cat_id.begins_with("fo_") and _authority():
		LeadOrders.go(id)


## Say category `ci` to `who` (my own pick): on my radio now, and to the others.
func _bark(ci: int) -> void:
	var cats: Array = data()["categories"]
	var cat: Dictionary = cats[ci]
	var ids: Array = cat["lines"]
	if ids.is_empty():
		_send_bark(ci, 0)  # (an order with no line of its own)
		return
	# (a line's "skip": voices whose take never passed QC; it's left out for them while another is there)
	var voice := Pilots.flying_voice()
	var ok := []
	var fit := []
	for k in ids.size():
		if _fits(data()["lines"][ids[k]]):
			fit.append(k)
	if fit.is_empty():
		fit = range(ids.size())
	for k in fit:
		if not voice in (data()["lines"][ids[k]].get("skip", []) as Array):
			ok.append(k)
	if ok.is_empty():
		ok = fit.duplicate()
	if ok.size() > 1:
		ok.erase(int(_pick.get(cat["id"], -1)))  # (never the same line twice running)
	var vi: int = ok[_rng.randi() % ok.size()]
	_pick[cat["id"]] = vi
	if String(cat.get("cmd", "")) != "":
		_cmd_last[String(cat["cmd"])] = now()  # (REQUEST SUPPORT / REPORT DAMAGE's gap, REPORT DONE's once)
	_sent.append(now())
	if _sent.size() > 8:
		_sent.remove_at(0)
	_send_bark(ci, vi)


func _send_bark(ci: int, vi: int) -> void:
	_seq += 1
	var msg := {"s": Net.my_slot, "w": who, "c": ci, "i": vi, "v": Pilots.flying_voice(), "n": _seq}
	if _order_of(ci) == "defend":
		msg["p"] = LeadOrders.point
	if Net.online() and Net.role == "client":
		Net.send_sortie_ev("rw", msg)  # the host checks it, plans the replies and relays it
	else:
		msg["r"] = _plan(Net.my_slot, who, ci)
		if Net.online():
			Net.send_sortie_ev("rw", msg)
	_play(msg, true)


## The replies (authority: the host / solo): [[slot, category, beat s], ...].
func _plan(speaker: int, to: int, ci: int) -> Array:
	var cat: Dictionary = data()["categories"][ci]
	var ai := []
	for s in PilotGen.slots():
		var n := int(s)
		if n != speaker and not (Net.online() and Net.is_human(n)) and PilotGen.covers("%02d" % n) and _slot_state(n) == "up":
			ai.append(n)
	if ai.is_empty() or to == CP:  # (CP answers a supply call itself: Resupply)
		return []
	var first := -1
	if to > 0:
		if not to in ai or _rng.randf() > 0.85:
			return []  # (a human addressed answers for themselves; a mate now and then just gets on with it)
		first = to
	else:
		if _rng.randf() > 0.75 and not bool(cat.get("sure", false)):
			return []
		first = ai[_rng.randi() % ai.size()]
	var choices: Array = cat.get("reply", ["ack"])
	if String(cat["id"]) == "cover" and to <= 0:
		choices = ["ack"]  # (thanks for cover goes to the one covered)
	var plan := []
	var c0 := String(choices[0] if choices.size() == 1 or _rng.randf() < 0.7 else choices[1 + _rng.randi() % (choices.size() - 1)])
	if not PilotRadio.can_cat(first, c0):
		c0 = String(choices[choices.size() - 1])
	plan.append([first, c0, snappedf(_rng.randf_range(0.7, 1.4), 0.01)])
	var echo := float(cat.get("echo", 0.0))
	if to <= 0 and ai.size() > 1 and _rng.randf() < echo:
		var others := ai.filter(func(x): return x != first)
		plan.append([others[_rng.randi() % others.size()], String(choices[_rng.randi() % choices.size()]), snappedf(_rng.randf_range(1.6, 2.6), 0.01)])
	return plan


## Put a bark on this machine's radio (mine, or another human's from the net).
func _play(msg: Dictionary, mine: bool) -> void:
	var cats: Array = data()["categories"]
	var ci := int(msg.get("c", -1))
	if ci < 0 or ci >= cats.size():
		return
	var ids: Array = cats[ci]["lines"]
	if ids.is_empty():
		# (an order with no line of its own: nothing on the air but a wingman's word for it)
		if msg.has("r"):
			_queue_replies(msg["r"], int(msg.get("s", Net.my_slot)), SILENT_S)
		elif mine:
			_started["%d:%d" % [int(msg.get("s", Net.my_slot)), int(msg.get("n", 0))]] = [now(), SILENT_S, Net.my_slot]
		_order_out(String(cats[ci]["id"]), "")
		return
	var id := String(ids[clampi(int(msg.get("i", 0)), 0, ids.size() - 1)])
	var l: Dictionary = data()["lines"][id]
	var slot := int(msg.get("s", Net.my_slot))
	var voice := String(msg.get("v", "tsf_m1"))
	if not voice in VOICES:
		voice = "tsf_m1"
	var to := int(msg.get("w", 0))
	var stream: AudioStreamWAV = null
	var text := "%s\n%s" % [l["ja"], l["en"]]
	if l.has("to"):
		var to_key := "flight" if to <= 0 else ("cp" if to == CP else "slot:%d" % to)
		var ks: int = radio._test_slot
		var kv: String = radio._test_voice
		radio._test_slot = slot
		radio._test_voice = voice
		var c: Array = radio._assemble(id, to_key)
		radio._test_slot = ks
		radio._test_voice = kv
		stream = c[0]
		if stream != null:
			text = c[1]
	if stream == null:  # free-form (or no body in this voice: the persona's full take)
		var path := "res://audio/radio/%s_%s.wav" % [id, voice]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStreamWAV
	var sp := "ME" if mine else _human_speaker(slot)
	var key := "%d:%d" % [slot, int(msg.get("n", 0))]
	if msg.has("r"):
		_plans[key] = msg["r"]
	_pending.append({"at": now(), "id": id, "sp": sp, "text": text, "stream": stream, "key": key, "slot": slot, "cat": String(cats[ci]["id"])})
	set_process(true)
	_pump()
	if _log:
		LogBatch.out("RADIOWHEEL %s bark slot %d -> %s: %s (%s, voice %s, %s)" % ["my" if mine else "net", slot, "ALL" if to <= 0 else str(to), id, String(cats[ci]["id"]), voice, "%.2f s" % stream.get_length() if stream != null else "no audio"])


## Another human's speaker id on the radio ("H2": their callsign on the pane, their face).
func _human_speaker(slot: int) -> String:
	var sp := "H%d" % slot
	var name: String = main.hud.callsign(slot) if main.hud != null else sp
	var e := {"name": name, "col": HUMAN_COL, "solo": true}
	var lk = Net.looks.get(slot, {})
	if lk is Dictionary and not (lk as Dictionary).is_empty():
		e["look"] = lk
	Radio.CAST[sp] = e
	if not radio.allowed.is_empty():
		radio.allowed[sp] = true  # (a story's narrowed net: the humans in it still talk)
	return sp


## Barks waiting for the air: one goes once nothing that matters is on (a story line, CP, an order, a
## call); too long a wait and it's dropped (the moment's gone).
func _pump() -> void:
	var i := 0
	while i < _pending.size():
		var b: Dictionary = _pending[i]
		var mine := String(b["sp"]) == "ME"
		if now() - float(b["at"]) > HOLD_MAX:
			_pending.remove_at(i)
			_order_out(String(b["cat"]), "")
			if mine:
				if String(b["cat"]) == "supply":
					_supply_at = now()  # (the call never got out: the request goes anyway, it's an emergency)
				_toast("RADIO: NET BUSY - CALL NOT SENT")
			elif _authority() and _cmd_of(String(b["cat"])) != "":
				_cmd_due(_cmd_of(String(b["cat"])), int(b["slot"]), 0.0, String(b["id"]))  # (another pilot's call: it went out on their own net; CP answers it)
			if _log:
				LogBatch.out("RADIOWHEEL dropped %s (the air never cleared)" % b["id"])
			continue
		if not _air_ok():
			return
		_pending.remove_at(i)
		var secs := (b["stream"] as AudioStreamWAV).get_length() if b["stream"] != null else 2.0
		_await[b["id"]] = {"key": b["key"], "len": secs, "slot": b["slot"], "cat": b["cat"], "text": b["text"], "sp": b["sp"], "q": now()}
		radio.say(String(b["id"]), String(b["sp"]), String(b["text"]), false, false, b["stream"])
		var cmd := _cmd_of(String(b["cat"]))
		if not mine and cmd != "" and _authority() and not radio.closed and not radio.playing(String(b["id"])):
			# (player report NDIV-2R: another pilot's COMMAND call this machine's own radio dropped (the host shot down: its
			# crisis or mourning, its radio silence) was never answered: the last pilot in the air couldn't withdraw. It went
			# out on their own net: CP answers it, as one the air never cleared for)
			_await.erase(b["id"])
			if cmd_ok(cmd, int(b["slot"]), true):
				_cmd_due(cmd, int(b["slot"]), 0.0, String(b["id"]))
			if _log:
				LogBatch.out("RADIOWHEEL %s from slot %d dropped by this radio: CP answers it anyway" % [b["id"], int(b["slot"])])


func _air_ok() -> bool:
	if radio.closed:
		return true  # (say() drops it)
	if not radio.queue.is_empty():
		return false  # (whatever's queued goes first: a bark handed over now would go stale behind it)
	for id in _await:
		if now() - float(_await[id].get("q", 0.0)) < 2.0:
			return false  # (one bark handed to the radio at a time: the last one starts first)
	if radio.current.is_empty():
		return true
	return not (radio.tier(String(radio.current[0])) >= 2 or radio.command(radio.current) or radio._priority(radio.current))


## A bark went on the air: the PTT held for it (mine), and the replies queued after it.
func _on_line_started(speaker: String) -> void:
	if radio.current.is_empty() or not _await.has(String(radio.current[0])) or String(radio.current[1]) != String(_await[String(radio.current[0])]["sp"]):
		return
	var id := String(radio.current[0])
	var a: Dictionary = _await[id]
	_await.erase(id)
	a["started"] = now()
	_order_out(String(a["cat"]), id)
	if speaker == "ME":
		_tx_until = now() + float(a["len"])
		if String(a["cat"]) == "supply":
			_supply_at = now() + float(a["len"]) + 0.3  # (CP answers once the call is out)
			set_process(true)
	if _authority() and _cmd_of(String(a["cat"])) != "":
		_cmd_due(_cmd_of(String(a["cat"])), int(a["slot"]), float(a["len"]), id)  # (CP answers once the call is out)
	heard.append([int(a["slot"]), String(a["cat"]), String(a["text"])])
	if _log:
		LogBatch.out("RADIOWHEEL on air %s (%s): %s" % [id, speaker, String(a["text"]).replace("\n", " / ")])
	if _plans.has(a["key"]):
		_queue_replies(_plans[a["key"]], int(a["slot"]), float(a["len"]))
		_plans.erase(a["key"])
	else:
		_started[a["key"]] = [now(), float(a["len"]), int(a["slot"])]


var _started := {}  # key -> [when it went on air, its length, slot]: a client's own bark whose plan comes later
var _tx_until := 0.0  # my last bark is on the air till then
var _supply_at := -1.0  # my supply call is out then: the request goes (Resupply.request_input)


## 6 > CP > REQUEST SUPPLY: the request itself, once my call is out (the host decides; CP answers on the air).
func _supply_call() -> void:
	_supply_at = -1.0
	var rs := _resupply()
	if rs != null:
		rs.request_input()
	if _log:
		LogBatch.out("RADIOWHEEL supply request sent (%s)" % ("resupply" if rs != null else "no resupply module"))


## A bark of mine still waiting for the air (held here, or queued on the radio: up to the radio's own
## staleness, MAX_AGE, after which it's gone).
func _mine_waiting() -> bool:
	for b in _pending:
		if String(b["sp"]) == "ME":
			return true
	for id in _await:
		if String(_await[id]["sp"]) == "ME" and now() - float(_await[id].get("q", 0.0)) < Radio.MAX_AGE + 1.0:
			return true
	return false


func _queue_replies(plan: Array, slot: int, left: float) -> void:
	for r in plan:
		if r is Array and r.size() == 3:
			var ok := PilotRadio.queue_reply(int(r[0]), String(r[1]), slot, maxf(left, 0.0) + float(r[2]))
			if _log:
				LogBatch.out("RADIOWHEEL reply %s from slot %d in %.1f s%s" % [r[1], int(r[0]), maxf(left, 0.0) + float(r[2]), "" if ok else " (can't: not a generated pilot here)"])


# --- THE COMMAND SET: the conditions, and CP's answer ---

var _cmd_q: Array = []  # [due (wheel clock), cmd, slot]: CP's answers waiting (host / solo)
var _cmd_last := {}  # cmd -> when I last made that call (the gaps, REPORT DONE's once)
var _cmd_ids := {}  # category id -> its "cmd" ("" none)


func _authority() -> bool:
	return not Net.online() or Net.role == "host"


func _cmd_of(cat_id: String) -> String:
	if _cmd_ids.is_empty():
		for c in data()["categories"]:
			_cmd_ids[String(c["id"])] = String(c.get("cmd", ""))
	return String(_cmd_ids.get(cat_id, ""))


func _ss() -> StorySortie:
	var st = main.story if main != null else null
	if st == null or not is_instance_valid(st):
		return null
	return st.ss as StorySortie


## Could the flight be withdrawn now (a sortie stage it's withdrawn from, not on its way out already)?
func _wd_live() -> bool:
	var ss := _ss()
	if ss == null or ss._withdrawn or ss.aborted or ss.recalled or String(main.story.ending) != "":
		return false
	var stage := String(main.story.beat.get("stage", ""))
	return (stage in ss.abort_stages and not ss.hunt_done) or ss.supply_watch


## A flight slot's machine (mine: the player), or null.
func _body(slot: int):
	if slot == Net.my_slot:
		return main.player
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == slot:
			return w
	return null


## A slot's rifle rounds (share of the load): mine, or a human's report to the host.
func _rounds(slot: int) -> float:
	var ss := _ss()
	if ss == null:
		return 1.0
	if slot == Net.my_slot:
		return ss.player_ammo
	return float(ss.reports[slot][1]) if ss.reports.has(slot) else 1.0


func _prop(slot: int) -> float:
	var ss := _ss()
	if slot == Net.my_slot:
		return float(main.player.propellant)
	return float(ss.reports[slot][0]) if ss != null and ss.reports.has(slot) else 100.0


## Is `slot` the last of the flight in the air (every other machine of it dead, or out of its machine)?
func _alone(slot: int) -> bool:
	if _wing_size() < 2:
		return false
	if slot != Net.my_slot and main.player.alive and main.player.phase == "mech":
		return false
	for w in Game.wing:
		if not is_instance_valid(w) or int(w.slot) == slot or int(w.slot) < 1 or int(w.slot) > _wing_size():
			continue
		if OtherWing.owns(w.slot) or ReliefFlight.owns(w.slot):
			continue
		if bool(w.alive) and String(w.get("phase") if w.get("phase") != null else "mech") == "mech":
			return false
	return true


## My machine badly hurt (a main part under DMG_PART, or the torso under DMG_TORSO).
func _damaged(loose: bool) -> bool:
	var p = main.player
	var k := 1.15 if loose else 1.0
	if p.part_ratio("torso") < DMG_TORSO * k:
		return true
	for pn in DMG_PARTS:
		if p.part_ratio(pn) < DMG_PART * k:
			return true
	return false


## Does a call's line fit my machine now ("need": its state; none: always)? REPORT HEAVY DAMAGE never says
## "still combat effective" on no legs (the bug note 2026-11-01): no legs is the get-home crisis, out of the fight.
func _fits(l: Dictionary) -> bool:
	var need := String(l.get("need", ""))
	if need == "":
		return true
	var p = main.player
	var legless: bool = p != null and p.legless()
	var ss := _ss()
	var dry: bool = p != null and float(p.propellant) <= (ss.joker if ss != null else StorySortie.BINGO_MIN + StorySortie.JOKER_OVER)
	match need:
		"legs":
			return not legless
		"legless":
			return legless and not dry
		"legless_dry":
			return legless and dry
	return true


## Is support really on its way: a relief flight not yet on station, or (not for a lost flight: it brings no
## wingmates) supply the flight can rearm from (Resupply.can_rearm: a convoy rolling or open, a drop coming or down)?
func _support_coming(cmd: String) -> bool:
	var ss := _ss()
	if ss == null:
		return false
	var rl = ss.relief
	if rl != null and is_instance_valid(rl) and String(rl.phase) in ["coming", "inbound"] and not rl.on_station and not rl.done:
		return true
	if cmd == "lost":
		return false
	var st = main.story
	return st.rs != null and st.rs.can_rearm()


## A timed hold in its last seconds ("it's almost over": no withdrawal now).
func _final_secs() -> bool:
	var st = main.story
	if st == null or not is_instance_valid(st):
		return false
	return float(st.timer) > 0.0 and float(st.timer) < FINAL_S and (st.beat.get("until", {}) as Dictionary).has("timer")


## The rest of the flight still has a real load (StorySortie's OTHERS_LOAD rule: one pilot dry isn't the flight dry).
func _others_loaded(slot: int) -> bool:
	var ss := _ss()
	if ss == null:
		return false
	var best := 0.0
	if slot != Net.my_slot and main.player.alive and main.player.phase == "mech":
		best = ss.player_ammo
	for w in Game.wing:
		if not is_instance_valid(w) or int(w.slot) == slot or not bool(w.alive) or OtherWing.owns(w.slot) or ReliefFlight.owns(w.slot):
			continue
		if w is Wingman:
			if (w as Wingman).phase == "mech":
				best = maxf(best, (w as Wingman).ammo_frac())
		elif ss.reports.has(int(w.slot)):
			best = maxf(best, float(ss.reports[int(w.slot)][1]))
	return best >= StorySortie.OTHERS_LOAD and ss.flight_ammo >= StorySortie.FLIGHT_DRY


## Does a COMMAND call fit `slot`'s situation now? The wheel offers a call only while it does; `loose` (THE BARK
## CONTEXT's check as it goes out, and the host's for another pilot) ignores the gaps and allows a little drift.
func cmd_ok(cmd: String, slot: int, loose := false) -> bool:
	var p = main.player
	if slot == Net.my_slot and (p == null or not p.alive or p.phase != "mech"):
		return false
	if loose and slot != Net.my_slot and cmd in ["winchester", "bingo"]:
		return _wd_live()  # (another pilot's tank and rounds reach the host every 2 s: their own wheel offered it on the live numbers)
	match cmd:
		"winchester":
			return _wd_live() and _rounds(slot) <= WD_DRY * (1.5 if loose else 1.0)
		"bingo":
			return _wd_live() and _prop(slot) <= _ss().bingo + (1.0 if loose else 0.0)
		"lost":
			return _wd_live() and _alone(slot)
		"wdmg":  # WITHDRAWAL (BATTLE DAMAGE): critical (SupportCarry.critical); not while you're already ordered home (5 is NEGATIVE then)
			if slot != Net.my_slot:
				return _wd_live()  # (the host can't see a client's parts: their own wheel offered it)
			return _wd_live() and _ss().solo.is_empty() and SupportCarry.critical(p)
		"carry":  # THE SUPPORT CARRY (scripts/support_carry.gd): a withdrawal called first
			return SupportCarry.can_ask(main, slot, loose)
		"support":
			if not loose and now() - float(_cmd_last.get("support", -1000.0)) < SUPPORT_GAP:
				return false
			var b = _body(slot)
			if b == null or not is_instance_valid(b):
				return loose
			var lat = b.get("latched")
			var n := int(BarkContext._near(b.pos, SUPPORT_R * (1.6 if loose else 1.0))[0])
			return n >= (SUPPORT_N / 3 if loose else SUPPORT_N) or (lat != null and int(lat) > 0)
		"stay":
			var s2 := _ss()
			return slot == Net.my_slot and s2 != null and s2.solo_refusable()
		"done":
			var ss := _ss()
			return ss != null and ss.hunt_done and ss.hunt == null and ss.evac == null and String(main.story.ending) == "" and (loose or not _cmd_last.has("done"))
		"damage":
			if slot != Net.my_slot:
				return true  # (the host can't see a client's parts: their own wheel offered it)
			if not loose and now() - float(_cmd_last.get("damage", -1000.0)) < DMG_GAP:
				return false
			return _damaged(loose)
	return false


## THE BARK CONTEXT's "cmd" need (data/bark_context.json): "" if the call fits its speaker's situation, else why not.
static func cmd_fits(cmd: String, speaker: String) -> String:
	if live == null or not is_instance_valid(live) or live.main == null:
		return ""
	var slot := Net.my_slot
	if speaker.begins_with("H") and speaker.substr(1).is_valid_int():
		slot = int(speaker.substr(1))
	return "" if live.cmd_ok(cmd, slot, true) else "the %s call doesn't fit (slot %d)" % [cmd, slot]


## The host's (solo's) answer to a COMMAND call from `slot`, due after it's out and a human beat.
func _cmd_due(cmd: String, slot: int, secs: float, said := "") -> void:
	_cmd_q.append([now() + secs + _rng.randf_range(CP_BEAT.x, CP_BEAT.y), cmd, slot, said])
	set_process(true)


func _cmd_tick() -> void:
	var i := 0
	while i < _cmd_q.size():
		if now() >= float(_cmd_q[i][0]):
			var q: Array = _cmd_q[i]
			_cmd_q.remove_at(i)
			_cp_answer(String(q[1]), int(q[2]), String(q[3]))
			continue
		i += 1


const PERMIT := {"winchester": "OUT OF AMMUNITION", "bingo": "BINGO FUEL", "lost": "FLIGHT LOST", "damage": "BATTLE DAMAGE"}


## CP answers (host / solo). A withdrawal: granted down the SL's own path (StorySortie.withdraw, as O / 0), refused only
## for a real reason; support: what's really coming; a report: an acknowledgement.
func _cp_answer(cmd: String, slot: int, said := "") -> void:
	var ss := _ss()
	var line := ""
	var why := ""
	var all := false
	if cmd == "wdmg":
		cmd = "damage"  # (StorySortie's word for it)
	elif cmd == "damage":
		cmd = "report"
	match cmd:
		"winchester", "bingo", "lost", "damage":
			if ss == null or not _wd_live():
				line = "st_sj_cp_ack_rtb"  # (the flight's already on its way out: CP's word for it, to the caller)
				why = "already withdrawing"
			elif not cmd in ["bingo", "damage"] and _support_coming(cmd):
				line = "st_sj_cp_rw_deny"
				why = "denied: support is coming"
			elif _final_secs():
				line = "st_sj_cp_rw_final"
				why = "denied: the hold's last %.0f s" % float(main.story.timer)
			elif cmd == "winchester" and _others_loaded(slot):
				line = "st_sj_cp_rw_stay"
				why = "denied: the flight still has a load"
			else:
				var st = main.story
				var stage := String(st.beat.get("stage", ""))
				# (THE CAPTAIN'S WING's rtb_abort says CP's approval itself: StorySortie.withdraw queues none then)
				var acks: bool = not (stage in ss.abort_stages and not ss.hunt_done and st.beats.has("rtb_abort") and ss.captain != null)
				if slot == Net.my_slot and int(ss.sl()[0]) != slot and not Net.online():
					# (not the lead: it's your withdrawal, not the flight's: home alone, the flight fights on; the Developer
					# 2026-11-20 "so i called in damage, but entire mission got cancelled, i should be allowed to retreat solo")
					ss.solo_order(cmd, true)
					_cp_log(cmd, slot, "st_sj_cp_ack_rtb", "GRANTED: home alone")
					return
				if Net.online() and slot != Net.my_slot and Net.is_human(slot) and int(ss.sl()[0]) != slot:
					# (a guest asked: its own withdrawal, home alone on its own machine; it was the whole flight's. Never
					# automatic: the Developer 2026-12-02)
					Net.send_sortie_ev("solo", {"why": cmd}, slot)
					SupportCarry.granted[slot] = true
					_cp_log(cmd, slot, "st_sj_cp_ack_rtb", "GRANTED: a guest home alone")
					return
				ss.cp_permit = "WITHDRAWAL APPROVED BY CP: " + String(PERMIT[cmd])
				ss.withdraw(cmd, true)  # (the SL's O / 0 call's path: CP's st_sj_cp_ack_rtb, the RTB, a permitted withdrawal)
				why = "GRANTED (%s)" % ss.cp_permit
				if Net.online():
					Net.send_sortie_ev("rw", {"k": "cp", "id": "st_sj_cp_ack_rtb" if acks else "", "s": slot, "all": true, "p": ss.cp_permit})
				_cp_log(cmd, slot, "st_sj_cp_ack_rtb" if acks else "-", why)
				return
		"support":
			var rl = ss.relief if ss != null else null
			if rl != null and is_instance_valid(rl) and String(rl.phase) in ["coming", "inbound"] and not rl.on_station and not rl.done:
				line = "st_sj_cp_relief_%d" % clampi(ceili((float(rl.eta) - float(rl.t)) / 60.0), 1, 5)
				why = "the relief flight %.0f s out" % (float(rl.eta) - float(rl.t))
			elif _support_coming(cmd):
				line = "st_sj_cp_rw_sup"
				why = "supply on its way"
			else:
				line = "st_sj_cp_relief_none"
				why = "nothing to send"
		"done":
			line = "st_sj_cp_rw_done"
			why = "acknowledged"
		"stay":
			if ss != null and ss.solo_refusable():
				ss.solo_refuse()
			_cp_log(cmd, slot, "st_sj_cp_solo_refused", "the order home refused: a strike")
			return
		"carry":
			# (THE SUPPORT CARRY: who's coming says so; nobody to spare: said in text, there's no line for it)
			var who_comes := SupportCarry.ask(main, slot)
			if who_comes.is_empty():
				SupportCarry.refuse(slot)
				_cp_log(cmd, slot, "-", "nobody to spare")
				return
			if slot == Net.my_slot:
				PilotRadio.queue_reply(int(who_comes[0]), "ack", slot, 3.0)  # (the nearest's own word for it, after CP's)
			line = "st_sj_cp_rw_sup"
			why = "%d coming" % who_comes.size()
		"report":
			# (what the call said: still combat effective, or out of the fight on no legs: CP answers that)
			var sl: Dictionary = data()["lines"].get(said, {})
			line = String(sl.get("cp", "st_sj_cp_rw_dmg"))
			why = "acknowledged (%s)" % String(sl.get("need", "fit"))
	if line == "" or not radio.EVENTS.has(line):
		_cp_log(cmd, slot, "-", why + " (no line)")
		return
	if all or slot == Net.my_slot:
		_cp_say(line)
	if Net.online() and (all or slot != Net.my_slot):
		Net.send_sortie_ev("rw", {"k": "cp", "id": line, "s": slot, "all": all}, -1 if all else slot)
	_cp_log(cmd, slot, line, why)


func _cp_log(cmd: String, slot: int, line: String, why: String) -> void:
	LogBatch.out("RADIOWHEEL CP answers %s from slot %d at %.1f: %s (%s)" % [cmd.to_upper(), slot, Hitch.mission_t, line, why])


## CP's line on this machine, through the story's queue (its priority, its gaps), urgent.
func _cp_say(line: String) -> void:
	var st = main.story
	if st != null and is_instance_valid(st):
		st._queue_line(line, 0.0, true)
	else:
		radio.event(line, true, true)


## A client: the host's CP answered a COMMAND call (mine, or the flight's withdrawal).
func _cp_from_net(d: Dictionary) -> void:
	var ss := _ss()
	if ss != null and String(d.get("p", "")) != "":
		ss.cp_permit = String(d["p"])
	var id := String(d.get("id", ""))
	if id != "" and radio.EVENTS.has(id) and (bool(d.get("all", false)) or int(d.get("s", -1)) == Net.my_slot):
		_cp_say(id)
	if _log:
		LogBatch.out("RADIOWHEEL CP answer from the host: %s (slot %d)" % [id, int(d.get("s", -1))])


# --- the net ---

func _on_net(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind != "rw":
		return
	if Net.role == "host":
		# A client's bark: its own slot only, not too often, a real category; planned and relayed.
		var s := from_slot
		if s == Net.my_slot or not Net.is_human(s):
			return
		var t := now()
		if t - float(_host_last.get(s, -100.0)) < HOST_GAP:
			if _log:
				LogBatch.out("RADIOWHEEL host refused slot %d's bark (too soon)" % s)
			return
		_host_last[s] = t
		var ci := int(d.get("c", -1))
		if ci < 0 or ci >= (data()["categories"] as Array).size():
			return
		var msg := {"s": s, "w": int(d.get("w", 0)) if int(d.get("w", 0)) == CP else clampi(int(d.get("w", 0)), 0, 9), "c": ci, "i": int(d.get("i", 0)), "v": String(d.get("v", "hero")), "n": int(d.get("n", 0))}
		var fo := _order_of(ci)
		if fo != "-" and not LeadOrders.from_lead(s, fo, d.get("p")):
			return  # (THE FLIGHT LEAD'S ORDERS: from the slot that leads only, a point in reach of their machine)
		msg["r"] = _plan(s, int(msg["w"]), ci)
		Net.send_sortie_ev("rw", msg)
		_play(msg, false)
		return
	# A client: the host's relay (its own bark, or another's; from the host only: Net checks the sender).
	if String(d.get("k", "")) == "cp":
		_cp_from_net(d)  # (CP's answer to a COMMAND call: NET_PROTOCOL 83)
		return
	var s2 := int(d.get("s", -1))
	if s2 == Net.my_slot:
		var key := "%d:%d" % [s2, int(d.get("n", 0))]
		var plan: Array = d.get("r", [])
		if _test.begins_with("radio-wheel-mp"):
			_test_seen["ack"] = true
			LogBatch.out("RADIOWHEEL MP ACK host relayed my bark (%d replies)" % plan.size())
		if _started.has(key):
			var st: Array = _started[key]
			_started.erase(key)
			_queue_replies(plan, s2, float(st[1]) - (now() - float(st[0])))
		else:
			_plans[key] = plan
		return
	if s2 > 0:
		_play(d, false)


# --- tests ---
# --radio-wheel-test: solo, at 8 s the wheel by its keys: 6, 1 (slot 1), 1 (CATCHPHRASE); then 6, 0 (ALL),
#   2 (BATTLE CRY) after the cooldown; a third straight after is refused (cooldown). PASS: both on the air
#   in my voice, a generated mate answered, the refusal toasted. --radio-wheel-mp=send|hear: co-op, the
#   client barks at 10 s, the host at 16 s; each must hear the other's (and the client its own relay).
# --radio-wheel-shots=DIR: the wheel's two steps captured (a windowed run).

func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)


func _test_tick() -> void:
	var mt := Hitch.mission_t
	if _test.begins_with("radio-wheel-supply"):
		# LASERJAGD with guns: before the guns are ready no SUPPLY under CP; then 6 9 0 (CP, REQUEST SUPPLY):
		# my call goes out, the request only after it, CP's answer after that; a second try: no SUPPLY item.
		var rs := _resupply()
		if _test_stage == 0 and mt > 10.0:
			_test_stage = 1
			var early := _supply_ok()  # (what CP's WHAT list shows SUPPLY on)
			_test_seen["early"] = early
			LogBatch.out("RADIOWHEEL SUPPLY at %.1f: CP on the wheel %s, SUPPLY %s" % [mt, _cp_up(), "offered" if early else "not offered (the guns aren't ready)"])
		elif _test_stage == 1 and rs != null and _supply_ok() and _refusal() == "":
			_test_stage = 2
			_key(KEY_6)
			_key(KEY_9)
			_key(KEY_0)
			_test_t = mt
			LogBatch.out("RADIOWHEEL SUPPLY keys 6 9 0 at %.1f" % mt)
		elif _test_stage == 2 and mt > _test_t + 20.0:
			_test_stage = 3
			var mine_t := -1.0
			var cp_t := -1.0
			for h in radio.history:
				if String(h[0]).begins_with("me_rw_supply") and mine_t < 0.0:
					mine_t = float(h[3])
				elif String(h[0]).begins_with("st_rs_cp") and mine_t >= 0.0 and cp_t < 0.0:
					cp_t = float(h[3])
			var used: int = rs._req_used if rs != null else 0
			var again := _supply_ok()
			LogBatch.out("RADIOWHEEL SUPPLY my call on air at %.1f, CP's answer at %.1f, salvos used %d, SUPPLY offered again: %s" % [mine_t, cp_t, used, again])
			var ok: bool = not bool(_test_seen.get("early", true)) and mine_t >= 0.0 and cp_t > mine_t and used == 1 and not again
			LogBatch.out("RADIOWHEEL SUPPLY %s" % ("PASS" if ok else "FAIL"))
			# THE COMMAND SET's refusal: the supply is down or on its way (Resupply.can_rearm), my rifles emptied:
			# 6 9 offers WITHDRAWAL (OUT OF AMMO); CP refuses it, "support is on its way", and nobody withdraws.
			for g in main.weapons.guns.get("arms", []):
				if g.has("mag"):
					g["left"] = 0
					g["spare"] = 0
			_test_t = mt
			LogBatch.out("RADIOWHEEL DENY at %.1f: my rifles emptied; support coming %s" % [mt, _support_coming("winchester")])
		elif _test_stage == 3 and mt > _test_t + 2.5:
			_test_stage = 4
			_test_seen["deny_coming"] = _support_coming("winchester")
			_key(KEY_6)
			_key(KEY_9)
			_test_t = mt
		elif _test_stage == 4 and mt > _test_t + 0.4:
			_test_stage = 5
			var ring := _ring()
			_test_seen["deny_offered"] = "wd_dry" in ring
			LogBatch.out("RADIOWHEEL DENY CP's ring %s (WITHDRAWAL OUT OF AMMO offered: %s)" % [ring, _test_seen["deny_offered"]])
			_key(KEY_1)
			_test_t = mt
		elif _test_stage == 5 and mt > _test_t + 18.0:
			_test_stage = 6
			var mine_t := -1.0
			var cp_t := -1.0
			var cp_id := ""
			for h in radio.history:
				if String(h[0]).begins_with("me_rw_cp_winchester") and mine_t < 0.0:
					mine_t = float(h[3])
				elif String(h[0]) in WD_ANSWERS and mine_t >= 0.0 and cp_t < 0.0 and float(h[3]) > mine_t:
					cp_t = float(h[3])
					cp_id = String(h[0])
			var ss := _ss()
			var wd: bool = ss != null and (ss._withdrawn or ss.aborted)
			LogBatch.out("RADIOWHEEL DENY my call on air at %.1f, CP's answer %s at %.1f, support was coming %s, the flight withdrawn %s" % [mine_t, cp_id, cp_t, _test_seen.get("deny_coming", false), wd])
			var ok2: bool = bool(_test_seen.get("deny_offered", false)) and bool(_test_seen.get("deny_coming", false)) and mine_t >= 0.0 and cp_t > mine_t and cp_id == "st_sj_cp_rw_deny" and not wd
			LogBatch.out("RADIOWHEEL DENY %s" % ("PASS" if ok2 else "FAIL"))
	elif _test.begins_with("radio-wheel-withdraw"):
		_test_withdraw(mt)
	elif _test.begins_with("radio-wheel-dmg"):
		_test_dmg(mt)
	elif _test.begins_with("radio-wheel-test"):
		# THE COMMAND SET first (mt 4-8): 6 9 shows only CP's procedural calls (no withdrawal: nobody's dry or alone),
		# 6 0 none of them; the wheel closed by its own key (no bark: no cooldown).
		if _test_stage == 0 and mt > 4.0 and not _test_seen.has("cmd_a"):
			_test_seen["cmd_a"] = true
			_key(KEY_6)
			_key(KEY_9)
			_test_t = mt
		elif _test_stage == 0 and _test_seen.has("cmd_a") and not _test_seen.has("cmd_b") and mt > _test_t + 0.4:
			_test_seen["cmd_b"] = true
			var ring := _ring()
			_test_seen["cp_ring"] = ring
			_test_seen["cp_only"] = step == 2 and who == CP and _ring_all_cp()
			_test_seen["wd_shown"] = ring.any(func(x): return String(x).begins_with("wd_"))
			_key(KEY_6)
			_key(KEY_6)
			_key(KEY_0)
			_test_t = mt
		elif _test_stage == 0 and _test_seen.has("cmd_b") and not _test_seen.has("cmd_c") and mt > _test_t + 0.4:
			_test_seen["cmd_c"] = true
			_test_seen["flight_ring"] = _ring()
			_test_seen["flight_clean"] = step == 2 and who == 0 and not _ring_any_cp()
			_key(KEY_6)
			LogBatch.out("RADIOWHEEL TEST COMMAND: CP's ring %s (only COMMAND calls: %s, a withdrawal offered: %s); the flight's ring %s (no COMMAND calls: %s)" % [
				_test_seen["cp_ring"], _test_seen["cp_only"], _test_seen["wd_shown"], _test_seen["flight_ring"], _test_seen["flight_clean"]])
		if _test_stage == 0 and mt > 8.0 and _test_seen.has("cmd_c"):
			_test_stage = 1
			_key(KEY_6)
			_key(KEY_1)
			_key(KEY_1)
			LogBatch.out("RADIOWHEEL TEST keys 6 1 1 at %.1f" % mt)
			_test_t = mt
		elif _test_stage == 1 and not heard.is_empty() and _refusal() == "":
			_test_stage = 2
			_key(KEY_6)
			_key(KEY_0)
			_key(KEY_2)
			LogBatch.out("RADIOWHEEL TEST keys 6 0 2 at %.1f" % mt)
			_key(KEY_6)
			_test_seen["refused"] = step == 0
			_test_t = mt
		elif _test_stage == 2 and mt > _test_t + 22.0:
			_test_stage = 3
			var mine := heard.filter(func(h): return int(h[0]) == Net.my_slot)
			var replied := false
			for h in radio.history:
				if String(h[0]).begins_with("pg_rw_"):
					replied = true
			var cmd_ok_: bool = bool(_test_seen.get("cp_only", false)) and not bool(_test_seen.get("wd_shown", true)) and bool(_test_seen.get("flight_clean", false))
			var ok: bool = mine.size() >= 2 and _test_seen.get("refused", false) and cmd_ok_
			LogBatch.out("RADIOWHEEL TEST barks on air %d (%s), reply heard %s, cooldown refusal %s" % [mine.size(), ", ".join(mine.map(func(h): return String(h[1]))), replied, _test_seen.get("refused", false)])
			LogBatch.out("RADIOWHEEL TEST %s" % ("PASS" if ok and replied else ("PASS (no reply rolled)" if ok else "FAIL")))
	elif _test.begins_with("radio-wheel-mp="):
		var role := _test.get_slice("=", 1)
		if _test_stage == 0 and mt > (10.0 if role == "send" else 16.0):
			_test_stage = 1
			_key(KEY_6)
			_key(KEY_0)
			_key(KEY_2 if role == "send" else KEY_1)
			LogBatch.out("RADIOWHEEL MP %s barked at %.1f" % [role, mt])
			_test_t = mt
		elif _test_stage == 1 and role == "send" and mt > 26.0 and not _test_seen.has("cmd_dry"):
			# THE COMMAND SET in co-op: my rifles emptied, 6 9 1 (WITHDRAWAL OUT OF AMMO); the host's CP answers me.
			_test_seen["cmd_dry"] = true
			for g in main.weapons.guns.get("arms", []):
				if g.has("mag"):
					g["left"] = 0
					g["spare"] = 0
			_test_t = mt
		elif _test_stage == 1 and role == "send" and _test_seen.has("cmd_dry") and not _test_seen.has("cmd_open") and mt > _test_t + 4.0 and _refusal() == "":
			_test_seen["cmd_open"] = true
			_key(KEY_6)
			_key(KEY_9)
			_test_t = mt
		elif _test_stage == 1 and role == "send" and _test_seen.has("cmd_open") and not _test_seen.has("cmd_sent") and mt > _test_t + 0.4:
			_test_seen["cmd_sent"] = true
			var ring := _ring()
			_test_seen["cmd_offered"] = "wd_dry" in ring
			LogBatch.out("RADIOWHEEL MP send CP's ring %s at %.1f" % [ring, mt])
			if _test_seen["cmd_offered"]:
				_key(KEY_1)
			else:
				_key(KEY_6)
		elif _test_stage == 1 and mt > 50.0:
			_test_stage = 2
			var others := heard.filter(func(h): return int(h[0]) != Net.my_slot)
			var ok: bool = not others.is_empty() and (role != "send" or _test_seen.get("ack", false))
			if role == "send":
				var mine_t := -1.0
				var cp_id := ""
				for h in radio.history:
					if String(h[0]).begins_with("me_rw_cp_winchester") and mine_t < 0.0:
						mine_t = float(h[3])
					elif String(h[0]) in WD_ANSWERS and mine_t >= 0.0 and cp_id == "" and float(h[3]) > mine_t:
						cp_id = String(h[0])
				LogBatch.out("RADIOWHEEL MP send COMMAND: WITHDRAWAL offered %s, my call on air at %.1f, the host's CP answered %s" % [_test_seen.get("cmd_offered", false), mine_t, cp_id if cp_id != "" else "nothing"])
				ok = ok and bool(_test_seen.get("cmd_offered", false)) and cp_id != ""
			LogBatch.out("RADIOWHEEL MP %s heard %d from others (%s)%s" % [role, others.size(), "; ".join(others.map(func(h): return "slot %d %s: %s" % [h[0], h[1], String(h[2]).get_slice("\n", 1)])), ", my relay acked" if _test_seen.get("ack", false) else ""])
			LogBatch.out("RADIOWHEEL MP %s %s" % ["PASS" if ok else "FAIL", "client" if role == "send" else "host"])
	elif _test.begins_with("radio-wheel-shots="):
		var dir := _test.get_slice("=", 1)
		if _test_stage == 0 and mt > 6.0:
			_test_stage = 1
			DirAccess.make_dir_recursive_absolute(dir)
			_key(KEY_6)
			_test_t = mt
		elif _test_stage == 1 and mt > _test_t + 0.6:
			_test_stage = 2
			_shot(dir.path_join("radio_wheel_who.png"))
			hl = 2
			_key(KEY_0)
			_test_t = mt
		elif _test_stage == 2 and mt > _test_t + 0.6:
			_test_stage = 3
			hl = 1
			queue_redraw()
			_test_t = mt
		elif _test_stage == 3 and mt > _test_t + 0.3:
			_test_stage = 4
			_shot(dir.path_join("radio_wheel_what.png"))
			_key(KEY_2)
			_test_t = mt
		elif _test_stage == 4 and ((not heard.is_empty() and mt > _test_t + 3.0) or mt > _test_t + 12.0):
			_test_stage = 5
			_shot(dir.path_join("radio_wheel_on_air.png"))
			LogBatch.out("RADIOWHEEL SHOTS done: %s" % dir)


const WD_ANSWERS := ["st_sj_cp_rw_deny", "st_sj_cp_rw_final", "st_sj_cp_rw_stay", "st_sj_cp_ack_rtb"]


## (tests) The open ring's categories by id ("-": not a category: the KILL ORDER, NOTHING TO SEND).
func _ring() -> Array:
	var cats: Array = data()["categories"]
	var out := []
	for it in _items:
		var v := int(it["val"])
		out.append(String(cats[v]["id"]) if step == 2 and v >= 0 and v < cats.size() else "-")
	return out


func _ring_all_cp() -> bool:
	var cats: Array = data()["categories"]
	for it in _items:
		var v := int(it["val"])
		if v >= 0 and v < cats.size() and not bool(cats[v].get("cp_only", false)):
			return false
	return true


func _ring_any_cp() -> bool:
	var cats: Array = data()["categories"]
	for it in _items:
		var v := int(it["val"])
		if v >= 0 and v < cats.size() and bool(cats[v].get("cp_only", false)):
			return true
	return false


## --radio-wheel-withdraw (with --sortie-alone-at=<s>): before the flight's lost, 6 9 offers no withdrawal (nobody's
## dry, nobody's alone); once it is, WITHDRAWAL (FLIGHT LOST) shows; 6 9 3: my call, CP's grant after it (nothing's
## coming), the flight withdrawn down the RTB path (StorySortie.withdraw: aborted / the rtb beat) as a permitted one.
# --radio-wheel-dmg (the bug note 2026-11-01, "reported as still able to fight with no propellant and no legs"):
#   from 8 s (once the net's mine and she's in the air) both legs blown off (propellant 25 %), 6 9 8: my call is the no-legs line, CP's st_sj_cp_rw_dmg_legs;
#   then the propellant to 0, 6 9 8 again: the no-legs-no-propellant line, CP's st_sj_cp_rw_dmg_dry.
const DMG_CASES := [["me_rw_cp_dmg_legs_a", "st_sj_cp_rw_dmg_legs", 25.0], ["me_rw_cp_dmg_legs_dry_a", "st_sj_cp_rw_dmg_dry", 0.0]]


func _test_dmg(mt: float) -> void:
	var p = main.player
	var c := int(_test_stage / 3)
	if c >= DMG_CASES.size():
		return
	var cs: Array = DMG_CASES[c]
	match _test_stage % 3:
		0:
			if mt < 8.0 + 40.0 * c or _refusal() != "" or p.grounded or p.downed:
				return  # (once the net's mine, and in the air: as the bug note's, NOE with no legs)
			if not p.legless():
				var inv: bool = p.invuln
				p.invuln = false
				p.take_damage("l_leg", 999.0, "TEST")
				p.take_damage("r_leg", 999.0, "TEST")
				p.invuln = inv
			p.propellant = float(cs[2])
			_cmd_last.erase("damage")
			_test_stage += 1
			_test_t = mt
			LogBatch.out("RADIOWHEEL DMG case %d at %.1f: legs %.0f%% / %.0f%%, legless %s, propellant %.0f%%, the call fits %s" % [
				c, mt, p.part_ratio("l_leg") * 100.0, p.part_ratio("r_leg") * 100.0, p.legless(), p.propellant, cmd_ok("damage", Net.my_slot)])
		1:
			# (no propellant: the flight's own bingo withdrawal, CP's call first; my report once the air's clear)
			if mt < _test_t + (12.0 if float(cs[2]) <= 0.0 else 0.5) or _refusal() != "" or not radio.current.is_empty():
				if mt > _test_t + 20.0 and not _test_seen.has("why%d" % c):
					_test_seen["why%d" % c] = true
					LogBatch.out("RADIOWHEEL DMG case %d still waiting: refusal '%s', downed %s, grounded %s, crisis %s" % [c, _refusal(), p.downed, p.grounded, radio.crisis])
				return
			p.propellant = float(cs[2])
			_key(KEY_6)
			_key(KEY_9)
			LogBatch.out("RADIOWHEEL DMG CP's ring %s, refusal '%s'" % [_ring(), _refusal()])
			_key(KEY_8)
			_test_stage += 1
			_test_t = mt
			_test_seen["h0"] = radio.history.size()
		2:
			if mt < _test_t + 30.0:
				return
			var mine := ""
			var cp := ""
			for h in radio.history.slice(int(_test_seen.get("h0", 0))):
				if String(h[0]).begins_with("me_rw_cp_dmg") and mine == "":
					mine = String(h[0])
				elif String(h[0]).begins_with("st_sj_cp_rw_dmg") and mine != "" and cp == "":
					cp = String(h[0])
			var ok: bool = mine == String(cs[0]) and cp == String(cs[1])
			LogBatch.out("RADIOWHEEL DMG case %d: my call %s, CP %s: %s" % [c, mine, cp, "PASS" if ok else "FAIL (want %s, %s)" % [cs[0], cs[1]]])
			_test_seen["dmg%d" % c] = ok
			_test_stage += 1
			if c == DMG_CASES.size() - 1:
				LogBatch.out("RADIOWHEEL DMG %s" % ("PASS" if bool(_test_seen.get("dmg0", false)) and ok else "FAIL"))


func _test_withdraw(mt: float) -> void:
	var ss := _ss()
	if _test_stage == 0 and mt > 18.0:
		_test_stage = 1
		_key(KEY_6)
		_key(KEY_9)
		_test_t = mt
	elif _test_stage == 1 and mt > _test_t + 0.4:
		_test_stage = 2
		var ring := _ring()
		_test_seen["early"] = ring.any(func(x): return String(x).begins_with("wd_"))
		_test_seen["early_cp"] = step == 2 and who == CP and _ring_all_cp()
		LogBatch.out("RADIOWHEEL WITHDRAW at %.1f (the flight up): CP's ring %s (a withdrawal offered: %s)" % [mt, ring, _test_seen["early"]])
		_key(KEY_6)
	elif _test_stage == 2 and _alone(Net.my_slot) and _wd_live() and mt > 34.0:
		_test_stage = 3
		_key(KEY_6)
		_key(KEY_9)
		_test_t = mt
	elif _test_stage == 3 and mt > _test_t + 0.4:
		_test_stage = 4
		var ring := _ring()
		_test_seen["lost"] = "wd_lost" in ring
		LogBatch.out("RADIOWHEEL WITHDRAW at %.1f (the last of the flight): CP's ring %s (FLIGHT LOST offered: %s)" % [mt, ring, _test_seen["lost"]])
		_key(KEY_3)
		_test_t = mt
	elif _test_stage == 4 and mt > _test_t + 20.0:
		_test_stage = 5
		var mine_t := -1.0
		var mine_len := 0.0
		var cp_t := -1.0
		var cp_id := ""
		for h in radio.history:
			if String(h[0]).begins_with("me_rw_cp_lost") and mine_t < 0.0:
				mine_t = float(h[3])
			elif String(h[0]) in WD_ANSWERS and mine_t >= 0.0 and cp_t < 0.0 and float(h[3]) > mine_t:
				cp_t = float(h[3])
				cp_id = String(h[0])
		var wd: bool = ss != null and (ss._withdrawn or ss.aborted or ss.recalled)
		var beat := String(main.story.beat.get("id", "")) if main.story != null else ""
		var permit := ss.cp_permit if ss != null else ""
		LogBatch.out("RADIOWHEEL WITHDRAW my call on air at %.1f, CP's answer %s at %.1f; the flight withdrawn %s (beat %s, aborted %s), the record: %s" % [
			mine_t, cp_id, cp_t, wd, beat, ss.aborted if ss != null else false, permit])
		var ok: bool = bool(_test_seen.get("early_cp", false)) and not bool(_test_seen.get("early", true)) and bool(_test_seen.get("lost", false)) \
			and mine_t >= 0.0 and cp_t > mine_t and cp_id == "st_sj_cp_ack_rtb" and wd and permit.ends_with("FLIGHT LOST")
		LogBatch.out("RADIOWHEEL WITHDRAW %s" % ("PASS" if ok else "FAIL"))


func _shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		LogBatch.out("RADIOWHEEL shot %s (on the pane: %s)" % [path, radio.current[0] if not radio.current.is_empty() else "-"])
