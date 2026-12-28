extends SceneTree
## AI machines' markings (Livery.AI_MARKINGS, the Developer 2026-11-11): the player's machine (its own livery, accent armour) beside the
## wing's AI machines (Livery.ai, as main.livery_for / Wingman build them: Livery.as_ai), an other flight's (an empty livery marked AI,
## as other_wing / relief / the escorts pass theirs) and a Kagerou AI, all through MechModel as in a mission. Front and back shots.
## Usage (windowed): godot --path . --resolution 2400x900 -s tools/preview_ai_markings.gd -- <out prefix> [style]

var f := 0
var out := "shots/ai_markings"
var style := "f4"
var mechs: Array = []
var cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		style = a[1]


func _build() -> void:
	var LV = load("res://scripts/livery.gd")
	var MM = load("res://scripts/mech_model.gd")
	var r := Node3D.new()
	root.add_child(r)
	# [label, livery, number, style, main colour (an empty livery's), x]
	var player: Dictionary = LV.normalize(LV.DEFAULT)
	var rows := [[player, 4, style], [LV.ai(1), 1, style], [LV.ai(2), 2, style], [LV.ai(3), 3, style],
		[LV.as_ai({}), 22, style], [LV.ai(2), 2, "k89"]]
	for i in rows.size():
		var row: Array = rows[i]
		var m = MM.new(Color(0.62, 0.66, 0.74), Color(0.17, 0.2, 0.28), false, row[0], row[1], row[2])
		m.position = Vector3((i - (rows.size() - 1) * 0.5) * 13.0, 0, 0)
		m.rotation.y = PI
		r.add_child(m)
		mechs.append(m)
		print("AIMARK %d %s number %d: decals %s accent_trim %s ai %s" % [i, row[2], row[1], m.livery["decals"], m.livery.get("accent_trim"), m.livery.get("ai", false)])
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 300)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	g.material_override = gm
	r.add_child(g)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	r.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	r.add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 30.0
	r.add_child(cam)
	cam.look_at_from_position(Vector3(0, 12, 60), Vector3(0, 10, 0))
	cam.current = true


func _process(_d: float) -> bool:
	f += 1
	if f == 3:
		_build()
	elif f == 12:
		root.get_texture().get_image().save_png(out + "_front.png")
		for m in mechs:
			m.rotation.y = 0.0
	elif f == 20:
		root.get_texture().get_image().save_png(out + "_back.png")
		quit()
	return false
