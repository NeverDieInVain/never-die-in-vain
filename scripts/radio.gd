class_name Radio
extends Node
## Radio chatter: a scripted first minute (the plan, nerves), then lines triggered by what
## happens. Lines queue so they never talk over each other, except urgent ones, which cut in.
## If res://audio/radio/<id>.mp3 exists it plays as the voice.
## Formal lines are CALLS (docs/radio_callsigns.md): a line with a "to" field is assembled from
## modular clips, [addressee][squelch][self-ID][squelch][body], into ONE stream (one queue item)
## with the subtitle built from the callsign templates. The wing name is data
## (radio_lines.json callsigns.player_wing, or a mission's "player_wing").

signal line_started(speaker: String)
signal line_ended
signal over_started(speaker: String, text: String)  # a line heard over the top (not on the pane)

const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")  # (a custom mission's own speakers, and its own CP)
const SPEAKERS := {
	"CP": {"name": "CP", "col": Color(0.9, 0.75, 0.3)},
	"01": {"name": "KAGARI", "col": Color(1.0, 0.55, 0.5)},
	"02": {"name": "TSUKIKAGE", "col": Color(0.75, 0.75, 1.0)},
	"03": {"name": "HAYABUSA", "col": Color(0.55, 1.0, 0.6)},
	"ME": {"name": "YOU", "col": Color(0.45, 0.85, 1.0)},  # the player's own pilot (slot 04)
	# The wing's captain, on the radio from the simulator control room (training).
	"KU": {"name": "CAPT. KURENAI", "col": Color(1.0, 0.5, 0.62), "portrait": "kurenai", "solo": true},
}

## Speakers beyond the main wing (a story mission's cast: S1, S2...), from the speakers table in
## data/radio_lines.json (name, portrait, col).
static var CAST := {}


## A speaker's name, colour and portrait (the main wing's, or a story cast member's).
static func speaker_info(id: String) -> Dictionary:
	var gen := PilotGen.speaker_info(id)  # a generated wingmate flying this slot (scripts/pilot_gen.gd)
	if not gen.is_empty():
		return gen
	if OwnRadio.is_cp(id):
		return OwnRadio.cp_info
	if SPEAKERS.has(id):
		return SPEAKERS[id]
	return CAST.get(id, SPEAKERS["CP"])


## First words of a radio body that are names or ranks: they keep their capital after a callsign ("Hotaru-1, Tachibana.").
const KEEP_CAP := ["tachibana", "morishita", "ogata", "kirishima", "kurosawa", "iwasaki", "fujimura", "asakura", "kurenai", "kurenai's", "kuze",
	"colonel", "lieutenant", "shiden", "shiden's", "heavy", "laser-class", "grappler-class"]

## Lines, timings and subtitles live in data/radio_lines.json (shared with the voice tools).
var SCRIPT: Array = []  # [t, id, speaker, text], sorted by time
var EVENTS := {}  # id -> [speaker, text]
var VARIANTS := {}  # base id -> its other takes' ids (data/radio_lines_variants.json: "variant_of")
var VARIANT_FOLLOW := {}  # base id -> the base id whose pick it answers ("follow": Tsukikage's reply to Hayabusa's joke)
var _variant_pick := {}  # base id -> the take last picked for it (the base id itself, or a variant's)
## A story mission's radio (see Story): only these speakers talk (empty = anyone), generic calls
## the game makes (latched, descend_now, signal_lost_04...) are swapped for the cast's own
## (alias: id -> [candidate ids], the first whose speaker can talk; [] = silenced), and the
## flight leader (who "leader" calls go to) can change mid-mission.
var allowed := {}
var alias := {}
var leader_slot := 1
## The two slots a "pair" call addresses ("Taka-4, Taka-2, take those Laser-class, we'll hold here!":
## LASERJAGD's hunt team, scripts/resupply.gd), set before the call is queued; [] = none.
var pair: Array = []
## How long a finished line stays up before the next (a story's rapid back-and-forth: shorter).
var tail_scale := 1.0


## Extra radio scripts, same "lines" format as radio_lines.json (speakers and callsigns stay there):
## Tutorial 2's (data/radio_lines_tutorial.json). The voice tools read them too.
const EXTRA_LINES := ["res://data/radio_lines_intro2.json", "res://data/radio_lines_tutorial.json", "res://data/radio_lines_story02.json", "res://data/radio_lines_breach.json", "res://data/radio_lines_prologue.json", "res://data/radio_lines_weapons.json", "res://data/radio_lines_sortie.json", "res://data/radio_lines_flights.json", "res://data/radio_lines_refugee.json", "res://data/radio_lines_seawall.json", "res://data/radio_lines_resupply.json", "res://data/radio_lines_captain.json", "res://data/radio_lines_snd.json", "res://data/radio_lines_cull.json", "res://data/radio_lines_strike.json", "res://data/radio_lines_line.json", "res://data/radio_lines_intercept.json", "res://data/radio_lines_conduct.json", "res://data/radio_lines_otherwing.json", "res://data/radio_lines_variants.json", "res://data/radio_lines_intro.json", "res://data/radio_lines_landing.json", "res://data/radio_lines_horde.json", "res://data/radio_lines_sim.json", "res://data/radio_lines_incursion.json", "res://data/radio_lines_orbital.json", "res://data/radio_lines_operations.json", "res://data/radio_lines_marrow.json"]
## CP's lines that name Taka Flight, as calls to any other flight (docs/radio_callsigns.md): laid over the line of the same id.
const FLIGHT_CALLS := "res://data/radio_flight_calls.json"


## Speakers whose radio goes through a mic coloration (their "mic" in the speakers table): id -> bus.
var MIC := {}


## A lighter cousin of the lounge PA's horn (tools/gpt-room/audiofx.mjs horn(), baked into the PA
## takes): a compressor first, so takes recorded loud and soft, breathy and clipped come out at one
## level; the low end and the air cut (a small speaker's band); a honky bump near 1 kHz; a touch of
## overdrive. Over the vox chain already in the takes, it makes one recognisable "her radio" and
## hides the take-to-take drift in her generated voice. amount 0..1. Sends to the Radio bus.
## A handful of effects on one bus: no measurable cost.
static func mic_bus(amount: float) -> String:
	var name := "RadioMic%d" % int(roundf(amount * 100.0))
	if AudioServer.get_bus_index(name) >= 0:
		return name
	if AudioServer.get_bus_index("Radio") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, Game.radio_bus())  # (VOICE ACTING or RADIO VOICES off mutes it)
		AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, 0.0 if ExplosionAudio.OLD_MIX else RADIO_TRIM)
	AudioServer.add_bus()
	var bi := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bi, name)
	AudioServer.set_bus_send(bi, "Radio")
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 380.0 + 220.0 * amount
	hp.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(bi, hp)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 3600.0 - 900.0 * amount
	lp.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(bi, lp)
	var eq := AudioEffectEQ6.new()  # bands: 32, 100, 320, 1000, 3200, 10000 Hz
	eq.set_band_gain_db(2, -3.0 * amount)
	eq.set_band_gain_db(3, 4.0 * amount)  # the horn's honk (Gemini: not too nasal)
	eq.set_band_gain_db(4, 1.5 * amount)
	AudioServer.add_bus_effect(bi, eq)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -14.0
	comp.ratio = 1.5 + 2.5 * amount
	comp.attack_us = 1500.0
	comp.release_ms = 180.0
	comp.gain = 14.0  # (make-up: Godot's compressor pulls a hot vox take down ~14 dB here; measured with tools/radio_mic_preview.gd)
	AudioServer.add_bus_effect(bi, comp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.12 + 0.25 * amount
	dist.pre_gain = 0.0
	dist.post_gain = 0.0
	dist.keep_hf_hz = 4000.0
	AudioServer.add_bus_effect(bi, dist)
	return name


func _load_lines() -> void:
	OwnRadio.clear()
	var data: Dictionary = Mods.read_json("res://data/radio_lines.json")
	for sid in data.get("speakers", {}):
		var sp: Dictionary = data["speakers"][sid]
		if not SPEAKERS.has(sid) and sp.has("portrait"):
			CAST[sid] = {"name": String(sp.get("name", sid)), "col": Color.html(String(sp.get("col", "#b8e04a"))), "portrait": String(sp["portrait"])}
		if sp.has("mic"):
			MIC[sid] = mic_bus(float(sp["mic"]))
	_flight_name_lines.clear()
	CS = data.get("callsigns", {})
	_wing_id = String(CS.get("player_wing", "ZERO"))
	var mpath := "res://data/missions/%s.json" % Game.mission_id
	if FileAccess.file_exists(mpath):
		var m = Mods.read_json(mpath)
		if m is Dictionary and m.has("player_wing"):
			_wing_id = String(m["player_wing"])
		if m is Dictionary:
			_wing_id = flight_for(m, Game.mission_id, CS)  # a sortie: the board's FLIGHT CALLSIGN
			sortie_flight = flight_pickable(Game.mission_id)
			if _rlog:
				LogBatch.out("RADIOLOG flight %s (%s)" % [_wing_id, "the board's FLIGHT CALLSIGN" if sortie_flight else "the mission's own"])
		if m is Dictionary and m.has("radio_alias"):
			# A mission's own stand-ins for generic lines that bake a wing name in (LASERJAGD:
			# CP's "Zero-Four is down" -> "Taka-4 is down"; "{flight}" = this flight's own take,
			# data/radio_lines_flights.json). A story's aliases replace these.
			alias = {}
			for k in m["radio_alias"]:
				alias[k] = (m["radio_alias"][k] as Array).map(func(c): return String(c).replace("{flight}", _wing_id.to_lower()))
	var lines: Dictionary = data["lines"]
	for f in EXTRA_LINES:  # more scripts in the same format (their own files, for merging)
		if FileAccess.file_exists(f):
			lines.merge(Mods.read_json(f).get("lines", {}))
	for id in _op_lines_used():  # ("Head to waypoint Bravo-3.": only the ones this operation says)
		var gl := grid_line(String(id))
		if not gl.is_empty():
			lines[id] = gl
	if _wing_id != "TAKA" and FileAccess.file_exists(FLIGHT_CALLS):
		# CP's lines recorded with "Taka" in them, as calls to the flight that's flying (Taka keeps the takes as recorded)
		var fc: Dictionary = Mods.read_json(FLIGHT_CALLS).get("lines", {})
		for id in fc:
			if lines.has(id):
				lines[id] = (lines[id] as Dictionary).merged(fc[id], true)
	for id in lines:
		var l: Dictionary = lines[id]
		if sortie_flight and _wing_id != "TAKA" and flight_name_line(l):
			_flight_name_lines[id] = true
		if l.has("to"):
			CALLS[id] = l
		var text := "%s\n%s" % [l["ja"], l["en"]]
		EVENTS[id] = [l["speaker"], text]
		if l.has("variant_of"):
			# Zero wing's other takes of a line (data/radio_lines_variants.json): say() picks one. A list: a take of
			# each (the Nakamura Line's call and its generated zones' "this is the line" alias)
			for vo in (l["variant_of"] if l["variant_of"] is Array else [l["variant_of"]]):
				if not VARIANTS.has(String(vo)):
					VARIANTS[String(vo)] = []
				VARIANTS[String(vo)].append(id)
				if l.has("follow"):
					VARIANT_FOLLOW[String(vo)] = String(l["follow"])
		if l.has("loud") or l.has("clear"):
			# A line that must cut through: "loud" dB up, "clear" silences every other voice
			# and gets the big subtitle (a new leader's order over the panic).
			LOUD[id] = [float(l.get("loud", 0.0)), bool(l.get("clear", false))]
		if l.has("cut"):
			# Where in the take (s, as heard) the next line takes over: a pilot's own Soldier-class
			# plea, cut by their scream (BreachScene.soldier_lines); "seat_cut" for its clean take.
			CUT[id] = [float(l["cut"]), float(l.get("seat_cut", l["cut"]))]
		if l.has("t"):
			SCRIPT.append([float(l["t"]), id, l["speaker"], text])
	HiveLines.register(EVENTS)
	preload("res://scripts/pilot_says.gd").register(self)
	SCRIPT.sort_custom(func(x, y): return x[0] < y[0])


var t := 0.0
var queue: Array = []  # [id, speaker, text]
var current: Array = []
var shown := 0.0  # characters revealed
var hold := 0.0
var history: Array = []
var _next_script := 0
var _said := {}
var _player: AudioStreamPlayer
## Every take has the radio treatment baked in: a click and a breath of hiss before the voice
## and a hard burst of static after it. Heard on every line that grates, so playback skips the
## lead-in and fades out just before the end burst (deaths still get their own cut-off burst).
const LEAD_IN := 0.2
const RADIO_TRIM := -7.0  # dB on the Radio bus (the main line player, and the over-the-top channels)
const TAIL_SKIP := 0.05
const TAIL_FADE := 0.04
var _len := 0.0
var _play_end := -1.0  # radio time the pane line's clip is done by (_audio_done)
const UNVOICED_HOLD := 1.0  # a pane line with no clip: s on the pane after its text is out, plus per character
const UNVOICED_PER_CHAR := 0.045  # (typed at 60 a second, then this: about 16 characters a second in all, a spoken line's pace)
var _stall_test := "--radio-stall" in OS.get_cmdline_user_args()  # (tests: as if the audio thread never says a clip's done)
var _clean := false  # the playing stream is an assembled call (no baked lead-in or end burst)
var _log := OS.get_cmdline_user_args().has("--radiolog")
var LOUD := {}  # id -> [dB up, clears the air]
var CUT := {}  # id -> [s into the radio take, s into the seat take] where the next line takes over
var started_at := 0.0  # when the pane's line went out (t)
var started := {}  # id -> when it last actually went out (t): on the pane or over the top
var last_over: Array = []  # the line last heard over the top (its id and stream: MISSION WATCH replays it in the lounge)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radio-silence="):  # (tests: wing / others / wing,others; this run only, nothing saved)
			Game.radio_wing_on = not "wing" in a
			Game.radio_others_on = not "others" in a
	BarkContext.reset()  # (THE BARK CONTEXT: scripts/bark_context.gd, data/bark_context.json)
	_load_lines()
	_player = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Radio") == -1:
		# Its own bus, trimmed: the lines (mastered hot, about -10 LUFS) peaked over 0 dB and held
		# the master limiter down almost all the time, burying the music and the wing under them.
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, Game.radio_bus())  # (VOICE ACTING or RADIO VOICES off mutes it)
		AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, 0.0 if ExplosionAudio.OLD_MIX else RADIO_TRIM)
	_player.bus = "Radio"
	add_child(_player)
	_make_over()
	var us := Time.get_ticks_usec()
	_preload_calls()
	_preload_us = Time.get_ticks_usec() - us
	_preload_takes()
	if "--mute-radio" in OS.get_cmdline_user_args():  # (trailer captures: the radio's own squelch clicks stay out of the
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Radio"), true)  # footage; the edit lays the lines it wants)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--calltest"):
			_calltest(a.get_slice("=", 1) if a.contains("=") else "")


const SELF_WAIT := 3.5  # an urgent line lets the same speaker's line on the air finish if this little is left (s)
const FINISH_WAIT := 0.6  # ...or anyone else's (short: a laser warning can't wait long)
var _finish_fast := false  # an urgent line waits on the pane line's last words: end it the moment its audio is done
const MAX_AGE := 6.0  # event calls older than this are stale: what they describe is over
# A flight mate going down (a story's "react_burst": downed pilot -> {scream: [ids], follow: [ids]}): the others'
# reaction is a BURST of 2-3 different pilots screaming the name a beat apart (they may overlap), then 1-2 more, a few
# seconds on, with a shock / grief / anger line (never the name again). A second downing right after one gets a smaller
# burst. They only go out into a gap: never over a story line, CP or an order (they wait), and one still waiting
# BURST_AGE s after the downing is dropped, not played late. Ids "rdx_*" are tier 1 (a bark's priority).
const BURST_PREFIX := "rdx_"
const BURST_AGE := 5.0
const BURST_RECENT := 6.0
var react_burst := {}  # a mate down who may get up (id react_down_<cs>)
var react_dead := {}  # a mate killed in front of the flight (id react_dead_<cs>)
var _burst: Array = []  # {at, id, born}
var _burst_last := -100.0
var _burst_last_who: Array = []
var _burst_go_t := -100.0  # when a burst last began to go out
var _burst_go_born := -1.0
var _burst_end := -100.0  # when the last scream of the last burst is due
const DOWN_BURST_GAP := 20.0  # s: the flight shouts for a mate knocked down at most this often (anyone)
const DOWN_BURST_SAME := 45.0  # s: ...and for the same mate at most this often
var _down_burst_t := -100.0
var _down_burst_who := {}
const STORY_AGE := 15.0  # the scripted chatter waits a while, then gives way to the fight
var long_age := {}  # ids that wait STORY_AGE like the scripted chatter (an operation's own calls: Operation._sequence)


## Can this speaker talk? Dead pilots can't, and neither can a slot a human is flying (their AI
## voice would talk over a real person).
func speaker_ok(speaker: String) -> bool:
	if Training.is_sim(Game.mission_id):
		return speaker == "KU" or speaker == "ME"  # a simulator: no wing, no CP, just the captain
	if not allowed.is_empty() and not allowed.has(speaker):
		return false
	# RADIO SILENCE (the Developer 2026-12-15: "option for radio silence for wingmates and/or CP/other actors"; AUDIO): a
	# speaker in your own flight (a wing slot 1-4, or one of its machines' callsigns) / anyone else. Never your own pilot;
	# sorties only: a story's lines carry it.
	if speaker != "ME" and not (Game.radio_wing_on and Game.radio_others_on) and _silence_applies():
		var mate := speaker.is_valid_int() and int(speaker) >= 1 and int(speaker) <= Net.MAX_PILOTS
		for w in Game.wing:
			if w.callsign == speaker and not OtherWing.owns(int(w.slot)):
				mate = true
		if not (Game.radio_wing_on if mate else Game.radio_others_on):
			return false
	if gone.has(speaker):
		return false  # (a story speaker who's dead: nothing they queued goes out after it)
	if speaker == "CP" or speaker == "CF" or speaker == "ME" or speaker == "KU":  # (CF: BEACHHEAD's other CP officer)
		return true
	# (only a wing slot's number is a slot: int("CV4") is 4, so a civilian on the net went quiet whenever
	# the player flew slot 04: "dropped st_sd_cv4_hit (CV4 can't talk)")
	var slot := int(speaker) if speaker.is_valid_int() else -1
	if slot == Net.my_slot:
		return false
	if slot >= 1 and Game.ai_wing != null and not (slot in Game.ai_wing) and not Net.is_human(slot) and PilotGen.AI_SLOTS.has(slot):
		return false  # (a wing slot nobody flies: a flight flown alone, or a slot left empty; its lines aren't said. main.gd spawns no machine for it)
	if Net.online() and Net.is_human(slot):
		return false
	for w in Game.wing:
		if w.callsign == speaker:
			return w.alive
	return true


var _sil := -1  # (RADIO SILENCE applies in this mission: 1 / 0, worked out once)
func _silence_applies() -> bool:
	if _sil < 0:
		_sil = 0 if MissionBoard.mission_category(MissionBoard.load_mission(Game.mission_id)) == "story" else 1
	return _sil == 1


var gone := {}  # speakers the story has killed off the air (Story "cut" with "gone": the depot's quartermaster)


## A queued line from a wing pilot who has set her self-destruct (or is in the pod): only her end
## goes out now (the sd call, the abort, the eject, the crisis set), never her routine: "I'm taking every
## last one of you with me!" then "Joker fuel. Easy on the hover." (the Developer 2026-10-23 #8).
## A story's command (Radio.command) still goes.
func _last_act_drop(q: Array) -> bool:
	var sp := String(q[1])
	if not sp.is_valid_int():
		return false
	var id := String(q[0])
	for w in Game.wing:
		if w.callsign == sp and w is Wingman:
			if not (w as Wingman).last_act():
				return false
			if commands.has(id):
				return false
			return id.begins_with("st_") or not is_crisis(id)
	return false


## Drop everything queued (e.g. when you die, before the reactions to it).
func purge() -> void:
	queue.clear()
	_over_late.clear()


var closed := false  # the debrief is up: the mission's radio is over (main.gd _show_results)


## The debrief: nothing more goes on the air (the Developer, 2026-10-10: "when the stats screen comes
## up, the game is still running in the background, I hear barks"). What's on now stops, the queue
## goes, and every later say() is dropped.
func close() -> void:
	closed = true
	queue.clear()
	_over_late.clear()
	cut()
	if _log or _rlog:
		LogBatch.out("RADIO %.1f closed: the debrief" % t)


## The line being spoken stops dead, mid-word (a scream cut off as the machine goes up).
func cut(only_speaker := "") -> void:
	_over_late = _over_late.filter(func(l): return only_speaker != "" and l[1] != only_speaker)
	for o in _over:
		if not (o["line"] as Array).is_empty() and (only_speaker == "" or o["line"][1] == only_speaker):
			_over_stop(o)
	if current.is_empty() or (only_speaker != "" and current[1] != only_speaker):
		return
	if LOUD.has(current[0]) and LOUD[current[0]][1]:
		_clear_t = -1.0  # (a screamed line cut dead: the air's free at once, not when its clip would have ended)
	_end()


## Seconds of recorded audio for a line (the player's own in their voice); 0 if none.
func line_length(id: String) -> float:
	if CALLS.has(id):
		var c: Array = _call(id)
		if c[0] != null:
			return PilotVoice.secs(c[0])
	if EVENTS.has(id) and EVENTS[id][0] == "ME":
		id += "_" + Pilots.flying_voice()
	for ext in ["wav", "ogg", "mp3"]:
		var path := "res://audio/radio/%s.%s" % [id, ext]
		if ResourceLoader.exists(path):
			return (load(path) as AudioStream).get_length()
	return 0.0


## Is `id` on the air right now (or queued to be)?
func playing(id: String) -> bool:
	if not current.is_empty() and current[0] == id:
		return true
	for q in queue:
		if q[0] == id:
			return true
	return false


## Your pilot is dead: the mission chatter stops. Only a wingmate's grief and CP's last call
## for you get through after this.
var mourning := false
var aa_pass := false  # a sortie's after-action (scripts/after_action.gd): its lines get through the mourning


## Through the mourning: the grief, CP's last call, a mate's scream for a mate; the after-action's.
func _mourn_ok(id: String) -> bool:
	# ("_grief": a story's own grief lines its alias swaps the stock grief_<cs> for, e.g. Story Mission 2's
	# st_ml_ku_grief_a, a call to the player with their callsign on the front)
	return aa_pass or id.begins_with("grief_") or "_grief" in id or id.begins_with("signal_lost") or id.begins_with("pg_n_react_dead")


func mourn() -> void:
	mourning = true
	queue.clear()
	_over_late.clear()
	for o in _over:
		_over_stop(o)
	if not current.is_empty():
		_end()


## Your machine is in real trouble (downed, self-destructing, ejected, swamped): the routine
## chatter stops and only the crisis set gets through.
var crisis := false
const CRISIS := ["me_down", "me_breach", "me_getoff", "me_breached", "me_sd", "me_eject", "me_lasered", "me_eaten",
	"me_onfoot", "me_jumplost", "me_limb", "down_four", "cp_down_four", "sd_four", "eject_four", "jumplost_four",
	"panic_", "react_", "lasered_", "impaled_", "me_impaled", "sd_0", "eject_0", "bail_0", "bail_KU", "jam_0", "jam_KU", "pullout_0", "eaten_", "downed_", "breached_", "grief_", "signal_lost",
	"down_0", "down_S", "down_KU", "sd_KU", "sd_abort_", "eject_KU", "st_", "killed_", "grappled_", "crash_", "bombers_inbound", "bombs_away", "bombing_done", "one_down", "latched", "descend_now", "warning"]


static func is_crisis(id: String) -> bool:
	for pre in CRISIS:
		if id.begins_with(pre):
			return true
	return false


func set_crisis(on: bool) -> void:
	if on == crisis:
		return
	crisis = on
	if on:
		queue = queue.filter(func(q): return is_crisis(q[0]) or critical.has(String(q[0])))  # (a story's critical lines too: FIREFLIES' stray, Kurosawa's "you LEFT her" was lost when the Tank-class put him down a moment later)
		for o in _over:
			if not (o["line"] as Array).is_empty() and not is_crisis(o["line"][0]):
				_over_stop(o)
		if not current.is_empty() and not is_crisis(current[0]):
			_end()


## A story's scripted sequence (its last stand): only the story's own lines (st_*) go out on the
## radio, and the few stock ones it keeps (story_keep): no generic barks, kill chatter, reload
## calls or stock wingmate reactions. (The TSF's system voice isn't radio: unaffected.)
var story_only := false
var story_keep := {}


## Priority tiers: 0 ambient (kill counts, a pilot calling their own kills, routine contact chatter),
## 1 combat barks and calls, 2 the story's lines (st_*: orders, CP, HQ, the plot), 3 critical (a
## death: the screams, the grief, a "clear" line; a story's "critical" ids). An ambient line is
## dropped while anything of tier 2+ is on the air or queued, never goes over the top of one, and
## goes stale in AMBIENT_AGE s; a tier 2+ line queued behind an ambient one cuts it off.
const AMBIENT_PREFIXES := ["st_s3_n", "me_kill_", "pg_kill_", "pg_bt_", "me_bt_", "st_s3_kill", "st_s3_point", "st_s3_morepoints",  # (pg_bt_: generated pilots' banter, PilotRadio: yields to anything)
	"latched", "me_latched", "me_getoff",
	"me_fury_", "pg_fury_", "fury_"]  # (FURY's battle cries, PilotRadio._fury / main.gd _fury_me: into a quiet radio only)  # (a wingman's "they're on you!" to the player: the HUD's BETA ON HULL says it; never over anything)
const AMBIENT_AGE := 2.0
var critical := {}  # extra tier-3 ids (a story's: Story.setup from its "radio_critical")
var _rlog := "--radiolog" in OS.get_cmdline_user_args()


var low := {}  # ids held at tier 0 whatever they are (a story's "radio_low": its rookies' own panic calls, never over the plot)
var chatter := {}  # ambient chatter ids (THE CAPTAIN'S WING's quiet stretches: SortieChatter): tier 0, and any real call cuts one off


func tier(id: String) -> int:
	if low.has(id):
		return 0
	if critical.has(id) or id.begins_with("grief_") or id.begins_with("crash_") or (LOUD.has(id) and LOUD[id][1]):
		return 3
	if id == "me_wingdown" or id.begins_with("pg_n_react_dead"):
		return 3  # (a wingmate's death: your answer to it, a generated mate screaming their name)
	for pfx in AMBIENT_PREFIXES:
		if id.begins_with(pfx):
			return 0
	if id.begins_with("st_"):
		return 2  # (st_ is in CRISIS too: it gets through a crisis, but it's the plot, not a scream)
	if is_crisis(id):
		return 3
	return 1


func _top_tier() -> int:
	var tt := -1
	if not current.is_empty():
		tt = tier(String(current[0]))
	for q in queue:
		tt = maxi(tt, tier(String(q[0])))
	return tt


func story_blocks(id: String) -> bool:
	if not me_only.is_empty() and me_only.has("_on") and _speaker_of(id) == "ME" and not me_only.has(id):
		return true  # (the end: only the end's own lines from him)
	return story_only and not id.begins_with("st_") and not id.begins_with(BURST_PREFIX) and not story_keep.has(id)


## Lines a wingmate's routine clinger / rescue calls (RESCUE_BARKS: "I'm down!", "they're on me", "thanks")
## wait behind while they're on the air or queued, instead of cutting in ahead (Story._jump_wreck: the
## Developer 2026-10-17, Kurosawa's "your jump units—!" came late behind the barks about being saved).
var yield_to := {}
const RESCUE_BARKS := ["downed_", "onme_", "thanks_", "hit_", "latched"]


static func _rescue_bark(id: String) -> bool:
	for pre in RESCUE_BARKS:
		if id.begins_with(pre):
			return true
	return false


func _yield_due() -> bool:
	if not current.is_empty() and yield_to.has(String(current[0])):
		return true
	for q in queue:
		if yield_to.has(String(q[0])):
			return true
	return false


## A story's end (Story._start_end): from now on the player's only lines are these ("_on" set).
var me_only := {}


func _speaker_of(id: String) -> String:
	return String(EVENTS[id][0]) if EVENTS.has(id) else ""


## stream_in: an assembled pilot line or a reviewed Mission Builder CP recording.
func say(id: String, speaker: String, text: String, urgent := false, story := false, stream_in: AudioStream = null) -> void:
	if closed:
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped %s (the debrief: the radio's closed)" % [t, id])
		return
	if not speaker_ok(speaker) or story_blocks(id):
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped %s (%s can't talk%s)" % [t, id, speaker, ", story" if story_blocks(id) else ""])
		return
	if mourning and not _mourn_ok(id):
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped %s (mourning)" % [t, id])
		return
	if not BarkContext.gate(id, speaker):
		# THE BARK CONTEXT (the Developer 2026-10-26: "no WE'RE IN THEM when they're nowhere near any BETA"): a
		# situational line whose precondition fails isn't said (data/bark_context.json); its fitting alternative if any.
		var alt: String = BarkContext.alt_for(id, speaker)
		if alt != "" and EVENTS.has(alt):
			say(alt, String(EVENTS[alt][0]), String(EVENTS[alt][1]), urgent, story)
		return
	if crisis and not is_crisis(id):
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped %s (crisis)" % [t, id])
		return
	var own_cp := stream_in == null and OwnRadio.is_cp(speaker)  # (a mission with a CP of its own: the maker's recording of this call, or its words alone)
	if own_cp:
		stream_in = OwnRadio.cp_take(self, id)
		if stream_in != null and CALLS.has(id):
			text = _call(id)[1]
	var stream: AudioStream = stream_in
	if stream_in == null and PilotRadio.silenced(id):
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped %s (silenced: names a slot a generated pilot flies)" % [t, id])
		return  # someone else's line that names the old wingmates ("Kagari... signal lost")
	var vid := ""
	if stream_in == null and VARIANTS.has(id) and not PilotGen.covers(speaker):
		# (the Developer 2026-10-20, "a lot of repeats": one of the line's takes, the one heard longest ago;
		# the id stays the line's own, so every rule keyed on it holds)
		vid = _variant(id)
		if vid != id and EVENTS.has(vid) and _take_path(vid) != "":
			text = String(EVENTS[vid][1])
			if _rlog:
				LogBatch.out("RADIOLOG %.2f %s: take %s" % [t, id, vid])
		else:
			vid = ""
	if stream == null and PilotGen.covers(speaker):  # a generated wingmate says it their way, in their voice
		var g = PilotRadio.line_for(id, speaker)
		if g is Array and g.is_empty():
			if _rlog:
				LogBatch.out("RADIOLOG %.2f dropped %s (generated pilot %s has no stand-in)" % [t, id, speaker])
			return  # nothing of theirs stands in for this line
		if g is Array:
			stream = g[0]
			text = g[1]
			if _log:
				LogBatch.out("RADIO %.1f %s: %s -> %s (generated, %s)" % [t, speaker, id, g[2], PilotGen.member_for_slot(int(speaker))["voice"]])
	if stream == null and CALLS.has(id) and vid == "":  # a call: stream and subtitle assembled for who's who right now (another take: its own words, no callsign)
		var c: Array = _call(id)
		stream = c[0]
		text = c[1]
		if _rlog:
			LogBatch.out("RADIOLOG %.2f call  %s (flight %s): %s" % [t, id, _wing_id, _call_report(id)])
	if ceil_call(id):  # (THE CEILING CALL BUDGET: counted once it's really going out)
		ceil_calls += 1
		_ceil_call_at = t
		if _rlog:
			LogBatch.out("RADIOLOG %.2f CEILCALL %d/%d %s (%s)" % [t, ceil_calls, CEIL_CALLS_MAX, id, speaker])
	PilotRadio.heard(text)  # (the generated pilots never echo it: "Thanks... I owe you one!" after the player's)
	var line := [id, speaker, _subtitle(vid if vid != "" else id, text), t, story, stream, urgent]
	if vid != "":
		line.append(vid)  # (line[7]: the take to play, _stream_of)
	var tr := tier(id)
	if (id.begins_with("downed_") or id.begins_with("onme_")) and _story_waiting():
		# A mate's "I'm down / get them off me" never jumps an authored story line that's waiting its turn (the
		# FIREFLIES depot: Tachibana's st_s1_broken held 16 s behind the down calls and their bursts, then dropped
		# as stale): it goes after it, or goes stale itself.
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s waits behind the story line queued" % [t, id])
		line[6] = false
		queue.append(line)
		return
	if not yield_to.is_empty() and _rescue_bark(id) and _yield_due():
		# (a wingmate's own clinger / rescue call waits its turn behind the lines it yields to: never cuts in)
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s yields (waits behind %s)" % [t, id, ", ".join(yield_to.keys())])
		line[6] = false
		queue.append(line)
		return
	if tr >= 1 and not current.is_empty() and chatter.has(String(current[0])) and not chatter.has(id):
		# (ambient chatter gives the air to any real call at once: a combat call, a story line)
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s cuts off chatter %s" % [t, id, current[0]])
		_push_under()
		_end()
	if tr == 0 and _top_tier() >= 2:
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped ambient %s (a story line is on or waiting)" % [t, id])
		return
	if tr == 3 and not urgent and not current.is_empty() and tier(String(current[0])) < 3 and not (command(current) and not emergency(id)):
		urgent = true  # (a death's reaction is never held behind a report: the safety net, the story spaces them)
		line[6] = true
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s (critical) pre-empts %s" % [t, id, current[0]])
	if tr >= 2 and not urgent and not current.is_empty() and tier(String(current[0])) == 0:
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s cuts off ambient %s" % [t, id, current[0]])
		_push_under()
		_end()  # (the plot doesn't wait for "that's ten!")
	if urgent and _clear_t > t and not (LOUD.has(id) and LOUD[id][1]):
		queue_ahead(line, tr)  # a "clear" line is on: even a scream waits for it to finish
	elif urgent:
		queue_ahead(line, tr)
		hold = 0.0
		if not current.is_empty() and tr < 3 and tier(String(current[0])) >= 3:
			# A death on the air (the scream, CP's "signal lost", the wing's grief) is never cut by a
			# lesser urgent line (an operation's order, a nudge): it goes next. (LASERJAGD: CP's and
			# the lead's calls cut a wingmate's self-destruct farewell, and it died in the queue.)
			if _rlog:
				LogBatch.out("RADIOLOG %.2f %s waits for %s (critical) to finish" % [t, id, current[0]])
		elif not current.is_empty() and command(current) and not emergency(id):
			# CP's word, or an order going out (OrderPace: the lead's or the captain's): nothing but the
			# player's own emergency cuts it; this waits behind it (and goes stale there if it must).
			if _rlog:
				LogBatch.out("RADIOLOG %.2f %s waits for %s (a command) to finish" % [t, id, current[0]])
			commands_kept += 1
		elif not current.is_empty():
			# A nudge or a warning doesn't chop the end off a sentence: the line on the air finishes
			# its last words first (a story speaker never cuts herself off: up to SELF_WAIT s of it; anyone
			# else's, its last FINISH_WAIT s), then the urgent one goes at once, no pause between.
			# A crisis (tier 3) still cuts straight in. (Tutorial 2: Tachibana's drill nudges and
			# follow warnings were clipping the ends of her own instructions.)
			var left := _play_end - 0.25 - t if _play_end >= 0.0 else 0.0
			var wait := SELF_WAIT if speaker == current[1] and CAST.has(speaker) else FINISH_WAIT  # (a story cast's instructor; combat warnings barely wait)
			if tr < 3 and left > 0.0 and left <= wait:
				_finish_fast = true
				if _rlog:
					LogBatch.out("RADIOLOG %.2f %s waits %.2f s for %s to finish" % [t, id, left, current[0]])
			else:
				if _rlog:
					LogBatch.out("RADIOLOG %.2f %s cuts %s (urgent)" % [t, id, current[0]])
				_push_under()  # (LAYERED, NOT CUT: it carries on underneath)
				_end()
	elif not current.is_empty() and not _priority(line) and busy() and not own_cp and not _free_over().is_empty():
		_overlap(line)  # the air's full: it goes out now, over the top of the others
	elif tr >= 3:
		queue_ahead(line, tr, false)  # (a death's reaction: after the critical lines already waiting, before the rest)
	else:
		queue.append(line)


## COMMAND PRIORITY (the Developer 2026-10-16: "Have CP bark priority if she's giving important info or
## orders"; the sortie audit: 167 story lines cut in 72 runs, CP's "way out, 9 s left" by an "on me"
## bark, CP's kill order by the lead's group count, her push by "weapons free"): CP's (HQ's) lines, and
## the lines an order is being given in (OrderPace: the lead's, the captain's, the weapons order), are
## never cut by a bark, a count or chatter. An urgent line waits behind one (queued ahead; stale, it's
## dropped as ever). Only the player's own emergency (a crisis line: their death, a crush, the breach;
## set_crisis) cuts one. commands_kept: (tests) urgent lines that waited on one.
var commands_kept := 0
## A story's own commands ("radio_command": Kurenai's eject order in THE MINAMIDA LINE): Radio.command like CP's
## (only the player's emergency cuts one), never passed in the queue by a later line of their tier, and never
## stale (only their speaker gone drops one). The sortie audit 2026-10-18: st_ml_ku_eject queued behind Four's
## down calls, CP's breach call jumped it and it went stale 16.5 s later, never heard.
var commands := {}
## The player's own emergency: the only thing that cuts a command (their death, the breach, the crush,
## the bombs falling on them, a "get down now", the laser ceiling calls). Not the story's other crisis lines (st_: a group count).
const EMERGENCY := ["me_down", "me_breach", "me_getoff", "me_breached", "me_sd", "me_eject", "me_lasered", "me_eaten", "me_onfoot",
	"me_jumplost", "me_limb", "down_four", "cp_down_four", "sd_four", "eject_four", "jumplost_four", "bombers_inbound", "bombs_away", "descend_now",
	"exposure", "in_sight", "warning"]  # (the laser ceiling calls: main.gd holds them CEIL_CALL_DELAY first)


static func emergency(id: String) -> bool:
	for pre in EMERGENCY:
		if id.begins_with(pre):
			return true
	return false


## THE CEILING CALL BUDGET (a player's report, agreed by others: "the AI pilots would have lived if they spent more time
## focusing on the enemy ahead, than telling me to decrease altitude all the time"; the Developer 2026-12-21: "3 per sortie
## then they shut up"). The laser ceiling's "get down" voice calls (main._mission's in_sight / exposure / warning, main's
## descend_now and its warning on the ground, and, "Cap them too", a wingmate's own "Laser warning!" about herself,
## st_sj_0N_kp_laser, whose generated takes are "Too high! Drop, drop, DROP!"; whoever says them, the Zero wing or a generated
## pilot) share one budget: CEIL_CALLS_MAX a sortie, CEIL_CALL_GAP s apart at least, then they're held for the rest of it (one
## Radio a sortie, each player's own). A wingmate's warning held here still goes in her call_log, marked held, so THE FAIR
## DEATH AUDIT counts her warned (Wingman._say). Never held: the HUD's laser warning, the cockpit's beeps and lamps, a
## story's own authored lines. (CEIL_CALL_GAP: one crossing (the 0.8 s beat, the 2.5 s charge and DESCEND_DELAY's 1.6 s, a
## hop's arc) is over in well under half a minute, so one crossing costs one call, and the three still come in the first
## minutes of trouble.)
const CEIL_CALLS := {"in_sight": true, "exposure": true, "warning": true, "descend_now": true}
const CEIL_CALLS_MAX := 3
const CEIL_CALL_GAP := 30.0
var ceil_calls := 0  # said this sortie
var _ceil_call_at := -1000.0  # the radio clock at the last one
var _ceil_held_log := -100.0


static func ceil_call(id: String) -> bool:
	return CEIL_CALLS.has(id) or id.ends_with("_kp_laser")


## Is there room in the budget now (CEIL_CALLS)?
func ceil_call_free() -> bool:
	return ceil_calls < CEIL_CALLS_MAX and t - _ceil_call_at >= CEIL_CALL_GAP


## May a laser ceiling call go out now (CEIL_CALLS)? Held: logged (--radiolog), at most once a second.
func _ceil_call_ok(id: String) -> bool:
	if ceil_call_free():
		return true
	if _rlog and t - _ceil_held_log >= 1.0:
		_ceil_held_log = t
		LogBatch.out("RADIOLOG %.2f CEILCALL held %s (%s)" % [t, id, "%d said, the sortie's all" % ceil_calls if ceil_calls >= CEIL_CALLS_MAX
			else "%.1f s since the last" % (t - _ceil_call_at)])
	return false


func command(line: Array) -> bool:
	if line.size() < 2:
		return false
	var sp := String(line[1]).to_upper()
	return sp == "CP" or sp == "CF" or sp == "HQ" or commands.has(String(line[0])) or OrderPace.says_order(String(line[0]))


## Queue a line ahead of everything of its tier or lower (`first`), or just behind the lines of its
## own tier (not `first`), but never ahead of a line of a higher tier: an urgent order or warning
## doesn't push a dying pilot's last words, or the wing's grief, back until they're stale.
func queue_ahead(line: Array, tr: int, first := true) -> void:
	var i := 0
	while i < queue.size():
		var qt := tier(String(queue[i][0]))
		if qt < tr or (first and qt == tr and not commands.has(String(queue[i][0]))):
			break  # (a story command already waiting keeps its place ahead of a later line of its tier, a later command included)
		i += 1
	queue.insert(i, line)


# ---- overlapping voices ----
# In a fight the barks pile onto each other: when the air is busy, a combat bark goes out at
# once on one of a few extra players (each panned and coloured a little differently, a separate
# transmission) instead of waiting its turn. The subtitle pane shows one line: `current`, the
# main player's. A new bark takes the pane from a routine one (which plays on, underneath);
# story lines, calls and urgent lines are never put over the top of anything, always get the
# pane, and duck the chatter under them. Calm, it's one line at a time as it always was.

const OVER_N := 3
const OVER_PAN := [-0.45, 0.4, 0.15]
const OVER_DB := [-1.5, -2.0, -2.5]
const DUCK_DB := -9.0  # the chatter under a story line / call / urgent line
## LAYERED, NOT CUT (the Developer 2026-11-21: four barks in a row "all cut each other off ... sequence it so they overlay each
## other but its not a hard cut off, e.g. bark 1 plays, bark 2 cuts in - bark 1 is quieter now, then bark 3 comes in - bark 2 is
## quieter, bark 1 keeps playing but is dampened again slightly"): a line that's cut in on carries on under the newcomer (an over
## voice), and every line under the air drops a layer more each time a newer one comes in: LAYER_DB by its depth (how many lines
## have come in on top of it). With every voice taken the deepest fades out (FADE_DB a frame) instead of stopping dead.
const LAYER_DB := [0.0, -6.0, -9.0, -11.0]
const FADE_DB := 3.0
var _fader: AudioStreamPlayer
const BUSY_WINDOW := 6.0
const BUSY_STARTS := 3  # lines started within the window that make the air "busy"
var _over: Array = []  # {"p": AudioStreamPlayer, "line": Array, "db": float}
var _starts := PackedFloat64Array()  # when the last few lines started (a ring)
var _starts_i := 0
var chaos_until := -1.0  # a story's panic: everything overlaps until then
var _clear_t := -1.0  # a "clear" line is on: nothing else is heard


func _make_over() -> void:
	_starts.resize(8)
	_starts.fill(-100.0)
	for i in OVER_N:
		var name := "RadioOver%d" % i
		var bi := AudioServer.get_bus_index(name)
		if bi < 0:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, name)
			AudioServer.set_bus_send(bi, "Radio")  # (the Radio bus's trim applies to these too)
			var pan := AudioEffectPanner.new()
			pan.pan = OVER_PAN[i]
			AudioServer.add_bus_effect(bi, pan)
			# Each a slightly different set: thinner, boxier, brighter.
			var eq := AudioEffectEQ6.new()
			eq.set_band_gain_db(0, [-6.0, -2.0, -4.0][i])
			eq.set_band_gain_db(2, [-2.0, 3.0, 0.0][i])
			eq.set_band_gain_db(3, [3.0, 1.0, -2.0][i])
			eq.set_band_gain_db(5, [-3.0, -6.0, 2.0][i])
			AudioServer.add_bus_effect(bi, eq)
		var pl := AudioStreamPlayer.new()
		pl.bus = name
		add_child(pl)
		_over.append({"p": pl, "line": [], "db": OVER_DB[i], "depth": 0})
	_fader = AudioStreamPlayer.new()
	_fader.bus = "Radio"
	add_child(_fader)


## The pilot's own voice in a loud stretch (the Developer 2026-10-21, FIREFLIES report #13: "can't hear my own
## lines, maybe they need boosting here"): a story beat's "me_db" (Story._enter) puts the player's own (ME)
## lines that many dB up, on the pane or over the top, never ducked under another line; while one is on the
## air the other voices duck (DUCK_DB) and the music dips me_duck_db more (main.gd). 0 / 0: as ever.
var me_boost_db := 0.0
var me_duck_db := 0.0


func _is_me(line: Array) -> bool:
	return line.size() > 1 and String(line[1]) == "ME"


## Is one of the player's own lines being heard now (on the pane or over the top)?
func me_on_air() -> bool:
	if not current.is_empty() and _is_me(current) and _player.playing:
		return true
	for o in _over:
		if not (o["line"] as Array).is_empty() and _is_me(o["line"]) and (o["p"] as AudioStreamPlayer).playing:
			return true
	return false


## Story lines, calls and urgent lines: never over the top of anything, always on the pane.
func _priority(line: Array) -> bool:
	return line[4] or line[6] or CALLS.has(line[0]) or String(line[0]).begins_with("st_")


## Is the air busy (lines coming thick and fast, or a story's panic)?
func busy() -> bool:
	if t < chaos_until:
		return true
	var n := 0
	for s in _starts:
		if t - s < BUSY_WINDOW:
			n += 1
	return n >= BUSY_STARTS or queue.size() >= 2


func _free_over() -> Dictionary:
	if _clear_t > t:
		return {}
	for o in _over:
		if (o["line"] as Array).is_empty():
			return o
	return {}


## A story's panic: `id` goes out NOW, stepping on whoever's talking (they carry on underneath,
## the newest takes the pane). With no free voice, the oldest one under it is dropped.
func step_on(id: String) -> void:
	if closed or not EVENTS.has(id) or not speaker_ok(String(EVENTS[id][0])) or story_blocks(id):
		return
	if tier(id) == 0 and _top_tier() >= 2:
		if _rlog:
			LogBatch.out("RADIOLOG %.2f dropped ambient %s (over a story line)" % [t, id])
		return
	_said[id] = true
	var e: Array = EVENTS[id]
	if OwnRadio.is_cp(String(e[0])):
		say(id, e[0], e[1], true)  # (words with no voice can't go over the top of anyone's)
		return
	var stream: AudioStreamWAV = _call(id)[0] if CALLS.has(id) else null
	var text: String = _call(id)[1] if CALLS.has(id) else e[1]
	if stream == null and PilotGen.covers(String(e[0])):
		# (a generated pilot covers the line, as say(): their stand-in's audio AND its English, never the scripted line's words under it:
		# the Developer 2026-11-19, the breach reactions' subtitle showing react_breach_01_sob over the pool's grief)
		var g = PilotRadio.line_for(id, String(e[0]))
		if g is Array:
			if g.is_empty():
				return
			stream = g[0]
			text = g[1]
	PilotRadio.heard(text)
	var line := [id, e[0], _subtitle(id, text), t, false, stream, false]
	if current.is_empty():
		queue.push_front(line)
		return
	if _free_over().is_empty():
		_fade_out(_deepest_over())
	_overlap(line, true)


## Put a line on the air now, over whatever's playing. A routine line on the pane gives it up
## to the newer one (and plays on underneath); a priority one keeps it (unless `take`).
func _overlap(line: Array, take := false) -> void:
	var o := _free_over()
	if o.is_empty():
		queue.append(line)
		return
	if (_priority(current) and not take) or current.is_empty():
		_over_play(o, line)
		return
	# The newer bark takes the pane; the one that had it carries on, heard, underneath.
	if _rlog:
		LogBatch.out("RADIOLOG %.2f %s takes the pane from %s (moved over the top)" % [t, line[0], current[0]])
	if _player.playing:
		_bury()
		o["line"] = current
		o["depth"] = 1
		var pl: AudioStreamPlayer = o["p"]
		pl.stream = _player.stream
		pl.bus = MIC.get(current[1], "RadioOver%d" % _over.find(o))
		pl.volume_db = _player.volume_db  # (from where it was: it eases down to its layer, _update_over)
		pl.play(_player.get_playback_position())
	_player.stop()
	current = []
	queue.push_front(line)  # (started on the main player this update)


## Is the line's sound in its stream (PilotVoice.fill: put in by a worker, a frame at most unless the mixer's behind)?
func _filled(line: Array) -> bool:
	return line.size() < 6 or not line[5] is AudioStream or PilotVoice.ready(line[5])


var _over_late: Array = []  # lines for over the top whose sound isn't in yet (_filled)
const OVER_LATE_S := 1.5  # s: one still without it by then is dropped


func _over_play(o: Dictionary, line: Array) -> void:
	if not _filled(line):
		_over_late.append(line)
		return
	if not BarkContext.gate(String(line[0]), String(line[1]), "air"):
		return  # (THE BARK CONTEXT: it no longer fits)
	var s: Array = _stream_of(line)
	if s[0] == null:
		return  # no audio for it: a subtitle-only line can't be heard over the top
	_bury()
	o["line"] = line
	o["depth"] = 0
	var pl: AudioStreamPlayer = o["p"]
	pl.stream = s[0]
	pl.bus = MIC.get(line[1], "RadioOver%d" % _over.find(o))  # (a mic speaker keeps her coloration over the top)
	pl.volume_db = float(o["db"]) + (me_boost_db if _is_me(line) else 0.0)
	pl.play(s[1])
	DevFlags.radio(self, line, pl, "radio_over")
	started[line[0]] = t
	_mark_start()
	history.append(line)
	EventLog.radio(line)  # (the BUG NOTE's event ring)
	last_over = line  # (MISSION WATCH: which take went out)
	BarkContext.aired(String(line[0]), String(line[1]))  # (THE BARK AUDIT)
	over_started.emit(line[1], line[2])
	if _log:
		LogBatch.out("RADIO %.1f %s: %s (over)" % [t, line[1], line[0]])
	if _rlog:
		LogBatch.out("RADIOLOG %.2f text  %s (%s): %s" % [t, line[0], line[1], String(line[2]).replace("
", " / ")])


func _over_stop(o: Dictionary) -> void:
	(o["p"] as AudioStreamPlayer).stop()
	o["line"] = []
	o["depth"] = 0


## LAYERED: every line under the air one layer deeper (a newer one has come in on top).
func _bury() -> void:
	for o in _over:
		if not (o["line"] as Array).is_empty():
			o["depth"] = mini(int(o["depth"]) + 1, LAYER_DB.size() - 1)


## The over voice buried deepest (the oldest of those on ties).
func _deepest_over() -> Dictionary:
	var best: Dictionary = _over[0]
	for o in _over:
		if int(o["depth"]) > int(best["depth"]):
			best = o
	return best


## A voice let go without a hard stop: it carries on, fading out on the fader (FADE_DB a frame), and its slot is free at once.
func _fade_out(o: Dictionary) -> void:
	var pl: AudioStreamPlayer = o["p"]
	if pl.playing and _fader != null:
		_fader.stream = pl.stream
		_fader.bus = pl.bus
		_fader.volume_db = pl.volume_db
		_fader.play(pl.get_playback_position())
	_over_stop(o)


## LAYERED, NOT CUT: the line on the pane moves under the air (an over voice, a layer down) instead of being cut dead, so
## the newcomer can take the pane. False (nothing playing, a "clear" line on): the caller cuts it as ever.
func _push_under() -> bool:
	if current.is_empty() or not _player.playing or _clear_t > t or _over.is_empty():
		return false
	var o := _free_over()
	if o.is_empty():
		o = _deepest_over()
		_fade_out(o)
	_bury()
	o["line"] = current
	o["depth"] = 1
	var pl: AudioStreamPlayer = o["p"]
	pl.stream = _player.stream
	pl.bus = MIC.get(current[1], "RadioOver%d" % _over.find(o))
	pl.volume_db = _player.volume_db
	pl.play(_player.get_playback_position())
	_player.stop()
	if _rlog:
		LogBatch.out("RADIOLOG %.2f %s moved under the air (layered, not cut)" % [t, current[0]])
	return true


func _mark_start() -> void:
	_starts[_starts_i] = t
	_starts_i = (_starts_i + 1) % _starts.size()


## The voices under the pane line: done ones freed, the dead silenced, ducked under a priority
## line, gone entirely under a "clear" one.
func _update_over() -> void:
	PilotVoice.sweep()
	for i in range(_over_late.size() - 1, -1, -1):
		var late: Array = _over_late[i]
		if t - float(late[3]) > OVER_LATE_S or not speaker_ok(late[1]) or (crisis and not is_crisis(late[0])):
			_over_late.remove_at(i)
		elif _filled(late) and not _free_over().is_empty():
			_over_late.remove_at(i)
			_over_play(_free_over(), late)
	var duck := not current.is_empty() and _priority(current)
	var me_on := me_boost_db > 0.0 and me_on_air()
	if _fader != null and _fader.playing:
		_fader.volume_db -= FADE_DB
		if _fader.volume_db < -45.0 or _clear_t > t:
			_fader.stop()
	for o in _over:
		var line: Array = o["line"]
		if line.is_empty():
			continue
		var pl: AudioStreamPlayer = o["p"]
		if not pl.playing or not speaker_ok(line[1]) or _clear_t > t:
			_over_stop(o)
			continue
		var want := float(o["db"]) + float(LAYER_DB[int(o["depth"])]) + (DUCK_DB if duck else 0.0)
		if me_boost_db > 0.0:
			# (the pilot's own line: up and never ducked; everyone else under it while it's on)
			want = float(o["db"]) + me_boost_db if _is_me(line) else want + (DUCK_DB if me_on and not duck else 0.0)
		pl.volume_db = move_toward(pl.volume_db, want, 1.2)
	if me_boost_db > 0.0 and not current.is_empty() and _player.playing and _len - _player.get_playback_position() > TAIL_SKIP + TAIL_FADE \
			and not (LOUD.has(current[0]) and LOUD[current[0]][1]):
		var base := float(LOUD.get(current[0], [0.0, false])[0])
		var pw := base + me_boost_db if _is_me(current) else base + (DUCK_DB if me_on else 0.0)
		_player.volume_db = move_toward(_player.volume_db, pw, 1.2)


## [stream, start offset, assembled call] for a line ([null...] if there's no audio).
func _stream_of(line: Array) -> Array:
	if line.size() > 5 and String(line[0]).begins_with("st_pack_"):
		return [line[5], 0.0, true]  # (the maker's own sound, or their words alone)
	if OwnRadio.is_cp(String(line[1])):
		return [line[5] if OwnRadio.cp_has(String(line[0])) else null, 0.0, true]
	if VoiceMute.muted(String(line[1])):
		# (the Developer 2026-11-19: "cull them, so their voices will be blank for now. I cant assess acting when its a
		# constant mix of both v3 and v4": a sortie's non-v4 voice is a subtitle-only line, data/voice_mute.json)
		if _rlog:
			LogBatch.out("RADIOLOG %.2f %s (%s): no audio, not a v4 voice (VoiceMute)" % [t, line[0], line[1]])
		return [null, 0.0, false]
	if line.size() > 5 and line[5] != null:
		return [line[5], 0.0, true]
	var id: String = line[7] if line.size() > 7 and String(line[7]) != "" else line[0]
	if line[1] == "ME":  # your own pilot, in the voice you chose
		id += "_" + Pilots.flying_voice()
	var path := _take_path(id)
	if path == "":
		return [null, 0.0, false]
	var cold := Hitch.hitchlog and not ResourceLoader.has_cached(path)
	var t0 := Hitch.t()
	var s: AudioStream = load(path)
	if cold:
		Hitch.note("RADIO COLD %s %.1f ms (a take not preloaded: loaded from disk mid-mission)" % [path, (Hitch.t() - t0) / 1000.0])
	var len := s.get_length()
	return [s, LEAD_IN if len > LEAD_IN + 0.5 else 0.0, false]


var _paths := {}  # id -> the take's path ("" none): looked up once


func _take_path(id: String) -> String:
	if _paths.has(id):
		return _paths[id]
	var out := ""
	for ext in ["wav", "ogg", "mp3"]:
		var path := "res://audio/radio/%s.%s" % [id, ext]
		if ResourceLoader.exists(path):
			out = path
			break
	_paths[id] = out
	return out


## Load this mission's voice takes in the background at the start, so no bark ever waits on
## the disk mid-fight (a story mission: its cast; anything else: everyone but story casts).
func _preload_takes() -> void:
	var story := false
	var mpath := "res://data/missions/%s.json" % Game.mission_id
	if FileAccess.file_exists(mpath):
		story = FileAccess.get_file_as_string(mpath).contains("\"story\"")
	var voice := Pilots.flying_voice()
	var pre := Prefetch.new()  # (collects every background load: no token left behind)
	add_child(pre)
	for id in EVENTS:
		var sp := String(EVENTS[id][0])
		if CALLS.has(id) and ResourceLoader.exists("res://audio/radio/body/%s.wav" % id):
			continue  # assembled from preloaded clips
		if CAST.has(sp) != story and sp != "CP" and sp != "CF" and sp != "ME":
			continue
		if PilotGen.covers(sp):
			continue  # a generated wingmate's voice bank is loaded instead (PilotGen.begin_sortie)
		var path := _take_path(id + ("_" + voice if sp == "ME" else ""))
		if path != "":
			pre.request(path)


## A story's (or a story sortie's) own lines, loaded in the background at its setup: every line id its data
## names (its cues' "say" / "urgent" / winddown lines...) and their other takes. _preload_takes leaves a
## sortie's story cast out (the strike lead, the line, the FDC, the cut-off platoon...), so each of those was
## read from disk the moment it went on the air (RADIO COLD: 0.6-1.9 ms a line here, far more on a slow drive).
## A story SORTIE (families: true) also takes its whole line family: every "st_xx_" line of the families its data
## names (the LASERJAGD's st_sj_, the captain's wing's st_cw_, S&D's st_sd_...), since its modules build ids in code
## (the SL's group counts, the hunt's reports) and keep their chatter pools outside the story block: a few
## hundred small takes, 20-35 MB (perf 2026-10-21: the last RADIO COLD notes).
func preload_story(data, families := false) -> void:
	var ids := {}
	_story_ids(data, ids)
	if ids.is_empty():
		return
	if families:
		var fam := {}
		for id in ids:
			var sid := String(id)
			if sid.begins_with("st_") and sid.count("_") >= 2:
				fam[sid.substr(0, sid.find("_", 3) + 1)] = true
		for id in EVENTS:
			for f in fam:
				if String(id).begins_with(f):
					ids[id] = true
					break
	var pre := Prefetch.new()
	add_child(pre)
	var n := 0
	for id in ids:
		for take in [id] + (VARIANTS.get(id, []) as Array):
			var sp := String(EVENTS[take][0]) if EVENTS.has(take) else ""
			if PilotGen.covers(sp):
				continue  # (a generated pilot's voice bank says it)
			var path := _take_path(String(take) + ("_" + Pilots.flying_voice() if sp == "ME" else ""))
			if path != "" and not ResourceLoader.has_cached(path):
				pre.request(path)
				n += 1
	if _rlog:
		LogBatch.out("RADIOLOG story lines: %d named, %d takes loading in the background" % [ids.size(), n])


func _story_ids(v, out: Dictionary) -> void:
	if v is String:
		if EVENTS.has(v):
			out[v] = true
	elif v is Array:
		for x in v:
			_story_ids(x, out)
	elif v is Dictionary:
		for k in v:
			_story_ids(v[k], out)


## Which take of `id` goes out: a "follow" line answers the take its base just had (Hayabusa's joke ->
## Tsukikage's answer to that joke); else the one heard longest ago (PilotRadio.pick_variant).
func _variant(id: String) -> String:
	var takes: Array = [id] + (VARIANTS[id] as Array)
	var pick := id
	if VARIANT_FOLLOW.has(id):
		var led := String(_variant_pick.get(String(VARIANT_FOLLOW[id]), ""))
		var suf := led.get_slice("__", 1) if led.contains("__") else ""
		pick = id if suf == "" else "%s__%s" % [id, suf]
		if not takes.has(pick):
			pick = id
	else:
		var texts: Array = takes.map(func(x): return String(EVENTS[x][1]) if EVENTS.has(x) else "")
		pick = String(takes[PilotRadio.pick_variant(texts)])
	_variant_pick[id] = pick
	return pick


func event_said(id: String) -> bool:
	return _said.has(id)


## Fire a named event line once (or again if `repeat`).
func event(id: String, repeat := false, urgent := false) -> void:
	if id.begins_with("react_down_") and react_burst.has(id.substr(11)):
		var who := id.substr(11)
		# (the Developer 2026-10-18, report #2: "too much spam about team mates being downed": the flight's
		# shouts for a mate knocked down go out at most once every DOWN_BURST_GAP s, flight-wide, and not for
		# the same mate again within DOWN_BURST_SAME s: a knock-down in between is the "I'm down" call alone)
		var last_same := float(_down_burst_who.get(who, -100.0))
		if t - _down_burst_t < DOWN_BURST_GAP or t - last_same < DOWN_BURST_SAME:
			if _rlog:
				LogBatch.out("RADIOLOG %.2f no burst for %s down (the flight shouted for a mate %.1f s ago, for this one %.1f s ago)" % [t, who, t - _down_burst_t, t - last_same])
			return
		_down_burst_t = t
		_down_burst_who[who] = t
		_plan_burst(who, react_burst)
		return
	if alias.has(id):
		var pick := ""
		for cand in alias[id]:
			if EVENTS.has(cand) and speaker_ok(String(EVENTS[cand][0])):
				pick = String(cand)
				break
		if pick == "":
			return
		if _said.has(id) and not repeat:
			return
		_said[id] = true  # (the generic id is what the game asks about with event_said)
		id = pick
	if _said.has(id) and not repeat:
		return
	if ceil_call(id) and not _ceil_call_ok(id):
		return  # (THE CEILING CALL BUDGET; not marked said: still over the line once the gap's out, it may go then)
	_said[id] = true
	if not EVENTS.has(id):
		if _rlog:
			LogBatch.out("RADIOLOG %.2f no line %s" % [t, id])
		return
	var e: Array = EVENTS[id]
	say(id, e[0], e[1], urgent)


## The reaction to `who` going down: see BURST_PREFIX.
## A cadet the story killed has just gone: `auth` are the voices the authored cues already have in the first 2 s,
## `excl` those in the first 5 s (never reused). 2+ authored: nothing added; 1: one generic scream, staggered behind it;
## none: the whole death burst.
func death_burst(who: String, auth: Array, excl: Array) -> void:
	if not react_dead.has(who):
		return
	if auth.size() >= 2:
		if _rlog:
			LogBatch.out("RADIOLOG %.2f no burst for %s DEAD: the authored cues have %s" % [t, who, str(auth)])
		return
	_plan_burst(who, react_dead, excl, auth.size() == 1)


func _plan_burst(who: String, table: Dictionary, excl: Array = [], lone := false) -> void:
	var cfg: Dictionary = table[who]
	var small := t - _burst_last < BURST_RECENT
	var used: Array = _burst_last_who.duplicate() if small else []
	used.append_array(excl)
	var screamers: Array = (cfg.get("scream", []) as Array).filter(func(i): return EVENTS.has(i) and speaker_ok(String(EVENTS[i][0])) and not used.has(String(EVENTS[i][0])))
	var followers: Array = (cfg.get("follow", []) as Array).filter(func(i): return EVENTS.has(i) and speaker_ok(String(EVENTS[i][0])) and not used.has(String(EVENTS[i][0])))
	screamers.shuffle()
	followers.shuffle()
	var n_scream := randi_range(1, 2) if small else randi_range(2, 3)
	var n_follow := randi_range(0, 1) if small else randi_range(1, 2)
	if lone:  # (one authored voice already: at most one generic scream from someone else, a beat behind it, and no follow-ups)
		n_scream = 1
		n_follow = 0
	var who_now: Array = []
	var at := maxf(t, _burst_end + 0.8) if small else (t + randf_range(0.4, 0.9) if lone else t)  # (a second downing right after one: its screams follow the first's, not on top of them)
	var plan: Array = []
	for i in screamers:
		if who_now.size() >= n_scream:
			break
		var sp := String(EVENTS[i][0])
		if who_now.has(sp):
			continue
		who_now.append(sp)
		plan.append([at, i])
		at += randf_range(0.2, 0.8)
	_burst_end = at
	var f_at := at + randf_range(2.0, 4.0)
	var got := 0
	for i in followers:
		if got >= n_follow:
			break
		var sp := String(EVENTS[i][0])
		if who_now.has(sp):
			continue
		who_now.append(sp)
		plan.append([f_at, i])
		f_at += randf_range(1.0, 2.0)
		got += 1
	if plan.is_empty():
		if _rlog:
			LogBatch.out("RADIOLOG %.2f no burst for %s (no living speaker with a line)" % [t, who])
		return
	var n_sc := 0
	for pl in plan:
		var is_sc := "scream" in String(pl[1])
		n_sc += 1 if is_sc else 0
		_burst.append({"at": float(pl[0]), "id": String(pl[1]), "born": t, "cut_in": is_sc and n_sc <= 2, "down": table == react_burst})
	_burst_last = t
	_burst_last_who = who_now
	if _rlog:
		LogBatch.out("RADIOLOG %.2f BURST for %s%s%s: %s" % [t, who, " DEAD" if table == react_dead else "", " (small)" if small else "", ", ".join(plan.map(func(pl): return "%s@+%.1f" % [pl[1], float(pl[0]) - t]))])


## An authored story line (st_) waiting in the queue.
func _story_waiting() -> bool:
	for q in queue:
		if String(q[0]).begins_with("st_"):
			return true
	return false


## Is this speaker on the air, in an overlap pane, or with a line queued?
func _speaker_busy(sp: String) -> bool:
	if not current.is_empty() and String(current[1]) == sp:
		return true
	for q in queue:
		if String(q[1]) == sp:
			return true
	for o in _over:
		var l: Array = o["line"]
		if not l.is_empty() and String(l[1]) == sp:
			return true
	return false


## A story line, CP or an order: the air a burst waits for (the downed pilot's own scream or a bark doesn't hold it).
func _story_air(line: Array) -> bool:
	return bool(line[4]) or command(line) or String(line[0]).begins_with("st_")


## The burst's lines go out when the air has room: the air clear or only bark traffic on it (they may talk over each
## other), never a story line, CP or an order, and not while one is queued.
func _burst_tick() -> void:
	var i := 0
	while i < _burst.size():
		var b: Dictionary = _burst[i]
		var id := String(b["id"])
		var age := t - float(b["born"])
		if age > BURST_AGE or closed or crisis or mourning or not speaker_ok(_speaker_of(id)):
			if _rlog:
				LogBatch.out("RADIOLOG %.2f dropped burst %s (%s)" % [t, id, "stale %.1f s" % age if age > BURST_AGE else "gone"])
			_burst.remove_at(i)
			continue
		if t < float(b["at"]):
			i += 1
			continue
		var held := false
		if bool(b.get("cut_in", false)):
			# a squadmate going down is a big moment: the first screams go in over story chatter (the pane keeps
			# the line under them), but never over CP / HQ or an order being given, and a mate knocked down (not
			# killed) never ahead of an authored story line waiting its turn
			held = (not current.is_empty() and command(current)) or (bool(b.get("down", false)) and _story_waiting())
		else:
			held = not current.is_empty() and _story_air(current)
			for q in queue:
				held = held or _story_air(q)
		# never two takes of one person at once, and never over / ahead of a story's yield_to pair (Four's line and the
		# rescue call that follows it): the burst waits behind them, or goes stale
		held = held or _yield_due() or _speaker_busy(_speaker_of(id))
		if held or (not current.is_empty() and "follow" in id and String(current[0]).begins_with(BURST_PREFIX)):
			i += 1  # (a follow-up waits for the screams on the air to finish)
			continue
		if not bool(b.get("started", false)) and t - _burst_go_t < 2.5 and float(b["born"]) != _burst_go_born:
			i += 1  # (another downing's burst has just begun: this one waits its turn, or goes stale; never two choruses at once)
			continue
		_burst.remove_at(i)
		if not bool(b.get("started", false)):
			_burst_go_t = t
			_burst_go_born = float(b["born"])
			# the first of a burst that had to wait for the air: the rest keep their stagger from NOW
			var shift := maxf(t - float(b["at"]), 0.0)
			for o in _burst:
				if float(o["born"]) == float(b["born"]):
					o["started"] = true
					o["at"] = float(o["at"]) + shift
		if _rlog:
			LogBatch.out("RADIOLOG %.2f burst %s goes out (%.1f s after the downing)%s" % [t, id, age, " OVER %s" % current[0] if not current.is_empty() and _story_air(current) else ""])
		step_on(id)


func update(dt: float) -> void:
	if not _pre_jobs.is_empty():
		_preload_step()
	if _player.playing and _len > 0.5 and not _clean:
		var rem := _len - _player.get_playback_position()
		if rem <= TAIL_SKIP:
			_player.stop()
		elif rem < TAIL_SKIP + TAIL_FADE:
			_player.volume_db = linear_to_db(maxf((rem - TAIL_SKIP) / TAIL_FADE, 0.01))
	t += dt
	BarkContext.tick(dt)
	if not _burst.is_empty():
		_burst_tick()
	while _next_script < SCRIPT.size() and t >= float(SCRIPT[_next_script][0]):
		var s: Array = SCRIPT[_next_script]
		say(s[1], s[2], s[3], false, true)
		_next_script += 1
	# A pilot who dies mid-sentence is cut off.
	if not current.is_empty() and not speaker_ok(current[1]):
		_end()
	if current.is_empty():
		# Skip lines whose speaker is gone, and event calls that have gone stale.
		while not queue.is_empty():
			var q: Array = queue[0]
			# Reactions to a crisis wait out the screams in front of them; routine calls go stale fast.
			var too_old := not commands.has(String(q[0])) and t - float(q[3]) > (STORY_AGE if q[4] or is_crisis(q[0]) or tier(String(q[0])) >= 3 or long_age.has(q[0]) else (AMBIENT_AGE if tier(String(q[0])) == 0 else MAX_AGE))
			var story_over: bool = q[4] and Game.bombing != null and Game.bombing.active
			# Checked again at the front of the queue: what was fine to say when it was queued
			# may not be now (you're down, or dead).
			var stale_me: bool = q[1] == "ME" and Game.player != null and not Game.player.alive and not is_crisis(q[0])
			var off_topic: bool = (crisis and not is_crisis(q[0])) or (mourning and not _mourn_ok(String(q[0])))
			var last_act := _last_act_drop(q)
			# (THE BARK CONTEXT, again at its turn: the fight it was about may be over by now)
			var off_ctx: bool = speaker_ok(q[1]) and not too_old and not story_over and not stale_me and not off_topic and not last_act and not BarkContext.gate(String(q[0]), String(q[1]), "air")
			if not speaker_ok(q[1]) or too_old or story_over or stale_me or off_topic or last_act or off_ctx:
				if _rlog:
					LogBatch.out("RADIOLOG %.2f skipped queued %s (%s)" % [t, q[0], "speaker gone" if not speaker_ok(q[1]) else ("stale %.1f s" % (t - float(q[3])) if too_old else ("bombers" if story_over else ("me dead" if stale_me else ("her last act" if last_act else ("off topic" if off_topic else "doesn't fit any more")))))])
				queue.pop_front()
			else:
				break
		if not queue.is_empty() and _filled(queue[0]):
			current = queue.pop_front()
			started_at = t
			started[current[0]] = t
			shown = 0.0
			hold = 0.0
			history.append(current)
			EventLog.radio(current)  # (the BUG NOTE's event ring)
			BarkContext.aired(String(current[0]), String(current[1]))  # (THE BARK AUDIT)
			line_started.emit(current[1])
			if _log:
				LogBatch.out("RADIO %.1f %s: %s" % [t, current[1], current[0]])
			if _rlog:
				LogBatch.out("RADIOLOG %.2f on air  %s (%s, tier %d, waited %.2f s)" % [t, current[0], current[1], tier(String(current[0])), t - float(current[3])])
				LogBatch.out("RADIOLOG %.2f text  %s (%s): %s" % [t, current[0], current[1], String(current[2]).replace("
", " / ")])  # (tests: repeated lines)
			_mark_start()
			var loud: Array = LOUD.get(current[0], [0.0, false])
			if loud[1]:
				_clear_t = t + 0.5  # it cuts through: every other voice drops away
				for o in _over:
					_over_stop(o)
			var s: Array = _stream_of(current)
			_clean = s[2]
			_play_end = -1.0
			if s[0] != null:
				_player.stream = s[0]
				_player.bus = MIC.get(current[1], "Radio")  # (her own mic coloration: mic_bus)
				_len = (s[0] as AudioStream).get_length()
				_player.volume_db = float(loud[0]) + (me_boost_db if _is_me(current) else 0.0)
				_player.play(s[1])
				_play_end = t + _len - float(s[1]) + 0.25  # (radio time: see _audio_done)
				if _rlog:
					LogBatch.out("RADIOLOG %.2f clip  %s %.2f s (audio ends %.2f)" % [t, current[0], _len - float(s[1]), t + _len - float(s[1])])
				if loud[1]:
					_clear_t = t + _len
			DevFlags.radio(self, current, _player if s[0] != null else null)  # (the DEV FLAG key: scripts/dev_flags.gd)
		_update_over()
		return
	_update_over()
	var text: String = current[2]  # (the English: it times the line, so no language's is held shorter or longer)
	var full := Lang.t(text).length()
	shown = minf(shown + dt * 60.0, full)
	if _finish_fast and _audio_done():
		_end()  # (an urgent line was waiting on its last words)
	elif shown >= full and _audio_done():
		hold += dt
		var tail := (1.4 + text.length() * 0.012) * tail_scale
		if _play_end < 0.0:
			# (a line with no audio at all, an "unvoiced" one or a muted voice's: the tail above is what follows a clip
			# that was heard; with nothing to hear the subtitle stays about as long as the line would take to say. The
			# Developer 2026-11-27 report #14, "did we get a proper recall order?": CP's 113-character st_lc_cp_done
			# was up 2.9 s in all, a story's radio_tail 0.35 on its hold, and the beat moved on behind it)
			tail = maxf(tail, UNVOICED_HOLD + text.length() * UNVOICED_PER_CHAR)
		if hold > tail:
			_end()


## The pane line's audio is over: the player's stopped, or the clip's whole length has gone by
## in radio time (game time). A headless run's dummy audio driver mixes on its own wall-clock
## thread; on a loaded machine it can fall far behind, and "playing" alone then held a 6.5 s line
## on the air for 28 s, with the story waiting on a quiet radio (Tutorial 2's landing).
## THE BARK AUDIT's verdict at the end of every automated run (BarkContext.report).
func _exit_tree() -> void:
	PilotVoice.finish()
	OwnRadio.clear()
	var br := BarkContext.report()
	if br != "":
		print(br)


func _audio_done() -> bool:
	if _play_end < 0.0 or (not _player.playing and not _stall_test):
		return true  # (no clip: the subtitle's own hold times it)
	if _play_end >= 0.0 and t >= _play_end:
		_player.stop()
		return true
	return false


func _end() -> void:
	if _rlog and not current.is_empty() and _player.playing and _len - _player.get_playback_position() > 0.15:
		LogBatch.out("RADIOLOG %.2f CUT %s with %.2f s of its clip left (%s)" % [t, current[0], _len - _player.get_playback_position(), str(get_stack().slice(1, 3).map(func(f): return "%s:%d" % [f["function"], f["line"]]))])
	current = []
	_play_end = -1.0
	_finish_fast = false
	_player.stop()
	line_ended.emit()


# ---- modular calls ----

## data/radio_lines.json "callsigns": wings, names, templates, intensity tags.
var CS := {}
var CALLS := {}  # id -> line data, for lines with a "to" field
var _flight_name_lines := {}  # ids of lines whose "Taka" means the player's flight (flight-name sorties only)
var _wing_id := "ZERO"
var _clips := {}  # path -> AudioStreamWAV or null (loaded once, before the mission starts)
var _built := {}  # "id|to" -> [AudioStreamWAV or null, bilingual text]
var _test_slot := 0  # --calltest overrides of the player's slot and voice
var _test_voice := ""
var _preload_us := 0
const CALL_RATE := 24000
const XFADE := 288  # samples (12 ms) of equal-power crossfade at every join
const GLUE_N := 3


## --- flight callsigns (the MISSION BOARD's FLIGHT CALLSIGN: callsigns.flights) ---

static var _cs_file := {}


## radio_lines.json "callsigns" (read once, for code that runs without a Radio: the lounge).
static func callsigns() -> Dictionary:
	if _cs_file.is_empty():
		var d = Mods.read_json("res://data/radio_lines.json")
		_cs_file = d.get("callsigns", {}) if d is Dictionary else {}
	return _cs_file


## The flight callsigns a sortie can pick, in board order (every voice that makes calls in a sortie has their clips).
static func flight_choices() -> Array:
	return callsigns().get("flights", {}).get("choices", ["TAKA"])


static func flight_default() -> String:
	return String(callsigns().get("flights", {}).get("default", "TAKA"))


## Does mission m pick its flight callsign on the board? (a sortie flown by the base's roster: the
## WING is open; a story, the simulator and the canon-wing debug scenes keep their own)
static func flight_pickable(mission_id: String) -> bool:
	if PilotGen.for_mission(mission_id):
		return true
	# a story that lets the player choose the flight's radio name too ("flight_pick": true: Story Mission 2,
	# Kurenai's wing is unnamed, so the flight is whatever the player picked on the board)
	if not _pick_cache.has(mission_id):
		var path := "res://data/missions/%s.json" % mission_id
		var m = Mods.read_json(path) if FileAccess.file_exists(path) else {}
		_pick_cache[mission_id] = m is Dictionary and bool(m.get("flight_pick", false))
	return _pick_cache[mission_id]


static var _pick_cache := {}


## The flight's radio name (a wings key: "TAKA") mission m flies with: a sortie the board's pick
## (Game.flight_callsign, the sortie default if none), anything else its own player_wing.
static func flight_for(m: Dictionary, mission_id: String, cs: Dictionary = {}) -> String:
	if cs.is_empty():
		cs = callsigns()
	var own := String(m.get("player_wing", cs.get("player_wing", "ZERO")))
	if not flight_pickable(mission_id):
		return own
	var pick := String(Game.flight_callsign)
	var choices: Array = cs.get("flights", {}).get("choices", [])
	if pick != "" and pick in choices:
		return pick
	return own if own in choices or choices.is_empty() else String(cs.get("flights", {}).get("default", own))


## flight_for() of a mission by id (its data/missions JSON).
static func flight_of(mission_id: String) -> String:
	var path := "res://data/missions/%s.json" % mission_id
	var m = Mods.read_json(path) if FileAccess.file_exists(path) else {}
	return flight_for(m if m is Dictionary else {}, mission_id)


## "Taka" (a wings key's English name).
static func flight_en(wid: String) -> String:
	return String(callsigns().get("wings", {}).get(wid, {}).get("en", wid.capitalize()))


static var _flight_title_re: RegEx
static var _flight_upper_re: RegEx


static func _flight_name_res() -> void:
	if _flight_title_re == null:
		_flight_title_re = RegEx.create_from_string("\\bTaka\\b")
		_flight_upper_re = RegEx.create_from_string("\\bTAKA\\b")


## Whether a line names the player's flight ("Taka", "TAKA" or "タカ" as a whole word: never "Takane").
## Lines that name a separate unit called Taka set "flight_name": false (radio and briefing lines alike).
static func flight_name_line(l: Dictionary) -> bool:
	if not bool(l.get("flight_name", true)):
		return false
	_flight_name_res()
	var en := String(l.get("en", ""))
	return _flight_title_re.search(en) != null or _flight_upper_re.search(en) != null or String(l.get("ja", "")).contains("タカ")


## The picked flight's name in place of Taka / TAKA / タカ in a translated subtitle (radio and briefing).
static func flight_name_swap(text: String, wid: String) -> String:
	if wid == "" or wid == "TAKA":
		return text
	_flight_name_res()
	var w: Dictionary = callsigns().get("wings", {}).get(wid, {})
	var en := String(w.get("en", wid.capitalize()))
	var ja := String(w.get("ja", en))
	return _flight_title_re.sub(_flight_upper_re.sub(text, en.to_upper(), true), en, true).replace("タカ", ja)


## The subtitle for a line, with the picked flight's name where "Taka" meant the player's flight.
## (Translated before the swap: the English source and the PO have Taka; audio keeps its recorded take
## where no modular call exists for the picked flight; lines with "flight_name": false stay as written.)
func _subtitle(id: String, text: String) -> String:
	var out := Game.subtitle(text)
	if not _flight_name_lines.has(id):
		return out
	return flight_name_swap(out, _wing_id)


var sortie_flight := false  # this mission flies a FLIGHT CALLSIGN picked on the board (a sortie), not a story's own

## The flight this radio uses ("TAKA"), and its name as the HUD and the debrief write it ("TAKA").
func flight_id() -> String:
	return _wing_id


func flight_label() -> String:
	return String(CS.get("wings", {}).get(_wing_id, {}).get("en", _wing_id)).to_upper()


func _my_slot() -> int:
	return _test_slot if _test_slot > 0 else Net.my_slot


func _me_voice() -> String:
	if _test_voice != "":
		return _test_voice
	return Pilots.flying_voice()


## A line's delivery (calm / urgent / scream), which picks the matching callsign takes.
func _intensity(l: Dictionary) -> String:
	if l.has("intensity"):
		return String(l["intensity"])
	var tags := String(l.get("tags", "")).to_lower()
	for lvl in ["scream", "urgent"]:
		for w in CS.get("intensity_tags", {}).get(lvl, []):
			if tags.contains(String(w)):
				return lvl
	return "calm"


func _leader_up() -> bool:
	if _my_slot() == leader_slot or (Net.online() and Net.is_human(leader_slot)):
		return true
	for w in Game.wing:
		if w.slot == leader_slot:
			return w.alive
	return false


## Is this speaker the flight leader (slot leader_slot of the player's wing)?
func _is_leader(speaker: String) -> bool:
	if speaker == "ME":
		return _my_slot() == leader_slot
	return String(CS.get("self", {}).get(speaker, "")) == "slot:%d" % leader_slot


## A line's "to" as a name key (slot:N, cp, all, ku) for this speaker, right now.
func _resolve(to: String, speaker: String, live := true) -> String:
	match to:
		"self":
			return _resolve(String(CS["self"][speaker]), speaker, live)
		"player":
			return "slot:%d" % _my_slot()
		"pair":
			# (two addressees, one after the other: "pair:4,2"; no pair set, the player alone)
			return ("pair:%d,%d" % [int(pair[0]), int(pair[1])]) if pair.size() == 2 else "slot:%d" % _my_slot()
		"leader":
			if _is_leader(speaker) or (live and not _leader_up()):
				return "cp"  # the leader reports to CP; with no leader, everyone does
			return "slot:%d" % leader_slot
	return to


## [file key, English, Japanese] of a name key.
func _name(key: String) -> Array:
	if key.begins_with("pair:"):  # (both names: "Taka-4, Taka-2" / 「タカフォー、タカツー」; its clips: _call_paths)
		var a := _name("slot:" + key.substr(5).get_slice(",", 0))
		var b := _name("slot:" + key.substr(5).get_slice(",", 1))
		return [String(a[0]) + "_" + String(b[0]), "%s, %s" % [a[1], b[1]], "%s、%s" % [a[2], b[2]]]
	if key.begins_with("slot:"):
		var n := int(key.substr(5))
		var nums: Array = CS["numbers"]["en"]
		if n < 1 or n > nums.size() or OtherWing.owns(n):
			return _name_other(n)  # (another flight's slot, 21 and up: SHIDEN's own name and number, never the player's wing's)
		var w: Dictionary = CS["wings"].get(_wing_id, {"en": _wing_id.capitalize(), "ja": _wing_id})
		return ["%s%d" % [_wing_id.to_lower(), n], "%s-%s" % [w["en"], CS["numbers"]["en"][n - 1]], String(w["ja"]) + String(CS["numbers"]["ja"][n - 1])]
	if key == "flight":  # the whole flight by its name ("Zero, weapons free!": WeaponsOrder)
		var fw: Dictionary = CS["wings"].get(_wing_id, {"en": _wing_id.capitalize(), "ja": _wing_id})
		return [_wing_id.to_lower(), fw["en"], fw["ja"]]
	var nm: Dictionary = CS["names"].get(key, {"en": key, "ja": key})
	return [key, nm["en"], nm["ja"]]


## [file key, English, Japanese] of a slot that isn't one of the player's flight's numbers: another flight's
## machine (OtherWing 21-24, ReliefFlight 25-28, DriftAmbush 29-32), by the label that flight put on the net
## for it (CAST[slot]'s "SHIDEN-2  YAMI": "shiden2", "Shiden-2", 「シデンツー」; IN FORMATION "TAKA-5"). A slot
## nobody's labelled: the player's wing and the bare number ("Taka-21"), never an error. (Slot 22 was read as
## the 22nd of the player's wing's numbers: a script error whenever a mate screamed a breached SHIDEN pilot's name.)
func _name_other(n: int) -> Array:
	var wing := _wing_id
	var num := n
	var label := String(CAST.get(str(n), {}).get("name", "")).get_slice("  ", 0)
	var cut := label.rfind("-")
	if cut > 0 and label.substr(cut + 1).is_valid_int():
		wing = label.left(cut)
		num = int(label.substr(cut + 1))
	var w: Dictionary = CS["wings"].get(wing, {})
	var en: Array = CS["numbers"]["en"]
	var ja: Array = CS["numbers"]["ja"]
	return ["%s%d" % [wing.to_lower(), num], "%s-%s" % [String(w.get("en", wing.capitalize())), String(en[num - 1]) if num >= 1 and num <= en.size() else str(num)],
		String(w.get("ja", wing)) + (String(ja[num - 1]) if num >= 1 and num <= ja.size() else str(num))]


func _voice_key(speaker: String) -> String:
	return "me_" + _me_voice() if speaker == "ME" else speaker.to_lower()


func _clip(path: String) -> AudioStreamWAV:
	if _clips.has(path):
		return _clips[path]
	var s: AudioStreamWAV = null
	if ResourceLoader.exists(path):
		var cold := Hitch.hitchlog and not ResourceLoader.has_cached(path)
		var t0 := Hitch.t()
		s = load(path) as AudioStreamWAV
		if cold and Hitch.mission_t > 0.0:
			Hitch.note("RADIO COLD %s %.1f ms (a call clip not preloaded: loaded from disk mid-mission)" % [path, (Hitch.t() - t0) / 1000.0])
		# Joined sample by sample, so it must be plain 16-bit mono (imported uncompressed).
		if s != null and (s.format != AudioStreamWAV.FORMAT_16_BITS or s.stereo or s.mix_rate != CALL_RATE):
			push_warning("radio call clip %s is not 16-bit mono %d Hz PCM; skipped" % [path, CALL_RATE])
			s = null
	_clips[path] = s
	return s


## The clip paths a call needs: [to, from, body, (a pair's second addressee)] ("" = no such part).
func _call_paths(id: String, to_key: String) -> Array:
	var l: Dictionary = CALLS[id]
	var sp := String(l["speaker"])
	var inten := _intensity(l)
	var vk := _voice_key(sp)
	var to2_p := ""
	if to_key.begins_with("pair:"):
		to2_p = "res://audio/radio/cs/%s_%s_to_%s.wav" % [vk, _name("slot:" + to_key.substr(5).get_slice(",", 1))[0], inten]
		to_key = "slot:" + to_key.substr(5).get_slice(",", 0)
	var to_p := "res://audio/radio/cs/%s_%s_to_%s.wav" % [vk, _name(to_key)[0], inten] if to_key != "" else ""
	var from_p := ""
	if l.get("self_id", false):
		from_p = "res://audio/radio/cs/%s_%s_from_%s.wav" % [vk, _name(_resolve(String(CS["self"][sp]), sp))[0], inten]
	var body_p := "res://audio/radio/body/%s%s.wav" % [id, "_" + _me_voice() if sp == "ME" else ""]
	return [to_p, from_p, body_p, to2_p]


## Load every clip this mission's calls can use, and assemble them, so no call ever touches the disk mid-fight.
## (perf: the mission's load) The clips are loaded in the background (a Prefetch: ~250 ms of the load as one
## blocking load after another) and the usual addressing of every call is assembled a few a frame once the
## mission runs (_preload_step, ~1 ms a frame: ~0.15 s of the load), all within its first seconds; a call
## wanted before its turn is assembled there and then (_call: ~0.5 ms), as the rare fallback always was.
var _pre: Prefetch
var _pre_jobs: Array = []  # [id, addressing]: assembled by _preload_step
var _pre_i := 0


## CP's waypoint calls, "cp_op_wp_<letter>_<number>" (cp_op_wp_bravo_3: "Head to waypoint Bravo-3."): one whole
## take per letter and number, worded from data/radio_lines_operations.json "grid". {} when it isn't one.
const GRID_PRE := "cp_op_wp_"
static var _grid := {}


static func grid() -> Dictionary:
	if _grid.is_empty():
		var d = Mods.read_json("res://data/radio_lines_operations.json")
		if d is Dictionary and d.get("grid") is Dictionary:
			_grid = d["grid"]
	return _grid


static func grid_line(id: String) -> Dictionary:
	if not id.begins_with(GRID_PRE):
		return {}
	var g := grid()
	var w := id.trim_prefix(GRID_PRE).split("_")
	if g.is_empty() or w.size() != 2 or not g["letters"].has(w[0]) or not g["waypoint_numbers"].has(w[1]):
		return {}
	var l: Dictionary = g["letters"][w[0]]
	var n: Dictionary = g["numbers"][w[1]]
	return {"speaker": String(g["speaker"]), "to": "flight", "self_id": true, "intensity": String(g["intensity"]),
		"ja": "%s%s・%s。" % [g["head"]["ja"], l["ja"], n["ja"]], "en": "%s %s-%s." % [g["head"]["en"], l["en"], n["en"]]}


## The generic CP lines (data/radio_lines_operations.json) this flight's GAME OPERATION calls on: the only ones of them
## worth loading (the other 40-odd stay on disk, so every other mission loads as before).
static func _op_lines_used() -> Dictionary:
	var out := {}
	var r = SortieGen.rolls.get(Game.mission_id, {})
	if r is Dictionary and r.get("variant") is Dictionary:
		var re := RegEx.create_from_string("\"(cp_op_[a-z0-9_]+)\"")
		for m in re.search_all(JSON.stringify(r["variant"])):
			out[m.get_string(1)] = true
	return out


func _preload_calls() -> void:
	_pre = Prefetch.new()
	add_child(_pre)
	var op_used := _op_lines_used()
	for id in CALLS:
		if String(id).begins_with("cp_op_") and not op_used.has(id):
			continue
		var l: Dictionary = CALLS[id]
		var sp := String(l["speaker"])
		if String(l["to"]) == "pair":
			# (a pair call: who's in it is only known when it's made; every slot's callsign clip now,
			# so assembling it then touches no disk)
			for n in range(1, 5):
				for pp in _call_paths(id, "pair:%d,%d" % [n, 1 + n % 4]):
					if pp != "":
						_want(pp)
			continue
		var keys := [_resolve(String(l["to"]), sp, false) if l["to"] != null else ""]
		if String(l["to"]) == "leader":
			keys.append("cp")  # the fallback when the leader is gone
		for k in keys:
			for p in _call_paths(id, k):
				if p != "":
					_want(p)
		# And assemble the usual addressing soon (~0.5 ms each, ~170 KB of PCM each), so even
		# queueing a call costs nothing mid-fight; the rare fallback is built when first needed.
		_pre_jobs.append([id, keys[0]])
	for k in GLUE_N:
		_want("res://audio/radio/glue/sq_short_%d.wav" % (k + 1))
		_want("res://audio/radio/glue/bed_long_%d.wav" % (k + 1))
	if "--calltest" in " ".join(OS.get_cmdline_user_args()):
		while _pre_i < _pre_jobs.size():
			_preload_step(1.0e9)  # (the call test times the clips and assemblies as they were: all at once)


## A clip loading in the background (its first _clip() then finds it loaded).
func _want(path: String) -> void:
	if not _clips.has(path) and ResourceLoader.exists(path):
		_pre.request(path)


## A few of the calls assembled, within budget_us (update: every frame till they're all done); one whose clips
## are still loading waits for the next frame.
func _preload_step(budget_us := 700.0) -> void:
	var t0 := Time.get_ticks_usec()
	while _pre_i < _pre_jobs.size() and Time.get_ticks_usec() - t0 < budget_us:
		var j: Array = _pre_jobs[_pre_i]
		var key := "%s|%s" % [j[0], j[1]]
		if not _built.has(key):
			if budget_us < 1.0e8:
				for p in _call_paths(j[0], j[1]):
					if p != "" and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
						return
			_built[key] = _assemble(j[0], j[1])
		_pre_i += 1
	if _pre_i >= _pre_jobs.size():
		_pre_jobs.clear()
		_pre_i = 0


## A story mission whose lead will change hands: assemble the calls to the next leader now too
## (so nothing touches the disk when it happens).
func preload_leader(slot: int) -> void:
	if slot == leader_slot:
		return
	var keep := leader_slot
	leader_slot = slot
	_preload_calls()
	leader_slot = keep


## --radiolog: which clips a call is assembled from right now ("cs/02_hayate4_to_urgent.wav + body/exposure.wav"),
## and any it falls back without ("MISSING cs/...": the callsign is left out of the audio and the subtitle).
func _call_report(id: String) -> String:
	var l: Dictionary = CALLS[id]
	var sp := String(l["speaker"])
	var to_key := _resolve(String(l["to"]), sp) if l["to"] != null else ""
	var out := []
	var cp := _call_paths(id, to_key)
	for p in [cp[0], cp[3], cp[1], cp[2]]:  # (in the order they're joined: a pair's second name after the first)
		if p != "":
			out.append(("" if _clip(p) != null else "MISSING ") + String(p).trim_prefix("res://audio/radio/"))
	return " + ".join(out)


## [stream or null, bilingual subtitle] for a call, as addressed right now (cached).
func _call(id: String) -> Array:
	var l: Dictionary = CALLS[id]
	var sp := String(l["speaker"])
	var to_key := _resolve(String(l["to"]), sp) if l["to"] != null else ""
	var key := "%s|%s" % [id, to_key]
	if not _built.has(key):
		_built[key] = _assemble(id, to_key)
	return _built[key]


func _assemble(id: String, to_key: String) -> Array:
	var l: Dictionary = CALLS[id]
	var sp := String(l["speaker"])
	var inten := _intensity(l)
	var paths := _call_paths(id, to_key)
	var to_c: AudioStreamWAV = _clip(paths[0]) if paths[0] != "" else null
	var from_c: AudioStreamWAV = _clip(paths[1]) if paths[1] != "" else null
	var body_c: AudioStreamWAV = _clip(paths[2])
	var to2_c: AudioStreamWAV = _clip(paths[3]) if paths.size() > 3 and paths[3] != "" else null
	if to_c != null and to2_c == null and to_key.begins_with("pair:"):
		to_key = "slot:" + to_key.substr(5).get_slice(",", 0)  # (the second name's clip missing: the first alone)
	elif to_c == null and to2_c != null:
		to_c = to2_c  # (the first missing: the second alone)
		to2_c = null
		to_key = "slot:" + to_key.substr(5).get_slice(",", 1)
	# The subtitle from the templates, naming only the parts actually voiced.
	var to_n: Array = _name(to_key) if to_c != null else []
	var from_n: Array = _name(_resolve(String(CS["self"][sp]), sp)) if from_c != null else []
	var tpl := "to_from" if to_n and from_n else ("to" if to_n else ("from" if from_n else ""))
	var ja := String(l["ja"])
	var en := String(l["en"])
	if tpl != "":
		var to_en: String = to_n[1] if to_n else ""
		if inten == "scream":
			to_en = to_en.to_upper()
		if tpl == "to":  # "Zero-4, you're hit!" (but "Zero-4, I'm..." and shouted "NO!" keep their capitals)
			var w := en.get_slice(" ", 0)
			if w != w.to_upper() and not (w == "I" or w.begins_with("I'")) and not w.rstrip(".,!?-").to_lower() in KEEP_CAP:
				en = en.left(1).to_lower() + en.substr(1)
		ja = String(CS["templates"][tpl]["ja"]).format({"to": to_n[2] if to_n else "", "from": from_n[2] if from_n else "", "body": ja})
		en = String(CS["templates"][tpl]["en"]).format({"to": to_en, "from": from_n[1] if from_n else "", "body": en})
		en = en.left(1).to_upper() + en.substr(1)
	var text := "%s\n%s" % [ja, en]
	if body_c == null:
		return [null, text]  # not recorded yet: the old full take (if any) plays instead
	# Calm: a soft squelch breath at the comma, open channel at the full stop. Urgent and
	# screamed: no glue, the parts' bed pads overlap (one held key, one lungful of air).
	var g := absi(id.hash()) % GLUE_N + 1
	var tight: int = TIGHT.get(inten, XFADE)
	var parts: Array = []  # [clip, samples it overlaps what's before it]
	if to_c != null:
		parts.append([to_c, 0])
		if to2_c != null:
			# (a pair: the second name straight after the first, the way the first runs into a body)
			if inten == "calm":
				parts.append([_clip("res://audio/radio/glue/sq_short_%d.wav" % g), XFADE])
			parts.append([to2_c, XFADE if inten == "calm" else tight])
	if from_c != null:
		if not parts.is_empty():
			if inten == "calm":
				parts.append([_clip("res://audio/radio/glue/sq_short_%d.wav" % g), XFADE])
			parts.append([from_c, XFADE if inten == "calm" else tight])
		else:
			parts.append([from_c, 0])
	if not parts.is_empty() and inten == "calm":
		parts.append([_clip("res://audio/radio/glue/bed_long_%d.wav" % g), XFADE])
	parts.append([body_c, XFADE if inten == "calm" or parts.is_empty() else tight])
	return [_join(parts), text]


## Overlap at a glue-less join: the outgoing part's 30 ms bed tail over the incoming part's
## 25 ms bed lead-in (40 ms); a scream overlaps further, into the voice's own fading tail
## (75 ms), so the scream runs on into the next word (Gemini QC).
const TIGHT := {"urgent": 960, "scream": 1800}


## Glue 16-bit mono clips into one stream, with an equal-power crossfade at every join.
## Native copies plus a few hundred samples of arithmetic per join: well under a millisecond.
func _join(parts: Array) -> AudioStreamWAV:
	var out := PackedByteArray()
	for pr in parts:
		var p: AudioStreamWAV = pr[0]
		if p == null:
			continue
		var d := p.data
		if out.is_empty():
			out = d.duplicate()
			continue
		var n := mini(maxi(int(pr[1]), 32), mini(out.size(), d.size()) / 2)
		var base := out.size() - n * 2
		for i in n:
			var w := (float(i) + 0.5) / n * PI * 0.5
			var v := float(out.decode_s16(base + i * 2)) * cos(w) + float(d.decode_s16(i * 2)) * sin(w)
			out.encode_s16(base + i * 2, clampi(int(v), -32768, 32767))
		out.append_array(d.slice(n * 2))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = CALL_RATE
	s.stereo = false
	PilotVoice.fill(s, out)  # (a line waits for it: _filled)
	return s


## --calltest[=DIR]: assemble every call for a few player setups, print the subtitles (one in
## all three subtitle modes), time each assembly, write sample WAVs to DIR, then put a few
## calls on the air.
func _calltest(dir: String) -> void:
	var samples := ["exposure", "latched", "descend_now", "me_copy", "hit_02", "op_fuel_01", "ku_intro", "react_panic_01", "me_rtb", "soundoff4", "ammo_low", "down_four_b", "op_ammo_02", "downed_02", "me_hit", "weapons_free_01", "weapons_free_me", "st_sj_cp_window", "st_sj_cp_bombs_good"]
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	LogBatch.out("CALLTEST clips preloaded at mission start: %d in %.1f ms" % [_clips.size(), _preload_us / 1000.0])
	for setup in [[4, "hero"], [2, "deep"], [4, "bright"], [3, "cool"]]:
		_test_slot = setup[0]
		_test_voice = setup[1]
		_built.clear()
		LogBatch.out("CALLTEST player slot %d, voice %s, wing %s" % [setup[0], setup[1], _wing_id])
		for id in CALLS:
			if CALLS[id]["speaker"] != "ME" and setup[1] != "hero":
				continue  # the others don't change with your voice
			var c: Array = _call(id)  # (loads any clip this setup didn't preload)
			while not PilotVoice.ready(c[0]):
				OS.delay_msec(1)
			var us := Time.get_ticks_usec()
			_assemble(id, _resolve(String(CALLS[id]["to"]), String(CALLS[id]["speaker"])))
			us = Time.get_ticks_usec() - us  # the assembly alone, as at mission start
			var secs := (c[0] as AudioStream).get_length() if c[0] != null else 0.0
			LogBatch.out("  %-16s %-3s %5.2f s %5d us  %s" % [id, CALLS[id]["speaker"], secs, us, String(c[1]).replace("\n", "  |  ")])
			if dir != "" and c[0] != null and id in samples:
				(c[0] as AudioStreamWAV).save_to_wav(dir.path_join("call_%s_s%d_%s.wav" % [id, setup[0], setup[1]]))
	var sub0 := Game.subs
	var probe: String = _call("exposure")[1]
	for m in Game.SUB_MODES:
		Game.subs = m
		LogBatch.out("  subs=%s: %s" % [m, Game.subtitle(probe).replace("\n", "  |  ")])
	Game.subs = sub0
	_test_slot = 0
	_test_voice = ""
	_built.clear()
	for id in ["exposure", "hit_02", "me_copy"]:
		event(id, true)
