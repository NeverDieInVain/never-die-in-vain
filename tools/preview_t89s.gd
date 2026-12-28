extends SceneTree
## A TSF turnaround for comparing with a design sheet (docs/tsf_t89_scratch.md): front, 3/4, side and back,
## orthographic, the whole machine filling each panel, on a plain backdrop.
## Usage (windowed, muted, a few seconds; --quit=999 keeps the window in the background):
##   godot --path . --resolution 1000x1000 -s tools/preview_t89s.gd -- OUT.png [POSE] [PAINT] [STYLE] --quit=999
## POSE:  ref   the design sheet's: legs a little apart, arms hanging out in an A, no rifles (default)
##        game  the game's own standing stance, rifles held (the model posing itself)
## PAINT: grey (the design's light grey, default) or game (the style's stock livery: the Kagerou slate)
## STYLE: a MechModel style (default t89n).

var out := "shots/t89s_turn.png"
var pose := "ref"
var paint := "grey"
var style := "t89n"
var m: MechModel
var cam: Camera3D
var frame := 0
var shots: Array[Image] = []
var _pending := -1
const LAG := 4
## Camera directions (from the machine): front, front 3/4 (its right), side (its right), back.
const DIRS := [Vector3(0, 0, -1), Vector3(0.7, 0, -0.7), Vector3(1, 0, 0), Vector3(0, 0, 1)]


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1 and not a[1].begins_with("--"):
		pose = a[1]
	if a.size() > 2 and not a[2].begins_with("--"):
		paint = a[2]
	if a.size() > 3 and not a[3].begins_with("--"):
		style = a[3]
	var root := Node3D.new()
	get_root().add_child(root)
	var liv := Livery.normalize(Livery.DEFAULT)
	if paint == "grey":
		liv["main"] = "#d4d4d0"
		liv["trim"] = "#56595f"
		liv["accent"] = "#d8a028"
	if pose == "ref":
		liv["rifle"] = "type87"  # (a gun without its own hand: the TSF's open hand shows, the gun hidden)
	if not liv.has("rifle") or String(liv["rifle"]) == "":
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	root.add_child(m)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 200, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 20, 0)
	fill.light_energy = 0.35
	root.add_child(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.19)
	env.environment.ambient_light_color = Color(0.55, 0.56, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 22.0
	root.add_child(cam)
	cam.current = true


## The design sheet's pose on the pivots (the model's own posing stopped).
func _ref_pose() -> void:
	m.process_mode = Node.PROCESS_MODE_DISABLED
	m.hips.rotation = Vector3.ZERO
	m.hips.position = Vector3(0, float(MechT89N.J["hips"].y) if style == "t89n" else m._hip_h - 0.08, 0)  # (t89n: the model's own height, its legs splayed)
	m.torso.rotation = Vector3.ZERO
	m.head.rotation = Vector3.ZERO
	# (t89n: the Meshy model's own A-pose, from its joints (MechT89N.J): thighs 12.5 degrees out and 4.6 back,
	# the knees 2.7 bent and 3.5 in, the upper arms 24.6 out, the forearms 5.5 in and 3 forward.)
	var t89n := style == "t89n"
	var lz := 12.5 if t89n else 9.5
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		m.legs[i].rotation = Vector3(deg_to_rad(-4.6 if t89n else 0.0), 0, side * deg_to_rad(lz))
		m.shins[i].rotation = Vector3(deg_to_rad(-2.7 if t89n else -3.0), 0, -side * deg_to_rad(3.5 if t89n else 0.0))
		m.feet[i].rotation = Vector3(deg_to_rad(7.3 if t89n else 3.0), 0, -side * deg_to_rad(lz - (3.5 if t89n else 0.0)))
		m.arms[i].basis = Basis.from_euler(Vector3(deg_to_rad(0.0 if t89n else 4.0), 0, side * deg_to_rad(24.6 if t89n else 28.0)))
		m.forearms[i].basis = Basis.from_euler(Vector3(deg_to_rad(3.0 if t89n else 8.0), 0, -side * deg_to_rad(5.5 if t89n else 4.0)))
		m.rifles[i].visible = false
	m.sync_style_pose()


func _process(_d: float) -> bool:
	frame += 1
	if frame == 60 and pose == "ref":
		_ref_pose()
	if frame >= 70 and frame % 10 == 0 and _pending < 0 and shots.size() < DIRS.size():
		var d: Vector3 = DIRS[shots.size()]
		cam.look_at_from_position(d * 80.0 + Vector3(0, 9.6, 0), Vector3(0, 9.6, 0))
		_pending = frame + LAG
	elif _pending >= 0 and frame >= _pending:
		var im := get_root().get_texture().get_image()
		print("SHOT %d %dx%d" % [shots.size(), im.get_width(), im.get_height()])
		shots.append(im)
		_pending = -1
	if shots.size() >= DIRS.size():
		var sw := shots[0].get_width()
		var sh := shots[0].get_height()
		var cw := int(sh * 0.7)
		var sheet := Image.create(cw * shots.size(), sh, false, Image.FORMAT_RGBA8)
		for k in shots.size():
			var im := shots[k]
			im.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(im, Rect2i((sw - cw) / 2, 0, cw, sh), Vector2i(k * cw, 0))
		sheet.save_png(out)
		print("SAVED ", out)
		quit()
	return false
