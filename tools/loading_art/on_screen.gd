extends Node
## Every loading picture on the real loading screen (title, tip and bar over it), saved to <dir>/screen_<name>.png, then quit.
##   $G --path . res://tools/loading_art/on_screen.tscn --resolution 1280x720 --audio-driver Dummy -- --loadscreen --gfx=fps:off --out=<dir>

func _ready() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().process_frame  # (the root is still adding this scene)
	LoadingScreen.begin(LoadingScreen.mission_title("hunt_laser_horde"))
	LoadingScreen._cur.set_process(false)  # (or it fades out: no mission is building)
	for i in LoadingScreen.ART.size():
		LoadingScreen._cur._art.texture = load(LoadingScreen.ART[i])
		LoadingScreen._cur._next_tip()
		LoadingScreen._cur._set_progress(0.15 + 0.12 * i, "terrain")
		for f in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("screen_%s.png" % String(LoadingScreen.ART[i]).get_file().get_basename()))
	print("ON SCREEN: %d pictures" % LoadingScreen.ART.size())
	get_tree().quit()
