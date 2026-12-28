extends SceneTree
## Renders a rifle type held by a TSF, for picking a design (docs/art/rifle_designs.png).
## Usage: godot --path . --resolution 1280x800 -s tools/preview_rifle_designs.gd -- OUT_DIR TYPE
## Saves OUT_DIR/TYPE_<view>.png for the views: q (3/4 front-right), side (right side, on the
## right gun), hand (close on the right hand round the grip, outer side), lhand (the left hand,
## its outer side: the mirrored port), pair (both guns from ahead and above), bare (the
## first-person build alone, right side, orthographic), reload (both arms down at the hip racks,
## held just before the empty magazine drops), and the hold checks: grip (close on the right hand
## from below and ahead), up / down (aiming 30 deg up / 40 deg down, from the side), noe (the NOE
## glide, rifles across the chest), magout (at the racks, a baked-hand gun's magazine out).
## Prints triangle counts.

var out_dir := "shots/rifles"
var type := "type21"
var frames := 0
var shot := 0
var m: MechModel
var cam: Camera3D
var bare: Node3D
var sun: DirectionalLight3D
const VIEWS := ["q", "side", "hand", "lhand", "pair", "bare", "reload", "grip", "up", "down", "noe", "magout"]
const SETTLE := 40  # frames per view (the aim springs settle)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		type = WeaponMeshes.parse_type(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var root := Node3D.new()
	get_root().add_child(root)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 140, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = type
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4)
	root.add_child(m)
	bare = Node3D.new()
	bare.position = Vector3(200, 0, 0)
	root.add_child(bare)
	var mi := MeshInstance3D.new()
	WeaponMeshes.dress(mi, type, true)
	mi.basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))  # right side to the camera, muzzle right
	bare.add_child(mi)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	print("RIFLE %s tris: light %d, detail %d, hand %d boxes (%d tris)" % [type, WeaponMeshes.tris(type, false),
		WeaponMeshes.tris(type, true), WeaponMeshes.hand_boxes(type).size(), WeaponMeshes.hand_boxes(type).size() * 12])


func _place(view: String) -> void:
	m.aim = Vector2.ZERO
	m.stance = 0.0
	m.arms_up = 1.0 if view in ["up", "down"] else 0.0
	m._arms_k = m.arms_up
	if view == "up":
		m.aim = Vector2(deg_to_rad(30.0), 0.0)
	elif view == "down":
		m.aim = Vector2(deg_to_rad(-40.0), 0.0)
	elif view == "noe":
		m.stance = 1.0
	for i in 2:
		m._show_mag(i, view != "magout")
	var r: Vector3 = m.rifles[1].global_position
	var l: Vector3 = m.rifles[0].global_position
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40.0
	match view:
		"q":
			cam.look_at_from_position(Vector3(15, 16, -21), Vector3(1.0, 10.2, -3.0))
		"side":
			cam.look_at_from_position(r + Vector3(17, 1.0, -2.0), r + Vector3(0, 0.6, -1.8))
		"hand":
			cam.fov = 45.0
			cam.look_at_from_position(r + Vector3(4.6, -0.5, -1.3), r + Vector3(0, 0.2, -0.6))
		"lhand":
			cam.fov = 45.0
			cam.look_at_from_position(l + Vector3(-4.6, -0.5, -1.3), l + Vector3(0, 0.2, -0.6))
		"pair":
			cam.look_at_from_position(Vector3(0, 18.5, -24), Vector3(0, 10.0, -3))
		"bare":
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 11.0
			cam.look_at_from_position(bare.position + Vector3(1.7, 0.9, 30), bare.position + Vector3(1.7, 0.9, 0))
		"reload", "magout":
			cam.fov = 50.0
			cam.look_at_from_position(Vector3(12, 9.5, -10), Vector3(2.8, 9.6, -0.8))
		"grip":
			cam.fov = 40.0
			cam.look_at_from_position(r + Vector3(3.4, -2.2, -3.4), r + Vector3(0, 0.3, -0.9))
		"up", "down":
			cam.look_at_from_position(Vector3(24, 10.5, -4.0), Vector3(1.5, 10.5, -4.0))
		"noe":
			cam.look_at_from_position(Vector3(17, 14, -20), Vector3(0, 7.0, -2.0))


func _process(_d: float) -> bool:
	frames += 1
	if shot > 0 and VIEWS[shot - 1] in ["reload", "magout"]:
		m._reload = PackedFloat32Array([0.2, 0.2])  # hold the arms at the racks (before the drop)
	if frames < 10:
		return false
	if (frames - 10) % SETTLE == 0:
		if shot > 0:
			get_root().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, type, VIEWS[shot - 1]])
		if shot >= VIEWS.size():
			for i in 2:  # how close each reloading magazine comes to the front of its hip rack
				var mag: Vector3 = m.rifles[i].global_transform * m._rifle_mag[i]
				var rack: Vector3 = (m._rack[i][0] as Node3D).global_position
				print("RELOAD %s arm %d: magazine %s, rack front %s, gap %.2f m" % [type, i, mag, rack, mag.distance_to(rack)])
			quit()
			return false
		_place(VIEWS[shot])
		shot += 1
	return false
