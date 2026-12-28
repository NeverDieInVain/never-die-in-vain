class_name SortieFlow
extends RefCounted
## THE SORTIE FLOW (the lounge port, phase 3: docs/lobby_iso_port_plan.md): the rules and state of a sortie between
## the MISSION BOARD and the launch, drawn out of lounge.gd so the old lounge and the iso base (ChibiLobby) share one
## system. A pilot primes a sortie (they lead it) -> "seating" (the wing sits in the briefing room, R when ready) ->
## "briefing" -> "launch" (R to sortie; when the whole seated wing is ready the leader's countdown launches it).
## The leader decides each phase; the host owns the base record.
##
## The world (the lobby scene) answers, by these methods:
##   flow_mission() -> Dictionary          the selected / primed mission
##   flow_category(m) -> String            "story", "training", "sortie" (the board's tabs)
##   flow_me_seated() -> bool              am I in a briefing room seat
##   flow_seated_others() -> Array         the other humans' slots seated in the briefing room
##   flow_base_others() -> Array           the other humans' slots about the base (not out on a sortie), seated or not
##   flow_captain_at_podium() -> bool      the briefer is up front
##   flow_on_phase(p)                      a new phase (not "launch"): start / stop the briefing, the projector
##   flow_say(who, text, secs)             a subtitle line
##   flow_note(text)                       the MISSION BOARD's note
##   _prime(on, ai, snap)                  prime / stand down in the world (the captain, the wingmates, the PA)

var world: Object
var primed := false  # a pilot has primed a sortie: the captain is (going) in the briefing room
var leader := -1  # the slot that primed it (it runs the briefing and launches it)
var cfg_ai := true  # mission board: bring the AI wingmates
var phase := "idle"
var is_ready := false
var readies := {}
var pre_ready := {}  # R pressed during the briefing: ready to sortie as soon as it ends
var briefing_done := false
var countdown := -1.0


func _init(w: Object = null) -> void:
	world = w


## This machine runs the primed sortie's briefing and launch (offline: always).
func is_leader() -> bool:
	return not Net.online() or (leader == Net.my_slot and leader > 0)


## The multiplayer story lock: may this machine NOT prime mission m? (online, not the host, a story)
func story_locked(m: Dictionary) -> bool:
	return Net.online() and not Net.is_host() and world.flow_category(m) == "story"


## A story is primed in an online lobby: the host flies it alone (the others stay in the lobby).
func story_primed() -> bool:
	return primed and Net.online() and world.flow_category(world.flow_mission()) == "story"


## CANCEL SORTIE: the sortie's leader or the host may.
func can_cancel() -> bool:
	return primed and (is_leader() or Net.is_host())


## CANCEL SORTIE / スクランブル中止: unprime it at any point before launch and tell the lobby; anyone but the leader or
## the host is told so. True when it was scrubbed.
func cancel() -> bool:
	if not primed:
		return false
	if not can_cancel():
		world.flow_say("MISSION BOARD", "出撃の中止は編隊長のみ可能。\nOnly the sortie leader can cancel.", 3.5)
		world.flow_note("Only the sortie leader (%s) or the host can cancel." % (Net.roster[leader]["name"] if Net.roster.has(leader) else "?"))
		return false
	leader = -1
	world._prime(false, cfg_ai, false)
	Net.send_lounge("prime", {"on": false, "id": Game.mission_id, "ai": cfg_ai, "leader": -1, "cancel": true})
	return true


# --- the WING: which roster pilots fly the sortie's AI slots (PilotGen.picks) ---

## Does this mission (default: the selected one) fly the base's roster pilots? Then the WING is the player's to pick.
## Stories keep their canon cast (shown, locked); the simulator flies alone.
func wing_open(m: Dictionary = {}) -> bool:
	return PilotGen.for_mission(String((m if not m.is_empty() else world.flow_mission()).get("id", Game.mission_id)))


## The WING's slots: the three AI slots. Flying without the host you're 04 and the AI fly 01-03; a human in the lobby
## who boards takes their own slot first (that slot's pick then stays home). A host who leads (HOST SETTINGS > LEAD: list
## item 27) flies 01: the AI slots are 02-04 then.
func wing_slots() -> Array:
	var own := Net.lobby_slot_of_host() if Net.online() else -1
	if own < 1:
		own = Net.PLAYER_SLOT
	return PilotGen.AI_SLOTS.filter(func(s): return s != own)


## No other human in the lobby: the WING must keep a wingman ("no fly alone").
func wing_alone() -> bool:
	return Net.roster.keys().filter(func(s): return s != Net.my_slot).is_empty()


func wing_flyable() -> bool:
	return true  # (flying alone is allowed: the Developer 2026-12-15, "launch sortie solo from mission board")


## The leader, launching with `group`: no fly alone (no other human aboard and no AI wingman: refused).
func wing_can_launch(group: Array) -> bool:
	if true:
		return true  # (flying alone is allowed now; the old rule below is kept for its reasoning)
	if not wing_open() or not cfg_ai:
		return true
	var host_aboard := not Net.online() or Net.is_host() or Net.slot_of_peer(1) in group
	if host_aboard and group.any(func(s): return s != Net.my_slot):
		return true
	var ai: Array = PilotGen.AI_SLOTS.filter(func(s): return not s in group) if host_aboard else wing_slots()
	return not PilotGen.assign(ai).is_empty()


# --- the phases, ready up and launch ---

func set_phase(p: String) -> void:
	phase = p
	if p == "launch":
		# Anyone who pressed R during the briefing is already ready to sortie.
		var keep := pre_ready.duplicate()
		readies = keep
		is_ready = keep.get(Net.my_slot, false)
		pre_ready.clear()
		check_all_ready()
		return
	readies.clear()
	is_ready = false
	countdown = -1.0
	if p != "briefing":
		briefing_done = false
		pre_ready.clear()
	world.flow_on_phase(p)


func set_ready(on: bool) -> void:
	if phase == "idle":
		return
	if story_primed() and not Net.is_host():
		world.flow_say("BRIEFING ROOM", "ストーリーはホスト専用。\nStory missions are host only: you stay in the lobby for this one.", 3.5)
		return
	if phase == "briefing":
		pre_ready[Net.my_slot] = on
		Net.send_lounge("ready", {"ready": on, "phase": "launch"})
		return
	is_ready = on
	readies[Net.my_slot] = on
	Net.send_lounge("ready", {"ready": on, "phase": phase})
	check_all_ready()


## Leader: is everyone seated in the briefing room ready for this phase (and the captain up front)? Pilots who aren't
## in a briefing seat aren't waited for: they stay behind.
func check_all_ready() -> void:
	if not is_leader():
		return
	var all: bool = is_ready and world.flow_me_seated()
	for s in seated_pilots():
		if not readies.get(s, false):
			all = false
	if phase == "seating" and all and world.flow_captain_at_podium():
		Net.send_lounge("phase", {"phase": "briefing"})
		set_phase("briefing")
	elif phase == "launch":
		var was := countdown
		countdown = 4.0 if all else -1.0
		Net.send_lounge("countdown", {"on": all})
		if all and was < 0.0:
			_say_left_behind()


## LEFT AT THE BASE (player report NDIV-1Q, "my friend get left behind": the friend wasn't sat in the briefing room, so
## the launch left them, and nobody was told). The leader, the countdown begun: who about the base isn't seated and stays.
## (Their own machines say so to them: on_msg "countdown". The launch still takes whoever is seated and ready when the
## countdown ends; a pilot who sits and presses R in it restarts it and goes too.)
func _say_left_behind() -> void:
	if not Net.online() or story_primed() or not world.has_method("flow_base_others"):
		return
	var going: Array = seated_pilots()
	var names := PackedStringArray()
	for s in world.flow_base_others():
		if not s in going and Net.roster.has(s):
			names.append(String(Net.roster[s].get("name", "?")))
	if names.is_empty():
		return
	var line := "%s isn't seated in the briefing room: they'll stay at the base." if names.size() == 1 else "%s aren't seated in the briefing room: they'll stay at the base."
	world.flow_say("BRIEFING ROOM", line % ", ".join(names), 5.0)
	LogBatch.out("LAUNCH countdown: staying at the base (not seated): %s" % ", ".join(names))


## The other pilots sitting in the briefing room right now.
func seated_pilots() -> Array:
	if story_primed():
		return []  # (the story lock: the host flies it alone)
	return world.flow_seated_others()


## The launch countdown running down (the leader launches at zero). Every frame.
func tick(dt: float) -> void:
	if countdown < 0.0:
		return
	countdown -= dt
	if countdown <= 0.0 and is_leader():
		countdown = -1.0
		launch_group()


## Leader, countdown over: launch with the pilots seated and ready. The host aboard: the usual co-op (the host launches
## it); the host not aboard: this machine flies it, leader alone.
func launch_group() -> void:
	var group := [Net.my_slot]
	for s in seated_pilots():
		if readies.get(s, false):
			group.append(s)
	var mission: Dictionary = world.flow_mission()
	var mname := String(mission.get("name", Game.mission_id))
	if not wing_can_launch(group):
		countdown = -1.0
		world.flow_say("MISSION BOARD", "単独出撃は禁止。僚機を選べ。\nYou can't fly alone: pick at least one wingman in the WING.", 4.0)
		LogBatch.out("LAUNCH refused: no fly alone (group %s, wing %s)" % [str(group), JSON.stringify(PilotGen.picks_wire())])
		return
	if not Net.online():
		Net.begin()
	elif Net.is_host():
		Net.begin(group, mname)
	else:
		var host_slot := Net.slot_of_peer(1)
		if host_slot in group:
			Net.send_lounge("launch", {"group": group, "name": mname}, host_slot)
		else:
			if group.size() > 1:
				Net.send_chat("(Co-op sorties need the host aboard: I'm flying this one alone.)")
			Net.begin_local(mname)


## The lobby messages the flow owns ("ready", "phase", "countdown", "launch"); true when it took it.
var _pend_phase: Array = []
## The phase a pilot sent before this machine knew it led (IsoNet._on_prime, once it does).
func phase_pending() -> void:
	if _pend_phase.size() == 2 and int(_pend_phase[0]) == leader and primed and String(_pend_phase[1]) in ["briefing", "launch"]:
		set_phase(String(_pend_phase[1]))
	_pend_phase = []


func on_msg(slot: int, kind: String, data: Dictionary) -> bool:
	match kind:
		"ready":
			if String(data.get("phase", "")) == "launch" and phase == "briefing":
				pre_ready[slot] = bool(data["ready"])
			elif String(data.get("phase", phase)) == phase:
				readies[slot] = bool(data["ready"])
				check_all_ready()
		"phase":
			if slot == leader:
				set_phase(String(data["phase"]))
			elif leader <= 0:
				# (a newcomer: a leader that isn't the host told it the phase before the host's "prime" said who leads; kept
				# till it does: phase_pending)
				_pend_phase = [slot, String(data["phase"])]
		"countdown":
			if slot == leader:
				var was := countdown
				countdown = 4.0 if data["on"] else -1.0
				if bool(data["on"]) and was < 0.0 and not story_primed() and not (world.flow_me_seated() and (is_ready or pre_ready.get(Net.my_slot, false))):
					# (NDIV-1Q: not seated and ready, this pilot stays at the base when it ends: say so while there's time)
					world.flow_say("BRIEFING ROOM", "The wing is launching. Sit in the briefing room and press R to go with them.", 4.0)
					LogBatch.out("LAUNCH countdown from slot %d: I'm not seated and ready, told to sit" % slot)
		"launch":
			if Net.is_host() and primed and Net.my_slot in data.get("group", []):
				Net.begin(data["group"], String(data.get("name", "")))
		_:
			return false
	return true
