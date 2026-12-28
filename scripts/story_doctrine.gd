extends "res://scripts/story_deaths.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 10 of 12: the kill doctrine (kd_*)
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func _kd_enter(id: String) -> void:
	kd.close_beat()
	for w in flight.values():
		if w is Wingman and (w as Wingman).doctrine != "":
			w.doctrine = ""
			w.hunt_nest = -1
		if w is Wingman:
			w.face_at = Vector3.INF
			w.fray_t = 0.0
	if _kd_prompt:
		hud.prompt_text = ""
		_kd_prompt = false
	_kd_net = ""
	_kd_ack = ""
	if sortie and ss != null and not ss.authority():
		return
	if KillDoctrine.forced == "old" and KillDoctrine.is_kill(beat):
		kd.begin(id)  # (tests: the old kill on the legs, the audit only: WING GROUNDED IN HERD fails it)
		kd.audit_only = true
		return
	if not KillDoctrine.for_beat(beat):
		return
	kd.begin(id)
	# (the approach: at NOE onto the group, orbiting it at speed if she's there before the call's out: never down onto
	# the legs before the flight knows how it's going in; the one route authority's plan, FlightRoute "orbit")
	var l: Dictionary = beat.get("lead", {})
	_kd_lead({"mode": "plan", "to": l.get("to", "lead"), "speed": maxf(float(l.get("speed", 130.0)), 130.0), "agl": 12.0, "end": "orbit"}, false)
	if _log:
		LogBatch.out("KILLDOCTRINE %.1f %s: a Laser-class kill: the lead calls the doctrine on the approach" % [m.mission_t, id])


## A human SL's pick (the radio wheel; a client's arrives as "kd_pick").
func kd_player_pick(choice: String) -> void:
	if choice in [KillDoctrine.STRIKE, KillDoctrine.GRIND] and kd.open_for_player():
		kd.player_pick = choice
		if _log:
			LogBatch.out("KILLDOCTRINE %.1f the flight lead (a human) picks %s on the radio" % [m.mission_t, choice.to_upper()])


## A client: the host's pick.
func kd_from_net(choice: String) -> void:
	_kd_net = choice
	_kd_key(choice)


## Can this machine's pilot pick the kill order now (the radio wheel's KILL ORDER)?
func kd_pick_open() -> bool:
	if ss == null:
		return false
	var who: Array = ss.sl()
	if int(who[0]) != p.slot or bool(who[1]):
		return false
	if ss.authority():
		return kd.open_for_player()
	return KillDoctrine.for_beat(beat) and _kd_net == ""
