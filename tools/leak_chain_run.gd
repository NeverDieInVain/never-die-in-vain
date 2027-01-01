extends Node
## tools/leak_chain.gd's worker: under the root, so it outlives the scene changes.

var steps: PackedStringArray = []
var hold := 40.0
var _was := {}
var _names := {}  # script path -> its static vars' names


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var re := RegEx.create_from_string("(?m)^static var ([A-Za-z_0-9]+)(?!: Signal)\\b")
	var todo: Array[String] = ["res://scripts"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		for s in DirAccess.get_directories_at(d):
			todo.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var n := re.search_all(FileAccess.get_file_as_string(d + "/" + f)).map(func(m): return m.get_string(1))
				if not n.is_empty():
					_names[d + "/" + f] = n
	_run()


func _run() -> void:
	var i := 0
	for st in steps:  # (<mission>[:<its own hold, s>])
		i += 1
		var s := st.get_slice(":", 0)
		var hold := float(st.get_slice(":", 1)) if ":" in st else self.hold
		get_tree().paused = false
		var home_t := Time.get_ticks_msec()
		if s == "menu" or s == "base":  # ("menu" needs --tsfb-stay too: on a command line with words in it the menu flies a mission)
			get_tree().change_scene_to_file("res://menu.tscn" if s == "menu" else load("res://scripts/lobby_layout.gd").scene())
			for k in 3:
				await get_tree().process_frame
			print("LEAK home: %d %s up in %d ms" % [i, s, Time.get_ticks_msec() - home_t])
			await get_tree().create_timer(minf(hold, 12.0)).timeout
		else:
			Game.set("mission_id", s)
			var ls = load("res://scripts/loading_screen.gd")
			ls.go(get_tree(), "res://main.tscn", s)
			var t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 200000:
				await get_tree().process_frame
				var cs := get_tree().current_scene
				if cs != null and cs.scene_file_path.ends_with("main.tscn") and float(cs.get("mission_t") if cs.get("mission_t") != null else 0.0) >= hold:
					break
		if (s == "base" or s == "menu") and i > 1:
			_drop()
			await get_tree().create_timer(3.0).timeout
		var at := get_tree().current_scene
		_note("%d %s [%s]" % [i, s, at.scene_file_path.get_file() if at != null else "none"], s == "menu" or s == "base")
	get_tree().quit()


## --drop=<script>.<static var>,...: those caches emptied at each stop at the base (to see what letting go of them gives back).
func _drop() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drop="):
			for e in a.substr(7).split(","):
				var v = load("res://scripts/%s.gd" % e.get_slice(".", 0)).get(e.get_slice(".", 1))
				if v is Dictionary or v is Array:
					v.clear()
				else:
					print("LEAK can't drop ", e)


func _note(tag: String, statics: bool) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):  # (--shots=DIR: the screen at each stop)
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [a.substr(8), tag.replace(" ", "_").get_slice("_[", 0)])
	var rd := RenderingServer.get_rendering_device()
	var out := []  # (what Windows says this program has on the card: what a player's overlay counts)
	OS.execute("powershell", ["-NoProfile", "-Command", "((Get-Counter '\\GPU Process Memory(pid_%d_*)\\Dedicated Usage').CounterSamples | Measure-Object CookedValue -Sum).Sum / 1MB" % OS.get_process_id()], out)
	print("LEAKWIN %s | Windows counts %s MB" % [tag, str(out[0]).strip_edges().get_slice(".", 0) if not out.is_empty() else "?"])
	print("LEAK %s | video %.0f tex %.0f buf %.0f | driver %.0f | static mem %.0f | objects %d resources %d nodes %d orphans %d" % [tag,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		(rd.get_driver_total_memory() / 1048576.0) if rd != null and rd.has_method("get_driver_total_memory") else -1.0,
		OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	if not statics:
		return
	var now := {}
	var rows: Array = []
	for p in _names:
		if not ResourceLoader.has_cached(p):
			continue
		var sc = load(p)
		for n in _names[p]:
			var seen := {}
			var mb := _size(sc.get(n), seen, 0) / 1048576.0
			if mb > 0.5:
				var k := "%s.%s" % [String(p).get_file(), n]
				now[k] = mb
				rows.append([mb, k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 40):
		print("LEAKVAR %s | %8.1f MB (%+.1f) %s" % [tag, r[0], r[0] - float(_was.get(r[1], 0.0)), r[1]])
	_was = now


## What v holds on the graphics card, roughly: pictures and meshes, in it or under it.
func _size(v, seen: Dictionary, deep: int) -> float:
	if deep > 7 or v == null:
		return 0.0
	var b := 0.0
	if v is Dictionary:
		for k in v:
			b += _size(k, seen, deep + 1) + _size(v[k], seen, deep + 1)
		return b
	if v is Array:
		for e in v:
			b += _size(e, seen, deep + 1)
		return b
	if not v is Object or not is_instance_valid(v) or seen.has(v.get_instance_id()):
		return 0.0
	seen[v.get_instance_id()] = true
	if v is Image:
		return (v as Image).get_data_size()  # (this one's in system memory)
	if v is Texture2D:
		var t := v as Texture2D
		return t.get_width() * t.get_height() * 4.0 * (1.333 if t.has_method("has_mipmaps") and t.has_mipmaps() else 1.0)
	if v is ArrayMesh:
		for s in (v as ArrayMesh).get_surface_count():
			b += (v as ArrayMesh).surface_get_array_len(s) * 32.0 + (v as ArrayMesh).surface_get_array_index_len(s) * 4.0
			b += _size((v as ArrayMesh).surface_get_material(s), seen, deep + 1)
		return b
	if v is MultiMesh:
		return (v as MultiMesh).instance_count * 80.0 + _size((v as MultiMesh).mesh, seen, deep + 1)
	if v is ShaderMaterial and v.shader != null:
		for u in v.shader.get_shader_uniform_list():
			b += _size(v.get_shader_parameter(u["name"]), seen, deep + 1)
		return b
	if v is BaseMaterial3D:
		for i in BaseMaterial3D.TEXTURE_MAX:
			b += _size(v.get_texture(i), seen, deep + 1)
		return b
	if v is Node:
		for c in v.get_children(true):
			b += _size(c, seen, deep + 1)
		if v is MeshInstance3D:
			b += _size(v.mesh, seen, deep + 1)
		elif v is MultiMeshInstance3D:
			b += _size(v.multimesh, seen, deep + 1)
	return b
