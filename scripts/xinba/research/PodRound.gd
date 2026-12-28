extends RefCounted

const R77=preload("res://scripts/xinba/research/R77.gd")
const STATE := &"xb_rounds"
# Two pods per pilot in a full sortie. Eviction only
# drops the cache reference, never a mesh already used by a visible pod.
const RETAINED_STATES := 2 * preload("res://scripts/xinba/research/SpecialHit.gd").MAX_PILOTS
var data: Dictionary = {}
var flying: Dictionary = {}
var layouts: Dictionary = {}

func _init():
	var path := "res://xinba".path_join("NDIV_Research/Pods/rounds.json")
	var rows = JSON.parse_string(FileAccess.get_file_as_string(path))
	if rows is Dictionary:
		data = rows
		if rows.has("aim54cpp"):
			var fixed:Dictionary=rows.aim54cpp.duplicate()
			fixed.points=rows.aim54cpp.points.slice(0,2)
			fixed.slots={}
			data.bmpt54=fixed
		if rows.has("pod16"):
			var light:Dictionary=rows.pod16.duplicate()
			light.points=R77.CELLS
			light.slots={}
			data.r77=light

func _info(root: Node3D) -> Dictionary:
	if not is_instance_valid(root):
		return {}
	return data.get(root.get_meta("pod", ""), {})

func count(root: Node3D) -> int:
	return _info(root).get("points", []).size()

func _scale(root: Node3D) -> float:
	# 0.437 m in a 0.484 m tube. The standard external pods are wider.
	if root.get_meta("pod","")=="r77":return 8.35
	if root.get_meta("pod","")=="bmpt54":return 4.25
	var shell := root.get_node_or_null("Container") as Node3D
	return shell.global_basis.z.length() if shell else 1.0

func length_m(root: Node3D) -> float:
	var info := _info(root)
	return float(info.length) * _scale(root) if not info.is_empty() else 0.0

func entry(root: Node3D, idx: int) -> Transform3D:
	var info := _info(root)
	if idx < 0 or idx >= info.get("points", []).size():
		return Transform3D.IDENTITY
	if root.get_meta("pod","")=="r77":return R77.entry(root,idx)
	# Follow the actual moving nose instead of the shoulder or the box center.
	# Rebuild an orthogonal +det basis to remove left-side reflection and scale.
	var tip := root.get_node_or_null("Container/" + str(info.node)) as Node3D
	if not tip:
		return Transform3D.IDENTITY
	var t := tip.global_transform
	var p: Array = info.points[idx]
	var dir := t.basis.y if info.vertical else -t.basis.z
	var up := t.basis.z if info.vertical else t.basis.y
	return Transform3D(Basis.looking_at(dir.normalized(), up.normalized()), t * Vector3(p[0],p[1],p[2]))

func _flight_mesh(info: Dictionary) -> ArrayMesh:
	var obj := ArrayMesh.new()
	for role in info.mesh:
		var raw := Marshalls.base64_to_raw(info.mesh[role]).to_float32_array()
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		for i in range(0, raw.size(), 9):
			var a := Vector3(raw[i], raw[i+1], raw[i+2])
			var b := Vector3(raw[i+3], raw[i+4], raw[i+5])
			var c := Vector3(raw[i+6], raw[i+7], raw[i+8])
			var face := (c-a).cross(b-a).normalized()
			v.append(a)
			v.append(b)
			v.append(c)
			n.append(face)
			n.append(face)
			n.append(face)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		obj.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		obj.surface_set_name(obj.get_surface_count()-1, role)
	return obj

func create(root: Node3D, idx: int) -> Node3D:
	if idx < 0 or idx >= count(root):
		return null
	var key: String = root.get_meta("pod")
	if not flying.has(key):
		flying[key] = _flight_mesh(data[key])
	var body := MeshInstance3D.new()
	var mesh: ArrayMesh = flying[key]
	body.mesh = mesh
	body.name = "Round_" + key + "_" + str(idx)
	var colors: Dictionary = root.get_meta("paints")
	for i in mesh.get_surface_count():
		body.set_surface_override_material(i, colors[mesh.surface_get_name(i)])
	# Keep the parent at unit scale; callers can overwrite its whole transform.
	var pivot := Node3D.new()
	pivot.name = "XBPodRound"
	pivot.add_child(body)
	body.scale = Vector3.ONE * _scale(root)
	return pivot

func _layout(root: Node3D, key: String) -> Dictionary:
	if layouts.has(key):
		return layouts[key]
	var info: Dictionary = data[key]
	var layout := {}
	for part in info.slots:
		var target := root.get_node_or_null("Container/" + str(part)) as MeshInstance3D
		if not target:
			return {}
		var arrays := target.mesh.surface_get_arrays(0)
		var map := Marshalls.base64_to_raw(info.slots[part])
		if map.size()*3 != arrays[Mesh.ARRAY_VERTEX].size():
			return {}
		# Pack each set of vertex indices once. The original mesh is shared with
		# the opposite pod, hangar and wingmen and must never be changed in place.
		var cells := []
		for i in info.points.size():
			cells.append(PackedInt32Array())
		for tri in map.size():
			var cell: int = map[tri]
			for corner in 3:
				cells[cell].append(tri*3+corner)
		# Per type and part. Only immutable geometry is shared. Shoulder._piece
		# keeps the colour on the individual MeshInstance3D.material_override.
		layout[part] = [target.mesh, arrays, cells, {}]
	layouts[key] = layout
	return layout

func launch(root: Node3D, idx: int) -> void:
	if is_instance_valid(root) and root.get_meta("pod","")=="r77":
		R77.update(root,root.get_meta("aperture",0.)>.99,idx+1)
		return
	if is_instance_valid(root) and root.get_meta("pod","")=="bmpt54":return
	if idx < 0 or idx >= count(root):
		return
	var spent: int = root.get_meta(STATE, 0)
	var prefix:=(1 << (idx+1))-1
	if (spent & prefix) == prefix:
		return
	var layout := _layout(root, root.get_meta("pod"))
	if layout.is_empty():
		return
	spent |= prefix
	root.set_meta(STATE, spent)
	for part in layout:
		var target := root.get_node("Container/" + str(part)) as MeshInstance3D
		var piece: Array = layout[part]
		var variants: Dictionary = piece[3]
		if variants.has(spent):
			target.mesh = variants[spent]
			continue
		var cells: Array = piece[2]
		var indices := PackedInt32Array()
		for i in cells.size():
			if (spent & (1 << i)) == 0:
				indices.append_array(cells[i])
		if indices.is_empty():
			target.hide()
		else:
			var arrays: Array = piece[1].duplicate()
			arrays[Mesh.ARRAY_INDEX] = indices
			var remaining := ArrayMesh.new()
			remaining.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if variants.size() >= RETAINED_STATES:
				variants.erase(variants.keys()[0])
			variants[spent] = remaining
			target.mesh = remaining

func reset(root: Node3D) -> void:
	if not is_instance_valid(root) or not root.has_meta(STATE):
		return
	var layout: Dictionary = layouts.get(root.get_meta("pod"), {})
	for part in layout:
		var target := root.get_node_or_null("Container/" + str(part)) as MeshInstance3D
		if target:
			target.mesh = layout[part][0]
			target.show()
	root.remove_meta(STATE)
