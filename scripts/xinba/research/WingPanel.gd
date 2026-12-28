extends Control
## A small companion column attached to the native HUD, in its UI coordinates.
const CAPACITY := preload("res://scripts/xinba/research/SpecialHit.gd").MAX_PILOTS
var pilot
var scene
var hud
var order:Array[int]=[]
var labels:Dictionary={}
var rects:Array[Rect2]=[]
var _next:=0.
var _top:=-1.
var _step:=-1.
var _size:=Vector2.ZERO
var _en:=false
var _lore:=false
var _font:Font

func setup(xp,sc,h):
	pilot=xp
	scene=sc
	hud=h
	name="XinbaWingModels"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	process_priority=210
	h.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _model(actor):
	if not is_instance_valid(actor):return null
	var m=actor.get("model")
	return m if is_instance_valid(m) else actor.get("mech")

func _label(slot:int,model)->String:
	var id:=""
	# A peer may be rendered with the fallback body until its Mod loads.
	# The stock lobby transmits the selected style before the fallback (~).
	if pilot.net.online() and slot!=scene.player.slot:
		var wire=pilot.net.liveries.get(slot)
		if wire is String and wire.contains("|"):
			var advertised:String=pilot.account.key_for(wire.get_slice("|",1).get_slice("~",0))
			if pilot.account.entries.has(advertised):id=advertised
	if id.is_empty() and is_instance_valid(model) and model.has_method("style_id"):
		id=pilot.account.key_for(str(model.style_id()))
	if pilot.account.entries.has(id):return pilot.board._label(id)
	if not id.is_empty():return id.to_upper().left(14)
	return labels.get(slot,"—")

func _refresh():
	var models:={}
	var own:int=scene.player.slot
	if own in range(1,CAPACITY+1):models[own]=scene.player_model
	for w in pilot.game.wing:
		if not is_instance_valid(w) or w.get("hostile")==true:continue
		var slot=w.get("slot")
		if slot is int and slot in range(1,CAPACITY+1) and slot!=own:models[slot]=_model(w)
	var remotes=scene.get("remotes")
	if remotes is Dictionary:
		for slot in remotes:
			if slot is int and slot in range(1,CAPACITY+1) and slot!=own and is_instance_valid(remotes[slot]) and remotes[slot].get("hostile")!=true:
				models[slot]=_model(remotes[slot])
	var seats:Array[int]=[]
	var text:={}
	for slot in range(1,CAPACITY+1):
		if not models.has(slot):continue
		seats.append(slot)
		text[slot]=_label(slot,models[slot])
	# Wait out a partial roster update instead of assigning a name to the wrong row.
	var complete:=false
	if pilot.net.online() and seats.size()>4 and seats.size()==pilot.net.sortie_group.size():
		complete=true
		for s in seats:
			if not pilot.net.sortie_group.has(s):
				complete=false
				break
	if not complete and seats.size()!=hud._roster_n():
		seats.clear()
		text.clear()
	var top:float=hud.roster_top()
	var step:float=hud._roster_step()
	if labels==text and _top==top and _step==step and _size==size:return
	_top=top
	_step=step
	_size=size
	labels=text
	order=seats
	_font=hud.get("_font_over")
	if not _font:_font=ThemeDB.fallback_font
	queue_redraw()

func _process(dt):
	var tac=hud.get("tac")
	var show_now:bool=hud.is_visible_in_tree() and not pilot.results and not pilot.board.expanded and scene.get("_no_hud")!=true and is_instance_valid(scene.get("player")) and not (is_instance_valid(tac) and tac.is_visible_in_tree())
	if not show_now:
		hide()
		return
	_next-=dt
	if not visible or _next<=0. or pilot.account.data.en!=_en or hud.lore!=_lore or size!=_size:
		_en=pilot.account.data.en
		_lore=hud.lore
		_next=.25
		_refresh()
		show()

func _draw():
	rects.clear()
	if order.is_empty() or not _font:return
	var width:=70.
	var height:=minf(26.,_step-3.)
	var nominal:=mini(14,floori(height-3.))
	for slot in order:width=maxf(width,ceilf(_font.get_string_size(labels[slot],HORIZONTAL_ALIGNMENT_LEFT,-1,nominal).x)+18.)
	width=minf(width,110.)
	for row in order.size():
		var text:String=labels[order[row]]
		var rect:=Rect2(234.,roundf(_top+row*_step-height*.5-1.),width,height)
		rects.append(rect)
		draw_rect(rect,Color("091522dc"))
		var px:=nominal
		while px>10 and _font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width-10.:px-=1
		var baseline:=roundf((rect.size.y+_font.get_ascent(px)-_font.get_descent(px))*.5)
		draw_string(_font,rect.position+Vector2(0,baseline),text,HORIZONTAL_ALIGNMENT_CENTER,width,px,Color("a2edf6"))
