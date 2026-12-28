extends Node3D
## One BETA kind's in-game mesh (BetaMeshes, at its Swarm.SIZE_K), front / side / back / three-quarter,
## a 1.8 m post beside it for scale (as the Blender inbox checks render Meshy models). Windowed, self-quitting:
##   godot --path . --resolution 900x800 --audio-driver Dummy res://tools/preview_beta_views.tscn -- <kind> <out_dir>

var kind := "destroyer"
var out := "shots/beta_views"
var f := 0
var cam: Camera3D
var size := Vector3.ONE
const VIEWS := [["front", 180.0, 12.0], ["side", 90.0, 12.0], ["back", 0.0, 12.0], ["tq", 135.0, 25.0]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		kind = args[0]
	if args.size() > 1:
		out = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true
	vc.vertex_color_is_srgb = true
	vc.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = {"destroyer": BetaMeshes.destroyer, "laser": BetaMeshes.laser, "grappler": BetaMeshes.grappler,
		"tank": BetaMeshes.tank, "warrior": BetaMeshes.warrior}[kind].call()
	mi.material_override = vc
	var k := float(Swarm.SIZE_K.get(kind, 1.0))
	mi.scale = Vector3.ONE * k
	add_child(mi)
	size = mi.mesh.get_aabb().size * k
	var post := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.25
	cm.height = 1.8
	post.mesh = cm
	post.position = Vector3(size.x * 0.5 + 1.5, 0.9, 0)
	add_child(post)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.29, 0.27)
	ground.material_override = gm
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.58, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 30
	add_child(cam)
	cam.current = true


func _process(_d: float) -> void:
	f += 1
	var i := f / 6 - 1
	if f % 6 == 0 and i >= 0 and i < VIEWS.size():
		var v: Array = VIEWS[i]
		var r := maxf(maxf(size.x, size.y), size.z) * 1.9 + 3.0
		var mid := Vector3(0, size.y * 0.45, 0)
		var t := deg_to_rad(float(v[1]))
		var e := deg_to_rad(float(v[2]))
		cam.look_at_from_position(mid + Vector3(sin(t) * cos(e), sin(e), cos(t) * cos(e)) * r, mid)
	elif f % 6 == 5 and i >= 0 and i < VIEWS.size():
		get_viewport().get_texture().get_image().save_png(out.path_join(String(VIEWS[i][0]) + ".png"))
	elif i >= VIEWS.size():
		print("saved ", out)
		get_tree().quit()
