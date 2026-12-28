class_name VoiceMute
## THE v4 ASSESSMENT MUTE (the Developer 2026-11-19: "cull them, so their voices will be blank for now. I cant
## assess acting when its a constant mix of both v3 and v4"). In a sortie / multiplayer mission (not a story
## mission), every voice not recorded on eleven_v4 plays no audio: its line still goes out (the subtitle, the
## timing, everything keyed on it), only the sound is gone. Nothing is deleted.
## Which voices are v4: data/voice_sheets.json (each sheet's settings.model, its "speakers"; a generated pilot's
## voice is the "pool:<voice key>" sheet). Switch: data/voice_mute.json "enabled" (false: the v3 voices are back).
## Used by Radio._stream_of (every on-air and over-the-top line) and ArmyNet (its pools: only v4 speakers' takes).

static var _loaded := false
static var _enabled := false
static var _v4 := {}  # speaker code / "pool:<key>" -> true: recorded on eleven_v4
static var _net_sp := {}  # an army net take id -> its speaker (data/radio_lines_armynet.json, radio_lines.json an_*)
static var _active_for := ""  # the mission id the last active() answer was for
static var _active := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg = Mods.read_json("res://data/voice_mute.json") if FileAccess.file_exists("res://data/voice_mute.json") else null
	_enabled = cfg is Dictionary and bool(cfg.get("enabled", false))
	if not _enabled:
		return
	var vs = Mods.read_json("res://data/voice_sheets.json")
	if vs is Dictionary:
		var sheets: Dictionary = vs.get("sheets", {})
		for k in sheets:
			var sh: Dictionary = sheets[k]
			if String(sh.get("settings", {}).get("model", "")) != "eleven_v4":
				continue
			if String(k).begins_with("pool:"):
				_v4[String(k)] = true
			for sp in sh.get("speakers", []):
				_v4[String(sp)] = true


## Is the mute on for the mission being flown? A sortie / multiplayer mission only: a story mission (its data
## names a "story", Radio._preload_takes' test), training, a tutorial and the intro keep every voice.
static func active() -> bool:
	_load()
	if not _enabled:
		return false
	var mid := String(Game.mission_id)
	if mid == _active_for:
		return _active
	_active_for = mid
	var mpath := "res://data/missions/%s.json" % mid
	_active = FileAccess.file_exists(mpath) and not FileAccess.get_file_as_string(mpath).contains("\"story\"") \
		and not mid.begins_with("training") and not mid.begins_with("tutorial") and not mid.begins_with("intro")
	return _active


## Is this radio speaker's voice silent right now (active() and not a v4 voice)?
static func muted(speaker: String) -> bool:
	if not active():
		return false
	if speaker.begins_with("PK:"):
		return false  # (a mission pack's own voice: the pack's recording, never the game's v3 / v4 sheets)
	if speaker == "ME":  # your own pilot, in the voice you chose (the ME_<voice> sheets)
		return not _v4.has("ME_" + Pilots.flying_voice())
	if speaker.length() == 2 and speaker.is_valid_int() and not PilotGen.covers(speaker) and PilotGen.flying(int(speaker)).has("zero"):
		return false  # (a recruited Zero wing pilot in her own slot (PilotGen.zero_flies): her own takes, v3 as recorded. The Developer
		# 2026-12-22, on giving them v4 sortie voices: "can you just allow their old lines". A line she has no take of stays a subtitle.)
	var key := ""
	if PilotGen.covers(speaker):  # a generated wingmate: their pool voice
		key = String(PilotGen.member_for_slot(int(speaker)).get("voice", ""))
	elif Radio.CAST.has(speaker) and Radio.CAST[speaker] is Dictionary and Radio.CAST[speaker].has("voice"):
		key = String(Radio.CAST[speaker]["voice"])  # the other flights' generated pilots (OtherWing, ReliefFlight, DriftAmbush)
	if key != "":
		return not _v4.has("pool:" + key)
	return not _v4.has(speaker)


## Would this story speaker be heard in a sortie (the mute off, or recorded on v4)? Not tied to the mission being
## flown (active()): asked before one starts, e.g. PilotGen._playtest_wing choosing whether a Zero pilot flies.
static func heard_in_sorties(speaker: String) -> bool:
	_load()
	return not _enabled or _v4.has(speaker)


## Army net takes (ArmyNet pools) that may still play: all of them when the mute's off; else only an_* takes
## a v4 speaker recorded (fn_ fleet, cv_ civilians, death_ screams and the rest stay silent).
static func net_filter(ids: Array) -> Array:
	if not active():
		return ids
	if _net_sp.is_empty():
		for f in ["res://data/radio_lines_armynet.json", "res://data/radio_lines.json"]:
			var d = Mods.read_json(f)
			if d is Dictionary:
				var lines: Dictionary = d.get("lines", {})
				for id in lines:
					if String(id).begins_with("an_") and lines[id] is Dictionary and not _net_sp.has(id):
						_net_sp[id] = String(lines[id].get("speaker", ""))
	return ids.filter(func(x): return String(x).begins_with("an_") and _v4.has(String(_net_sp.get(String(x), ""))))
