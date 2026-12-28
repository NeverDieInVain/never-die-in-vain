extends Node3D
## The set 4 skin tones side by side (2026-11-02, the Developer: "do 4 sample skin tones ... showcase them"): the
## four Chibi.SKIN_TONES on a woman and a man, idling; a shot into the path given (-- <png>), then quits.

const ROWS := [["res://assets/pilots/set4/master_bob.glb", "res://assets/pilots/set4/hs_ponytail.glb"],
	["res://assets/pilots/set4/m_messy.glb", "res://assets/pilots/set4/mu_sidepart.glb"]]


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.1
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.4
	add_child(cam)
	cam.look_at_from_position(Vector3(2.25, 0.8, -1.6) + Vector3(0, sin(deg_to_rad(35.0)), cos(deg_to_rad(35.0))) * 10.0, Vector3(2.25, 0.8, -1.6))
	cam.current = true
	var n := 0
	for r in ROWS.size():
		for p in ROWS[r]:
			for t in Chibi.SKIN_TONES.size():
				var h := Node3D.new()
				h.position = Vector3(t * 0.62 + (n % 2) * 2.6, 0, -r * 3.2)
				h.scale = Vector3.ONE * Set4Pilot.LOBBY_SCALE
				h.rotation.y = PI  # (the Chibi's front, -Z, to the camera)
				add_child(h)
				var s := Set4Pilot.new()
				h.add_child(s)
				s.build(p)
				s.set_skin(Chibi.SKIN_TONES[t])
			n += 1
	var args := OS.get_cmdline_user_args()
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()
