class_name WeaponsOrder
extends RefCounted
## The flight's standing fire order (the Developer, 2026-10-10): WEAPONS FREE (the default: nothing
## changes for a mission that never mentions it) or WEAPONS HOLD.
##
## HOLD: the AI wingmen track targets but don't open fire, except in self-defence (allows()):
## anything within SELF_R of them (it's on them: a Tank-class at their feet, a Grappler at claw reach,
## the 70 m the story's "hold your fire" always allowed), a Tank-class in the air within LEAP_R (a leap
## coming at them or a mate), a Grappler mid-swing within SWING_R. Clingers on a mate are still shot
## off (main.gd's peel is a rescue, not an engagement). The player is never blocked: the order is
## the flight lead's word to the AI, the player's own guns are theirs.
##
## Who gives it: the flight lead (Radio.leader_slot).
##   * An AI lead (Kagari / Taka-1, Tachibana, Kurosawa as acting lead, a generated slot 1) calls it
##     on its own: weapons hold on a transit the mission marks (mission JSON "weapons": "hold"), then
##     "<FLIGHT>, weapons free!" on contact (awake BETA within AUTO_R of the lead: not the radar's
##     8.5 km "contact" call, which comes at launch on most maps) or within "weapons_free_r" m
##     (default FREE_R) of the mission's objective (the HUD waypoint).
##   * A human lead (you in slot 1 / the lead's slot, or a multiplayer lead): key 3 toggles it, or
##     "/hold" / "/free" typed on the comms (Enter). The bark goes out in your own voice.
## Data: a mission's "weapons": "hold" | "free" (the start), "weapons_free_r" (m), "weapons_auto": false
## (the AI lead never calls it free on its own: a cue does); story cues [t, "weapons", "hold"|"free"
## (, "quiet")] (story.gd), and apply() for other mission scripts (the modular sorties). The bark:
## radio line weapons_<free|hold>_<lead speaker> (data/radio_lines_weapons.json, a CALL to "flight":
## the flight's own name, "Zero, weapons free!", stitched from callsign clips like every call).
## HUD: a chip under the formation-lock chip once the order's in play (Hud._weapons_chip).
## Net: the host's word is the flight's (fx "wpn": a.x 1 hold / 0 free, a.y the slot that gave it);
## a client lead's toggle goes to everyone the same way.
## Tests: --weaponslog prints every change (WEAPONS lines) and every AI round held (WEAPONS held, 1/s).

const SELF_R := 70.0
const LEAP_R := 140.0
const SWING_R := 120.0
const FREE_R := 2500.0
const AUTO_R := 900.0
const KEY_HINT := "3"

static var hold := false
static var in_play := false  # the order has been given this mission (the HUD shows it from then on)
static var auto_free := true
static var free_r := FREE_R
static var by_slot := 0
static var held_rounds := 0  # (tests) AI rounds not fired for the order
static var _main = null
static var _check_t := 0.0
static var _log := "--weaponslog" in OS.get_cmdline_user_args()
static var _held_log_ms := 0
static var _start_bark := false
## ORDER PACE (scripts/order_pace.gd): the AI flight takes a new order up once it's been said, the lead
## first, the rest one by one (Wingman.order_stagger); until then each fires as the order it had (_ai_was).
static var _ai_tk := {}
static var _ai_was := false
const START_BARK_T := 10.0  # s into the mission: a held start is called once the radio's clear after this


## main.gd, a mission starting: back to FREE, then the mission's own start.
static func begin(main, md: Dictionary) -> void:
	_main = main
	LeadOrders.begin(main)  # (the flight lead's other orders: none)
	hold = false
	in_play = false
	by_slot = 0
	held_rounds = 0
	auto_free = bool(md.get("weapons_auto", true))
	free_r = float(md.get("weapons_free_r", FREE_R))
	_start_bark = false
	_ai_tk = {}
	if String(md.get("weapons", "free")) == "hold":
		set_order(true, false, "mission start")
		in_play = true
		# (no start bark: the Developer 2026-11-19 "the lead says weapons hold after [the launch], remove it entirely";
		# the hold stands silently, on the HUD chip. _start_bark stays false.)


## A mission script's cue: "hold" / "free" (bark false: someone's own line says it).
static func apply(what: String, bark := true) -> void:
	set_order(what == "hold", bark, "cue")


## Is the player the flight lead (the order is theirs to give)?
static func player_leads() -> bool:
	return Game.radio != null and Net.my_slot == int(Game.radio.leader_slot)


## Set the order. `bark`: the lead says it on the radio. Returns whether it changed.
static func set_order(h: bool, bark := true, why := "", from_net := false) -> bool:
	in_play = true
	if h == hold:
		return false
	if why != "mission start":
		if not OrderPace.pending(_ai_tk):
			_ai_was = hold  # (what the AI flight was firing under: kept till each takes the new one up)
		_ai_tk = OrderPace.merge(_ai_tk, "WEAPONS %s" % ("HOLD" if h else "FREE"))
		if OrderPace.log_on:
			for w in Game.wing:
				if w is Wingman and w.alive:
					w.order(_ai_tk, func() -> void: pass)  # (the logs: when each takes it up; held_for does the rest)
	hold = h
	by_slot = int(Game.radio.leader_slot) if Game.radio else 1
	if _log:
		var t: float = _main.mission_t if _main else 0.0
		LogBatch.out("WEAPONS t=%.1f %s (%s, lead slot %d%s)" % [t, "HOLD" if h else "FREE", why, by_slot, ", net" if from_net else ""])
	if bark:
		_bark()
	if _main and _main.hud:
		_main.hud.toast("WEAPONS HOLD  兵器使用制限" if h else "WEAPONS FREE  射撃自由", 2.5)
	if not from_net and Net.online():
		Net.send_fx("wpn", Vector3(1.0 if h else 0.0, float(Net.my_slot), 0.0), Vector3.ZERO)
	return true


## The player's key / comms command: only the lead gives it (anyone else gets told who does).
static func player_order(h: bool) -> void:
	if not player_leads():
		if _main and _main.hud:
			_main.hud.toast("WEAPONS ORDER: FLIGHT LEAD (%s)" % ("HOLD" if hold else "FREE"), 2.0)
		return
	set_order(h, true, "player")


static func toggle() -> void:
	player_order(not hold)


## Another machine's order (main.gd _on_fx "wpn"). A human lead's bark was theirs to say; an AI
## lead's (the host's) is said here too, in its voice.
static func from_net(a: Vector3) -> void:
	var slot := int(a.y)
	set_order(a.x > 0.5, not Net.is_human(slot), "net", true)


## The lead's bark: "<FLIGHT>, weapons free!" in the lead's own voice (a generated lead: their
## own stand-in, PilotGen map; nobody with the line: silent, the HUD still shows it).
static func _bark() -> void:
	var r = Game.radio
	if r == null:
		return
	var sp := "me" if player_leads() else _lead_speaker()
	var id := "weapons_%s_%s" % ["hold" if hold else "free", sp]
	if not r.EVENTS.has(id) and not PilotGen.covers(sp.to_upper()):
		id = "weapons_%s_01" % ("hold" if hold else "free")  # (a lead without the line: the stock one)
	r.long_age[id] = true  # (an order: it waits out the contact chatter rather than going stale)
	r.event(id, true, true)


## The lead's radio speaker id (lower case): the story flight's cast member in the lead slot, else
## the slot's own ("01").
static func _lead_speaker() -> String:
	var r = Game.radio
	var ls: int = int(r.leader_slot) if r else 1
	if _main and _main.story:
		for cs in _main.story.slots:
			if int(_main.story.slots[cs]) == ls:
				return String(cs).to_lower()
	return "%02d" % ls


## main.gd, every tick (host): an AI lead calls weapons free on contact or near the objective.
static func update(dt: float) -> void:
	if LeadOrders.testing:
		LeadOrders.test_tick(dt)
	if _start_bark and _main and _main.mission_t > START_BARK_T and Game.radio and Game.radio.current.is_empty():
		_start_bark = false
		if hold and not player_leads() and not Net.is_human(int(Game.radio.leader_slot)):
			_bark()
	if not hold or not auto_free or _main == null or player_leads() or (Net.online() and not Net.is_host()):
		return
	if Net.is_human(int(Game.radio.leader_slot) if Game.radio else 1):
		return  # a human lead calls it
	_check_t -= dt
	if _check_t > 0.0:
		return
	_check_t = 0.5
	var m = _main
	var lead_pos: Vector3 = m.player.pos
	for w in Game.wing:
		if w is Wingman and w.alive and int(w.slot) == int(Game.radio.leader_slot):
			lead_pos = w.pos
	var why := ""
	if not Game.swarm.nearest_active(lead_pos, AUTO_R).is_empty() or (TunnelSwarm.live != null and TunnelSwarm.live.contact(lead_pos, minf(AUTO_R, 320.0))):
		why = "BETA within %d m" % roundi(AUTO_R)
	elif m.hud and m.hud.waypoint != Vector3.ZERO and _objective_marker(m) and Vector2(m.hud.waypoint.x - lead_pos.x, m.hud.waypoint.z - lead_pos.z).length() < free_r:
		why = "objective within %d m" % roundi(free_r)
	if why != "":
		set_order(false, true, why)


## Is the HUD waypoint an objective (something to be near), not the flight itself? A story beat whose
## waypoint is "lead" (the marker rides the lead: always "within reach") or "start_heading" (the way
## out of the start: LASERJAGD's ridge post has its first turn 900 m off) isn't one: the old test
## called WEAPONS FREE on the pad, at 0.5 s from the ridge post and at take-off from the airfield.
static func _objective_marker(m) -> bool:
	if m.story == null:
		return true
	if String(m.story.beat.get("id", "")).begins_with("start"):
		return false  # (the pad / FARP: LASERJAGD's start_farp marks the front 2 km off, and the lead called
		# weapons free before the launch line, the Developer 2026-11-20: "THIS should be the first bark")
	var w = m.story.beat.get("waypoint", "lead")
	return not (w is String and String(w) in ["lead", "start_heading"])


## The order AI wingman w fires under now: the new one once it's taken it up (ORDER PACE), else the old.
static func held_for(w) -> bool:
	if OtherWing.owns(w.slot):
		return false  # (THE OTHER FLIGHT isn't under this flight's lead: its guns are free)
	if _ai_tk.is_empty() or OrderPace.dead(_ai_tk):
		return hold
	var s := OrderPace.since(_ai_tk)
	if s >= 0.0 and s >= w.order_stagger():
		return hold
	return _ai_was


## Wingman._shoot: may AI wingman w fire on `c` (dist m away) under the order it holds (held_for)?
static func allows_for(w, c: Dictionary, dist: float) -> bool:
	if not held_for(w):
		return true
	return allows(c, dist, true)


## May an AI pilot fire on `c` (dist m away) under the order (`held`: under HOLD whatever the flight's
## is now)? (The story's own hold_fire / cease_fire are checked there too.)
static func allows(c: Dictionary, dist: float, held := false) -> bool:
	if not hold and not held:
		return true
	if dist <= SELF_R:
		return true
	if Swarm.bair(c) and String(Swarm.bkind_or(c, "")) == "tank" and dist <= LEAP_R:
		return true
	if c.has("swing") and dist <= SWING_R:
		return true
	held_rounds += 1
	if _log and Time.get_ticks_msec() - _held_log_ms > 1000:
		_held_log_ms = Time.get_ticks_msec()
		LogBatch.out("WEAPONS held (%d AI trigger pulls so far): %s at %.0f m" % [held_rounds, Swarm.bkind_or(c, "?"), dist])
	return false
