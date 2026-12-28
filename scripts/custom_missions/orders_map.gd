extends "res://scripts/custom_missions/plot.gd"
## Orders are committed to the running director only, never to the saved plan.
var battle
var active = ""
var anchors = {}
var selected = ""


func open(b):
	battle = b
	selected = b.view.group_id
	var all = []
	for g in b.groups.values():
		if g.active and b.count(g):
			all.append(_pos(g))
	if all:
		var rect = Rect2(all[0],Vector2.ZERO)
		for p in all:
			rect = rect.expand(p)
		center = rect.get_center()
		metres = maxf(4.0,maxf(rect.size.x,rect.size.y)*1.5/maxf(200,minf(size.x,size.y)-140))
	project()
	show()


func _pos(g):
	var pos = battle.view.center(g)
	return Vector2(pos.x,pos.z)


func command(hold=false,withdraw=false):
	if not battle.groups.has(selected):
		return
	var g = battle.groups[selected]
	if not g.active or battle.count(g)==0:
		return
	var verb = "hold" if hold else ("advance" if g.kind=="herd" else ("withdraw" if withdraw else "move"))
	var p = world(hover)
	if not hold and not inside(p):
		return
	battle.redirect(selected,verb,null if hold else [roundi(p.x),roundi(p.y)],true)
	active = selected.to_upper()+"   /   "+verb.to_upper()
	queue_redraw()


func _gui_input(e):
	if e is InputEventMouseMotion:
		hover=e.position
		if drag=="pan":
			center=origin-(hover-start)*metres
			project()
		queue_redraw()
	if not e is InputEventMouseButton:
		return
	hover=e.position
	if e.button_index==MOUSE_BUTTON_MIDDLE:
		start=hover
		origin=center
		drag="pan" if e.pressed else ""
	if not e.pressed:
		return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP: zoom(0.8,hover)
		MOUSE_BUTTON_WHEEL_DOWN: zoom(1.25,hover)
		MOUSE_BUTTON_LEFT:
			for id in anchors:
				if anchors[id].has_point(hover):
					selected=id
					active=""
					queue_redraw()
					break
		MOUSE_BUTTON_RIGHT: command(false,e.shift_pressed)


func _draw():
	if not battle:
		return
	anchors.clear()
	for g in battle.groups.values():
		if not g.active or not battle.count(g):
			continue
		var p = screen(_pos(g))
		var tint = GOLD if selected==g.id else (ENEMY if g.kind=="herd" else SKY)
		if g.order in ["move","advance","withdraw"]:
			var goal = screen(Vector2(g.at.x,g.at.z))
			draw_dashed_line(p,goal,tint,2.0,8.0)
			draw_arc(goal,8,0,TAU,24,tint,2,true)
		draw_circle(p,10,INK)
		draw_circle(p,7,tint)
		var text = "%s  ×%d" % [g.id.to_upper(),battle.count(g)]
		var r=Rect2(p-Vector2(12,13),Vector2(37+bold.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x,26))
		anchors[g.id]=r
		draw_rect(Rect2(p+Vector2(13,-13),r.size-Vector2(25,0)),LABEL)
		ink(p+Vector2(18,5),text,tint,13,true)
	_chrome_map()
	draw_rect(Rect2(20,20,size.x-100,70),LABEL)
	ink(Vector2(36,46),"TACTICAL PAUSE    /    "+(active if active else selected.to_upper()),GOLD,17,true)
	ink(Vector2(36,74),"Click unit    •    Right click replaces route    •    Shift + right click withdraws    •    H hold    •    Middle drag to pan    •    Space resume",PAPER,14)
