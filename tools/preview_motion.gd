extends SceneTree
## Flies one MechModel along a scripted path (NOE cruise, boost, hard left turn, brake, drop to
## jump mode and land) with its motion-driven pose flavour on, and saves side / 3-4 shots.
## Usage: godot --path . --resolution 960x600 -s tools/preview_motion.gd -- shots/dir [view]
## view: "side" (default) or "quarter". Prints the springs every half second.

var dir := "shots/motion"
var view := "side"
var m: MechModel
var cam: Camera3D
var t := 0.0
var speed := 140.0
var vy := 0.0
var yaw := 0.0
var pos := Vector3(0, 6, 0)
var shots := [1.5, 3.0, 4.2, 5.5, 6.2, 7.0, 7.6, 8.0, 8.6, 9.2, 10.6, 11.4]
var _next := 0
var _print_t := 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		view = args[1]
	DirAccess.make_dir_recursive_absolute(dir)
	var root := Node3D.new()
	get_root().add_child(root)
	m = MechModel.new()
	m.stance = 1.0
	m.throttle = 0.65
	root.add_child(m)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.46, 0.36)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 150, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.72)
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true


func _process(dt: float) -> bool:
	dt = clampf(dt, 0.001, 0.05)
	t += dt
	var acc := 0.0
	var turn := 0.0
	m.stance = 1.0
	if t < 2.0:
		acc = 0.0  # cruise
	elif t < 5.0:
		acc = 28.0  # boost
	elif t < 7.2:
		turn = 1.0  # hard left
	elif t < 9.4:
		acc = -60.0  # brake
	else:
		m.stance = clampf(1.0 - (t - 9.4) / 0.35, 0.0, 1.0)  # out of NOE: hop up, then settle on the ground
		acc = -20.0
		if t < 10.0:
			vy = 18.0
		vy -= 30.0 * dt
	speed = maxf(speed + acc * dt, 0.0)
	yaw += turn * dt
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	pos += fwd * speed * dt + Vector3(0, vy * dt, 0)
	if pos.y < 0.0:
		pos.y = 0.0
		vy = 0.0
		m.throttle = 0.05
	m.thrust_dir = Vector3(-turn * 0.7, 0.25, -1.0 if acc >= 0.0 else 1.2)
	m.position = pos
	m.rotation.y = yaw
	var side := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
	var c := pos + Vector3(0, 10, 0)
	if view == "quarter":
		cam.look_at_from_position(c + side * 30.0 - fwd * 28.0 + Vector3(0, 6, 0), c)
	else:
		cam.look_at_from_position(c + side * 42.0 + Vector3(0, 2, 0), c)
	_print_t -= dt
	if _print_t <= 0.0:
		_print_t = 0.5
		print("t=%.1f v=%.0f dive=%.2f flare=%.2f bank=%.2f swing=%.1f sway=%.2f bob=%.2f" % [t, speed, m.dive.x, m.flare.x, m.bank.x, m.swing.x, m.sway.x, m.bob.x])
	if _next < shots.size() and t >= shots[_next]:
		get_root().get_texture().get_image().save_png("%s/%s_%04.1f.png" % [dir, view, t])
		_next += 1
	if t > 12.0:
		quit()
	return false
