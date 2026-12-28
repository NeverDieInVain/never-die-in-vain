class_name Warmup
extends Node3D
## Pipeline warm-up at the mission's load. The renderer builds a pipeline the first time it draws a
## mesh format with a material (and instanced or not) in a viewport; mid-fight that was a stalled
## frame each time something new appeared (the first corpse, swing, clinger, chaff cloud...).
## Here, in the mission's first frames, one tiny copy of every combination the mission can draw is
## drawn once in front of each camera (everything built at load, hidden pools included, plus what
## the systems make later: warm_items()), then freed. Each copy is a speck 1 cm across, 3 m off the
## lens, for WARM_FRAMES frames. --nowarm: off (A/B); --hitchlog prints WARMUP with its count.

const WARM_FRAMES := 4
const SCALE := 0.01

var _frames := 0
var _keys := {}
var _t0 := 0
var n := 0


## Make the warm-up: copies of everything under `roots` drawn in front of `cam` (its own layers).
static func start(cam: Camera3D, roots: Array, extra: Array) -> Warmup:
	var w := Warmup.new()
	w.name = "Warmup"
	w._t0 = Time.get_ticks_usec()
	cam.add_child(w)
	w.position = Vector3(0, 0, -3.0)
	w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for r in roots:
		w._sweep(r)
	for e in extra:
		w.add(e[0], e[1], bool(e[2]) if e.size() > 2 else false, bool(e[3]) if e.size() > 3 else false, bool(e[4]) if e.size() > 4 else false)
	return w


func _sweep(node: Node, top := true) -> void:
	if node == self or (node is SubViewport and not top):
		return  # (a viewport of its own: its own camera warms what's in it)
	if node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm and mm.mesh:
			_add_mm(mm.mesh, mmi.material_override, mm.use_colors, mm.use_custom_data, mm.transform_format == MultiMesh.TRANSFORM_2D, mmi.layers, mmi.cast_shadow)
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var mats := []
			for i in mi.mesh.get_surface_count():
				mats.append(mi.get_surface_override_material(i))
			_add_mesh(mi.mesh, mi.material_override, mats, mi.layers, mi.cast_shadow, mi.skeleton != NodePath() and mi.skin != null)
	for c in node.get_children():
		_sweep(c, false)


## The warmed items' materials, held for the mission (main._warmup lets the last one's go): a StandardMaterial3D's shader and
## pipelines go with the last material of its kind, so one freed with its speck was compiled again mid-fight all the same.
static var held: Array = []


## One more combination (a system's lazily made mesh and material): multimesh with these formats or not.
func add(mesh: Mesh, mat: Material, multimesh := false, custom := false, colors := false) -> void:
	if mesh == null:
		return
	if mat != null:
		held.append(mat)
	else:
		held.append(mesh)  # (its surfaces' own)
	if multimesh:
		_add_mm(mesh, mat, colors, custom, false, 1, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		_add_mesh(mesh, mat, [], 1, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, false)


func _add_mm(mesh: Mesh, mat: Material, colors: bool, custom: bool, two_d: bool, layers: int, shadow: int) -> void:
	var key := "mm%d|%d|%d%d%d|%d|%d" % [mesh.get_instance_id(), mat.get_instance_id() if mat else 0, int(colors), int(custom), int(two_d), layers, shadow]
	if _keys.has(key):
		return
	_keys[key] = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D if two_d else MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = 1
	if two_d:
		mm.set_instance_transform_2d(0, Transform2D.IDENTITY.scaled(Vector2.ONE * SCALE))
	else:
		mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * SCALE), Vector3.ZERO))
	if colors:
		mm.set_instance_color(0, Color(1, 1, 1, 1))
	if custom:
		mm.set_instance_custom_data(0, Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = layers
	mmi.cast_shadow = shadow
	mmi.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)
	n += 1


func _add_mesh(mesh: Mesh, mat: Material, mats: Array, layers: int, shadow: int, _skinned: bool) -> void:
	var ids := ""
	for m in mats:
		ids += "%d," % (m.get_instance_id() if m else 0)
	var key := "mi%d|%d|%s|%d|%d" % [mesh.get_instance_id(), mat.get_instance_id() if mat else 0, ids, layers, shadow]
	if _keys.has(key):
		return
	_keys[key] = true
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	for i in mats.size():
		if mats[i]:
			mi.set_surface_override_material(i, mats[i])
	mi.scale = Vector3.ONE * SCALE
	mi.layers = layers
	mi.cast_shadow = shadow
	mi.extra_cull_margin = 2.0
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	n += 1


## The 2D side: a 4 px corner of `parent` (the HUD) drawing each kind of primitive the HUD and the
## cockpit's screens use (lines, strips, polygons, arcs, circles, text, textures), nearly
## transparent, for the warm-up's frames.
static func canvas(parent: Control) -> void:
	var c := _Canvas.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size = Vector2(4, 4)
	c.modulate = Color(1, 1, 1, 0.02)
	parent.add_child(c)


class _Canvas extends Control:
	var frames := 0
	var tex: ImageTexture

	func _process(_dt: float) -> void:
		frames += 1
		queue_redraw()
		if frames > WARM_FRAMES:
			queue_free()

	func _draw() -> void:
		var f := get_theme_default_font()
		var col := Color(1, 1, 1, 1)
		draw_line(Vector2(0, 0), Vector2(3, 3), col)  # (width -1: the lines primitive)
		draw_line(Vector2(0, 3), Vector2(3, 0), col, 2.0)
		draw_line(Vector2(0, 2), Vector2(3, 2), col, 1.5, true)
		draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(2, 1), Vector2(3, 3)]), col)
		draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(2, 1), Vector2(3, 3)]), col, 2.0)
		draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(2, 1), Vector2(3, 3)]), col, 1.5, true)
		draw_multiline(PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(0, 1), Vector2(3, 1)]), col)
		draw_rect(Rect2(0, 0, 3, 3), col)
		draw_rect(Rect2(0, 0, 3, 3), col, false)
		draw_rect(Rect2(0, 0, 3, 3), col, false, 2.0)
		draw_circle(Vector2(2, 2), 1.5, col)
		draw_circle(Vector2(2, 2), 1.5, col, false, 1.0)
		draw_arc(Vector2(2, 2), 1.5, 0.0, 3.0, 8, col)
		draw_arc(Vector2(2, 2), 1.5, 0.0, 3.0, 8, col, 2.0)
		draw_arc(Vector2(2, 2), 1.5, 0.0, 3.0, 8, col, 1.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(0, 3)]), col)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(0, 3)]), PackedColorArray([col, col, col]))
		draw_primitive(PackedVector2Array([Vector2(1, 1)]), PackedColorArray([col]), PackedVector2Array())
		draw_string(f, Vector2(0, 3), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 4, col)
		draw_multiline_string(f, Vector2(0, 3), "W W", HORIZONTAL_ALIGNMENT_LEFT, 3, 4, 2, col)
		draw_string_outline(f, Vector2(0, 3), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 4, 1, col)
		if tex == null:
			var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
			img.fill(col)
			tex = ImageTexture.create_from_image(img)
		draw_texture_rect(tex, Rect2(0, 0, 3, 3), false)
		draw_texture_rect(tex, Rect2(0, 0, 3, 3), false, col)
		draw_texture_rect_region(tex, Rect2(0, 0, 3, 3), Rect2(0, 0, 1, 1))


func _process(_dt: float) -> void:
	_frames += 1
	if _frames >= WARM_FRAMES:
		if Hitch.hitchlog:
			Hitch._out.append("WARMUP %d combinations drawn for %d frames under %s (%.1f ms from its start to its end)" % [n, _frames,
				get_parent().name, (Time.get_ticks_usec() - _t0) / 1000.0])
		queue_free()
