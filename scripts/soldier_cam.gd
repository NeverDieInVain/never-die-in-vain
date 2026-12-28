extends Node
## Tests only: close-ups of the infantry figures (scripts/infantry.gd, shaders/soldier.gdshader).
## `--soldiercam` (with --chase, in a mission with defences, e.g. --mission=dev_frontline
## --auto=standstill --solo --chase --soldiercam): a test squad is stood out beside the player
## and the camera walks through it, 4 s a shot:
##   0 idle     the squad at ease (riflemen, a radioman, an officer, a gun crewman), eye level
##   1 walk     walking and running, from the side
##   2 fire     standing and kneeling, aiming and firing, three-quarter front
##   3 panic    panicking, dead, saluting, loading
##   4 squad    the whole squad from a few metres up
##   5 lod      a file of soldiers from 8 m out to 640 m, from TSF cockpit height (the LODs)
##   6 trench   the line's own soldiers in their trench, ~37 m behind them and 11 m up (mid distance)
##   7 trench   the same stretch close, 7 m behind and 4 m up, looking down into it
## --soldiercam=<n> holds shot n. Defences adds it when the argument is there.

const Infantry := preload("res://scripts/infantry.gd")
const SHOT := 4.0

var m  # main.gd
var inf: Infantry
var hold := -1
var _t := 0.0
var _s := Vector3.ZERO  # the squad's origin (world, y 0)
var _f := Vector3.FORWARD  # its front
var _r := Vector3.RIGHT
var _shot := -1


func _ready() -> void:
	process_priority = 1100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soldiercam="):
			hold = int(a.substr(13))
	m = get_tree().current_scene


func _build() -> void:
	var p: Vector3 = m.player.pos
	_f = Vector3(-sin(m.player.yaw), 0, -cos(m.player.yaw))
	_r = Vector3(-_f.z, 0, _f.x)
	_s = Vector3(p.x, 0, p.z) + _r * 70.0
	inf = Infantry.new()
	var kit_ok: bool = inf.get_method_argument_count("add") >= 8
	var face_cam := _yaw(-_f)
	# 0 idle: [x, pose, kit]
	for e in [[-5.0, 0, 0], [-3.0, 0, 1], [-1.0, 9, 2], [1.0, 1, 0], [3.0, 0, 3], [5.0, 0, 0]]:
		_add(kit_ok, _s + _r * float(e[0]), face_cam + randf_range(-0.2, 0.2), int(e[1]), int(e[2]))
	# 1 walk / run: across the camera's view
	var o1 := _s + _f * 25.0
	for e in [[-4.0, 10, 0, 0.0], [-1.5, 10, 1, 0.3], [1.0, 4, 0, 0.6], [3.5, 4, 0, 0.1]]:
		_add(kit_ok, o1 + _r * float(e[0]) - _f * 2.0, _yaw(_r), int(e[1]), int(e[2]), float(e[3]), 7.0)
	# 2 fire: standing and kneeling
	var o2 := _s + _f * 50.0
	for e in [[-4.5, 3, 0], [-2.5, 7, 0], [-0.5, 2, 1], [1.5, 6, 0], [3.5, 3, 0], [5.5, 7, 2]]:
		_add(kit_ok, o2 + _r * float(e[0]), _yaw(-_f - _r * 1.3) + randf_range(-0.15, 0.15), int(e[1]), int(e[2]))
	# 3 panic, dead, salute, load
	var o3 := _s + _f * 75.0
	for e in [[-5.0, 12, 0], [-3.0, 12, 0], [-1.0, 5, 0], [1.0, 5, 1], [3.0, 11, 0], [5.0, 8, 3]]:
		_add(kit_ok, o3 + _r * float(e[0]), face_cam + randf_range(-0.3, 0.3), int(e[1]), int(e[2]), float(e[0]) * 0.13 + 0.5)
	# 5 lod: a file out to 640 m
	var o5 := _s + _r * 40.0
	var d := 8.0
	while d < 640.0:
		_add(kit_ok, o5 + _f * d + _r * (1.5 if int(d) % 2 == 0 else -1.5), face_cam, 3 if int(d) % 3 == 0 else 0, 0)
		d *= 1.18
	inf.commit(get_parent())
	LogBatch.out("SOLDIERCAM %d soldiers at %s" % [inf.count, _s.round()])


func _add(kit_ok: bool, p: Vector3, yaw: float, pose: int, kit: int, ph := -1.0, run := 0.0) -> void:
	var phase := randf() if ph < 0.0 else ph
	if kit_ok:
		inf.call("add", 0, p, yaw, pose, phase, run, 0.0, kit)
	else:
		inf.add(0, p, yaw, pose, phase, run, 0.0)


func _yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func _process(dt: float) -> void:
	_t += dt
	if m == null or not ("chase_cam" in m) or m.player == null:
		return
	if inf == null:
		_build()
	if m.hud:
		m.hud.visible = false
		m.comms.visible = false
	var shot := hold if hold >= 0 else mini(int(_t / SHOT), 5)
	if shot != _shot:
		_shot = shot
		LogBatch.out("SOLDIERCAM %.1f shot %d" % [_t, shot])
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	var fov := 50.0
	var cam_args := [Vector3.ZERO, Vector3.ZERO, 50.0]
	if shot >= 6 and _trench(shot, cam_args):
		eye = cam_args[0]
		look = cam_args[1]
		fov = cam_args[2]
		shot = -1
	match shot:
		-1:
			pass
		0:
			eye = _s - _f * 5.0 - _r * 1.6
			look = _s - _r * 1.6 + Vector3(0, 0.95, 0)
			eye.y = 1.6
			fov = 48.0
		3:
			var o := _s + _f * 75.0
			eye = o - _f * 7.0 + _r * 0.5
			look = o + Vector3(0, 0.8, 0)
			eye.y = 1.8
		1:
			var o := _s + _f * 25.0
			eye = o - _f * 9.0 + _r * 0.5
			look = o - _f * 1.5 + Vector3(0, 0.9, 0)
			eye.y = 1.7
			fov = 46.0
		2:
			var o := _s + _f * 50.0
			eye = o - _f * 5.5 + _r * 2.5
			look = o + _r * 0.3 + Vector3(0, 0.8, 0)
			eye.y = 1.5
			fov = 52.0
		4:
			eye = _s - _f * 14.0 + _r * 11.0
			look = _s + _f * 32.0
			eye.y = 9.0
			fov = 60.0
		_:
			var o := _s + _r * 40.0
			eye = o - _f * 14.0 - _r * 6.0
			look = o + _f * 160.0
			eye.y = 16.0
			fov = 62.0
	eye.y += Terrain.height(eye.x, eye.z)
	look.y += Terrain.height(look.x, look.z)
	var cam: Camera3D = m.chase_cam
	m.terrain_view.follow(eye)
	cam.global_position = Game.to_render(eye)
	cam.look_at(Game.to_render(look))
	cam.fov = fov
	cam.far = 9000.0


## Shots 6 / 7: a stretch of the line's own trench (Game.defences' soldiers), from behind; eye and
## look relative to the ground (as the other shots), into out. False when there's no line.
func _trench(shot: int, out: Array) -> bool:
	var d = Game.defences
	if d == null or d.inf == null or d.inf.count == 0 or d.s_pos.is_empty():
		return false
	var sec: int = d.s_pos.size() / 3
	var sp: Vector3 = d.s_pos[sec]
	var sf: Vector2 = d.s_front[sec]
	var f3 := Vector3(sf.x, 0, sf.y)
	var side := Vector3(-sf.y, 0, sf.x)
	if shot == 6:
		out[0] = sp - f3 * 34.0 + side * 14.0 + Vector3(0, 11.0, 0)
		out[1] = sp + f3 * 4.0 + Vector3(0, 0.5, 0)
		out[2] = 30.0
	else:
		out[0] = sp - f3 * 7.0 + side * 3.0 + Vector3(0, 4.0, 0)
		out[1] = sp + f3 * 2.0 + Vector3(0, 0.4, 0)
		out[2] = 52.0
	out[0].y -= Terrain.height(out[0].x, out[0].z) - Terrain.height(sp.x, sp.z)
	out[1].y -= Terrain.height(out[1].x, out[1].z) - Terrain.height(sp.x, sp.z)
	out[0].y -= sp.y
	out[1].y -= sp.y
	return true
