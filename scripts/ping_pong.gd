class_name PingPong
extends Control
## PING-PONG at the rec room's table (the Developer 2026-10-30: "a pingpong timing game"): a side-on rally against the
## nearest roster pilot in the room (else a mechanic). Timing only: SPACE / click as the ball reaches your bat, the
## shrinking ring shows when. PERFECT (within 30 ms) smashes it back faster and harder to return, GOOD keeps the rally
## going, a late or early POOR floats it up for them to smash; a swing outside 140 ms either side misses. Every return
## quickens the rally. First to 11, two clear; serve changes every two points. Hard, as the game is: no assist.
## Opened by IsoGamesHost.open_pingpong; ESC closes it (the lobby's "closable" panels).

signal closed

const WIN := 11
const PERFECT := 0.03  # s either side of the ball's arrival
const GOOD := 0.07
const REACH := 0.14
const FLIGHT := 1.15  # s, hitter to the other bat at rally speed 1
const SPEED_MAX := 2.6
const RING_S := 0.55  # the timing ring closes over this long before the ball arrives
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const GREEN := Color(0.45, 1.0, 0.6)
const RED := Color(1.0, 0.3, 0.25)
const LINES_WIN := ["Ha! Again?", "Too slow, rookie.", "You'll get there. Maybe.", "That's a point for me."]
const LINES_LOSE := ["Hey, lucky shot!", "Okay, okay, I see you.", "Damn it!", "Where'd that come from?"]

var host  # IsoGamesHost (its roster pilot's walker says the odd line; the chat log takes the result)
var opp := {}  # {"name", "look", "skill" 0..1, "walker"}
var me_name := "YOU"
var me_look := {}

var score: Array[int] = [0, 0]  # me, them
var serves_me := true
var _serve_n := 0
var speed := 1.0
var rally := 0
var best := 0
var state := "serve"  # serve (mine: waiting for SPACE), toss, fly, point, over
var hitter := 0  # 0 me, 1 them: who hit the ball now in flight
var _t := 0.0
var _dur := 1.0
var _smash := false  # the shot in flight is a smash
var _float := false  # ... a floater (a POOR return: theirs to smash)
var _swung := false
var _pop := ["", Color.WHITE, 0.0]  # the quality call over my bat: text, colour, time left
var _msg := ""
var _trail: Array = []
var _rng := RandomNumberGenerator.new()
var _bat_t: Array[float] = [0.0, 0.0]  # each bat's swing animation, counting down
var _p_paddle: AudioStreamPlayer
var _p_table: AudioStreamPlayer
var _bounced := false
var _rematch: Button
var _close: Button
var _auto := "--pp-auto" in OS.get_cmdline_user_args()
var _auto_err := 0.0


func _ready() -> void:
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()
	_p_paddle = _sfx("res://audio/lounge/pp_paddle.wav")
	_p_table = _sfx("res://audio/lounge/pp_table.wav")
	_rematch = _button("REMATCH", _restart)
	_close = _button("CLOSE  (ESC)", func(): closed.emit())
	_restart()


func _sfx(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = Game.sfx_bus()
	p.stream = load(path)
	p.volume_db = -6.0
	add_child(p)
	return p


func _button(t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(f)
	b.visible = false
	add_child(b)
	return b


func _restart() -> void:
	score = [0, 0]
	_serve_n = 0
	serves_me = true
	best = 0
	_rematch.visible = false
	_close.visible = false
	_new_point()


func _new_point() -> void:
	speed = 1.0
	rally = 0
	_smash = false
	_float = false
	_trail.clear()
	serves_me = (_serve_n / 2) % 2 == 0
	if score[0] >= WIN - 1 and score[1] >= WIN - 1:  # (deuce: serve changes every point)
		serves_me = _serve_n % 2 == 0
	if serves_me:
		state = "serve"
		_msg = "YOUR SERVE: SPACE to toss, then hit it as it drops"
	else:
		state = "their_serve"
		_t = 0.0
		_dur = 0.9
		_msg = "%s TO SERVE" % String(opp["name"]).to_upper()


# --- the ball: hitter's bat, a bounce on the far half, the other bat ---

func _bat_x(who: int) -> float:
	return -1.32 if who == 0 else 1.32


## The ball's place at u (0..1 over the shot) in table units: x across (-1..1 the table), y up (0 the table top).
func _ball(u: float) -> Vector2:
	var x0 := _bat_x(hitter)
	var x1 := _bat_x(1 - hitter)
	var xb := 0.55 * signf(x1)  # the bounce
	var hb := 0.62  # (where the bounce falls in the shot)
	var h0 := 0.32 if not _smash else 0.42
	if u < hb:
		var k := u / hb
		var top := 0.55 if not _smash else 0.28  # (a smash comes in flat)
		if _float:
			top = 0.95
		return Vector2(lerpf(x0, xb, k), lerpf(h0, 0.0, k) + 4.0 * top * k * (1.0 - k))
	var k := (u - hb) / (1.0 - hb)  # (up off the table to the bat's height, 0.32)
	var top2 := 0.2 if not _smash else 0.08
	return Vector2(lerpf(xb, x1, k), lerpf(0.0, 0.32, k) + 4.0 * top2 * k * (1.0 - k))


func _launch(by: int, quality := "good") -> void:
	hitter = by
	_smash = quality == "perfect" or quality == "smash"
	_float = quality == "poor"
	var k := 1.18 if _smash else (0.9 if _float else 1.05)
	speed = clampf(speed * k * _rng.randf_range(0.97, 1.03), 0.8, SPEED_MAX)
	_dur = FLIGHT / speed
	_t = 0.0
	_swung = false
	_bounced = false
	state = "fly"
	_bat_t[by] = 0.18
	_p_paddle.pitch_scale = _rng.randf_range(0.94, 1.08) * (1.08 if _smash else 1.0)
	_p_paddle.play()
	rally += 1
	best = maxi(best, rally)


## Them, the ball reaching their bat: return it (a smash now and then, more off my floaters) or miss.
func _their_shot() -> void:
	var sk := float(opp["skill"])
	var miss := 0.03 + (speed - 1.0) * 0.32 * (1.15 - sk) + (0.28 * (1.25 - sk) if _smash else 0.0) - (0.04 if _float else 0.0)
	if _rng.randf() < clampf(miss, 0.02, 0.9):
		_point(0, "%s MISSES" % opp["name"].to_upper())
		return
	var smash := _rng.randf() < ((0.55 if _float else 0.1) * sk)
	_launch(1, "smash" if smash else "good")


func _point(to: int, why: String) -> void:
	score[to] += 1
	_serve_n += 1
	state = "point"
	_t = 0.0
	_dur = 1.3
	_msg = why
	var w = opp.get("walker")
	if is_instance_valid(w) and _rng.randf() < 0.35:
		w.say((LINES_WIN if to == 1 else LINES_LOSE)[_rng.randi() % 4], 2.0)
	if (score[0] >= WIN or score[1] >= WIN) and absi(score[0] - score[1]) >= 2:
		state = "over"
		var won: bool = score[0] > score[1]
		_msg = "%s  %d - %d" % ["YOU WIN" if won else "%s WINS" % opp["name"].to_upper(), score[0], score[1]]
		LogBatch.out("PING-PONG over %d-%d, best rally %d" % [score[0], score[1], best])
		if host != null:
			host.log_line("PING-PONG: %s %s %s %d-%d" % [me_name, "beat" if won else "lost to", opp["name"], maxi(score[0], score[1]), mini(score[0], score[1])])
		if is_instance_valid(w):
			w.say(LINES_LOSE[2] if won else "Good game. Come back when you've practised.", 3.0)
		_rematch.visible = true
		_close.visible = true


func _swing() -> void:
	if state == "serve":
		state = "toss"
		_t = 0.0
		_dur = 0.75  # the ball tossed up from the bat, back down at it
		_swung = false
		_msg = ""
		return
	if _swung or not (state == "fly" and hitter == 1 or state == "toss"):
		return
	var e := _t - _dur  # (negative: early)
	if e < -REACH:
		_swung = true
		_bat_t[0] = 0.18
		_call("WHIFF", RED)
		if state == "toss":
			_point(1, "MISSED THE SERVE")
		else:
			_point(1, "TOO EARLY")
		return
	_swung = true
	var q := "poor"
	if absf(e) <= PERFECT:
		q = "perfect"
		_call("PERFECT", GREEN)
	elif absf(e) <= GOOD:
		q = "good"
		_call("GOOD", CYAN)
	else:
		_call("LATE" if e > 0.0 else "EARLY", AMBER)
	if state == "toss":
		speed = 1.0
	_launch(0, q)


func _call(t: String, c: Color) -> void:
	_pop = [t, c, 0.8]


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var hit: bool = (e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_SPACE) \
		or (e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and state != "over")
	if hit:
		_swing()
		get_viewport().set_input_as_handled()


func _process(d: float) -> void:
	_t += d
	if _auto and (state == "serve" or (state == "toss" or state == "fly" and hitter == 1) and _t >= _dur + _auto_err):
		_swing()  # (--pp-auto: a test swinging for itself, a set error off the ball)
		_auto_err = _rng.randf_range(-0.09, 0.09)
	_pop[2] = maxf(0.0, float(_pop[2]) - d)
	_bat_t[0] = maxf(0.0, _bat_t[0] - d)
	_bat_t[1] = maxf(0.0, _bat_t[1] - d)
	match state:
		"toss":
			if _t > _dur + REACH and not _swung:
				_point(1, "MISSED THE SERVE")
		"fly":
			if not _bounced and _t / _dur >= 0.62:
				_bounced = true
				_p_table.pitch_scale = _rng.randf_range(0.95, 1.06)
				_p_table.play()
			if hitter == 0 and _t >= _dur:
				_their_shot()
			elif hitter == 1 and _t > _dur + REACH and not _swung:
				_point(1, "MISSED")
			if state == "fly":
				_trail.append(_ball(clampf(_t / _dur, 0.0, 1.0)))
				while _trail.size() > 7:
					_trail.pop_front()
		"point":  # (the beat after a point)
			if _t >= _dur:
				_new_point()
		"their_serve":
			if _t >= _dur:
				_msg = ""
				_launch(1, "good")
	position = Vector2.ZERO  # (on the lobby's CanvasLayer: no parent Control to anchor to)
	size = get_viewport_rect().size
	var vs := size
	_rematch.position = Vector2(vs.x * 0.5 - 170, vs.y * 0.8)
	_close.position = Vector2(vs.x * 0.5 + 20, vs.y * 0.8)
	queue_redraw()


# --- drawing: side on, the table across the middle ---

func _to_px(p: Vector2) -> Vector2:
	var w := minf(size.x * 0.56, size.y * 1.2)
	return Vector2(size.x * 0.5 + p.x * w * 0.5, size.y * 0.6 - p.y * w * 0.32)


func _draw() -> void:
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.01, 0.025, 0.04, 0.94))
	var f: Font = Game.font
	# the table: top, its front edge, the white lines, the net, the legs
	var a := _to_px(Vector2(-1, 0))
	var b := _to_px(Vector2(1, 0))
	var th := (b.x - a.x) * 0.025
	draw_rect(Rect2(a.x, a.y, b.x - a.x, th), Color(0.08, 0.3, 0.24))
	draw_line(a, b, Color(0.92, 0.95, 0.95), 2.0)
	for lx in [a.x + 8, b.x - 8]:
		draw_line(Vector2(lx, a.y + th), Vector2(lx, a.y + th + (b.x - a.x) * 0.2), Color(0.18, 0.2, 0.22), 6.0)
	var n := _to_px(Vector2(0, 0))
	var nh := (b.x - a.x) * 0.045
	draw_rect(Rect2(n.x - 2, n.y - nh, 4, nh), Color(0.85, 0.88, 0.9, 0.85))
	draw_line(Vector2(n.x, n.y - nh), n, Color(0.2, 0.22, 0.25), 1.0)
	draw_line(Vector2(0, a.y + th + (b.x - a.x) * 0.2), Vector2(vs.x, a.y + th + (b.x - a.x) * 0.2), Color(0.2, 0.3, 0.36), 1.0)
	# the players: portrait, name, bat
	for who in 2:
		var bx := _bat_x(who)
		var look: Dictionary = me_look if who == 0 else opp.get("look", {})
		var pp := _to_px(Vector2(bx * 1.08, 1.45))  # (above each end, clear of the ball's arc)
		var face := Rect2(pp - Vector2(52, 52), Vector2(104, 104))
		if not look.is_empty():
			draw_texture_rect(PilotPortrait.texture(look), face, false)
		else:
			draw_rect(face, Color(0.08, 0.1, 0.12))
		draw_rect(face, CYAN if who == 0 else AMBER, false, 2.0)
		var nm := me_name if who == 0 else String(opp["name"])
		draw_string(f, Vector2(face.position.x - 40, face.end.y + 22), Lang.who(nm.to_upper()), HORIZONTAL_ALIGNMENT_CENTER, face.size.x + 80, 18, CYAN if who == 0 else AMBER)
		# the bat: at the ball's height as it comes to it, a flick forward as it swings
		var by := 0.3
		if state in ["fly", "toss"] and (1 - hitter == who or state == "toss" and who == 0):
			by = _ball(clampf(_t / _dur, 0.0, 1.0)).y if state == "fly" else _toss_y()
		var sw: float = _bat_t[who] / 0.18
		var c := _to_px(Vector2(bx + (0.08 * sw if who == 0 else -0.08 * sw), by))
		var dir := 1.0 if who == 0 else -1.0
		draw_line(c + Vector2(-dir * 16, 14), c + Vector2(-dir * 4, 4), Color(0.55, 0.38, 0.22), 5.0)
		draw_circle(c, 13.0, Color(0.75, 0.12, 0.1) if who == 0 else Color(0.1, 0.12, 0.14))
	# the timing ring: closing on my bat as the ball comes
	if state == "fly" and hitter == 1 or state == "toss":
		var left := _dur - _t
		if left < RING_S and not _swung:
			var by := _ball(1.0).y if state == "fly" else 0.3
			var c := _to_px(Vector2(_bat_x(0), by))
			var r := 14.0 + 70.0 * maxf(left, 0.0) / RING_S
			var col := GREEN if absf(left) <= PERFECT else (CYAN if absf(left) <= GOOD else Color(1, 1, 1, 0.5))
			draw_arc(c, r, 0, TAU, 40, col, 3.0)
			draw_arc(c, 14.0, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0)
	# the ball, its trail and its shadow on the table
	var bp := Vector2.INF
	if state == "fly":
		bp = _ball(clampf(_t / _dur, 0.0, 1.2))
	elif state == "toss":
		bp = Vector2(_bat_x(0) + 0.06, _toss_y())
	if bp != Vector2.INF:
		for i in _trail.size():
			draw_circle(_to_px(_trail[i]), 3.0 + i * 0.6, Color(1, 0.95, 0.85, 0.06 + i * 0.03))
		if absf(bp.x) <= 1.0:
			var sh := _to_px(Vector2(bp.x, 0))
			draw_circle(sh + Vector2(0, 2), 5.0, Color(0, 0, 0, 0.35))
		draw_circle(_to_px(bp), 7.0, Color(1.0, 0.97, 0.9) if not _smash else Color(1.0, 0.85, 0.5))
	# the score, the rally, the calls
	draw_string(f, Vector2(0, 64), Lang.t("PING-PONG  /  卓球"), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 24, CYAN)
	draw_string(f, Vector2(0, 120), "%d   —   %d" % [score[0], score[1]], HORIZONTAL_ALIGNMENT_CENTER, vs.x, 48, Color(0.92, 0.96, 1.0))
	draw_string(f, Vector2(0, 150), Lang.t("RALLY %d     BEST %d     FIRST TO %d, TWO CLEAR" % [rally, best, WIN]), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 15, Color(0.6, 0.7, 0.78))
	if _msg != "":
		draw_string(f, Vector2(0, vs.y * 0.74), Lang.t(_msg), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 24 if state == "over" else 20, AMBER if state != "over" else (GREEN if score[0] > score[1] else RED))
	if float(_pop[2]) > 0.0:
		var c: Color = _pop[1]
		c.a = minf(1.0, float(_pop[2]) * 2.5)
		var p := _to_px(Vector2(_bat_x(0), 0.95)) + Vector2(0, -(0.8 - float(_pop[2])) * 30.0)
		draw_string(f, p - Vector2(80, 0), Lang.t(String(_pop[0])), HORIZONTAL_ALIGNMENT_CENTER, 160, 26, c)
	draw_string(f, Vector2(0, vs.y - 24), Lang.t("SPACE / CLICK  swing as the ring closes     ESC  leave the table"), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 15, Color(0.55, 0.65, 0.72))


## The serve's toss: up off the bat and back down to it (at the bat's height when _t reaches _dur).
func _toss_y() -> float:
	var k := clampf(_t / _dur, 0.0, 1.3)
	return 0.3 + 1.6 * 0.5 * k * (1.0 - k) * 1.0 + (0.0 if k <= 1.0 else -(k - 1.0) * 0.8)
