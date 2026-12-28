extends SceneTree
## The briefing's VOICE LINK portrait, frame by frame, without a window: drives BriefingScreen's own
## mouth (the scripted flap it uses with no audio device) and its frame choice (_face_tex) for a
## briefer, and writes the chosen frames as a strip (164 px, the panel's size) plus a report.
##   godot --headless --audio-driver Dummy --path . -s tools/briefer_mouth_capture.gd -- <out dir> [portrait id]
## Prints MOUTH CAPTURE <id>: PASS when the talk frame exists, shows only while the line is spoken,
## and the closed frame shows between lines.

var _ran := false


func _process(_dt: float) -> bool:  # (first frame: the autoloads are up by then)
	if not _ran:
		_ran = true
		_run()
	return true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://mouth_capture"
	var pid := args[1] if args.size() > 1 else "hq"
	DirAccess.make_dir_recursive_absolute(out)
	var sortie: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sorties/laserjagd/sortie.json"))
	print("hunt_laser (laserjagd) briefer: ", sortie.get("mission", {}).get("briefer", {}))
	var b: Node = load("res://scripts/briefing.gd").new()
	b._set_briefer({"name": "TEST", "portrait": pid})
	var ok: bool = b._portrait != null and b._portrait_talk != null
	print("portrait %s: base %s talk %s" % [pid, b._portrait != null, b._portrait_talk != null])
	var base := Image.load_from_file("res://assets/portraits/%s.png" % pid)
	var talk := Image.load_from_file("res://assets/portraits/%s_talk.png" % pid) if b._portrait_talk else base
	for im in [base, talk]:
		im.convert(Image.FORMAT_RGBA8)
		im.resize(164, 164, Image.INTERPOLATE_LANCZOS)
	# A 2.4 s line, then 1 s of silence after it (the next step's boot/standing by).
	b._boot = 2.0
	b.dur = 3.4
	var frames := []
	var opened := 0
	var opened_silent := 0
	var n := 102
	for i in n:
		b._clock = i / 30.0
		b.t = i / 30.0
		b._mouth_update(1.0 / 30.0)
		var tex: Texture2D = b._face_tex()
		var open: bool = tex == b._portrait_talk and tex != null
		var speaking: bool = b._speaking()
		opened += int(open)
		opened_silent += int(open and not speaking)
		frames.append([open, speaking, b._mouth])
	ok = ok and opened > 5 and opened < n and opened_silent == 0 and not frames[n - 1][0]
	# The strip: every 3rd frame, a green bar under the frames while the line is spoken.
	var cols := 17
	var shown := []
	for i in range(0, n, 3):
		shown.append(i)
	var rows := ceili(shown.size() / float(cols))
	var strip := Image.create(cols * 168, rows * 180, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.02, 0.03, 0.05))
	for k in shown.size():
		var f: Array = frames[shown[k]]
		var at := Vector2i((k % cols) * 168 + 2, (k / cols) * 180 + 2)
		strip.blit_rect(talk if f[0] else base, Rect2i(0, 0, 164, 164), at)
		strip.fill_rect(Rect2i(at.x, at.y + 166, 164, 8), Color(0.45, 1.0, 0.6) if f[1] else Color(0.2, 0.25, 0.3))
	strip.save_png(out.path_join("%s_flap_strip.png" % pid))
	# The two frames big, side by side (the mouth area, 3x).
	var pair := Image.create(2 * 300, 240, false, Image.FORMAT_RGBA8)
	for j in 2:
		var src: Image = (talk if j == 1 else base).duplicate()
		var c := src.get_region(Rect2i(40, 56, 100, 80))
		c.resize(300, 240, Image.INTERPOLATE_NEAREST)
		pair.blit_rect(c, Rect2i(0, 0, 300, 240), Vector2i(j * 300, 0))
	pair.save_png(out.path_join("%s_closed_vs_open.png" % pid))
	print("frames %d: open %d (while silent %d), last frame %s" % [n, opened, opened_silent, "open" if frames[n - 1][0] else "closed"])
	print("MOUTH CAPTURE %s: %s" % [pid, "PASS" if ok else "FAIL"])
	b.free()
	quit()
