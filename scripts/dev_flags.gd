class_name DevFlags
extends CanvasLayer
## VOICE-LINE FLAGS (docs/dev_flags.md): flag the voice line(s) on the air (or that ended in the
## last LATE_MS) as weak. Each flag appends ONE JSON object to user://dev_flags.jsonl
## (%APPDATA%\Godot\app_userdata\NDIV\dev_flags.jsonl): the line ids, speakers, ElevenLabs voices,
## the files actually played (a call: its callsign clip and body; a generated pilot: their bank
## and clips), the subtitle (ja/en), where it played, the mission / beat / lounge area, game and
## wall-clock time, the build. tools/dev_flags_report.py summarises the log.
##
## Flagging: Delete opens the BUG NOTE window (scripts/bug_note.gd), which captures the lines on
## the air at the press and has a FLAG THIS VOICE LINE box (+ a reason); SAVE writes the flag (with
## the note) here. That works in every build, exports included (a friend's flags land in their own
## user://dev_flags.jsonl and in the bug note). The quick key, dev runs only: Shift+Delete flags
## straight away with a reason: press it again within REASON_S to cycle VOICE -> LINE -> TIMING ->
## MIX; it's written when you stop.
##
## The hooks record in every build (cheap: one array append per voice line; the "still audible"
## check runs at 10 Hz); --no-devflags turns them off (every hook is one static bool test then).
## The quick key: on when the game isn't an exported build (no "template" feature: the Developer
## runs the project folder with the Godot binary) or with --devflags.
##
## Hooks (where a voice starts): DevFlags.note(where, id, player, info) or DevFlags.radio(...)
## (scripts/radio.gd), DevFlags.gen_take(...) (scripts/pilot_radio.gd: a generated pilot's take).
##
## TEST: --devflags-test=radio|briefing|off (scripts/dev_flags_test.gd) writes
## user://test_dev_flags.jsonl, never the real log, and prints DEVFLAGS TEST <mode>: PASS/FAIL.

const LATE_MS := 3000  # a press this long after a line ended still catches it
const KEEP_MS := 30000  # how long a noted line is remembered
const REASONS := ["VOICE", "LINE", "TIMING", "MIX"]
const REASON_S := 2.0
const TOAST_S := 2.2
const AMBER := Color(1.0, 0.68, 0.2)

static var on := false  # the hooks record (every build unless --no-devflags)
static var quick := false  # the Shift+Delete quick key (dev runs, --devflags)
static var log_path := "user://dev_flags.jsonl"
static var _recent: Array = []  # {where, id, player (WeakRef), stream, t0, seen, len, info}
static var _gen := {}  # stream instance id -> a generated pilot's take: {voice_key, voice, lid, clips}
static var _data := {}  # lazily loaded lookups (only when a flag is written)
static var node: DevFlags

var flags_written := 0
var _toast: Label
var _panel: PanelContainer
var _toast_t := 0.0
var _click: AudioStreamPlayer
var _pending := {}  # a Shift+Delete flag waiting for its reason
var _pending_t := 0.0
var _seen_t := 0.0


## Called once by Game._ready. Adds the key's node when the flag is on (or a test needs it).
static func setup(parent: Node) -> void:
	var args := OS.get_cmdline_user_args()
	on = true
	quick = not OS.has_feature("template") or "--devflags" in args
	if "--no-devflags" in args:
		on = false
		quick = false
	var test := ""
	var own_log := false
	for a in args:
		if a.begins_with("--devflags-test="):
			test = a.substr(16)
		elif a.begins_with("--devflags-log="):
			log_path = a.substr(15)
			own_log = true
	if (test != "" or Game.automated() or Crash.testing) and not own_log:
		log_path = Crash.test_path("test_dev_flags.jsonl")  # (tests never write the Developer's log)
	if on or test != "":
		node = DevFlags.new()
		parent.add_child(node)
	if test != "":
		var t: Node = load("res://scripts/dev_flags_test.gd").new()
		t.set("mode", test)
		parent.add_child(t)
	if quick and not Game.automated():
		LogBatch.out("DEVFLAGS on: Delete (BUG NOTE: tick FLAG THIS VOICE LINE) or Shift+Delete flags the voice line on the air -> %s" % ProjectSettings.globalize_path(log_path))


# ---- hooks (cheap when off) ----

## A voice line started on `player` (an AudioStreamPlayer, or null for a subtitle-only line).
## info (optional): speaker, speaker_name, voice, files, ja, en, subtitle, len.
static func note(where: String, id: String, player: Node, info := {}) -> void:
	if not on:
		return
	var now := Time.get_ticks_msec()
	var st: AudioStream = player.get("stream") if player != null else null
	var len := float(info.get("len", st.get_length() if st != null else 0.0))
	if player != null and float(player.get("pitch_scale")) > 0.0:
		len /= float(player.get("pitch_scale"))
	if len <= 0.0:
		len = 2.5 + String(info.get("subtitle", "")).length() * 0.05  # (no audio: about its reading time)
	_recent.append({"where": where, "id": id, "player": weakref(player) if player != null else null, "stream": st,
		"t0": now, "seen": now, "len": len, "info": info, "game_t": _game_t()})
	while _recent.size() > 40 or (not _recent.is_empty() and now - int(_recent[0]["t0"]) > KEEP_MS + int(float(_recent[0]["len"]) * 1000.0)):
		_recent.pop_front()


## Radio.gd: a line went on the air (`line`: Radio's [id, speaker, subtitle, t, story, stream, urgent]).
static func radio(r: Radio, line: Array, player: AudioStreamPlayer, how := "radio") -> void:
	if not on:
		return
	var id := String(line[0])
	var sp := String(line[1])
	var info := {"speaker": sp, "speaker_name": String(Radio.speaker_info(sp).get("name", sp)), "subtitle": String(line[2])}
	var st = line[5] if line.size() > 5 else null
	if st != null and _gen.has(st.get_instance_id()):
		var g: Dictionary = _gen[st.get_instance_id()]
		info["generated"] = g
		info["voice"] = g["voice"]
		info["files"] = (g["clips"] as Array).map(func(c): return "%s%s.wav#%s" % [PilotVoice.DIR, c[0], c[1]])
	elif st != null and r.CALLS.has(id):
		var l: Dictionary = r.CALLS[id]
		var to_key := r._resolve(String(l["to"]), sp) if l["to"] != null else ""
		info["files"] = r._call_paths(id, to_key).filter(func(p): return p != "" and ResourceLoader.exists(p))
		info["assembled"] = true
	elif player != null and player.stream != null:
		info["files"] = [player.stream.resource_path]
	note(how, id, player, info)


## PilotRadio.build: remember which bank clips a generated pilot's assembled stream is made of.
static func gen_take(s: AudioStream, voice_key: String, lid: String, parts: Array) -> void:
	if not on or s == null:
		return
	if _gen.size() > 64:
		_gen.clear()
	var vd := PilotGen.voice_def(voice_key)
	_gen[s.get_instance_id()] = {"voice_key": voice_key, "voice": String(vd.get("name", voice_key)), "lid": lid,
		"clips": parts.map(func(p): return [String(p[0]), String(p[1])])}


static func _game_t() -> float:
	var r = Game.radio
	return float(r.t) if r != null and is_instance_valid(r) else -1.0


# ---- the key ----

func _ready() -> void:
	layer = 125
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.04, 0.78)
	sb.border_color = AMBER
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	_toast = Label.new()
	_toast.add_theme_font_override("font", Game.font)
	_toast.add_theme_font_size_override("font_size", 14)
	_toast.add_theme_color_override("font_color", AMBER)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_toast)
	_click = AudioStreamPlayer.new()
	_click.bus = Game.sfx_bus()
	_click.stream = _make_click()
	_click.volume_db = -14.0
	add_child(_click)


func _process(dt: float) -> void:
	if not on:
		return
	_seen_t -= dt
	if _seen_t <= 0.0 and not _recent.is_empty():
		_seen_t = 0.1  # (10 Hz is plenty for "when did it stop")
		var now := Time.get_ticks_msec()
		for rec in _recent:
			var w = rec["player"]
			var p = w.get_ref() if w != null else null
			if p != null and p.playing and p.stream == rec["stream"]:
				rec["seen"] = now
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			_panel.visible = false
	if not _pending.is_empty():
		_pending_t -= dt
		if _pending_t <= 0.0:
			_commit_pending()


## Shift+Delete, the quick key (dev runs). Plain Delete is the BUG NOTE's (scripts/bug_note.gd).
func _input(e: InputEvent) -> void:
	if not on or not quick or not (e is InputEventKey):
		return
	var k := e as InputEventKey
	if not k.pressed or k.echo or not k.shift_pressed:
		return
	if k.physical_keycode != KEY_DELETE and k.keycode != KEY_DELETE:
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return  # (typing: Delete deletes)
	get_viewport().set_input_as_handled()
	if not _pending.is_empty():
		var i := (REASONS.find(_pending["reason"]) + 1) % REASONS.size()
		_pending["reason"] = REASONS[i]
		_pending_t = REASON_S
		_show(_pending)
		_click.play()
		return
	_pending = capture("VOICE")
	_pending_t = REASON_S
	_show(_pending)
	_click.play()


func _commit_pending() -> void:
	var p := _pending
	_pending = {}
	write(p)
	_show(p, true)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE) and not _pending.is_empty():
		var p := _pending
		_pending = {}
		write(p)


## What's on the air now (or ended within LATE_MS), with the context: one log entry.
func capture(reason: String) -> Dictionary:
	var now := Time.get_ticks_msec()
	var lines: Array = []
	for rec in _recent:
		var w = rec["player"]
		var p = w.get_ref() if w != null else null
		var audible: bool = p != null and p.playing and p.stream == rec["stream"]
		var end_ms: int = int(rec["seen"]) if w != null else int(rec["t0"]) + int(float(rec["len"]) * 1000.0)
		if not audible and w == null and now < end_ms:
			audible = true  # (a subtitle-only line, still up)
		if not audible and now - end_ms > LATE_MS:
			continue
		lines.append(_describe(rec, audible, now, end_ms))
	lines.reverse()  # (newest first: most likely the one meant)
	var e := {
		"wall": Time.get_datetime_string_from_system(false, true),
		"unix": snappedf(Time.get_unix_time_from_system(), 0.001),
		"session_s": snappedf(now / 1000.0, 0.01),
		"build": Version.full(),
		"commit": Version.build(),
		"reason": reason,
		"no_line": lines.is_empty(),
		"lines": lines,
		"context": _context(),
	}
	return e


func _describe(rec: Dictionary, audible: bool, now: int, end_ms: int) -> Dictionary:
	var info: Dictionary = rec["info"]
	var id := String(rec["id"])
	var d := _lookup(id, String(rec["where"]))
	var sp := String(info.get("speaker", d.get("speaker", "")))
	var out := {
		"id": id,
		"where": rec["where"],
		"speaker": sp,
		"speaker_name": String(info.get("speaker_name", d.get("name", sp))),
		"voice": String(info.get("voice", _voice_of(sp, id))),
		"files": info.get("files", [rec["stream"].resource_path] if rec["stream"] != null and rec["stream"].resource_path != "" else []),
		"ja": String(info.get("ja", d.get("ja", ""))),
		"en": String(info.get("en", d.get("en", ""))),
		"subtitle": String(info.get("subtitle", "")),
		"audible": audible,
		"started_s_ago": snappedf((now - int(rec["t0"])) / 1000.0, 0.01),
		"ended_s_ago": 0.0 if audible else snappedf((now - end_ms) / 1000.0, 0.01),
		"clip_s": snappedf(float(rec["len"]), 0.01),
		"game_t": snappedf(float(rec["game_t"]), 0.01),
	}
	if info.has("generated"):
		out["generated"] = info["generated"]
		var gl: Dictionary = PilotGen.pool().get("lines", {}).get(String(info["generated"]["lid"]), {})
		if out["en"] == "":
			out["en"] = String(gl.get("en", ""))
			out["ja"] = String(gl.get("ja", ""))
	for k in ["assembled", "note"]:
		if info.has(k):
			out[k] = info[k]
	return out


func _context() -> Dictionary:
	var c := {"mission": Game.mission_id, "paused": get_tree().paused}
	var cs := get_tree().current_scene
	if cs != null:
		c["scene"] = cs.scene_file_path
		var rm = cs.get("room")  # (the iso base: the room you're in, its own name: "briefing_v2", "rec" ...)
		if rm is Object and rm.get("data") is Dictionary:
			c["room"] = String(rm.get("data").get("name", ""))
		for k in ["area", "phase", "mission_t"]:
			var v = cs.get(k)
			if v is String or v is int:
				c[k] = v
			elif v is float:
				c[k] = snappedf(v, 0.01)
		var story = cs.get("story")
		if story is Object and is_instance_valid(story):
			c["beat"] = String((story.get("beat") as Dictionary).get("id", "")) if story.get("beat") is Dictionary else ""
			c["beat_t"] = snappedf(float(story.get("beat_t")), 0.01)
	var r = Game.radio
	if r != null and is_instance_valid(r):
		c["radio_t"] = snappedf(float(r.t), 0.01)
		if not (r.current as Array).is_empty():
			c["radio_current"] = String(r.current[0])
	if Game.debug_flight:
		c["debug_flight"] = true
	return c


# ---- lookups (only when a flag is written) ----

func _load_data() -> void:
	if not _data.is_empty():
		return
	var radio: Dictionary = _json("res://data/radio_lines.json")
	var lines: Dictionary = (radio.get("lines", {}) as Dictionary).duplicate()
	for f in Radio.EXTRA_LINES:
		lines.merge(_json(f).get("lines", {}))
	_data["radio"] = lines
	_data["speakers"] = radio.get("speakers", {})
	_data["persona_voices"] = radio.get("callsigns", {}).get("persona_voices", {})
	var brief := {}
	var bj := _json("res://data/briefing_lines.json")
	for l in bj.get("lines", []):
		brief[String(l["id"])] = l
	_data["briefing"] = brief
	var pa := {}
	for l in _json("res://data/pa_lines.json").get("lines", []):
		pa[String(l["id"])] = l
	_data["pa"] = pa


func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## {speaker, name, ja, en} for a line id from the data files (a take's suffix, e.g. a player
## voice "_hero" or a numbered take "1", stripped if the whole id isn't found).
func _lookup(id: String, where: String) -> Dictionary:
	_load_data()
	var tables := ["briefing", "pa", "radio"] if where in ["briefing", "lounge_briefing", "pa", "funeral"] else ["radio", "briefing", "pa"]
	var key := id.get_file().get_basename() if id.contains("/") else id
	var keys := [key]
	if key.contains("_"):
		keys.append(key.substr(0, key.rfind("_")))
	var k2 := key
	while k2.length() > 1 and k2.right(1).is_valid_int():
		k2 = k2.left(k2.length() - 1)
	keys.append(k2)
	for k in keys:
		for tb in tables:
			var tab: Dictionary = _data[tb]
			if tab.has(k):
				var l: Dictionary = tab[k]
				var sp := String(l.get("speaker", "" if tb == "radio" else "KU"))
				var nm := String((_data["speakers"] as Dictionary).get(sp, {}).get("name", sp))
				return {"speaker": sp, "name": nm, "ja": String(l.get("ja", "")), "en": String(l.get("en", ""))}
	return {}


## The ElevenLabs voice for a speaker (radio_lines.json speakers; the player's by their voice).
func _voice_of(sp: String, id: String) -> String:
	_load_data()
	if sp == "":
		return ""
	var g := PilotGen.member_for_slot(int(sp)) if sp.length() == 2 and sp.is_valid_int() else {}
	if not g.is_empty():
		return String(PilotGen.voice_def(String(g.get("voice", ""))).get("name", g.get("voice", "")))
	var v = (_data["speakers"] as Dictionary).get(sp, {}).get("voice", "")
	if v is Dictionary:  # the player: their chosen voice, or a story persona's
		var key := Pilots.flying_voice()
		for k in v:
			if id.ends_with("_" + String(k)):
				key = String(k)
		if v.has(key):
			return String(v[key])
		return String(_data["persona_voices"].get(key, key))
	return String(v)


# ---- output ----

func write(e: Dictionary) -> void:
	var f: FileAccess
	if FileAccess.file_exists(log_path):
		f = FileAccess.open(log_path, FileAccess.READ_WRITE)
		if f:
			f.seek_end()
	else:
		f = FileAccess.open(log_path, FileAccess.WRITE)
	if f == null:
		push_warning("DEVFLAGS can't write %s" % log_path)
		return
	f.store_line(JSON.stringify(e))
	f.close()
	flags_written += 1
	LogBatch.out("DEVFLAGS flagged %s%s -> %s" % [", ".join(e["lines"].map(func(l): return String(l["id"]))) if not e["no_line"] else "(no line)",
		" [%s]" % e["reason"] if e["reason"] != "" else "", ProjectSettings.globalize_path(log_path)])


func _show(e: Dictionary, done := false) -> void:
	var t := "FLAGGED: "
	if e["no_line"]:
		t += "(no line on the air)"
	else:
		var l: Dictionary = e["lines"][0]
		var sub := String(l["subtitle"]) if String(l["subtitle"]) != "" else String(l["en"])
		sub = sub.get_slice("\n", sub.get_slice_count("\n") - 1)  # (the English half of a both-languages subtitle)
		var words := sub.split(" ", false)
		var first := " ".join(words.slice(0, 7)) + (" ..." if words.size() > 7 else "")
		t += "%s — %s" % [l["speaker_name"], first]
		if e["lines"].size() > 1:
			t += "  (+%d)" % (e["lines"].size() - 1)
	if e["reason"] != "":
		t += "   [%s]" % e["reason"] + ("" if done else "  Shift+Del: change")
	_toast.text = t
	_panel.visible = true
	_panel.reset_size()
	_panel.position = Vector2((get_viewport().get_visible_rect().size.x - _panel.get_combined_minimum_size().x) * 0.5, 6.0)
	_toast_t = TOAST_S if e["reason"] == "" or done else REASON_S + 0.2


## A soft tick (no asset): a 25 ms decaying click.
static func _make_click() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.025)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		var x := float(i) / rate
		var v := sin(TAU * 1900.0 * x) * exp(-x * 260.0) * 0.5
		d.encode_s16(i * 2, int(v * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = d
	return s
