extends "res://tools/thumb_horde.gd"
## Thumbnail render (the Developer 2026-12-16, the multiplayer run with moistbobo): the two players' machines side by side facing the
## camera, the BETA coming up behind them (thumb_horde.gd's), on a transparent background (tools/youtube/kage_moistbobo.py puts the
## clip's own field behind). The Developer's: the pilot save's livery, an F-15. moistbobo's: matched by eye to the clip.
## Windowed, self-quitting:
##   godot --path . --audio-driver Dummy res://tools/thumb_kage_moistbobo.tscn -- <out_dir> [--cam=px,py,pz,ax,ay,az] [--fov=f] [--nums=3,4]  (the two flight numbers: the Developer's, moistbobo's)
## -> <out_dir>/pair.png, <out_dir>/horde.png

const MOIST := {"main": "#424c2a", "trim": "#18221a", "accent": "#dccb34", "lights": "red", "pattern": "splinter", "pintle": "t87",
	"decals": {"l_shoulder": "frog", "r_shoulder": "number", "back": "frog"}}
var vp: SubViewport
var mechs: Array[MechModel] = []
var horde: Array[Node3D] = []
var cam_pos := Vector3(0, 4.5, -34)
var cam_at := Vector3(0, 9.6, 0)
var fov := 36.0
var nums := [3, 4]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1).split_floats(",")
		if not a.begins_with("--"):
			out = a
		elif a.begins_with("--cam="):
			cam_pos = Vector3(v[0], v[1], v[2])
			cam_at = Vector3(v[3], v[4], v[5])
		elif a.begins_with("--fov="):
			fov = v[0]
		elif a.begins_with("--nums="):
			nums = [int(v[0]), int(v[1])]
	rng.seed = 77
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.msaa_3d = Viewport.MSAA_8X
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 205, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.64, 0.69, 0.76)
	we.environment.ambient_light_energy = 0.6
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(we)
	cam = Camera3D.new()
	cam.fov = fov
	cam.far = 2000.0
	vp.add_child(cam)
	cam.current = true
	cam.look_at_from_position(cam_pos, cam_at)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://pilot.json"))
	var mine := Livery.normalize(d["tsf"]).duplicate(true)
	var his := Livery.apply_loadout(Livery.normalize(MOIST).duplicate(true), {"hands": {"left": "gun", "right": "gun", "grip": "one"}, "shield": false, "hand_empty": "none"})
	_mech(mine, Vector3(7.6, 0, 0), 14.0, nums[0])  # (+x is the picture's left)
	_mech(his, Vector3(-8.6, 0, 0), -14.0, nums[1])
	var n := get_child_count()
	_kind("tank", BetaMeshes.tank(), 260, 45.0, 300.0, 14.0, func(_i): return Color(0, 0, 0, rng.randf()))
	_kind("grappler", BetaMeshes.grappler(), 16, 60.0, 260.0, 14.0, func(_i): return Color(0, 0, 0, rng.randf()))
	_kind("destroyer", BetaMeshes.destroyer(), 9, 90.0, 300.0, 14.0, func(_i): return Color(-1.0, 0, 240.0 + rng.randf() * 7.0, rng.randf()))
	for c in get_children().slice(n):
		horde.append(c)


func _mech(liv: Dictionary, at: Vector3, y: float, num: int) -> void:
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, num, "f15")
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.anim_lod = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	m.position = at
	m.rotation.y = deg_to_rad(y)
	add_child(m)
	m._hands_state()
	mechs.append(m)


func _process(_d: float) -> void:
	frames += 1
	RenderingServer.global_shader_parameter_set("beta_t", 10.0)
	if frames == 100:
		for h in horde:
			h.visible = false
	elif frames == 150:
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("pair.png"))
		for h in horde:
			h.visible = true
		for m in mechs:
			m.visible = false
	elif frames == 170:
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("horde.png"))
		print("saved ", out)
		get_tree().quit()
