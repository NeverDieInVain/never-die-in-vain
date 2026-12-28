extends SceneTree
## The 3D lobby chibi's outfits, as the rooms show them (the 38° orthographic camera, the bedroom's lighting): one row per
## outfit, a woman and a man each from the front, the 3/4 and the side. Saves one PNG.
## Usage: godot --path . --resolution 1600x900 -s tools/preview_outfits3d.gd -- shots/outfits3d.png [outfit ids...]
## (no ids: "" (the old suit), hardsuit, casual)

const WOMAN := {"hair_style": 4, "hair": "#4a2e24", "skin": 1, "eyes": "#5a3a22", "suit": "#ee8226", "rank": "PILOT"}
const MAN := {"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 2, "eyes": "#2a5fd0", "suit": "#2f7cf0", "rank": "ROOKIE"}

var out := "shots/outfits3d.png"
var frames := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var ids: Array = args.slice(1) if args.size() > 1 else ["", "hardsuit", "casual"]
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.21, 0.25)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.47, 0.62)
	e.ambient_light_energy = 0.7
	env.environment = e
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 25, 0)
	sun.light_energy = 0.9
	root3.add_child(sun)
	var warm := OmniLight3D.new()
	warm.position = Vector3(-3, 2.5, 2)
	warm.light_color = Color(1.0, 0.7, 0.4)
	warm.light_energy = 2.0
	warm.omni_range = 12.0
	root3.add_child(warm)
	var ol := ShaderMaterial.new()
	ol.shader = load("res://shaders/chibi_outline3d.gdshader")
	var Ch: GDScript = load("res://scripts/chibi.gd")
	var yaws := [0.0, -0.75, -PI / 2]
	for r in ids.size():
		for b in 2:
			for k in 3:
				var look: Dictionary = (WOMAN if b == 0 else MAN).duplicate()
				if String(ids[r]) != "":
					look["outfit"] = ids[r]
				var c: Node3D = Ch.new()
				root3.add_child(c)
				c.setup(look)
				c.scale = Vector3.ONE * 1.45
				c.position = Vector3((b * 3 + k) * 0.95 - 2.4, 0, r * 2.2)
				c.rotation.y = PI + float(yaws[k])
				for n in c.find_children("*", "MeshInstance3D", true, false):
					var mi := n as MeshInstance3D
					if not (mi.material_override is ShaderMaterial):
						mi.material_overlay = ol
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 7.2
	var t := deg_to_rad(38.0)
	var mid := Vector3(0, 0.85, (ids.size() - 1) * 1.1)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), mid + Vector3(0, sin(t), cos(t)) * 20.0)
	cam.far = 60.0
	root3.add_child(cam)
	cam.current = true


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 8:
		var img := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
		img.save_png("res://" + out)
		print("saved ", out)
		return true
	return false
