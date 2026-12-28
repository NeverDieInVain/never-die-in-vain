extends Node3D
## LaserKill's burn-through on the Kagerou, standing still in a plain grey studio (no topple, no fire): the
## hole from the entry side, the exit side, a quarter and close up, white-hot, cooling and cold. A scene, so
## the Game autoload is there (MechModel needs it).
##   godot --path . --resolution 1100x1100 --position 1900,600 --audio-driver Dummy res://tools/laser_hole_shots.tscn -- <out dir> [cockpit|reactor|fuel] [heavy] [orbit]
## Out: <dir>/hole_<spot>_<shot>.png. Quits by itself. "orbit": no stills, the camera circles the torso for
## ORBIT_S s from the strike (for a Movie Maker clip: --write-movie <file>.avi --fixed-fps 60).

const SHOTS := [
	# [name, the camera, the look point, fov, s after the strike]
	["entry_hot", Vector3(-6, 15, -24), Vector3(0, 12, 0), 40.0, 0.4],
	["entry_close", Vector3(-3, 13.5, -10), Vector3(0, 12.5, 0), 45.0, 0.6],
	["exit_hot", Vector3(5, 13, 24), Vector3(0, 12, 0), 40.0, 0.8],
	["quarter", Vector3(-18, 14, -14), Vector3(0, 12, 0), 40.0, 1.2],
	["entry_cooling", Vector3(-6, 15, -24), Vector3(0, 12, 0), 40.0, 3.0],
	["exit_cold", Vector3(5, 13, 24), Vector3(0, 12, 0), 40.0, 8.0],
]

const ORBIT_S := 10.0
var out := "."
var orbit := false
var spot := "cockpit"
var heavy := false
var cam: Camera3D
var m: MechModel
var lk: LaserKill
var frames := 0
var t := -1.0
var shot := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		spot = args[1]
	heavy = args.has("heavy")
	orbit = args.has("orbit")
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)
	m.set_unarmed(true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = gm
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 145, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.72)
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.glow_enabled = true
	add_child(env)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	lk = LaserKill.new()
	add_child(lk)


func _process(dt: float) -> void:
	frames += 1
	if orbit and frames < 30:
		_orbit_cam(-0.35)
	if frames == 30:
		var i := 0
		for k in LaserKill.SPOTS.size():
			if LaserKill.SPOTS[k][0] == spot:
				i = k
		# A Laser-class far ahead (the model faces -z) and below, a little to its left: the beam up through the machine.
		lk._start(2, m, Vector3(-120, -90, -900), i + (8 if heavy else 0), 999.0)
		t = 0.0
		print("struck: %d parts holed" % (lk._live[0] as LaserKill.Burn).parts.size() if not lk._live.is_empty() else "struck: nothing")
		return
	if t < 0.0:
		return
	t += dt
	if orbit:
		# Half way round: from the entry side (ahead, a little left) past its right side to the exit (behind).
		_orbit_cam(-0.35 + clampf(t / ORBIT_S, 0.0, 1.0) * (PI + 0.7))
		if t >= ORBIT_S:
			get_tree().quit()
		return
	if shot >= SHOTS.size():
		get_tree().quit()
		return
	var s: Array = SHOTS[shot]
	cam.fov = float(s[3])
	cam.look_at_from_position(s[1], s[2])
	if t >= float(s[4]):
		get_viewport().get_texture().get_image().save_png(out.path_join("hole_%s%s_%s.png" % [spot, "_heavy" if heavy else "", s[0]]))
		print("saved ", s[0], " at ", t)
		shot += 1


func _orbit_cam(a: float) -> void:
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(sin(a) * 17.0, 14.0, -cos(a) * 17.0), Vector3(0, 12.3, 0))
