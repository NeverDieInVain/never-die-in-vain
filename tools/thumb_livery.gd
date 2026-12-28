extends Node3D
## Thumbnail render: THE LIVERY SYSTEM. Five F-4Js (MechModel style "f4") in a squad-photo V, each in a different hangar
## livery (Livery.PRESETS, plus one custom purple / yellow scheme at the point) and a different hangar loadout (the livery's
## own weapon fields: the model fits its hands, hips and pylons from them, as the TSF HANGAR's preview does).
## A dark blue-grey studio like the hangar's: a floor, spotlight pools, a dark gradient behind; no text, no UI.
## Renders a 1080x1920 SubViewport (whatever the window), saves the shot and a transparent cut of the five machines.
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --audio-driver Dummy res://tools/thumb_livery.tscn -- <out_dir> [--cam=px,py,pz,ax,ay,az] [--fov=f]
## -> <out_dir>/render_lineup.png, <out_dir>/render_lineup_alpha.png

const W := 1080
const H := 1920

## The custom scheme (the Developer's own in the video was purple with yellow): violet over plum, yellow accents and lights.
const CUSTOM := {"main": "#6c34a8", "trim": "#24162f", "accent": "#f4c61c", "pattern": "split", "lights": "yellow",
	"decals": {"l_shoulder": "ace", "r_shoulder": "number", "chest": "star", "l_leg": "tally", "jump": "hazard"}}

## Left to right as seen: scheme (a preset's name, or "CUSTOM"), loadout (Livery.apply_loadout), "at" (x across the picture, left
## negative; z back from the camera), "turn" (deg toward the picture's middle), number, pose: "rest" (as it stands in the hangar),
## "aim" (guns up on the aim, "aim_yaw" deg toward the picture's middle, negative: outward). The back row stands on the riser (RISER m up).
var crew := [
	{"scheme": "DESERT", "lo": {"hands": {"left": "gun", "right": "gun", "grip": "one"}, "rifle": "t87s", "pylons": "t87"},
		"at": Vector2(-7, 16), "turn": 22.0, "num": 5, "pose": "aim", "aim_yaw": -46.0, "back": true},
	{"scheme": "UN BLUE", "lo": {"hands": {"left": "gun", "right": "shield", "grip": "one"}, "pylons": "t87sword", "shield_kind": "t92"},
		"at": Vector2(-10.5, 0), "turn": 24.0, "num": 2, "pose": "rest"},
	{"scheme": "CUSTOM", "lo": {"hands": {"left": "gun", "right": "sword", "grip": "two"}, "pylons": "dualsword"},
		"at": Vector2(0, -3), "turn": 0.0, "num": 1, "pose": "rest"},
	{"scheme": "RED ACE", "lo": {"hands": {"left": "gun", "right": "sword", "grip": "one"}, "pylons": "sword_t87"},
		"at": Vector2(11, 0), "turn": 12.0, "num": 3, "pose": "rest"},
	{"scheme": "IMPERIAL WHITE", "lo": {"hands": {"left": "gun", "right": "gun", "grip": "one"}, "rifle": "amws21", "pylons": "t87"},
		"at": Vector2(7, 16), "turn": 10.0, "num": 4, "pose": "aim", "aim_yaw": -28.0, "back": true},
]
const RISER := 9.0

var out := "deliverables/youtube/shorts/livery_system/art"
var frames := 0
var vp: SubViewport
var cam: Camera3D
var env: Environment
var mechs: Array[MechModel] = []
var props: Array[Node3D] = []
var cam_pos := Vector3(0.8, 3.0, -128)
var cam_at := Vector3(0.8, 17.0, 0)
var fov := 30.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	for a in args:
		if a.begins_with("--cam="):
			var v := a.substr(6).split(",")
			cam_pos = Vector3(float(v[0]), float(v[1]), float(v[2]))
			cam_at = Vector3(float(v[3]), float(v[4]), float(v[5]))
		if a.begins_with("--fov="):
			fov = float(a.substr(6))
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_studio()
	cam = Camera3D.new()
	cam.fov = fov
	cam.far = 3000.0
	vp.add_child(cam)
	cam.current = true
	for c in crew:
		var base: Dictionary = CUSTOM if c["scheme"] == "CUSTOM" else Livery.preset(String(c["scheme"]))
		var liv := Livery.normalize(base).duplicate(true)
		liv = Livery.apply_loadout(liv, c["lo"])
		if c["scheme"] == "CUSTOM":
			liv["lights"] = "yellow"
		var at: Vector2 = c["at"]
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, int(c["num"]), "f4")
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		m.anim_lod = false
		m.throttle = 0.0
		m.thrust_dir = Vector3.ZERO
		m.grounded = true
		# (the camera looks along +z from -z: the picture's left is +x; turned toward the middle, +yaw turns its front to -x)
		m.position = Vector3(-at.x, RISER if c.get("back", false) else 0.0, at.y)
		m.rotation.y = deg_to_rad(float(c["turn"]) * signf(-at.x))
		add_child(m)
		m._hands_state()
		mechs.append(m)


## The hangar studio: a dark blue-grey floor, a dark gradient behind (the sky's), a key from the front, spotlight pools
## on the floor under the machines, a cool rim light from behind.
func _studio() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.02, 0.025, 0.035)
	sm.sky_horizon_color = Color(0.11, 0.13, 0.17)
	sm.sky_curve = 0.25
	sm.ground_horizon_color = Color(0.11, 0.13, 0.17)
	sm.ground_bottom_color = Color(0.03, 0.035, 0.045)
	sm.sun_angle_max = 0.0
	sm.sun_curve = 0.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.76)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.11, 0.145)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	we.environment = env
	add_child(we)
	# key: from the front, above and the picture's left, warm white
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 200, 0)
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 200.0
	add_child(key)
	# rim: from behind and above, cool blue, the outlines off the dark behind
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, 15, 0)
	rim.light_energy = 1.4
	rim.light_specular = 0.15
	rim.light_color = Color(0.55, 0.7, 1.0)
	add_child(rim)
	# the pools: a spot straight down over each place
	for c in crew:
		var at: Vector2 = c["at"]
		var sp := SpotLight3D.new()
		sp.position = Vector3(-at.x, 46, at.y - 6)
		sp.rotation_degrees = Vector3(-90, 0, 0)
		sp.spot_range = 80.0
		sp.spot_angle = 12.0
		sp.spot_attenuation = 0.6
		sp.spot_angle_attenuation = 2.5
		sp.light_energy = 70.0 if c["scheme"] == "CUSTOM" else 42.0
		sp.light_color = Color(0.85, 0.9, 1.0)
		add_child(sp)  # (kept for the cut too: they light the machines' tops)
	# the floor
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 1200)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.07, 0.08, 0.1)
	mat.roughness = 0.7
	mat.metallic_specular = 0.15  # (the sky's reflection off it had lit it a pale blue)
	pm.material = mat
	var fl := MeshInstance3D.new()
	fl.mesh = pm
	add_child(fl)
	props.append(fl)
	# a soft glow on the dark behind the group (a radial gradient on a far quad, unlit): the studio's backdrop
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 256
	gt.height = 256
	var gr := Gradient.new()
	gr.set_color(0, Color(0.2, 0.25, 0.33, 0.6))
	gr.set_color(1, Color(0.2, 0.25, 0.33, 0.0))
	gt.gradient = gr
	var qm := QuadMesh.new()
	qm.size = Vector2(240, 150)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_texture = gt
	gmat.disable_fog = true
	qm.material = gmat
	var glow := MeshInstance3D.new()
	glow.mesh = qm
	glow.position = Vector3(0, 22, 220)
	glow.rotation_degrees = Vector3(0, 180, 0)  # (its face toward the camera, on -z)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
	props.append(glow)
	# the riser the back row stands on (a squad photo's back step): a dark block, a lit edge along its front
	var bm := BoxMesh.new()
	bm.size = Vector3(60, RISER, 16)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.1, 0.12, 0.155)
	rmat.roughness = 0.75
	rmat.metallic_specular = 0.15
	bm.material = rmat
	var rs := MeshInstance3D.new()
	rs.mesh = bm
	rs.position = Vector3(0, RISER * 0.5, 16)
	add_child(rs)
	props.append(rs)


func _process(_dt: float) -> void:
	frames += 1
	for i in mechs.size():
		var m := mechs[i]
		var c: Dictionary = crew[i]
		match String(c["pose"]):
			"aim":
				m.arms_up = 1.0
				var at: Vector2 = c["at"]
				m.aim = Vector2(deg_to_rad(14.0), deg_to_rad(float(c.get("aim_yaw", 0.0)) * signf(-at.x)))
			_:
				m.aim = Vector2.ZERO
	if frames == 5:
		cam.look_at_from_position(cam_pos, cam_at)
	if frames == 149:
		for i in mechs.size():
			var m := mechs[i]
			print("MECH ", i, " ", crew[i]["scheme"], " | ", Livery.hands_text(m.livery), " | pylons ", Livery.pylon_sides(String(m.livery["pintle"])),
				" rifle ", m.livery["rifle"], " | rifles vis ", [m.rifles[0].visible, m.rifles[1].visible], " holst ", m.holster_arm, " shield ", m.shield_fitted)
	if frames == 150:
		vp.get_texture().get_image().save_png(out.path_join("render_lineup.png"))
		for p in props:
			p.visible = false
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.fog_enabled = false
		env.glow_enabled = false
		vp.transparent_bg = true
	if frames == 160:
		vp.get_texture().get_image().save_png(out.path_join("render_lineup_alpha.png"))
		print("saved ", out)
		get_tree().quit()
