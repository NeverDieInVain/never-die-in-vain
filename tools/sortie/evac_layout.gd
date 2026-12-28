extends SceneTree
## REFUGEE EXTRACTION's towns on their real ground (scripts/evac_paths.gd, docs/sortie_modules.md):
## for every town in the zone role tables' "evac" blocks, the plan Evac.setup makes (the square, the
## convoy queue on the road out, the roads out round the buildings, the crowds' walks from each
## district) drawn top-down to a PNG over the props (building footprints dark red, trees green,
## streets tan, water blue; grey crosses: the authored points it moved), and every path checked
## against the footprints and the trees. With --old, the authored layout's straight lines are
## checked too (the before). Prints EVAC LAYOUT <town>: PASS / FAIL.
##   godot --headless --audio-driver Dummy --path . -s tools/sortie/evac_layout.gd -- --out=C:/tmp/evac [--zone=coast] [--town=port] [--old]

const MPP := 1.4  # metres a pixel
var EP  # scripts/evac_paths.gd (loaded at run time: the autoloads it uses aren't there when a -s script compiles)

var out_dir := "user://evac_layout"
var only_zone := ""
var only_town := ""
var old := false
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--zone="):
			only_zone = a.substr(7)
		elif a.begins_with("--town="):
			only_town = a.substr(7)
		elif a == "--old":
			old = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	EP = load("res://scripts/evac_paths.gd")
	for zone in ["kitayama", "coast"]:
		if only_zone != "" and zone != only_zone:
			continue
		_zone(zone)
	print("EVAC LAYOUT %s (%d towns failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit()


func _zone(zone: String) -> void:
	var T = root.get_node("Terrain")
	T.set_zone(zone)
	var props = load("res://scripts/props.gd").new()
	props._ready()  # (built now, not in the tree: a -s script's nodes only enter it on the first frame)
	var rt = JSON.parse_string(FileAccess.get_file_as_string("res://data/sorties/zones/%s.json" % zone))
	var ev: Dictionary = rt.get("evac", {}) if rt is Dictionary else {}
	for key in ev:
		if only_town != "" and key != only_town:
			continue
		_town(zone, String(key), ev[key], props)
	props.free()


func _town(zone: String, key: String, town: Dictionary, props) -> void:
	var t0 := Time.get_ticks_msec()
	var ep = load("res://scripts/evac_paths.gd").new()
	var c := Vector2(float(town["c"][0]), float(town["c"][1]))
	ep.build(props, c, load("res://scripts/evac.gd").plan_half(town))
	var lay: Dictionary = ep.plan(town, 11, 3)
	var ms := Time.get_ticks_msec() - t0
	var probs := []
	var report := []
	for rn in lay["routes"]:
		var where := []
		var bad: float = ep.crossings(lay["routes"][rn], true, where)
		report.append("route %s %.0f m (%d pts) %.0f m blocked%s" % [rn, _len(lay["routes"][rn]), (lay["routes"][rn] as PackedVector2Array).size(), bad,
			(" at " + ", ".join(where.map(func(q): return "(%.0f, %.0f)" % [q.x, q.y]))) if not where.is_empty() else ""])
		if bad > 6.0:
			probs.append("route %s crosses %.0f m of buildings / trees" % [rn, bad])
	var walks := []
	var wbad := 0.0
	for d in lay["districts"]:
		var pl: PackedVector2Array = ep.walk_path(d, lay["muster"])
		walks.append(pl)
		wbad += ep.crossings(pl, false)
	var tpl: PackedVector2Array = ep.walk_path(lay["trapped"], lay["muster"])
	walks.append(tpl)
	wbad += ep.crossings(tpl, false)
	report.append("crowd walks %.0f m blocked" % wbad)
	if wbad > 6.0:
		probs.append("crowd walks cross %.0f m of buildings" % wbad)
	var qbad := 0
	for row in lay["queue"]:
		for e in row:
			if not ep.spot_clear(e[0], 3.0):
				qbad += 1
	report.append("queue %d vehicles, %d on blocked ground" % [11 * 3, qbad])
	if qbad > 0:
		probs.append("%d queued vehicles on blocked ground" % qbad)
	var mcl: float = ep.clearance(lay["muster"], false)
	report.append("square: %.0f m open (+%.1f wall clearance), moved %.0f m" % [mcl, EP.WALK_CLEAR, (lay["muster"] as Vector2).distance_to(Vector2(float(town["muster"][0]), float(town["muster"][1])))])
	if mcl < EP.MUSTER_CLEAR - 0.1:
		probs.append("the square is only %.0f m open" % mcl)
	if not ep.spot_clear(lay["ammo"], 5.0):
		probs.append("the ammunition truck on blocked ground")
	if old:
		# The authored layout's lines (the before): straight legs, crowds via a mid point, rows behind the lot.
		var ob := 0.0
		for rn in town["routes"]:
			var pl := PackedVector2Array()
			for q in town["routes"][rn]:
				pl.append(Vector2(float(q[0]), float(q[1])))
			ob += ep.crossings(pl, true)
		var ow := 0.0
		var mu := Vector2(float(town["muster"][0]), float(town["muster"][1]))
		for q in town["districts"]:
			var d := Vector2(float(q[0]), float(q[1]))
			ow += ep.crossings(PackedVector2Array([d, d.lerp(mu, 0.5), mu]), false)
		var lot := Vector2(float(town["lot"][0]), float(town["lot"][1]))
		var m0 := Vector2(float(town["routes"]["main"][1][0]), float(town["routes"]["main"][1][1]))
		var dir := (m0 - lot).normalized()
		var right := Vector2(-dir.y, dir.x)
		var oq := 0
		for i in 11:
			for j in 3:
				if not ep.spot_clear(lot - dir * (15.0 * i + 12.0) + right * (j - 1) * 9.0, 3.0):
					oq += 1
		report.append("BEFORE (authored): routes %.0f m blocked, crowd lines %.0f m blocked, %d of 33 queued vehicles on blocked ground, square %.0f m open" % [ob, ow, oq, ep.clearance(mu, false)])
	var png := "%s/evac_%s_%s.png" % [out_dir, zone, key]
	_draw(ep, town, lay, walks, props, png)
	print("EVAC LAYOUT %s (%s %s): %s; grids %d ms (%d x %d cells)%s" % [String(town.get("name", key)), zone, key, "PASS" if probs.is_empty() else "FAIL", ms, ep.n, ep.n,
		("  -- " + "; ".join(probs)) if not probs.is_empty() else ""])
	for r in report:
		print("    " + r)
	print("    -> %s" % png)
	if not probs.is_empty():
		fails += 1


func _len(pl: PackedVector2Array) -> float:
	var l := 0.0
	for i in pl.size() - 1:
		l += pl[i].distance_to(pl[i + 1])
	return l


# --- the picture ---

var img: Image
var o := Vector2.ZERO
var W := 0


func _px(p: Vector2) -> Vector2i:
	return Vector2i(int((p.x - o.x) / MPP), int((p.y - o.y) / MPP))


func _dot(p: Vector2, r: int, col: Color) -> void:
	var q := _px(p)
	for y in range(q.y - r, q.y + r + 1):
		for x in range(q.x - r, q.x + r + 1):
			if x >= 0 and y >= 0 and x < W and y < W:
				img.set_pixel(x, y, col)


func _line(a: Vector2, b: Vector2, r: int, col: Color) -> void:
	var steps := maxi(1, ceili(a.distance_to(b) / (MPP * 0.7)))
	for s in steps + 1:
		_dot(a.lerp(b, float(s) / steps), r, col)


func _poly(pl: PackedVector2Array, r: int, col: Color) -> void:
	for i in pl.size() - 1:
		_line(pl[i], pl[i + 1], r, col)


func _ring(c: Vector2, rad: float, col: Color) -> void:
	for k in 96:
		_line(c + Vector2(cos(TAU * k / 96), sin(TAU * k / 96)) * rad, c + Vector2(cos(TAU * (k + 1) / 96), sin(TAU * (k + 1) / 96)) * rad, 0, col)


func _cross(p: Vector2, col: Color) -> void:
	_line(p + Vector2(-6, -6), p + Vector2(6, 6), 0, col)
	_line(p + Vector2(-6, 6), p + Vector2(6, -6), 0, col)


func _draw(ep, town: Dictionary, lay: Dictionary, walks: Array, props, path: String) -> void:
	var Terrain = root.get_node("Terrain")
	o = ep.origin
	W = int(ep.n * EP.CELL / MPP)
	img = Image.create(W, W, false, Image.FORMAT_RGB8)
	# Ground: a hillshade, water blue, streets tan, the walk grid's clearance faintly red.
	for y in W:
		for x in W:
			var p := o + Vector2((x + 0.5) * MPP, (y + 0.5) * MPP)
			var h: float = Terrain.height(p.x, p.y)
			var hx: float = Terrain.height(p.x + 3.0, p.y) - h
			var shade := clampf(0.55 - hx * 0.08 + (h - 20.0) * 0.002, 0.25, 0.8)
			var col := Color(shade * 0.85, shade, shade * 0.75)
			if Terrain.water_depth(p.x, p.y) > 0.3 or Terrain.zone_at(p.x, p.y).b > 0.3:
				col = Color(0.15, 0.3, 0.55)
			if ep.on_road(p):
				col = Color(0.72, 0.66, 0.52)
			if ep.blocked(p, false):
				col = col.lerp(Color(0.6, 0.25, 0.25), 0.35)
			elif ep.blocked(p, true):
				col = col.lerp(Color(0.6, 0.45, 0.3), 0.18)
			img.set_pixel(x, y, col)
	# Footprints (dark red), trees (green).
	var lo := o
	var hi := o + Vector2(W * MPP, W * MPP)
	for id in props.tree_solids.size():
		if props.broken[id] != 0:
			continue
		var box: AABB = props.tree_solids[id]
		var ctr := box.get_center()
		if ctr.x < lo.x - 30 or ctr.z < lo.y - 30 or ctr.x > hi.x + 30 or ctr.z > hi.y + 30:
			continue
		if props.prop_hx[id] > 0.0:
			var hx2: float = props.prop_hx[id]
			var hz2: float = props.prop_hz[id]
			var a: float = props.prop_yaw[id]
			var e := maxf(hx2, hz2) * 1.42
			var q0 := _px(Vector2(ctr.x - e, ctr.z - e))
			var q1 := _px(Vector2(ctr.x + e, ctr.z + e))
			for y in range(maxi(q0.y, 0), mini(q1.y, W - 1) + 1):
				for x in range(maxi(q0.x, 0), mini(q1.x, W - 1) + 1):
					var p := o + Vector2((x + 0.5) * MPP, (y + 0.5) * MPP)
					var rx := p.x - ctr.x
					var rz := p.y - ctr.z
					if absf(rx * cos(a) - rz * sin(a)) <= hx2 and absf(rx * sin(a) + rz * cos(a)) <= hz2:
						img.set_pixel(x, y, Color(0.45, 0.06, 0.05))
		else:
			_dot(Vector2(ctr.x, ctr.z), 1, Color(0.1, 0.4, 0.12))
	# The authored points it moved (grey crosses).
	for k in ["muster", "lot", "trapped"]:
		if town.has(k):
			_cross(Vector2(float(town[k][0]), float(town[k][1])), Color(0.5, 0.5, 0.5))
	for q in town.get("districts", []):
		_cross(Vector2(float(q[0]), float(q[1])), Color(0.5, 0.5, 0.5))
	# The routes out (alt orange, main cyan), the crowds' walks (magenta), the queue (yellow).
	if lay["routes"].has("alt"):
		_poly(lay["routes"]["alt"], 1, Color(1.0, 0.55, 0.1))
	_poly(lay["routes"]["main"], 1, Color(0.2, 0.9, 1.0))
	for pl in walks:
		_poly(pl, 0, Color(1.0, 0.3, 0.9))
	for d in lay["districts"]:
		_dot(d, 3, Color(1.0, 0.3, 0.9))
	_dot(lay["trapped"], 3, Color(1.0, 0.6, 0.8))
	for row in lay["queue"]:
		for e in row:
			var p: Vector2 = e[0]
			var dir: Vector2 = e[1]
			_line(p - dir * 5.5, p + dir * 5.5, 1, Color(1.0, 0.9, 0.2))
	_ring(lay["muster"], EP.MUSTER_CLEAR + EP.WALK_CLEAR, Color(1, 1, 1))
	_dot(lay["muster"], 2, Color(1, 1, 1))
	_dot(lay["lot"], 3, Color(1.0, 0.9, 0.2))
	if ep.inside(lay["ammo"]):
		_dot(lay["ammo"], 4, Color(0.2, 1.0, 0.3))
	for a in town.get("army", []):
		_dot(Vector2(float(a["at"][0]), float(a["at"][1])), 4, Color(0.3, 0.4, 1.0))
	img.save_png(path)
