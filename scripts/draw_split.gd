extends Node
## Tests: --draw-split=S: S seconds into the mission the game is frozen and each part of the scene is hidden in turn; the triangles, the
## draw calls and the graphics card's time it took with it are printed ("DRAW SPLIT ..."): who costs what to draw, whatever else the PC
## is doing. Needs a window (headless draws nothing). A part over SHARE of the whole is split into its own children; one with very many
## children by their kind (_kind). Ends the run.
## THE TRIANGLES leave out nearly all of the BETA: Godot counts a MultiMesh drawn at a level of detail as ONE of its instances
## (2027-01-01). THE GPU TIME is good to ~0.1 ms (_ab).

const SHARE := 0.05
const SETTLE := 4  # frames drawn before a count is read (the counts are the last frame's)
const FRAMES := 8  # frames the GPU time is taken over
const TURNS := 15
const DEPTH := 6
const MANY := 60  # children: past it, by kind
var at := 20.0
var _t := 0.0
var _all := Vector2.ZERO  # triangles, draws
var _views: Array[RID] = []


func _process(dt: float) -> void:
	_t += dt
	if _t < at:
		return
	set_process(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--draw-look="):  # (=x,y,z,tx,ty,tz,file: a picture from there, heights over the ground, and nothing else)
			await _look(a.substr(12).split(","))
			get_tree().quit()
			return
	_views.append(get_tree().root.get_viewport_rid())
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		_views.append((v as SubViewport).get_viewport_rid())
	for r in _views:
		RenderingServer.viewport_set_measure_render_time(r, true)
	await _count()
	_all = await _count()
	print("DRAW SPLIT whole scene: %.0fk triangles, %d draws, %.2f ms GPU" % [_all.x / 1000.0, int(_all.y), await _gpu()])
	_waste()
	if not OS.get_cmdline_user_args().has("--draw-waste"):  # (that list alone)
		await _split(get_tree().root, 0)
	var sw: Node = get_parent()
	for k in ["_left", "_dead_chunks"]:  # (the corpses, whatever the swarm's own line says)
		var ns: Array = []
		for ch in sw.get(k).values():
			ns.append_array(ch["mi"].filter(func(n): return n.visible))
		if not ns.is_empty():
			print("DRAW SPLIT %s: %.2f ms in %d chunks" % [k, await _ab(ns), sw.get(k).size()])
	print("DRAW SPLIT done")
	get_tree().quit()


## MultiMeshes drawing copies shrunk to nothing: the card works through every one's triangles all the same ("hidden" that way, they
## should be past visible_instance_count instead). The most wasteful first.
func _waste() -> void:
	var out: Array = []
	for n in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = n.multimesh
		if mm == null or mm.mesh == null or not n.is_visible_in_tree() or mm.transform_format != MultiMesh.TRANSFORM_3D:
			continue
		var tris := 0
		for i in mm.mesh.get_surface_count():
			var ix: int = mm.mesh.surface_get_array_index_len(i) if mm.mesh is ArrayMesh else 0
			tris += (ix if ix > 0 else (mm.mesh.surface_get_array_len(i) if mm.mesh is ArrayMesh else 6)) / 3
		var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		var buf := mm.buffer
		if cnt == 0 or buf.is_empty():
			continue
		var st := buf.size() / mm.instance_count
		var none := 0
		for i in cnt:
			var o := i * st
			if absf(buf[o]) + absf(buf[o + 1]) + absf(buf[o + 2]) + absf(buf[o + 4]) + absf(buf[o + 5]) + absf(buf[o + 6]) < 0.01:
				none += 1
		if none * tris > 2000:
			var p: Node = n.get_parent()
			while p != null and p.get_script() == null:
				p = p.get_parent()
			out.append([none * tris, "%6.0fk in %d of %d copies of %d  %s in %s" % [none * tris / 1000.0, none, cnt, tris, _kind(n), p.get_script().resource_path.get_file() if p != null else "?"]])
	out.sort_custom(func(a, b): return a[0] > b[0])
	for e in out:
		print("DRAW WASTE ", e[1])


func _look(a: PackedStringArray) -> void:
	var now: Camera3D = get_parent().get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	now.get_viewport().add_child(cam)
	cam.far = now.far
	cam.fov = 60.0
	var p := Vector3(float(a[0]), Terrain.height(float(a[0]), float(a[2])) + float(a[1]), float(a[2]))
	var q := Vector3(float(a[3]), Terrain.height(float(a[3]), float(a[5])) + float(a[4]), float(a[5]))
	cam.look_at_from_position(p - Game.origin, q - Game.origin)
	cam.make_current()
	for i in 20:
		await RenderingServer.frame_post_draw
	cam.get_viewport().get_texture().get_image().save_png(a[6])


func _count() -> Vector2:
	for i in SETTLE:
		await RenderingServer.frame_post_draw
	return Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


## The card's time for a frame: the lower quarter of FRAMES of them (a clock drop only ever adds).
func _gpu() -> float:
	var ms: Array[float] = []
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		var s := 0.0
		for r in _views:
			s += RenderingServer.viewport_get_measured_render_time_gpu(r)
		ms.append(s)
	ms.sort()
	return ms[FRAMES / 4]


## These on the card: shown and hidden in turn, the middle of the differences (its clock wanders over seconds, not between two turns).
func _ab(nodes: Array) -> float:
	var ds: Array[float] = []
	for i in TURNS:
		var t := [0.0, 0.0]
		for on in 2:
			for n in nodes:
				n.visible = on == 1
			for w in SETTLE:
				await RenderingServer.frame_post_draw
			t[on] = await _gpu()
		ds.append(t[1] - t[0])
	ds.sort()
	return ds[TURNS / 2]


## What's gone with these hidden, printed if it's anything; its triangles and draws.
func _try(nodes: Array, label: String, what: String, depth: int) -> Vector2:
	for n in nodes:
		n.visible = false
	var d := _all - await _count()
	var big := d.x > _all.x * 0.02 or d.y > _all.y * 0.03
	var ms := ""
	if big:
		ms = "%.2f ms" % await _ab(nodes)
	for n in nodes:
		n.visible = true
	if d.x >= 1000.0 or d.y >= 3.0:
		print("DRAW SPLIT %-46s %7.0fk %4d draws %8s  %s" % [("  ".repeat(depth) + label).left(46), d.x / 1000.0, int(d.y), ms, what])
	return d


func _kind(c: Node) -> String:
	var s := "%s %s" % [c.get_class(), String(c.name).rstrip("0123456789").lstrip("@").left(24)]
	if c.get_script() != null:
		s = c.get_script().resource_path.get_file()
	var mesh: Mesh = null
	if c is MultiMeshInstance3D and c.multimesh != null:
		mesh = c.multimesh.mesh
	elif c is MeshInstance3D:
		mesh = c.mesh
	if mesh != null:
		s += " " + (mesh.resource_path.get_file() if mesh.resource_path != "" else mesh.resource_name)
	if c is GeometryInstance3D and c.material_override != null:
		var mo: Material = c.material_override
		s += " mat:" + (mo.shader.resource_path.get_file() if mo is ShaderMaterial and mo.shader != null else mo.get_class())
	return s


func _split(n: Node, depth: int) -> void:
	var groups := {}
	for c in n.get_children():
		if c == self:
			continue
		if not (c is Node3D or c is CanvasItem):
			await _split(c, depth)  # (a plain node or a viewport: nothing to hide, look inside)
		elif c.visible:
			var k := _kind(c) if n.get_child_count() > MANY else String(c.name)
			if not groups.has(k):
				groups[k] = []
			groups[k].append(c)
	for k in groups:
		var g: Array = groups[k]
		var d := await _try(g, k, "x%d" % g.size() if g.size() > 1 else _kind(g[0]), depth)
		if depth < DEPTH and d.x > _all.x * SHARE and g.size() == 1:
			await _split(g[0], depth + 1)
