extends SceneTree
## FSR 2 / TAA turned on, off and on again over a radar already drawn (NDIV-9T: no BETA on the map for the rest of the mission):
## one dot moved at every send, and looked for on the screen where it was just sent. Needs a real renderer, so a window; about 10 s.
## --plot=FILE: another version of radar_plot.gd; --shot: a picture of each step in user://.
##   godot --audio-driver Dummy --position 1900,600 --resolution 320x240 --path . -s tools/radar_motion_test.gd -- --no-mods

class Ears extends Logger:
	var n := 0
	func _log_error(_f: String, _file: String, _line: int, code: String, why: String, _ed: bool, _type: int, _bt: Array[ScriptBacktrace]) -> void:
		if "uniform_set" in code or "uniform_set" in why:
			n += 1

const C := Vector2(160, 120)
var bad := 0
var rp: RefCounted
var vp: SubViewport
var top: SubViewport
var ears := Ears.new()
var turn := 0


func _initialize() -> void:
	OS.add_logger(ears)
	await process_frame
	vp = SubViewport.new()
	vp.size = Vector2i(160, 120)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(Camera3D.new())
	var plot := "res://scripts/radar_plot.gd"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--plot="):  # (another version of it, to compare)
			plot = a.substr(7)
	rp = load(plot).new()
	top = SubViewport.new()  # (the 2D picture on its own: whatever the game's autoloads do to the window)
	top.size = Vector2i(320, 240)
	top.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(top)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = Vector2(320, 240)
	top.add_child(bg)
	var ci := Control.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/radar_mass.gdshader")
	mat.set_shader_parameter("centre", C)
	mat.set_shader_parameter("linear_px", 1.0)
	mat.set_shader_parameter("dot_px", 6.0)
	ci.material = mat
	ci.draw.connect(func(): ci.draw_multimesh(rp.mm_dots, null))  # (recorded once, as the HUD's is)
	top.add_child(ci)
	await look("off")
	for i in 2:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		motion(true)
		await look("FSR 2 on (%d)" % (i + 1))
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		motion(false)
		await look("off again (%d)" % (i + 1))
		vp.use_taa = true
		motion(true)
		await look("TAA on (%d)" % (i + 1))
		vp.use_taa = false
		motion(false)
		await look("off again (%d)" % (i + 1))
	print("RADARMOTION %s: %d bad, %d uniform_set errors" % ["PASS" if bad == 0 and ears.n == 0 else "FAIL", bad, ears.n])
	quit(1 if bad > 0 or ears.n > 0 else 0)


## What main._apply_quality says (nothing in a version from before the fix).
func motion(on: bool) -> void:
	if "motion" in rp:
		rp.get_script().motion = on


## Six sends, a few frames apart: is the dot where the last one put it?
func look(what: String) -> void:
	var e0 := ears.n
	var seen := 0
	for i in 6:
		turn += 1
		var at := Vector2(-120 + 40 * (turn % 7), 60 if turn % 2 == 0 else -60)
		rp._dbuf[8] = at.x
		rp._dbuf[9] = at.y
		rp.dot_n = 1
		if rp.has_method("_send"):
			rp._send()
		else:
			rp.mm_dots.buffer = rp._dbuf
			rp.mm_dots.visible_instance_count = 1
		for f in 4:
			await RenderingServer.frame_post_draw
		var im := top.get_texture().get_image()
		if i == 5 and "--shot" in OS.get_cmdline_user_args():
			im.save_png("user://radar_motion_%d.png" % turn)
		if im.get_pixelv(Vector2i(C + at)).r > 0.5:
			seen += 1
	if seen < 6:
		bad += 1
	print("%s  %-18s dot seen %d of 6, %d errors" % ["PASS" if seen == 6 else "FAIL", what, seen, ears.n - e0])
