extends Node3D
## THE 6 x 6 m TEST ROOM in the game (2026-10-24, the Developer: "try it with a chibi, do a sitting anim on the couch
## etc"). The room is the Blender build (tools/blender/testroom.py -> testroom_export.py -> assets/lounge/testroom/
## testroom.glb: the hub-style GPT art, the Meshy furniture); the camera is the game's (orthographic, 38 degrees down,
## from the south), the light matched to the Blender render; the pilots are the game's own 3D chibis.
##
## Keys: WASD walk, Shift run, F sit on the sofa / stand, E use the terminal, Esc quit. The south door opens as you near it.
## Flags (after --): --demo  a scripted run (in through the door, sit on the sofa, get up, use the terminal), then quit.
## Coordinates: Blender (x, y, z) -> Godot (x, z, -y); the room's floor is x, z in -3..3, the door at z = +3.

const ROOM := "res://assets/lounge/testroom/testroom.glb"
const SCALE := 1.45      # the chibi at the room's human scale (seated hips 0.27 m x 1.45 = the sofa's 0.40 m seat)
const WALK := 1.6
const RUN := 2.8
const SEATS := [Vector3(-1.95, 0, -1.6), Vector3(-1.4, 0, -1.6), Vector3(-0.85, 0, -1.6)]  # the sofa's three places (facing south)
const TERMINAL := Vector3(1.55, 0, -1.72)  # standing at the archive terminal (facing north)
## Furniture footprints (x0, x1, z0, z1), grown a little for the chibi's body.
const BLOCKS := [[-2.45, -0.35, -2.25, -1.3], [-1.95, -0.85, -1.1, -0.4], [0.4, 2.7, -2.98, -2.0], [-3.0, -2.2, -3.0, -2.2],
	[2.05, 3.0, 1.95, 3.0], [-1.45, -0.75, 2.75, 3.0], [0.75, 1.45, 2.75, 3.0]]

var room: Node3D
var me: Chibi
var mate: Chibi
var leaves := []   # [node, closed x, side]
var door := 0.0
var beacons: Array[OmniLight3D] = []
var cam: Camera3D
var hud: Label
var demo := false
var _t := 0.0
var _steps: Array = []
var _target := Vector3.INF
var _sat := -1


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.47, 0.62)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.4
	env.environment = e
	add_child(env)
	var top := DirectionalLight3D.new()  # (the Blender render's soft overhead: a cool light from above)
	top.rotation_degrees = Vector3(-75, 15, 0)
	top.light_energy = 0.55
	top.light_color = Color(0.82, 0.88, 1.0)
	top.shadow_enabled = true
	top.directional_shadow_max_distance = 20.0
	add_child(top)
	for x in [-2.75, 0.05, 2.75]:  # the sconces' warm pools
		var l := OmniLight3D.new()
		l.position = Vector3(x, 2.2, -2.3)
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = 2.2
		l.omni_range = 5.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = true
		add_child(l)
	var tl := OmniLight3D.new()  # the terminal's screens
	tl.position = Vector3(1.55, 1.2, -1.9)
	tl.light_color = Color(0.5, 0.75, 1.0)
	tl.light_energy = 0.5
	tl.omni_range = 2.2
	add_child(tl)
	room = (load(ROOM) as PackedScene).instantiate()
	add_child(room)
	for n in ["door_L", "door_R"]:
		var leaf := room.find_child(n, true, false) as Node3D
		if leaf != null:
			leaves.append([leaf, leaf.position.x, -1.0 if n == "door_L" else 1.0])
	for x in [-1.32, 1.32]:
		var b := OmniLight3D.new()
		b.position = Vector3(x, 1.8, 3.0)
		b.light_color = Color(1.0, 0.55, 0.12)
		b.light_energy = 0.0
		b.omni_range = 3.0
		add_child(b)
		beacons.append(b)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT  # (the whole room's height in view, whatever the window's shape)
	cam.size = 7.4
	var t := deg_to_rad(38.0)
	var target := Vector3(0, 1.25, -0.05)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), target + Vector3(0, sin(t), cos(t)) * 20.0)
	cam.far = 60.0
	add_child(cam)
	cam.current = true
	# the pilots: you, and a wingmate already on the sofa
	me = _chibi(Chibi.default_look())
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	mate = _chibi(Chibi.random_look(rng))
	mate.position = SEATS[0]
	mate.rotation.y = PI
	mate.sitting = true
	if demo:
		me.position = Vector3(0.0, 0, 4.2)
		me.rotation.y = 0.0
		_demo_steps()
	else:
		me.position = Vector3(0.6, 0, 1.0)
		me.rotation.y = PI
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(14, 10)
	hud.add_theme_font_size_override("font_size", 16)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud)
	hud.visible = not demo


func _chibi(look: Dictionary) -> Chibi:
	var c := Chibi.new()
	add_child(c)
	c.setup(look)
	c.scale = Vector3.ONE * SCALE
	var ol := ShaderMaterial.new()  # (the chibi sprites' dark outline: an inverted hull)
	ol.shader = preload("res://shaders/chibi_outline3d.gdshader")
	for n in c.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.material_override is ShaderMaterial):
			mi.material_overlay = ol
	return c


## The scripted run: [time, what].
func _demo_steps() -> void:
	_steps = [
		[0.6, func(): _target = Vector3(0.0, 0, 1.6)],             # in through the door
		[3.2, func(): _target = Vector3(-0.2, 0, -0.35)],
		[4.4, func(): _target = Vector3(-0.32, 0, -1.25)],          # round the table's end, in front of the sofa
		[5.2, func(): _sit_at(2)],                                   # sit
		[10.0, func(): _stand()],
		[10.6, func(): _target = Vector3(0.6, 0, -1.35)],
		[11.6, func(): _target = TERMINAL],                          # over to the terminal
		[13.0, func(): me.rotation.y = 0.0; me.using = true],
		[17.0, func(): me.using = false; _target = Vector3(0.0, 0, 1.4)],
		[19.0, func(): _target = Vector3(0.0, 0, 4.4)],              # and out
		[22.5, func(): get_tree().quit()],
	]


func _sit_at(i: int) -> void:
	_target = Vector3.INF
	_sat = i
	var s: Vector3 = SEATS[i]
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(me, "rotation:y", PI, 0.25)
	tw.parallel().tween_property(me, "position", s, 0.45)
	me.sitting = true


func _stand() -> void:
	me.sitting = false
	if _sat >= 0:
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(me, "position", Vector3(SEATS[_sat].x + 0.45, 0, -1.25), 0.45)
	_sat = -1


func _free(p: Vector3) -> bool:
	if p.x < -2.78 or p.x > 2.78 or p.z < -2.75:
		return false
	if p.z > 2.8 and (absf(p.x) > 0.75 or door < 0.8):
		return false
	for b in BLOCKS:
		if p.x > b[0] and p.x < b[1] and p.z > b[2] and p.z < b[3]:
			return false
	return true


func _process(dt: float) -> void:
	_t += dt
	while not _steps.is_empty() and _t >= float(_steps[0][0]):
		(_steps.pop_front()[1] as Callable).call()
	var dir := Vector3.ZERO
	var speed := WALK
	if demo:
		if _target != Vector3.INF:
			var d := _target - me.position
			d.y = 0
			if d.length() > 0.05:
				dir = d.normalized()
			else:
				_target = Vector3.INF
	elif not me.sitting:
		if Input.is_key_pressed(KEY_W): dir.z -= 1
		if Input.is_key_pressed(KEY_S): dir.z += 1
		if Input.is_key_pressed(KEY_A): dir.x -= 1
		if Input.is_key_pressed(KEY_D): dir.x += 1
		speed = RUN if Input.is_key_pressed(KEY_SHIFT) else WALK
		dir = dir.normalized()
	if dir != Vector3.ZERO and not me.sitting:
		var step := dir * speed * dt
		var np := me.position
		if demo or _free(np + Vector3(step.x, 0, 0)):
			np.x += step.x
		if demo or _free(np + Vector3(0, 0, step.z)):
			np.z += step.z
		me.position = np
		me.rotation.y = atan2(-dir.x, -dir.z)
		me.move = lerpf(me.move, speed / RUN, minf(dt * 8.0, 1.0))
		me.using = false
	else:
		me.move = lerpf(me.move, 0.0, minf(dt * 8.0, 1.0))
	# the door: opens while anyone is near it; the beacons glow and pulse while it moves or stands open
	var near := me.position.distance_to(Vector3(0, 0, 3.0)) < 1.7
	door = move_toward(door, 1.0 if near else 0.0, dt * 1.4)
	for lf in leaves:
		var n: Node3D = lf[0]
		n.position.x = lf[1] + lf[2] * smoothstep(0.0, 1.0, door) * 0.96
	for b in beacons:
		b.light_energy = (0.6 + 0.4 * sin(_t * 9.0)) * 1.6 if door > 0.02 and door < 0.98 or near else 0.0
	if not demo:
		hud.text = "TEST ROOM  -  WASD walk, Shift run, F sit / stand, E use the terminal, Esc quit"


func _unhandled_input(ev: InputEvent) -> void:
	if demo or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE:
			get_tree().quit()
		KEY_F:
			if me.sitting:
				_stand()
			else:
				var best := -1
				for i in SEATS.size():
					if i == 0:
						continue  # (your wingmate's place)
					if Vector2(me.position.x - SEATS[i].x, me.position.z - SEATS[i].z).length() < 0.95:
						best = i
				if best >= 0:
					_sit_at(best)
		KEY_E:
			if me.position.distance_to(TERMINAL) < 0.8:
				me.rotation.y = 0.0
				me.using = not me.using
