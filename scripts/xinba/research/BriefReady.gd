
extends Control
const XT := preload("res://scripts/xinba/xinba_text.gd")
# Read the original sortie state. Character instances and player slots come
# from the lobby, not the slot order in the tactical flight.
var shown:Dictionary={}
var host
var net
var hall
var room
var english:=false
var size_px:=14
var badge:=StyleBoxFlat.new()

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	hall=get_parent()
	net=get_node("/root/Net")
	room=hall.get_node_or_null("IsoRoom_briefing_v2")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_priority=1500
	badge.bg_color=Color("092923ed")
	badge.border_color=Color("77e8bddb")
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(4)

func _place(points:Dictionary,slot:int,actor:Node3D,cam:Camera3D)->void:
	if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.is_visible_in_tree():return
	# A seated pilot's name is about 1.17 m above the chair origin.
	var top:=actor.global_position+Vector3.UP*1.27
	if cam.is_position_behind(top):return
	var screen:=cam.unproject_position(top)
	if not get_viewport_rect().has_point(screen):return
	var here:=get_global_transform_with_canvas().affine_inverse()*screen
	here.y-=size_px*1.35
	points[slot]=here.round()

func _positions()->Dictionary:
	var points:={}
	if not is_instance_valid(room) or not is_instance_valid(net) or not net.online():return points
	if not is_instance_valid(hall.room) or hall.room!=room or not is_instance_valid(hall.flow):return points
	var cam:=get_viewport().get_camera_3d()
	if not is_instance_valid(cam) or not is_instance_valid(hall.net):return points
	var f=hall.flow
	if f.phase=="idle":return points
	var briefing:bool=f.phase=="briefing"
	var mine:bool=f.pre_ready.get(net.my_slot,f.is_ready) if briefing else f.is_ready
	if mine and hall.flow_me_seated():_place(points,net.my_slot,hall.her,cam)
	if f.readies.is_empty() and (not briefing or f.pre_ready.is_empty()):return points
	for slot in hall.flow_seated_others():
		if not net.roster.has(slot) or not hall.net.others.has(slot):continue
		var ready_now:bool=f.readies.get(slot,false)
		if briefing:ready_now=f.pre_ready.get(slot,ready_now)
		if not ready_now:continue
		_place(points,slot,hall.net.others[slot].w,cam)
	return points

func _process(_dt:float)->void:
	if not is_instance_valid(host) or not is_instance_valid(host.board):return
	var en:bool=host.account.data.en
	var px:=clampi(roundi(get_viewport_rect().size.y*.016),12,24)
	var dirty:=en!=english or px!=size_px
	english=en
	size_px=px
	var points:=_positions()
	if dirty or points!=shown:
		shown=points
		queue_redraw()

func _draw()->void:
	if shown.is_empty() or not is_instance_valid(host) or not is_instance_valid(host.board):return
	var face:Font=host.board.bold
	if not is_instance_valid(face):return
	var label:=XT.shown("READY") if english else "准备完毕"
	var extent:=face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px)
	var box:=Vector2(ceilf(extent.x+size_px*1.05),ceilf(extent.y+size_px*.28))
	var lift:=(face.get_ascent(size_px)-face.get_descent(size_px))*.5
	var occupied:Array[Rect2]=[]
	for slot in shown:
		var rect:=Rect2((shown[slot]-box*.5).round(),box)
		for n in occupied.size():
			var offset:=0.
			for other in occupied:
				if other.grow(1.).intersects(rect):
					offset=maxf(offset,rect.end.y-other.position.y+2.)
			if offset<=0.:break
			rect.position.y-=offset
		occupied.append(rect)
		draw_style_box(badge,rect)
		draw_string(face,Vector2(rect.position.x,roundf(rect.get_center().y+lift)),label,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,size_px,Color("9effd7"))
