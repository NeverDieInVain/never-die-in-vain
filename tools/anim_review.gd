extends SceneTree
## THE ANIMATION REVIEW SHEET (the Developer 2026-10-30: "port them over category at a time then show me a gif containing
## the animations for me to quickly review"): the refined chibi in her casual, on the Quaternius rig (ChibiRig), once per
## clip in a grid, each looping its clip, its name under it; a 3/4 front view, a level orthographic camera. Saves the
## frames as PNGs (tools/anim_review_gif.py makes the GIF).
## Usage: godot --path . --fixed-fps 60 --resolution WxH -s tools/anim_review.gd -- <out_dir> <clip,clip,...> [--cols=5] [--secs=4]
##   (UAL2 clips as "ual2/<name>"; a Sitting_* clip gets a stool under her; "<clip>+cig" / "+cigar" smokes over it)

const COL_W := 0.62  # m between figures
const ROW_H := 1.32
const STEP := 4      # every 4th frame at 60 fps: 15 fps
var out_dir := "shots/anim_review"
var clips: Array = []
var cols := 5
var secs := 4.0
var yaws: Array = []  # --yaws=0,90,180: each figure's own turn from the 3/4 view (deg), e.g. a turnaround of one clip
var frames := 0
var saved := 0
var chibis: Array = []
const WARM := 20


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	clips = Array(args[1].split(","))
	for a in args:
		if a.begins_with("--cols="):
			cols = int(a.substr(7))
		elif a.begins_with("--secs="):
			secs = float(a.substr(7))
		elif a.begins_with("--yaws="):
			yaws = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out_dir)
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
	var rows := ceili(clips.size() / float(cols))
	var lk := {"refined": true, "body": "female", "hair_style": 1, "hair": "#644034", "skin": 1, "eyes": "#2a5fd0",
		"suit": "#c8322e", "anim_rig": true}
	lk.merge(Chibi.REFINED_CASUAL, true)
	for i in clips.size():
		var cx := (i % cols - (cols - 1) * 0.5) * COL_W
		var cy := ((rows - 1) * 0.5 - i / cols) * ROW_H
		var c := Chibi.new()
		c.setup(lk.duplicate())
		root3.add_child(c)
		c.position = Vector3(cx, cy, 0)
		c.rotation.y = PI - 0.5  # (3/4 front: PI faces the camera)
		if i < yaws.size():
			c.rotation.y = PI - deg_to_rad(float(yaws[i]))
		var n: String = clips[i]
		if n.begins_with("ual2/Sitting") or n.begins_with("Sitting"):
			var stool := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.3, 1.0, 0.24)
			stool.mesh = bm
			stool.set_meta("seat", true)
			c.add_child(stool)
		var lb := Label3D.new()
		lb.text = n.trim_prefix("ual2/").replace("+", " + ")
		lb.font_size = 30
		lb.pixel_size = 0.0016
		lb.outline_size = 8
		lb.position = Vector3(cx, cy - 0.07, 0.3)
		root3.add_child(lb)
		chibis.append(c)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = rows * ROW_H
	cam.position = Vector3(0, 0.55, 4.0)
	root3.add_child(cam)
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 2:  # (the rigs are made in the chibis' setup: start every clip together)
		for i in chibis.size():
			var c: Chibi = chibis[i]
			var parts := String(clips[i]).split("+")  # ("Idle+cig": the clip, smoking a cigarette over it)
			c._rig.play_clip(parts[0])
			c._rig.ap.play(parts[0], 0.0)
			if parts.size() > 1:
				c._rig.set_smoke(parts[1])
				c._rig.smoke._t = 0.0  # (all in step: the drag at ~4 s, frames ~55-70)
			c._rig.ap.speed_scale = 1.0
	if frames == WARM:  # (the stools' tops where Sitting_Idle's underside comes, its feet on the floor)
		var h := 0.19
		for i in chibis.size():
			if String(clips[i]).split("+")[0].ends_with("Sitting_Idle"):
				h = (chibis[i] as Chibi).hips.position.y - Chibi.SEAT_UNDER
		for c: Chibi in chibis:
			for s in c.get_children():
				if s.has_meta("seat"):
					(s.mesh as BoxMesh).size.y = h
					s.position = Vector3(0, h * 0.5, 0.06)
	if frames > WARM and (frames - WARM) % STEP == 0:
		root.get_viewport().get_texture().get_image().save_png("%s/f%03d.png" % [out_dir, saved])
		saved += 1
		if saved >= int(secs * 60.0 / STEP):
			print("saved ", saved, " frames to ", out_dir)
			return true
	return false
