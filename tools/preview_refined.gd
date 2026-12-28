extends SceneTree
## THE REFINED CHIBI'S TURNAROUND (the Developer 2026-10-29: "do screenshots in a preview window rather than in game, the
## top down perspective makes it harder to see"): one look front / side / back on a plain grey backdrop, a level
## orthographic camera at her chest, the lobby's sun + ambient. Saves a PNG and quits.
## Usage: godot --path . --resolution 1500x900 -s tools/preview_refined.gd -- <out.png> [base|casual|hardsuit] [--skin=N] [--hair=N] [--size=M --y=M]
##   [--as=kurenai|tachibana] (the named cast's own looks, as the iso base dresses them)
##   [--muscle=F] (the men's build, to compare)
##   [--tpose] (the Developer 2026-11-01: the body only, in a T-pose: the head sprite hidden, the animation stopped)

const LOOK := {"refined": true, "body": "female", "hair_style": 1, "hair": "#644034", "skin": 1, "eyes": "#2a5fd0",
	"suit": "#c8322e"}
## --as=: the named cast as the iso base dresses them (ChibiLobby.kurenai_look, NAMED_LOOKS), copied:
## those scripts need the game's autoloads, which a -s script doesn't have
const AS := {
	"kurenai": {"refined": true, "body": "female", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0",
		"suit": "#8a4bd0", "age": "veteran", "head_gpt": "c48", "gpt_hair": "kurenai", "hardsuit": true},
	"tachibana": {"refined": true, "body": "female", "hair_style": 1, "hair": "#3a271e", "skin": 0, "eyes": "#c08a2a",
		"suit": "#b8cc30", "age": "veteran", "head_gpt": "c48", "gpt_hair": "tachibana", "hardsuit": true},
}
const GAP := 0.62  # m between the three figures
var out := "shots/refined_turnaround.png"
var frames := 0
var first: Chibi
var figs: Array[Chibi] = []
var tpose := false


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	tpose = "--tpose" in args
	var lk := LOOK.duplicate()
	lk.merge(Chibi.REFINED_BASE if "base" in args else Chibi.REFINED_CASUAL if "casual" in args else Chibi.REFINED_HARDSUIT, true)
	for a in args:
		if a.begins_with("--skin="):
			lk["skin"] = int(a.substr(7))
		elif a.begins_with("--hair="):
			lk["hair_style"] = int(a.substr(7))
		elif a == "--male":  # (the men's body: refined sets the male head + muscle in setup)
			lk["body"] = "male"
			lk["hair_style"] = 0
		elif a.begins_with("--as="):
			lk = AS[a.substr(5)].duplicate()
			if lk.get("hardsuit", false):
				lk.merge(Chibi.REFINED_HARDSUIT, true)
	for a in args:
		if a.begins_with("--gpt-hair="):  # (after --as=: another c48 row on the same look, to compare)
			lk["gpt_hair"] = a.substr(11)
		elif a.begins_with("--muscle="):  # (the men's build, to compare: REFINED_PILOT_M's "muscle")
			lk["muscle"] = float(a.substr(9))
		elif a == "--mature":  # (the creator's MODEL: Mature, the PixelLab head, the Developer 2026-11-02)
			lk["mature"] = true
		elif a.begins_with("--head-gpt="):  # (a head atlas by name, with --gpt-hair=: e.g. aw + bald, the bare head)
			lk["head_gpt"] = a.substr(11)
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
	for i in 3:
		var c := Chibi.new()
		c.setup(lk.duplicate())
		if first == null:
			first = c
		figs.append(c)
		c.position = Vector3((i - 1) * (1.0 if tpose else GAP), 0, 0)  # (T-posed arms need the room)
		c.rotation.y = PI + [0.0, PI * 0.5, PI][i]  # (the chibi's front is -Z: PI faces the camera)
		root3.add_child(c)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.5 if tpose else 1.22
	cam.position = Vector3(0, 0.6, 3.0)
	for a in args:  # --size=<m> --y=<m>: frame closer (the camera's height in view, its centre's height)
		if a.begins_with("--size="):
			cam.size = float(a.substr(7))
		elif a.begins_with("--y="):
			cam.position.y = float(a.substr(4))
		elif a.begins_with("--x="):  # (-0.62 the front view, 0 the side, 0.62 the back)
			cam.position.x = float(a.substr(4))
	root3.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 5 and tpose:
		for c in figs:
			c.set_process(false)  # (the idle animation stopped: the pose holds)
			for n in [c.body, c.hips, c.torso, c.head, c.thigh_l, c.thigh_r, c.knee_l, c.knee_r, c.elbow_l, c.elbow_r]:
				n.rotation = Vector3.ZERO
			c.body.position.y = 0.0
			c.arm_l.rotation = Vector3(0, 0, -PI * 0.5)
			c.arm_r.rotation = Vector3(0, 0, PI * 0.5)
			for ph in [c._ph_front, c._ph_back]:
				if ph:
					ph.visible = false
	if frames == 30:
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out, "  (", first.tri_count, " body tris)")
		return true
	return false
