class_name FiringSquad
extends CanvasLayer
## The court-martial and the firing squad (the Developer, 2026-10-11): what follows a REMOTE LOCKOUT
## (scripts/misconduct.gd). A chibi scene in the lounge's pixel-art style, modelled on FIREFLIES'
## funeral (scripts/funeral.gd): the execution yard behind the base's perimeter wall at dawn
## (assets/lounge/execution_yard.png, docs/art/execution_yard_job.json), overcast, wet concrete.
##
## The accused (the pilot's own chibi, blindfolded) stands at the post against the wall between two
## MPs. Col. Kuze stands at the tribunal's table and reads the court's findings outdoors, no PA
## (data/radio_lines_conduct.json fs_tr_*: recorded dry, then tools/voice/outdoors.py): the opening,
## "the charges", each charge the record bears (Misconduct.charges: desertion in the face of the
## enemy, wilful disobedience of a lawful command, abandoning post, wilful killing of non-combatants
## or unlawful attack on civilians, wilful attack on allied forces, wanton destruction of military
## property; always conduct prejudicial to good order and discipline), the verdict ("guilty on all
## charges") and the sentence ("death by firing squad, to be carried out immediately"). While he reads,
## the CHARGE SHEET (a typed military document: the accused's rank, name and callsign, the mission and
## the date, each charge's specification and its count) types itself out at the side of the screen;
## the finding and the sentence are stamped on it. Subtitled clip by clip (Japanese, English).
## Capt. Kurenai stands by the table, silent. The MPs step away. A muffled drum. The squad's sergeant:
## "Kamae!" (the rifles come down to the ready), "Nerae!" (levelled), "Ute!" (one ragged volley:
## the funeral's rifle reports, its echo bus). The accused drops to the knees and over. Silence and
## the wind. Kuze: "Strike this name from the roll." The fade; the card (EXECUTED BY FIRING SQUAD,
## STRUCK FROM THE ROLL, NOT ENTERED IN THE HALL OF HEROES); then the lounge (the EXECUTED card and a
## new pilot) or, as a debug scene, the menu.
## Grim and short (~70 s). Skippable (Space / Enter / Esc) only after the first time it's been seen
## (Pilots.account["seen_firing_squad"]); the debug scene always after SKIP_AFTER.
## Tests: --shots=<dir> saves fs_sheet / fs_aim / fs_volley / fs_fallen / fs_card (windowed only).

const BG := "res://assets/lounge/execution_yard.png"
const W := 1536.0
const H := 1024.0
const CHIBI_K := 0.78
const SKIP_AFTER := 4.0
const POST := Vector2(768, 382)  # the accused's feet, at the post
const TABLE := Vector2(300, 486)  # Kuze, beside the tribunal's table
const SQUAD_AT := Vector2(1000, 540)  # the squad's first man; the rest step back down the yard (SQUAD_STEP), all facing the post
const SQUAD_STEP := Vector2(24, 42)  # (low in the frame, three-quarter on: the rifles read, aimed up the yard at the wall)
## The levels: the funeral's own (the Developer, 2026-10-11: "the funeral is perfect"). Kuze's takes are
## normalised to pa_fu_kuze's loudness (-19.1 LUFS integrated) and played as it is (+1 dB, the Master
## bus, no echo bus: the outdoor slap is in the take); the sergeant's to st_fu_kamae's (-12.4 LUFS) at the
## funeral sergeant's -9 dB; each rifle's report as the funeral's (-5..-2 dB, its echo bus); the drum
## under the commands where the funeral's bugle sits under its volleys (~-22 LUFS); the wind ~23 dB
## under the words (measured: tools via ffmpeg ebur128; the takes were re-levelled in place).
const VOICE_DB := 1.0
const BARK_DB := -9.0
const DRUM_DB := -3.0
const WIND_DB := -4.0
const BOLTS_DB := -10.0
const SQUAD_N := 6
const TAIL := 1.55  # (tools/voice/outdoors.py's padding on every take: the words end this much before the file)
const VOICE := "res://audio/radio/%s.wav"
const SHOT_SFX := ["res://audio/sfx/funeral_shot_1.mp3", "res://audio/sfx/funeral_shot_2.mp3", "res://audio/sfx/funeral_shot_3.mp3",
	"res://audio/sfx/funeral_shot_4.mp3"]
const KUZE := {"head": "human", "head_row": "kuze_cap", "hair_style": 0, "hair": "#8a8a8e", "skin": 1, "eyes": "#3a3030", "suit": "#3e4632", "officer": true, "body": "male"}
const KURENAI := {"head": "human", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0", "suit": "#c0392b", "officer": true}
const GUARD := {"head": "human", "head_row": "army_helmet", "hair_style": 0, "hair": "#1e1a16", "skin": 1, "eyes": "#3a2a1a", "suit": "#5f6b42", "suit_base": "#4a5234", "plate": "#56603c", "glow": "#3a4030", "officer": false, "body": "male"}
const MP := {"head": "human", "head_row": "army_helmet", "hair_style": 0, "hair": "#1e1a16", "skin": 1, "eyes": "#3a2a1a", "suit": "#3a3f44", "suit_base": "#24282c", "plate": "#d8d8d0", "glow": "#3a3a3a", "officer": false, "body": "male"}
const SERGEANT := {"head": "human", "head_row": "army_helmet", "hair_style": 0, "hair": "#1e1a16", "skin": 2, "eyes": "#3a2a1a", "suit": "#6a7a4a", "suit_base": "#3e4630", "plate": "#5a6440", "glow": "#3a4030", "officer": false, "body": "male"}

var rec := {}
var t := 0.0
var host = null
var _log := true
var _first := true  # the first time it's seen: no skipping
var _debug := false
signal finished
var _done := false
var _shots_dir := ""
var _shot_taken := {}
var _stage: Node2D
var _people: Node2D
var _fx: Node2D
var _accused: ChibiSprite
var _kuze: ChibiSprite
var _sgt: ChibiSprite
var _mps: Array = []
var _squad: Array = []
var _flashes: Array = []  # [pos, t]
var _smoke: Array = []
var _voice: AudioStreamPlayer
var _bark: AudioStreamPlayer
var _drum: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _bolts: AudioStreamPlayer
var _shots: Array = []
var _plan: Array = []  # [t, what, arg]
var _caps: Array = []  # [from, to, ja, en]
var _charges: Array = []
var _sheet_n := -1  # charges typed so far (-1: the sheet's header only; -2: nothing yet)
var _sheet_t := 0.0  # when the latest part started typing
var _sheet := 0.0  # the sheet's slide (0 off, 1 on)
var _sheet_on := false
var _guilty := -1.0  # the stamps' times
var _sentence := -1.0
var _fade := 1.0
var _card := 0.0
var _card_at := INF
var _end_at := INF
var _fall_t := -1.0  # the volley's hit on the accused
var _volley_t := -1.0
var _keys: Array = []  # camera: [t, zoom, cx, cy]
var _mp_walk := -1.0


## In the real flow (scripts/firing_squad_scene.gd): the record from main.gd _court_martial.
func setup(record: Dictionary, shots_dir := "", debug := false) -> void:
	rec = record
	_shots_dir = shots_dir
	_debug = debug
	_first = not bool(Pilots.account.get("seen_firing_squad", false)) and not debug
	var who := "%s %s" % [rec.get("rank", "2ND LT."), rec.get("name", "")]
	_charges = Misconduct.charges(rec, "%s (\"%s\")" % [who, rec.get("callsign", "")] if String(rec.get("callsign", "")) != "" else who,
		Misconduct.pronouns(String(rec.get("body", "female"))))
	_build()


func _build() -> void:
	layer = 120
	ChibiSprite.room_off()  # (no lounge room's depth test here: see ChibiSprite.room_off)
	_stage = Node2D.new()
	add_child(_stage)
	var bg := Sprite2D.new()
	bg.texture = load(BG) if ResourceLoader.exists(BG) else null
	bg.centered = false
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stage.add_child(bg)
	_stage.add_child(_Draw.new(self, "under"))
	_people = Node2D.new()
	_people.y_sort_enabled = true
	_stage.add_child(_people)
	_fx = _Draw.new(self, "fx")
	_stage.add_child(_fx)
	add_child(_Draw.new(self, "over"))
	_cast()
	_voice = _player("", VOICE_DB)
	_bark = _player("", BARK_DB)
	_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
	_bark.bus = Game.voice_bus()
	_drum = _player("res://audio/sfx/fs_drum.mp3", DRUM_DB)
	_wind = _player("res://audio/sfx/fs_wind.mp3", WIND_DB)
	_bolts = _player("res://audio/sfx/fs_bolts.mp3", BOLTS_DB)
	if _wind.stream is AudioStreamMP3:
		(_wind.stream as AudioStreamMP3).loop = true
	var echo := Funeral._echo_bus()
	for i in SQUAD_N:
		var sp := AudioStreamPlayer.new()
		sp.bus = echo
		add_child(sp)
		_shots.append(sp)
	_build_plan()
	_build_camera()
	get_viewport().disable_3d = true
	_wind.play()
	if _log:
		LogBatch.out("FIRING SQUAD starts: %s %s \"%s\" (%s), %d charges: %s; the volley at %.1f s, the card at %.1f s" % [rec.get("rank", ""), rec.get("name", ""),
			rec.get("callsign", ""), rec.get("trigger", ""), _charges.size(), ", ".join(_charges.map(func(c): return "%s x%d" % [c["title"], int(c["count"])])),
			_volley_t, _card_at])


func _player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = Game.sfx_bus()
	if path != "" and ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _chibi(look: Dictionary, at: Vector2, face: Vector2) -> ChibiSprite:
	var c := ChibiSprite.new(Vector2i(80, 120), look)
	c.position = at
	c.scale = Vector2(CHIBI_K, CHIBI_K)
	c.face(face)
	_people.add_child(c)
	return c


func _cast() -> void:
	var look: Dictionary = rec.get("look", {})
	if look.is_empty():
		look = Chibi.default_look()
	_accused = _chibi(look, POST, Vector2(0, 1))
	_accused.chibi.blindfold = true  # (worn: on the head's own pixel grid, Chibi._update_pixel_head)
	_kuze = _chibi(KUZE, TABLE, Vector2(1, -0.35))
	_chibi(KURENAI, TABLE + Vector2(-120, 30), Vector2(1, -0.2))
	for side: float in [-1.0, 1.0]:
		_mps.append(_chibi(MP, POST + Vector2(side * 64, 14), Vector2(-side * 0.3, 1)))
	for i in SQUAD_N:
		var at := SQUAD_AT + SQUAD_STEP * i
		var g := _chibi(GUARD, at, POST - at)
		g.chibi.with_rifle()
		g.chibi.drill = "port"
		_squad.append(g)
	_sgt = _chibi(SERGEANT, SQUAD_AT + Vector2(150, 10), Vector2(-1, -0.6))


## The timeline, from the takes' own lengths: Kuze's reading, then the squad.
func _build_plan() -> void:
	var at := 4.0
	_plan.append([2.6, "sheet_in", ""])
	var reading := [["fs_tr_open", "head"], ["fs_tr_charges", ""]]
	for i in _charges.size():
		reading.append([String(_charges[i]["clip"]), "charge%d" % i])
	reading.append(["fs_tr_guilty", "guilty"])
	reading.append(["fs_tr_sentence", "sentence"])
	for r in reading:
		var id: String = r[0]
		_plan.append([at, "kuze", id])
		if String(r[1]) != "":
			_plan.append([at + 0.15, String(r[1]), ""])
		var l := _len(id)
		_cap(at, at + l + 0.3, id)
		at += l + 0.55
	_plan.append([at + 1.2, "sheet_out", ""])
	_plan.append([at + 1.6, "mps_go", ""])
	var sq := at + 4.2
	_plan.append([sq - 1.4, "drum", ""])
	_plan.append([sq, "sgt", "fs_sg_kamae"])
	_cap(sq, sq + 1.4, "fs_sg_kamae")
	_plan.append([sq + 0.35, "ready", ""])
	_plan.append([sq + 2.6, "sgt", "fs_sg_nerae"])
	_cap(sq + 2.6, sq + 4.0, "fs_sg_nerae")
	_plan.append([sq + 2.95, "level", ""])
	var ute := sq + 5.0
	_plan.append([ute, "sgt", "fs_sg_ute"])
	_cap(ute, ute + 1.2, "fs_sg_ute")
	_volley_t = ute + 0.38
	_plan.append([_volley_t, "volley", ""])
	_plan.append([_volley_t + 3.2, "port", ""])
	var strike := _volley_t + 5.5
	_plan.append([strike, "kuze", "fs_tr_strike"])
	_cap(strike, strike + _len("fs_tr_strike") + 0.3, "fs_tr_strike")
	_card_at = strike + _len("fs_tr_strike") + 4.0
	_end_at = _card_at + 7.0
	_plan.sort_custom(func(a, b): return float(a[0]) < float(b[0]))


## A take's spoken length (s): the file less outdoors.py's tail.
func _len(id: String) -> float:
	var p := VOICE % id
	if not ResourceLoader.exists(p):
		return 2.0
	return maxf((load(p) as AudioStream).get_length() - TAIL, 0.6)


func _cap(a: float, b: float, id: String) -> void:
	var d: Dictionary = _lines().get(id, {})
	_caps.append([a, b, String(d.get("ja", "")), String(d.get("en", ""))])


static var _lines_cache := {}


static func _lines() -> Dictionary:
	if _lines_cache.is_empty():
		var d = Mods.read_json("res://data/radio_lines_conduct.json")
		_lines_cache = (d.get("lines", {}) if d is Dictionary else {})
	return _lines_cache


func _build_camera() -> void:
	var mid := (_plan.filter(func(p): return p[1] == "sheet_out")[0][0]) as float
	_keys = [[0.0, 1.0, W * 0.5, H * 0.5], [2.6, 1.0, W * 0.5, H * 0.5], [6.0, 1.3, 560.0, 470.0], [mid - 1.0, 1.36, 600.0, 470.0],
		[mid + 2.5, 1.25, 880.0, 515.0], [_volley_t - 0.5, 1.25, 880.0, 510.0], [_volley_t + 3.2, 1.7, POST.x + 40.0, 450.0], [_card_at, 1.7, POST.x + 40.0, 450.0]]  # (still from the fall on)


func _process(dt: float) -> void:
	if _done:
		return
	t += dt
	while not _plan.is_empty() and t >= float(_plan[0][0]):
		var p: Array = _plan.pop_front()
		_do(String(p[1]), String(p[2]))
	_camera()
	if t < _card_at - 3.5:
		_fade = maxf(_fade - dt * 0.5, 0.0)
	else:
		_fade = minf(_fade + dt / 3.0, 1.0)
	_sheet = move_toward(_sheet, 1.0 if _sheet_on else 0.0, dt * 2.2)
	if t >= _card_at:
		_card = minf(_card + dt / 1.5, 1.0)
	if t >= _end_at - 1.6:
		_card = maxf(_card - dt / 1.5, 0.0)
	if t >= _end_at:
		finish()
		return
	_kuze.chibi.talking = _voice.playing
	_fall(dt)
	if _mp_walk >= 0.0:
		_mp_walk += dt
		for i in _mps.size():
			var mp: ChibiSprite = _mps[i]
			var side := -1.0 if i == 0 else 1.0
			var to := POST + (Vector2(-250, 40) if side < 0.0 else Vector2(-150, 150))  # (both off to the left: the squad has the right)
			var u := clampf(_mp_walk / 2.4, 0.0, 1.0)
			mp.position = (POST + Vector2(side * 64, 14)).lerp(to, u)
			mp.chibi.move = 0.6 if u < 1.0 else 0.0
			mp.face((to - mp.position) if u < 1.0 else (POST - mp.position))
	for i in range(_flashes.size() - 1, -1, -1):
		if t - float(_flashes[i][1]) > 0.14:
			_flashes.remove_at(i)
	for i in range(_smoke.size() - 1, -1, -1):
		if t - float(_smoke[i][1]) > 3.0:
			_smoke.remove_at(i)
	for c in get_children():
		if c is _Draw:
			c.queue_redraw()
	for c in _stage.get_children():
		if c is _Draw:
			c.queue_redraw()
	_test_shots()


func _do(what: String, arg: String) -> void:
	match what:
		"sheet_in":
			_sheet_on = true
			_sheet_n = -2
		"head":
			_sheet_n = -1
			_sheet_t = t
		"guilty":
			_guilty = t
		"sentence":
			_sentence = t
		"sheet_out":
			_sheet_on = false
		"mps_go":
			_mp_walk = 0.0
		"kuze":
			_play(_voice, arg)
		"sgt":
			_play(_bark, arg)
			if arg == "fs_sg_kamae" and _bolts.stream != null:
				_bolts.play()
		"drum":
			if _drum.stream != null:
				_drum.play()
		"ready", "level", "port":
			for g in _squad:
				g.chibi.drill = what
		"volley":
			_volley()
		_:
			if what.begins_with("charge"):
				_sheet_n = int(what.substr(6)) + 1
				_sheet_t = t
				if _log:
					LogBatch.out("FIRING SQUAD charge %d read at %.1f s: %s" % [_sheet_n, t, _charges[_sheet_n - 1]["title"]])


func _play(p: AudioStreamPlayer, id: String) -> void:
	var path := VOICE % id
	if ResourceLoader.exists(path):
		p.stream = load(path)
		p.play()
		DevFlags.note("firing_squad", id, p)


## Six rifles, near as one: each its own report, kick, flash and smoke; the drum cut dead.
func _volley() -> void:
	_drum.stop()
	for i in _squad.size():
		var d := randf_range(0.0, 0.09)
		var g: ChibiSprite = _squad[i]
		var sp: AudioStreamPlayer = _shots[i]
		var rp: String = SHOT_SFX[i % SHOT_SFX.size()]
		if ResourceLoader.exists(rp):
			sp.stream = load(rp)
			sp.pitch_scale = randf_range(0.95, 1.05)
			sp.volume_db = randf_range(-5.0, -2.0)  # (as the funeral's rifles)
		get_tree().create_timer(d).timeout.connect(func():
			if sp.stream != null:
				sp.play()
			g.chibi.drill_kick = 1.0
			var m := g.position + g.point_2d(g.chibi.muzzle_global()) * g.scale
			_flashes.append([m, t])
			_smoke.append([m, t]))
	_fall_t = t + 0.1
	if _log:
		LogBatch.out("FIRING SQUAD volley at %.1f s" % t)


## The accused: the hit (a jolt back against the post), dead at once (limp, head dropped, eyes shut:
## Chibi.dead), down onto the knees, then over onto the ground. Settled, the sprite's viewport stops
## rendering: one still frame, held through the card.
var _frozen := false


func _fall(_dt: float) -> void:
	if _fall_t < 0.0 or t < _fall_t or _frozen:
		return
	var a := t - _fall_t
	var spr: Sprite2D = _accused._spr
	spr.position.y = -3.0 * maxf(1.0 - a * 8.0, 0.0)
	if a > 0.08 and not _accused.chibi.dead:
		_accused.chibi.dead = true
	if a > 0.3 and not _accused.chibi.sitting:
		_accused.chibi.sitting = true
	var u := clampf((a - 0.9) / 0.5, 0.0, 1.0)
	u = u * u
	_accused.rotation = 1.45 * u
	_accused.position = POST + Vector2(16.0 * u, 30.0 * u)
	if a > 2.6:
		_frozen = true
		_accused._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (the last frame, held)
		_accused.chibi.process_mode = Node.PROCESS_MODE_DISABLED
		if _log:
			LogBatch.out("FIRING SQUAD the accused lies still at %.1f s" % t)


func _camera() -> void:
	var sw: Vector2 = get_viewport().get_visible_rect().size
	var fit := maxf(sw.x / W, sw.y / H)
	var z: float = _keys[0][1]
	var cx: float = _keys[0][2]
	var cy: float = _keys[0][3]
	for i in range(_keys.size() - 1):
		var a: Array = _keys[i]
		var b: Array = _keys[i + 1]
		if t >= float(a[0]) and t < float(b[0]):
			var u := smoothstep(float(a[0]), float(b[0]), t)
			z = lerpf(float(a[1]), float(b[1]), u)
			cx = lerpf(float(a[2]), float(b[2]), u)
			cy = lerpf(float(a[3]), float(b[3]), u)
			break
		elif t >= float(b[0]):
			z = float(b[1])
			cx = float(b[2])
			cy = float(b[3])
	var k := fit * z
	var half := sw * 0.5 / k
	cx = clampf(cx, half.x, W - half.x)
	cy = clampf(cy, half.y, H - half.y)
	_stage.scale = Vector2(k, k)
	_stage.position = sw * 0.5 - Vector2(cx, cy) * k


func _unhandled_input(e: InputEvent) -> void:
	if _done or t < SKIP_AFTER or _first:
		return
	if e is InputEventKey and e.pressed and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		if _log:
			LogBatch.out("FIRING SQUAD skipped at %.1f s" % t)
		finish()


func finish() -> void:
	if _done:
		return
	_done = true
	for p in [_voice, _bark, _drum, _wind]:
		p.stop()
	get_viewport().disable_3d = false
	if not _debug and not bool(Pilots.account.get("seen_firing_squad", false)):
		Pilots.account["seen_firing_squad"] = true
		Pilots.save_account()
	if _log:
		LogBatch.out("FIRING SQUAD done at %.1f s" % t)
	finished.emit()
	queue_free()


func _test_shots() -> void:
	if _shots_dir == "":
		return
	var sheet_t := float(_plan.filter(func(p): return p[1] == "sentence")[0][0]) + 1.5 if not _plan.filter(func(p): return p[1] == "sentence").is_empty() else -1.0
	for pair in [["yard", 2.0], ["sheet", _sentence + 1.6 if _sentence > 0.0 else INF], ["aim", _volley_t - 0.6], ["volley", _volley_t + 0.1],
			["fallen", _volley_t + 3.0], ["still", _volley_t + 9.0], ["card", _card_at + 3.0]]:
		if t >= float(pair[1]) and not _shot_taken.has(pair[0]):
			_shot_taken[pair[0]] = true
			DirAccess.make_dir_recursive_absolute(_shots_dir)
			var path := "%s/fs_%s.png" % [_shots_dir, pair[0]]
			if DisplayServer.get_name() != "headless":
				get_viewport().get_texture().get_image().save_png(path)
			print("FIRING SQUAD shot ", path)
	if sheet_t < 0.0:
		pass


# --- drawing ---

func draw_layer(ci: CanvasItem, which: String) -> void:
	match which:
		"under":
			_draw_under(ci)
		"fx":
			_draw_fx(ci)
		"over":
			_draw_over(ci)


## Under the people: the blood where the accused fell (small and dark: this is not about gore).
func _draw_under(ci: CanvasItem) -> void:
	if _fall_t < 0.0 or t < _fall_t + 1.6:
		return
	var a := clampf((t - _fall_t - 1.6) / 5.0, 0.0, 1.0)
	var c := POST + Vector2(30, 30)
	var pts := PackedVector2Array()
	for k in 16:
		var ang := k * TAU / 16.0
		pts.append(c + Vector2(cos(ang) * (6.0 + 16.0 * a), sin(ang) * (3.0 + 7.0 * a)))
	ci.draw_colored_polygon(pts, Color(0.22, 0.03, 0.03, 0.75))


func _draw_fx(ci: CanvasItem) -> void:
	for fl in _flashes:
		ci.draw_circle(fl[0], 6.0, Color(1.0, 0.85, 0.4, 0.9))
		ci.draw_circle(fl[0], 2.5, Color(1, 1, 0.9, 1))
	for sm in _smoke:
		var age := t - float(sm[1])
		var a := clampf(0.45 - age * 0.15, 0.0, 0.45)
		ci.draw_circle((sm[0] as Vector2) + Vector2(age * 4.0, -age * 10.0), 4.0 + age * 7.0, Color(0.8, 0.8, 0.78, a))


func _draw_over(ci: CanvasItem) -> void:
	var sw: Vector2 = get_viewport().get_visible_rect().size
	var f := ThemeDB.fallback_font
	ci.draw_rect(Rect2(0, 0, sw.x, sw.y * 0.07), Color.BLACK)
	ci.draw_rect(Rect2(0, sw.y * 0.93, sw.x, sw.y * 0.07), Color.BLACK)
	if t > 0.8 and t < 7.0:
		var a := clampf(minf(t - 0.8, 7.0 - t), 0.0, 1.0)
		ci.draw_string(f, Vector2(sw.x * 0.05, sw.y * 0.07 + 30), Lang.t("KITAYAMA AIRBASE  -  THE NORTH WALL  -  0547 HRS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.85, 0.8, a))
	if _sheet > 0.0:
		_draw_sheet(ci, f, sw)
	for c in _caps:
		if t >= float(c[0]) and t < float(c[1]):
			var y := sw.y * 0.865
			var full := sw.x * 0.5 if _sheet > 0.5 else sw.x * 0.88
			var tw := maxf(f.get_string_size(Lang.t(String(c[2])), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, f.get_string_size(Lang.t("\"%s\"" % c[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
			var w := minf(full, tw + 60.0)  # (as wide as the words: the squad's short commands don't cover the squad)
			var x := (sw.x * 0.03 + (full - w) * 0.5) if _sheet > 0.5 else (sw.x - w) * 0.5
			ci.draw_rect(Rect2(x, y - 24, w, 62), Color(0, 0, 0, 0.55))
			ci.draw_string(f, Vector2(x, y), Lang.t(String(c[2])), HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color("#e8e2cc"))
			ci.draw_string(f, Vector2(x, y + 26), Lang.t("\"%s\"" % c[3]), HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color("#c8d0d8"))
	ci.draw_rect(Rect2(Vector2.ZERO, sw), Color(0, 0, 0, _fade))
	if _card > 0.0:
		var c := Color(0.86, 0.84, 0.78, _card)
		var cy := sw.y * 0.32
		ci.draw_string(f, Vector2(0, cy), Lang.t("%s %s  \"%s\"" % [rec.get("rank", ""), rec.get("name", ""), rec.get("callsign", "")]), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 30, c)
		ci.draw_string(f, Vector2(0, cy + 44), Lang.t("EXECUTED BY FIRING SQUAD  -  %s" % rec.get("date", "")), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 18, Color(0.85, 0.3, 0.25, _card))
		ci.draw_string(f, Vector2(0, cy + 74), "銃殺刑  -  名簿より抹消", HORIZONTAL_ALIGNMENT_CENTER, sw.x, 18, Color(0.7, 0.7, 0.68, _card))
		ci.draw_string(f, Vector2(0, cy + 120), Lang.t("STRUCK FROM THE ROLL."), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 20, c)
		ci.draw_string(f, Vector2(0, cy + 148), Lang.t("NOT ENTERED IN THE HALL OF HEROES."), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 15, Color(0.6, 0.6, 0.58, _card))
	if not _first and t > SKIP_AFTER and _card <= 0.0 and _fade < 0.9:
		ci.draw_string(f, Vector2(sw.x - 260, sw.y - 14), Lang.t("SPACE: SKIP"), HORIZONTAL_ALIGNMENT_RIGHT, 240, 12, Color(0.6, 0.6, 0.6, 0.6))


const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]


## The charge sheet: a typed document, typing itself out as Kuze reads (the header with the opening,
## each charge with its clip), the finding and the sentence stamped on it.
func _draw_sheet(ci: CanvasItem, f: Font, sw: Vector2) -> void:
	var w := minf(sw.x * 0.42, 560.0)
	var h := sw.y * 0.8
	var x := sw.x - (w + sw.x * 0.03) * _sheet
	var y := sw.y * 0.09
	var r := Rect2(x, y, w, h)
	ci.draw_rect(Rect2(x + 5, y + 6, w, h), Color(0, 0, 0, 0.35))
	ci.draw_rect(r, Color("#e6dfcc"))
	for k in 6:
		ci.draw_line(Vector2(x, y + h * (0.12 + k * 0.16)), Vector2(x + w, y + h * (0.13 + k * 0.16)), Color(0.75, 0.7, 0.6, 0.35), 1.0)  # (the creases)
	ci.draw_rect(r, Color("#8a8270"), false, 1.0)
	if _sheet_n <= -2:
		return
	var ink := Color("#1d1b18")
	var dim := Color("#4a463e")
	var pad := 18.0
	var tx := x + pad
	var tw := w - pad * 2.0
	var ty := y + 26.0
	var mono := f
	ci.draw_string(mono, Vector2(tx, ty), Lang.t("NORTHERN FRONT COMMAND"), HORIZONTAL_ALIGNMENT_CENTER, tw, 13, dim)
	ci.draw_string(mono, Vector2(tx, ty + 18), Lang.t("GENERAL COURT-MARTIAL  -  CHARGE SHEET"), HORIZONTAL_ALIGNMENT_CENTER, tw, 15, ink)
	ci.draw_string(mono, Vector2(tx, ty + 36), "北部方面軍  軍法会議  起訴状", HORIZONTAL_ALIGNMENT_CENTER, tw, 12, dim)
	ci.draw_line(Vector2(tx, ty + 46), Vector2(tx + tw, ty + 46), ink, 1.0)
	ty += 66.0
	var head := "THE ACCUSED: %s %s, CALLSIGN \"%s\"\nMISSION: %s     DATE: %s" % [rec.get("rank", ""), rec.get("name", ""), rec.get("callsign", ""),
		rec.get("mission", ""), rec.get("date", "")]
	ty = _typed(ci, mono, head, tx, ty, tw, 12, ink, _sheet_t if _sheet_n == -1 else -100.0) + 8.0
	for i in mini(maxi(_sheet_n, 0), _charges.size()):
		var c: Dictionary = _charges[i]
		var since := _sheet_t if i == _sheet_n - 1 else -100.0
		var title := "CHARGE %s: %s%s" % [ROMAN[mini(i, ROMAN.size() - 1)], c["title"], ("  (%d COUNTS)" % int(c["count"])) if int(c["count"]) > 1 else ""]
		ty = _typed(ci, mono, title, tx, ty, tw, 12, ink, since) + 2.0
		ty = _typed(ci, mono, "Specification: " + String(c["spec"]), tx + 10.0, ty, tw - 10.0, 10, dim, since + 0.6 if since > 0.0 else since) + 8.0
	if _guilty > 0.0:
		_stamp(ci, mono, "FINDING: GUILTY ON ALL CHARGES", Vector2(tx + tw * 0.5, ty + 18), t - _guilty, Color(0.12, 0.12, 0.12))
		ty += 44.0
	if _sentence > 0.0:
		_stamp(ci, mono, "SENTENCE: DEATH BY FIRING SQUAD", Vector2(tx + tw * 0.5, ty + 18), t - _sentence, Color(0.72, 0.08, 0.06))
		var a := clampf((t - _sentence - 0.6) * 2.0, 0.0, 1.0)
		ci.draw_string(mono, Vector2(tx, ty + 46), Lang.t("TO BE CARRIED OUT IMMEDIATELY."), HORIZONTAL_ALIGNMENT_CENTER, tw, 11, Color(0.72, 0.08, 0.06, a))
		ci.draw_string(mono, Vector2(tx, ty + 76), Lang.t("COL. KUZE, PRESIDENT OF THE COURT"), HORIZONTAL_ALIGNMENT_RIGHT, tw, 10, Color(dim, a))


## Text typed out from `since` (s; < 0: all of it), word-wrapped to `w`. Returns the y below it.
func _typed(ci: CanvasItem, f: Font, text: String, x: float, y: float, w: float, size: int, col: Color, since: float) -> float:
	text = Lang.t(text)
	var n := text.length() if since < -50.0 else clampi(int((t - since) * 70.0), 0, text.length())
	var shown := text.substr(0, n)
	var lines := []
	for para in shown.split("\n"):
		var line := ""
		for word in Lang.pieces(para):
			var trial := line + word if line != "" else word.trim_prefix(" ")
			if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w and line != "":
				lines.append(line)
				line = word.trim_prefix(" ")
			else:
				line = trial
		lines.append(line)
	for i in lines.size():
		ci.draw_string(f, Vector2(x, y + i * (size + 4)), Lang.t(String(lines[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return y + lines.size() * (size + 4)


## A rubber stamp: slammed on (big and faint, then down to size), a box round it, a little rotated.
func _stamp(ci: CanvasItem, f: Font, text: String, c: Vector2, age: float, col: Color) -> void:
	var k := 1.0 + 0.6 * maxf(1.0 - age * 6.0, 0.0)
	var a := clampf(age * 6.0, 0.0, 0.9)
	var size := int(15 * k)
	var tw := f.get_string_size(Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_set_transform(c, -0.05, Vector2.ONE)
	ci.draw_rect(Rect2(-tw * 0.5 - 8, -size - 4, tw + 16, size + 14), Color(col, a), false, 2.0)
	ci.draw_string(f, Vector2(-tw * 0.5, 2), Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class _Draw:
	extends Node2D
	var f
	var which := ""

	func _init(owner_f, w: String) -> void:
		f = owner_f
		which = w

	func _draw() -> void:
		f.draw_layer(self, which)
