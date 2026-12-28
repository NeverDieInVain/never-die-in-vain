class_name Vat
extends RefCounted
## Vertex animation textures (VAT) for the swarm: a skeletal model animated in Blender, every frame
## of every cycle baked to textures (tools/blender/vatlib.py -> tools/vat_import.gd ->
## assets/beta/vat/<name>_mesh.res / _pos.res / _nrm.res; docs/art/beta/vat_pipeline.md) and
## played back in shaders/swarm.gdshader (its generic VAT block: vat_sample). Any kind can use it:
## fetch(name), then apply(material, vat) sets the generic uniforms and the kind's own branch of the
## shader picks cycles by index (cycle(vat, "gallop")).

const DIR := "res://assets/beta/vat/"
const MAX_CYCLES := 20  # (swarm.gdshader vat_cyc[], fort's, heavy_laser's; 16 -> 20 2026-11-12: the Tank-class's feed)

static var _cache := {}


## {mesh: ArrayMesh, pos: Texture2D, nrm: Texture2D, info: Dictionary (cycles.json + w, rpf)},
## or {} if it isn't there.
static func fetch(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var mp := DIR + name + "_mesh.res"
	if not ResourceLoader.exists(mp):
		_cache[name] = {}
		return {}
	var mesh: ArrayMesh = ResourceLoader.load(mp)
	var v := {"mesh": mesh, "pos": ResourceLoader.load(DIR + name + "_pos.res"), "nrm": ResourceLoader.load(DIR + name + "_nrm.res"),
		"info": mesh.get_meta("vat", {})}
	_cache[name] = v
	return v


## The index of a cycle by name (-1: none).
static func cycle(vat: Dictionary, name: String) -> int:
	var cs: Array = vat["info"]["cycles"]
	for i in cs.size():
		if cs[i]["name"] == name:
			return i
	return -1


## The cycle's entry (cycles.json: name, start, frames, fps, loop).
static func cycle_info(vat: Dictionary, name: String) -> Dictionary:
	var i := cycle(vat, name)
	return vat["info"]["cycles"][i] if i >= 0 else {}


## Sets the generic VAT uniforms on a swarm material (vat_on, the textures, width, rows per frame,
## and vat_cyc[i] = (start frame, frames, loop, 0) per cycle in the pack's order).
static func apply(m: ShaderMaterial, vat: Dictionary) -> void:
	var info: Dictionary = vat["info"]
	m.set_shader_parameter("vat_on", 1.0)
	m.set_shader_parameter("vat_pos", vat["pos"])
	m.set_shader_parameter("vat_nrm", vat["nrm"])
	m.set_shader_parameter("vat_w", int(info["w"]))
	m.set_shader_parameter("vat_rpf", int(info["rpf"]))
	var cyc := []
	for c in info["cycles"]:
		cyc.append(Vector4(float(c["start"]), float(c["frames"]), 1.0 if c["loop"] else 0.0, 0.0))
	while cyc.size() < MAX_CYCLES:
		cyc.append(Vector4.ZERO)
	m.set_shader_parameter("vat_cyc", cyc)


## A vertex's position in one baked frame (CPU side: e.g. a corpse built from the death's last
## frame). frame: absolute row block (a cycle's start + k).
static func frame_positions(vat: Dictionary, frame: int) -> PackedVector3Array:
	var info: Dictionary = vat["info"]
	var img: Image = (vat["pos"] as Texture2D).get_image()
	var n := int(info["vertex_count"])
	var w := int(info["w"])
	var rpf := int(info["rpf"])
	var out := PackedVector3Array()
	out.resize(n)
	for i in n:
		var c := img.get_pixel(i % w, frame * rpf + i / w)
		out[i] = Vector3(c.r, c.g, c.b)
	return out


## Its normals in that frame.
static func frame_normals(vat: Dictionary, frame: int) -> PackedVector3Array:
	var info: Dictionary = vat["info"]
	var img: Image = (vat["nrm"] as Texture2D).get_image()
	var n := int(info["vertex_count"])
	var w := int(info["w"])
	var rpf := int(info["rpf"])
	var out := PackedVector3Array()
	out.resize(n)
	for i in n:
		var c := img.get_pixel(i % w, frame * rpf + i / w)
		out[i] = Vector3(c.r * 2.0 - 1.0, c.g * 2.0 - 1.0, c.b * 2.0 - 1.0).normalized()
	return out


## LOD `level` (1.. as tools/vat_import.gd --lods made them; 0 the full mesh) as an ArrayMesh of
## its own over the same vertices (so the VAT animates it unchanged): for drawing a distance band
## with its own MultiMesh. null if there's no such LOD.
static func lod_mesh(vat: Dictionary, level: int) -> ArrayMesh:
	var mesh: ArrayMesh = vat["mesh"]
	if level == 0:
		return mesh
	var lidx: Array = mesh.get_meta("vat_lod_idx", [])
	if level > lidx.size():
		return null
	var arr := mesh.surface_get_arrays(0)
	arr[Mesh.ARRAY_INDEX] = lidx[level - 1]
	var fmt := mesh.surface_get_format(0)
	var flags := 0
	for ch in 4:  # (custom arrays' formats travel in the flags: without them a CUSTOM0 mesh, the Grappler v3's, came out empty)
		var shift := Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + ch * Mesh.ARRAY_FORMAT_CUSTOM_BITS
		flags |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	m.custom_aabb = mesh.custom_aabb
	return m
