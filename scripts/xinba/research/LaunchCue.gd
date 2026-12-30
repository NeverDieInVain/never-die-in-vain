extends Control
## Read the player's live rack. The stock input, lock list and ammo pool stay authoritative.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const YELLOW:=Color("ffda52")
const GREEN:=Color("6aff9b")
const STATES_ZH:=["","开盖中","搜索中","可发射","发射中","无余弹","禁止发射","锁定中"]
const STATES_EN:=["","OPENING","SEARCH","READY","FIRING","EMPTY","HOLD","LOCKING"]
const LABELS:={"phenix":["不死鸟","Phenix"],"r376m":["R-376M","R-376M"],"aim54cpp":["AIM-54CPP","AIM-54CPP"],"pod16":["92 式","TYPE 92"],"mltms18":["MLTMS-18","MLTMS-18"],"xb_r77":["R-77","R-77"],"xb_bmpt54":["AIM-54CPP","AIM-54CPP"]}
var pilot
var state:=-1
var title:=""
var status:=""
var fill:=-1
var text_font:Font
var english:=false
var rounds:=[0,0]
var per:=0
var style:=-1
var shortcut:=""
var rear:=false
var extra:=false
var shade:=Color.WHITE
var key_poll:=0.

func setup(xp,hud)->void:
	pilot=xp
	name="MissileLaunchCue"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	hide()
	hud.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(dt:float)->void:
	var hud=get_parent()
	var world=get_tree().current_scene
	if not is_instance_valid(world) or not is_instance_valid(pilot) or pilot.results or pilot.board.expanded or not hud.is_visible_in_tree() or world.get("_no_hud") or world.get("paused"):
		hide()
		return
	var map=hud.get("tac")
	if is_instance_valid(map) and map.is_visible_in_tree():
		hide()
		return
	var p=world.get("player")
	var w=world.get("weapons")
	var rack=w.get("pauldron") if is_instance_valid(w) else null
	if not is_instance_valid(rack) or not rack.has_method("xb_indicator") or not is_instance_valid(p) or not p.alive or p.phase!="mech" or rack._used.size()!=2 or rack.id not in LABELS:
		hide()
		return
	var next:int=rack.xb_indicator()
	if next>0 or state>0:queue_redraw()
	var en:=bool(pilot.account.data.en)
	var tag:String=LABELS[rack.id][int(en)]
	if rack.p100!=null and rack.p100.detached:tag="MICRO" if en else "小导弹"
	var steps:int=clampi(roundi(rack.aperture*40.),0,40) if next==1 else (40 if next in [3,4] else 0)
	var theme_id:=2 if hud.get("lore") else (1 if hud.get("fan") else 0)
	var l:=maxi(0,rack.per-rack._used[0])
	var r:=maxi(0,rack.per-rack._used[1])
	var pylons:bool=not rack.integrated and w.pintle_load not in ["","none","bare","dualsword"]
	var inner:bool=is_instance_valid(w.model) and w.model.style_id()=="t94p3"
	key_poll-=dt
	var key:=shortcut
	if key_poll<=0. or not visible or tag!=title:
		var native:String=rack.xb_native_text()
		var i:=native.find("[")
		var j:=native.find("]",i+1)
		key=native.substr(i,j-i+1) if i>=0 and j>i else ("MSL" if en else "导弹")
		key_poll=.5
	if visible and state==next and title==tag and steps==fill and en==english and style==theme_id and rounds[0]==l and rounds[1]==r and per==rack.per and key==shortcut and rear==pylons and extra==inner:return
	text_font=hud.get("_font_over")
	if not text_font:text_font=pilot.board.bold
	style=theme_id
	state=next
	english=en
	title=tag
	rounds[0]=l
	rounds[1]=r
	per=rack.per
	shortcut=key
	rear=pylons
	extra=inner
	status=(STATES_EN if en else STATES_ZH)[state]
	fill=steps
	shade=(Color(.44,1.,.95,.88) if style==2 else hud.CYAN) if state==0 else (GREEN if state in [3,4] else YELLOW)
	show()
	queue_redraw()

# Ring Sight reserves a permanent line below the right-hand display.
func combined()->String:
	if style!=1:return ""
	return shortcut+("  MISSILES  " if english else "  导弹合计  ")+"%d / %d"%[rounds[0]+rounds[1],per*2]

func _label(at:Vector2,s:String,width:float,px:int,tone:Color,align:=HORIZONTAL_ALIGNMENT_CENTER,shadow:=false)->void:
	s=XT.shown(s,english)
	while px>10 and text_font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:px-=1
	if shadow:draw_string_outline(text_font,at,s,align,width,px,2,Color(.015,.05,.075,.68))
	draw_string(text_font,at,s,align,width,px,tone)

func _progress(at:Vector2,width:float)->void:
	if state!=1:return
	draw_rect(Rect2(at,Vector2(width,2)),Color(shade,.24))
	draw_rect(Rect2(at,Vector2(roundf(width*fill/40.),2)),shade)

func _draw()->void:
	if not text_font or state<0:return
	if state>0:
		var scene=get_tree().current_scene
		var guns=scene.get("weapons") if is_instance_valid(scene) else null
		if is_instance_valid(guns) and is_instance_valid(guns.pauldron):
			var lock=guns.missile_lock
			if is_instance_valid(lock) and lock.has_method("_xb_aim") and lock.pk==guns.pauldron.pk and lock.holds(0):
				preload("res://scripts/xinba/research/LockSight.gd").paint(lock,self,text_font,size,scene,guns.pauldron)
	for i in 2:
		if style==2:_lore(i)
		elif style==1:_ring(i)
		else:_standard(i)

func _standard(i:int)->void:
	var cx:=roundf(size.x*.5)
	var dx:=minf(150.,floorf(size.x*.185))
	var limit:=minf(196.,dx*2.-86.)
	var y:=size.y-(148. if extra else (168. if rear else 188.))
	if size.y<780. and absf(size.y-168.-(size.y*.5+188.))<18.:y+=20.
	var x:=cx+(-dx if i==0 else dx)
	_label(Vector2(x-limit*.5,y),title+"  %d / %d"%[rounds[i],per],limit,15,shade,HORIZONTAL_ALIGNMENT_CENTER,true)
	if i==0:
		var line:=shortcut if state==0 else status
		if state!=0:draw_rect(Rect2(cx-42.,y-15.,84.,20.),Color(.01,.06,.08,.64))
		_label(Vector2(cx-41.,y),line,82.,15,shade,HORIZONTAL_ALIGNMENT_CENTER,true)
		_progress(Vector2(cx-42.,y+3.),84.)

func _ring(i:int)->void:
	var x:=24. if i==0 else size.x-288.
	var y:=size.y-(338. if rear else 286.)
	var tone:=Color(shade,.85 if state==0 else 1.)
	draw_rect(Rect2(x,y,264.,34.),Color(.018,.07,.103,.57))
	draw_rect(Rect2(x,y,264.,34.),tone,false,2. if state else 1.)
	var badge:=("MSL" if english else "导弹") if state==0 else status
	badge=XT.shown(badge,english)
	var bw:=clampf(text_font.get_string_size(badge,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x+12.,70.,150.)
	var bx:=x+264.-bw if i==0 else x
	draw_rect(Rect2(bx,y-13.,bw,13.),tone)
	_label(Vector2(bx,y-2.),badge,bw,11,Color("061821"))
	_label(Vector2(x+5.,y+22.),title+"  %d / %d"%[rounds[i],per],254.,15,tone)
	_progress(Vector2(x+1.,y+32.),262.)

func _lore(i:int)->void:
	var off:=64. if rear else 40.
	var y:=size.y-(231. if rear else 145.)
	if extra:
		off=88.
		y-=43. if size.y<766. else 86.
	var pts:=PackedVector2Array([Vector2(off,y),Vector2(off+312.,y),Vector2(off+300.,y+39.),Vector2(off,y+39.)])
	if i==1:
		for j in pts.size():pts[j].x=size.x-pts[j].x
	draw_colored_polygon(pts,Color(0.,.065,.08,.76) if state==0 else Color(.012,.11,.13,.88))
	pts.append(pts[0])
	draw_polyline(pts,Color(shade,.46 if state==0 else 1.),1. if state==0 else 2.)
	var x:=off+2. if i==0 else size.x-off-74.
	var bar:=Rect2(x,y+22.,72.,15.)
	draw_rect(bar,Color(shade,.11))
	var fraction:=float(rounds[i])/maxi(1,per)
	draw_rect(Rect2(x+(72.*(1.-fraction) if i else 0.),y+22.,72.*fraction,15.),Color(shade,.15))
	draw_rect(bar,Color(shade,.46),false)
	var align:=HORIZONTAL_ALIGNMENT_LEFT if i==0 else HORIZONTAL_ALIGNMENT_RIGHT
	_label(Vector2(x+4.,y+22.),str(rounds[i]),64.,21,shade,align)
	_label(Vector2(x+4.,y+34.),"/ "+str(per),64.,11,shade,align)
	var base:=off+79. if i==0 else size.x-off-294.
	var label:=base if i==0 else base+92.
	var key:=base+123. if i==0 else base
	_label(Vector2(label,y+26.),title,123.,16,shade)
	var msg:=("MSL" if english else "导弹") if state==0 else status
	_label(Vector2(key,y+25.),shortcut+" "+msg,92.,14,shade)
	_progress(Vector2(key,y+33.),92.)
