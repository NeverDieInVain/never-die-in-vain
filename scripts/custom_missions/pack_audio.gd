extends RefCounted
## A mission pack's own audio (suggestions list item 48, docs/MODDING.md "Mission packs"): an event may name a file in its
## pack's folder, data/custom_missions/<mod_id>/audio/<file>.ogg / .mp3 / .wav (the mod's ZIP or folder is mounted at res://).
## PLAY MUSIC names one (story_events.gd "music"), CP SAYS WITH OWN CLIP is ["packsay", speaker, caption(, clip)] and a sound cue
## is ["sound", clip(, place or [x, z](, dB))]. A file that isn't there (the mission was shared without its mod) or won't
## read: the caption alone, no sound, never an error: one log line per file.
## A mission maker's own sounds and speakers, without a pack: own_radio.gd ("@<speaker>", "own:<sound>").

const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")
const ROOT := "res://data/custom_missions/"
const EXTS := ["ogg", "mp3", "wav"]
const MAX_CUES := 6  # simultaneous sound cues; one more takes the oldest's place
const CAPTION_MAX := 200
const BUS := "World"

static var _cache := {}  # path -> AudioStream, or null for a file that couldn't be had
static var _live: Array = []  # the sound cues playing


## A path a mission may name: res://data/custom_missions/<mod id>/audio/<file>.<ogg|mp3|wav>, nothing else.
static func valid_path(v) -> bool:
	if not v is String:
		return false
	var p := String(v)
	if not p.begins_with(ROOT) or p.length() > 200 or p.contains("..") or p.contains("\\"):
		return false
	var parts: PackedStringArray = p.trim_prefix(ROOT).split("/")
	if parts.size() < 3 or parts[1] != "audio" or parts[0] == "" or parts[parts.size() - 1] == "":
		return false
	return p.get_extension().to_lower() in EXTS


## The pack's audio the active mods carry: [[path, "NAME"], ...] for the builder's pickers.
static func files() -> Array:
	var out := []
	for mod in Mods.active:
		var dir := ROOT + String(mod.id) + "/audio"
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var names: PackedStringArray = DirAccess.get_files_at(dir)
		names.sort()
		for f in names:
			if f.get_extension().to_lower() in EXTS:
				out.append([dir + "/" + f, "%s: %s" % [String(mod.id).to_upper(), f.get_basename().to_upper()]])
	return out


## The stream at a pack path, or null (the log says why, once).
static func stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if not valid_path(path):
		LogBatch.out("PACKAUDIO %s: not a pack audio path" % path)
	elif not FileAccess.file_exists(path):
		LogBatch.out("PACKAUDIO %s: no such file (the mission is played without its mod?): caption only" % path)
	else:
		s = Mods.RawLoader.make(path)
		if s != null:
			if s is AudioStreamWAV:
				(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
			elif "loop" in s:
				s.loop = false
			LogBatch.out("PACKAUDIO %s: loaded, %.1f s" % [path, s.get_length()])
	_cache[path] = s
	return s


## ["packsay", speaker, caption(, clip(, urgent))]: on the radio channel (the radio filter, subtitles, the radio wheel and
## radio silence settings all as the game's own lines'); no clip or one that can't be had: the caption alone.
static func say(story, c: Array) -> void:
	var radio = story.radio
	if radio == null or c.size() < 3:
		return
	var speaker := String(c[1]).strip_edges()
	var caption := OwnRadio.clean(String(c[2]), CAPTION_MAX)
	if speaker == "":
		speaker = "CP"
	if caption == "":
		return
	if speaker.to_upper() == "CP":
		speaker = "CP"
	elif speaker.begins_with("@"):
		speaker = OwnRadio.speaker(radio, speaker)
	else:
		speaker = OwnRadio.clean(speaker, 12)
		# (another voice: its own name on the subtitle, CP's colour and picture; not a wing slot, so RADIO SILENCE's "others" covers it)
		speaker = "PK:" + speaker.to_upper().left(12)
		if not Radio.CAST.has(speaker):
			Radio.CAST[speaker] = {"name": speaker.substr(3), "col": Radio.SPEAKERS["CP"]["col"], "portrait": "CP"}
	var clip: AudioStream = null
	var own := OwnRadio.sound_of(c)
	_n += 1
	var id := "st_pack_%d" % _n
	if own != "":
		clip = OwnRadio.stream(own)
		radio.LOUD[id] = [OwnRadio.gain(own), false]
		if clip != null and speaker == "CP":
			OwnRadio._cp_mic(radio)
	elif c.size() > 3 and String(c[3]) != "":
		clip = stream(String(c[3]))
	radio.commands[id] = true  # (the maker's own words: they wait their turn, however long the line before them is)
	var urgent := c.size() > 4 and bool(c[4])
	radio.say(id, speaker, caption, urgent, true, clip)
	LogBatch.out("PACKAUDIO say %s: %s (%s, %s)" % [id, speaker, "own clip" if clip != null else "caption only", caption.left(40)])


static var _n := 0


## ["sound", clip(, place or [x, z](, dB))]: 2D with no place, else a 3D sound at that point. Over MAX_CUES the oldest stops.
static func sound(story, c: Array) -> void:
	if c.size() < 2:
		return
	var st := stream(String(c[1]))
	if st == null:
		return
	_live = _live.filter(func(p): return is_instance_valid(p))
	while _live.size() >= MAX_CUES:
		var old = _live.pop_front()
		old.stop()
		old.queue_free()
	var db := clampf(float(c[3]), -40.0, 12.0) if c.size() > 3 else 0.0
	var at = c[2] if c.size() > 2 else ""
	var p: Node
	if at is Array and at.size() >= 2 or (at is String and at != ""):
		var v: Vector3 = Vector3(float(at[0]), 0.0, float(at[1])) if at is Array else story.pt(at)
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = st
		p3.bus = BUS
		p3.volume_db = db
		p3.unit_size = 60.0
		p3.max_distance = 3000.0
		p3.finished.connect(p3.queue_free)
		story.m.add_child(p3)
		p3.global_position = v
		p3.play()
		p = p3
		LogBatch.out("PACKAUDIO sound %s at %s (3D, bus %s)" % [String(c[1]).get_file(), str(v), BUS])
	else:
		var p2 := AudioStreamPlayer.new()
		p2.stream = st
		p2.bus = BUS
		p2.volume_db = db
		p2.finished.connect(p2.queue_free)
		story.m.add_child(p2)
		p2.play()
		p = p2
		LogBatch.out("PACKAUDIO sound %s (2D, bus %s)" % [String(c[1]).get_file(), BUS])
	_live.append(p)
