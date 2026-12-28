extends SceneTree
## V3's RCS jets (MechV3.pose_rcs): the model flown through a sideways kick, a braking retro, a surge,
## a roll and a pivot, a frame saved at each one's peak, the camera riding along.
## Usage: godot --path . --resolution 700x700 --fixed-fps 60 -s tools/v3_rcs_shots.gd -- <out dir>
## Out: <dir>/rcs_<event>.png

const EVENTS := ["cruise", "kick_right", "kick_left", "retro", "surge", "roll_left", "roll_right", "pivot_left"]
const EV_T := 1.2  # seconds an event (its burst in the first 0.25 s, the shot at 0.18 s)

var out := "."
var m: MechModel
var cam: Camera3D
var t := 0.0
var pos := Vector3(0, 8, 0)
var vel := Vector3(0, 0, -60)
var yaw := 0.0
var roll := 0.0
var _shot_ev := -1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var root := Node3D.new()
	get_root().add_child(root)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "v3")
	m.stance = 1.0
	m.throttle = 0.6
	m.grounded = false
	m.thrust_dir = Vector3(0, 0.25, -1.0)
	root.add_child(m)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.47, 0.55)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	cam.current = true


func _process(dt: float) -> bool:
	# (run with --fixed-fps 60: the model reads its motion off the same steps)
	t += dt
	var ei := int(t / EV_T) - 1  # (the first EV_T settles)
	if ei >= EVENTS.size():
		quit()
		return false
	var et := fmod(t, EV_T)
	var burst := ei >= 0 and et < 0.25
	var ev: String = EVENTS[ei] if ei >= 0 else "settle"
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	if burst:
		match ev:
			"kick_right": vel += right * 140.0 * dt
			"kick_left": vel -= right * 140.0 * dt
			"retro": vel -= fwd * 160.0 * dt
			"surge": vel += fwd * 160.0 * dt
			"roll_left": roll += 4.0 * dt
			"roll_right": roll -= 4.0 * dt
			"pivot_left": yaw += 5.0 * dt
	else:
		# (back to a steady cruise between events)
		var want := fwd * 60.0
		vel = vel.lerp(want, minf(dt * 2.0, 1.0))
		roll = lerpf(roll, 0.0, minf(dt * 3.0, 1.0))
	pos += vel * dt
	m.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
	m.position = pos
	var cfwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var cright := Vector3(cos(yaw), 0, -sin(yaw))
	cam.look_at_from_position(pos - cfwd * 22.0 + cright * 14.0 + Vector3(0, 9, 0), pos + Vector3(0, 6, 0))
	if ei >= 0 and ei != _shot_ev and et >= 0.18:
		_shot_ev = ei
		get_root().get_texture().get_image().save_png(out.path_join("rcs_%s.png" % ev))
	return false
