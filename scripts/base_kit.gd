class_name BaseKit
extends RefCounted
## The MILITARY BASE KIT (2026-10-18): the Blender-built base buildings and props (tools/blender/base_kit.py ->
## assets/base/base_kit.glb) on one material (shaders/base_kit.gdshader: the GPT-painted layers of a
## Texture2DArray at 512 px, their normal maps at 256, an atlas array at 1024 for the facades and stencils:
## tools/blender/base_kit_tex.py; about 8 MB of VRAM, BC-compressed with mipmaps). The old procedural builders (zone_props.gd _airfield,
## base_meshes.gd, defence_meshes.gd, depot.gd) still run for their collision boxes and their random draws (so every
## layout, solid, soldier and network id stays exactly as it was); where the kit has a model, their geometry goes to
## a throwaway builder and the kit's model is placed instead, through a Batch:
##
##   var kb := BaseKit.Batch.new()
##   kb.add("control_tower", Transform3D(basis, ground_point))      # (and its "_far" LOD when the kit has one)
##   kb.build(parent)                                                # the merged meshes, added under parent
##
## A Batch merges everything added to it into one mesh for the near models and one for the far LODs (one draw
## each: the old builders' cost), with visibility ranges: near to NEAR_END, the far LODs from there to FAR_END; the
## small props (no far LOD) are in the near mesh. The stencils (the marks layer) cut out in the same shader. The
## merge is native array maths (Transform3D * PackedVector3Array): a whole base in a few milliseconds.
## --basekit=off (A/B tests): available() is false, every builder draws its old geometry.

const GLB := "res://assets/base/base_kit.glb"
const ALBEDO := "res://assets/base/tex/base_albedo.png"
const NORMAL := "res://assets/base/tex/base_normal.png"
const ATLAS := "res://assets/base/tex/base_atlas.png"
const MACRO := "res://assets/base/tex/base_macro.png"
const SHADER := "res://shaders/base_kit.gdshader"
const CELL := 4000.0  # (a whole base in one cell: one draw near, one far, as the old builders)
const NEAR_END := 1300.0
const FAR_END := 9000.0

static var off := "--basekit=off" in OS.get_cmdline_user_args()
static var _meshes := {}  # name -> [surface arrays (opaque), surface arrays (cut) or null, AABB]
static var _loaded := false
static var _mat: ShaderMaterial


static func _static_init() -> void:
	# --perf-window=<from>:<for> (A/B benches: the kit on and --basekit=off): the frame-time / draws window.
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--perf-window=")):
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			var n: Node = load("res://scripts/perf_window.gd").new()
			n.name = "PerfWindow"
			tree.root.add_child.call_deferred(n)


static func available() -> bool:
	if off:
		return false
	_load()
	return not _meshes.is_empty()


static func has(name: String) -> bool:
	return available() and _meshes.has(name)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(GLB):
		push_warning("BaseKit: %s missing: the old base meshes are drawn" % GLB)
		return
	var t0 := Time.get_ticks_usec()
	var scene: PackedScene = load(GLB)
	var root := scene.instantiate()
	_walk(root)
	root.free()
	LogBatch.out("BASEKIT loaded %d models in %.1f ms" % [_meshes.size(), (Time.get_ticks_usec() - t0) / 1000.0])


static func _walk(n: Node) -> void:
	if n is MeshInstance3D and n.mesh != null:
		var mesh: Mesh = n.mesh
		var op = null
		var cut = null
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var mname := ""
			var m := mesh.surface_get_material(s)
			if m != null:
				mname = m.resource_name
			if mname.begins_with("kit_cut"):
				cut = arr
			else:
				op = arr
		_meshes[String(n.name)] = [op, cut, mesh.get_aabb()]
	for c in n.get_children():
		_walk(c)


## The kit's material (one for everything: the stencils cut out in the same shader).
static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER)
		_mat.set_shader_parameter("albedo_arr", load(ALBEDO))
		_mat.set_shader_parameter("normal_arr", load(NORMAL))
		_mat.set_shader_parameter("atlas_arr", load(ATLAS))
		_mat.set_shader_parameter("macro_tex", load(MACRO))
		_mat.set_shader_parameter("big_wall", load("res://assets/base/tex/hangar4_wall.png"))
	return _mat


## One kit model as its own mesh (a moving part: a door leaf, a gun), or null.
static func mesh(name: String) -> ArrayMesh:
	if not has(name):
		return null
	var e: Array = _meshes[name]
	var b := Batch.new()
	b.add(name, Transform3D())
	var d: Buf = b.cells.values()[0]["near"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d.v
	arrays[Mesh.ARRAY_NORMAL] = d.n
	arrays[Mesh.ARRAY_TEX_UV] = d.uv
	arrays[Mesh.ARRAY_TEX_UV2] = d.uv2
	arrays[Mesh.ARRAY_COLOR] = d.c
	arrays[Mesh.ARRAY_INDEX] = d.i
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, material())
	return am


## A base prop (base_meshes.gd prop()'s types, hangar_base.gd / depot.gd data) placed from the kit: true if the kit
## drew it (the caller then sends the old builder's geometry to a throwaway MB, keeping its collision boxes and its
## random draws). p on the ground, yaw as the old builders take it.
static func prop(kb: Batch, ty: String, pr: Dictionary, p: Vector3, yaw: float) -> bool:
	if kb == null or not available():
		return false
	match ty:
		"fuel_tank":
			if not has("fuel_tank"):
				return false
			var r := float(pr.get("r", 6.0))
			var h := float(pr.get("h", 10.0))
			kb.add("fuel_tank", Transform3D(Basis().scaled(Vector3(r / 6.0, h / 10.0, r / 6.0)), p))
			if pr.get("bund", true):
				kb.add("bund_ring", Transform3D(Basis().scaled(Vector3((r + 4.0) / 10.0, 1.0, (r + 4.0) / 10.0)), p))
			return true
		"barracks":
			var ln := float(pr.get("len", 40.0))
			var wd := float(pr.get("wid", 12.0))
			var fl := int(pr.get("floors", 2))
			var nm := "barracks_%dx%d_%d" % [roundi(ln), roundi(wd), fl]
			var k := Vector3.ONE
			if not has(nm):  # (a size the kit hasn't got: the nearest, stretched to fit)
				var base: Array = [40.0, 12.0, 2] if fl == 2 else ([40.0, 12.0, 3] if fl >= 3 else [28.0, 10.0, 1])
				nm = "barracks_%dx%d_%d" % [int(base[0]), int(base[1]), int(base[2])]
				if not has(nm):
					return false
				k = Vector3(ln / float(base[0]), float(fl) / float(base[2]), wd / float(base[1]))
			kb.add(nm, Transform3D(Basis(Vector3.UP, yaw) * Basis().scaled(k), p))
			return true
		"mess":
			if not has("mess"):
				return false
			var xf := Transform3D(Basis(Vector3.UP, yaw), p)
			kb.add("mess", xf)
			for k in 3:  # (its carts, as base_meshes.gd's)
				kb.add(["cart_red", "cart_blue", "cart_olive"][k], Transform3D(xf.basis, xf * Vector3(8.0 + k * 1.6, 0, -11.0)))
			return true
		"wall":
			# Concrete T-walls from p to "to", as base_meshes.gd's sections (1.55 m), each the kit's T-wall.
			if not has("twall"):
				return false
			var e: Array = pr.get("to", [p.x, p.z])
			var q := Vector3(float(e[0]), p.y, float(e[1]))
			var d := q - p
			var n := maxi(1, int(d.length() / 1.55))
			var bs := Basis(Vector3.UP, atan2(-d.x, -d.z))
			for k in n:
				kb.add("twall_num" if k % 9 == 4 else "twall", Transform3D(bs, p + d * ((k + 0.5) / n) - Vector3(0, 0.1, 0)))
			return true
		"cart":
			if not has("cart_red"):
				return false
			kb.add(["cart_red", "cart_blue", "cart_olive"][posmod(roundi(p.x * 7.0 + p.z * 3.0), 3)], Transform3D(Basis(Vector3.UP, yaw), p))
			return true
		"container":
			# As base_meshes.gd's: n containers, two side by side then stacked; each one's paint from its place.
			if not has("container_red"):
				return false
			var xf := Transform3D(Basis(Vector3.UP, yaw), p)
			var cols := ["container_red", "container_blue", "container_green", "container_sand"]
			for k in int(pr.get("n", 1)):
				var q := xf * Vector3(0, (k / 2) * 2.6, (k % 2) * 2.6)
				kb.add(cols[posmod(roundi(q.x * 7.0 + q.z * 3.0) + k * 5, 4)], Transform3D(xf.basis, q))
			return true
		"bowser", "generator", "radar":
			if not has(ty):
				return false
			kb.add(ty, Transform3D(Basis(Vector3.UP, yaw), p))
			return true
		"shed":
			# Built 26 long, 13 tall (the bases' sheds): others stretched to fit.
			if not has("shed"):
				return false
			var k := Vector3(float(pr.get("len", 24.0)) / 26.0, float(pr.get("h", 12.0)) / 13.0, 1.0)
			kb.add("shed", Transform3D(Basis(Vector3.UP, yaw) * Basis().scaled(k), p))
			return true
		"water_tower":
			if not has("water_tower"):
				return false
			kb.add("water_tower", Transform3D(Basis().scaled(Vector3(1.0, float(pr.get("h", 20.0)) / 20.0, 1.0)), p))
			return true
		"sign":
			# The board's colour picks the kit's sign: white the hangar sign (its "HANGAR 4"; another number: a blank
			# board with the digits), red STOP, blue KITAYAMA, yellow CAUTION.
			if not has("sign_white"):
				return false
			var c := Color.html(String(pr.get("col", "#e8e6dc")))
			var nm := "sign_white"
			if c.s > 0.35:
				nm = "sign_yellow" if c.h > 0.08 and c.h < 0.2 else ("sign_blue" if c.h > 0.45 and c.h < 0.8 else "sign_red")
			var n := String(pr.get("n", "4"))
			var xf := Transform3D(Basis(Vector3.UP, yaw), p)
			if nm == "sign_white" and n != "4":
				nm = "sign_blank"
				kb.add_digits(n, xf * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(0.6, 0.6, 0.6)), Vector3(n.length() * 0.186, 2.1, -0.04)))
			kb.add(nm, xf)
			return true
	return false


## A model's size (its AABB) in its own frame.
static func aabb(name: String) -> AABB:
	return _meshes[name][2] if has(name) else AABB()


## A mesh being merged.
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()


## Placements merged into a few meshes (see above).
class Batch:
	var cell := CELL
	var near_end := NEAR_END
	var far_end := FAR_END
	var cells := {}  # Vector2i -> {"near": Buf, "far": Buf}
	var count := 0
	var tris := 0

	## Add model `name` at xf (and its far LOD); false if the kit hasn't got it.
	func add(name: String, xf: Transform3D) -> bool:
		if not BaseKit.has(name):
			return false
		var key := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
		if not cells.has(key):
			cells[key] = {}
		var c: Dictionary = cells[key]
		var far_name := name + "_far"
		_append(c, "near", BaseKit._meshes[name], xf)
		if BaseKit.has(far_name):
			_append(c, "far", BaseKit._meshes[far_name], xf)
		count += 1
		return true

	## Stencil digits (the kit's 1 m digit_N quads, facing +z, reading along +x): text's bottom-left at xf
	## (scale it for the height).
	func add_digits(text: String, xf: Transform3D) -> void:
		for i in text.length():
			if text[i] >= "0" and text[i] <= "9":
				add("digit_" + text[i], xf * Transform3D(Basis(), Vector3(i * 0.62, 0, 0)))

	func _append(c: Dictionary, tier: String, e: Array, xf: Transform3D) -> void:
		if not c.has(tier):
			c[tier] = Buf.new()
		var d: Buf = c[tier]
		var nb := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		for s in 2:
			var src = e[s]
			if src == null:
				continue
			var base := d.v.size()
			var vv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
			d.v.append_array(xf * vv)
			d.n.append_array(nb * (src[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			d.uv.append_array(src[Mesh.ARRAY_TEX_UV])
			d.uv2.append_array(src[Mesh.ARRAY_TEX_UV2])
			var cc = src[Mesh.ARRAY_COLOR]
			if cc == null or (cc as PackedColorArray).size() != vv.size():
				cc = PackedColorArray()
				cc.resize(vv.size())
				cc.fill(Color.WHITE)
			d.c.append_array(cc)
			var ii: PackedInt32Array = src[Mesh.ARRAY_INDEX]
			var o := d.i.size()
			d.i.resize(o + ii.size())
			for k in ii.size():
				d.i[o + k] = ii[k] + base
			if tier != "far":
				tris += ii.size() / 3

	## Make the meshes and add them under parent (positions in parent's frame = the world, as the old builders).
	func build(parent: Node, shadows := false) -> Array:
		var out: Array = []
		for key in cells:
			var c: Dictionary = cells[key]
			var centre := Vector3((key.x + 0.5) * cell, 0.0, (key.y + 0.5) * cell)
			for tier in c:
				var am := ArrayMesh.new()
				var d: Buf = c[tier]
				if d.v.is_empty():
					continue
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis(), -centre) * d.v
				arrays[Mesh.ARRAY_NORMAL] = d.n
				arrays[Mesh.ARRAY_TEX_UV] = d.uv
				arrays[Mesh.ARRAY_TEX_UV2] = d.uv2
				arrays[Mesh.ARRAY_COLOR] = d.c
				arrays[Mesh.ARRAY_INDEX] = d.i
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				am.surface_set_material(0, BaseKit.material())
				if am.get_surface_count() == 0:
					continue
				var mi := MeshInstance3D.new()
				mi.name = "BaseKit_%s_%d_%d" % [tier, key.x, key.y]
				mi.mesh = am
				mi.position = centre
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and tier != "far" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				match tier:
					"near":
						mi.visibility_range_end = near_end
						mi.visibility_range_end_margin = 60.0
						mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					"far":
						mi.visibility_range_begin = near_end
						mi.visibility_range_begin_margin = 60.0
						mi.visibility_range_end = far_end
				parent.add_child(mi)
				out.append(mi)
		cells.clear()
		return out
