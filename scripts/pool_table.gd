class_name PoolTable
extends Control
## The 8-ball table (a full-screen panel over the lounge): the top-down pixel-art table drawn at 3x
## (assets/pool: tools/pool_bake.py), the balls, the cue, a short ghost aim line, both teams' groups,
## the power meter and the spin dot. It doesn't run the game: its owner (scripts/pool_game.gd) hands
## it the state (show) and the playback of each shot (play: PoolRules.apply_shot's frames and events,
## replayed at 60 fps with the sounds by impact speed), and it hands back my shot (signal shot).
##
## Controls: the mouse aims (the cue ball toward the pointer); hold the left button to draw the cue
## back (the power swings up and back down: release at the top), release to strike; Shift: fine aim;
## the wheel or W / S: follow / draw spin; A / D: nudge the aim; ball in hand: move the cue ball and
## click to place it (right click picks it up again). Esc / LEAVE TABLE: leave.

signal shot(s: Dictionary)
signal aim_changed(a: float, p: float, spot: Vector2)
signal fold

const PX := 3.0
const TBL := Vector2(20, 30)  # the table image's top left (low-res pixels)
const F := TBL + Vector2(18, 18)  # the felt's origin: table units = low-res pixels
const TEX_TABLE := "res://assets/pool/table_top.png"
const TEX_BALLS := "res://assets/pool/balls.png"
const TEX_CUE := "res://assets/pool/cue.png"
const SFX := {
	"click": ["res://audio/pool/pool_click_1.wav", "res://audio/pool/pool_click_2.wav", "res://audio/pool/pool_click_3.wav", "res://audio/pool/pool_click_4.wav"],
	"break": ["res://audio/pool/pool_break_1.wav", "res://audio/pool/pool_break_2.wav"],
	"cue": ["res://audio/pool/pool_cue_1.wav", "res://audio/pool/pool_cue_2.wav", "res://audio/pool/pool_cue_3.wav"],
	"rail": ["res://audio/pool/pool_cushion_1.wav", "res://audio/pool/pool_cushion_3.wav"],
	"pocket": ["res://audio/pool/pool_pocket_1.wav", "res://audio/pool/pool_pocket_2.wav", "res://audio/pool/pool_pocket_3.wav"],
	"chalk": ["res://audio/pool/pool_chalk_1.wav", "res://audio/pool/pool_chalk_2.wav"],
}
const TEAM_COL := [Color(0.55, 0.95, 0.7), Color(1.0, 0.72, 0.38)]
const CHARGE_T := 1.5  # seconds for the power to swing up (and as long back down)

var names: Array = []
var my_seat := -1
var speed := 1.0  # playback speed (tests run fast)
var _g: Dictionary = {}
var _mine := false
var _balls := PackedVector2Array()
var _mode := "idle"  # idle | place | aim | charge | strike
var _angle := 0.0
var _power := 0.0
var _spin := 0.0
var _spot := Vector2.INF
var _charge_t := 0.0
var _strike_t := 0.0
var _mouse := Vector2(200, 72)
var _remote := {}  # another shooter's aim: {a, p, spot, shown_a}
var _frames := PackedVector2Array()
var _events: Array = []
var _ev_i := 0
var _play_t := 0.0
var _after: Dictionary = {}  # [g, mine] once the playback is done
var _pocketing: Array = []  # [ball, pocket pos, t]
var _shake := 0.0
var _banner := ""
var _banner_t := 0.0
var _log: Array = []
var _status := ""
var _tex_table: Texture2D
var _tex_balls: Texture2D
var _tex_cue: Texture2D
var _players: Array = []
var _streams := {}
var _rng := RandomNumberGenerator.new()
var _aim_sent_t := 0.0
var _last_click_frame := -1


func setup(seat_names: Array, me: int) -> void:
	names = seat_names
	my_seat = me
	_rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_ALL
	_tex_table = load(TEX_TABLE)
	_tex_balls = load(TEX_BALLS)
	_tex_cue = load(TEX_CUE)
	var fb := Button.new()
	fb.text = "LEAVE TABLE"
	fb.add_theme_font_override("font", Game.font)
	fb.add_theme_font_size_override("font_size", 14)
	fb.focus_mode = Control.FOCUS_NONE
	fb.position = Vector2(1130, 668)
	fb.pressed.connect(func(): fold.emit())
	add_child(fb)
	for i in 5:
		var p := AudioStreamPlayer.new()
		p.bus = Game.sfx_bus()
		add_child(p)
		_players.append(p)


# --- the owner's side ---

## The table at rest: g's balls; mine: it's my seat's shot.
func show_state(g: Dictionary, mine: bool, status := "") -> void:
	if playing():
		_after = {"g": g, "mine": mine, "status": status}
		return
	_g = g
	_mine = mine and not bool(g.get("over", false))
	_status = status
	_balls = PoolRules.balls_view(g)
	_remote = {}
	var was := _mode
	if _mine:
		_mode = "place" if bool(g["bih"]) else "aim"
		_spot = Vector2.INF
		_power = 0.0
		if bool(g["bih"]):
			_balls[0] = PoolRules.OFF if not PoolRules.valid_spot(g, _mouse) else _mouse
		if was == "idle":
			_snd("chalk", 0.35)
			if not bool(g["bih"]):
				_angle = (_mouse - PoolRules.pos(g, 0)).angle() if _mouse.distance_to(PoolRules.pos(g, 0)) > 2.0 else _angle
	else:
		_mode = "idle"
	queue_redraw()


## Replay a shot (PoolRules.apply_shot's result), then rest on g_after.
func play(res: Dictionary, g_after: Dictionary, mine_after: bool, status := "") -> void:
	if playing():  # (a shot arriving mid-playback: finish this one at once)
		_finish_play()
	_frames = res["frames"]
	_events = res["events"]
	_ev_i = 0
	_play_t = 0.0
	_after = {"g": g_after, "mine": mine_after, "status": status}
	_mode = "idle"
	_mine = false
	_remote = {}
	_last_click_frame = -1
	var v: Dictionary = res.get("summary", {})
	if v.get("break", false):
		_shake = 1.0
		_banner_show("BREAK!")
	queue_redraw()


func playing() -> bool:
	return not _frames.is_empty()


func busy() -> bool:
	return playing() or _mode == "strike"


## Another seat aiming (the net's pl_aim, or a bot thinking).
func remote_aim(a: float, p: float, spot := Vector2.INF) -> void:
	if playing():
		return
	if _remote.is_empty():
		_remote = {"a": a, "p": p, "spot": spot, "shown_a": a}
	else:
		_remote["a"] = a
		_remote["p"] = p
		_remote["spot"] = spot
	queue_redraw()


func say(text: String) -> void:
	_log.append(text)
	if _log.size() > 4:
		_log.pop_front()
	queue_redraw()


func banner(text: String) -> void:
	_banner_show(text)


func _banner_show(t: String) -> void:
	_banner = t
	_banner_t = 1.6


## Tests: a shot through the same path as a release of the mouse (the strike, then the signal).
func test_shoot(s: Dictionary) -> void:
	if not _mine or busy():
		return
	if s.has("cx"):
		_spot = Vector2(int(s["cx"]) / PoolRules.Q, int(s["cy"]) / PoolRules.Q)
	_angle = int(s["a"]) / 10000.0
	_power = int(s["p"]) / 1000.0
	_spin = int(s.get("s", 0)) / 100.0
	_strike()


# --- every frame ---

func _process(dt: float) -> void:
	if playing():
		_play_t += dt * speed
		var f := mini(int(_play_t * 60.0), _frames.size() / 16 - 1)
		for i in 16:
			_balls[i] = _frames[f * 16 + i]
		while _ev_i < _events.size() and int(_events[_ev_i][0]) <= f:
			_event(_events[_ev_i], f)
			_ev_i += 1
		if f >= _frames.size() / 16 - 1:
			_finish_play()
	elif _mode == "charge":
		_charge_t += dt
		var ph := fmod(_charge_t, CHARGE_T * 2.0) / CHARGE_T
		_power = ph if ph <= 1.0 else 2.0 - ph
		_power = maxf(_power, 0.0)
	elif _mode == "strike":
		_strike_t += dt * speed
		if _strike_t >= 0.09:
			_mode = "idle"
			_mine = false
			shot.emit(PoolRules.make_shot(_angle, maxf(_power, 0.01), _spin, _spot))
	if not _remote.is_empty():
		_remote["shown_a"] = lerp_angle(float(_remote["shown_a"]), float(_remote["a"]), minf(dt * 10.0, 1.0))
	for pk in _pocketing:
		pk[2] += dt * speed
	_pocketing = _pocketing.filter(func(pk): return pk[2] < 0.3)
	if _shake > 0.0:
		_shake = maxf(_shake - dt * 2.6, 0.0)
	if _banner_t > 0.0:
		_banner_t -= dt
	if _mine and _mode in ["aim", "charge"]:
		_aim_sent_t += dt
		if _aim_sent_t > 0.12:
			_aim_sent_t = 0.0
			aim_changed.emit(_angle, _power, _spot)
	queue_redraw()


func _finish_play() -> void:
	_frames = PackedVector2Array()
	_events = []
	var a := _after
	_after = {}
	if not a.is_empty():
		show_state(a["g"], a["mine"], a["status"])


func _event(e: Array, f: int) -> void:
	var kind := String(e[1])
	var spd := float(e[4])
	match kind:
		"cue":
			if not bool(_after.get("g", {}).get("last", {}).get("break", false)):
				_snd("cue", clampf(spd / PoolRules.V_MAX * 1.4, 0.25, 1.0))
		"ball":
			if int(e[2]) == 0 and bool(_after.get("g", {}).get("last", {}).get("break", false)) and _last_click_frame < 0:
				_snd("break", 1.0)
				_last_click_frame = f
			elif f != _last_click_frame and spd > 6.0:
				_last_click_frame = f  # (one click a frame: a cluster of contacts is one sound)
				_snd("click", clampf(spd / 360.0, 0.08, 1.0))
		"rail":
			if spd > 18.0:
				_snd("rail", clampf(spd / 300.0, 0.15, 1.0))
		"pocket":
			_pocketing.append([int(e[2]), PoolRules.POCKETS[int(e[3])], 0.0])
			_snd("pocket", 0.9)


func _snd(kind: String, vol: float) -> void:
	var list: Array = SFX.get(kind, [])
	if list.is_empty() or DisplayServer.get_name() == "headless":
		return
	var path := String(list[_rng.randi() % list.size()])
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	if _streams[path] == null:
		return
	var best: AudioStreamPlayer = _players[0]
	for p in _players:
		if not (p as AudioStreamPlayer).playing:
			best = p
			break
	best.stream = _streams[path]
	best.volume_db = linear_to_db(vol) - 3.0
	best.pitch_scale = _rng.randf_range(0.94, 1.07)
	best.play()


# --- input ---

func _to_table(p: Vector2) -> Vector2:
	return p / PX - F


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var t := _to_table(event.position)
		if _mode == "aim" and Input.is_key_pressed(KEY_SHIFT):
			_angle += event.screen_relative.x * 0.0015  # fine aim
		elif _mode == "aim":
			var c := PoolRules.pos(_g, 0) if _spot == Vector2.INF else _spot
			if t.distance_to(c) > 1.0:
				_angle = (t - c).angle()
		_mouse = t
		if _mode == "place":
			var p := Vector2(clampf(t.x, PoolRules.R, PoolRules.W - PoolRules.R), clampf(t.y, PoolRules.R, PoolRules.H - PoolRules.R))
			if bool(_g.get("kitchen", false)):
				p.x = minf(p.x, PoolRules.KITCHEN)
			_balls[0] = p
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _mode == "place":
				if PoolRules.valid_spot(_g, _balls[0]):
					_spot = _balls[0]
					_mode = "aim"
					_angle = (PoolRules.FOOT - _spot).angle() if bool(_g.get("kitchen", false)) else _angle
				else:
					say("Can't place it there.")
			elif _mode == "aim":
				_mode = "charge"
				_charge_t = 0.0
				_power = 0.0
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if _mode == "charge":
				_mode = "aim"
				_power = 0.0
			elif _mode == "aim" and bool(_g.get("bih", false)):
				_mode = "place"
				_spot = Vector2.INF
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_spin = clampf(_spin + 0.25, -1.0, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_spin = clampf(_spin - 0.25, -1.0, 1.0)
		accept_event()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _mode == "charge":
			if _power < 0.02:
				_mode = "aim"
			else:
				_strike()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed) or not _mine:
		return
	match event.keycode:
		KEY_W, KEY_UP:
			_spin = clampf(_spin + 0.25, -1.0, 1.0)
		KEY_S, KEY_DOWN:
			_spin = clampf(_spin - 0.25, -1.0, 1.0)
		KEY_A, KEY_LEFT:
			_angle -= 0.004
		KEY_D, KEY_RIGHT:
			_angle += 0.004
		_:
			return
	get_viewport().set_input_as_handled()


func _strike() -> void:
	_mode = "strike"
	_strike_t = 0.0


# --- drawing ---

func _draw() -> void:
	var font: Font = Game.font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.9))
	var sh := Vector2.ZERO
	if _shake > 0.0:
		sh = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 7.0 * _shake * _shake
	draw_set_transform(sh, 0.0, Vector2(PX, PX))
	draw_rect(Rect2(TBL + Vector2(3, 5), Vector2(324, 180)), Color(0, 0, 0, 0.45))  # (the table's shadow on the floor)
	if _tex_table:
		draw_texture(_tex_table, TBL)
	if _g.is_empty():
		draw_set_transform(Vector2.ZERO)
		return
	# The ghost line (mine) under the balls.
	if _mine and _mode in ["aim", "charge"]:
		_ghost()
	# Balls: shadows, then the balls (whole pixels), the ones dropping into a pocket shrinking.
	for i in 16:
		var p: Vector2 = _balls[i]
		if p.x < -500.0:
			continue
		var at := (F + p - Vector2(PoolRules.R, PoolRules.R)).round()
		draw_texture_rect_region(_tex_balls, Rect2(at + Vector2(1, 1), Vector2(8, 8)), Rect2(16 * 8, 0, 8, 8))
	for i in 16:
		var p: Vector2 = _balls[i]
		if p.x < -500.0:
			continue
		var at := (F + p - Vector2(PoolRules.R, PoolRules.R)).round()
		var mod := Color(1, 1, 1)
		if i == 0 and _mode == "place" and not PoolRules.valid_spot(_g, p):
			mod = Color(1, 0.45, 0.45, 0.8)
		draw_texture_rect_region(_tex_balls, Rect2(at, Vector2(8, 8)), Rect2(i * 8, 0, 8, 8), mod)
	for pk in _pocketing:
		var k := 1.0 - float(pk[2]) / 0.3
		var s := maxf(8.0 * k, 1.0)
		var c: Vector2 = F + Vector2(pk[1]) - Vector2(s, s) * 0.5
		draw_texture_rect_region(_tex_balls, Rect2(c.round(), Vector2(s, s).round()), Rect2(int(pk[0]) * 8, 0, 8, 8), Color(0.6, 0.6, 0.6, k))
	# The cue.
	if not playing():
		if _mine and _mode in ["aim", "charge", "strike"]:
			_cue(PoolRules.pos(_g, 0) if _spot == Vector2.INF else _spot, _angle, _power, sh)
		elif not _mine and not _remote.is_empty() and float(_remote.get("p", 0.0)) >= 0.0:
			var spot: Vector2 = _remote["spot"]
			var cpos := spot if spot != Vector2.INF else PoolRules.pos(_g, 0)
			if spot != Vector2.INF:
				var at2 := (F + cpos - Vector2(PoolRules.R, PoolRules.R)).round()
				draw_set_transform(sh, 0.0, Vector2(PX, PX))
				draw_texture_rect_region(_tex_balls, Rect2(at2, Vector2(8, 8)), Rect2(0, 0, 8, 8), Color(1, 1, 1, 0.85))
			if not bool(_g["in"][0]) or spot != Vector2.INF:
				_cue(cpos, float(_remote["shown_a"]), float(_remote["p"]), sh)
	draw_set_transform(Vector2.ZERO)
	_hud(font)


func _ghost() -> void:
	var c := PoolRules.pos(_g, 0) if _spot == Vector2.INF else _spot
	var d := Vector2.from_angle(_angle)
	var r := PoolRules.ray(_g, c, d)
	var end: Vector2 = r["at"]
	var col := Color(0.95, 0.95, 0.85, 0.55)
	var n := int(c.distance_to(end) / 3.0)
	for k in range(1, n):
		if k % 2 == 0:
			draw_rect(Rect2((F + c + d * k * 3.0).round(), Vector2(1, 1)), col)
	if int(r["ball"]) >= 0:
		var gb := (F + end).round()
		draw_arc(gb, PoolRules.R, 0.0, TAU, 14, Color(1, 1, 1, 0.5), 1.0)
		var ob := PoolRules.pos(_g, int(r["ball"]))
		var od := (ob - end).normalized()
		var legal: bool = int(r["ball"]) in PoolRules.targets(_g) or not bool(_g["broken"])
		var oc := Color(0.6, 1.0, 0.6, 0.7) if legal else Color(1.0, 0.4, 0.35, 0.8)
		for k in range(2, 7):
			draw_rect(Rect2((F + ob + od * k * 3.0).round(), Vector2(1, 1)), oc)
		var cd := (d - od * d.dot(od)).normalized()  # the cue ball's tangent line (a hint)
		for k in range(2, 5):
			draw_rect(Rect2((F + end + cd * k * 3.0).round(), Vector2(1, 1)), Color(0.85, 0.85, 1.0, 0.35))


func _cue(c: Vector2, a: float, p: float, sh: Vector2) -> void:
	var pull := 3.0 + p * 26.0
	if _mode == "strike" and _mine:
		pull = lerpf(3.0 + _power * 26.0, 0.0, minf(_strike_t / 0.09, 1.0))
	var d := Vector2.from_angle(a)
	var tip := F + c - d * (PoolRules.R + pull)
	draw_set_transform(sh + tip * PX, a, Vector2(PX, PX))
	draw_texture(_tex_cue, Vector2(-120, -2))
	draw_set_transform(sh, 0.0, Vector2(PX, PX))


func _hud(font: Font) -> void:
	var seats := names.size()
	# Teams along the top: names, group, the balls still up.
	for team in 2:
		var x := 60.0 if team == 0 else 700.0
		var who: Array = []
		for s in seats:
			if s % 2 == team:
				who.append(String(names[s]))
		var grp := String(_g["groups"][team])
		var at_table := int(_g["turn"]) == team and not bool(_g["over"])
		var col: Color = TEAM_COL[team]
		var head := ("TEAM %s  " % ["A", "B"][team] if seats == 4 else "") + " & ".join(who)
		if at_table:
			draw_rect(Rect2(x - 10, 6, 530, 50), Color(col, 0.12))
			draw_string(font, Vector2(x - 6, 30), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col)
		draw_string(font, Vector2(x + 10, 30), Lang.t(head), HORIZONTAL_ALIGNMENT_LEFT, 340, 18, col)
		draw_string(font, Vector2(x + 360, 30), Lang.t({"solid": "SOLIDS", "stripe": "STRIPES", "": "open table"}[grp]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.9, 0.95) if grp != "" else Color(0.6, 0.65, 0.7))
		if grp != "":
			var bx := x + 10.0
			for b in range(1, 16):
				if PoolRules.group_of(b) != grp:
					continue
				var down := bool(_g["in"][b])
				draw_texture_rect_region(_tex_balls, Rect2(bx, 36, 16, 16), Rect2(b * 8, 0, 8, 8), Color(1, 1, 1, 0.22 if down else 1.0))
				bx += 20.0
			draw_texture_rect_region(_tex_balls, Rect2(bx + 8, 36, 16, 16), Rect2(8 * 8, 0, 8, 8), Color(1, 1, 1, 1.0 if PoolRules.left_in_group(_g, grp) == 0 else 0.3))
	# Whose shot / what to do, the power meter and the spin dot.
	var line := _status
	if bool(_g["over"]):
		var w := int(_g["winner"])
		line = "%s WIN%s  (%s)    Esc / LEAVE TABLE" % [_team_name(w), "" if seats == 4 or w < 0 else "S", _g["why"]]
	elif playing():
		line = ""
	elif _mine:
		match _mode:
			"place":
				line = "BALL IN HAND%s: move the cue ball, click to place it" % ("  (behind the line for the break)" if bool(_g["kitchen"]) else "")
			"aim":
				line = "YOUR SHOT: aim with the mouse, hold the left button for power, release to shoot"
			"charge":
				line = "Release to shoot   (right click: cancel)"
	if line != "":
		draw_string(font, Vector2(60, 660), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, 1040, 16, Color(1, 0.85, 0.4) if _mine or bool(_g["over"]) else Color(0.6, 0.85, 1.0))
	if _mine and _mode in ["aim", "charge", "strike"]:
		var bar := Rect2(60, 676, 300, 14)
		draw_rect(bar.grow(2), Color(0, 0, 0, 0.7))
		var pw := _power if _mode != "strike" else _power
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * pw, bar.size.y)), Color(0.4, 0.9, 0.45).lerp(Color(1.0, 0.35, 0.25), pw))
		for k in range(1, 10):
			draw_rect(Rect2(bar.position.x + bar.size.x * k / 10.0, bar.position.y, 1, bar.size.y), Color(0, 0, 0, 0.4))
		draw_string(font, Vector2(bar.end.x + 12, 689), Lang.t("POWER"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.85, 0.9))
		var sc := Vector2(467, 683)
		draw_circle(sc, 11.0, Color(0.92, 0.9, 0.84))
		draw_arc(sc, 11.0, 0.0, TAU, 20, Color(0.2, 0.2, 0.2), 1.5)
		draw_circle(sc + Vector2(0, -_spin * 7.0), 2.6, Color(0.85, 0.15, 0.15))
		draw_string(font, Vector2(487, 689), Lang.t("SPIN %s  (wheel / W S)    Shift: fine aim" % ("follow" if _spin > 0.01 else ("draw" if _spin < -0.01 else "centre"))), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.85, 0.9))
	# The log, in the right-hand column under the title and who's at the table.
	draw_string(font, Vector2(1048, 96), Lang.t("8-BALL POOL"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.45, 0.85, 1.0))
	var sy := 122.0
	for s in seats:
		var at_cue := int(_g["shooter"]) == s and not bool(_g["over"])
		draw_string(font, Vector2(1048, sy), Lang.t(("> " if at_cue else "   ") + String(names[s]) + ("  (you)" if s == my_seat else "")), HORIZONTAL_ALIGNMENT_LEFT, 220, 13, Color(TEAM_COL[s % 2], 1.0 if at_cue else 0.55))
		sy += 17.0
	var ly := sy + 18.0
	for i in _log.size():
		var t := String(_log[i])
		var col2 := Color(0.92, 0.95, 0.85, 0.45 + 0.55 * float(i + 1) / _log.size())
		draw_multiline_string(font, Vector2(1048, ly), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, 220, 13, 4, col2)
		ly += 16.0 * ceilf(font.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 214.0) + 10.0
	if _banner_t > 0.0:
		var a := minf(_banner_t / 0.3, 1.0)
		var bw := font.get_string_size(Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_rect(Rect2(640 - bw * 0.5 - 24, 290, bw + 48, 58), Color(0.05, 0.04, 0.08, 0.78 * a))
		draw_string_outline(font, Vector2(640 - bw * 0.5, 333), Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0, 0, 0, a))
		draw_string(font, Vector2(640 - bw * 0.5, 333), Lang.t(_banner), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 0.85, 0.3, a))


func _team_name(team: int) -> String:
	if team < 0:
		return "NOBODY"
	if names.size() == 4:
		return "TEAM %s" % ["A", "B"][team]
	return String(names[team])
