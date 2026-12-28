extends SceneTree
## HEAD RESOLUTION COMPARISON (the Developer 2026-10-31: "is it possible to go a higher size so the head reads a bit
## less pixelly from a distance?", the body to stay as it is): three refined chibis side by side in the lobby's own
## view (orthographic, -30 pitch, 45 yaw, zoom 3.2, scale 1.3, the lobby's sun): the current c48 head (~31 px), the
## finer c70 head (~45 px) on the unchanged 96 body, and the c70 head with the body's shading on the finer grid too.
## Saves a PNG and quits.
## Usage: godot --path . --resolution 1920x1080 -s tools/head_res_compare.gd -- <out.png> [--zoom=3.2] [--hair=a2_lowpony] [--c96]
## (--c96: the 31, 45 and 62 px heads instead, the body as it is)

const LOOK := {"refined": true, "body": "female", "hair_style": 1, "hair": "#644034", "skin": 1, "eyes": "#2a5fd0",
	"suit": "#c8322e", "age": "veteran"}
const SCALE := 1.3
const GAP := 0.75  # m between the figures (along the camera's right)
var out := "shots/head_res_compare.png"
var frames := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var zoom := 3.2
	var hair := "a2_lowpony"
	for a in args:
		if a.begins_with("--zoom="):
			zoom = float(a.substr(7))
		elif a.begins_with("--hair="):
			hair = a.substr(7)
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#6a645c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1.0, 0.93, 0.84)
	env.environment.ambient_light_energy = 0.42
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.light_energy = 0.75
	sun.rotation_degrees = Vector3(-38, 70, 0)
	root3.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = zoom
	cam.rotation_degrees = Vector3(-30.0, 45.0, 0)
	var right := cam.basis.x
	cam.position = Vector3(0, 0.5, 0) + cam.basis.z * 10.0
	root3.add_child(cam)
	cam.current = true
	var base := LOOK.duplicate()
	base.merge(Chibi.REFINED_HARDSUIT, true)
	base["gpt_hair"] = hair
	var variants := [
		{"head_gpt": "c48"},  # current
		{"head_gpt": "c70", "body_ppm": Chibi.HEAD_PPM},  # finer head, body as it is
		{"head_gpt": "c70"},  # finer head, body shading finer too
	]
	if "--c96" in args:  # (2026-11-01: the 31 / 45 / 62 px heads, all on the body as it is)
		variants = [{"head_gpt": "c48", "gpt_hair": "lowpony"}, {"head_gpt": "c70", "body_ppm": Chibi.HEAD_PPM},
			{"head_gpt": "c96", "gpt_hair": "new_lowpony"}]
	for i in variants.size():
		var lk := base.duplicate()
		lk.merge(variants[i], true)
		var h := Node3D.new()
		h.position = right * (i - 1) * GAP
		h.scale = Vector3.ONE * SCALE
		h.rotation.y = deg_to_rad(45.0) + PI  # (facing the camera, as the lobby spawns her)
		root3.add_child(h)
		var c := Chibi.new()
		c.setup(lk)
		h.add_child(c)


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 12:
		var img := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
		img.save_png("res://" + out)
		print("saved ", out)
		return true
	return false
