class_name BedScene
extends CanvasLayer
## THE FADE TO BLACK (the Developer 2026-10-31: "record some suitable lines ... a tasteful generic
## silhouette ... two silhouetted characters kissing on a bed, some tasteful sound effects"): when a
## partner agrees to go to bed with you NOW, their reply ends in a [bed] tag (Romance.prompt_block
## asks for it; CharChat strips it). After their line has shown, the screen goes to black, they say one
## soft line, the door shuts and bolts, the lamp clicks off, a silhouette of the two of them fades in
## over rain, then LATER, then back to the chat. The memory notes the night (CharMemory.note).
##
## Assets (each optional: a missing one is simply skipped):
##   assets/lounge/bed/silhouette_<mf|ff>.png   the pair (a man and a woman / two women)
##   audio/lounge/bed/<voice>_<1..N>.<ogg|mp3|wav>   the partner's lines (voice: their cid for Zero
##                                                   wing, their pool voice key for a generated pilot), in Japanese
##                                                   with the subtitle from data/bed_lines.json (Game.subtitle)
##   audio/lounge/bed/sfx_<door|lamp|fabric|sheets|rain>.<ogg|mp3|wav>
##   audio/lounge_music/bed_theme_<1..3>.mp3     the music under it, one at random (the Developer's Suno pieces)
## Esc or a click skips ahead to the way back (after the first second). Tests: --chat-bed (CharChat), --bed-shot=DIR.

const ART := "res://assets/lounge/bed/silhouette_%s.png"
const VOICE := "res://audio/lounge/bed/%s_%d"
const SFX := "res://audio/lounge/bed/sfx_%s"
const MUSIC := "res://audio/lounge_music/bed_theme_%d"
const COOLDOWN := 15 * 60  # seconds: one night per partner per quarter-hour, however often [bed] comes back

static var _last := {}  # cid -> unix time of the last scene

signal finished

var _black: ColorRect
var _pic: TextureRect
var _card: Label
var _sub: Label  # the line's subtitle, low on the black
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _tw: Tween
var _t := 0.0
var _skipping := false
var _lines := 0  # recorded lines found for this voice


## May this partner's [bed] start the scene now? (dating, not just had one)
static func allowed(cid: String) -> bool:
	return Romance.stage_with(cid) == "dating" and Time.get_unix_time_from_system() - float(_last.get(cid, -1e9)) > COOLDOWN


## Play it over everything; done() when you're back in the chat.
static func play(parent: Node, cid: String, done: Callable) -> BedScene:
	_last[cid] = Time.get_unix_time_from_system()
	var s := BedScene.new()
	s.layer = 120
	parent.get_tree().root.add_child(s)
	MyMusic.hold(s)  # (the player's own music waits)
	s.finished.connect(done)
	s._run(cid)
	LogBatch.out("BedScene %s: pair %s, voice %s (%d lines)" % [cid, pair_of(cid), voice_of(cid), s._lines])
	return s


## "mf" or "ff": the two bodies (yours and theirs; M-F and F-F are the pairings there are).
static func pair_of(cid: String) -> String:
	var mine := String((Pilots.me.get("look", {}) as Dictionary).get("body", "")) if Pilots.has_pilot() else ""
	var theirs := "female" if RomanceGen.pron(cid)["they"] == "she" else "male"
	return "ff" if mine == "female" and theirs == "female" else "mf"


## Whose recorded lines: Zero wing's own (their cid), else the generated pilot's pool voice.
static func voice_of(cid: String) -> String:
	if cid in Pilots.ZERO_WING:
		return cid
	return String(PilotMood.member_of(cid).get("voice", ""))


## The first of <base>.ogg / .mp3 / .wav that exists.
static func _stream(base: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		if ResourceLoader.exists("%s.%s" % [base, ext]):
			return load("%s.%s" % [base, ext]) as AudioStream
	return null


func _run(cid: String) -> void:
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_black)
	_pic = TextureRect.new()
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.modulate.a = 0.0
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := ART % pair_of(cid)
	if ResourceLoader.exists(art):
		_pic.texture = load(art)
	add_child(_pic)
	_card = Label.new()
	_card.text = "L A T E R"
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_theme_font_size_override("font_size", 30)
	_card.add_theme_color_override("font_color", Color(0.82, 0.78, 0.72))
	_card.modulate.a = 0.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var m := _stream(MUSIC % (randi() % 3 + 1))
	if m != null:
		_music = AudioStreamPlayer.new()
		_music.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
		_music.stream = m
		_music.volume_db = -40.0
		add_child(_music)
		_music.play()
	var lines := []
	var v := voice_of(cid)
	for n in range(1, 13):
		var s := _stream(VOICE % [v, n]) if v != "" else null
		if s == null:
			break
		lines.append(s)
	var text: Array = _texts(cid)
	_sub = Label.new()
	_sub.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sub.offset_bottom = -90.0
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_sub.add_theme_font_size_override("font_size", 24)
	_sub.add_theme_color_override("font_color", Color(0.86, 0.82, 0.78))
	_sub.modulate.a = 0.0
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub)
	var pick := randi() % maxi(lines.size(), 1)

	_lines = lines.size()
	_tw = create_tween()
	_tw.tween_property(_black, "color:a", 1.0, 1.5)
	if _music != null:
		_tw.parallel().tween_property(_music, "volume_db", -14.0, 4.0)
	_tw.tween_callback(func(): _sfx("rain", -22.0))
	if not lines.is_empty():
		_tw.tween_callback(func():
			_play(lines[pick], -2.0, true)
			if pick < text.size():
				var l: Dictionary = text[pick]
				var ja := RegEx.create_from_string("\\[[^\\]]*\\]\\s*").sub(String(l.get("ja", l.get("say", ""))), "", true)  # (the v3 tags out; "ja": the kanji where "say" spells it for the voice)
				_sub.text = Game.subtitle(ja + "\n" + String(l.get("en", "")))
				var st := create_tween()
				st.tween_property(_sub, "modulate:a", 1.0, 0.3)
				st.tween_interval(maxf((lines[pick] as AudioStream).get_length(), 1.5) + 0.6)
				st.tween_property(_sub, "modulate:a", 0.0, 0.6))
		_tw.tween_interval(2.4)
	_tw.tween_callback(func(): _sfx("door", -8.0))
	_tw.tween_interval(1.3)
	_tw.tween_callback(func(): _sfx("lamp", -10.0))
	_tw.tween_interval(0.8)
	_tw.tween_callback(func(): _sfx("fabric", -14.0))
	_tw.tween_property(_pic, "modulate:a", 1.0, 2.5)
	_tw.parallel().tween_property(_pic, "scale", Vector2(1.04, 1.04), 7.5).from(Vector2.ONE)
	_tw.tween_callback(func(): _sfx("sheets", -16.0))
	_tw.tween_interval(3.0)
	_tw.tween_property(_pic, "modulate:a", 0.0, 2.0)
	_tw.tween_callback(_later)


## The voice's lines as data/bed_lines.json has them ({say, en}): Zero wing's own, else the pool's.
static func _texts(cid: String) -> Array:
	var d = Mods.read_json("res://data/bed_lines.json")
	if not d is Dictionary:
		return []
	return (d["zero"] as Dictionary).get(cid, d["pool"]) if cid in Pilots.ZERO_WING else d["pool"]


## Skip (Esc, a click): straight to LATER.
func _input(e: InputEvent) -> void:
	if _skipping or _t < 1.0:
		return
	if (e is InputEventKey and e.pressed and e.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]) or (e is InputEventMouseButton and e.pressed):
		get_viewport().set_input_as_handled()
		_skipping = true
		if _tw:
			_tw.kill()
		_pic.modulate.a = 0.0
		_sub.modulate.a = 0.0
		_black.color.a = 1.0
		_later()
	elif e is InputEventKey:
		get_viewport().set_input_as_handled()  # (the chat behind doesn't type while it's dark)


func _process(dt: float) -> void:
	_t += dt
	for a in OS.get_cmdline_user_args():  # tests: --bed-shot=DIR, the silhouette at its fullest
		if a.begins_with("--bed-shot=") and _t - dt < 8.5 and _t >= 8.5:
			get_viewport().get_texture().get_image().save_png(a.get_slice("=", 1).path_join("bed_scene.png"))
	_pic.pivot_offset = _pic.size * 0.5


func _later() -> void:
	_skipping = true
	_tw = create_tween()
	_tw.tween_property(_card, "modulate:a", 1.0, 1.0)
	_tw.tween_interval(1.4)
	_tw.tween_property(_card, "modulate:a", 0.0, 1.0)
	for p in _players:
		_tw.parallel().tween_property(p, "volume_db", -60.0, 2.5)
	if _music != null:
		_tw.parallel().tween_property(_music, "volume_db", -60.0, 2.5)
	_tw.tween_property(_black, "color:a", 0.0, 1.4)
	_tw.tween_callback(func():
		finished.emit()
		queue_free())


func _sfx(what: String, db: float) -> void:
	var s := _stream(SFX % what)
	if s != null:
		_play(s, db)


func _play(s: AudioStream, db: float, voice := false) -> void:
	var p := AudioStreamPlayer.new()
	if voice:
		p.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.play()
	_players.append(p)
