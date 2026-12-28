class_name VrPace
extends Node
## VR's frame pacing: the headset sets the game's rate, never the monitor (a player's note, Discord 2026-12-19, "RE: VR
## headset slowdown": match the headset's refresh rate or the hardware bogs handling the difference; the desktop view can
## run at a different rate if it's done right). With OpenXR live, the headset times every frame (xrWaitFrame) from the
## first one, menus included. So, from launch to quit:
##
##   VSYNC off and no FPS CAP. A vsynced window also waited for the monitor's refresh, so two clocks fought over each frame
##   (a 60 Hz monitor against a 90 Hz headset) and the headset fell back on reprojection. The window still mirrors the left
##   eye as often as frames come, and may tear: it is only the mirror. Game._apply_display leaves both alone while `on`;
##   the SETTINGS rows are kept for the flat game.
##   The physics ticks follow the headset: one tick a frame, as FrameGuard's jitter fix keeps the flat game at 60 ticks on
##   a 60 Hz monitor. At 60 ticks against 72-90 Hz, some frames ran a tick and some ran none, so frame costs were uneven
##   and anything moved per tick stepped unevenly. Over 90 Hz the ticks are an even fraction of it (120 -> 60, 144 -> 72).
##
## The rate is OpenXR's own (display_refresh_rate, where the runtime has the refresh-rate extension) or else the spacing
## of the runtime's predicted display times (SteamVR has no such extension). It's learned in the first frames, at the menu,
## and the ticks are set then, once: Net.clock_ms and the sims' tick clocks are frames / rate, so a change in a sortie
## would make them jump. A later change of the headset's rate is only logged (restart to match). The headset's own rate is
## never changed here: it's the one set in the headset's software (Quest Link / Steam Link; 72 Hz asks least of the PC).
##
## TEST: --vr-hz=<Hz> (no headset; with --vr-dry for the rig) paces as if a headset ran at that rate, so a sortie runs at
## its ticks. The log's VR PACE line says what was learned and set; VrRig's VR PERF line shows the ticks in play.

const MIN_TICKS := 60  # never fewer ticks than the flat game's
const SAMPLES := 45  # frames of predicted display times measured
const HZ_RANGE := Vector2(45.0, 240.0)  # a measured rate outside this is noise: measured again

static var on := false  # VR paces the frames: VSYNC and the FPS CAP are off, whatever SETTINGS say
static var headset_hz := 0.0  # learned (0: not yet)

var _xr: OpenXRInterface
var _api: OpenXRAPIExtension
var _last_ns := 0
var _gaps: Array[int] = []
var _pin_hz := 0.0  # --vr-hz


## Game._ready, before the settings are applied: VR's pacing for the whole run, or nothing on a monitor. (VrRig asks again
## at a sortie's start, in case OpenXR came up late.)
static func start(parent: Node) -> void:
	if on:
		return
	var pin := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vr-hz="):
			pin = float(a.substr(8))
	if pin <= 0.0 and not VrRig.live():
		return
	on = true
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var p := VrPace.new()
	p.name = "VrPace"
	p._pin_hz = pin
	parent.add_child(p)


## The ticks a second for a headset at `hz`: its own rate, or an even fraction of it when that's over 90 Hz.
static func ticks_for(hz: float) -> int:
	var r := roundi(hz)
	var n := maxi(floori(r / float(MIN_TICKS)), 1)  # (72, 80, 90 -> 1; 120, 144 -> 2)
	return maxi(roundi(float(r) / n), MIN_TICKS)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _pin_hz > 0.0:
		_learned(_pin_hz, "--vr-hz")
		return
	_xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	_api = OpenXRAPIExtension.new()
	if _xr != null:
		_xr.refresh_rate_changed.connect(_rate_changed)


func _process(_dt: float) -> void:
	if headset_hz > 0.0:
		set_process(false)
		return
	if _xr != null and _xr.display_refresh_rate > 1.0:
		_learned(_xr.display_refresh_rate, "the runtime's")
		return
	if not _api.is_running():
		return
	var ns := _api.get_predicted_display_time()
	if ns <= 0 or ns == _last_ns:
		return
	if _last_ns > 0 and ns > _last_ns:
		_gaps.append(ns - _last_ns)
	_last_ns = ns
	if _gaps.size() < SAMPLES:
		return
	# The gap most frames keep (a fifth of the way up: a late frame's double gap doesn't count, nor a stray short one).
	_gaps.sort()
	var hz := 1e9 / float(_gaps[int(_gaps.size() * 0.2)])
	_gaps.clear()
	if hz < HZ_RANGE.x or hz > HZ_RANGE.y:
		print("VR PACE: measured %.1f Hz, out of range; measuring again" % hz)
		return
	_learned(hz, "measured")


func _learned(hz: float, how: String) -> void:
	headset_hz = hz
	var was := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = ticks_for(hz)
	set_process(false)
	print("VR PACE: headset %.1f Hz (%s), physics ticks %d a second (were %d); VSYNC and FPS CAP off while in VR" % [
		hz, how, Engine.physics_ticks_per_second, was])


func _rate_changed(hz: float) -> void:
	if headset_hz > 0.0 and absf(hz - headset_hz) > 0.5:
		print("VR PACE: the headset now runs at %.1f Hz; physics ticks stay %d a second until the game is restarted" % [
			hz, Engine.physics_ticks_per_second])
