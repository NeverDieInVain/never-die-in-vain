extends Node
## THE FORT-CLASS'S CORD KEEPS OUT OF ITS BODY (FortClass._cord_off; the Developer 2026-12-27). godot --headless --audio-driver Dummy
## --path . res://tools/fort_cord_test.tscn -- --debug-scene=fort_duel  (--fort-cord-old: as it was; --shots=<folder>, windowed: pictures)
## The stinger held out at spots all round it, near and far: how deep the drawn cord runs into its legs and hide (FORTCORD lines), and
## what the drawing costs.

var n := 0
var f: FortClass
var i := 0
var wait := 0
var sum := 0.0
var worst := 0.0
var bad := 0
var us := 0
var shots := ""
const SPOTS := [[-150, 90, 13], [-110, 60, 13], [-80, 45, 13], [-60, 60, 5], [-40, 90, 13], [-20, 60, 5], [0, 100, 13], [15, 50, 5], [35, 70, 13],
	[55, 45, 5], [75, 90, 20], [95, 60, 13], [120, 100, 13], [150, 60, 30]]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


## m the cord's middle line is inside a solid (its own thickness aside), past the first metres off its seat.
var _what := -1


func _depth() -> float:
	var jp: PackedVector3Array = f._tmat.get_shader_parameter("jp")
	var out := 0.0
	var sol := f._cord_solids()
	for j in range(3, 14):
		for k in 4:
			var q: Vector3 = f._tr_xi * jp[j - 1].lerp(jp[j], k / 4.0)
			for si in sol.size():
				var s: Array = sol[si]
				if s.is_empty():
					continue
				var d := float(s[2]) - q.distance_to(Geometry3D.get_closest_point_to_segment(q, s[0], s[1]))
				if d > out:
					out = d
					_what = si
	return out


## --live=slap: the real thing at a pilot walked round it 45 m off: how deep the cord runs into it over every frame it's out.
var _live := "--live=slap" in OS.get_cmdline_user_args()
var _ln := 0
var _lbad := 0
var _slaps := 0
var _was := ""
var _by := {}  # state and solid -> [frames, deepest]


func _live_tick() -> void:
	f = FortClass.all[0]
	f._slap_only = true
	var p: PilotMech = Game.player
	var a := f.yaw - deg_to_rad(-120.0 + fmod(n * 0.2, 240.0))
	var at := f.pos + Basis(Vector3.UP, a) * Vector3.FORWARD * 45.0
	p.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	if f.state != _was:
		_slaps += 1 if f.state == "slap" else 0
		_was = f.state
	p.invuln = true
	if n % 4 == 0 and f.ext > 0.6 and f.tent.visible:
		var d := _depth()
		_ln += 1
		_lbad += 1 if d > 0.5 else 0
		if d > 0.5:
			var k := "%s, %s" % [f.state, ("shin" if _what % 2 == 0 else "thigh") if _what < 16 else ("hide" if _what < 20 else "abdomen / head %d" % (_what - 20))]
			var e: Array = _by.get(k, [0, 0.0])
			_by[k] = [e[0] + 1, maxf(e[1], d)]
		worst = maxf(worst, d)
		sum += d
	if n > 90 + 60 * 20:
		print("FORTCORD live: %d slaps in 20 s; %d of %d frames run into it, %.1f m at worst, %.2f m on average" % [_slaps, _lbad, _ln, worst, sum / maxi(_ln, 1)])
		for k in _by:
			print("FORTCORD   %s: %d frames, %.1f m" % [k, _by[k][0], _by[k][1]])
		get_tree().quit(0)


func _process(_dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or FortClass.all.is_empty():
		return
	n += 1
	if n < 90:
		return
	if _live:
		_live_tick()
		return
	if f == null:
		f = FortClass.all[0]
		f.set_process(false)
		f.set_physics_process(false)
		Game.player.pos = f.pos + Vector3(0, 0, 230)
	if wait == 0:
		var s: Array = SPOTS[i]
		var way := Basis(Vector3.UP, f.yaw - deg_to_rad(s[0])) * Vector3.FORWARD
		var at := f.pos + way * float(s[1])
		f.tip = Vector3(at.x, Terrain.height(at.x, at.z) + float(s[2]), at.z)
		f.tip_dir = (f.tip - f.root()).normalized()
		f.state = "aim"
		f.ext = 1.0
	wait += 1
	var t0 := Time.get_ticks_usec()
	f._pose_cord()
	us += Time.get_ticks_usec() - t0
	if shots != "":
		var mid := f.root().lerp(f.tip, 0.35)
		var cam := get_viewport().get_camera_3d()
		var out := (mid - f.pos) * Vector3(1, 0, 1)
		cam.global_position = Game.to_render(mid + out.normalized().rotated(Vector3.UP, 0.7) * 85.0 + Vector3.UP * 12.0)
		cam.look_at(Game.to_render(mid + Vector3.UP * 6.0))
	if wait < 60:
		return
	var d := _depth()
	sum += d
	worst = maxf(worst, d)
	bad += 1 if d > 0.5 else 0
	print("FORTCORD %4d deg, %3d m, %2d m up: %.1f m into it" % [SPOTS[i][0], SPOTS[i][1], SPOTS[i][2], d])
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/cord_%02d.png" % [shots, i])
	wait = 0
	i += 1
	if i >= SPOTS.size():
		print("FORTCORD: %d of %d run into it, %.1f m at worst, %.2f m on average; %d us a frame" % [bad, i, worst, sum / i, us / (60 * i)])
		get_tree().quit(0)
