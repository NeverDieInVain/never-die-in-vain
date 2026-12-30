extends Control
## This strip uses the stock map's cyan / amber / green symbology.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const CYAN:=Color("#60dafa")
const WHITE:=Color("#d4f7ff")
const MUTED:=Color("#86aebd")
const GOLD:=Color("#ffb53a")
const GREEN:=Color("#67f5ae")
const INK:=Color("#041621f4")
const R:=[500.,1000.,180.,0.,110.]
const CH:=["炮火支援","AL 弹覆盖","空投支援","跟随","防守"]
const EN:=["Artillery","AL cover","Airdrop","Follow","Defend"]
const CH_HINT:=["10 秒 · 500 米","10 秒 · 1 公里","20 秒 · 仅一次","AI 菱形编队","AI 前往驻守"]
const EN_HINT:=["10 s · 500 m","10 s · 1 km","20 s · once","AI diamond","AI hold"]
var o
var area:Control
var bar:Control
var strip:=Rect2()
var cells:Array[Rect2]=[]
var ui:=1.
var f:Font
var bold:Font

func setup(orders)->void:
	o=orders
	f=o.xp.board.font
	bold=o.xp.board.bold
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	area=Control.new()
	area.mouse_filter=MOUSE_FILTER_IGNORE
	area.clip_contents=true
	add_child(area)
	area.draw.connect(_areas)
	bar=Control.new()
	bar.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(bar)
	bar.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bar.draw.connect(_buttons)
	hide()

func show_orders()->void:
	var m:Rect2=o.map.map_rect()
	if m.size.x<100. or m.size.y<80.:
		hide()
		return
	area.position=m.position
	area.size=m.size
	ui=minf(m.size.x/1354.,m.size.y/825.)
	var w:=minf(m.size.x*.565,780.*ui)
	var h:=92.*ui
	strip=Rect2(Vector2(m.get_center().x-w*.5,m.end.y-h-10.*ui).round(),Vector2(w,h).round())
	cells.clear()
	var step:float=(strip.size.x-19.*ui)/5.
	for i in 5:
		var gap:=9.*ui if i>2 else 0.
		cells.append(Rect2(strip.position+Vector2(6.*ui+step*i+gap,30.*ui),Vector2(step-3.*ui,55.*ui)).abs())
	show()
	area.queue_redraw()
	bar.queue_redraw()

func hit(p:Vector2)->int:
	for i in cells.size():
		if cells[i].has_point(p):return i
	return -1

func _label(node:Control,box:Rect2,value:String,fs:float,col:Color,align:=HORIZONTAL_ALIGNMENT_LEFT,heavy:=false)->void:
	value=XT.shown(value,o.en)
	var font:Font=bold if heavy else f
	var n:=maxi(9,roundi(ui*fs))
	while n>9 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x>box.size.x:n-=1
	var base:=box.get_center().y+(font.get_ascent(n)-font.get_descent(n))*.5
	node.draw_string(font,Vector2(box.position.x,base).round(),value,align,floorf(box.size.x),n,col)

func _name(i:int)->String:
	return EN[i] if o.en else CH[i]

func _timer(left:float)->String:
	var v:=maxi(0,ceili(left-.00001))
	return "%d:%02d"%[floori(v/60.),v%60]

func _buttons()->void:
	bar.draw_rect(strip,INK)
	bar.draw_rect(strip,Color("#4797ab"),false,maxf(1.,ui))
	var x:=strip.position.x+11.*ui
	var y:=strip.position.y
	var h:=29.*ui
	var cp:String=("CP  " if o.en else "命令点  ")+(str(o.points) if o.synced else "—")
	_label(bar,Rect2(x,y,115.*ui,h),cp,16,GREEN,HORIZONTAL_ALIGNMENT_LEFT,true)
	if o.synced:_label(bar,Rect2(x+113.*ui,y,120.*ui,h),"+1   "+_timer(o.recharge-o.clock),14,CYAN)
	var msg:String
	var color:=MUTED
	if not o.synced:msg="Synchronizing" if o.en else "同步中"
	elif o.tip_until>o.clock:
		msg=o.tip
		color=GOLD
	elif o.selected>=0:
		msg=(_name(o.selected)+"   /   ")+("Click map to mark  ·  RMB cancel" if o.en else "点击地图指定位置  ·  右键取消")
		color=GOLD
	elif o.formation_tier>=0:
		msg="F-47  ·  AI +1" if o.en else "编队  ·  AI +1 级"
		if o.formation_tier>0:msg+=("  ·  CP +" if o.en else "  ·  回点 +")+str(o.F47_RATE_TEXT[o.formation_tier])
		if not o.host:msg+=("  ·  Host only" if o.en else "  ·  仅房主可下令")
		color=CYAN
	elif not o.host:msg="Host commands only" if o.en else "仅房主可下令"
	else:msg="AL 3 CP  ·  Others 1 CP  ·  120 s cooldown" if o.en else "AL 消耗 3 点  ·  其余每项 1 点  ·  独立冷却 120 秒"
	_label(bar,Rect2(x+235.*ui,y,strip.size.x-257.*ui,h),msg,14,color,HORIZONTAL_ALIGNMENT_RIGHT)
	var hover:=hit(get_viewport().get_mouse_position())
	for i in 5:
		var b:=cells[i]
		var active:bool=o.selected==i
		var ready:bool=o.host and o.synced and o.left(i)==0 and (i!=2 or not o.used) and o.points>=o.COST[i]
		var light:bool=ready and hover==i and o.host
		var border:=GOLD if active else (WHITE if light else (CYAN if ready and o.host else Color("#345969")))
		bar.draw_rect(b,Color("#48331b") if active else (Color("#15526b") if light else (Color("#0b3042") if ready else Color("#081f2b"))))
		bar.draw_rect(b,border,false,maxf(1.,ui))
		var ink:=GOLD if active else (WHITE if ready else MUTED)
		var sub:String=EN_HINT[i] if o.en else CH_HINT[i]
		if not o.synced:sub="—"
		elif i==2 and o.used:sub="Used" if o.en else "已使用"
		elif o.left(i)>0:sub=("CD   " if o.en else "冷却   ")+_timer(o.left(i))
		_icon(i,b.position+Vector2(19.,27.)*ui,border if ready and o.host else MUTED)
		var w:=b.size.x-41.*ui
		_label(bar,Rect2(b.position+Vector2(35.,4.)*ui,Vector2(w,25.*ui)),_name(i),17,ink,HORIZONTAL_ALIGNMENT_CENTER,true)
		_label(bar,Rect2(b.position+Vector2(35.,29.)*ui,Vector2(w,20.*ui)),sub,13,GOLD if active else (CYAN if ready else MUTED),HORIZONTAL_ALIGNMENT_CENTER)
		if o.left(i)>0:
			var t:float=clampf((o.deadlines[i]-o.clock)/120.,0.,1.)
			bar.draw_rect(Rect2(b.position.x,b.end.y-2.*ui,b.size.x*t,2.*ui),CYAN)

func _icon(kind:int,c:Vector2,col:Color)->void:
	var l:=maxf(1.,1.5*ui)
	if kind==0:
		bar.draw_arc(c,8.*ui,0.,TAU,32,col,l,true)
		for i in 4:
			var v:=Vector2.RIGHT.rotated(i*PI*.5)*ui
			bar.draw_line(c+v*5.,c+v*12.,col,l,true)
		bar.draw_circle(c,1.7*ui,col)
	if kind==1:
		for i in 3:
			var p:=c+Vector2(0.,6.*(i-1))*ui
			bar.draw_polyline(PackedVector2Array([p+Vector2(-11,2)*ui,p+Vector2(-4,-2)*ui,p+Vector2(4,2)*ui,p+Vector2(11,-2)*ui]),col,l,true)
	if kind==2:
		var at:=c-Vector2(0.,2.)*ui
		bar.draw_arc(at,11.*ui,PI,TAU,24,col,l,true)
		bar.draw_line(at-Vector2(11,0)*ui,at+Vector2(11,0)*ui,col,l,true)
		for i in [-1,1]:bar.draw_line(at+Vector2(i*10,0)*ui,c+Vector2(i*3,5)*ui,col,l,true)
		bar.draw_rect(Rect2(c+Vector2(-4,5)*ui,Vector2(8,6)*ui),col,false,l)
	if kind==3:
		for v in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
			var p:Vector2=c+v*ui*8.
			bar.draw_polyline(PackedVector2Array([p+Vector2(-3,2)*ui,p-Vector2(0,2)*ui,p+Vector2(3,2)*ui]),col,l,true)
	if kind==4:
		var pts:=PackedVector2Array()
		for v in [Vector2(0,-11),Vector2(9,-7),Vector2(8,4),Vector2(0,12),Vector2(-8,4),Vector2(-9,-7),Vector2(0,-11)]:pts.append(c+v*ui)
		bar.draw_polyline(pts,col,l,true)

func _areas()->void:
	for z in o.zones.values():
		var at:Vector2=o.map.project(z.at)
		if at.is_finite():_ring(at,z.kind,z.due,false)
	var mouse:=get_viewport().get_mouse_position()
	if o.selected>=0 and not strip.has_point(mouse) and area.get_rect().has_point(mouse):
		_ring(mouse,o.selected,0.,true)

func _ring(pixel:Vector2,kind:int,due:float,preview:bool)->void:
	var p:=pixel-area.position
	var r:float=maxf(8.*ui,o.map.project(Vector3.ZERO).distance_to(o.map.project(Vector3(R[kind],0.,0.))))
	if not Rect2(-Vector2.ONE*r,area.size+Vector2.ONE*r*2.).has_point(p):return
	var col:Color=[GOLD,CYAN,GREEN,WHITE,WHITE][kind]
	var l:=maxf(1.,ui*1.6)
	area.draw_circle(p,r,Color(col,.06 if preview else .13))
	if preview:
		for i in 24:area.draw_arc(p,r,i*TAU/24.,(i+.55)*TAU/24.,8,col,l,true)
	else:area.draw_arc(p,r,0.,TAU,96,col,l,true)
	area.draw_line(p-Vector2.RIGHT*6.*ui,p+Vector2.RIGHT*6.*ui,col,l,true)
	area.draw_line(p-Vector2.DOWN*6.*ui,p+Vector2.DOWN*6.*ui,col,l,true)
	var msg:=_name(kind)
	if not preview and kind!=4:
		if due>o.clock+.00001:msg+="   T−"+str(ceili(due-o.clock-.00001))+" s"
		elif kind==1:msg+="   "+_timer(due+120.-o.clock)
	msg=XT.shown(msg,o.en)
	var width:=bold.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(9,roundi(14.*ui))).x+16.*ui
	var box:=Rect2(p+Vector2(12.,-32.)*ui,Vector2(width,23.*ui))
	if box.end.x>area.size.x:box.position.x=p.x-box.size.x-12.*ui
	if box.position.y<0:box.position.y=p.y+12.*ui
	area.draw_rect(box,INK)
	_label(area,box,msg,14,col,HORIZONTAL_ALIGNMENT_CENTER,true)

