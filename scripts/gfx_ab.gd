class_name GfxAb
extends Node
## Tests only (main_debug.gd makes it with --gfx-ab): what each graphics setting costs the GPU, live, in one run at
## one place. The settings the run started with are the base; each mode is the base with a few knobs changed
## (Game.gfx_trial: nothing saved), held for a slice, in turn, round and round; the frames just after a switch
## are left out (a knob's rebuild). At the end one GFXAB line a mode: the world view's GPU ms a frame, the
## window's, the two together and against the base.
##   --gfx-ab=SLICE[@WARM]   seconds a mode (default 2), after WARM s (default 20)
##   --gfx-ab-modes=aa:off;res:sharp;sky:off,shafts:off   modes apart by ';', a mode's knobs by ',' (key:choice,
##                           Game.GFX's ids). The base is always the first mode. Default: MODES below.
##   --gfx-ab-pause          the scene paused when the warm-up ends: the same picture for every mode (the first run,
##                           flying on, was noise: the fight grew under it). Nothing moves, so MOTION BLUR, SPEED
##                           SMEAR and SPEED FX read low.
##   --gfx-ab-cycles=N       N whole rounds counted (default 4), then GFXAB DONE; the lines print at the end.
## The player's shot 2026-12-15 (the Developer: "Yes, break it down"): the base cost at NATIVE in a quiet scene.
## To load the GPU on a fast card add --world-res=3840x2160 (main_gfx.gd: the world view at that size in a small
## window; --resolution above the monitor is clamped). RENDER RESOLUTION then reads nothing: the size is forced.
## THE SEAWALL start, paused at T+32, NATIVE, DX12, RTX 4090, world + window GPU ms (2026-12-15):
##   1920x1080 1.75   2564x1421 2.42   3840x2160 3.59 (frame 4.00: the GPU the limit; about 1.1 fixed + 0.3 a megapixel)
##   saved at 4K: CONTACT SHADING off 0.85, SKY / WEATHER FX low 0.75, MSAA off 0.61 (2X 0.25), SKY QUALITY off 0.41;
##   every other default mode within the run's noise (about 0.3).

const MODES := "aa:msaa2;aa:off;res:sharp;sky:off;skyfx:low;shafts:off;ssao:off;haze:off;litground:off;clarity:off;mblur:off;smear:off,speedfx:off;models:retro;view:near;trees:potato;buildings:potato;screens:potato;gore:potato,particles:potato"
const SETTLE := 0.6  # s left out after a switch

var main: Node
var _slice := 2.0
var _warm := 20.0
var _modes: Array = [{}]
var _names := PackedStringArray(["base"])
var _acc: Array = []
var _base := {}
var _t := 0.0
var _cur := -1
var _since := 0.0
var _pause := false
var _cycles := 4
var _last := 0
var _done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var list := MODES
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfx-ab="):
			var v := a.get_slice("=", 1)
			if v != "":
				_slice = maxf(float(v.get_slice("@", 0)), 1.0)
				if "@" in v:
					_warm = float(v.get_slice("@", 1))
		elif a.begins_with("--gfx-ab-modes="):
			list = a.get_slice("=", 1)
		elif a == "--gfx-ab-pause":
			_pause = true
		elif a.begins_with("--gfx-ab-cycles="):
			_cycles = maxi(int(a.get_slice("=", 1)), 1)
	for md in list.split(";", false):
		var d := {}
		for kv in md.split(",", false):
			var k := kv.get_slice(":", 0)
			if Game.GFX.has(k):
				d[k] = kv.get_slice(":", 1)
		if not d.is_empty():
			_modes.append(d)
			_names.append(md)
	for i in _modes.size():
		_acc.append([0.0, 0.0, 0, 0.0])
	RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(main.world_vp.get_viewport_rid(), true)


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var fms := (now - _last) / 1000.0
	_last = now
	_t += dt
	if _t < _warm or _done:
		return
	if _base.is_empty():
		_base = Game.gfx_sel.duplicate()
		if _pause:
			get_tree().paused = true
	if int((_t - _warm) / _slice) >= _cycles * _modes.size():
		_done = true
		_report()
		print("GFXAB DONE (%d rounds)" % _cycles)
		Game.gfx_trial_end()
		get_tree().paused = false
		get_tree().quit()  # (paused, the run's own --quit never comes)
		return
	var want := int((_t - _warm) / _slice) % _modes.size()
	if want != _cur:
		_cur = want
		_since = 0.0
		var sel := _base.duplicate()
		sel.merge(_modes[want], true)
		Game.gfx_trial(sel)
		return
	_since += dt
	if _since < SETTLE:
		return
	var a: Array = _acc[_cur]
	a[0] += RenderingServer.viewport_get_measured_render_time_gpu(main.world_vp.get_viewport_rid())
	a[1] += RenderingServer.viewport_get_measured_render_time_gpu(get_tree().root.get_viewport_rid())
	a[2] += 1
	a[3] += fms


func _exit_tree() -> void:
	if not _done:
		_report()


func _report() -> void:
	print("GFXAB window %s  world view %s  %s" % [str(get_tree().root.size), str(main.world_vp.size), "paused" if _pause else "flying"])
	var b := 0.0
	for i in _acc.size():
		var a: Array = _acc[i]
		if int(a[2]) == 0:
			continue
		var w: float = float(a[0]) / float(a[2])
		var win: float = float(a[1]) / float(a[2])
		if i == 0:
			b = w + win
		print("GFXAB %-34s %5d frames  world %6.2f ms  window %5.2f ms  both %6.2f ms  %+6.2f ms   frame %6.2f ms" % [_names[i], a[2], w, win, w + win, w + win - b, float(a[3]) / float(a[2])])
