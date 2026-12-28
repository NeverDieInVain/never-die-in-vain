class_name TsfParts
## --tsf-parts (a test flag; the few-part distant body, 2026-12-15, docs/native_pose_plan.md): what a posed TSF is made of.
## Every Node3D under each machine is noted at its first pose; at each pose after, the ones whose own transform changed are
## marked as moving. The report (with the pose census's, at the run's end) says how many parts a machine has, how many of them
## move and how many are fixed bits hung on a moving one, by kind, and lists one machine joint by joint.

static var on := "--tsf-parts" in OS.get_cmdline_user_args()
static var _seen := {}  # MechModel id -> [nodes, their transforms, moved flags, poses, the model's name, lite poses]


## --tsf-pad=N (a test): N extra fixed parts (half empties, half small meshes) hung on every machine's chest, in the tree and
## out of it by turns every PAD_FRAMES frames, the model's time and the frame's kept apart for the two: what a part costs.
const PAD_FRAMES := 120
static var pad := int(_arg("--tsf-pad="))
static var _pad_ph := -1
static var _park: Node3D = null
static var _pad_t0 := 0
static var _pad_mark := [0, 0, 0, 0]  # at the turn's start: prof_usec, poses, ticks usec, frame
static var _pad_acc := [[0, 0, 0, 0], [0, 0, 0, 0]]  # [out, in]: model usec, poses, wall usec, frames


static func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k):
			return a.get_slice("=", 1)
	return "0"


static func _pad_tick(m: MechModel) -> void:
	var f := Engine.get_process_frames()
	var ph := (f / PAD_FRAMES) % 2
	if ph != _pad_ph:
		var now := [0, 0, Time.get_ticks_usec(), f]
		if _pad_ph >= 0 and f > 1800:
			for k in [2, 3]:
				_pad_acc[_pad_ph][k] += now[k] - _pad_mark[k]
		_pad_mark = now
		_pad_ph = ph
	if not m.has_meta(&"tsf_pad"):
		var root := Node3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.1, 0.1)
		for i in pad:
			if i % 2 == 0:
				root.add_child(Node3D.new())
			else:
				var mi := MeshInstance3D.new()
				mi.mesh = bm
				root.add_child(mi)
		m.set_meta(&"tsf_pad", root)
	var r: Node3D = m.get_meta(&"tsf_pad")
	if _park == null:
		_park = Node3D.new()  # (out of the machine but in the tree: nothing that walks a machine's parts finds them out of it)
		m.get_tree().root.add_child(_park)
	var want: Node = m.torso if ph == 1 else _park
	if r.get_parent() != want:
		if r.get_parent():
			r.get_parent().remove_child(r)
		want.add_child(r)
	_pad_t0 = Time.get_ticks_usec()


static func after() -> void:
	if _pad_ph >= 0 and Engine.get_process_frames() > 1800:
		_pad_acc[_pad_ph][0] += Time.get_ticks_usec() - _pad_t0
		_pad_acc[_pad_ph][1] += 1


static func tick(m: MechModel) -> void:
	if pad > 0:
		_pad_tick(m)
		return
	var id := m.get_instance_id()
	if not _seen.has(id):
		var nodes: Array[Node3D] = []
		_gather(m, nodes)
		var xf: Array[Transform3D] = []
		var mv := PackedByteArray()
		for n in nodes:
			xf.append(n.transform)
			mv.append(0)
		_seen[id] = [nodes, xf, mv, 0, String(m.name), 0, m]
		return
	var r: Array = _seen[id]
	var nodes: Array[Node3D] = r[0]
	var xf: Array[Transform3D] = r[1]
	var mv: PackedByteArray = r[2]
	for i in nodes.size():
		if mv[i] == 0 and is_instance_valid(nodes[i]) and not nodes[i].transform.is_equal_approx(xf[i]):
			mv[i] = 1
	r[2] = mv
	r[3] += 1
	if m._lite or m._crude:
		r[5] += 1


static func _gather(n: Node, out: Array[Node3D]) -> void:
	for c in n.get_children():
		if c is Node3D:
			out.append(c)
		_gather(c, out)


static func _kind(n: Node3D) -> String:
	if n is MeshInstance3D:
		return "mesh"
	if n is GPUParticles3D or n is CPUParticles3D:
		return "particles"
	if n is Light3D:
		return "light"
	if n is VisualInstance3D:
		return n.get_class()
	return "empty"


static func report() -> void:
	if pad > 0:
		for k in 2:
			var r: Array = _pad_acc[k]
			print("TSFPAD %d extra parts %s: %d poses, the model's time %.1f us a pose (%.3f ms a frame), the whole frame %.3f ms, over %d frames" % [pad, "IN " if k == 1 else "OUT",
				r[1], r[0] / maxf(r[1], 1.0), r[0] / 1000.0 / maxf(r[3], 1.0), r[2] / 1000.0 / maxf(r[3], 1.0), r[3]])
		return
	if not on or _seen.is_empty():
		return
	var tot := {}  # label -> [sum, machines]
	var best = null
	for id in _seen:
		var r: Array = _seen[id]
		if int(r[3]) < 20 or not is_instance_valid(r[6]):
			continue
		var nodes: Array[Node3D] = r[0]
		var mv: PackedByteArray = r[2]
		var c := {"parts": nodes.size(), "moving": 0, "fixed mesh shown": 0, "fixed mesh hidden": 0, "fixed empty": 0, "fixed other": 0, "fixed, with a moving part under it": 0}
		var has_mv := {}  # node -> a moving part is under it
		for i in nodes.size():
			if mv[i] == 1 and is_instance_valid(nodes[i]):
				var p: Node = nodes[i].get_parent()
				while p != null and p != r[6]:
					has_mv[p] = true
					p = p.get_parent()
		for i in nodes.size():
			var n := nodes[i]
			if not is_instance_valid(n):
				continue
			if mv[i] == 1:
				c["moving"] += 1
			elif has_mv.has(n):
				c["fixed, with a moving part under it"] += 1
			else:
				var k := _kind(n)
				if k == "mesh":
					c["fixed mesh shown" if n.is_visible_in_tree() else "fixed mesh hidden"] += 1
				elif k == "empty":
					c["fixed empty"] += 1
				else:
					c["fixed other"] += 1
		for k in c:
			if not tot.has(k):
				tot[k] = 0
			tot[k] += int(c[k])
		tot["machines"] = int(tot.get("machines", 0)) + 1
		if best == null or int(r[3]) > int(best[3]):
			best = r
	if not tot.has("machines"):
		return
	var nm := float(tot["machines"])
	var line := "TSFPARTS %d machines, a machine:" % int(nm)
	for k in ["parts", "moving", "fixed, with a moving part under it", "fixed mesh shown", "fixed mesh hidden", "fixed empty", "fixed other"]:
		line += " %s %.1f |" % [k, tot[k] / nm]
	print(line)
	# One machine, joint by joint: each moving part and the fixed bits straight under it (to any depth, until the next moving part).
	var nodes: Array[Node3D] = best[0]
	var mv: PackedByteArray = best[2]
	var root: Node = best[6]
	var is_mv := {}
	for i in nodes.size():
		if mv[i] == 1:
			is_mv[nodes[i]] = true
	print("TSFPARTS one machine (%s, %d poses, %d of them lite or crude): moving part <- fixed under it: meshes shown / hidden / empties / other" % [best[4], best[3], best[5]])
	var owners: Array = [root]
	for i in nodes.size():
		if mv[i] == 1 and is_instance_valid(nodes[i]):
			owners.append(nodes[i])
	for o in owners:
		var cnt := [0, 0, 0, 0]
		_under(o, is_mv, cnt)
		print("TSFPARTS   %-46s %3d / %3d / %3d / %3d" % [str(root.get_path_to(o)).right(46), cnt[0], cnt[1], cnt[2], cnt[3]])
		if cnt[0] + cnt[2] > 20:  # the crowded one: each fixed bit under it
			_list(o, is_mv, 1)


static func _under(n: Node, is_mv: Dictionary, cnt: Array) -> void:
	for c in n.get_children():
		if is_mv.has(c):
			continue
		if c is Node3D:
			var k := _kind(c)
			if k == "mesh":
				cnt[0 if (c as Node3D).is_visible_in_tree() else 1] += 1
			elif k == "empty":
				cnt[2] += 1
			else:
				cnt[3] += 1
		_under(c, is_mv, cnt)


static func _list(n: Node, is_mv: Dictionary, depth: int) -> void:
	for c in n.get_children():
		if is_mv.has(c) or not c is Node3D:
			continue
		var d := ""
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var mat: Material = mi.material_override if mi.material_override else (mi.mesh.surface_get_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null)
			var tris := 0
			if mi.mesh:
				for si in mi.mesh.get_surface_count():
					tris += mi.mesh.surface_get_array_index_len(si) / 3 if mi.mesh is ArrayMesh else 0
			d = "mesh %s, %d surfaces, %d tris, material %s%s, range end %.0f, %s" % [mi.mesh.get_class() if mi.mesh else "none", mi.mesh.get_surface_count() if mi.mesh else 0, tris,
				mat.get_class() if mat else "none", (" " + str(mat.get_instance_id() % 100000)) if mat else "", mi.visibility_range_end, "shown" if mi.is_visible_in_tree() else "HIDDEN"]
		else:
			d = "empty%s" % ("" if (c as Node3D).is_visible_in_tree() else " HIDDEN")
		var scr = c.get_script()
		print("TSFPARTS   %s%s: %s%s%s" % ["    ".repeat(depth), c.name, d, (" script " + scr.resource_path.get_file()) if scr else "", (" groups " + str(c.get_groups())) if not c.get_groups().is_empty() else ""])
		_list(c, is_mv, depth + 1)

