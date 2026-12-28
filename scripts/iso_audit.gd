class_name IsoAudit
extends Node
## THE ISO BASE'S CLIPPING AUDIT (the Developer 2026-11-30: "when two rectangle textures are overlaid anywhere, there is Z
## clipping and its pretty endemic, everything needs checking for it"): --iso-audit=<out.json> (with --see-all, headless):
## once the base is built, every drawn surface (meshes, decals, signs, labels) is cut into its flat patches, and every
## pair of patches that face the same way, lie within GAP m of one plane and cover the same ground by AREA m2 or more is
## written out: the two things, the room, where, how far apart, how much they share. Then quits. Reads only.

const GAP := 0.03  # m: nearer than this and facing the same way: they can flicker under the far ortho camera
const AREA := 0.01  # m2 shared
const PATCH := 0.01  # m2: a flat patch smaller than this isn't looked at (a model's curved skin)
var lobby: Node
var out := ""


func _init(l: Node, path: String) -> void:
	lobby = l
	out = path


func _ready() -> void:
	await get_tree().create_timer(3.0).timeout
	if out.begins_with("walk:"):
		await _walk(out.substr(5))
		return
	if out.ends_with("/"):
		await _shots()
		return
	for ir: IsoRoom in lobby.rooms:  # (the hangar: the TSF against its gantry, in metres)
		for c in ir.get_children():
			if c is MechModel or c.scene_file_path.get_file().begins_with("gantry"):
				var bb := AABB()
				var first := true
				for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
					if mi.mesh == null or not mi.visible:
						continue
					var b: AABB = mi.global_transform * mi.mesh.get_aabb()
					bb = b if first else bb.merge(b)
					first = false
				print("ISOAUDIT size %s: at %s, %.2f wide (x) %.2f deep (z) %.2f tall, top at %.2f" % ["TSF" if c is MechModel else "gantry", c.position, bb.size.x, bb.size.z, bb.size.y, bb.end.y])
				print("ISOAUDIT   its box about its place: x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f" % [bb.position.x - c.global_position.x, bb.end.x - c.global_position.x, bb.position.y, bb.end.y, bb.position.z - c.global_position.z, bb.end.z - c.global_position.z])
				if c is MechModel:  # (its slices: how wide and deep it is at each 0.5 m of height, for a gantry built round it)
					var sl := {}
					for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
						if mi.mesh == null or not mi.is_visible_in_tree():
							continue
						var f := mi.mesh.get_faces()
						for i in range(0, f.size(), 7):
							var w: Vector3 = mi.global_transform * f[i] - c.global_position
							var k := int(floor(w.y / 0.5))
							if not sl.has(k):
								sl[k] = [w.x, w.x, w.z, w.z]
							var q: Array = sl[k]
							sl[k] = [minf(q[0], w.x), maxf(q[1], w.x), minf(q[2], w.z), maxf(q[3], w.z)]
					var ks := sl.keys()
					ks.sort()
					for k in ks:
						print("ISOAUDIT   y %.1f: x %.2f..%.2f  z %.2f..%.2f" % [k * 0.5, sl[k][0], sl[k][1], sl[k][2], sl[k][3]])
	var patches: Array = []
	var geos := 0
	for g in lobby.find_children("*", "GeometryInstance3D", true, false):
		var faces := PackedVector3Array()
		if "/TwinDoor/" in String(g.get_path()):
			continue  # (a doorway's second door, never drawn: IsoRoom.hide_door)
		if not (g as Node3D).is_visible_in_tree() and not "/SeatedOnly/" in String(g.get_path()):
			continue  # (hidden: the TSF's damage smoke and sparks, four quads in one place, shown only when hurt; a seated
			# view's wall is hidden too but is seen once she sits: kept in)
		if g is MeshInstance3D and g.mesh != null:
			faces = g.mesh.get_faces()
		elif g is SpriteBase3D or g is Label3D:
			var tm: TriangleMesh = g.generate_triangle_mesh()
			if tm != null:
				faces = tm.get_faces()
		if faces.is_empty():
			continue
		geos += 1
		var xf: Transform3D = g.global_transform
		var by := {}
		for i in range(0, faces.size(), 3):
			var a := xf * faces[i]
			var b := xf * faces[i + 1]
			var c := xf * faces[i + 2]
			var cr := (b - a).cross(c - a)
			var ar := cr.length() * 0.5
			if ar < 1e-6:
				continue
			var n := cr / (ar * 2.0)
			var d := n.dot(a)
			var key := Vector4i(roundi(n.x * 25.0), roundi(n.y * 25.0), roundi(n.z * 25.0), roundi(d * 100.0))
			if not by.has(key):
				by[key] = {"n": Vector3.ZERO, "d": 0.0, "area": 0.0, "tris": [], "g": g}
			var p: Dictionary = by[key]
			p["n"] += n * ar
			p["d"] += d * ar
			p["area"] += ar
			(p["tris"] as Array).append([a, b, c])
		for key in by:
			var p: Dictionary = by[key]
			if float(p["area"]) < PATCH:
				continue
			p["d"] = float(p["d"]) / float(p["area"])
			p["n"] = (p["n"] as Vector3).normalized()
			var bb := AABB((p["tris"][0] as Array)[0], Vector3.ZERO)
			for t in p["tris"]:
				for v in t:
					bb = bb.expand(v)
			p["bb"] = bb.grow(GAP)
			p["i"] = patches.size()
			patches.append(p)
	# pairs, by a 2 m grid
	var grid := {}
	for p in patches:
		var bb: AABB = p["bb"]
		for x in range(floori(bb.position.x / 2.0), floori(bb.end.x / 2.0) + 1):
			for y in range(floori(bb.position.y / 2.0), floori(bb.end.y / 2.0) + 1):
				for z in range(floori(bb.position.z / 2.0), floori(bb.end.z / 2.0) + 1):
					var k := Vector3i(x, y, z)
					if not grid.has(k):
						grid[k] = []
					(grid[k] as Array).append(p)
	var done := {}
	var found: Array = []
	for k in grid:
		var cell: Array = grid[k]
		for i in cell.size():
			var A: Dictionary = cell[i]
			for j in range(i + 1, cell.size()):
				var B: Dictionary = cell[j]
				if A["g"] == B["g"] and absf(float(A["d"]) - float(B["d"])) < 0.0005:
					continue
				var pk := Vector2i(mini(A["i"], B["i"]), maxi(A["i"], B["i"]))
				if done.has(pk):
					continue
				done[pk] = true
				var na: Vector3 = A["n"]
				if na.dot(B["n"]) < 0.995 or not (A["bb"] as AABB).intersects(B["bb"]):
					continue
				var tb: Array = B["tris"]
				var ta: Array = A["tris"]
				var cb := Vector3.ZERO
				for t in tb:
					cb += (t[0] + t[1] + t[2]) / 3.0
				cb /= float(tb.size())
				var gap := absf(na.dot(cb) - float(A["d"]))
				if gap > GAP or ta.size() * tb.size() > 400000:
					continue
				var u := na.cross(Vector3.UP if absf(na.y) < 0.9 else Vector3.RIGHT).normalized()
				var v := na.cross(u)
				var share := 0.0
				var at := Vector3.ZERO
				var pb: Array = []
				for t in tb:
					var q := PackedVector2Array([Vector2(u.dot(t[0]), v.dot(t[0])), Vector2(u.dot(t[1]), v.dot(t[1])), Vector2(u.dot(t[2]), v.dot(t[2]))])
					pb.append([q, Rect2(q[0], Vector2.ZERO).expand(q[1]).expand(q[2])])
				for t in ta:
					var q := PackedVector2Array([Vector2(u.dot(t[0]), v.dot(t[0])), Vector2(u.dot(t[1]), v.dot(t[1])), Vector2(u.dot(t[2]), v.dot(t[2]))])
					var r := Rect2(q[0], Vector2.ZERO).expand(q[1]).expand(q[2])
					for e in pb:
						if not r.intersects(e[1]):
							continue
						for poly in Geometry2D.intersect_polygons(q, e[0]):
							var s := 0.0
							var c2 := Vector2.ZERO
							for m in poly.size():
								s += poly[m].cross(poly[(m + 1) % poly.size()])
								c2 += poly[m]
							s = absf(s) * 0.5
							c2 /= float(poly.size())
							share += s
							at += (u * c2.x + v * c2.y + na * float(A["d"])) * s
				if share < AREA:
					continue
				at /= share
				found.append({"a": _who(A["g"]), "b": _who(B["g"]), "room": _room(A["g"]), "room_b": _room(B["g"]),
					"at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "n": [snappedf(na.x, 0.01), snappedf(na.y, 0.01), snappedf(na.z, 0.01)],
					"gap_mm": snappedf(gap * 1000.0, 0.1), "area": snappedf(share, 0.001), "same": A["g"] == B["g"],
					"vis": [(A["g"] as Node3D).is_visible_in_tree(), (B["g"] as Node3D).is_visible_in_tree()], "mat": [_mat(A["g"]), _mat(B["g"])]})
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"geos": geos, "patches": patches.size(), "found": found}, " "))
	f.close()
	print("ISOAUDIT geos %d patches %d found %d -> %s" % [geos, patches.size(), found.size(), out])
	get_tree().quit()


## What it is: the kit piece / prop's file (its instanced scene), its own name, its class and its texture.
func _who(g: Node) -> String:
	var n := g
	var src := ""
	while n != null and n != lobby and not (n is IsoRoom):
		if n.scene_file_path != "" and src == "":
			src = n.scene_file_path.get_file().get_basename()
		n = n.get_parent()
	var tex := ""
	if g is MeshInstance3D:
		var m := (g as MeshInstance3D).material_override as StandardMaterial3D
		if m != null and m.albedo_texture != null:
			tex = m.albedo_texture.resource_path.get_file()
	return "%s|%s|%s|%s" % [src, (String(g.get_parent().name) + "/" if String(g.name).begins_with("@") else "") + String(g.name), g.get_class(), tex]


func _room(g: Node) -> String:
	var n := g
	while n != null and n != lobby:
		if n is IsoRoom:
			return String((n as IsoRoom).data.get("name", n.name))
		n = n.get_parent()
	return "(lobby)"


func _mat(g: Node) -> String:
	var m: Material = null
	if g is MeshInstance3D:
		m = (g as MeshInstance3D).get_active_material(0)
	elif g is GeometryInstance3D:
		m = (g as GeometryInstance3D).material_override
	var sm := m as BaseMaterial3D
	if sm == null:
		return "?" if m == null else m.get_class()
	return "t%d p%d%s" % [sm.transparency, sm.render_priority, " nodepth" if sm.no_depth_test else ""]


## --iso-audit=<dir>/ (windowed): every room of the base tiled in close-ups (ZOOM m of floor a picture's height, a spot
## every STEP m), <dir>/<room>_<n>.png, for the look-over of textures and models. Then quits.
const ZOOM := 6.5
const STEP := 5.0


func _shots() -> void:
	lobby.hint.visible = false
	for ir: IsoRoom in lobby.rooms:
		var nm := String(ir.data.get("name", ir.name))
		if nm.begins_with("bedroom") and not nm in ["bedroom1", "bedroom6"]:
			continue
		var sz: Array = ir.data["size"]
		var zf := float(ir.data.get("zoom", 3.2)) / 3.2
		var nx := maxi(1, ceili(float(sz[0]) / STEP))
		var nz := maxi(1, ceili(float(sz[1]) / STEP))
		var i := 0
		for ix in nx:
			for iz in nz:
				lobby.her.position = ir.position + Vector3((ix + 0.5) * float(sz[0]) / nx, 0.0, (iz + 0.5) * float(sz[1]) / nz)
				lobby._zoom_user = ZOOM / zf
				await get_tree().create_timer(1.8).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s%s_%d.png" % [out, nm, i])
				i += 1
	print("ISOAUDIT shots done")
	get_tree().quit()


## --iso-audit=walk:<dir> (windowed): THE WALK-ROUND. She is walked, not put: from where she stands to every room of
## the base in turn by the lobby's own routes (nav_path), a step a frame at RUN m/s, each step tried against the floor
## (_walkable) and the furniture (_blocked) as her own walking is; a step refused is counted and she is carried on along
## the route. A picture as she arrives in each room, <dir>/walk_<n>_<room>.png. WALK lines: the room, the metres walked,
## the steps refused, whether she got there. Then quits.
const RUN := 4.0


func _walk(dir: String) -> void:
	lobby.hint.visible = false
	lobby._zoom_user = 7.0
	var total := 0.0
	var refused_all := 0
	var short := 0
	var n := 0
	for ir: IsoRoom in lobby.rooms:
		var nm := String(ir.data.get("name", ir.name))
		var sp: Array = ir.data.get("spawn", [float(ir.data["size"][0]) * 0.5, float(ir.data["size"][1]) * 0.5])
		var goal: Vector3 = lobby.open_spot(ir.position + Vector3(float(sp[0]), 0.0, float(sp[1])))
		var route: Array = lobby.nav_path(lobby.her.position, goal)
		var walked := 0.0
		var refused := 0
		for wp in route:
			var to: Vector3 = wp
			while Vector2(to.x - lobby.her.position.x, to.z - lobby.her.position.z).length() > 0.05:
				var d := Vector3(to.x - lobby.her.position.x, 0.0, to.z - lobby.her.position.z)
				var step := d.normalized() * minf(RUN * get_process_delta_time(), d.length())
				var nxt: Vector3 = lobby.her.position + step
				if not lobby._walkable(nxt) or lobby._blocked(lobby.her.position, nxt):
					refused += 1
				lobby.her.position = nxt
				lobby.her.rotation.y = atan2(step.x, step.z)
				walked += step.length()
				await get_tree().process_frame
		var got := Vector2(goal.x - lobby.her.position.x, goal.z - lobby.her.position.z).length() < 0.8
		var here = lobby.room_of(lobby.her.position)
		if not got:
			short += 1
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/walk_%02d_%s.png" % [dir, n, nm])
		print("WALK %s: %.1f m, %d steps refused, %s (now in %s)" % [nm, walked, refused, "arrived" if got else "NOT THERE", String(here.data["name"]) if here != null else "?"])
		total += walked
		refused_all += refused
		n += 1
	print("WALK done: %d rooms, %.0f m, %d steps refused, %d rooms not reached" % [n, total, refused_all, short])
	get_tree().quit()
