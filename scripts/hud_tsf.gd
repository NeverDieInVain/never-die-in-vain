class_name HudTsf
extends RefCounted
## THE TSF FIGHT'S WARNING (the Developer 2026-11-28: "add what you think is needed e.g. lock on warning alert"; scripts/tsf_fight.gd
## TsfFight.player_threat): a hostile TSF has you as its target and its guns can bear.
##
##   LOCK         amber: it's bringing its guns on (the moment before its first round: the tell, its reaction time by class),
##                or it has you and is between bursts. A chirp every LOCK_EVERY s.
##   UNDER FIRE   red, blinking: rounds on their way at you. The chirp higher and every FIRE_EVERY s.
##
## Drawn round the screen's middle (outside the reticle's ring): an arc on the side it's on by the machine's nose (up: ahead,
## down: behind), <WEAPON LOCK> under the ring. Both views, every layout.
## A co-op guest gets none (the host flies them: their targets aren't known here).
## --tsfwarnlog: TSFWARN lines on each change.

const DT := 0.1
const HOLD := 0.35  # s on after the last yes (no flicker between bursts)
const LOCK_EVERY := 0.85
const FIRE_EVERY := 0.32
static var warn := {}  # {state: "lock" | "fire", pos, n, ang, clock, where}
static var _t := 0.0
static var _hold := 0.0
static var _tone_t := 0.0
static var _tone: AudioStreamPlayer
static var _wav: AudioStreamWAV
static var _log := "--tsfwarnlog" in OS.get_cmdline_user_args()


## The chirp, made once: a short rattle (eight teeth of a 1.25 kHz buzz in 0.13 s), not a beep.
static func wav() -> AudioStreamWAV:
	if _wav == null:
		var rate := 22050
		var n := int(rate * 0.14)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var tt := float(i) / rate
			var tooth := fmod(tt, 0.016) < 0.009 and tt < 0.13
			var ph := TAU * 1250.0 * tt
			var v := tanh((sin(ph) + 0.5 * sin(3.0 * ph)) * 2.5) * 0.4 if tooth else 0.0
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_wav = AudioStreamWAV.new()
		_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_wav.mix_rate = rate
		_wav.data = data
	return _wav


static func tick(hud: Hud, delta: float) -> void:
	_tone_t = maxf(_tone_t - delta, 0.0)
	_t -= delta
	if _t > 0.0:
		return
	var step := DT - _t
	_t = DT
	var r := {}
	var p: PilotMech = hud.p
	if TsfFight.live != null and is_instance_valid(TsfFight.live) and p != null and p.alive and p.phase == "mech" and hud.results.is_empty():
		r = TsfFight.live.player_threat()
	if r.is_empty():
		if warn.is_empty():
			return
		_hold -= step
		if _hold <= 0.0 or p == null or not p.alive:
			if _log:
				LogBatch.out("TSFWARN OFF")
			warn = {}
		return
	var b := Hud.d_warn_bearing(p, r["pos"])
	r["ang"] = b[0]
	r["clock"] = b[1]
	r["where"] = b[2]
	if _log and (warn.is_empty() or String(warn["state"]) != String(r["state"])):
		LogBatch.out("TSFWARN %s: %s, %d o'clock, %.0f m, %d on you" % [String(r["state"]).to_upper(), b[2], int(b[1]), float(r["dist"]), int(r["n"])])
	warn = r
	_hold = HOLD
	if _tone_t <= 0.0:
		var fire := String(r["state"]) == "fire"
		_tone_t = FIRE_EVERY if fire else LOCK_EVERY
		if _tone == null or not is_instance_valid(_tone):
			_tone = AudioStreamPlayer.new()
			_tone.bus = Game.alerts_bus()
			_tone.stream = wav()
			hud.add_child(_tone)
		_tone.pitch_scale = 1.3 if fire else 1.0
		_tone.volume_db = -9.0 if fire else -13.0
		_tone.play()


static func draw(hud: Hud, f: Font, w: float, h: float, blink: bool) -> void:
	if warn.is_empty():
		return
	var ci: CanvasItem = hud._ci
	var fire := String(warn["state"]) == "fire"
	var col: Color = (Hud.RED if blink else Color(Hud.RED, 0.55)) if fire else Hud.AMBER
	var c := Vector2(w * 0.5, h * 0.5)
	var r := clampf(h * 0.085, 58.0, 100.0) + 30.0
	var a := deg_to_rad(float(warn["ang"]) - 90.0)  # (up: ahead; clockwise: to the right)
	var half := deg_to_rad(20.0 if fire else 14.0)
	ci.draw_arc(c, r, a - half, a + half, 16, Color(0, 0, 0, 0.5), 9.0, true)
	ci.draw_arc(c, r, a - half, a + half, 16, col, 5.0 if fire else 3.5, true)
	var d := Vector2.from_angle(a)
	var n := Vector2(-d.y, d.x)
	ci.draw_colored_polygon(PackedVector2Array([c + d * (r + 16.0), c + d * (r + 5.0) + n * 8.0, c + d * (r + 5.0) - n * 8.0]), col)
	var txt := "<WEAPON LOCK>"  # (the Developer 2026-11-28: "just put <weapon lock> , your indicator shows direction"; amber a lock, red under fire)
	var y := c.y + r + 44.0
	ci.draw_string(f, Vector2(c.x - 150.0 + 1.0, y + 1.0), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 300, 17, Color(0, 0, 0, 0.7))
	ci.draw_string(f, Vector2(c.x - 150.0, y), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 300, 17, col)
