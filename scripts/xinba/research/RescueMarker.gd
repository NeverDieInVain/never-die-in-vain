extends RefCounted
## Stock PodPickup retains sole ownership of the capsule HUD and the I action.
## Its drawing path only accepts grabbable pods. Project an escaped pilot via
## the same HUD camera and range without presenting a false pod to the game.
const XT := preload("res://scripts/xinba/xinba_text.gd")
static func contact(slot:int):
	var pilot=PodCarry.pilot(slot)
	if not is_instance_valid(pilot) or pilot.get("hostile")==true or pilot.get("alive")!=true:
		return null
	if pilot.get("carried_by") or pilot.get("pod_saved")==true or pilot.get("home_safe")==true:
		return null
	return pilot

static func location(actor):
	var pos=actor.get("sim_pos")
	if not pos is Vector3:pos=actor.get("pos")
	return pos if pos is Vector3 and pos.is_finite() else null

static func pilot_phase(actor)->bool:
	return actor.get("phase") in ["foot","scooter"]

static func track(canvas,hud,player,row:Dictionary,xf:Transform2D)->void:
	if row.slot==player.slot or not player.alive:return
	var actor=contact(row.slot)
	if not is_instance_valid(actor):return
	var pod:bool=row.kind=="pod"
	if pod:
		if not PodCarry.grabbable(actor):return
	elif not pilot_phase(actor):return
	var pos=location(actor)
	if not pos is Vector3:return
	var d:float=player.pos.distance_to(pos)
	if d>PodPickup.MARK_R:return
	var q:Vector3=hud._proj(pos+Vector3.UP*4.)
	if not q.is_finite() or not hud._on_screen(q,hud.size.x,hud.size.y,30.):return
	var pt:Vector2=(xf*Vector2(q.x,q.y)).round()
	# Protect the stock diamond and distance from nearby green wreck labels.
	if pod or Distress.marked(actor):  # (the game's own beacon marks a pilot on foot now)
		canvas.occupied.append(Rect2(pt-Vector2(50,29),Vector2(100,41)))
		return
	var f:Font=hud.get("_font_over")
	if not f:f=canvas.font
	var label:String=(XT.shown("PILOT")+" " if canvas.en else "卫士 ")+hud._dist_text(d)
	const PX:=14
	var width:float=f.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,PX).x
	var xy:Vector2=pt-Vector2(roundf(width*.5),13.)
	xy.x=clampf(xy.x,2.,maxf(2.,canvas.size.x-width-2.))
	var box:=Rect2(xy-Vector2(2,14),Vector2(width+4.,18.))
	for prev in canvas.occupied:
		if box.intersects(prev):
			xy.y=pt.y+24.
			box.position.y=xy.y-14.
			break
	canvas.occupied.append(box)
	canvas.occupied.append(Rect2(pt-Vector2(10.,10.),Vector2(20.,20.)))
	var diamond:=PackedVector2Array([pt+Vector2.UP*7.,pt+Vector2.RIGHT*7.,pt+Vector2.DOWN*7.,pt+Vector2.LEFT*7.,pt+Vector2.UP*7.])
	canvas.draw_polyline(diamond,PodPickup.MARK_EDGE,4.,true)
	canvas.draw_polyline(diamond,PodPickup.MARK_COL,2.,true)
	canvas.draw_string_outline(f,xy,label,HORIZONTAL_ALIGNMENT_LEFT,-1,PX,3,PodPickup.MARK_EDGE)
	canvas.draw_string(f,xy,label,HORIZONTAL_ALIGNMENT_LEFT,-1,PX,PodPickup.MARK_COL)

