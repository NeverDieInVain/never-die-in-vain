extends Control
## Only observed groups appear. Tactical markers disappear when the pilot takes control.
const INK = Color("091722e8")
const LIGHT = Color("edf5f8")
const DIM = Color("a7c1ce")
const BLUE = Color("5fe2ef")
const AMBER = Color("ffcf78")
const RED = Color("ff826f")
const GREEN = Color("94e8b6")
var ui
var b
var font
var bold
var overview: ImageTexture
var middle: Vector2
var span: float
var census = {}
var sampled = -100
var edge: Vector2
var claim = Rect2()
var rows = {}


func setup(observer):
	ui = observer
	b = ui.b
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.65
	_map()


func _map():
	var bounds = Rect2(Vector2(b.groups.values()[0].at.x, b.groups.values()[0].at.z), Vector2.ZERO)
	for g in b.groups.values():
		var start = b.mark(g.spec.at)
		bounds = bounds.expand(Vector2(start.x, start.z))
		for o in g.queue:
			if o.has("to"):
				var at = b.mark(o.to)
				bounds = bounds.expand(Vector2(at.x, at.z))
	middle = bounds.get_center()
	span = maxf(1800, maxf(bounds.size.x, bounds.size.y) * 1.25 + 500)
	var img = Image.create(176, 176, false, Image.FORMAT_RGB8)
	for y in 176:
		for x in 176:
			var p = middle + (Vector2(x, y) / 176 - Vector2(0.5, 0.5)) * span
			var h = Terrain.height(p.x, p.y)
			var slope = Terrain.height(p.x - 20, p.y - 20) - h
			var c = Color("233d47").lerp(Color("567278"), clampf(h / 500, 0, 1))
			c = c.lightened(clampf(slope * 0.01, 0, 0.17)).darkened(clampf(-slope * 0.02, 0, 0.3))
			img.set_pixel(x, y, c if fposmod(h, 50.0) > 3 else c.lightened(0.08))
	overview = ImageTexture.create_from_image(img)


func box(x, y, w, h, color = INK):
	draw_rect(Rect2(x, y, w, h), color)


func label(x, y, text, size_px = 14, color = LIGHT, heavy = false, width = -1):
	draw_string(bold if heavy else font, Vector2(x, y), str(text), HORIZONTAL_ALIGNMENT_LEFT, width, size_px, color)


func time_str(t):
	return "%02d:%02d" % [floori(t / 60), floori(fposmod(t, 60))]


func _point(at, pos):
	var p = (Vector2(pos.x, pos.z) - middle) / span
	return at + Vector2(88, 88) + p.clamp(Vector2(-0.47, -0.47), Vector2(0.47, 0.47)) * 176


func _tactical():
	var at = Vector2(edge.x - 209, 29)
	box(at.x - 7, at.y - 7, 190, 190)
	draw_texture(overview, at)
	for i in range(1, 4):
		box(at.x + i * 44, at.y, 1, 176, Color("bde8e32b"))
		box(at.x, at.y + i * 44, 176, 1, Color("bde8e32b"))
	var occupied = []
	for id in census:
		if not census[id]:
			continue
		var g = b.groups[id]
		var pos = ui.center(g)
		var point = _point(at, pos)
		var tint = RED if g.kind == "herd" else BLUE
		if g.order in ["move", "withdraw", "advance"]:
			draw_dashed_line(point, _point(at, g.at), tint, 1, 4)
		draw_circle(point, 6, INK)
		draw_circle(point, 4, tint)
		if id == ui.group_id and not ui.free:
			draw_arc(point, 9, 0, TAU, 32, LIGHT, 1.5)
		if ui.camera.is_position_behind(Game.to_render(pos)) or ui.camera.position.distance_to(pos) < 210:
			continue
		var tag = ui.camera.unproject_position(Game.to_render(pos) + Vector3.UP * 42)
		tag *= edge / Vector2(ui.camera.get_viewport().size)
		if tag.x < 45 or tag.x > edge.x - 345 or tag.y < 150 or tag.y > edge.y - 138:
			continue
		var anchor = tag
		# Keep world labels below an active radio transmission.
		if not b.main.radio.current.is_empty():
			tag.y = maxf(tag.y, 244)
		for attempt in occupied.size():
			var overlapping = false
			for other in occupied:
				if absf(other.x - tag.x) < 125 and absf(other.y - tag.y) < 27:
					tag.y += 28
					overlapping = true
					break
			if not overlapping:
				break
		if tag.y > edge.y - 138:
			continue
		occupied.append(tag)
		draw_line(tag, anchor + Vector2.DOWN * 14, tint)
		box(tag.x - 5, tag.y - 22, 118, 23, Color("0b1a25cf"))
		label(tag.x + 1, tag.y - 6, "%s  %d" % [id.to_upper(), census[id]], 12, tint, true, 110)
	var eye = _point(at, ui.camera.position)
	draw_circle(eye, 3, LIGHT)
	var ahead = Vector2(-ui.camera.basis.z.x, -ui.camera.basis.z.z).normalized()
	for sign_ in [-1, 1]:
		draw_line(eye, eye + ahead.rotated(sign_ * 0.49) * 20, LIGHT)
	label(at.x + 7, at.y + 17, "N ↑", 12, LIGHT, true)
	label(at.x + 119, at.y + 170, "%.1f km" % (span / 1000), 11)


func _roster():
	var slots = []
	for i in b.seats:
		if b.seats[i].group in b.plan.start.takeover:
			slots.append(i)
	if slots.is_empty():
		return
	var x = edge.x - 280
	var y = 222
	var page = maxi(1, floori((edge.y - y - 190) / 32))
	var first = maxi(0, slots.find(ui.slot)) / page * page
	box(x, y, 254, 29)
	label(x + 12, y + 20, "FLIGHT", 12, DIM, true)
	label(x + 122, y + 20, "FIT", 12, DIM, true)
	label(x + 200, y + 20, "HULL", 12, DIM, true)
	for index in range(first, mini(first + page, slots.size())):
		var i = slots[index]
		var s = b.seats[i]
		var p = s.pilot
		y += 32
		rows[i] = Rect2(x, y, 254, 30)
		var active = i == ui.slot and not ui.free
		var over = rows[i].has_point(get_local_mouse_position()) and b.eligible(i)
		box(x, y, 254, 30, Color("20495bf4") if active or over else INK)
		if active:
			box(x, y, 3, 30, BLUE)
		label(x + 12, y + 20, s.id.to_upper(), 13, BLUE if active else LIGHT, true, 106)
		label(x + 122, y + 20, s.role, 12, DIM, true, 73)
		label(x + 200, y + 20, "%d%%" % roundi(100 * p.part_ratio("torso")) if p.alive else "LOST", 13, GREEN if p.alive else RED, true)


func ammo(s) -> int:
	var rounds = 0
	for gun in s.weapons.guns.arms:
		var main = s.weapons.main_barrel(gun)
		rounds += int(main.get("left", 0)) + int(main.get("mag", 0)) * int(main.get("spare", 0))
	return rounds


func _spectator():
	_tactical()
	_roster()
	var y = edge.y - 138
	var focus = "FREE CAMERA" if ui.free else ui.group_id.to_upper()
	var detail = "WASD   Move      Q / E   Height      Shift   Fast"
	if not ui.free:
		var g = b.groups[ui.group_id]
		if ui.slot:
			focus = b.seats[ui.slot].id.to_upper()
		var n = census.get(g.id, 0)
		detail = "%s     /     %d of %d alive     /     %s" % [g.spec.unit.to_upper(), n, g.spec.count, g.order.to_upper()]
		if g.has("waves"):
			detail = "Wave %d   /   %d of %d alive   /   Refill in %ds" % [g.wave_no,n,b.Waves.target(g.spec,g.wave_no),ceili(float(g.next_wave-b.tick)/b.hz)]
		if ui.slot:
			var s = b.seats[ui.slot]
			focus += "   /   " + g.order.to_upper()
			detail = "%s     ·     Fuel %d%%     ·     %d rounds     ·     %d alive" % [g.spec.unit.to_upper(), s.pilot.propellant, ammo(s), n]
		if ui.slot and not b.seats[ui.slot].pilot.alive:
			detail = "LOST    /    Tab for next available pilot"
	box(26, y, 368, 76)
	label(43, y + 29, focus, 19, LIGHT, true, 340)
	label(43, y + 56, detail, 14, DIM)
	if not ui.free and b.eligible(ui.slot):
		claim = Rect2(edge.x - 290, y + 20, 264, 56)
		draw_rect(claim, Color("42392df5") if claim.has_point(get_local_mouse_position()) else INK)
		label(edge.x - 270, y + 54, "HOLD  T     /     Take control", 16, AMBER, true)
		box(edge.x - 290, y + 72, 264, 4, Color("765f3c"))
		box(edge.x - 290, y + 72, 264 * ui.holding / ui.HOLD_S, 4, AMBER)
	elif b.plan.start.takeover.is_empty():
		label(edge.x - 160, y + 54, "WATCH ONLY", 14, LIGHT, true)


func _draw():
	edge = get_viewport_rect().size
	rows.clear()
	claim = Rect2()
	if b.tick - sampled >= 10 or ui.summary:
		sampled = b.tick
		for g in b.groups.values():
			if g.active:
				census[g.id] = b.count(g)
	if not ui.clean and not b.owner_slot and not ui.summary:
		var tint = BLUE
		box(26, 22, 388, 69)
		box(26, 22, 4, 69, tint)
		label(44, 46, "SPECTATOR    /    "+b.plan.map.to_upper()+"   "+str(ui.rates[ui.rate])+"×", 13, tint, true)
		label(339, 46, time_str(float(b.tick) / b.hz), 15, LIGHT, true)
		label(44, 76, b.plan.title, 20, LIGHT, true, 354)
		if b.plan.objectives.is_empty() and not b.stage:
			box(26, 96, 140, 29)
			label(42, 116, "SANDBOX", 13, DIM, true)
		for i in mini(5, b.plan.objectives.size()):
			var o = b.plan.objectives[i]
			var y = 96 + i * 31
			box(26, y, 388, 29)
			label(44, y + 20, "Protect %s   ·   %d alive   /   need %d" % [o.group, census.get(o.group, 0), o.min_alive], 13, LIGHT, false, 276)
			label(337, y + 20, b.results.get(o.id, time_str(o.seconds - float(b.tick) / b.hz)).to_upper(), 13, AMBER, true)
		var y_stats=98+mini(5,b.plan.objectives.size())*31
		if b.stage:
			var flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			var h = bold.get_multiline_string_size(b.stage,HORIZONTAL_ALIGNMENT_LEFT,408,14,-1,flags).y+12
			box(26,y_stats,440,h)
			draw_multiline_string(bold,Vector2(42,y_stats+19),b.stage,HORIZONTAL_ALIGNMENT_LEFT,408,14,-1,AMBER,flags)
			y_stats+=h+4
		elif b.plan.objectives.is_empty():
			y_stats+=31
		var stats=b.swarm_stats
		if stats.peak_alive>0:
			box(26,y_stats,388,29)
			label(43,y_stats+20,"BETA    %d alive     /     %d in swarm     /     %d active" % [stats.alive,stats.mass,stats.active],13,BLUE,true,360)
		_spectator()
		box(26, edge.y - 50, edge.x - 52, 32)
		var hints = "Tab TSF    G Group    V Member    F Free    C Auto    Space Orders    −/+ Speed    RMB Look    Wheel Zoom    H HUD    Esc Pause"
		label(42, edge.y - 29, hints, 13, LIGHT, false, edge.x - 85)
		if Time.get_ticks_msec() < ui.toast_until:
			box(edge.x / 2 - 140, 24, 280, 35)
			label(edge.x / 2 - 123, 47, b.last_event, 14, GREEN)
	if b.supply and (b.owner_slot or not ui.clean) and not b.paused and not ui.summary:
		var eta = (b.supply.interval_ticks - b.tick % b.supply.interval_ticks) / float(b.hz)
		var tag = "Supply rockets   "+time_str(ceilf(eta))
		var width = 190
		box((edge.x-width)/2,edge.y-96,width,29)
		label((edge.x-width)/2+12,edge.y-76,tag,14,BLUE,true,width-20)
	if b.paused or ui.summary:
		box(0, 0, edge.x, edge.y, Color("06101c88"))
		var a = edge / 2 - Vector2(290, 146)
		box(a.x, a.y, 580, 292)
		var heading = "Mission successful" if b.status == "passed" else "Mission failed"
		label(a.x + 28, a.y + 39, b.plan.map.to_upper()+"    /    " + time_str(float(b.tick) / b.hz), 14, DIM, true)
		label(a.x + 28, a.y + 80, heading if ui.summary else "Battle paused", 28, RED if b.status == "failed" else LIGHT, true)
		var destination = "Mission builder" if Game.has_meta("builder_return") else "Main menu"
		var detail = "Esc   Resume      /      Enter   " + destination
		if ui.summary:
			detail = "Enter   " + destination
			var names = b.results.keys().filter(func(id): return b.results[id] == b.status)
			label(a.x + 28, a.y + 114, ", ".join(names).replace("_", " ").capitalize(), 15, DIM, false, 400)
		else:
			label(a.x + 28, a.y + 114, b.plan.title, 15, DIM, false, 400)
		var stats=b.statistics()
		label(a.x+28,a.y+151,stats.summary,14,LIGHT,true,525)
		label(a.x+28,a.y+178,"Events   %d    •    Live orders   %d    •    Takeovers   %d" % [b.fired.size(),b.live_orders,b.entered],14,DIM)
		label(a.x+28,a.y+261,detail,16,BLUE,true)
	if not b.owner_slot and not b.paused and (not ui.clean or ui.summary):
		# Leave room for objectives on a 720p monitor and for the results below.
		var shift = Vector2.ZERO
		if ui.summary:
			shift.y = minf(0, edge.y / 2 - 370)
		else:
			shift.x = clampf(478 - (edge.x - 540) / 2, 0, 108)
		draw_set_transform(shift, 0.0, Vector2.ONE)
		b.main.draw_spectator_radio(self)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
