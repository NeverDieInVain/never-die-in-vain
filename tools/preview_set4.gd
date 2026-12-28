extends Node
## The set 4 pilots in one outfit, as Set4Pilot builds them (its skin, eye and hair shaders on): three women and three
## men, front, 3/4 and back, level camera, grey backdrop. For checking a new or re-exported outfit's files.
## Usage: godot --path . --resolution 1800x900 res://tools/preview_set4.tscn -- shots/set4_hardsuit.png hardsuit [hat]
## (A scene, not -s: Set4Pilot needs the autoloads; any user argument keeps the game on its test saves.)
## (outfit: a Set4Pilot.PREFIX key; "hat": the hat-hair file of each, where the outfit has one;
##  "heads:<female|male>:<first style index>[:<tint hex>]": four hairstyles close up, all tinted, from a little above)

const FIGS := [["female", "pixie", 0.0], ["female", "ponytail", -0.75], ["female", "bob", PI],
	["male", "spiky", 0.0], ["male", "sidepart", -0.75], ["male", "crewcut", PI]]
const SKINS := [Color(0.98, 0.77, 0.63), Color(0.80, 0.58, 0.44), Color(0.98, 0.77, 0.63),
	Color(0.55, 0.38, 0.28), Color(0.98, 0.77, 0.63), Color(0.98, 0.77, 0.63)]

var out := "shots/set4_preview.png"
var frames := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var outfit := String(args[1]) if args.size() > 1 else "hardsuit"
	var hat := args.size() > 2 and String(args[2]) == "hat"
	var root3 := Node3D.new()
	add_child(root3)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.57, 0.6)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.88)
	e.ambient_light_energy = 0.8
	env.environment = e
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_energy = 1.0
	root3.add_child(sun)
	var heads := args.size() > 2 and String(args[2]).begins_with("heads:")  # heads:<female|male>:<first style>[:<tint hex>]
	var figs: Array = FIGS
	var tint := Color(0.75, 0.2, 0.25)
	if heads:
		var hp := String(args[2]).split(":")
		var styles: Array = (Set4Pilot.HAIR_M + Set4Pilot.SPECIAL_M) if hp[1] == "male" else Set4Pilot.HAIR_F
		figs = []
		for k in range(int(hp[2]), mini(int(hp[2]) + 4, styles.size())):
			figs.append([hp[1], styles[k], -0.6])
		if hp.size() > 3:
			tint = Color(hp[3])
	for i in figs.size():
		var f: Array = figs[i]
		var pre := String(Set4Pilot.PREFIX[f[0]][outfit])
		var path := Set4Pilot.DIR + pre + String(f[1]) + ".glb"
		if hat and ResourceLoader.exists(Set4Pilot.DIR + pre + "cap.glb"):
			path = Set4Pilot.DIR + pre + "cap.glb"
		var holder := Node3D.new()
		root3.add_child(holder)
		holder.position = Vector3((i - 2.5) * 0.8, 0, 0)
		if heads:
			holder.position = Vector3((i - 1.5) * 1.25, 0, 0)
			holder.scale = Vector3.ONE * 3.2
		holder.rotation.y = PI + float(f[2])
		var p := Set4Pilot.new()
		holder.add_child(p)
		p.build(path)
		p.set_skin(SKINS[i])
		p.set_eyes(Color(0.2, 0.55, 0.9) if i % 2 == 1 else Color(0.75, 0.45, 0.1))
		if heads or i == 1 or i == 4:
			p.set_hair_tint(tint)
		print("PREVIEW ", path.get_file(), " meshes=", p.model.find_children("*", "MeshInstance3D", true, false).size())
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 5.0
	cam.position = Vector3(0, 0.62, 10)
	cam.far = 40.0
	root3.add_child(cam)
	cam.current = true
	if heads:  # (from a little above: the crown and the parting)
		var at := Vector3(0, 3.2, 0)
		var pitch := deg_to_rad(28.0)
		cam.transform = Transform3D(Basis(Vector3.RIGHT, -pitch), at + Vector3(0, sin(pitch), cos(pitch)) * 10.0)


func _process(_dt: float) -> void:
	frames += 1
	if frames == 12:
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
		img.save_png("res://" + out)
		print("saved ", out)
		get_tree().quit()
