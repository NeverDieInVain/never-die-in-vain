extends Node3D
## The set 4 eye colours side by side (2026-11-02, the Developer: "now try the eye tone selection"): the creator's
## EYE_COLOURS on each body's face, close up, idling; a shot into the path given (-- <png>), then quits.

const BODIES := ["res://assets/pilots/set4/master_bob.glb", "res://assets/pilots/set4/hs_ponytail.glb",
	"res://assets/pilots/set4/fu_pixie.glb", "res://assets/pilots/set4/m_messy.glb",
	"res://assets/pilots/set4/mhs_crewcut.glb", "res://assets/pilots/set4/mu_sidepart.glb"]
const EYES := ["#3a2a1a", "#2c6ac0", "#3a9a5a", "#c0392b", "#e0a020", "#8a4ac0", "#808890"]


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 15, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.75
	add_child(cam)
	var gap := 0.5
	var row := 1.0
	var mid := Vector3((EYES.size() - 1) * gap * 0.5, 1.25 - (BODIES.size() - 1) * row * 0.5 * 0.0, 0)
	for b in BODIES.size():
		for e in EYES.size():
			var h := Node3D.new()
			h.position = Vector3(e * gap, -b * 0.42, b * 0.6)  # (each row lower and in front: its heads over the row behind's bodies)
			h.scale = Vector3.ONE * Set4Pilot.LOBBY_SCALE
			h.rotation.y = PI
			add_child(h)
			var s := Set4Pilot.new()
			h.add_child(s)
			s.build(BODIES[b])
			s.set_eyes(Color.html(EYES[e]))
			if e == 0:
				print("EYE ", BODIES[b].get_file(), " mask ", s._iris_mask(), " mats ", s._skin_mats().size())
	cam.look_at_from_position(Vector3(mid.x, 0.0, 10.0), Vector3(mid.x, 0.0, 0.0))
	cam.position.y = 0.2
	var args := OS.get_cmdline_user_args()
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()
