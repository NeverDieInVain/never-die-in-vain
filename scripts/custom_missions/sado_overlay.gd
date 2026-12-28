extends RefCounted
## Placement guides from the same features and junctions as the playable map.
## Cached in world metres for the lifetime of one map editor.
var paths := []
var marks := []


func _init(data: Dictionary) -> void:
	for f in data.features:
		match f.type:
			"city":
				var city = Mods.read_json(f.plan)
				var outline := _points(f.outline)
				outline.append(outline[0])
				paths.append([outline, "outline"])
				for edge in city.edges:
					paths.append([_points([city.nodes[edge[0]],city.nodes[edge[1]]]),edge[2]])
				marks.append([Vector2(f.c[0],f.c[1]),f.name,90.0])
			"road":
				paths.append([Terrain.road_curve(f,70.0),f["class"]])
			"wall":
				paths.append([_points(f.pts),"wall"])
			"sado_terminal":
				var z: float = f.quay[1]
				paths.append([_points([[f.quay[0]-970,z],[f.quay[0]+970,z]]),"quay"])
				for x in f.piers:
					paths.append([_points([[x,z],[x,z-250]]),"quay"])
	for id in ["help_1","help_2","reserve_pad","recovery","extract_1","extract_2","extract_3"]:
		var w = data.waypoints[id]
		var zoom := 8.0 if id.begins_with("extract") else (38.0 if id.begins_with("help") else 22.0)
		marks.append([Vector2(w.x,w.z),w.name,zoom])


func _points(pairs: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p in pairs:
		line.append(Vector2(p[0],p[1]))
	return line


func draw_on(map, u: float, scale_m: float) -> void:
	var clip := Rect2(Vector2.ZERO,map.size).grow(2.0)
	for entry in paths:
		var kind: String = entry[1]
		if (kind == "street" and scale_m > 12) or (kind == "avenue" and scale_m > 32):
			continue
		var pts: PackedVector2Array = entry[0]
		if pts.size()==2:
			var a: Vector2 = map._px(pts[0])
			if not clip.has_point(a) and not Rect2(a,Vector2.ZERO).expand(map._px(pts[1])).intersects(clip,true):
				continue
		var line := PackedVector2Array()
		for pt in pts:
			line.append(map._px(pt))
		var color := Color(0.65,0.88,0.92,0.68)
		var width := 1.1
		match kind:
			"wall","quay":
				color = Color(1.0,0.73,0.32)
				width = 2.4
			"expressway":
				color = Color(0.18,0.94,0.97)
				width = 1.9
			"street","avenue":
				color.a = 0.40
		map.draw_polyline(line,color,width*u,true)
	# The flight label sits to the right of the start symbol. Keep the
	# reserve pad or any other named landing point readable above it.
	var start: Vector2 = map.start
	for item in map.items:
		if item.kind == "start":
			start = item.at
			break
	var pin: Vector2 = map._px(start) if start != Vector2.INF else Vector2.INF
	for mark in marks:
		if scale_m <= mark[2]:
			var pos: Vector2 = map._px(mark[0])
			map.draw_circle(pos,3.0*u,Color("ffb756"))
			var label := pos + Vector2(6,-4)*u
			if absf(pos.y-pin.y) < 21.0*u and absf(pos.x-pin.x) < 145.0*u:
				label.y = pin.y + (-23.0 if pin.y > 40.0*u else 34.0)*u
			map._text(label,mark[1],12,Color("fff4da"),u)
