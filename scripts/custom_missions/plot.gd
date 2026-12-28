extends TacMap
## Use the cockpit map's exact terrain textures, relief cache, roads and rivers.
## Only the projection and mission symbols belong to the editor.
const SKY = Color("66e4f1")
const ENEMY = Color("ff8877")
const GOLD = Color("ffcd79")
const PAPER = Color("ecf7fa")
const INK = Color("081722")
const LABEL = Color("06151eef")
var editor
var doc
var center = Vector2(-100, 820)
var metres = 12.0
var tool = ""
var drag = ""
var start = Vector2.ZERO
var origin = Vector2.ZERO
var handle = -1
var before = {}
var hover = Vector2.INF
var stroke = []
var bold: FontVariation


func _ready() -> void:
	set_process(false)
	set_process_input(false)
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = _font
	bold.variation_embolden = 0.65
	_base = ColorRect.new()
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_base.show_behind_parent = true
	_base_mat.shader = MAP_SHADER
	_base.material = _base_mat
	add_child(_base)
	_read_zone()
	_bake()
	_base_mat.set_shader_parameter("heights", Terrain.texture)
	_base_mat.set_shader_parameter("alpha", 1.0)
	_base_mat.set_shader_parameter("ui", 0.85)
	if _relief.has(_bake_key):
		_base_mat.set_shader_parameter("relief", _relief[_bake_key])
	resized.connect(project)
	mouse_exited.connect(func(): hover = Vector2.INF; queue_redraw())
	project()


func project():
	center = center.clamp(Vector2.ONE * -Terrain.HALF, Vector2.ONE * Terrain.HALF)
	metres = clampf(metres, 0.65, 38000.0 / maxf(320, minf(size.x, size.y)))
	_base_mat.set_shader_parameter("rect_px", size)
	_base_mat.set_shader_parameter("view_c", center)
	_base_mat.set_shader_parameter("m_px", metres)
	_base_mat.set_shader_parameter("grid_m", grid())
	_base_mat.set_shader_parameter("contour_m", 20.0 if metres < 12 else (50.0 if metres < 30 else 100.0))
	queue_redraw()


func grid():
	for step in [100, 250, 500, 1000, 2000, 5000, 10000]:
		if step / metres > 68:
			return step
	return 10000


func screen(p: Vector2) -> Vector2:
	return size * 0.5 + (p - center) / metres


func world(p: Vector2) -> Vector2:
	return center + (p - size * 0.5) * metres


func inside(p: Vector2) -> bool:
	return absf(p.x) <= Terrain.HALF and absf(p.y) <= Terrain.HALF


func zoom(factor: float, anchor = null):
	if anchor == null:
		anchor = size * 0.5
	var fixed = world(anchor)
	metres *= factor
	project()
	center += fixed - world(anchor)
	project()


func fit():
	if doc.plan.groups.is_empty():
		center = Vector2(-100, 820)
		metres = 12
	else:
		var r = Rect2(doc.point(doc.plan.groups.values()[0].at), Vector2.ZERO)
		for g in doc.plan.groups.values():
			r = r.expand(doc.point(g.at))
			for o in g.orders:
				if o.has("to"):
					r = r.expand(doc.point(o.to))
		if doc.plan.has("supply"):
			r = r.expand(doc.point(doc.plan.supply.at))
		center = r.get_center()
		metres = maxf(3.0, maxf((r.size.x + 900) / maxf(size.x - 180, 120), (r.size.y + 900) / maxf(size.y - 140, 120)))
	project()


func aim(at: Vector2):
	center = at
	project()


func focus_formation():
	var g = doc.current()
	if not g:
		return
	center = doc.point(g.at)
	var extent = g.get("width_m",0) if g.unit == "beta_mixed" else g.spacing_m * maxf(2,g.count-1)
	if g.formation == "column":
		center -= _facing(g) * extent * 0.5
		extent *= 1.8
	metres = (extent + 120) / maxf(200,minf(size.x,size.y)-180)
	project()


func _facing(g):
	return Vector2.UP.rotated(deg_to_rad(g.heading_deg))


func _knob(g):
	return screen(doc.point(g.at)) + _facing(g) * 48


func _pick(p):
	var g = doc.current()
	if g:
		if _knob(g).distance_to(p) <= 11:
			return ["face", -1]
		for i in range(g.orders.size() - 1, -1, -1):
			var o = g.orders[i]
			if o.has("to") and screen(doc.point(o.to)).distance_to(p) <= 13:
				return ["point", i]
	var keys = doc.plan.groups.keys()
	keys.reverse()
	for id in keys:
		if screen(doc.point(doc.plan.groups[id].at)).distance_to(p) <= 20:
			return ["group", id]
	return ["pan", -1]


func cancel():
	if drag in ["group", "point", "face"]:
		doc.plan = before.plan
		doc.selected = before.selected
	drag = ""
	before = {}
	stroke = []
	queue_redraw()


func _gui_input(event):
	if event is InputEventMouseMotion:
		hover = event.position
		var w = world(hover)
		if drag == "pan":
			center = origin - (hover - start) * metres
			project()
		elif drag == "route":
			if inside(w) and w.distance_to(stroke.back()) > 42 * metres:
				stroke.append(w)
		elif drag in ["group", "point", "face"] and inside(w):
			var g = doc.current()
			if drag == "face":
				g.heading_deg = posmod(roundi(rad_to_deg(Vector2.UP.angle_to(w - doc.point(g.at)))), 360)
			else:
				var pos = origin + (hover - start) * metres
				if inside(pos):
					if drag == "group":
						g.at = doc.coords(pos)
					else:
						g.orders[handle].to = doc.coords(pos)
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	hover = event.position
	var w = world(hover)
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancel()
		editor.mode("")
		editor.after()
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and drag == "":
			zoom(0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25, hover)
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		return
	if not event.pressed:
		if drag == "box":
			var rect = Rect2(start,hover-start).abs()
			var ids = []
			for id in doc.plan.groups:
				if rect.has_point(screen(doc.point(doc.plan.groups[id].at))):
					ids.append(id)
			if ids:
				editor.choose(ids[0])
				editor.multi = ids
				editor.notice("%d groups selected   /   Ctrl + C copies, Ctrl + D duplicates" % ids.size())
		elif drag == "route":
			if inside(w) and w.distance_to(stroke.back()) > 8 * metres:
				stroke.append(w)
			var legs = []
			for pt in stroke:
				legs.append({"do":tool, "to":doc.coords(pt)})
			doc.append_orders(legs)
			stroke = []
			editor.after()
		elif drag in ["group", "point", "face"]:
			doc.record(before)
			editor.after()
		drag = ""
		before = {}
		queue_redraw()
		return
	if drag != "":
		return
	editor.unfocus()
	start = hover
	origin = center
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		drag = "pan"
	elif event.ctrl_pressed and not tool:
		drag="box"
	elif tool != "":
		if not inside(w):
			editor.notice("Place points inside the map boundary.", true)
		elif tool=="pick":
			editor.workshop.picked(w)
		elif tool in doc.LABELS:
			doc.place(tool, w)
			if not event.shift_pressed:
				editor.mode("")
			editor.after(true)
		else:
			drag = "route"
			stroke = [w]
	else:
		var picked = _pick(hover)
		drag = picked[0]
		if drag == "group":
			editor.choose(picked[1])
			origin = doc.point(doc.current().at)
		elif drag == "point":
			handle = picked[1]
			origin = doc.point(doc.current().orders[handle].to)
		if drag != "pan":
			before = doc.snapshot()
	queue_redraw()


func ink(pos, text, color, px = 12, heavy = false):
	var f = bold if heavy else _font
	draw_string_outline(f, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, INK)
	draw_string(f, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _shape(g, p, col):
	var angle = deg_to_rad(g.heading_deg)
	if g.unit == "beta_mixed":
		var r = g.width_m * 0.5 / metres
		var shape = PackedVector2Array()
		if r < 1.0:
			draw_circle(p, 1.0, col)
			return
		for i in 48:
			var v = Vector2.from_angle(i * TAU / 48) * r
			if g.formation == "front":
				v.y *= 0.32
			elif g.formation == "column":
				v.y = v.y * 2 + 2 * r
			shape.append(p + v.rotated(angle))
		draw_colored_polygon(shape, Color(col, 0.15))
		shape.append(shape[0])
		draw_polyline(shape, Color(col, 0.85), 1.4, true)
	else:
		for i in int(g.count):
			var at = p + doc.Ops.offset(g,i) / metres
			draw_circle(at, 5, INK)
			draw_circle(at, 3, col)


func _symbol(p, g, col, active):
	var forward = _facing(g)
	var side = forward.orthogonal()
	var radius = 15 if active else 13
	draw_circle(p, radius + 2, INK)
	draw_circle(p, radius, col)
	draw_circle(p, radius - 2, INK)
	if g.unit == "beta_mixed":
		for a in [0, 1, 2]:
			draw_circle(p + Vector2.UP.rotated(TAU * a / 3) * 4, 2.5, col)
	elif g.unit == "mbt":
		draw_rect(Rect2(p.x-7, p.y-4, 14, 8), col, false, 2)
	elif g.unit == "a10":
		draw_line(p-Vector2(6, 5), p+Vector2(6, 5), col, 2, true)
		draw_line(p-Vector2(6,-5), p+Vector2(6,-5), col, 2, true)
	else:
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,-8), p+Vector2(8,6), p+Vector2(0,3), p+Vector2(-8,6)]), col)
	var q = p + forward * (48 if active else 25)
	if active:
		draw_line(p + forward * 16, q, GOLD, 2, true)
		draw_circle(q, 9, INK)
	draw_colored_polygon(PackedVector2Array([q+forward*6, q-forward*5+side*5, q-forward*5-side*5]), GOLD if active else col)


func _route(g, active, col):
	var prev = screen(doc.point(g.at))
	var n = 0
	var points = []
	for o in g.orders:
		n += 1
		if not o.has("to"):
			continue
		var to = screen(doc.point(o.to))
		var c = GOLD if o.do == "withdraw" else col
		var v = (to - prev).normalized()
		draw_line(prev, to, Color(INK, 0.85), 4 if active else 3, true)
		draw_line(prev, to, Color(c, 1 if active else 0.55), 2 if active else 1.2, true)
		if prev.distance_to(to) > 50:
			var mid = prev.lerp(to, 0.55)
			draw_polyline(PackedVector2Array([mid-v.rotated(0.6)*8, mid, mid-v.rotated(-0.6)*8]), c, 2, true)
		points.append([to,c,str(n)])
		prev = to
	if active and tool in ["move", "advance", "withdraw"]:
		for v in stroke:
			var p = screen(v)
			draw_line(prev, p, GOLD, 2, true)
			draw_circle(p, 4, GOLD)
			prev = p
		if hover.is_finite():
			draw_dashed_line(prev, hover, GOLD, 1.7, 7)
			ink(hover + Vector2(14,-12), "%s   %d m" % [tool.capitalize(), prev.distance_to(hover) * metres], GOLD)
	for pt in points:
		draw_circle(pt[0], 11 if active else 5, INK)
		draw_arc(pt[0], 10 if active else 4, 0, TAU, 24, pt[1], 1.7, true)
		if active:
			ink(pt[0] + Vector2(-3.8 * pt[2].length(),4),pt[2],PAPER,11,true)


func _draw():
	if not doc:
		return
	var notes = []
	for e in doc.plan.get("events",[]):
		if e.has("point"):
			var center_px=screen(doc.point(e.point))
			var radius_px=e.get("radius",250.0)/metres
			draw_circle(center_px,radius_px,Color(GOLD,0.075))
			draw_arc(center_px,radius_px,0,TAU,72,GOLD,1.2,true)
			notes.append([center_px+Vector2(0,-radius_px-10),e.id])
		if e.has("to"):
			var where=screen(doc.point(e.to))
			draw_rect(Rect2(where-Vector2(5,5),Vector2(10,10)),GOLD,false,1.8)
			notes.append([where,e.id.replace("_"," ").capitalize()])
	var used = []
	var keys = doc.plan.groups.keys()
	if doc.selected != "":
		keys.erase(doc.selected)
		keys.append(doc.selected)
	for id in keys:
		var g = doc.plan.groups[id]
		var p = screen(doc.point(g.at))
		var c = ENEMY if g.unit == "beta_mixed" else SKY
		_shape(g, p, c)
		_route(g, id == doc.selected, c)
		used.append(Rect2(p - Vector2(19,19), Vector2(38,38)))
		if id == doc.selected:
			used.append(Rect2(_knob(g)-Vector2(11,11), Vector2(22,22)))
		for o in g.orders:
			if o.has("to"):
				used.append(Rect2(screen(doc.point(o.to))-Vector2(13,13), Vector2(26,26)))
	# Name tags prefer the sides of the symbol. Reserve their space before
	# placing town names so a dense flight still has readable unit labels.
	var tags = {}
	for id in keys:
		var g = doc.plan.groups[id]
		var p = screen(doc.point(g.at))
		var text = id.left(14).to_upper() + "   ×" + str(int(g.count))
		var w = bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14
		var box = Rect2(p + Vector2(-w-26, -10), Vector2(w,20))
		for delta in [Vector2(-w-26,-10), Vector2(26,-10), Vector2(-w/2,27), Vector2(-w/2,-47), Vector2(-w-26,22), Vector2(26,22)]:
			box.position = p + delta
			if Rect2(Vector2.ZERO,size).encloses(box) and not _overlap(used,box):
				break
		used.append(box)
		tags[id] = [box,text]
	if doc.plan.has("supply"):
		_supply_zone(used)
	for item in notes:
		for shift in [Vector2.ZERO,Vector2(18,0),Vector2(0,-30),Vector2(0,30),Vector2(-25-item[1].length()*7,0)]:
			var n = used.size()
			_place_text(used,item[0]+shift,item[1],GOLD)
			if used.size()>n:
				break
	for pl in _places:
		if pl[2] != "town":
			continue
		var p = screen(pl[0])
		draw_arc(p, maxf(3, pl[3]/metres), 0, TAU, 44, Color("88afbb95"), 1.2, true)
		if metres < 30:
			_place_text(used, p, pl[1], Color("aac8d1"))
	for k in doc.reader.catalogue.locations:
		if metres > 22 and not k.begins_with("start."):
			continue
		var p = screen(doc.point(k))
		if _overlap(used, Rect2(p-Vector2(5,5),Vector2(10,10))):
			continue
		draw_line(p - Vector2(4,0), p + Vector2(4,0), Color("bfdbdc"), 1.4)
		draw_line(p - Vector2(0,4), p + Vector2(0,4), Color("bfdbdc"), 1.4)
		_place_text(used, p, doc.reader.catalogue.locations[k].name, Color("c1d7dc"))
	for id in keys:
		var g = doc.plan.groups[id]
		var p = screen(doc.point(g.at))
		var c = ENEMY if g.unit == "beta_mixed" else SKY
		var active = id == doc.selected
		if id in editor.multi:
			draw_arc(p,21,0,TAU,32,GOLD,2,true)
		_symbol(p, g, c, active)
		var box = tags[id][0]
		draw_rect(box, LABEL)
		ink(box.position + Vector2(7,14), tags[id][1], GOLD if active else c, 12, true)
	if hover.is_finite() and inside(world(hover)) and tool in doc.LABELS:
		draw_arc(hover, 15, 0, TAU, 32, GOLD, 2)
		ink(hover + Vector2(19,-12), "Place " + doc.LABELS[tool], GOLD, 14, true)
	if drag=="box" and hover.is_finite():
		var box=Rect2(start,hover-start).abs()
		draw_rect(box,Color(SKY,0.12))
		draw_rect(box,SKY,false,1.2)
	_chrome_map()


func _supply_zone(used):
	var dz = screen(doc.point(doc.plan.supply.at))
	if not Rect2(Vector2.ZERO,size).has_point(dz):
		return
	var t = int(doc.plan.supply.interval_s)
	var text = "SUPPLY   /   %d:%02d" % [t/60,t%60]
	var w = bold.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+14
	var box = Rect2(Vector2.ZERO,Vector2(w,20))
	for delta in [Vector2(35,22),Vector2(-35-w,22),Vector2(35,-42),Vector2(-35-w,-42),Vector2(70,50),Vector2(-70-w,50)]:
		box.position = dz + delta
		if Rect2(Vector2.ZERO,size).encloses(box) and not _overlap(used,box):
			used.append(box)
			draw_line(dz,box.get_center(),SKY,1.2,true)
			draw_rect(box,LABEL)
			ink(box.position+Vector2(7,14),text,SKY,12,true)
			break
	draw_circle(dz,6,INK)
	draw_line(dz-Vector2(4,0),dz+Vector2(4,0),SKY,2.0)
	draw_line(dz-Vector2(0,4),dz+Vector2(0,4),SKY,2.0)


func _overlap(used,box):
	for r in used:
		if box.intersects(r):
			return true
	return false


func _place_text(used, p, text, tint):
	var box = Rect2(p + Vector2(6, -9), Vector2(12 + text.length() * 7, 19))
	if not Rect2(Vector2.ZERO, size).intersects(box):
		return
	if _overlap(used,box):
		return
	used.append(box)
	ink(p + Vector2(9, 4), text, tint)


func _chrome_map():
	var north = Vector2(size.x-35, 43)
	ink(north + Vector2(-5, -19), "N", PAPER, 13, true)
	draw_colored_polygon(PackedVector2Array([north+Vector2(0,-13),north+Vector2(-7,9),north,north+Vector2(7,9)]), PAPER)
	var step = grid()
	var bar = Vector2(18, size.y-18)
	var width = step/metres
	draw_rect(Rect2(bar + Vector2(-7,-29),Vector2(width + 14, 40)), LABEL)
	draw_line(bar, bar+Vector2(width,0), PAPER, 2)
	for x in [0,width]:
		draw_line(bar+Vector2(x,-4), bar+Vector2(x,4), PAPER, 2)
	ink(bar+Vector2(0,-10), "%d m" % step, PAPER)
	if hover.is_finite() and inside(world(hover)):
		var w = world(hover)
		var h = Terrain.height(w.x,w.y)
		var text = "X  %d     Z  %d     Elev.  %d m" % [w.x,w.y,h]
		var surface = Terrain.zone_at(w.x,w.y)
		if surface.b > 0.3:
			text += "    WATER"
		elif surface.a > 0.5:
			text += "    FOREST"
		elif surface.g > 0.5:
			text += "    FARMLAND"
		var length = _font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		draw_rect(Rect2(size.x-length-30,size.y-36,length+20,25), LABEL)
		ink(Vector2(size.x-length-20,size.y-18), text, PAPER)
