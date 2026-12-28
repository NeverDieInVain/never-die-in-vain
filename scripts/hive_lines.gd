class_name HiveLines
extends RefCounted
## The wing's own words inside a hive (the Developer 2026-12-23: "a few lines for each of the pilot voices ... commenting on the
## vibe of the hive, the stress, paranoia"). Four slots, one line in each for each of the 16 voices tsf_m1-8 / tsf_f1-8:
##   hive_vibe      quiet tunnels: how wrong the place feels
##   hive_paranoia  quiet: something's in the walls
##   hive_stress    deep under, holding it together
##   hive_surge     the rock trembles, BETA about to come out of the walls (a contact call)
## Words: data/pilot_pool.json lines "<slot>.<voice>" (a line's "voice": nobody else's), map "<slot>_0{n}"; clips in the voices'
## banks (tools/voice/wing_pool.mjs --set hive; docs/voices.md). An older voice has none: say() is false.
##
##   HiveLines.say(wingman, "hive_vibe")   true if it went on the air (or, a surge call, next in line for it)
##
## On the host it goes the way a wingman's own barks do (Radio.event, then the "rad" sortie event: every guest hears it).

const SLOTS := ["hive_vibe", "hive_paranoia", "hive_stress", "hive_surge",
	"bm_rim", "bm_gate", "bm_basin", "bm_nursery", "bm_core", "bm_win"]  # (BLACK MARROW's: tools/sortie/black_marrow_script.py)
const SURGE_AGAIN := 120.0  # s before the same pilot may repeat their surge call (the quiet ones: once a sortie)

static var _radio_id := 0  # the sortie's Radio that _said is about
static var _said := {}  # radio line id -> Radio.t when it was said


## The radio's event ids for these lines (Radio._load_lines). Only a generated pilot says one, in their own words
## (PilotRadio.line_for), so there's no text here.
static func register(events: Dictionary) -> void:
	for s in SLOTS:
		for n in range(1, 5):
			events["%s_0%d" % [s, n]] = ["0%d" % n, ""]


## Could this pilot say it now (their voice has the line, it's not been said, they're flying, the air is free)?
static func can(w, slot: String) -> bool:
	var radio: Radio = Game.radio
	if radio == null or not slot in SLOTS or not is_instance_valid(w) or not w is Wingman or (Net.online() and not Net.is_host()):
		return false
	var wm := w as Wingman
	if not wm.alive or wm.hostile or wm.downed or wm.panic != "" or wm.phase != "mech" or OtherWing.owns(wm.slot):
		return false
	var sp := "0%d" % wm.slot
	var id := slot + "_" + sp
	if not radio.EVENTS.has(id) or not PilotGen.covers(sp):
		return false
	var voice := String(PilotGen.member_for_slot(wm.slot).get("voice", ""))
	if not PilotVoice.has(voice, "line_%s.%s" % [slot, voice]):
		return false
	if radio.closed or radio.crisis or radio.mourning or radio.story_blocks(id) or not radio.speaker_ok(sp):
		return false
	if radio.get_instance_id() == _radio_id and _said.has(id) and (slot != "hive_surge" or radio.t - float(_said[id]) < SURGE_AGAIN):
		return false
	if slot == "hive_surge":
		return radio.queue.is_empty() and not radio.busy()  # (it may wait behind the one line that's on)
	return radio.current.is_empty() and radio.queue.is_empty()


static func say(w, slot: String) -> bool:
	if not can(w, slot):
		return false
	var radio: Radio = Game.radio
	if radio.get_instance_id() != _radio_id:
		_radio_id = radio.get_instance_id()
		_said.clear()
	var id := "%s_0%d" % [slot, (w as Wingman).slot]
	_said[id] = radio.t
	radio.event(id, true)
	if Net.online():
		Net.send_sortie_ev("rad", {"id": id, "u": false})  # (as main_core.gd make_wingman's radio_call)
	return true
