extends Control
## Briefing drawn from the validated plan. No additional assets, map generation
## or script paths from the pack. North is up, as in the Builder.
const Reader = preload("res://scripts/custom_missions/plan.gd")
const CYAN = Color("69e1ed")
const LIGHT = Color("eff6f9")
const MUTED = Color("acc4d0")
const GOLD = Color("ffcc78")
const RED = Color("ff887d")
var plan
var locations
var flight = ""
var face
var heavy
var points = []
var bounds = Rect2()


func _init(snapshot):
	plan = snapshot.plan
	locations = snapshot.catalogue.locations
	flight = Reader.opening_flight(plan) if snapshot.get("fly",false) else ""
	face = ThemeDB.fallback_font
	heavy = FontVariation.new()
	heavy.base_font = face
	heavy.variation_embolden = 0.75
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for key in plan.groups:
		var g = plan.groups[key]
		if g.get("arrival_s",0)>0 or g.get("reserve",false):
			continue
		var pos = _mark(g.at)
		bounds = Rect2(pos,Vector2.ZERO) if points.is_empty() else bounds.expand(pos)
		var goal = pos
		if g.orders.size() and g.orders[0].has("to"):
			goal = _mark(g.orders[0].to)
			bounds = bounds.expand(goal)
		points.append({"id":key,"at":pos,"goal":goal,"beta":g.unit=="beta_mixed","count":int(g.count)})


func _mark(value):
	var v = value if value is Array else locations[value].m
	return Vector2(v[0],v[1])


func _line(x,y,s,px,c,w):
	draw_string(heavy,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,w,px,c)


func _chart(rect):
	draw_rect(rect,Color("102939"))
	for k in 11:
		var off = rect.size.x * k/10.0
		draw_line(rect.position+Vector2.RIGHT*off,rect.end-Vector2.RIGHT*(rect.size.x-off),Color("204052"))
		draw_line(rect.position+Vector2.DOWN*off,rect.end-Vector2.DOWN*(rect.size.y-off),Color("204052"))
	_line(rect.position.x+15,rect.position.y+27,"N ↑",15,LIGHT,52)
	if points.is_empty():
		_line(rect.position.x+20,rect.get_center().y,"AWAITING DEPLOYMENT",15,MUTED,rect.size.x-40)
		return
	var scale_m = rect.size.x*0.68/maxf(450,maxf(bounds.size.x,bounds.size.y))
	for p in points:
		var a = rect.get_center()+(p.at-bounds.get_center())*scale_m
		var z = rect.get_center()+(p.goal-bounds.get_center())*scale_m
		var c = RED if p.beta else CYAN
		if a.distance_to(z)>34:
			var d = a.direction_to(z)
			var tip = z-d*18
			draw_dashed_line(a,tip,c,1.6,6)
			for sign_ in [-1,1]:
				draw_line(tip,tip-d.rotated(sign_*0.52)*10,c,2)
	var labels = []
	for p in points:
		var a = rect.get_center()+(p.at-bounds.get_center())*scale_m
		var c = GOLD if p.id==flight else (RED if p.beta else CYAN)
		draw_circle(a,10,Color("091622"))
		draw_circle(a,6,c)
		if p.id == flight:
			draw_arc(a,13,0,TAU,24,GOLD,2)
		if points.size()>9 and p.id!=flight:
			continue
		var text = p.id.to_upper()+"  ×"+str(p.count)
		var w = minf(rect.size.x-22,heavy.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+18)
		var tag = Rect2(clampf(a.x-w/2,rect.position.x+8,rect.end.x-w-8),a.y+16,w,25)
		if labels.any(func(other): return tag.intersects(other)):
			continue
		labels.append(tag)
		draw_rect(tag,Color("081721ed"))
		_line(tag.position.x+9,tag.position.y+18,text,15,c,w-13)


func _draw():
	if size.x<1 or size.y<1:
		return
	var k = minf(size.x/1280.0,size.y/720.0)
	draw_rect(Rect2(Vector2.ZERO,size),Color("091722"))
	draw_set_transform((size-Vector2(1280,720)*k)*0.5,0,k*Vector2.ONE)
	_line(68,85,"MISSION BRIEFING     /     "+plan.map.to_upper(),18,CYAN,1130)
	draw_line(Vector2(68,108),Vector2(1212,108),Color("30505e"),1)
	_line(68,176,plan.title,39,LIGHT,686)
	var role = "SPECTATOR"
	if flight:
		role = Reader.lead(plan,flight)+"     /     "+("F-15 EAGLE" if plan.groups[flight].unit=="f15" else "F-4 PHANTOM")
	_line(69,222,role,20,GOLD,676)
	var orders = plan.get("briefing","").strip_edges()
	if orders.is_empty():
		orders = "Watch the battle and issue orders from the tactical map." if not flight else "Lead your flight and follow the orders on your display."
	var px = 22 if orders.length()<=330 else 18
	var flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	draw_multiline_string(face,Vector2(69,281),orders.replace("\n"," ").replace("\r"," "),HORIZONTAL_ALIGNMENT_LEFT,660,px,10,LIGHT,flags)
	var task = "Follow CP orders" if plan.get("events",[]) else "Free engagement"
	if plan.objectives:
		var o = plan.objectives[0]
		task = "Protect %s for %02d:%02d    /    %d must survive" % [o.group.to_upper(),int(o.seconds)/60,int(o.seconds)%60,o.min_alive]
	_line(69,549,"PRIMARY OBJECTIVE",14,CYAN,669)
	_line(69,583,task,23,LIGHT,669)
	var hint = "Space   Tactical map" if not plan.start.takeover else "Tab   Select TSF       Hold T   Take control"
	if flight:
		hint = "F1   Flight controls       "+KeyBinds.short("skip_debrief")+"   Return to spectator"
	if Reader.orbital(plan,flight):
		hint = "ORBITAL DROP       V   Pod camera       Enter   Skip to touchdown"
	_line(69,633,hint,16,MUTED,665)
	_line(790,154,"OPENING POSITIONS",15,MUTED,414)
	_chart(Rect2(790,174,420,420))
	_line(790,627,"●  ALLIES",14,CYAN,119)
	_line(913,627,"●  BETA",14,RED,103)
	if flight:
		_line(1026,627,"◎  YOUR FLIGHT",14,GOLD,182)
