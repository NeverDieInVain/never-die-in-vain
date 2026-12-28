extends SceneTree
## Jump-mode animation check: drives one MechModel (motion-driven pose on) through a scripted
## sequence on flat ground and saves frames: a walk cycle, a boosted run, strafes left and
## right, a diagonal, a sideways hop (crouch, push, air, landing), the hover legs, and the
## rifle arms aiming left / right / up / down.
## Usage: godot --path . --resolution 960x600 -s tools/preview_gait.gd -- shots/dir [view] [only]
## view: "side" (default), "quarter", "front", "back34" or "fixed" (a still camera). only: one segment's name (walk, run, strafe_r,
## strafe_l, diag, back, hop, hover, aim).

var dir := "shots/gait"
var view := "side"
var only := ""
var m: MechModel
var cam: Camera3D
var t := 0.0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var _seg := -1
var _seg_t := 0.0
var _shot_i := 0
var _hop_x := 0.0
var _hop_peak := 0.0
var _seg_start := Vector3.ZERO
# [name, seconds, shot times within the segment]
const SEGS := [
	["walk", 3.2, [1.6, 1.78, 1.96, 2.14, 2.32, 2.5, 2.68, 2.86]],
	["run", 4.0, [2.6, 2.9, 3.2, 3.5, 3.8]],
	["strafe_r", 3.0, [1.6, 1.85, 2.1, 2.35, 2.6]],
	["strafe_l", 3.0, [1.6, 1.85, 2.1, 2.35, 2.6]],
	["diag", 3.0, [1.8, 2.1, 2.4, 2.7]],
	["back", 3.0, [1.8, 2.2, 2.6]],
	["hop", 3.6, [0.05, 0.17, 0.3, 0.6, 1.1, 1.7, 2.06, 2.2, 2.5]],
	["hover", 5.0, [1.5, 2.5, 3.3, 4.2, 4.8]],
	["aim", 6.0, [1.2, 2.4, 3.6, 4.8, 5.9]],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		view = args[1]
	if args.size() > 2:
		only = args[2]
	DirAccess.make_dir_recursive_absolute(dir)
	var root := Node3D.new()
	get_root().add_child(root)
	m = MechModel.new()
	m.stance = 0.0
	m.throttle = 0.05
	root.add_child(m)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	plane.subdivide_width = 0
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.46, 0.36)
	gm.uv1_triplanar = true
	gm.uv1_scale = Vector3(0.1, 0.1, 0.1)
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, Color(0.42, 0.46, 0.36))
	img.set_pixel(1, 1, Color(0.42, 0.46, 0.36))
	img.set_pixel(1, 0, Color(0.36, 0.4, 0.31))
	img.set_pixel(0, 1, Color(0.36, 0.4, 0.31))
	var tex := ImageTexture.create_from_image(img)
	gm.albedo_texture = tex
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 150, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.72)
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	cam.current = true
	_next_seg()


func _next_seg() -> void:
	_seg += 1
	while _seg < SEGS.size() and only != "" and SEGS[_seg][0] != only:
		_seg += 1
	_seg_t = 0.0
	_shot_i = 0
	_seg_start = m.position if m else Vector3.ZERO
	vel = Vector3.ZERO
	m.crouch = 0.0
	m.aim = Vector2.ZERO
	m.throttle = 0.05
	m.grounded = true
	if _seg < SEGS.size():
		print("segment %s" % SEGS[_seg][0])


func _process(dt: float) -> bool:
	if _seg >= SEGS.size() or m == null or t > 60.0:
		quit()
		return false
	dt = 1.0 / 60.0  # fixed steps: the same frames every run
	t += dt
	_seg_t += dt
	var seg: Array = SEGS[_seg]
	var name: String = seg[0]
	var st := _seg_t
	var want := Vector3.ZERO  # wanted velocity in the model's frame (x right, z forward)
	var rate := 1.0  # stride rate factor (boost skims: 0.3)
	var g := true
	match name:
		"walk":
			want = Vector3(0, 0, 22.0)
		"run":
			want = Vector3(0, 0, 70.0 if st > 0.5 else 30.0)
			m.throttle = 0.7 if st > 0.5 else 0.05
			rate = 0.3 if st > 0.5 else 1.0
		"strafe_r":
			want = Vector3(18.0, 0, 0)
		"strafe_l":
			want = Vector3(-18.0, 0, 0)
		"diag":
			want = Vector3(14.0, 0, 18.0)
		"back":
			want = Vector3(0, 0, -16.0)
		"hop":
			# Q-style: 0.18 s crouch, then 14 m/s sideways and 10.5 m/s up, 11 m/s^2 gravity.
			if st < 0.18:
				m.crouch = 1.0
			elif m.grounded or pos.y > 0.0 or vel.y > 0.0:
				if m.grounded and st < 0.25:
					m.crouch = 0.0
					m.grounded = false
					vel = Vector3(-14.0, 10.5, 0)
					_hop_x = pos.x
				if not m.grounded:
					vel.y -= 11.0 * dt
					pos += vel * dt
					_hop_peak = maxf(_hop_peak, pos.y)
					if pos.y <= 0.0:
						pos.y = 0.0
						vel = Vector3(vel.x, 0, 0)
						m.grounded = true
						print("hop: %.1f m sideways, apex %.1f m, landed at %.2f s" % [absf(pos.x - _hop_x), _hop_peak, st])
			if m.grounded:
				vel.x = move_toward(vel.x, 0.0, 50.0 * dt)
				pos += Vector3(vel.x, 0, 0) * dt
			g = m.grounded
		"hover":
			g = false
			m.grounded = false
			m.throttle = 0.42
			pos.y = move_toward(pos.y, 4.0, dt * 6.0)
			if st > 1.8 and st < 3.0:
				want = Vector3(0, 0, 60.0)
			elif st > 3.0 and st < 4.0:
				want = Vector3(0, 0, 0)
			elif st >= 4.0:
				want = Vector3(45.0, 0, 0)
		"aim":
			var aims := [Vector2(0, 0), Vector2(0, deg_to_rad(55.0)), Vector2(0, deg_to_rad(-55.0)), Vector2(deg_to_rad(28.0), 0), Vector2(deg_to_rad(-38.0), 0)]
			m.aim = aims[clampi(int(st / 1.2), 0, 4)]
			if fmod(st, 0.1) < dt and st > 0.6:
				m.fire_rifle(-1)
	if name != "hop":
		var cur := Vector3(vel.x, 0, vel.z)
		cur = cur.move_toward(want, 60.0 * dt)
		vel = Vector3(cur.x, vel.y, cur.z)
		pos += Vector3(vel.x, 0, vel.z) * dt
		if g:
			m.grounded = true
			pos.y = 0.0
	if m.grounded:
		m.stride += Vector2(vel.x, vel.z).length() * dt / 7.0 * rate
	# The model faces -Z; its local x is world x here (no yaw).
	m.position = Vector3(pos.x, pos.y, -pos.z)
	var c := m.position + Vector3(0, 9, 0)
	match view:
		"quarter":
			cam.look_at_from_position(c + Vector3(-20, 6, -22), c)
		"front":
			cam.look_at_from_position(c + Vector3(0, 3, -32), c)
		"fixed":  # a still camera in front of where the segment began (the hop's arc)
			var o := _seg_start + Vector3(-13, 7, 0)
			cam.look_at_from_position(o + Vector3(0, 0, -58), o)
		"back34":
			cam.look_at_from_position(c + Vector3(26, 10, 32), c)
		_:
			cam.look_at_from_position(c + Vector3(30, 1, 0), c)
	var shots: Array = seg[2]
	if _shot_i < shots.size() and st >= float(shots[_shot_i]):
		var path := "%s/%s_%s_%d.png" % [dir, view, name, _shot_i]
		get_root().get_texture().get_image().save_png(path)
		_shot_i += 1
	if st >= float(seg[1]):
		_next_seg()
	return false
