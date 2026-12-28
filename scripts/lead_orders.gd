class_name LeadOrders
extends RefCounted
## THE FLIGHT LEAD'S ORDERS (the Developer 2026-12-22, from a player's suggestion: "a more general overhaul of being a flight
## lead / the 01 one slot"): what a human leading the flight can tell its AI wingmen to do, on the RADIO WHEEL (6 > 0 > 0):
##   follow     they leave what they're doing and stay with the lead, fighting what comes near
##   defend     they hold round a point the lead marks (where they aim at the ground, else the waypoint), fighting from there
##   formation  they keep their slots on the lead and fire from them
##   split      two elements: the lead's own wingman with them, the other two together, near enough to help (WingPairs, drawn in)
##   ""         no order: they think for themselves, as ever (the default)
##
## HOW: nothing here moves a machine. An order hands a wingman another lead to fly on (Wingman.order_lead, through
## WingPairs.lead_for), a spot on it (order_flank) and how far out of that spot its own fight may take it (order_push):
## HOLD / ENGAGE, formation flight and every limit work as they always did round those. DEFEND's lead is a point
## (Story.Lead) flown there by WingElement.fly, as the missions' second elements are.
##
## WHAT WINS OVER AN ORDER (_can): going to a supply (FlightNav.Rearm's post), a panic or withdrawal, going home, a mission's
## own post / hunt / focus / other lead, the kill doctrine; the order picks up again after it. A rescue, the pod carry, the
## dodges, the laser ceiling and the Destroyer-class are in the machine's own rules, under the lead it flies on: untouched.
## The one mission post an order does lift is a LINE POST (story_groups: the wall, a trench): those are what the AI would
## do with no order.
##
## ENDS: a new order, the lead calling it off, the lead down for good or out of the machine, the flight sent home; DEFEND
## also with the point in a Laser-class's sight or the lead gone FAR_R off it.
##
## ORDER PACE: the HUD shows it at once; the AI take it up once the call is out and a beat after, one by one.
## NETWORK: the host's to run (the AI wing is the host's). A guest who leads sends it on the wheel's "rw" (checked there:
## only the lead's slot, a point in reach of their machine); every machine's HUD gets fx "lord" (a = mode, slot, 0; b = the
## point), again every NET_AGAIN s for a late joiner. PERF: a think every THINK s over the wing; DEFEND one walk of the BETA
## a second (WingElement.scan; WingPairs, whose thinks do the same, stands down for it).
## Tests: --lead-order=<mode>@<s>[:<right>:<ahead>],... gives them on their own (you lead, whatever your slot).
## --lead-order-slot=<n>: that slot leads (on every machine of a co-op test), 0 whoever does. "none" calls an order
## off, "forge@<s>:<n>:<0|1>" a guest's order without the lead (1: in the lead's name), "rearm" / "back" sends the wing to a supply there and back, "wheel@<s>:<n>" presses 6 0 0 <n>;
## --lead-order-log: LEADORD lines, every second each wingman's distances.

const MODES := ["", "follow", "defend", "formation", "split"]
const NAMES := {"": "THINK FOR YOURSELVES", "follow": "FOLLOW ME", "defend": "DEFEND THAT POINT", "formation": "STAY IN FORMATION", "split": "SPLIT IN TWO"}
const THINK := 0.5  # s
const THINK_TURN := 0.1  # s: while the wing's taking an order up, so each goes at its turn
const BEAT := Vector2(0.5, 0.9)  # s from the end of the call to the first of them going (shorter than ORDER PACE's 1-2: a leader's word in a fight)
const TURNS := 0.55  # their places in the flight after it, a share of ORDER PACE's 0.5-1.5 s: the last goes under 2 s after the call
const NET_AGAIN := 10.0  # s
const CALL_WAIT := 12.0  # s: a call that never got on the air (RadioWheel.HOLD_MAX and a bit): the order goes all the same

## The spots on the lead, by place in the flight (x right, z behind), and how far out of them the fight may take one, m.
const FOLLOW_SPOTS := [Vector3(-70, 0, 0), Vector3(70, 0, 0), Vector3(0, 0, 75)]
const FOLLOW_PUSH := 70.0  # (no order: 160-420, by the pilot's range)
const FORM_SPOTS := [Vector3(-45, 0, 30), Vector3(45, 0, 30), Vector3(0, 0, 60)]  # (their NOE slots, where those are sound: _slot)
const FORM_MIN := 25.0  # m: a slot nearer or further than these isn't one to fight from
const FORM_MAX := 90.0
const DEF_SPOTS := [Vector3(-55, 0, 0), Vector3(55, 0, 0), Vector3(0, 0, 50)]
const DEF_PUSH := 70.0
const DEF_NOE := 800.0  # m: from further off than this the wing flies there in formation at NOE; nearer, each makes straight for its
	# spot in jump mode (a flown lead at NOE with BETA about turns no tighter than ~370 m: it circled a point 400 m off, never in)
const SPLIT_PUSH := 80.0

const MARK_MAX := 1500.0  # m from the lead: the furthest point that can be marked
const MARK_STEP := 20.0  # m a step of the look along the sight line
const FAR_R := 2500.0  # m: the lead this far from the point has left them there: called off
const SKY := 20.0  # m of room under the Laser-class's sight the point needs (a TSF standing up)
const SKY_T := 2.0  # s in their sight before it's called off
const CROWD_R := 120.0  # m round the point:
const CROWD_N := 30  # BETA alive there or more: overrun, they hold BACK_D short of it, on the lead's side
const CROWD_OK := 15  # ...and go back up to it under this many
const BACK_D := 200.0

static var mode := ""
static var point := Vector3.ZERO
static var by_slot := 0
static var _main = null
static var _tk := {}  # ORDER PACE's ticket: {} none given yet
static var _wait := -1.0  # s left for the call to get on the air (< 0: not waiting)
static var _think_t := 0.0
static var _scan_t := 0.0
static var _net_t := 0.0
static var _home := false  # the flight was on its way home when the order was given
static var _def: Story.Lead = null  # DEFEND's point as it's flown
static var _def_to := Vector3.INF
static var _alt := 12.0
static var _sky_t := 0.0
static var _crowd := false
static var _any := false  # a wingman is under an order (or was, till the next think)
static var _log := "--lead-order-log" in OS.get_cmdline_user_args()
static var _log_t := 0.0
static var _step := 0.0  # s since the last think
static var testing := _log
static var _cost = PackedInt32Array() if "--lead-order-cost" in OS.get_cmdline_user_args() else null  # tests: us a frame
static var _test_slot := 0  # the slot that leads (-1: this machine's)
static var _test: Array = []  # [[s, mode, right, ahead], ...]


## WeaponsOrder.begin: a mission starting.
static func begin(main) -> void:
	_main = main
	mode = ""
	point = Vector3.ZERO
	by_slot = 0
	_tk = {}
	_wait = -1.0
	_def = null
	_def_to = Vector3.INF
	_any = false
	_test = []
	_test_slot = 0
	testing = _log
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lead-order-slot="):
			_test_slot = int(a.substr(18))
			testing = true
		elif a.begins_with("--lead-order="):
			testing = true
			if _test_slot == 0:
				_test_slot = -1
			for e in a.substr(13).split(",", false):
				var q := e.get_slice("@", 1).split(":")
				_test.append([float(q[0]), "" if e.begins_with("none") else e.get_slice("@", 0), float(q[1]) if q.size() > 1 else 0.0, float(q[2]) if q.size() > 2 else 0.0])


## Can this pilot give one now? The flight lead, with an AI wingman to hear it; not in the Hive's tunnels (one way through).
static func open() -> bool:
	if not WeaponsOrder.player_leads() or Terrain.interior != null:
		return false
	for w in Game.wing:
		if is_instance_valid(w) and bool(w.alive) and _flight_slot(int(w.slot)) and not (Net.online() and Net.is_human(int(w.slot))):
			return true
	return false


static func _flight_slot(s: int) -> bool:
	return s >= 1 and s <= (Net.FLIGHT if _cost == null else 8)  # (--lead-order-cost: a debug scene's allies, slots 5-8, take it too)


## The lead's pick on the wheel (this machine). "" if it went, else why not (a toast). DEFEND's point is marked here.
static func player_give(what: String) -> String:
	if Terrain.interior != null:
		return "ORDERS: NOT INSIDE A HIVE"
	if not open():
		return "ORDERS: FLIGHT LEAD ONLY"
	var at := Vector3.ZERO
	if what == "defend":
		at = mark()
		if at == Vector3.INF:
			return "AIM AT THE GROUND TO MARK THE POINT"
		var no := _point_no(at)
		if no != "":
			return no
	point = at  # (RadioWheel sends it on: msg "p")
	if not Net.online() or Net.is_host():
		give(what, at, Net.my_slot)
	return ""


## Where the pilot aims at the ground (a BETA in the sights: its feet), else the waypoint, within MARK_MAX. INF: neither.
static func mark() -> Vector3:
	var p = _main.player
	var wp = _main.weapons
	if not wp._aim_ground and wp._aim_point != Vector3.ZERO and _flat(wp._aim_point, p.pos) < MARK_MAX:
		return _ground(wp._aim_point)
	var q: Vector3 = wp.aim_from()
	var d: Vector3 = wp.aim_dir()
	for i in int(MARK_MAX / MARK_STEP):
		q += d * MARK_STEP
		if q.y <= Terrain.decked(q, Terrain.height(q.x, q.z)):
			return _ground(q)
	var w: Vector3 = _main.hud.waypoint if _main.hud != null else Vector3.ZERO
	if w != Vector3.ZERO and WeaponsOrder._objective_marker(_main) and _flat(w, p.pos) < MARK_MAX:
		return _ground(w)
	return Vector3.INF


static func _ground(q: Vector3) -> Vector3:
	return Vector3(q.x, Terrain.height(q.x, q.z), q.z)


## Why a point can't be defended ("": it can).
static func _point_no(at: Vector3) -> String:
	if Terrain.water_depth(at.x, at.z) > 2.0:
		return "THAT POINT IS IN THE WATER"
	if WingElement.sky_low(at, SKY):
		return "LASER-CLASS CAN SEE THAT POINT"
	return ""


## A guest who leads: their order off the wire (RadioWheel._on_net, host). Refused: a slot that doesn't lead, a point that
## isn't one or is out of reach of their machine.
static func from_lead(slot: int, what: String, p) -> bool:
	if not what in MODES or Game.radio == null or slot != int(Game.radio.leader_slot) or Terrain.interior != null:
		if _log:
			LogBatch.out("LEADORD %.1f refused from slot %d: %s (slot %d leads)" % [_now(), slot, what, int(Game.radio.leader_slot) if Game.radio != null else 0])
		return false
	var at := Vector3.ZERO
	if what == "defend":
		if not (p is Vector3) or not (p as Vector3).is_finite():
			return false
		at = _ground(p)
		var ld = lead_machine(slot)
		if ld == null or _flat(at, ld.pos) > MARK_MAX * 1.2 or _point_no(at) != "":
			return false
	give(what, at, slot)
	return true


## The order given (host / solo): the HUD at once, the AI once go() has the call out.
static func give(what: String, at: Vector3, slot: int) -> void:
	mode = what
	point = at
	by_slot = slot
	_wait = CALL_WAIT
	_home = _going_home()
	_sky_t = 0.0
	if _log:
		LogBatch.out("LEADORD %.1f given: %s by slot %d%s" % [_now(), what if what != "" else "none", slot, " at %.0f, %.0f" % [at.x, at.z] if what == "defend" else ""])
	_send()
	_show()


## The call went on the air as `line` (or there's none for it, ""): the AI take it up after it (ORDER PACE).
static func go(line := "") -> void:
	if _wait < 0.0:
		return
	_wait = -1.0
	_tk = OrderPace.merge(_tk, "LEAD %s" % NAMES[mode])
	_tk["beat"] = randf_range(BEAT.x, BEAT.y)
	_tk["voice"] = line  # (its last word, not the subtitle's end: that stays up 2 s more)
	if line != "" and Game.radio != null:
		_tk["lines"][line] = [float(Game.radio.t), -1.0]  # (OrderPace.says_order: no bark cuts it)
	_think_t = 0.0


## It's over, on its own: at once.
static func end(why: String) -> void:
	if mode == "":
		return
	if _log:
		LogBatch.out("LEADORD %.1f over: %s (%s)" % [_now(), mode, why])
	OrderPace.cancel(_tk, why)
	_tk = {}
	_wait = -1.0
	mode = ""
	for w in Game.wing:
		if w is Wingman:
			_drop(w)
	_send()
	if _main != null and _main.hud != null:
		_main.hud.toast("ORDER OVER: %s" % why, 2.5)


static func _show() -> void:
	if _main != null and _main.hud != null:
		_main.hud.toast("ORDER: %s" % NAMES[mode], 2.0)


static func _send() -> void:
	_net_t = NET_AGAIN
	if Net.online() and Net.is_host():
		Net.send_fx("lord", Vector3(float(MODES.find(mode)), float(by_slot), 0.0), point)


## The host's word (main_core._on_fx "lord"), for this machine's HUD.
static func from_net(a: Vector3, b: Vector3) -> void:
	if Net.is_host():
		return
	var was := mode
	mode = MODES[clampi(int(a.x), 0, MODES.size() - 1)]
	by_slot = int(a.y)
	point = b
	if mode != was:
		_show()
		if _log:
			LogBatch.out("LEADORD %.1f the host's word: %s by slot %d at %.0f, %.0f" % [_now(), mode if mode != "" else "none", by_slot, b.x, b.z])


## The two elements drawn in (WingPairs)?
static func split() -> bool:
	return mode == "split" and _wait < 0.0 and _tk.size() > 0 and OrderPace.since(_tk) >= 0.0


## The machine in the lead's slot, a human's: the player, or a guest's as the host sees it.
static func lead_machine(slot: int):
	if _main == null:
		return null
	if _main.player != null and int(_main.player.slot) == slot:
		return _main.player
	var r = _main.remotes.get(slot)
	return r if r != null and is_instance_valid(r) else null


## May the order have this wingman now? (`posted`: on a line post is no bar: story_groups takes it off for the order)
static func _can(w: Wingman, posted := false) -> bool:
	if not w.alive or w.phase != "mech" or w.scripted or w.hostile or w.going_home or w.panic != "" or w.rearming or w.puppet != null \
			or w.story_park or w.doctrine != "" or w.focus_blob >= 0 or w.hunt_nest >= 0 or not _flight_slot(int(w.slot)):
		return false
	if not posted and (w.story_post != Vector3.INF or not w.focus_c.is_empty()):
		return false
	var st = _main.story
	return st == null or not is_instance_valid(st) or st.leader_for(w) == st.flight_lead()


## Its turn has come after the call (ORDER PACE)?
static func _heard(w: Wingman) -> bool:
	if _wait >= 0.0 or _tk.is_empty() or OrderPace.dead(_tk):
		return false  # (the call not out yet: the ticket's still the last order's)
	var s := OrderPace.since(_tk)
	return s >= 0.0 and s >= w.order_stagger() * TURNS


## (story_groups' line posts) this wingman is wanted off its post for the order.
static func wants(w: Wingman) -> bool:
	return mode != "" and (_heard(w) or w.order_mode != "") and _can(w, true)


## The lead a wingman flies on (WingPairs.lead_for asks first), null: no order's.
static func lead_for(w: Wingman):
	if not _any or w.order_lead == null or not is_instance_valid(w.order_lead):
		return null
	return w.order_lead


## Host, every frame (WingPairs.tick).
static func tick(dt: float) -> void:
	if mode == "" and not _any:
		return
	if _cost == null:
		_tick(dt)
		return
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	_cost.append(Time.get_ticks_usec() - t0)
	if _cost.size() == 600:
		var c := Array(_cost)
		c.sort()
		LogBatch.out("LEADORD COST %s, %d AI: %.1f us a frame on average, middle %d, worst %d (600 frames)" % [mode, Game.wing.size(), c.reduce(func(a, b): return a + b) / 600.0, c[300], c[599]])
		_cost.clear()


static func _tick(dt: float) -> void:
	if _wait >= 0.0:
		_wait -= dt
		if _wait < 0.0:
			_wait = 0.0
			go()
	if mode != "":
		_net_t -= dt
		if _net_t <= 0.0:
			_send()
	_think_t -= dt
	_step += dt
	if _think_t <= 0.0:
		_think_t = THINK_TURN if not _tk.is_empty() and not OrderPace.dead(_tk) and OrderPace.since(_tk) < 2.0 else THINK
		_think()
		_step = 0.0
	if _def != null and _def_to != Vector3.INF:
		_alt = WingElement.fly(_def, _def_to, _alt, dt)


static func _think() -> void:
	var ld = lead_machine(by_slot)
	if mode != "":
		if ld == null or not bool(ld.alive) or String(ld.phase) != "mech":
			end("LEAD DOWN")
			return
		if not _home and _going_home():
			end("GOING HOME")
			return
		if mode == "defend" and not _hold_point(ld):
			return
	var n := 0
	var i := 0
	for w in Game.wing:
		if not (w is Wingman) or int(w.slot) == by_slot:
			continue
		if _flight_slot(int(w.slot)):
			i += 1
		if _heard(w):
			if mode != "" and _can(w):
				_take(w, ld, i - 1)
			elif w.order_mode != "":
				_drop(w)
		elif w.order_mode != "" and not _can(w):
			_drop(w)  # (off on something that comes first, a new order still being said)
		if w.order_mode != "":
			n += 1
	_any = n > 0
	if not _any or mode != "defend":
		if not _on_point():
			_def = null
			_def_to = Vector3.INF


## A wingman still on the last DEFEND's point (a new order it hasn't taken up yet)?
static func _on_point() -> bool:
	for w in Game.wing:
		if w is Wingman and w.order_lead != null and is_same(w.order_lead, _def):
			return true
	return false


## The order taken up, or kept.
static func _take(w: Wingman, ld, i: int) -> void:
	var k := maxi(i, 0) % FOLLOW_SPOTS.size()
	var lead = ld
	var fl := Vector3.INF
	var push := FOLLOW_PUSH
	match mode:
		"follow":
			fl = FOLLOW_SPOTS[k]
		"formation":
			fl = _slot(w, k)
			push = 0.0
		"defend":
			if _def == null:
				_def_start()
			lead = _def
			fl = DEF_SPOTS[k]
			push = DEF_PUSH
		"split":
			lead = null  # (WingPairs hands them out)
			push = SPLIT_PUSH
	if w.order_mode != mode:
		OrderPace.took(_tk, w.callsign)
		if _log:
			LogBatch.out("LEADORD %.1f %s takes up %s" % [_now(), w.callsign, mode])
		_fresh(w)
	w.order_mode = mode
	w.order_lead = lead
	w.order_flank = fl
	w.order_push = push


static func _drop(w: Wingman) -> void:
	if w.order_mode == "":
		return
	if _log:
		LogBatch.out("LEADORD %.1f %s off its order (%s)" % [_now(), w.callsign, w.order_mode])
	w.order_mode = ""
	w.order_lead = null
	w.order_flank = Vector3.INF
	w.order_push = -1.0
	_fresh(w)


## Its fight's spot planned anew at its next think (and a flank it was working round to, let go).
static func _fresh(w: Wingman) -> void:
	if not w._cf_c.is_empty():
		w._cf_end("the lead's order")
	w._tac_off_v = Vector3.INF
	w._tac_plan_t = 0.0


## STAY IN FORMATION's spot: its NOE slot, so it's in the same place on its feet; FORM_SPOTS where that isn't one.
static func _slot(w: Wingman, k: int) -> Vector3:
	var d := Vector2(w.slot_offset.x, w.slot_offset.z).length()
	return Vector3(w.slot_offset.x, 0.0, w.slot_offset.z) if d >= FORM_MIN and d <= FORM_MAX else FORM_SPOTS[k]


# --- DEFEND THAT POINT ---

static func _def_start() -> void:
	var who := []
	for w in Game.wing:
		if w is Wingman and _can(w):
			who.append(w)
	_def = Story.Lead.new()
	_def.slot = by_slot
	_crowd = false
	_scan_t = 0.0
	_def_to = point
	var at: Vector3 = who[0].pos if not who.is_empty() else point
	var yaw := atan2(-(point.x - at.x), -(point.z - at.z))
	_alt = WingElement.lead_from(_def, who, yaw, false)
	if who.is_empty() or _flat(_def.pos, point) < DEF_NOE:
		_def.pos = point
		_def.vel = Vector3.ZERO
		_alt = 0.0


## The point still one to hold? (false: the order's over)
static func _hold_point(ld) -> bool:
	if _flat(ld.pos, point) > FAR_R:
		end("YOU ARE TOO FAR FROM THE POINT")
		return false
	_sky_t = _sky_t + _step if WingElement.sky_low(point, SKY) else 0.0
	if _sky_t >= SKY_T:
		end("LASER-CLASS CAN SEE THE POINT")
		return false
	if _def == null or not _heard_any():
		return true
	_scan_t -= _step
	if _scan_t <= 0.0:
		_scan_t = 1.0
		var r: Array = WingElement.scan([["p", point, CROWD_R]]).get("p", [])
		var n := int(r[2]) if not r.is_empty() else 0
		var was := _crowd
		_crowd = n >= (CROWD_OK if _crowd else CROWD_N)
		if was != _crowd and _log:
			LogBatch.out("LEADORD %.1f the point is %s (%d BETA within %.0f m)" % [_now(), "overrun: they hold short of it" if _crowd else "clear enough: back up to it", n, CROWD_R])
	_def_to = point
	if _crowd:
		var back := Vector3(ld.pos.x - point.x, 0.0, ld.pos.z - point.z)
		var short := _ground(point + back.limit_length(BACK_D))
		if not WingElement.sky_low(short, SKY):
			_def_to = short
	return true


static func _heard_any() -> bool:
	return not _tk.is_empty() and OrderPace.since(_tk) >= 0.0


## The flight on its way home (a sortie withdrawn, recalled or broken off, its last leg, the story's ending)?
static func _going_home() -> bool:
	var st = _main.story if _main != null else null
	if st == null or not is_instance_valid(st):
		return false
	if String(st.ending) != "" or String(st.beat.get("stage", "")) == "rtb":
		return true
	var ss = st.ss
	return ss != null and is_instance_valid(ss) and (ss._withdrawn or ss.aborted or ss.recalled)


# --- the HUD ---

const MARK_COL := Color(0.45, 0.85, 1.0, 0.9)
const CHIP_LOW := 800.0  # px: on a HUD lower than this the chip goes beside the weapons chip (under it, the DATALINK log covers it)


## The order's chip, from the chips' column (Hud._order_chip). `fan`: the column's on the right edge, with no log under it.
static func chip_rect(col: Vector2, h: float, fan: bool) -> Rect2:
	if h < CHIP_LOW and not fan:
		return Rect2(col + Vector2(288, h * 0.5 + (172 if WeaponsOrder.player_leads() else 202)), Vector2(170, 22))  # (higher up, the lead's name is there: not yours)
	return Rect2(col + Vector2(52, h * 0.5 + 230), Vector2(230, 22))


## The defended point: a small ring and its distance, when it's on the screen (Hud._draw_over).
static func draw_mark(hud, f: Font, w: float, h: float) -> void:
	if mode != "defend" or hud.p == null or not hud.p.alive:
		return
	var q: Vector3 = hud._proj(point + Vector3(0, 6.0, 0))
	if q.z <= 0.0 or not hud._on_screen(q, w, h, 30.0):
		return
	var s := Vector2(q.x, q.y)
	hud._ci.draw_arc(s, 9.0, 0.0, TAU, 20, MARK_COL, 1.5)
	hud._ci.draw_circle(s, 2.0, MARK_COL)
	var y := s.y + 25.0
	var c: Vector2 = hud._ret_at  # (by the reticle: its words go clear of it, over it or under it)
	var third: bool = hud.world_cam != null and hud.world_cam.is_inside_tree() and hud.world_cam.current
	var clear := 72.0 if third else 48.0  # (third person's ring is bigger)
	if absf(s.x - c.x) < clear + 42.0 and absf(s.y - c.y) < clear + 18.0:
		y = maxf(y, c.y + clear + 10.0) if s.y >= c.y else minf(s.y - 14.0, c.y - clear)
	var txt := Lang.t("DEFEND %d m" % roundi(_flat(hud.p.pos, point)))
	hud._ci.draw_string_outline(f, Vector2(s.x - 60.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 4, Color(0, 0, 0, 0.6))
	hud._ci.draw_string(f, Vector2(s.x - 60.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, MARK_COL)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _now() -> float:
	return float(_main.mission_t) if _main != null else 0.0


# --- tests ---

## Every machine, every tick of a test run (WeaponsOrder.update).
static func test_tick(dt: float) -> void:
	if _main == null or _main.player == null or Game.radio == null:
		return
	var p = _main.player
	if _test_slot != 0:
		Game.radio.leader_slot = _test_slot if _test_slot > 0 else Net.my_slot
	if not _test.is_empty():
		if _now() >= float(_test[0][0]):
			var e: Array = _test.pop_front()
			var at := _ground(p.pos + Basis(Vector3.UP, p.yaw) * Vector3(float(e[2]), 0.0, -float(e[3])))
			match String(e[1]):
				"rearm", "back":
					for w in Game.wing:
						if w is Wingman and w.alive:
							if e[1] == "rearm":
								FlightNav.Rearm.send(w, at, 0.0, "TEST")
							else:
								FlightNav.Rearm.back(w, "TEST")
				"ring":  # (the wheel left open: 1 at 6 0, 2 at 6 0 0)
					RadioWheel.live.open()
					for n in int(e[2]):
						for i in RadioWheel.live._items.size():
							if int(RadioWheel.live._items[i]["key"]) == 0:
								RadioWheel.live._choose(i)
								break
				"close":
					RadioWheel.live.close()
				"aim":  # (degrees up, turned by degrees)
					p.aim_pitch = deg_to_rad(float(e[2]))
					p.yaw += deg_to_rad(float(e[3]))
				"forge":  # (a guest who doesn't lead sends order <n> all the same, as itself, then in the lead's name)
					var cats: Array = RadioWheel.data()["categories"]
					for i in cats.size():
						if cats[i].has("flight_order") and int(cats[i]["key"]) == int(e[2]):
							var m := {"s": Net.my_slot if float(e[3]) == 0.0 else int(Game.radio.leader_slot), "w": 0, "c": i, "i": 0, "v": "hero", "n": 900 + i, "p": p.pos}
							LogBatch.out("LEADORD test: forged %s as slot %d (I'm %d)" % [cats[i]["flight_order"], m["s"], Net.my_slot])
							Net.send_sortie_ev("rw", m)
				"shot":
					_shot(int(e[2]))
				"wheel":  # (by the wheel itself: 6 0 0 <the first number>)
					var rw = RadioWheel.live
					if int(e[2]) == 2:
						p.aim_pitch = deg_to_rad(-20.0)  # (DEFEND: the ground ahead in the sights)
					rw.open()
					if rw.step == 0:
						LogBatch.out("LEADORD test: the wheel won't open (%s)" % rw._refusal())
						return
					for k in [0, 0, int(e[2])]:
						for i in rw._items.size():
							if int(rw._items[i]["key"]) == k:
								LogBatch.out("LEADORD test: key %d %s" % [k, rw._items[i]["label"]])
								rw._choose(i)
								break
				_:
					var no := _point_no(at) if e[1] == "defend" else ""
					if no != "":
						LogBatch.out("LEADORD test: the wheel would refuse it (%s); given all the same" % no)
					give(String(e[1]), at if e[1] == "defend" else Vector3.ZERO, Net.my_slot)
					go()
	if not _log:
		return
	_log_t -= dt
	if _log_t > 0.0:
		return
	_log_t = 1.0
	var bits := []
	for w in Game.wing:
		if not (w is Wingman) or not _flight_slot(int(w.slot)):
			continue
		var mate := INF
		for o in [p] + Game.wing:
			if is_instance_valid(o) and o != w and bool(o.alive):
				mate = minf(mate, _flat(o.pos, w.pos))
		bits.append("%d %s lead %.0f point %.0f mate %.0f beta %.0f shots %d%s%s%s" % [w.slot, ("up" if w.phase == "mech" else String(w.phase)) if w.alive else "DEAD", _flat(p.pos, w.pos),
			_flat(point, w.pos) if mode == "defend" else -1.0, mate, minf(w._near_me, 9999.0), w.shots, " rearm" if w.rearming else "", " " + w.rescue_role if w.rescue_role != "" else "", " " + w.panic if w.panic != "" else ""])
		bits[-1] += " %s%s" % ["noe" if w.noe else (w.tac if w.tac != "" else "jump"), " blade" if w.melee != null and w.melee.engaged else ""]
	if _def != null:
		bits.append("its lead %.0f from the point, %.0f m/s%s" % [_flat(_def.pos, _def_to), Vector2(_def.vel.x, _def.vel.z).length(), " noe" if _def.noe else ""])
	LogBatch.out("LEADORDPOS %.1f %s | %s" % [_now(), mode if mode != "" else "none", " | ".join(bits)])


## --lead-order-shots=<folder>: "shot@<s>:<n>" saves <n>.png there (windowed only).
static func _shot(n: int) -> void:
	await RenderingServer.frame_post_draw
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lead-order-shots="):
			_main.get_viewport().get_texture().get_image().save_png(a.substr(19).path_join("%d.png" % n))
