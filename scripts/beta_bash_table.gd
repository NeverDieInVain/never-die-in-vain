class_name BetaBashTable
extends Control
## The BETA-BASH table (a full-screen panel over the lounge): the felt, both sides' active monster
## and bench as pixel tokens, their active cards in full at the sides, KOs, and the action bar.
## It doesn't run the game: it plays the events the rules engine (BetaBash.apply) produced, one
## by one (a lunge, a hit flash, the damage number, a KO drop, a swap slide), then shows the view
## they end on, and offers the moves its owner (scripts/lounge_beta_bash.gd) says are legal.
## Everything is drawn in _draw (a few dozen rects and one atlas): cheap.

signal act(a: Dictionary)
signal fold

const TABLE := Rect2(250, 34, 780, 566)
const ACTIVE := [Rect2(560, 300, 160, 140), Rect2(560, 84, 160, 140)]  # [mine, theirs]: index by _pos(side)
const BENCH := [[Rect2(318, 330, 110, 96), Rect2(852, 330, 110, 96)], [Rect2(318, 104, 110, 96), Rect2(852, 104, 110, 96)]]
const SFX := {
	"hit": ["res://audio/sfx/paint_splat_1.wav", "res://audio/sfx/paint_splat_2.wav", "res://audio/sfx/paint_splat_3.wav"],
	"crit": ["res://audio/sfx/claw_hit_1.mp3", "res://audio/sfx/claw_hit_2.mp3"],
	"ko": ["res://audio/sfx/popup_clank_1.wav", "res://audio/sfx/popup_clank_2.wav"],
	"swap": ["res://audio/lounge/door_open.mp3"],
	"deal": ["res://audio/sfx/mag_seat_1.mp3"],
	"heal": ["res://audio/lounge/tap.mp3"],
	"win": ["res://audio/lounge/vend.mp3"],
	"lose": ["res://audio/lounge/flush.mp3"],
	"miss": ["res://audio/sfx/hop_kick_1.ogg"],
}

var me := 0  # my side in the match (drawn at the bottom); -1: a spectator (tests)
var names := ["", ""]
var disp: Array = []  # BetaBash.view: what's on the table now
var legal: Array = []  # my moves once the events have played ([] = not my turn)
var waiting := ""  # the line while it's not my turn ("KAGARI is thinking...")
var over := false
var result := ""
var _q: Array = []  # events still to play
var _cur: Dictionary = {}
var _t := 0.0
var _dur := 0.0
var _hp := {}  # token key -> HP shown (eases toward the view's)
var _off := {}  # token key -> offset (lunges, the KO drop)
var _flash := {}  # token key -> flash left (s)
var _float: Array = []  # [pos, text, colour, age]
var _banner := ""
var _banner_t := 0.0
var _log: Array = []  # the last lines
var _art: Texture2D
var _cards: Array = []  # [mine, theirs] BetaBashCard
var _holo: Array = []  # holo overlays on the active tokens [mine, theirs]
var _buttons: Array = []
var _bar: HBoxContainer
var _sfx: AudioStreamPlayer
var _streams := {}
var _rng := RandomNumberGenerator.new()


func setup(my_side: int, side_names: Array, view: Array) -> void:
	me = my_side
	names = side_names
	disp = view
	_rng.randomize()
	_art = load(BetaBashCard.ART)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in 2:
		var c := BetaBashCard.new()
		c.size = Vector2(320, 450)
		c.scale = Vector2(0.66, 0.66)
		c.position = Vector2(1046, 300) if i == 0 else Vector2(22, 40)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		_cards.append(c)
		var h := BetaBashCard.holo_rect()
		h.visible = false
		add_child(h)
		_holo.append(h)
	_bar = HBoxContainer.new()
	_bar.position = Vector2(250, 640)
	_bar.add_theme_constant_override("separation", 8)
	add_child(_bar)
	for i in 4:
		var b := Button.new()
		b.add_theme_font_override("font", Game.font)
		b.add_theme_font_size_override("font_size", 14)
		b.custom_minimum_size = Vector2(186, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_press.bind(i))
		_bar.add_child(b)
		_buttons.append(b)
	var fb := Button.new()
	fb.text = "FOLD"
	fb.add_theme_font_override("font", Game.font)
	fb.add_theme_font_size_override("font_size", 14)
	fb.focus_mode = Control.FOCUS_NONE
	fb.position = Vector2(1100, 660)
	fb.pressed.connect(func(): fold.emit())
	add_child(fb)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = Game.sfx_bus()
	_sfx.volume_db = -8.0
	add_child(_sfx)
	_sync_view(true)


## Events to play (BetaBash.apply's), then the moves I may make (legal) or what we wait for.
func play(events: Array, my_legal: Array, wait_text := "") -> void:
	_q.append_array(events)
	legal = my_legal
	waiting = wait_text
	_refresh_bar()


## Straight to a view (a net resync), once the queue has played out.
func snap(view: Array) -> void:
	if busy():
		_q.append({"k": "sync", "v": view})
		return
	disp = view
	_sync_view(true)


func busy() -> bool:
	return not _q.is_empty() or not _cur.is_empty()


func say(text: String) -> void:
	_log.append(text)
	if _log.size() > 3:
		_log.pop_front()
	queue_redraw()


# --- playing events ---

func _process(dt: float) -> void:
	if _cur.is_empty() and not _q.is_empty():
		_start(_q.pop_front())
	if not _cur.is_empty():
		_t += dt
		_animate()
		if _t >= _dur:
			if _cur.has("v"):
				disp = _cur["v"]
				_sync_view(false)
			_cur = {}
			_off.clear()
			if _q.is_empty():
				_refresh_bar()
	for k in _hp.keys():  # HP bars ease toward the view
		var want := float(_view_hp(k))
		_hp[k] = move_toward(float(_hp[k]), want, dt * 160.0)
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - dt
		if _flash[k] <= 0.0:
			_flash.erase(k)
	for f in _float:
		f[3] += dt
	_float = _float.filter(func(f): return f[3] < 1.3)
	if _banner_t > 0.0:
		_banner_t -= dt
	_place_holo()
	queue_redraw()


func _start(e: Dictionary) -> void:
	_cur = e
	_t = 0.0
	var s := int(e.get("s", 0))
	var who := String(names[s])
	match String(e["k"]):
		"atk":
			_dur = 0.95
			var c := BetaBash.card(String(e["id"]))
			say("%s's %s: %s" % [who, c.get("name", "?"), e["name"]])
		"swap":
			_dur = 0.6
			_snd("swap")
			say("%s %s %s out, %s in." % [who, "is shoved:" if e.get("forced", false) else "swaps:", BetaBash.card(e["from"]).get("name", "?"), BetaBash.card(e["to"]).get("name", "?")])
		"ko":
			_dur = 0.9
			_snd("ko")
			say("%s's %s is knocked out!" % [who, BetaBash.card(e["id"]).get("name", "?")])
			_banner_show("KNOCKED OUT!")
		"send":
			_dur = 0.45
			_snd("deal")
			say("%s sends out %s." % [who, BetaBash.card(e["id"]).get("name", "?")])
		"draw":
			_dur = 0.2
		"heal":
			_dur = 0.45
			_snd("heal")
			_floater(s, "+%d" % int(e["n"]), Color(0.5, 1.0, 0.55))
		"charge":
			_dur = 0.4
			_floater(s, "CHARGED", Color(1.0, 0.8, 0.3))
		"boost":
			_dur = 0.4
			_floater(s, "BOOST +%d" % int(e["n"]), Color(0.7, 0.8, 1.0))
		"stance":
			_dur = 0.45
			_floater(s, String(e["text"]).to_upper(), Color(0.85, 0.85, 1.0))
		"recoil":
			_dur = 0.4
			_flash[_key(s, -1)] = 0.25
			_floater(s, "-%d recoil" % int(e["n"]), Color(1.0, 0.6, 0.5))
		"burn":
			_dur = 0.55
			_flash[_key(s, -1)] = 0.3
			_floater(s, "-%d burn" % int(e["n"]), Color(1.0, 0.5, 0.2))
			say("%s's %s burns." % [who, BetaBash.card(_active_id(s)).get("name", "?")])
		"splash":
			_dur = 0.5
			_snd("hit")
			for b in 2:
				_flash[_key(s, b)] = 0.3
		"stunned":
			_dur = 0.7
			say("%s's %s is stunned and loses the turn!" % [who, BetaBash.card(e["id"]).get("name", "?")])
			_banner_show("STUNNED!")
		"say":
			_dur = 0.6 if not e.has("banner") else 1.0
			say(String(e["text"]))
			if e.has("banner"):
				_banner_show(String(e["banner"]))
		"win":
			_dur = 1.6
			over = true
			result = "win" if s == me else ("lose" if me >= 0 else "")
			_snd("win" if s == me or me < 0 else "lose")
			_banner_show("%s WINS!" % who)
			say("%s wins the match." % who)
		_:
			_dur = 0.2


func _animate() -> void:
	if String(_cur.get("k", "")) != "atk":
		if String(_cur.get("k", "")) == "ko":
			var e := _cur
			_off[_key(int(e["s"]), -1 if not e.get("bench", false) else 0)] = Vector2(0, 40.0 * minf(_t / _dur, 1.0))
		return
	var s := int(_cur["s"])
	var toward := -1.0 if _pos(s) == 0 else 1.0  # mine lunges up, theirs down
	var k := minf(_t / 0.25, 1.0) if _t < 0.25 else maxf(1.0 - (_t - 0.25) / 0.3, 0.0)
	_off[_key(s, -1)] = Vector2(0, toward * 60.0 * k)
	if _t >= 0.25 and not _cur.get("_hit", false):
		_cur["_hit"] = true
		var tgt := _key(1 - s, -1)
		if _cur["miss"]:
			_floater(1 - s, "MISS", Color(0.8, 0.8, 0.8))
			_snd("miss")
		elif String(_cur["blocked"]) == "dodge":
			_floater(1 - s, "DODGED", Color(0.6, 0.9, 1.0))
			_snd("miss")
		elif int(_cur["dmg"]) > 0:
			_flash[tgt] = 0.3
			_floater(1 - s, "-%d" % int(_cur["dmg"]), Color(1.0, 0.35, 0.3) if not _cur["x2"] else Color(1.0, 0.85, 0.2), 1.6 if _cur["x2"] else 1.0)
			_snd("crit" if _cur["x2"] else "hit")
			if _cur["x2"]:
				_banner_show("WEAK SPOT! x2")
			if String(_cur["blocked"]) == "guard":
				_floater(1 - s, "GUARDED", Color(0.8, 0.85, 1.0))
		elif String(_cur["blocked"]) == "guard":
			_floater(1 - s, "GUARDED", Color(0.8, 0.85, 1.0))


func _banner_show(t: String) -> void:
	_banner = t
	_banner_t = 1.1


func _floater(s: int, text: String, col: Color, big := 1.0) -> void:
	var r: Rect2 = ACTIVE[_pos(s)]
	_float.append([r.get_center() + Vector2(_rng.randf_range(-30, 30), -30), text, col, 0.0, big])


func _snd(kind: String) -> void:
	var list: Array = SFX.get(kind, [])
	if list.is_empty() or DisplayServer.get_name() == "headless":
		return
	var p := String(list[_rng.randi() % list.size()])
	if not _streams.has(p):
		_streams[p] = load(p) if ResourceLoader.exists(p) else null
	if _streams[p] == null:
		return
	_sfx.stream = _streams[p]
	_sfx.pitch_scale = _rng.randf_range(0.95, 1.08)
	_sfx.play()


# --- the view ---

func _pos(side: int) -> int:
	return 0 if side == me or (me < 0 and side == 0) else 1


func _key(side: int, bench: int) -> String:
	return "%d%s" % [side, "a" if bench < 0 else str(bench)]


func _active_id(side: int) -> String:
	var a: Array = disp[side]["a"]
	return String(a[0]) if not a.is_empty() else ""


func _view_hp(k: String) -> int:
	var side := int(k.substr(0, 1))
	var v: Dictionary = disp[side]
	if k.ends_with("a"):
		return int(v["a"][1]) if not (v["a"] as Array).is_empty() else 0
	var b := int(k.substr(1))
	return int(v["b"][b][1]) if b < (v["b"] as Array).size() else 0


func _sync_view(snap: bool) -> void:
	for side in 2:
		for k in [_key(side, -1), _key(side, 0), _key(side, 1)]:
			if snap or not _hp.has(k):
				_hp[k] = float(_view_hp(k))
		var id := _active_id(side)
		var c: BetaBashCard = _cards[_pos(side)]
		if id == "":
			c.visible = false
		elif String(c.card.get("id", "")) != id:
			c.visible = true
			c.show_card(BetaBash.card(id), BetaBash.elements())
	# Token swaps: the keys stay, the ids change: snap the bars of any token whose card changed.
	for side in 2:
		var v: Dictionary = disp[side]
		var sig := str(v["a"].slice(0, 1)) + str((v["b"] as Array).map(func(b): return b[0]))
		if get_meta("sig%d" % side, "") != sig:
			set_meta("sig%d" % side, sig)
			for k in [_key(side, -1), _key(side, 0), _key(side, 1)]:
				_hp[k] = float(_view_hp(k))


func _place_holo() -> void:
	for side in 2:
		var id := _active_id(side)
		var h: ColorRect = _holo[_pos(side)]
		h.visible = id != "" and int(BetaBash.card(id).get("rarity", 1)) >= 4
		if h.visible:
			var r: Rect2 = ACTIVE[_pos(side)]
			h.position = r.position + _off.get(_key(side, -1), Vector2.ZERO)
			h.size = r.size


func _refresh_bar() -> void:
	var mine: bool = not busy() and not over and not legal.is_empty() and me >= 0
	var c: Dictionary = BetaBash.card(_active_id(me)) if me >= 0 else {}
	for i in 4:
		var b: Button = _buttons[i]
		var a := _action_for(i)
		b.disabled = not mine or a.is_empty() or not _in_legal(a)
		if i < 2:
			var atk: Array = c.get("attacks", [["-", 0, ""], ["-", 0, ""]])[i]
			b.text = "%d  %s%s" % [i + 1, atk[0], ("  %d" % int(atk[1])) if int(atk[1]) > 0 else ""]
			b.tooltip_text = String(atk[2])
		else:
			var bench: Array = disp[me]["b"] if me >= 0 else []
			var bi := i - 2
			b.text = "%d  SWAP: %s" % [i + 1, BetaBash.card(bench[bi][0]).get("name", "?") if bi < bench.size() else "-"]
			b.tooltip_text = "Swap your active with this bench monster (uses your turn)."
	queue_redraw()


func _action_for(i: int) -> Dictionary:
	return {"t": "atk", "i": i} if i < 2 else {"t": "swap", "b": i - 2}


func _in_legal(a: Dictionary) -> bool:
	for l in legal:
		if String(l["t"]) == String(a["t"]) and int(l.get("i", -1)) == int(a.get("i", -1)) and int(l.get("b", -1)) == int(a.get("b", -1)):
			return true
	return false


func _press(i: int) -> void:
	var a := _action_for(i)
	if busy() or over or not _in_legal(a):
		return
	legal = []
	_refresh_bar()
	act.emit(a)


## Tests: the move a key / button would make (the same path as a click).
func press(i: int) -> void:
	_press(i)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var i: int = [KEY_1, KEY_2, KEY_3, KEY_4].find(event.keycode)
		if i >= 0:
			_press(i)
			get_viewport().set_input_as_handled()


# --- drawing ---

func _draw() -> void:
	if disp.is_empty():
		return
	var f: Font = Game.font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.86))
	# The mess table: a wood rim, green felt, a worn centre line.
	draw_rect(TABLE.grow(10), Color(0.32, 0.2, 0.12))
	draw_rect(TABLE.grow(4), Color(0.45, 0.29, 0.16))
	draw_rect(TABLE, Color(0.13, 0.33, 0.22))
	for i in 12:  # felt texture: a few darker stripes, chunky pixels
		draw_rect(Rect2(TABLE.position.x, TABLE.position.y + i * 48 + 20, TABLE.size.x, 4), Color(0.11, 0.3, 0.2))
	draw_line(Vector2(TABLE.position.x + 20, 270), Vector2(TABLE.end.x - 20, 270), Color(0.8, 0.85, 0.7, 0.25), 2.0)
	_title(f)
	for side in 2:
		_side(f, side)
	# Floating numbers and words.
	for fl in _float:
		var a := 1.0 - maxf(float(fl[3]) - 0.8, 0.0) / 0.5
		var fs := int(22 * float(fl[4]))
		var p: Vector2 = fl[0] + Vector2(0, -40.0 * float(fl[3]))
		var tw := f.get_string_size(Lang.t(String(fl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, p - Vector2(tw * 0.5, 0), Lang.t(String(fl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, a))
		draw_string(f, p - Vector2(tw * 0.5, 0), Lang.t(String(fl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(fl[2], a))
	# The log.
	var y := 548.0
	for i in _log.size():
		var col := Color(0.92, 0.95, 0.85, 0.5 + 0.5 * float(i + 1) / _log.size())
		draw_string(f, Vector2(TABLE.position.x + 16, y + i * 17), Lang.t(String(_log[i])), HORIZONTAL_ALIGNMENT_LEFT, TABLE.size.x - 32, 14, col)
	# Whose turn.
	var line := ""
	if over:
		line = "YOU WIN!  Esc / FOLD to leave the table" if result == "win" else ("YOU LOSE.  Esc / FOLD to leave the table" if result == "lose" else "MATCH OVER")
	elif busy():
		line = ""
	elif not legal.is_empty():
		line = "YOUR TURN:  1 / 2 attack    3 / 4 swap"
	else:
		line = waiting
	if line != "":
		draw_string(f, Vector2(250, 628), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.85, 0.4) if not legal.is_empty() or over else Color(0.6, 0.85, 1.0))
	if _banner_t > 0.0:
		var a2 := minf(_banner_t / 0.3, 1.0)
		var bw := f.get_string_size(Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_rect(Rect2(640 - bw * 0.5 - 24, 244, bw + 48, 56), Color(0.05, 0.04, 0.08, 0.8 * a2))
		draw_string_outline(f, Vector2(640 - bw * 0.5, 286), Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0, 0, 0, a2))
		draw_string(f, Vector2(640 - bw * 0.5, 286), Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 0.85, 0.3, a2))


func _title(f: Font) -> void:
	draw_string(f, Vector2(TABLE.position.x, 26), Lang.t("BETA-BASH  /  ベータバッシュ"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.45, 0.85, 1.0))
	for side in 2:
		var top := _pos(side) == 1
		var v: Dictionary = disp[side]
		var x := 22.0 if top else 1046.0
		var y0 := 18.0 if top else 600.0
		draw_string(f, Vector2(x, y0 + 14), Lang.who(String(names[side])), HORIZONTAL_ALIGNMENT_LEFT, 212, 16, Color(1, 0.75, 0.35) if top else Color(0.6, 0.95, 0.7))
		var ko_t := "KOs  "
		draw_string(f, Vector2(x, y0 + 34), Lang.t(ko_t), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.85, 0.9))
		for k in BetaBash.KO_TO_WIN:
			var pip := Rect2(x + 40 + k * 20, y0 + 22, 14, 14)
			draw_rect(pip, Color(1, 0.8, 0.25) if k < int(v["ko"]) else Color(1, 1, 1, 0.15))
		draw_string(f, Vector2(x + 110, y0 + 34), Lang.t("deck %d" % int(v["deck"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.85, 0.9))
		if int(v["boost"]) > 0:
			draw_string(f, Vector2(x + 170, y0 + 34), "+%d" % int(v["boost"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.8, 1.0))


func _side(f: Font, side: int) -> void:
	var p := _pos(side)
	var v: Dictionary = disp[side]
	if not (v["a"] as Array).is_empty():
		var r: Rect2 = ACTIVE[p]
		_token(f, r, v["a"], _key(side, -1), true)
		if String(v.get("st", "")) != "":
			var st := String(v["st"])
			var sw := f.get_string_size(Lang.t(st), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var sy := r.end.y + 62  # (under the HP line)
			draw_rect(Rect2(r.get_center().x - sw * 0.5 - 6, sy - 13, sw + 12, 17), Color(0.1, 0.1, 0.2, 0.85))
			draw_string(f, Vector2(r.get_center().x - sw * 0.5, sy), Lang.t(st), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.9, 1.0))
	for b in (v["b"] as Array).size():
		_token(f, BENCH[p][b], v["b"][b], _key(side, b), false)


func _token(f: Font, r0: Rect2, mon: Array, key: String, big: bool) -> void:
	var c := BetaBash.card(String(mon[0]))
	if c.is_empty():
		return
	var r := Rect2(r0.position + _off.get(key, Vector2.ZERO), r0.size)
	var col := Color.html(String(BetaBash.elements().get(c["element"], "#888888")))
	var fl := float(_flash.get(key, 0.0))
	draw_rect(r.grow(4), Color(0.85, 0.7, 0.25) if int(c.get("rarity", 1)) < 4 else Color(0.75, 0.95, 1.0))
	draw_rect(r.grow(1), col)
	draw_rect(r.grow(-3), Color(0.95, 0.93, 0.88))
	if _art:
		var src := BetaBashCard.art_rect(_art, int(c["art"]))
		var inner := r.grow(-5)
		var s := minf(inner.size.x / src.size.x, inner.size.y / src.size.y)
		var ds := src.size * s
		draw_texture_rect_region(_art, Rect2(inner.get_center() - ds * 0.5, ds), src)
	if fl > 0.0 and int(fl * 20) % 2 == 0:
		draw_rect(r, Color(1, 1, 1, 0.7))
	# Name, element and HP bar under it.
	var fs := 15 if big else 12
	draw_string(f, Vector2(r.position.x, r.end.y + fs + 4), Lang.t(String(c["name"])), HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fs, Color(1, 1, 1))
	var hp := float(_hp.get(key, float(mon[1])))
	var mx := maxf(float(mon[2]), 1.0)
	var bar := Rect2(r.position.x, r.end.y + fs + 9, r.size.x, 8 if big else 6)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var frac := clampf(hp / mx, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color(0.35, 0.9, 0.4) if frac > 0.5 else (Color(1, 0.8, 0.25) if frac > 0.25 else Color(1, 0.3, 0.25)))
	if big:
		var t := "%d / %d HP   %s   weak: %s" % [roundi(hp), int(mon[2]), c["element"], c["weakness"]]
		draw_string(f, Vector2(r.position.x - 30, bar.end.y + 16), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, r.size.x + 60, 12, Color(0.85, 0.9, 0.85))
	else:
		draw_string(f, Vector2(r.position.x, bar.end.y + 13), Lang.t("%d HP" % roundi(hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.9, 0.85))
