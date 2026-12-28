extends Node3D
## Battle damage on a TSF (MechModel.set_damage, shaders/mech.gdshader's `wear`, the heavy-damage
## smoke and sparks): one machine, every part at the same integrity, shot at each level, quarter and
## rear, in a plain grey studio. A last pair: heavy damage with the left arm and right shin gone.
## Windowed (a headless run has no GPU), self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --resolution 900x900 --audio-driver Dummy res://tools/preview_damage.tscn -- <out dir> [livery preset|-] [style]
## Out: <dir>/dmg_<level>_<view>.png (level: the integrity, 100 sound .. 5 nearly gone)

const LEVELS := [1.0, 0.85, 0.65, 0.45, 0.25, 0.08]
const VIEWS := [["quarter", Vector3(-13, 13, -17), Vector3(0, 9, 0)], ["rear", Vector3(9, 12, 17), Vector3(0, 9, 0)], ["close", Vector3(-6, 12, -7), Vector3(0, 10, 0)]]

var out := "."
var m: MechModel
var cam: Camera3D
var frames := 0
var shot := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	if args.size() > 1 and args[1] != "-":
		liv = Livery.preset(args[1])
	var style := args[2] if args.size() > 2 else ""
	var root := self
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	root.add_child(m)
	m.set_unarmed(true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.6, 0.62)
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	cam.current = true


func _process(_d: float) -> void:
	frames += 1
	if frames < 30:
		return
	var n := LEVELS.size() + 1
	var li := shot / VIEWS.size()
	if li >= n:
		get_tree().quit()
		return
	var v: Array = VIEWS[shot % VIEWS.size()]
	var f := (frames - 30) % 8
	if f == 0:
		var lv: float = LEVELS[li] if li < LEVELS.size() else 0.2
		for pn in MechModel.DAMAGE_PARTS:
			m.set_damage(pn, lv)
		m.unit_health = [lv, lv]
		m.broken = 0 if li < LEVELS.size() else (1 << 2) | (1 << 5)  # (last: the left arm and right leg gone)
		cam.look_at_from_position(v[1], v[2])
	if f == 7:
		var tag := ("%03d" % roundi(float(LEVELS[li]) * 100.0)) if li < LEVELS.size() else "lost"
		get_viewport().get_texture().get_image().save_png(out.path_join("dmg_%s_%s.png" % [tag, v[0]]))
		shot += 1
