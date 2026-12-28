extends SubViewport
## The little studio a PILOT COMMS picture is filmed in: a camera, three lights and one face (face.gd) at a time, shown with
## use(). One viewport for everyone who talks; it only draws while a line is up (comms.gd). By Codex; docs in comms.gd.
const Face = preload("res://scripts/pilot_comms/face.gd")
const LABELS = ["Neutral", "Smile", "Focused", "Worried", "Alarmed", "Relieved"]
const MOODS = [[0, 0, 0], [0, 4, 8], [4, 1, 10], [1, 2, 9], [3, 3, 5], [5, 4, 8]]  # the eyes, the brows and the resting mouth
const MOUTHS = ["Rest", "Part", "A", "E", "I", "O", "U", "Teeth", "Smile", "Frown", "Clench", "Shout"]

var face: Face
var blink_at := -1.0
var mood := 0
var pose := 0
var eye := 0
var _cam: Camera3D
var _last_time := -1.0
var _affect := Vector2.ZERO  # (the mood, eased: how curved the mouth is, how tense)
var _motion := Vector4.ZERO  # (the voice, eased: jaw, spread, rounding, teeth)


func setup(pixels: Vector2i) -> void:
	size = pixels
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	msaa_3d = Viewport.MSAA_4X
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam = Camera3D.new()
	_cam.fov = 27.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b1726")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9c9ff")
	env.ambient_light_energy = 0.57
	_cam.environment = env
	add_child(_cam)
	_light(Vector3(-28, -30, 0), Color("ffebd4"), 1.8)
	_light(Vector3(-12, 133, 0), Color("52ceff"), 4.5)
	_light(Vector3(22, 20, 0), Color("68dfff"), 0.55)


func _light(angles: Vector3, tint: Color, energy: float) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = angles
	sun.light_color = tint
	sun.light_energy = energy
	add_child(sun)


func use(f: Face) -> void:
	if face != null and face != f:
		face.model.visible = false
	face = f
	if f.model.get_parent() == null:
		add_child(f.model)
	f.model.visible = true
	_cam.position = Vector3(0, 1.595 + f.male * 0.016, 0.862)
	_affect = Vector2.ZERO
	_motion = Vector4.ZERO
	blink_at = -1.0


## `viseme` < 0: the mouth from the voice (`speech`); else one of MOUTHS (the studio's buttons).
func animate(t: float, expression: int, viseme: int, speech: Vector4) -> void:
	var dt := clampf(t - _last_time, 0.0, 0.1)
	_last_time = t
	var affect := Vector2([0.0, 1.0, -0.35, -0.78, -0.38, 1.0][expression], float(expression in [2, 4]))
	_affect = _affect.lerp(affect, 1.0 - exp(-dt * 10.0))
	_motion = _motion.lerp(speech, 1.0 - exp(-dt * 33.0))
	mood = expression
	var state: Array = MOODS[mood]
	pose = viseme if viseme >= 0 else state[2]
	eye = state[0]
	var since := t - blink_at
	if since >= 0.0 and since < 0.225:
		eye = 2 if since > 0.035 and since < 0.165 else 1
	var mat := face.mat
	mat.set_shader_parameter("eyelid", float(eye))
	mat.set_shader_parameter("eyebrow", float(state[1]))
	mat.set_shader_parameter("mouth", float(viseme))
	mat.set_shader_parameter("expression", _affect)
	mat.set_shader_parameter("speech", _motion)
	var phase := t + face.male * 2.43
	var side := sin(phase * 1.57)
	mat.set_shader_parameter("gaze", 3.5 * tanh(4.0 * sin(phase * 2.15)))
	var pitch := 2.1 * sin(phase * 2.9) + 1.6 * sin(t * 7.1) * _motion.x
	pitch += 1.7 * _affect.y + 2.0 * minf(_affect.x, 0.0)
	var rot := Vector3(pitch, 6.7 * side + 2.2 * sin(phase * 3.2), 2.3 * sin(phase * 1.8))
	var q := face.sk.get_bone_global_rest(face.head).basis.orthonormalized().get_rotation_quaternion()
	face.sk.set_bone_pose_rotation(face.head, face.rest * q.inverse() * Quaternion.from_euler(rot * PI / 180.0) * q)
	face.model.position.y = 0.002 * sin(phase * 2.3)
