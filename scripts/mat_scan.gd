class_name MatScan
extends Node
## Untextured-mesh audit (a test flag): --mat-scan=<file.txt> walks the whole scene tree every few
## seconds and lists every drawn mesh whose material has no surface texture, grouped by the script
## that made it (the nearest scripted ancestor) and the node's name, worst first:
##   NOMAT      no material at all (the engine's default grey-white)
##   WHITE      a StandardMaterial3D with no texture and a near-white albedo (not vertex coloured)
##   FLAT       the same, any other single colour
##   VC_FLAT    vertex colours on, but the mesh is (nearly) one colour
##   VC         vertex-colour palette, no texture (the old style; the project's detail maps go on top)
##   SHADER     a ShaderMaterial that samples no texture
##   FX         unshaded / transparent / emissive (effects: listed apart, usually fine)
## Each line: verdict, count, biggest world size (m), source script, node name, mesh, material
## colour, one example path. The file is rewritten after every scan, so a run cut short still
## leaves it. Started by Game (scripts/game.gd) only with the flag: costs nothing otherwise.

const TIMES := [2.0, 5.0, 10.0, 20.0, 35.0, 50.0, 70.0, 90.0, 120.0, 160.0, 220.0, 300.0, 400.0, 520.0, 700.0, 900.0]
const IGNORE_GLOBALS := ["height_map", "zone_map"]

var path := ""
var _t := 0.0
var _next := 0
var _groups := {}  # key -> [verdict, count, size, script, name, mesh, colour, example, seen_at]
var _shader_tex := {}  # shader instance id -> bool (samples a global texture of its own)
var scans := 0


static func start(parent: Node) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mat-scan="):
			var s := MatScan.new()
			s.name = "MatScan"
			s.path = a.substr(11)
			s.process_mode = Node.PROCESS_MODE_ALWAYS
			parent.add_child(s)
			return


func _process(dt: float) -> void:
	_t += dt
	if _next < TIMES.size() and _t >= TIMES[_next]:
		_next += 1
		scan()


func scan() -> void:
	scans += 1
	_walk(get_tree().root)
	_write()


func _walk(n: Node) -> void:
	if n.name == &"Warmup" or n == self:
		return
	if n is GeometryInstance3D and (n as GeometryInstance3D).is_visible_in_tree():
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh and mmi.multimesh.mesh and mmi.multimesh.visible_instance_count != 0 and mmi.multimesh.instance_count > 0:
				_check(mmi, mmi.multimesh.mesh, mmi.material_override, [], mmi.multimesh.use_colors)
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				var ov := []
				for i in mi.mesh.get_surface_count():
					ov.append(mi.get_surface_override_material(i))
				_check(mi, mi.mesh, mi.material_override, ov, false)
	for c in n.get_children():
		_walk(c)


func _check(gi: GeometryInstance3D, mesh: Mesh, override: Material, ov: Array, inst_colors: bool) -> void:
	for i in mesh.get_surface_count():
		var m: Material = override
		if m == null and i < ov.size():
			m = ov[i]
		if m == null:
			m = mesh.surface_get_material(i)
		var v := _verdict(m, mesh, i, inst_colors)
		if v[0] == "":
			continue
		var src := _source(gi)
		var nm := _pattern(gi.name)
		var mname := mesh.resource_name if mesh.resource_name != "" else mesh.get_class()
		mname += "[%dv %s]" % [_verts(mesh, i), _v3(mesh.get_aabb().size)]
		var key := "%s|%s|%s|%s|%s" % [v[0], src, nm, mname, v[1]]
		var ab := mesh.get_aabb()
		var sz := (gi.global_transform.basis * ab.size).length()
		if not _groups.has(key):
			_groups[key] = [v[0], 0, 0.0, src, nm, mname, v[1], str(gi.get_path()), scans]
		var g: Array = _groups[key]
		g[1] = maxi(g[1], _count_now(key))
		g[2] = maxf(g[2], sz)
		_seen[key] = _seen.get(key, 0) + 1


var _seen := {}
var _seen_scan := -1


func _count_now(key: String) -> int:
	if _seen_scan != scans:
		_seen_scan = scans
		_seen.clear()
	return _seen.get(key, 0) + 1


## [verdict, colour/shader] ("" = textured, fine)
func _verdict(m: Material, mesh: Mesh, surf: int, inst_colors: bool) -> Array:
	if m == null:
		return ["NOMAT", "-"]
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.albedo_texture != null or (b.detail_enabled and b.detail_albedo != null) or b.normal_texture != null:
			return ["", ""]
		var col := b.albedo_color
		var hexs := col.to_html(false)
		if b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.emission_enabled or b.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
			return ["FX", hexs]
		if b.vertex_color_use_as_albedo and (inst_colors or (mesh.surface_get_format(surf) & Mesh.ARRAY_FORMAT_COLOR)):
			if inst_colors:
				return ["VC", "inst:" + hexs]
			return ["VC_FLAT" if _flat_colours(mesh, surf) else "VC", hexs]
		var lum := col.get_luminance()
		return ["WHITE" if lum > 0.62 and col.s < 0.25 else "FLAT", hexs]
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader == null:
			return ["NOMAT", "shader=null"]
		if _samples(sm):
			return ["", ""]
		var sp := sm.shader.resource_path.get_file()
		if sp == "":
			sp = "inline"
		var code := sm.shader.code
		if code.contains("unshaded") or code.contains("blend_add") or code.contains("ALPHA"):
			return ["FX", sp]
		return ["SHADER", sp]
	return ["", ""]


func _samples(sm: ShaderMaterial) -> bool:
	for u in sm.shader.get_shader_uniform_list():
		if u.get("type", 0) == TYPE_OBJECT and sm.get_shader_parameter(u["name"]) is Texture:
			return true
	var id := sm.shader.get_instance_id()
	if not _shader_tex.has(id):
		var found := false
		var re := RegEx.create_from_string("global\\s+uniform\\s+sampler2D\\w*\\s+(\\w+)")
		for r in re.search_all(sm.shader.code):
			if not IGNORE_GLOBALS.has(r.get_string(1)):
				found = true
		# (a sampler with a source_color / filter default but no value is the engine's white: not a texture)
		_shader_tex[id] = found
	return _shader_tex[id]


func _flat_colours(mesh: Mesh, surf: int) -> bool:
	if not (mesh is ArrayMesh):
		return false
	var arr := (mesh as ArrayMesh).surface_get_arrays(surf)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	if cols.is_empty():
		return true
	var lo := 9.0
	var hi := -9.0
	var step := maxi(cols.size() / 400, 1)
	for k in range(0, cols.size(), step):
		var l := cols[k].get_luminance()
		lo = minf(lo, l)
		hi = maxf(hi, l)
	return hi - lo < 0.06


func _source(n: Node) -> String:
	var own := ""
	if n.get_script():
		own = (n.get_script() as Script).resource_path.get_file()
	var p := n.get_parent()
	while p and p.get_script() == null:
		p = p.get_parent()
	var anc := (p.get_script() as Script).resource_path.get_file() if p else "-"
	return anc + ("/" + own if own != "" and own != anc else "")


static func _verts(mesh: Mesh, surf: int) -> int:
	if mesh is ArrayMesh:
		return (mesh as ArrayMesh).surface_get_array_len(surf)
	return 0


static func _v3(v: Vector3) -> String:
	return "%.1fx%.1fx%.1f" % [v.x, v.y, v.z]


static func _pattern(s: String) -> String:
	var r := RegEx.create_from_string("@?[A-Za-z]*@\\d+|\\d+")
	return r.sub(s, "#", true)


const WEIGHT := {"NOMAT": 6.0, "WHITE": 5.0, "FLAT": 3.0, "VC_FLAT": 3.0, "SHADER": 1.5, "VC": 1.0, "FX": 0.1}


func _write() -> void:
	var rows := _groups.values()
	rows.sort_custom(func(a, b): return WEIGHT[a[0]] * sqrt(a[1]) * maxf(a[2], 0.5) > WEIGHT[b[0]] * sqrt(b[1]) * maxf(b[2], 0.5))
	var out := "MATSCAN scans %d at %.0fs  groups %d\n" % [scans, _t, rows.size()]
	out += "verdict\tcount\tsize_m\tsource\tnode\tmesh\tmaterial\texample\n"
	for g in rows:
		out += "%s\t%d\t%.1f\t%s\t%s\t%s\t%s\t%s\n" % [g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7]]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(out)
		f.close()
