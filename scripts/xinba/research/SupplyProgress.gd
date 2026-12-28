extends Control
## Client-only fallback. Never write to the HUD, delivery state or service clocks.
const GREEN:=Color("#78f4ac")
var ratio:=-1.
var label:=""
var font:Font

func _ready()->void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_priority=120
	font=get_parent().xp.board.bold
	hide()

func _process(_dt:float)->void:
	var o=get_parent()
	ratio=-1.
	if o.session!=0 and is_instance_valid(o.scene) and not o.xp.results and not o.xp.board.expanded:
		var hud=o.scene.get("hud")
		var unit=o.scene.get("player")
		if is_instance_valid(hud) and hud.is_visible_in_tree() and is_instance_valid(unit) and unit.alive and unit.phase=="mech":
			var native=hud.get("supply")
			if not (native is Dictionary and float(native.get("prog",-1.))>=0.):
				_sample(o,unit.slot)
	if ratio>=0. and o.map.is_open():ratio=-1.
	if visible!=(ratio>=0.):visible=ratio>=0.
	if visible:queue_redraw()

func _sample(o,slot:int)->void:
	var post=o.post
	if is_instance_valid(post) and post.get("_bay_t")!=null and post._bay_t>0. and not post._bay_done:
		label=tr("FORWARD COMMAND POST") if not TranslationServer.get_locale().begins_with("zh") else "前线指挥所  ·  整备中"
		ratio=post._bay_t/post.FCP_SERVICE_S
		return
	var story=o.scene.get("story")
	var rs=story.get("rs") if is_instance_valid(story) else null
	if _resupply(rs,slot):return
	if o.fx!=null and o.fx.rs!=rs:_resupply(o.fx.rs,slot)

func _resupply(rs,slot:int)->bool:
	if not is_instance_valid(rs):return false
	var i:int=rs.my_bay
	if i<0 and rs._opening.is_empty():return false
	var zh:=TranslationServer.get_locale().begins_with("zh")
	if i>=0 and i<rs.bays.size():
		var bay:Dictionary=rs.bays[i]
		if bay.slot==slot and bay.ph in [1,2,3,4]:
			label="补给车队  ·  整备中" if zh else tr("RELOADING FRAME")
			ratio=_bay_progress(rs,bay)
			return true
	for k in rs._opening:
		var pair=rs._opening[k]
		if pair.size()<2 or pair[0]!=slot or k<0 or k>=rs.drops.size():continue
		if rs.drops[k].state!="landed":continue
		label="补给箱  ·  开启中" if zh else tr("SUPPLY CONTAINER")
		ratio=float(rs._open_t.get(k,pair[1]))/rs.OPEN_S
		return true
	return false

func _bay_progress(rs,b:Dictionary)->float:
	if b.ph==1:return b.t/rs.T_CLAMP
	var mags:float=rs.T_MAG*b.plan.mags
	var shells:float=rs.T_SHELLS if b.plan.shells>0. else 0.
	var total:float=rs.T_CLAMP+mags+shells+b.plan.prop/rs.PROP_RATE
	var elapsed:float=rs.T_CLAMP
	match b.ph:
		2:elapsed+=rs.T_MAG*b.got.mags+b.t
		3:elapsed+=mags+b.t
		4:elapsed+=mags+shells+b.got.prop/rs.PROP_RATE
	return elapsed/total

func _draw()->void:
	if ratio<0. or not font:return
	var k:=minf(size.x/1440.,size.y/900.)
	var top:=Vector2((size.x-534.*k)*.5,size.y*.272).round()
	var box:=Rect2(top,Vector2(534,78)*k)
	draw_rect(box,Color("#04161df1"))
	draw_rect(box,GREEN,false,maxf(1.,1.5*k))
	var base:=top+Vector2(18,35)*k
	var amount:=clampf(ratio,0.,1.)
	var percentage:=str(floori(amount*100.))+"%"
	var fs:=maxi(12,roundi(21*k))
	draw_string(font,base,label,HORIZONTAL_ALIGNMENT_LEFT,390.*k,fs,Color("#e8fff8"))
	draw_string(font,base+Vector2(395,0)*k,percentage,HORIZONTAL_ALIGNMENT_RIGHT,103.*k,maxi(14,roundi(26*k)),GREEN)
	var track:=Rect2(top+Vector2(18,49)*k,Vector2(498,13)*k)
	draw_rect(track,Color("#2d4949"))
	track.size.x*=amount
	draw_rect(track,GREEN)
