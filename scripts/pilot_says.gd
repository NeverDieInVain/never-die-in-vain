extends RefCounted
## The MISSION BUILDER's PILOT SAYS (the Developer 2026-12-28: "CP lines and then a few generic pilot ones"): an event's
## ["pilotsay", "pl_move_next"] has one of the flight's AI pilots say a generic line in their own voice, whoever can.
## Words: data/pilot_pool.json lines "pl_<x>.a" (map "pl_<x>_0{n}"); clips in the banks of the 16 voices new pilots get
## (tools/voice/wing_pool.mjs --set builder). An older voice has none: another pilot says it, and with none to, nobody does.
## The host picks who and tells every guest, as a wingman's own barks go ("rad", hive_lines.gd).

const PRE := "pl_"
const SLOTS := 7  # (PilotRadio._lookup's {n})

static var _ids := {}  # line id -> its English


## Every line there is: id -> the English.
static func lines() -> Dictionary:
	if _ids.is_empty():
		var all: Dictionary = PilotGen.pool().get("lines", {})
		for lid in all:
			if String(lid).begins_with(PRE) and String(lid).ends_with(".a"):
				_ids[String(lid).trim_suffix(".a")] = String(all[lid].get("en", ""))
	return _ids


## The radio's event ids for them (Radio._load_lines). A mission maker's own order: they wait their turn, never too old to say.
static func register(radio) -> void:
	for k in lines():
		for n in range(1, SLOTS + 1):
			radio.EVENTS["%s_0%d" % [k, n]] = ["0%d" % n, ""]
			radio.commands["%s_0%d" % [k, n]] = true


static func can(w, id: String) -> bool:
	var radio = Game.radio
	if radio == null or not is_instance_valid(w) or not w is Wingman:
		return false
	var wm := w as Wingman
	if not wm.alive or wm.hostile or wm.downed or wm.panic != "" or OtherWing.owns(wm.slot) or wm.slot < 1 or wm.slot > SLOTS:
		return false
	var sp := "0%d" % wm.slot
	return PilotGen.covers(sp) and radio.speaker_ok(sp) and PilotVoice.has(String(PilotGen.member_for_slot(wm.slot).get("voice", "")), "line_%s.a" % id)


## One of them says it, on every machine. A guest waits for the host's word.
static func say(id: String) -> bool:
	if not lines().has(id) or (Net.online() and not Net.is_host()):
		return false
	var who := Game.wing.filter(func(w): return can(w, id))
	if who.is_empty():
		LogBatch.out("PILOTSAY %s: nobody in the flight to say it" % id)
		return false
	var rid := "%s_0%d" % [id, (who.pick_random() as Wingman).slot]
	Game.radio.event(rid, true)
	if Net.online():
		Net.send_sortie_ev("rad", {"id": rid, "u": false})
	LogBatch.out("PILOTSAY %s" % rid)
	return true
