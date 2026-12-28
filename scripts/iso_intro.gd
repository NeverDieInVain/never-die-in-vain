class_name IsoIntro
extends Node
## THE NEW INTRO, in the iso base on the Set 4 models (the Developer 2026-11-06, docs/story/intro_v2_design.md; it replaces
## PASSING OUT, scripts/intro.gd). After the character creator: walk in, Kurenai checks the papers, Ibuki shows the way to the
## bedrooms, claim a room, sleep; wake mid-lecture in Yashiro's class, the class laughs, the quiz; free time; the PA, the
## briefing room, Kurenai on the lesson; the hangar's sim pods, two rounds of the 4 v 4 (SimBout, a mission a round); back at
## the pods, Kurenai on graduation; dismissed; an evening to yourself, the class in the rec room, bed; and in the night the
## base alarm, the class run to the ready room, Kurenai makes them pilots (the Developer 2026-11-07: "a little time to breathe
## first since players have just done the prologue"). No time jump: this is the alarm FIREFLIES' prologue opened on.
##
## Progress is saved at each chapter (user://intro2.json), so a quit picks up there. While it runs the lobby's roster, day
## and flight 2 are off (ChibiLobby.intro), the class being this script's own walkers, and the MISSION BOARD is shut.
##
## Tests: --intro2=<chapter> starts there; --intro2-demo plays itself (talks skipped, walking instant) and logs each chapter;
## --intro2-shots=DIR a shot of each chapter.

const SAVE := "user://intro2.json"
const CHAPTERS := ["arrive", "class", "roam", "briefing", "sim", "pods", "evening", "alarm", "sortie", "done"]
const SITUATION := "THE SITUATION RIGHT NOW: this is earlier than anything else you remember. You and the pilot are cadets in the same class at this base, in free time after Lt. Yashiro's morning class; Captain Kurenai has the class in the simulators later today. The pilot arrived last night and fell asleep in class this morning. Nobody here has flown a real sortie yet, and nothing about Hotaru Flight, Zero wing or later events has happened. Yashiro and Kurenai are their instructor and commanding officer."
## Which pictures a talk's speakers get (assets/intro/scenes/<place>_<who>.png; the portrait when there's none).
const PLACE := {"i2_kurenai": "lobby", "i2_ibuki": "hall", "i2_nap": "class", "i2_class_end": "class", "i2_class_good": "class", "i2_class_mid": "class", "i2_quiz": "class", "i2_pods_win": "pods", "i2_pods_lose": "pods", "i2_pods_draw": "pods", "i2_pods_end": "pods",
	"i2_free_kagari": "rec", "i2_free_tsukikage": "rec", "i2_free_hayabusa": "rec", "i2_free_shirasagi": "rec", "i2_free_kogarashi": "rec", "i2_free_ibuki": "rec", "i2_free_shigure": "rec", "i2_free_yashiro": "class", "i2_evening": "rec", "i2_evening_end": "rec", "i2_photo": "rec", "i2_alarm": "brief", "i2_pods_cut": "pods", "i2_tremor": "rec"}
## The rooms the class holds (the Developer 2026-11-06: not the roster's AI pilots), the other seven of the eight.
const NAMES := {"kagari": "KAGARI", "tsukikage": "TSUKIKAGE", "hayabusa": "HAYABUSA", "shirasagi": "SHIRASAGI", "kogarashi": "KOGARASHI", "ibuki": "IBUKI", "shigure": "SHIGURE"}
const REACH := 3.0  # m: near enough to someone to start the talk

## The class's Set 4 looks (their hair and colours from docs/story/intro_cast.md and the portraits).
const CLASS := {
	"kagari": {"name": "KAGARI", "look": {"refined": true, "body": "female", "set4_hair": "bob", "hair": "#7a2230", "skin": 1, "eyes": "#d0a030"}},
	"tsukikage": {"name": "TSUKIKAGE", "look": {"refined": true, "body": "female", "set4_hair": "medium", "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b"}},
	"hayabusa": {"name": "HAYABUSA", "look": {"refined": true, "body": "female", "set4_hair": "ponytail", "hair": "#2a2320", "skin": 1, "eyes": "#e0a020"}},
	"shirasagi": {"name": "SHIRASAGI", "look": {"refined": true, "body": "female", "set4_hair": "medium", "hair": "#1c1a24", "skin": 0, "eyes": "#8a4bc9"}},
	"kogarashi": {"name": "KOGARASHI", "look": {"refined": true, "body": "female", "set4_hair": "twintails", "hair": "#6e2418", "skin": 1, "eyes": "#2e9a52"}},
	"ibuki": {"name": "IBUKI", "look": {"refined": true, "body": "female", "set4_hair": "braid", "hair": "#6b4430", "skin": 0, "eyes": "#c9862a"}},
	"shigure": {"name": "SHIGURE", "look": {"refined": true, "body": "female", "set4_hair": "bob", "hair": "#c8c0dc", "skin": 0, "eyes": "#20a5b5"}},
}
## What they say to E in the free time (the bubble; not voiced).
const CHAT := {
	"kagari": ["Stay close to me in the simulator if you're not sure what to do. Nobody will laugh. Well, Hayabusa will.", "Have you eaten? Ibuki will ask you. Ibuki always asks."],
	"tsukikage": ["I'm reading. That wasn't an invitation.", "You're still here. I've made a note of it."],
	"hayabusa": ["Rule one of the simulator: never believe a word Kogarashi says. Rule two: that's it, that's the whole of it.", "I fly fast and I shoot first. It works about half of the time, and I remember that half."],
	"shirasagi": ["My family has served for six generations. I mention it only because people ask. They don't, as a rule, but I mention it.", "Good luck this afternoon. I do mean that, it's so much duller when it's easy."],
	"kogarashi": ["Have you looked at the jump units on these trainers? Somebody's been treating them like furniture! It's criminal!", "I'm going to run straight at you, you know. Just so you know. It's not a trick, I really am."],
	"ibuki": ["The canteen does a rice ball on Thursdays that's nearly a real rice ball. I'll save you one if you remind me. I won't remember otherwise, I'll have eaten it.", "Are you settling in all right? It gets easier after the first week, or at least you stop noticing."],
	"shigure": ["I... I can lend you my notes, if the lieutenant's are too neat. Mine have got diagrams in them.", "I always freeze up for the first few seconds in the pods. Please don't tell Hayabusa. She knows. Please don't tell her anyway."],
}
const YASHIRO_CHAT := ["The archive terminals are open if you'd like to read up on Kashgar. I'm not saying you have to.", "You did wake up in the end, and that's what counts. Try to manage it a little earlier tomorrow."]
const BLOCKED := ["board", "sim", "watch", "tsf", "recruit"]

var L  # the iso base (scripts/chibi_lobby.gd)
var cast := {}  # id -> IsoWalker
var yashiro: IsoWalker
var chapter := ""
var _layer: CanvasLayer
var _fader: ColorRect
var _goal: Label
var _caption_lbl: Label
var _goal_box: PanelContainer
var _goal_at = null  # the objective's place: a Vector3 or a Node3D, or null
var _mark: Label3D
var _arrow: Label
var _mark_t := 0.0
var _mus: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _pod_ready := false
var _pod_used := false
var _slide_vp: SubViewport
var _board_used := false
var _life := {}  # the free time: id -> s until they go somewhere else
var _brief_voice: AudioStreamPlayer
var _demo := "--intro2-demo" in OS.get_cmdline_user_args()
var _shots := ""
var _auto_talk := "--intro2-autotalk" in OS.get_cmdline_user_args()
var _go_sim := "--intro2-launch" in OS.get_cmdline_user_args()  # (tests: a demo that goes on into the simulator)
var _said := {}
var _talked := {}  # who you've had a proper talk with in the free time (kept: the simulator's radio remembers it)
var _walk_voice_on := false
var _siren: AudioStreamPlayer
var _tint_layer: CanvasLayer
var _tint_rect: ColorRect
var _pulse: Tween
var _in_scene := false  # (a free-time talk is up: not another one on top)
var _pods_left := []  # the hangar's pods for the class to climb into


static func forced() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--intro2"))


static func save_file() -> String:
	return Crash.test_path("test_intro2.json") if Pilots._testing or forced() else SAVE


static func pending() -> bool:
	if Pilots.campaign_ends() and not forced():
		return false  # (the campaign stops at the prologue for now: one left half-way waits in its file)
	return FileAccess.file_exists(save_file())


## Into the base: is the intro on? (Its test flags force it.)
static func wanted() -> bool:
	return pending() or forced()


## A new game's pilot: the intro's next.
static func begin() -> void:
	_write({"chapter": "arrive"})


static func _store(ch: String) -> void:
	note("chapter", ch)


## What the intro remembers across a quit and the simulator's scenes: the chapter, the score, who you've talked to, who was last in.
static func note(k: String, v) -> void:
	var d := _state()
	d[k] = v
	_write(d)


static func got(k: String, fallback = null):
	return _state().get(k, fallback)


static func _state() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_file())) if FileAccess.file_exists(save_file()) else null
	return d if d is Dictionary else {}


static func _write(d: Dictionary) -> void:
	var f := FileAccess.open(save_file(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


static func clear() -> void:
	if FileAccess.file_exists(save_file()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file()))


static func saved_chapter() -> String:
	return String(got("chapter", "arrive"))


func _init(lobby) -> void:
	L = lobby


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_fader = ColorRect.new()
	_fader.color = Color(0, 0, 0, 0) if L.creator_seam else Color.BLACK
	_fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fader)
	_goal_box = PanelContainer.new()
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(0.03, 0.05, 0.08, 0.86)
	gsb.border_color = Color(1.0, 0.72, 0.3)
	gsb.border_width_left = 4
	gsb.content_margin_left = 14
	gsb.content_margin_right = 16
	gsb.content_margin_top = 8
	gsb.content_margin_bottom = 8
	_goal_box.add_theme_stylebox_override("panel", gsb)
	_goal_box.position = Vector2(24, 48)
	_goal_box.visible = false
	_goal_box.modulate.a = 0.0
	_layer.add_child(_goal_box)
	var gv := VBoxContainer.new()
	_goal_box.add_child(gv)
	var gt: Label = L._label("OBJECTIVE", 12, Color(1.0, 0.72, 0.3))
	gv.add_child(gt)
	_goal = L._label("", 19, Color(0.95, 0.96, 1.0))
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.custom_minimum_size = Vector2(420, 0)
	gv.add_child(_goal)
	_mark = Label3D.new()
	_mark.text = "V"
	_mark.font = Game.font
	_mark.font_size = 64
	_mark.outline_size = 12
	_mark.modulate = Color(1.0, 0.72, 0.3)
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.pixel_size = 0.006
	_mark.visible = false
	L.add_child(_mark)
	_arrow = L._label("V", 34, Color(1.0, 0.72, 0.3))
	_arrow.add_theme_color_override("font_outline_color", Color.BLACK)
	_arrow.add_theme_constant_override("outline_size", 8)
	_arrow.pivot_offset = Vector2(14, 20)
	_arrow.visible = false
	_layer.add_child(_arrow)
	L.hint.visible = false  # (the walking hints: the free time only)
	MyMusic.hold(self)  # (the player's own music too)
	if L.lmusic.music != null:
		L.lmusic.music.stream_paused = true  # (the intro's own music, not the jukebox over it)
	if L.lmusic.pa != null:
		L.lmusic.pa.stream_paused = true
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = Game.sfx_bus()
	add_child(_sfx)
	_caption_lbl = Label.new()
	_caption_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.add_theme_font_size_override("font_size", 24)
	_caption_lbl.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92))
	_caption_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_lbl.modulate.a = 0.0
	_layer.add_child(_caption_lbl)
	var start := saved_chapter()
	_talked = got("talked", {})
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--intro2="):
			start = a.substr(9)
		elif a.begins_with("--intro2-shots="):
			_shots = a.substr(15)
	_clear_base()
	_house_class()
	_run(start)


## The base's own people off while the intro has it.
func _clear_base() -> void:
	for id in L.roster.npcs.keys():
		var w: IsoWalker = L.roster.take(id)
		if w != null:
			L.drop_walker(w)
	for w in L.walkers.duplicate():
		if w != L.kurenai and w != L.kuze:
			L.drop_walker(w)
	for id in CLASS:
		var c: Dictionary = CLASS[id]
		var w: IsoWalker = L.add_walker(c["look"], String(c["name"]), "i2_" + String(id), Color(0.85, 0.9, 1.0), "casual")
		cast[id] = w
		w.set_meta("hidden", true)
		w.visible = false
		w.position = L.at_room("office", Vector3(1, 0, 1))
	yashiro = L.add_walker(IsoStaff.LOOK, "1ST LT. YASHIRO", "i2_yashiro", Color(0.85, 0.9, 1.0))
	yashiro.set_meta("hidden", true)
	yashiro.visible = false
	yashiro.position = L.at_room("office", Vector3(1, 0, 1))


func _run(start: String) -> void:
	var i := maxi(CHAPTERS.find(start), 0)
	while i < CHAPTERS.size():
		chapter = CHAPTERS[i]
		_store(chapter)
		LogBatch.out("INTRO2 chapter %s" % chapter)
		match chapter:
			"arrive":
				await _ch_arrive()
			"class":
				await _ch_class()
			"roam":
				await _ch_roam()
			"briefing":
				await _ch_briefing()
			"sim":  # (saved as this until the last round's over: a quit in the simulator comes back to the simulator)
				await get_tree().process_frame
				_launch()
				return  # (main.tscn; SimBout._home saves the score and "pods", and back here)
			"pods":
				await _ch_pods()
			"evening":
				await _ch_evening()
			"alarm":
				await _ch_alarm()
			"sortie":  # (the save's gone by then: any return from it is the normal base, THE ALARM on the board to fly again)
				await get_tree().process_frame
				_launch_alarm()
				return
			"done":
				clear()
				LogBatch.out("INTRO2 done")
				if _demo:
					L.get_tree().quit()
					return
				L.get_tree().reload_current_scene.call_deferred()
				return
		i += 1


# ---------------------------------------------------------------- the pieces

func _fade(to: float, t := 0.7) -> void:
	var tw := create_tween()
	tw.tween_property(_fader, "color:a", to, t)
	await tw.finished


func _wait(t: float) -> void:
	await get_tree().create_timer(0.05 if _demo else t).timeout


func _shot(tag: String) -> void:
	if _shots == "":
		return
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, tag])


## The objective: `at` a Vector3 or a Node3D gets a marker over it, and an arrow at the screen's edge while it's out of sight.
func goal(text: String, at = null) -> void:
	_goal.text = text
	_goal_at = at
	var on := text != ""
	if on:
		_goal_box.visible = true
		_goal_box.reset_size()
	var tw := create_tween()
	tw.tween_property(_goal_box, "modulate:a", 1.0 if on else 0.0, 0.3)
	if not on:
		tw.tween_callback(func(): _goal_box.visible = _goal.text != "")


func _goal_tick(dt: float) -> void:
	_mark_t += dt
	var has_it: bool = _goal_at != null and not (L.panel != null and is_instance_valid(L.panel))
	if not has_it:
		_mark.visible = false
		_arrow.visible = false
		return
	var p: Vector3 = (_goal_at as Node3D).global_position if _goal_at is Node3D else _goal_at
	if Vector2(p.x - L.her.position.x, p.z - L.her.position.z).length() < 1.6 and not _goal_at is Node3D:
		_mark.visible = false
		_arrow.visible = false
		return
	_mark.visible = true
	_mark.position = p + Vector3(0, 2.7 + sin(_mark_t * 3.5) * 0.12, 0)
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var q: Vector2 = L.cam.unproject_position(_mark.position)
	var inside := Rect2(Vector2.ZERO, vs).grow(-30.0).has_point(q)
	_arrow.visible = not inside
	if not inside:
		var c := vs * 0.5
		var d := (q - c).normalized()
		_arrow.position = c + Vector2(d.x * (vs.x * 0.5 - 50.0), d.y * (vs.y * 0.5 - 50.0)) - Vector2(14, 20)
		_arrow.rotation = d.angle() - PI * 0.5


# ---------------------------------------------------------------- music and sound

## A cue from audio/music/intro/, crossfaded; "" fades out. (A cue not made yet: silence, no error.)
func _music(cue: String, db := -9.0, t := 1.6) -> void:
	_mus = _swap(_mus, cue, db, t)
	if _mus != null:
		_mus.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)


func _ambience(cue: String, db := -6.0, t := 1.2) -> void:
	_amb = _swap(_amb, cue, db, t)


func _swap(old: AudioStreamPlayer, cue: String, db: float, t: float) -> AudioStreamPlayer:
	if old != null:
		var o := old
		var tw := create_tween()
		tw.tween_property(o, "volume_db", -60.0, t)
		tw.tween_callback(o.queue_free)
	var path := "res://audio/music/intro/%s.ogg" % cue
	if cue == "" or not ResourceLoader.exists(path) or _demo:
		return null
	var pl := AudioStreamPlayer.new()
	pl.bus = Game.music_bus()
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	pl.stream = st
	pl.volume_db = -50.0
	add_child(pl)
	pl.play()
	create_tween().tween_property(pl, "volume_db", db, t)
	return pl


func _one_shot(cue: String, db := -4.0) -> void:
	var path := "res://audio/music/intro/%s.ogg" % cue
	if ResourceLoader.exists(path) and not _demo:
		_sfx.stream = load(path)
		_sfx.volume_db = db
		_sfx.play()


func _vars() -> Dictionary:
	var cs := String(Pilots.me.get("callsign", "CADET"))
	return {"callsign": cs, "surname": String(Pilots.me.get("name", cs))}


## A talk from data/intro/<name>.json, in the game's dialogue window (CharChat.story).
func talk(talk_name: String) -> void:
	var lines := _lines(talk_name)
	if _demo and not _auto_talk:
		LogBatch.out("INTRO2 talk %s: %d lines" % [talk_name, lines.size()])
		return
	var c := _open(lines)
	await _tell(c, lines, String(PLACE.get(talk_name, "")))
	await _close_chat(c)


## The lines up to the next reply of yours ({"choice": [{"en", "then"}]}) from `from`: the index of that reply, or the end.
func _seg(lines: Array, from := 0) -> int:
	for i in range(from, lines.size()):
		if lines[i].has("choice"):
			return i
	return lines.size()


## A talk already opened (_open: its first stretch showing) to its end: your replies asked, their answers, the rest.
func _tell(c: CharChat, lines: Array, place: String) -> void:
	var n := _seg(lines)
	await c.story_done
	while n < lines.size():
		var opts: Array = lines[n]["choice"]
		c.story_choices(opts.map(func(o): return String(o["en"])))
		var i: int = await c.story_choice
		await _say_mine(c, opts[i])
		c.story(_conv(opts[i]["then"], place))
		await c.story_done
		var m := _seg(lines, n + 1)
		if m > n + 1:
			c.story(lines.slice(n + 1, m))
			await c.story_done
		n = m


## Your reply, aloud, in your pilot's voice (one of the creator's four: Pilots' "voice"); silent for a pilot with none on file.
func _say_mine(c: CharChat, opt: Dictionary) -> void:
	if not opt.has("vo") or _auto_talk or _demo:
		return
	var path := "res://audio/intro/%s_%s.ogg" % [String(opt["vo"]), String(Pilots.me.get("look", {}).get("voice", Pilots.me.get("voice", "tsf_m1")))]
	if not ResourceLoader.exists(path):
		return
	if c._voice == null:
		c._voice = AudioStreamPlayer.new()
		c._voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
		c.add_child(c._voice)
	c._voice.stream = load(path)
	c._voice.play()
	DevFlags.note("intro", String(opt["vo"]), c._voice, {"subtitle": String(opt["en"])})
	await get_tree().create_timer((c._voice.stream as AudioStream).get_length() + 0.2).timeout


func _lines(talk_name: String) -> Array:
	return _conv(StoryDialogue.load_scene("res://data/intro/%s.json" % talk_name)["lines"], String(PLACE.get(talk_name, "")))


func _conv(lines: Array, place: String) -> Array:
	var out := []
	var v := _vars()
	for l in lines:
		var d: Dictionary = (l as Dictionary).duplicate()
		for k in ["en", "stage"]:
			if d.has(k):
				d[k] = String(d[k]).format(v, "{_}")
		if d.has("who") and place != "":
			d["art"] = "%s_%s" % [place, d["who"]]
		out.append(d)
	return out


func _open(lines: Array) -> CharChat:
	var first := "kurenai"
	for l in lines:
		if l.has("who"):
			first = String(l["who"])
			break
	var c: CharChat = L.open_char_chat(first, "", Callable(), {"story": lines.slice(0, _seg(lines))})
	c.modulate.a = 0.0
	create_tween().tween_property(c, "modulate:a", 1.0, 0.3)
	if _auto_talk:
		_autoplay(c)
	return c


func _close_chat(c: CharChat) -> void:
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.28)
	await tw.finished
	L._close_panel()


## Tests (--intro2-autotalk): the real window, read at a run, the first answer taken.
func _autoplay(c: CharChat) -> void:
	while is_instance_valid(c):
		await get_tree().create_timer(0.08).timeout
		if not is_instance_valid(c):
			return
		if c._choices.has_node("q0"):
			(c._choices.get_node("q0") as Button).pressed.emit()
		else:
			c.advance()


## A caption on the black, between scenes.
func _caption(text: String, secs := 3.5) -> void:
	if _demo:
		return
	_caption_lbl.text = text
	var tw := create_tween()
	tw.tween_property(_caption_lbl, "modulate:a", 1.0, 0.6)
	tw.tween_interval(secs)
	tw.tween_property(_caption_lbl, "modulate:a", 0.0, 0.6)
	await tw.finished


## The briefing: she talks from the podium, the class in their chairs, subtitled, voiced, as the game's real briefings.
func _podium(talk_name: String) -> void:
	var lines: Array = StoryDialogue.load_scene("res://data/intro/%s.json" % talk_name)["lines"]
	if _demo and not _auto_talk:
		return
	for l in lines:
		if l.has("slide"):
			L.brief_wall(_slide_tex(String(l["slide"])))
			if l["slide"] == "range":
				await _shot("6_slide")
		var secs := _say_line(l)
		await get_tree().create_timer(0.3 if _auto_talk else secs + 0.35).timeout


## One line spoken aloud, subtitled as the game's briefings are (no window): how long it takes.
func _say_line(l: Dictionary) -> float:
	if _brief_voice == null:
		_brief_voice = AudioStreamPlayer.new()
		_brief_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
		add_child(_brief_voice)
	var chars: Dictionary = CharChat.data().get("characters", {})
	var who := String(l["who"])
	var nm := String((chars.get(who, {}) as Dictionary).get("sheet", {}).get("name", who.to_upper()))
	var vo := "res://audio/intro/%s.ogg" % String(l.get("vo", ""))
	var secs := 2.0 + String(l["en"]).length() * 0.05
	if ResourceLoader.exists(vo):
		_brief_voice.stream = load(vo)
		_brief_voice.play()
		DevFlags.note("intro", String(l["vo"]), _brief_voice, {"subtitle": String(l["en"])})
		secs = (_brief_voice.stream as AudioStream).get_length()
	var w: IsoWalker = L.kurenai if who == "kurenai" else cast.get(who)
	if w != null:
		w.talk_t = secs
	L._say(nm, "%s\n%s" % [l.get("ja", ""), l["en"]], secs + 0.5)
	return secs


## Ibuki leads the way and talks as she goes (the Developer 2026-11-07): she waits if you fall behind, and each line waits for you to be near.
func _walk_talk(w: IsoWalker, room: String, at: Vector3, talk_name: String) -> void:
	var to: Vector3 = L.at_room(room, at)
	if _demo:
		w.position = to
		return
	w.go(L.nav_path(w.position, to))
	var lines: Array = StoryDialogue.load_scene("res://data/intro/%s.json" % talk_name)["lines"]
	var i := 0
	var next_t := 1.2
	while w.walking() or i < lines.size() or next_t > 0.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		var near := _near(w.position, 6.5)
		w.speed = IsoWalker.SPEED if near else 0.0
		next_t -= dt
		if near and next_t <= 0.0 and i < lines.size():
			next_t = _say_line(lines[i]) + 0.8
			i += 1
		if i >= lines.size() and not w.walking():
			next_t = minf(next_t, 0.0) if not (_brief_voice != null and _brief_voice.playing) else next_t
	w.speed = IsoWalker.SPEED


func _place(id: String, room: String, at: Vector3, face := 0.0) -> IsoWalker:
	var w: IsoWalker = cast[id] if id != "yashiro" else yashiro
	w.remove_meta("hidden")
	w.visible = true
	w.position = L.at_room(room, at)
	w.rotation.y = face
	return w


func _walk(w: IsoWalker, room: String, at: Vector3) -> void:
	var to: Vector3 = L.at_room(room, at)
	if _demo:
		w.position = to
		return
	w.go(L.nav_path(w.position, to))
	await w.arrived


func _her_to(room: String, at: Vector3) -> void:
	L.her.position = L.at_room(room, at)


func _near(p: Vector3, r: float) -> bool:
	return Vector2(p.x - L.her.position.x, p.z - L.her.position.z).length() < r


## The player walks there themselves: held here until they do.
func _until_near(p: Vector3, r := REACH) -> void:
	if _demo:
		L.her.position = p
		return
	while not _near(p, r):
		await get_tree().process_frame


func _face_her(w: IsoWalker) -> void:
	w.rotation.y = atan2(w.position.x - L.her.position.x, w.position.z - L.her.position.z)


## Everyone in their seats at once: `room`'s chairs, the class in order.
func _seat_class(room: String) -> void:
	for id in cast:
		var i: int = L.free_seat([room])
		if i >= 0:
			(cast[id] as IsoWalker).remove_meta("hidden")
			(cast[id] as IsoWalker).visible = true
			L.seat_walker(cast[id], i, false)


func _stand_class() -> void:
	for id in cast:
		var w: IsoWalker = cast[id]
		L.free_seat_of(w)
		if w.seated:
			w.stand_up()


func _dress(outfit: String) -> void:
	for id in cast:
		L.set_walker_outfit(cast[id], outfit)


# ---------------------------------------------------------------- the chapters

## --intro2-doortest: holds W + D (due north on screen) from the entrance, as a player would; logs whether she reaches the lobby.
func _door_test() -> void:
	for k in [KEY_W, KEY_D]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = true
		Input.parse_input_event(e)
	var z0: float = L.her.position.z
	for i in 16:
		await get_tree().create_timer(0.5).timeout
		print("DOORTEST t=%.1f at (%.2f, %.2f) room %s, doors open %s" % [i * 0.5, L.her.position.x, L.her.position.z, L.room.data["name"], L.rooms.filter(func(r): return r.data["name"] == "lobby")[0].doors.map(func(dd): return snappedf(float(dd.get("open", 0.0)), 0.1))])
		await RenderingServer.frame_post_draw
		if _shots != "" and i in [1, 3, 5, 8]:
			get_viewport().get_texture().get_image().save_png("%s/door_%d.png" % [_shots, i])
	print("DOORTEST %s: moved %.1f m north, room %s" % ["PASS" if String(L.room.data["name"]) == "lobby" else "FAIL", z0 - L.her.position.z, L.room.data["name"]])
	get_tree().quit()


func _ch_arrive() -> void:
	_fader.color.a = 0.0 if L.creator_seam else 1.0  # (straight on from the creator, in the same spot: no cut)
	L.creator_seam = false
	_her_outfit("uniform")  # (the dress uniform to arrive in: the Developer 2026-11-06)
	_music("arrive", -11.0, 2.5)
	_her_to("entrance", Vector3(1.0, 0, 3.0))
	var k: IsoWalker = L.kurenai
	k.position = L.at_room("lobby", Vector3(6.5, 0, 7.0))
	var ib := _place("ibuki", "lobby", Vector3(4.5, 0, 7.5))
	_face_her(k)
	await _fade(0.0, 1.2)
	await _shot("1_entrance")
	goal("REPORT TO THE CAPTAIN IN THE LOBBY", k)
	if "--intro2-doortest" in OS.get_cmdline_user_args():
		_door_test()
	await _until_near(k.position)
	goal("")
	_face_her(k)
	k.rotation.y = atan2(k.position.x - L.her.position.x, k.position.z - L.her.position.z)
	await _shot("2_kurenai")
	await talk("i2_kurenai")
	goal("FOLLOW IBUKI", ib)
	await _walk_talk(ib, "bedhall", Vector3(1.5, 0, 10.0), "i2_walk")
	await _until_near(ib.position, 5.0)
	_face_her(ib)
	goal("")
	await talk("i2_ibuki")
	goal("CLAIM A ROOM: E AT THE DESK OF ANY FREE ROOM", L.at_room("bedhall", Vector3(1.5, 0, 6.0)))
	if _demo:
		pass
	else:
		while not _claimed():
			await get_tree().process_frame
	var bed := _my_bed()
	if bed >= 0 and not _demo:
		goal("YOU'VE BEEN TRAVELLING ALL DAY: E ON THE BED", L._seats[bed][0])
		while L.seat < 0 or not _is_bed(L.seat):
			await get_tree().process_frame
	goal("")
	await _wait(1.0)
	_music("", -9.0, 3.0)
	await _fade(1.0, 1.8)
	await _caption(String(_lines("i2_sleep")[0]["stage"]), 3.5)
	if L.seat >= 0:
		L._sit_toggle()
	ib.set_meta("hidden", true)
	ib.visible = false


func _is_bed(i: int) -> bool:
	return L._seats[i][3] is Node and String((L._seats[i][3] as Node).get_meta("item", "")) == "bed"


## A bed's place in my room, or -1.
func _my_bed() -> int:
	if L.quarters == null:
		return -1
	for k in L.quarters.bedrooms:
		if L.quarters.mine(k):
			for i in L._seats.size():
				if L._seats[i][2] == L.quarters.bedrooms[k] and _is_bed(i) and not L.seat_faces_wall(i):
					return i
	return -1


func _claimed() -> bool:
	if L.quarters == null:
		return false
	for k in range(1, 9):
		if L.quarters.mine(k):
			return true
	return false


## Her own outfit, in the dark and without the lockers' toasts (Dog and Frog: the one flight suit).
func _her_outfit(to: String) -> void:
	var lk: Dictionary = Pilots.me.get("look", {})
	var plain := lk.duplicate()
	plain.erase("iso_uniform")  # (in the uniform she'd read as having only the one outfit)
	if Pilots.is_stand_in() or not L.swappable(plain):
		return
	if to == "uniform":
		lk["iso_uniform"] = true
	else:
		lk.erase("iso_uniform")
		lk["base_outfit"] = to
	Pilots.me["look"] = lk
	Pilots.save_pilot()
	L.wear_pilot()


## She sits in a chair of `room` and stays there (the Developer 2026-11-06: not put at the seat's height, she'd walk about up there).
func _seat_her(room: String) -> void:
	var i: int = L.free_seat([room])
	if i < 0:
		return
	var sp: Vector3 = L._seats[i][0]
	L.seat_locked = false
	L.her.position = Vector3(sp.x, 0.0, sp.z)
	L._sit_toggle()
	L._stand_at = L.approach(sp, float(L._seats[i][1]))
	L.seat_locked = true


func _ch_class() -> void:
	_fader.color.a = 1.0
	_dress("casual")
	_her_outfit("casual")
	yashiro.remove_meta("hidden")
	yashiro.visible = true
	yashiro.position = L.at_room("classroom", Vector3(4.6, 0, 2.1))
	yashiro.rotation.y = PI
	_seat_class("classroom")
	_seat_her("classroom")
	_ambience("amb_class", -8.0, 2.0)
	_music("class", -13.0, 3.0)
	var nap := _lines("i2_nap")
	if nap[0].has("stage"):
		await _caption(String(nap[0]["stage"]), 4.0)
		nap = nap.slice(1)
	await _fade(0.0, 1.5)
	await _shot("3_class")
	if _demo and not _auto_talk:
		return
	await _class_turns()
	var c := _open(nap)
	await _tell(c, nap, "class")
	var right := await _quiz(c)
	LogBatch.out("INTRO2 quiz: %d right" % right)
	var end := _lines("i2_class_end")  # (its first line is hers for a poor score)
	if right >= 2:
		end[0] = _lines("i2_class_good" if right >= 3 else "i2_class_mid")[0]
	c.story(end)
	await c.story_done
	await _shot("4_class_end")
	await _close_chat(c)


## The picture before the talk: Yashiro comes over to your desk and the class turns to look.
func _class_turns() -> void:
	var to: Vector3 = L.open_spot(L.her.position + Vector3(0.9, 0, -1.3))
	yashiro.go(L.nav_path(yashiro.position, to))
	for id in cast:
		var w: IsoWalker = cast[id]
		var want := atan2(w.position.x - L.her.position.x, w.position.z - L.her.position.z)
		var from: float = w.rotation.y
		var turn: float = clampf(angle_difference(from, want), -0.75, 0.75)
		create_tween().tween_property(w, "rotation:y", from + turn, randf_range(0.5, 1.1)).set_delay(randf_range(0.2, 1.0))
	if not _auto_talk:
		await get_tree().create_timer(2.6).timeout
	yashiro.rotation.y = atan2(yashiro.position.x - L.her.position.x, yashiro.position.z - L.her.position.z)


func _quiz(c: CharChat) -> int:
	var q := StoryDialogue.load_scene("res://data/intro/i2_quiz.json")
	var right := 0
	for qu in q["questions"]:
		c.story(_conv(qu["ask"], "class"))
		await c.story_done
		var opts: Array = qu["options"]
		c.story_choices(opts.map(func(o): return String(o["en"])))
		var i: int = await c.story_choice
		var ok := bool(opts[i].get("ok", false))
		if ok:
			right += 1
		c.story(_conv(qu["right"] if ok else qu["wrong"], "class"))
		await c.story_done
	return right


func _ch_roam() -> void:
	L.seat_locked = false
	if L.seat >= 0:
		L._sit_toggle()
	_stand_class()
	for id in cast:
		_life[id] = randf_range(0.0, 3.0)
	L.kurenai.position = L.at_room("office", L.K_DESK_IN)
	_ambience("", -8.0, 1.5)
	_music("free", -14.0, 2.5)
	L.hint.visible = true
	if "--intro2-septest" in OS.get_cmdline_user_args():  # (tests: the whole class on one spot, then how close the closest two are)
		var c0: Vector3 = L.open_spot(L.at_room("lobby", Vector3(5, 0, 6)))
		_life.clear()
		L.her.position = c0
		for id in cast:
			var w0: IsoWalker = cast[id]
			w0.remove_meta("hidden")
			w0.visible = true
			w0.path.clear()
			w0.position = c0
		for s0 in [0.0, 1.0, 2.0]:
			await get_tree().create_timer(1.0 if s0 > 0.0 else 0.05).timeout
			var least := INF
			var all: Array = cast.values() + [L.her]
			for a0 in all.size():
				for b0 in range(a0 + 1, all.size()):
					least = minf(least, Vector2(all[a0].position.x - all[b0].position.x, all[a0].position.z - all[b0].position.z).length())
			print("SEPTEST t=%.0f closest two %.2f m (want %.2f)" % [s0, least, IsoWalker.BODY])
		_fader.color.a = 0.0
		await _shot("sep")
		get_tree().quit()
		return
	goal("FREE TIME. TALK TO THE CLASS (E). WHEN YOU'RE READY, CHECK THE MISSION BOARD IN THE READY ROOM", _board_at())
	await _shot("5_roam")
	while not _board_used and not _demo:
		await get_tree().process_frame
	goal("")
	L.hint.visible = false
	_life.clear()
	_music("", -14.0, 2.5)
	L._pa.call_out("pa_i2_call", "All cadets, report to the briefing room now. Whoever arrives last cleans the simulator pods.", L._say)


func _board_at() -> Vector3:
	for u in L._uses:
		if String(u[1]) == "board":
			return u[0]
	return L.at_room("ready", Vector3(4, 0, 4))


## The free time: the class about the base, sitting and walking, not stood about (the Developer 2026-11-06).
func _process(dt: float) -> void:
	_goal_tick(dt)
	if _life.is_empty():
		return
	for id in _life:
		var w: IsoWalker = cast[id]
		_life[id] = float(_life[id]) - dt
		if float(_life[id]) > 0.0 or w.walking() or w.talk_t > 0.0 or (is_instance_valid(L.panel) and L.panel is CharChat):
			continue
		_life[id] = randf_range(25.0, 55.0)
		var place: String = ["rec", "rec", "ready", "lobby", "classroom"][randi() % 5]
		L.free_seat_of(w)
		if w.seated:
			w.stand_up()
		var i: int = L.free_seat([place]) if randf() < 0.7 else -1
		w.remove_meta("hidden")
		w.visible = true
		if i >= 0:
			L.seat_walker(w, i, true)
		else:
			var size: Array = L.rooms.filter(func(r): return r.data["name"] == place)[0].data["size"]
			w.go(L.nav_path(w.position, L.open_spot(L.at_room(place, Vector3(randf_range(1.0, float(size[0]) - 1.0), 0, randf_range(1.5, float(size[1]) - 1.0))))))


func _ch_briefing() -> void:
	_life.clear()
	L.kurenai.position = L.K_PODIUM
	L.kurenai.rotation.y = PI
	for id in cast:
		var w: IsoWalker = cast[id]
		L.free_seat_of(w)
		if w.seated:
			w.stand_up()
		var i: int = L.free_seat(["briefing_v2"])
		if i >= 0:
			L.seat_walker(w, i, true)
	goal("REPORT TO THE BRIEFING ROOM", L.at_room("briefing_v2", Vector3(4.0, 0, 7.0)))
	if _demo:
		_her_to("briefing_v2", Vector3(4.0, 0, 6.5))
	while L.room == null or String(L.room.data["name"]) != "briefing_v2":
		await get_tree().process_frame
	goal("TAKE A SEAT (E AT ANY CHAIR)")
	if _demo:
		_seat_her("briefing_v2")
	while L.seat < 0:
		await get_tree().process_frame
	goal("")
	L.seat_locked = true
	var last := not cast.values().any(func(w): return not w.seated)  # (the PA's threat: is anyone still on their way?)
	note("last", last)
	await _fade(1.0, 0.5)  # (the moment everyone's in, suited up for the lesson)
	_dress("hardsuit")
	_her_outfit("hardsuit")
	for i in L._seat_owner.keys():
		var w = L._seat_owner[i]
		if w in cast.values() and not w.seated:
			L.seat_walker(w, i, false)
	await _fade(0.0, 0.5)
	await _shot("6_briefing")
	await _podium("i2_brief_last" if last else "i2_brief_shigure")
	L.intro_wall = true  # (the view on the wall screen while she talks)
	await _podium("i2_brief")
	L.intro_wall = false
	L.brief_wall(null)
	await _fade(1.0, 1.0)
	L.seat_locked = false
	if L.seat >= 0:
		L._sit_toggle()
	await _hangar()


## The way into the simulator: seen close, the class climbing into their pods one by one while you walk to yours (the hangar has
## three; the other five stand here for the intro).
func _hangar() -> void:
	for i in L._seat_owner.keys():
		var w0 = L._seat_owner[i]
		if w0 in cast.values():
			L.free_seat_of(w0)
	var spots := [Vector3(3.5, 0, 7.0), Vector3(5.0, 0, 8.0), Vector3(6.5, 0, 7.0), Vector3(8.0, 0, 8.0), Vector3(7.0, 0, 9.5), Vector3(8.5, 0, 10.0), Vector3(6.0, 0, 10.0)]
	var n := 0
	for id in cast:
		var w: IsoWalker = cast[id]
		if w.seated:
			w.stand_up()
		_place(String(id), "hangar", spots[n], PI * 0.5).position = L.open_spot(L.at_room("hangar", spots[n]))
		n += 1
	_her_to("hangar", Vector3(10.0, 0, 11.0))
	L.kurenai.position = L.at_room("hangar", Vector3(3.0, 0, 9.5))
	L.kurenai.rotation.y = -PI * 0.5
	_ambience("amb_hangar", -7.0, 1.5)
	_music("build", -15.0, 2.0)
	var zoom0: float = L._zoom_user
	L._zoom_user = zoom0 * 0.72
	L.intro_focus = L.at_room("hangar", Vector3(6.5, 0.75, 9.5))
	_extra_pods()
	await _fade(0.0, 1.0)
	_class_to_pods()
	await _shot("7_hangar")
	_pod_ready = true
	goal("YOUR SIM POD: E TO CLIMB IN", L.at_room("hangar", Vector3(1.3, 0, 8.4)))
	while not _pod_used and not _demo:
		await get_tree().process_frame
	goal("")
	_one_shot("pod_close")
	L.intro_focus = Vector3.INF
	L._zoom_user = zoom0
	await _fade(1.0, 0.7)
	await _wait(0.8)
	_music("", -15.0, 0.6)
	_ambience("", -7.0, 0.6)


## The five more pods, for the class's eight (the intro only: nothing's kept).
func _extra_pods() -> void:
	var r: IsoRoom = L.rooms.filter(func(q): return q.data["name"] == "hangar")[0]
	var at := [[1.3, 6.2, 90], [1.3, 4.0, 90], [8.4, 13.3, 0], [10.9, 13.3, 0], [13.4, 13.3, 0]]
	_pods_left = [Vector3(2.8, 0, 12.8), Vector3(2.8, 0, 10.6)]
	for a in at:
		r._place(IsoRoom.prop_path("simpod"), {"p": "simpod", "at": [a[0], a[1]], "yaw": a[2]})
		_pods_left.append(Vector3(2.9, 0, a[1]) if a[2] == 90 else Vector3(a[0], 0, 11.8))


## One by one, each to a pod and in.
func _class_to_pods() -> void:
	var n := 0
	for id in cast:
		var w: IsoWalker = cast[id]
		var to: Vector3 = L.at_room("hangar", _pods_left[n % _pods_left.size()])
		get_tree().create_timer(0.6 + n * 0.9).timeout.connect(func():
			if is_instance_valid(w):
				w.go(L.nav_path(w.position, L.open_spot(to)))
				w.arrived.connect(func():
					w.set_meta("hidden", true)
					w.visible = false, CONNECT_ONE_SHOT))
		n += 1


func _slide_tex(which: String) -> Texture2D:
	if _slide_vp != null:
		_slide_vp.queue_free()
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 256)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_slide_vp = vp
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.07, 0.13)
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	var blue := Color(0.35, 0.7, 1.0)
	var red := Color(1.0, 0.36, 0.3)
	var txt := func(t: String, at: Vector2, sz: int, col: Color):
		var l: Label = L._label(t, sz, col)
		l.position = at
		vp.add_child(l)
	var bar := func(at: Vector2, w: float, col: Color):
		var r := ColorRect.new()
		r.color = col
		r.position = at
		r.size = Vector2(w, 20)
		vp.add_child(r)
	match which:
		"teams":
			txt.call("SIMULATOR EXERCISE: 4 v 4, TWO ROUNDS", Vector2(170, 10), 26, Color.WHITE)
			txt.call("FLIGHT 1", Vector2(90, 60), 26, blue)
			txt.call("KAGARI
TSUKIKAGE
HAYABUSA
%s" % String(Pilots.me.get("callsign", "YOU")), Vector2(90, 96), 24, blue)
			txt.call("FLIGHT 2", Vector2(530, 60), 26, red)
			txt.call("SHIRASAGI
KOGARASHI
IBUKI
SHIGURE", Vector2(530, 96), 24, red)
		"range":
			txt.call("DAMAGE BY RANGE", Vector2(280, 10), 26, Color.WHITE)
			txt.call("MACHINE GUN", Vector2(30, 66), 22, blue)
			bar.call(Vector2(230, 68), 74.0, Color(0.4, 0.95, 0.5))
			bar.call(Vector2(304, 68), 221.0, Color(0.95, 0.75, 0.3))
			bar.call(Vector2(525, 68), 245.0, Color(0.25, 0.3, 0.36))
			txt.call("LONG GUN", Vector2(30, 116), 22, blue)
			bar.call(Vector2(230, 118), 221.0, Color(0.4, 0.95, 0.5))
			bar.call(Vector2(451, 118), 319.0, Color(0.95, 0.75, 0.3))
			txt.call("0 m", Vector2(222, 150), 18, Color(0.7, 0.8, 0.9))
			txt.call("150", Vector2(288, 150), 18, Color(0.7, 0.8, 0.9))
			txt.call("450", Vector2(435, 150), 18, Color(0.7, 0.8, 0.9))
			txt.call("600", Vector2(509, 150), 18, Color(0.7, 0.8, 0.9))
			txt.call("1100 m", Vector2(725, 150), 18, Color(0.7, 0.8, 0.9))
			txt.call("GREEN: FULL DAMAGE   AMBER: FADING   GREY: BOUNCES OFF", Vector2(120, 196), 22, Color(0.8, 0.85, 0.9))
		"fits":
			txt.call("EACH TEAM", Vector2(320, 10), 26, Color.WHITE)
			txt.call("x2   SHIELD + MACHINE GUN", Vector2(120, 66), 26, blue)
			txt.call("x1   LONG SUPPORT GUN (BOTH HANDS)", Vector2(120, 112), 26, blue)
			txt.call("x1   SWORD + GUN: ONE GOOD CUT FINISHES ANYTHING", Vector2(120, 158), 22, blue)
	return vp.get_texture()


func _launch() -> void:
	LogBatch.out("INTRO2 to the simulator")
	if _demo and not _go_sim:
		L.get_tree().quit()
		return
	Game.mission_id = "intro_sim_1"
	Game.lobby_scene = L.scene_file_path
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	LoadingScreen.dark_next = true  # (the hatch shut: black, then the pod's screens boot into the sim: "embark": "boot", the Developer 2026-11-09)
	LoadingScreen.go.call_deferred(L.get_tree(), "res://main.tscn", LoadingScreen.mission_title("intro_sim_1"))


func _ch_pods() -> void:
	_fader.color.a = 1.0
	_dress("hardsuit")
	_her_outfit("hardsuit")
	var spots := [Vector3(4, 0, 9.5), Vector3(5.5, 0, 10.5), Vector3(7, 0, 9.5), Vector3(8.5, 0, 10.5), Vector3(5, 0, 12.5), Vector3(6.5, 0, 13), Vector3(8, 0, 12.5)]
	var n := 0
	for id in cast:
		_place(String(id), "hangar", spots[n], PI * 0.5).position = L.open_spot(L.at_room("hangar", spots[n]))
		n += 1
	_her_to("hangar", Vector3(9.5, 0, 12.0))
	L.kurenai.position = L.at_room("hangar", Vector3(3.0, 0, 9.5))
	L.kurenai.rotation.y = -PI * 0.5
	_one_shot("sim_down", -6.0)
	_ambience("amb_hangar", -7.0, 1.5)
	_music("pods", -12.0, 3.0)
	await _wait(1.6)
	await _fade(0.0, 1.2)
	await _shot("7_pods")
	var score: Dictionary = got("wins", SimBout.wins)
	var a := int(score.get("A", 0))
	var b := int(score.get("B", 0))
	await talk("i2_pods_win" if a > b else ("i2_pods_lose" if b > a else "i2_pods_draw"))
	await talk("i2_pods_end")
	_music("", -12.0, 1.0)  # (the room's gone quiet)
	await talk("i2_pods_cut")
	goal("")
	await _wait(1.0)
	_music("", -12.0, 1.4)
	await _fade(1.0, 1.4)
	_ambience("", -7.0, 1.4)


## A colour laid over the 3D only (the window and the words stay clean): the evening's warmth, the alarm's red.
func _tint(col: Color, t := 0.0) -> void:
	if _tint_layer == null:
		_tint_layer = CanvasLayer.new()
		_tint_layer.layer = -1
		add_child(_tint_layer)
		_tint_rect = ColorRect.new()
		_tint_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tint_rect.color = Color.WHITE
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		_tint_rect.material = mat
		_tint_layer.add_child(_tint_rect)
	if _pulse != null:
		_pulse.kill()
		_pulse = null
	if t <= 0.0:
		_tint_rect.color = col
	else:
		create_tween().tween_property(_tint_rect, "color", col, t)


## THE EVENING: the class in the rec room, the tremors nobody's worried about, the photo, a little time, and the klaxon (the Developer 2026-11-09).
const FREE_S := 75.0  # s of free time after the photo
func _ch_evening() -> void:
	_fader.color.a = 1.0
	_dress("casual")
	_her_outfit("casual")
	_tint(Color(0.9, 0.8, 0.7))
	_her_to("hangar", Vector3(7.2, 0, 11.0))
	L.kurenai.position = L.at_room("office", L.K_DESK_IN)
	_stand_class()
	for id in cast:
		var w: IsoWalker = cast[id]
		w.remove_meta("hidden")
		w.visible = true
		w.position = L.open_spot(L.at_room("rec", Vector3(randf_range(1.5, 5.0), 0, randf_range(1.5, 5.0))))
		var i: int = L.free_seat(["rec"])
		if i >= 0:
			L.seat_walker(w, i, false)
	_music("free", -16.0, 2.5)
	L.hint.visible = true
	await _fade(0.0, 1.2)
	await _shot("8_evening")
	var bed := _my_bed()
	goal("THE CLASS ARE IN THE REC ROOM", L.at_room("rec", Vector3(5.0, 0, 3.0)))
	if _demo:
		_her_to("rec", Vector3(5.0, 0, 3.0))
	var evening_said := false
	if "--intro2-photo" in OS.get_cmdline_user_args():
		await _class_photo()
		# (tests: the print on a bedroom's wall)
		var ir: IsoRoom = L.rooms.filter(func(q): return q.data["name"] == "bedroom1")[0]
		L.get_node("AwardsDisplay")._class_photo(ir, load(KeepsakePhoto.CLASS_ART))
		L.her.position = ir.position + Vector3(1.4, 0, 3.0)
		await get_tree().create_timer(1.5).timeout
		await _shot("11_wall")
		L.get_tree().quit()
		return
	var free_t: float = 3.0 if _demo else FREE_S  # (a little time to themselves, then the klaxon: the Developer 2026-11-09)
	while true:
		await get_tree().process_frame
		if evening_said and not _in_scene:
			free_t -= get_process_delta_time()
			if free_t <= 0.0 or (L.seat >= 0 and _is_bed(L.seat)) or (bed < 0 and L.room != null and String(L.room.data["name"]).begins_with("bedroom")):
				break
		if not evening_said and not _in_scene and not (L.panel != null and is_instance_valid(L.panel)) and L.room != null and String(L.room.data["name"]) == "rec":
			evening_said = true  # (the class call you over, once)
			_in_scene = true
			goal("")
			await talk("i2_evening")
			await talk("i2_tremor")
			await talk("i2_photo")
			await _class_photo()
			await talk("i2_evening_end")
			_in_scene = false
	goal("")
	L.hint.visible = false
	_music("", -16.0, 0.4)


## THE CLASS PHOTO: all eight squeezed in, the flash, the print (the anime picture, KeepsakePhoto); then it's yours.
func _class_photo() -> void:
	L.intro_hold = true  # (nobody walks out of the picture)
	L._ui.visible = false
	await _fade(1.0, 0.35)
	L.seat_locked = false
	if L.seat >= 0:
		L._sit_toggle()
	_stand_class()
	var c: Vector3 = L.at_room("rec", Vector3(5.2, 0, 3.2))
	var right := Vector3(cos(PI * 0.25), 0, -sin(PI * 0.25))
	var front := Vector3(sin(PI * 0.25), 0, cos(PI * 0.25))
	# the back row four, the front row four with you in the middle
	var order := ["shirasagi", "tsukikage", "kagari", "shigure", "ibuki", "", "hayabusa", "kogarashi"]
	var who: Array = []
	for i in order.size():
		var at: Vector3 = c + right * (((i % 4) - 1.5) * 0.6 + (0.0 if i >= 4 else 0.3)) + front * (0.45 if i >= 4 else -0.45)  # (the back row between the front row's heads)
		var w = L.her if order[i] == "" else cast[order[i]]
		w.position = at
		w.rotation.y = -PI * 0.75  # (facing the view)
		who.append(w)
		if w is IsoWalker:
			(w as IsoWalker).path.clear()
			(w as IsoWalker).remove_meta("hidden")
			(w as IsoWalker).visible = true
	var zoom0: float = L._zoom_user
	L._zoom_user = 2.4
	L.intro_focus = c + Vector3(0, 0.72, 0)
	await get_tree().create_timer(0.7).timeout
	await _fade(0.0, 0.35)
	await get_tree().create_timer(1.1).timeout
	var tags := []
	for w in who:
		if w is IsoWalker and (w as IsoWalker)._label != null:
			tags.append((w as IsoWalker)._label)
			(w as IsoWalker)._label.visible = false
	var hint_was: bool = L.hint.visible
	L.hint.visible = false
	KeepsakePhoto.grant_class_photo()
	# the flash, and the print
	_one_shot("shutter", -6.0)
	var flash := ColorRect.new()
	flash.color = Color.WHITE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(flash)
	var ft := create_tween()
	ft.tween_property(flash, "color:a", 0.0, 0.5)
	ft.tween_callback(flash.queue_free)
	await get_tree().create_timer(0.55).timeout
	await _print_shown(load(KeepsakePhoto.CLASS_ART))
	await _fade(1.0, 0.35)
	L.intro_hold = false
	L._ui.visible = true
	L.hint.visible = hint_was
	for t in tags:
		t.visible = true
	L.intro_focus = Vector3.INF
	L._zoom_user = zoom0
	L.her.position = L.at_room("rec", Vector3(5.2, 0, 4.2))
	for id in cast:
		var i2: int = L.free_seat(["rec"])
		if i2 >= 0:
			L.seat_walker(cast[id], i2, false)
	await _fade(0.0, 0.35)


## The photo held up: a print in its white border, a little crooked, for a moment.
func _print_shown(tex: Texture2D) -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var frame := ColorRect.new()
	frame.color = Color(0.94, 0.92, 0.87)
	frame.size = Vector2(440, 510)
	frame.position = (vs - frame.size) * 0.5
	frame.pivot_offset = frame.size * 0.5
	frame.rotation = deg_to_rad(-2.5)
	frame.modulate.a = 0.0
	_layer.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.position = Vector2(20, 20)
	pic.size = Vector2(400, 400)
	frame.add_child(pic)
	var cap: Label = L._label("All eight of us.", 22, Color(0.12, 0.12, 0.2))
	cap.position = Vector2(20, 440)
	cap.size = Vector2(400, 40)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_constant_override("outline_size", 0)
	frame.add_child(cap)
	var tw := create_tween()
	tw.tween_property(frame, "modulate:a", 1.0, 0.4)
	await tw.finished
	await _shot("10_photo")
	await get_tree().create_timer(0.3 if _demo else 3.5).timeout
	var tw2 := create_tween()
	tw2.tween_property(frame, "modulate:a", 0.0, 0.4)
	tw2.tween_callback(frame.queue_free)
	await tw2.finished


## THE ALARM, in the night: awake and running; Kurenai, and they're pilots.
func _ch_alarm() -> void:
	_tint(Color.WHITE)
	var resumed := _fader.color.a > 0.5  # (a quit in the alarm comes back to it)
	if resumed:
		_dress("casual")
		_her_outfit("casual")
		_her_to("rec", Vector3(5.0, 0, 3.0))
	if L.seat >= 0:
		L.seat_locked = false
		L._sit_toggle()
	L.kurenai.position = L.K_PODIUM
	L.kurenai.rotation.y = PI
	_stand_class()
	_siren = AudioStreamPlayer.new()
	_siren.bus = Game.sfx_bus()
	var st: AudioStream = load("res://audio/sfx/evac_siren.ogg")
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_siren.stream = st
	_siren.volume_db = -12.0
	add_child(_siren)
	if not _demo:
		_siren.play()
	create_tween().tween_property(_siren, "volume_db", -9.0, 1.0)
	# the class up and running, out of the rec room and down to the briefing room
	var n := 0
	for id in cast:
		var w: IsoWalker = cast[id]
		w.remove_meta("hidden")
		w.visible = true
		w.speed = IsoWalker.SPEED * 1.9
		w.go(L.nav_path(w.position, L.open_spot(L.at_room("briefing_v2", Vector3(2.0 + (n % 4) * 1.4, 0, 5.0 + (n / 4) * 1.4)))))
		n += 1
	_tint(Color(1.0, 0.5, 0.46))
	_pulse = create_tween().set_loops()
	_pulse.tween_property(_tint_rect, "color", Color(1.0, 0.82, 0.8), 0.9).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(_tint_rect, "color", Color(1.0, 0.5, 0.46), 0.9).set_trans(Tween.TRANS_SINE)
	if resumed:
		await _fade(0.0, 0.5)
	await _shot("9_alarm")
	L._pa.call_out("pa_i2_alarm", "All personnel to battle stations. This is not a drill. Cadets, report to the briefing room, now.", L._say)
	goal("TO THE BRIEFING ROOM. MOVE!", L.kurenai)
	if _demo:
		_her_to("briefing_v2", Vector3(4.0, 0, 6.5))
	await _until_near(L.kurenai.position, 6.0)
	goal("")
	_face_her(L.kurenai)
	create_tween().tween_property(_siren, "volume_db", -22.0, 1.0)  # (down under her voice, not gone)
	await talk("i2_alarm")
	await _shot("9_ready")
	create_tween().tween_property(_siren, "volume_db", -40.0, 1.0)
	await _fade(1.0, 0.8)
	if _pulse != null:
		_pulse.kill()
		_pulse = null
	_tint(Color.WHITE)
	_alarm_seats()
	await _fade(0.0, 0.7)
	await _alarm_briefing()
	create_tween().tween_property(_siren, "volume_db", -60.0, 1.4)
	await _fade(1.0, 1.4)
	await _caption("%s  -  ROOKIE PILOT" % String(Pilots.me.get("callsign", "CADET")), 3.0)
	await _wait(0.6)


## The class in their chairs for the real briefing (everyone snapped into place behind the fade).
func _alarm_seats() -> void:
	for id in cast:
		var w: IsoWalker = cast[id]
		w.speed = IsoWalker.SPEED
		L.free_seat_of(w)
		if w.seated:
			w.stand_up()
		var i: int = L.free_seat(["briefing_v2"])
		if i >= 0:
			L.seat_walker(w, i, false)
	_her_to("briefing_v2", Vector3(4.0, 0, 6.5))
	_seat_her("briefing_v2")
	L.seat_locked = true


## The game's own tactical briefing for THE ALARM on the wall (the Developer 2026-11-09: seismic contact, the breach, all wings, Hotaru).
func _alarm_briefing() -> void:
	if _demo and not _auto_talk:
		return
	var sc := BriefingScreen.open(L, MissionBoard.load_mission("story_alarm"), L, [])
	L._plotter = sc
	_shot_plotter()
	await sc.finished
	L._plotter = null
	L.brief_wall(null)
	L.seat_locked = false


func _shot_plotter() -> void:
	await _wait(9.0)
	await _shot("9_plotter")


## Straight on into the hangar: no lobby in between. The intro's over from here.
func _launch_alarm() -> void:
	LogBatch.out("INTRO2 to THE ALARM")
	clear()
	if _demo:
		L.get_tree().quit()
		return
	Game.mission_id = "story_alarm"
	Game.lobby_scene = L.scene_file_path
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	LoadingScreen.go.call_deferred(L.get_tree(), "res://main.tscn", LoadingScreen.mission_title("story_alarm"))


# ---------------------------------------------------------------- the lobby's calls

## E on one of the class, Yashiro or Kurenai in the free time: the game's own conversation (their line to open it). True: one of ours.
func on_talk(w: IsoWalker) -> bool:
	var lines: Array = []
	var cid := ""
	if _in_scene:
		return true
	var who_id := "yashiro" if w == yashiro else ""
	for id in cast:
		if cast[id] == w:
			who_id = id
	if chapter == "roam" and who_id != "" and not _talked.has(who_id):
		_talked[who_id] = true
		note("talked", _talked)
		_said[w.id] = 0
		_free_scene(who_id)
		return true
	if w == yashiro:
		lines = YASHIRO_CHAT
		cid = "yashiro"
	elif w == L.kurenai:
		lines = ["Free time means free time, cadet. You'll hear the call when I want you."]
		cid = "kurenai"
	else:
		for id in cast:
			if cast[id] == w:
				lines = CHAT[id]
				cid = id
				break
	if lines.is_empty():
		return false
	var n := int(_said.get(w.id, 0))
	_said[w.id] = n + 1
	var line := String(lines[n % lines.size()])
	w.say(line)
	L.open_char_chat(cid, line, func(secs: float): w.talk_t = secs, {"situation": SITUATION})
	return true


func _free_scene(who_id: String) -> void:
	_in_scene = true
	await talk("i2_free_" + who_id)
	_in_scene = false


## E on a terminal (ChibiLobby._use). The mission board in the free time: time for the lesson (the Developer 2026-11-06). True: dealt with here.
func use(kind: String) -> bool:
	if kind == "board" and chapter == "roam":
		_board_used = true
		return true
	if kind == "sim" and _pod_ready:
		_pod_ready = false
		_pod_used = true
		return true
	if kind in BLOCKED:
		L._say("BASE", "Not yet, cadet. Your class comes first.", 3.0)
		return true
	return false


## The other seven of the class in the quarters: free rooms and the roster's AI pilots' first, never a human's or a sealed one, and one left for you.
func _house_class() -> void:
	if L.quarters == null:
		return
	var rooms: Dictionary = Pilots.server["rooms"]
	var keys: Array = L.quarters.bedrooms.keys()
	keys.sort()
	var housed := {}
	for k in keys:
		var r: Dictionary = rooms.get(str(k), {})
		if String(r.get("id", "")).begins_with("cadet:"):
			housed[String(r["id"]).trim_prefix("cadet:")] = true
	var open_rooms := keys.filter(func(k):
		var r: Dictionary = rooms.get(str(k), {})
		return String(r.get("state", "free")) == "free" or bool(r.get("npc", false)))
	var has_mine := keys.any(func(k): return L.quarters.mine(k))
	for id in NAMES:
		if housed.has(id) or open_rooms.size() <= (0 if has_mine else 1):
			continue
		rooms[str(open_rooms.pop_front())] = {"pilot": NAMES[id], "id": "cadet:" + id, "state": "claimed"}
	if not forced():
		Pilots.save_server()
	L.quarters.refresh()
