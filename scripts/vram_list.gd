extends Node
## Tests only (main_debug.gd makes it with --vram-list[=SECONDS], default 60): what sits in video memory. At that time,
## and again every 120 s: the totals, then every picture file in the game that's loaded now, biggest first, at what it
## takes on the graphics card (its format, its mipmaps; RGB8 is kept as RGBA8 there). What's left over the files is
## made at run time (views, atlases, maps) or meshes ("buffers"). Lines VRAMLIST.
## --vram-shot=FILE.png also saves the screen then.

const TOP := 70

var _at := 60.0
var _t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vram-list="):
			_at = maxf(float(a.get_slice("=", 1)), 1.0)


func _process(dt: float) -> void:
	_t += dt
	if _t < _at:
		return
	_at += 120.0
	_list()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vram-shot="):
			get_viewport().get_texture().get_image().save_png(a.substr(12))


func _list() -> void:
	var rows: Array = []
	var sum := 0.0
	var todo: Array[String] = ["res://assets", "res://data"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		for s in DirAccess.get_directories_at(d):
			todo.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			var p := d + "/" + f.trim_suffix(".import")
			if not p.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "svg", "exr", "hdr"] or not f.ends_with(".import"):
				continue
			if not ResourceLoader.has_cached(p):
				continue
			var tx := ResourceLoader.get_cached_ref(p) as Texture2D
			if tx == null:
				continue
			var fmt := tx.get_format() if tx.has_method("get_format") else Image.FORMAT_RGBA8
			var up := Image.FORMAT_RGBA8 if fmt == Image.FORMAT_RGB8 else fmt
			var mb := Image.create_empty(64, 64, false, up).get_data().size() / 4096.0 * tx.get_width() * tx.get_height() * (1.333 if tx.has_mipmaps() else 1.0) / 1048576.0
			sum += mb
			rows.append([mb, p, tx.get_width(), tx.get_height(), fmt])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("VRAMLIST t %.0f: video %.0f MB, textures %.0f, buffers %.0f | %d picture files loaded, %.0f MB of it" % [_t, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, rows.size(), sum])
	for i in mini(TOP, rows.size()):
		print("VRAMLIST %6.1f MB  %dx%d format %d  %s" % [rows[i][0], rows[i][2], rows[i][3], rows[i][4], rows[i][1]])
