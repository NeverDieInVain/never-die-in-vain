extends SceneTree
## The iso base checked over (2026-10-30, "general passes for quality and bug fixing across the base"): every E point and
## chair reachable on foot from the spawn, and the furniture in each room not standing in itself. Run windowed (the
## lobby needs its viewport): godot --path . --position 1900,600 -s tools/_dbg/base_audit.gd -- x
var L: Node
var _t := 0


func _process(_d: float) -> bool:
	_t += 1
	if _t == 2:  # (after the autoloads are in)
		L = (load("res://scenes/chibi_lobby.tscn") as PackedScene).instantiate()
		root.add_child(L)
	if _t == 90:
		_audit()
		return true
	return false


func _reach(p: Vector3, fp: Rect2, reach: float, from: Vector2i) -> String:
	var nav: AStarGrid2D = L._nav
	var best := INF
	for x in nav.region.size.x:
		for y in nav.region.size.y:
			if nav.is_point_solid(Vector2i(x, y)):
				continue
			var q: Vector2 = L._nav_o + (Vector2(x, y) + Vector2(0.5, 0.5)) * L.NAV_CELL
			var d := q.distance_to(q.clamp(fp.position, fp.end)) if fp.size != Vector2.ZERO else q.distance_to(Vector2(p.x, p.z))
			if d < reach and L._room_at(Vector3(q.x, 0, q.y)) == L._room_at(p if fp.size == Vector2.ZERO else Vector3(fp.get_center().x, 0, fp.get_center().y)):
				if not nav.get_id_path(from, Vector2i(x, y)).is_empty():
					return ""
				best = minf(best, d)
	return "no open floor within reach" if best == INF else "cut off from the spawn"


func _audit() -> void:
	var her: Node3D = L.her
	var from: Vector2i = L._cell(her.position)
	var bad := 0
	for u in L._uses:
		var why := _reach(u[0], u[3], L.USE_REACH, from)
		if why != "":
			bad += 1
			print("AUDIT use %s in %s at %s: %s" % [u[1], (u[2] as IsoRoom).data["name"], u[0], why])
	for s in L._seats:
		var why := _reach(s[0], Rect2(), L.SIT_REACH + 0.3, from)
		if why != "":
			bad += 1
			print("AUDIT seat in %s at %s: %s" % [(s[2] as IsoRoom).data["name"] if s.size() > 2 and s[2] is IsoRoom else "?", s[0], why])
	# the furniture standing in itself: two props' footprints overlapping by more than a hand
	for ir: IsoRoom in L.rooms:
		var fps := []
		for n in ir.props:
			if not n.visible:
				continue
			var bb := AABB()
			var first := true
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				var b := mi.global_transform * mi.get_aabb()
				bb = b if first else bb.merge(b)
				first = false
			if not first and bb.size.y > 0.12:
				fps.append([n.name, Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z), bb.size.y])
		for i in fps.size():
			for j in range(i + 1, fps.size()):
				var a: Rect2 = fps[i][1]
				var b: Rect2 = fps[j][1]
				var o := a.intersection(b)
				if o.size.x > 0.12 and o.size.y > 0.12:
					print("AUDIT overlap in %s: %s / %s (%.2f x %.2f m)" % [ir.data["name"], fps[i][0], fps[j][0], o.size.x, o.size.y])
	print("AUDIT done: %d uses, %d seats, %d unreachable" % [L._uses.size(), L._seats.size(), bad])
