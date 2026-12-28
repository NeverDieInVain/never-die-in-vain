extends SceneTree
## CHANGE PICTURE in the chat (scripts/portrait_swap.gd), on a test folder:
##   Godot --headless --path . -s tools/portrait_swap_test.gd -- swap
##   ... without --headless and with "-- swap shot=<dir>": a picture of the chat before, with one, and after ORIGINAL
var bad := 0


func _initialize():
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	bad += 0 if good else 1
	print("PORTRAIT SWAP %s: %s" % ["ok" if good else "FAIL", what])


func _shot(dir: String, nm: String) -> void:
	if dir == "":
		return
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _run():
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shot="):
			dir = a.get_slice("=", 1)
	var pilots = root.get_node("Pilots")
	pilots._testing = true
	pilots.me = {"id": "swaptest", "callsign": "KESTREL", "look": {}}
	var ps = load("res://scripts/portrait_swap.gd")
	var cp = load("res://scripts/custom_pilots.gd")
	var pp = load("res://scripts/pilot_portrait.gd")
	var pic := Image.create(900, 1400, false, Image.FORMAT_RGBA8)  # a tall picture: a teal card, an orange disc for a face
	pic.fill(Color("#1f6f78"))
	for y in range(140, 760):
		for x in range(140, 760):
			if Vector2(x - 450, y - 450).length() < 300.0:
				pic.set_pixel(x, y, Color("#ffb060"))
	var tmp := OS.get_cache_dir().path_join("portrait_swap_test_%d.png" % OS.get_process_id())
	pic.save_png(tmp)
	var junk := tmp.get_basename() + "_junk.png"
	var jf := FileAccess.open(junk, FileAccess.WRITE)
	jf.store_string("this is not a picture at all")
	jf.close()
	var gen := {"id": "g99-1", "look": {"body": "female", "who": "g99-1"}}
	for who in [["kurenai", "kurenai"], ["kagari", "01"], ["gen:g99-1", "gen_g99-1"]]:
		var cc = load("res://scripts/char_chat.gd").new()
		root.add_child(cc)
		cc.open(who[0], "[happy] Good to see you back in one piece.", {"where": "the hangar"})
		var key: String = cc._swap_key()
		_ok(key == who[1], "%s's key is %s" % [who[0], key])
		_ok(ps.folder != "user://portrait_swaps", "test folder, not the player's: %s" % ps.folder)
		var before: Texture2D = cc._bust.texture
		_ok(not cc._swap_back.visible, "%s: no ORIGINAL before a swap" % who[0])
		await _shot(dir, "%s_1_before" % key)
		cc._pictured(junk)
		_ok(cc._bust.texture == before and cc._status.text.begins_with("Couldn't use it"), "%s: a broken file is refused: %s" % [who[0], cc._status.text])
		cc._pictured(tmp)
		await process_frame
		var now: Texture2D = cc._bust.texture
		_ok(now != before and now == ps.face(key) and cc._swap_back.visible, "%s: the chat shows the picture, ORIGINAL is there" % who[0])
		# (headless keeps no texture data to read back: the saved copy is looked at instead)
		var blind := DisplayServer.get_name() == "headless"
		var im: Image = Image.load_from_file(ps._file(key)) if blind else now.get_image()
		var c: Color = im.get_pixel(im.get_width() / 2, im.get_width() / 2)
		_ok(absf(c.r - 1.0) + absf(c.g - 0.69) + absf(c.b - 0.376) < 0.05, "%s: the picture's own pixels, %s (%s)" % [who[0], "in the saved copy" if blind else "on the texture", c.to_html()])
		await _shot(dir, "%s_2_swapped" % key)
		ps._listed = false  # (as after a restart: read off the disk)
		ps._have.clear()
		ps._faces.clear()
		_ok(ps.face(key) != null, "%s: still there after a restart" % who[0])
		if who[0] == "kagari":
			_ok(cp.face("zero:kagari") == ps.face(key) and pp.face({"zero": "kagari"}) == ps.face(key), "kagari: the base and the debrief show it")
			_ok(cp.face("zero:hayabusa") == null, "hayabusa is untouched")
		if String(who[0]).begins_with("gen:"):
			_ok(pp.texture(gen["look"]) == ps.face(key), "roster pilot: every face from their look shows it")
			_ok(pp.texture({"body": "female", "who": "me:someone"}) != ps.face(key), "a player's own pilot is untouched")
		cc._pictured(tmp)
		var back: Button = cc._swap_back
		back.pressed.emit()
		_ok(ps.face(key) == null and cc._bust.texture == (before if who[0] != "gen:g99-1" else cc._npc_tex) and not back.visible, "%s: ORIGINAL puts their own back" % who[0])
		await _shot(dir, "%s_3_original" % key)
		cc.queue_free()
		await process_frame
	DirAccess.remove_absolute(tmp)
	DirAccess.remove_absolute(junk)
	print("PORTRAIT SWAP TEST: %s" % ("PASS" if bad == 0 else "FAIL %d" % bad))
	quit(0 if bad == 0 else 1)
