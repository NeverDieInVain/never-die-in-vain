extends Node
## Jump mode, thrusting forward at the deck, low and high (the Developer 2026-11-01: low down the hanging legs ready to
## brace, at the deck the feet set for a landing or slide, higher up they may trail): Kagerous on their units speeding up
## the same way at ALTS m over the ground, a side shot of each (<name>_<t>.png).
## Usage: godot --path . --resolution 700x700 tools/preview_jump_low.tscn -- <out dir>

const ALTS := [2.0, 8.0, 60.0]
const NAMES := ["deck", "low", "high"]
var dir := "shots/jump_low"
var ms: Array[MechModel] = []
var cam: Camera3D
var ground: MeshInstance3D
var t := 0.0
var speed := 10.0
var x := 0.0
var shots := [2.0, 3.5, 5.0]
var _next := 0
var _hold := 0
var _snap := 0  # (0 idle, else 1 + the machine being shot)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	var root := Node3D.new()
	add_child(root)
	for alt in ALTS:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
		m.stance = 0.0
		m.grounded = false
		m.throttle = 0.95
		root.add_child(m)
		m.set_meta("alt", alt)
		ms.append(m)
	ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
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


func _process(dt: float) -> void:
	dt = clampf(dt, 0.001, 0.05)
	t += dt
	speed = minf(speed + 22.0 * dt, 120.0)  # pushing forward hard
	x += speed * dt
	var o: Vector3 = Game.origin
	for i in ms.size():
		var m := ms[i]
		var wz := Vector3(0, 0, -x - 40.0 * i)  # (each 40 m ahead of the last: out of each other's shots)
		var g: float = Terrain.height(wz.x + o.x, wz.z + o.z) - o.y
		m.position = Vector3(wz.x, g + float(m.get_meta("alt")), wz.z)
		m.thrust_dir = Vector3(0, 0.2, -1.0)
	# (each shot time: the camera held on each machine in turn for a few frames, then that frame saved)
	if _snap == 0 and _next < shots.size() and t >= shots[_next]:
		_snap = 1
		_hold = 0
	var who := maxi(_snap - 1, 0)
	var c := ms[who].position + Vector3(0, 8, 0)
	var gy: float = Terrain.height(c.x + o.x, c.z + o.z) - o.y
	ground.position = Vector3(c.x, gy, c.z)
	cam.look_at_from_position(c + Vector3(38, 0, 0), c)
	if _snap > 0:
		_hold += 1
		if _hold >= 4:
			get_viewport().get_texture().get_image().save_png("%s/%s_%.1f.png" % [dir, NAMES[who], shots[_next]])
			_hold = 0
			_snap = (_snap + 1) % (ms.size() + 1)
			if _snap == 0:
				_next += 1
	if t > 6.0 and _snap == 0:
		get_tree().quit()
