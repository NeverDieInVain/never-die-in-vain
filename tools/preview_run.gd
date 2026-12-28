extends SceneTree
## THE RUN CYCLE, SIDE ON (the Developer 2026-11-02: "the male run is too mincing ... they need a manlier run"): six
## refined chibis on the rig (ChibiRig) running in place, each at the next sixth of the cycle, side on, then a second
## row three-quarter on. Saves a PNG and quits.
## Usage: godot --path . --resolution 1800x700 -s tools/preview_run.gd -- <out.png> [--female] [--clip=<name>]
##   --clip=: the rig plays this clip instead of the state's (e.g. "Jog_Fwd", "Sprint"); default the run the body gets

const N := 6
const GAP := 0.55
var out := "shots/run_cycle.png"
var frames := 0
var figs: Array[Chibi] = []
var clip := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var lk := {"refined": true, "body": "female", "hair_style": 1, "hair": "#644034", "skin": 1, "eyes": "#2a5fd0",
		"suit": "#c8322e", "anim_rig": true}
	lk.merge(Chibi.REFINED_CASUAL, true)
	if not "--female" in args:
		lk["body"] = "male"
		lk["hair_style"] = 0
	for a in args:
		if a.begins_with("--clip="):
			clip = a.substr(7)
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#5a5e66")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.42
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.6
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root3.add_child(sun)
	for row in 2:
		for i in N:
			var c := Chibi.new()
			c.setup(lk.duplicate())
			c.move = 1.0
			c.position = Vector3((i - (N - 1) * 0.5) * GAP, 1.25 - row * 1.25, 0)
			c.rotation.y = PI + (PI * 0.5 if row == 0 else PI * 0.25)  # (side on; then three-quarter)
			root3.add_child(c)
			figs.append(c)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.75
	cam.position = Vector3(0, 1.2, 4.0)
	root3.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3 and clip != "":
		for c in figs:
			c._rig.play_clip(clip)
	if frames == 40:  # (the crossfade from the idle long done) each to its phase of the cycle
		for k in figs.size():
			var ap := (figs[k]._rig as ChibiRig).ap
			var ln := ap.current_animation_length
			ap.seek(fmod(float(k % N) / N * ln, ln), true)
		print("clip ", figs[0]._rig.ap.current_animation, " ", figs[0]._rig.ap.current_animation_length, " s")
	if frames == 41:
		for c in figs:
			(c._rig as ChibiRig).ap.speed_scale = 0.0  # (held: the next frames pose every figure at its phase)
	if frames == 44:
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
