extends Node3D
## Posing micro-benchmark: one walking model of each style asked for, the whole _pose and the style's own
## pieces timed over many calls (us a call). The perf audit's per-function split (docs/perf_audit.md, 2026-10-16).
##   godot --path . --headless --audio-driver Dummy res://tools/pose_microbench.tscn -- [style ...]

var _f := 0
var models := {}


func _ready() -> void:
	var styles := OS.get_cmdline_user_args()
	if styles.is_empty():
		styles = PackedStringArray(["v2", "k89"])
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	var x := 0.0
	for st in styles:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, st)
		m.position = Vector3(x, 0, 0)
		x += 20.0
		m.stance = 0.0
		m.throttle = 0.0
		m.grounded = true
		m.anim_lod = false
		add_child(m)
		m.set_process(false)
		models[st] = m
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 40), Vector3(0, 8, 0))
	cam.current = true


func _time(label: String, n: int, f: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	for i in n:
		f.call(i)
	print("POSEBENCH %-28s %8.2f us/call" % [label, float(Time.get_ticks_usec() - t0) / n])


func _process(_dt: float) -> void:
	_f += 1
	if _f < 3:
		return
	var n := 3000
	for st in models:
		var m: MechModel = models[st]
		var walk := func(i: int) -> void:
			m.stride = i * 0.05
			m.position.x += 0.0
			m._pose(1.0 / 60.0)
		_time(st + " _pose walk", n, walk)
		m.throttle = 0.6
		m.grounded = false
		m.stance = 1.0
		_time(st + " _pose glide", n, func(i: int) -> void:
			m.stride = i * 0.05
			m._pose(1.0 / 60.0))
		m.throttle = 0.0
		m.grounded = true
		m.stance = 0.0
		if MechModel.is_v3(st):
			_time(st + " pose_extra", n, func(_i: int) -> void: MechV3.pose_extra(m))
			_time(st + " pose_rcs", n, func(_i: int) -> void: MechV3.pose_rcs(m, 1.0 / 60.0))
			_time(st + " pose_pintle x2", n, func(_i: int) -> void:
				MechV3.pose_pintle(m, 0, 0.0)
				MechV3.pose_pintle(m, 1, 0.0))
			_time(st + " pose_t87 x2", n, func(_i: int) -> void:
				MechV3.pose_t87(m, 0, 0.0, 1.0 / 60.0)
				MechV3.pose_t87(m, 1, 0.0, 1.0 / 60.0))
			_time(st + " SwordMoves.pylon", n, func(_i: int) -> void: SwordMoves.pylon(m))
			_time(st + " _pose_retro x2", n, func(_i: int) -> void:
				m._pose_retro(0, false, 1.0 / 60.0)
				m._pose_retro(1, false, 1.0 / 60.0))
		_time(st + " _pose_pintles", n, func(_i: int) -> void: m._pose_pintles(1.0 / 60.0, 0.0))
		_time(st + " _pose_arms", n, func(_i: int) -> void: m._pose_arms(m._pb, 0.0, 0.0))
		_time(st + " _flavour+_motion", n, func(_i: int) -> void:
			m._flavour(1.0 / 60.0, 0.0)
			m._motion(1.0 / 60.0))
		if not m._dmg_fx.is_empty():
			_time(st + " _dmg_fx_tick", n, func(_i: int) -> void: m._dmg_fx_tick())
	get_tree().quit()
