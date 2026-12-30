extends RefCounted
const XT := preload("res://scripts/xinba/xinba_text.gd")
const InnerSlots = preload("res://scripts/xinba/research/InnerSlots.gd")
## Read-only instruments for native auxiliary guns and asymmetric missile fits.
const FRAME := "t94p3"
const INPUT := [&"fire_l",&"fire_r"]
const STANDARD := "type87v3"
var slots := [{},{}]
var _weapon_id := 0
var _frame := -1
var _mode := 0
var _verbose := "--qg-log" in OS.get_cmdline_user_args()
var _counter:InnerReadout
var _titles:=[{},{}]

class InnerReadout extends Control:
	var scene
	var pilot
	var cells:=[]
	var live:=false
	var lore:=false
	var en:=false
	var alt:=0
	var shell:=""
	var outer_alt:=0
	var attached:=true
	var tomcat_mode:=false
	var pods_active:=false

	func _process(_dt:float):
		var hud=scene.get("hud")
		var tac=hud.get("tac") if is_instance_valid(hud) else null
		var w=scene.get("weapons")
		visible=attached and is_instance_valid(hud) and hud.is_visible_in_tree() and scene.get("_no_hud")!=true and not (is_instance_valid(tac) and tac.is_visible_in_tree()) and not pilot.results and not pilot.board.expanded and is_instance_valid(w) and is_instance_valid(w.model) and w.model.style_id()==("f14" if tomcat_mode else FRAME) and is_instance_valid(scene.get("player")) and scene.player.alive and scene.player.get("phase")=="mech"
		if visible and tomcat_mode:
			var active:=_paired_pods()
			if active!=pods_active:
				pods_active=active
				queue_redraw()
		if visible and lore!=bool(hud.get("lore")):
			lore=bool(hud.get("lore"))
			queue_redraw()

	func _paired_pods()->bool:
		if not tomcat_mode:return false
		var w=scene.get("weapons")
		var r=w.get("pauldron") if is_instance_valid(w) else null
		return is_instance_valid(r) and r.has_method("xb_owns_hud") and r.xb_owns_hud()

	func _draw():
		if cells.size()!=6:return
		var font:Font=ThemeDB.fallback_font
		var hud=scene.get("hud")
		if is_instance_valid(hud) and hud.get("_font_over"):font=hud.get("_font_over")
		var ui:=maxf(1.,minf(size.y/1080.,size.x/1920.))
		if lore:
			if _paired_pods():return
			for i in 2:
				if cells[4+i].is_empty():continue
				if tomcat_mode:_pod_side(font,i,cells[4+i])
				else:_side_panel(font,i,cells[4+i])
			return
		_compact(font,hud)

	# The stock 0.7.9 sight owns the mode prompt, hands and deployed
	# pintles. Keep its animated/reload states and the native HUD fade.
	func _compact(font:Font,hud):
		var cx:=roundf(size.x*.5)
		var spacing:=minf(150.,floorf(size.x*.21))
		var room:=minf(234.,spacing*2.-66.)
		var ready:=false
		var ink:Color=hud.CYAN
		var inactive:Color=hud.CYAN_DIM
		var amber:Color=hud.AMBER
		var other_pods:=_paired_pods()
		var line_y:=size.y-168.
		# The low-resolution flight link warning sits at h/2 + 188.
		if size.y<780. and absf(line_y-(size.y*.5+188.))<18.:line_y+=20.
		for i in 2:
			var left:=cx+(-spacing if i==0 else spacing)-room*.5
			var outer:Array=cells[2+i]
			if not live and not outer.is_empty() and not (other_pods and hud.get("fan")):
				_fit_name(font,Vector2(left,size.y-188.),_gun_label(outer,bool(outer_alt & (1<<i))),room,15,inactive,HORIZONTAL_ALIGNMENT_CENTER)
			if other_pods:continue
			var c:Array=cells[4+i]
			if c.is_empty():continue
			if tomcat_mode:
				ready=ready or c[2]
				var color:Color=ink if c[2] else inactive
				if c[6]:color=hud.RED
				elif c[5]:color=amber
				_fit_name(font,Vector2(left,line_y),c[0]+"  "+c[1],room,15,color,HORIZONTAL_ALIGNMENT_CENTER)
			else:
				_fit_name(font,Vector2(left,line_y),_gun_label(c,bool(alt & (1<<i))),room,15,ink if live else inactive,HORIZONTAL_ALIGNMENT_CENTER)
		if other_pods:return
		var tag:=("POD" if en else "导弹") if tomcat_mode else ("IN" if en else "内挂")
		var label_color:Color=amber if (ready if tomcat_mode else live) else inactive
		_fit_name(font,Vector2(cx-32.,line_y),tag,64.,14,label_color,HORIZONTAL_ALIGNMENT_CENTER)

	func _gun_label(c:Array,secondary:bool)->String:
		if secondary and c[2]!="–":
			var kind:String=(LABEL_EN if en else LABEL_ZH).get(shell,shell)
			return "120mm "+kind+"  "+str(c[2])
		var n:=str(c[1])
		if "+" in n:n=n.replace("+"," / ")+(" MAG" if en else " 匣")
		return str(c[0])+"  "+n

	# Extra pairs use the same edge, dark glass and lit cyan as a lore station.
	# Keep the dimensions in HUD coordinates like the original 0.7.9 weapon rows.
	func _glass(right:bool,x:float,y:float,on:bool)->Color:
		var pts:=PackedVector2Array()
		for p in [Vector2(x,y),Vector2(x+312.,y),Vector2(x+300.,y+39.),Vector2(x,y+39.)]:
			if right:p.x=size.x-p.x
			pts.append(p)
		draw_colored_polygon(pts,Color(0.,.28,.28,.88) if on else Color(0.,.065,.08,.76))
		pts.append(pts[0])
		draw_polyline(pts,Color(.08,.84,.76,.95 if on else .35),2. if on else 1.)
		return Color(.44,1.,.95,1. if on else .74)

	func _read_rounds(font:Font,right:bool,left:float,y:float,tone:Color,value:String,reserve:String,fraction:=0.):
		var x:=size.x-left-76. if right else left+2.
		var align:=HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
		var bar:=Rect2(x,y+22.,72.,15.)
		draw_rect(bar,Color(tone,.13))
		if fraction>0.:
			draw_rect(Rect2(x+(72.*(1.-fraction) if right else 0.),y+22.,72.*fraction,15.),Color(tone,.14))
		draw_rect(bar,Color(tone,.48),false,1.)
		_fit_name(font,Vector2(x+4.,y+22.),value,64.,21,tone,align)
		_fit_name(font,Vector2(x+4.,y+34.),reserve,64.,10,tone,align)

	func _pod_side(font:Font,i:int,c:Array):
		var on:bool=c[2]
		var right:=i==1
		var y:=size.y-231.
		var left:=64.
		var tone:=_glass(right,left,y,on)
		_read_rounds(font,right,left,y,tone,c[3],c[4],c[7])
		var caption:=size.x-left-293. if right else left+83.
		var state:Color=scene.hud.RED if c[6] else (scene.hud.AMBER if on or c[5] else tone)
		_fit_name(font,Vector2(caption,y+26.),c[0],137.,16,tone,HORIZONTAL_ALIGNMENT_CENTER)
		_fit_name(font,Vector2(caption+137.,y+25.),"[3] "+c[8],73.,13,state,HORIZONTAL_ALIGNMENT_CENTER)

	func _fit_name(font:Font,at:Vector2,s:String,width:float,px:int,ink:Color,align:int):
		s=XT.shown(s,en)
		while px>8 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width-1.:px-=1
		draw_string(font,at,s,align,width,px,ink)

	func _side_panel(font:Font,i:int,c:Array):
		var right:=i==1
		var side:="IN" if en else "内挂"
		var ammo:String=(LABEL_EN if en else LABEL_ZH).get(shell,shell)
		if c.size()>5 and c[5]:
			var left:=64.
			var y:=size.y-231.
			var tone:=_glass(right,left,y,live)
			_read_rounds(font,right,left,y,tone,str(c[1]).get_slice("+",0),str(c[3]))
			var caption:=size.x-left-293. if right else left+83.
			_fit_name(font,Vector2(caption,y+26.),side+"  AMWS-21/120 "+ammo,210.,15,tone,HORIZONTAL_ALIGNMENT_CENTER)
			return
		if size.y<766.:
			# One row clears the formation and safety chips at 720p.
			var y:=size.y-231.
			var x:=size.x-361. if right else 72.
			var tone:=_glass(right,64.,y,live)
			_fit_name(font,Vector2(x,y+26.),side+"  "+c[0],137.,14,tone,HORIZONTAL_ALIGNMENT_CENTER)
			_fit_name(font,Vector2(x+139.,y+26.),"36  "+str(c[1]).replace("+"," / "),85.,14,scene.hud.AMBER if live and not bool(alt & (1<<i)) else tone,HORIZONTAL_ALIGNMENT_CENTER)
			_fit_name(font,Vector2(x+226.,y+26.),"120 "+shell+" "+c[2],63.,14,scene.hud.AMBER if live and bool(alt & (1<<i)) else tone,HORIZONTAL_ALIGNMENT_CENTER)
			return
		for n in 2:
			var on:=live and bool(alt & (1<<i))==(n==1)
			var left:=76.-12.*n
			var y:=size.y-274.+43.*n
			var tone:=_glass(right,left,y,on)
			var label:String="36mm  "+c[0] if n==0 else "120mm  "+ammo
			_read_rounds(font,right,left,y,tone,str(c[n+1]).get_slice("+",0),str(c[3+n]))
			var caption:=size.x-left-293. if right else left+83.
			_fit_name(font,Vector2(caption+(0. if right else 42.),y+26.),label,168.,16,tone,HORIZONTAL_ALIGNMENT_CENTER)
			_fit_name(font,Vector2(caption+(168. if right else 0.),y+25.),side,42.,13,scene.hud.AMBER if on else tone,HORIZONTAL_ALIGNMENT_CENTER)

func _rounds(g:Dictionary,en:bool)->String:
	if g.get("reload",0.)>0.:return "RLD" if en else "装填"
	var text:=str(g.get("left",0))
	if not g.get("slug",false):text+="+"+str(g.get("spare",0))
	return text

func _title(raw:String,en:bool)->String:
	var cache:Dictionary=_titles[int(en)]
	if cache.has(raw):return cache[raw]
	# Registry labels are localized at setup. Also handle archived dual-language
	# labels and native guns without changing the stock weapon's loadout name.
	var pair:=raw.split(" / ",true,1)
	var text:=pair[-1 if en else 0].trim_prefix("AC ")
	if not en:
		text=text.replace("TYPE 87","87 式").replace("TYPE 82","82 式").replace(" SUPPORT"," 支援").replace("J-36 AC","歼-36").replace("J-11 AC","歼-11")
		if text in ["歼-36","歼-11"]:text+=" 双管炮"
	cache[raw]=text
	return text

func _cell(g:Dictionary,en:bool)->Array:
	if g.is_empty():return []
	var main:Dictionary=g.alt if g.get("slug",false) and g.has("alt") else g
	var name:=_title(str(main.get("name","")),en)
	var sub:Dictionary=g if g.get("slug",false) else g.get("alt",{})
	return [name,_rounds(main,en),_rounds(sub,en) if not sub.is_empty() else "–",int(main.get("mag",0))*int(main.get("spare",0)),int(sub.get("mag",0))*int(sub.get("spare",0)),main.get("mod","")=="amws120"]

var _names_epoch:=0
var _shell_id:=""
var _shell_alt:=-1
const SHELLS=preload("res://scripts/xinba/research/Ammo.gd")
const LABEL_ZH=SHELLS.LABEL_ZH
const LABEL_EN=SHELLS.LABEL_EN
var _language:=false

# Some 0.7.9 loadouts restore the bilingual string after the hangar closes.
# The compact native row shares a fixed width between name and ammo count.
func instrument(sc,xp,hud)->void:
	var w=sc.weapons
	if not is_instance_valid(w.get("model")) or not w.get("guns") is Dictionary:return
	var en:bool=xp.account.data.en
	var mode:String=xp.ammunition.mode
	var alt_mask:=int(w.alt_mode)+2*int(_mask(w))
	if _language!=en or _names_epoch!=w.get_instance_id() or Engine.get_process_frames()%15==0 or _shell_id!=mode or _shell_alt!=alt_mask:
		_shell_id=mode
		_shell_alt=alt_mask
		var label:String=(LABEL_EN if en else LABEL_ZH)[mode]
		_names_epoch=w.get_instance_id()
		_language=en
		for bank in ["arms","pintles","inner"]:
			if bank=="inner" and _weapon_id!=w.get_instance_id():continue
			var guns:Array=slots if bank=="inner" else w.guns.get(bank,[])
			for g in guns:
				if not g is Dictionary:continue
				var primary:Dictionary=g.alt if g.get("slug",false) and g.has("alt") else g
				xp.ammunition.bind_shell(g,en)
				if bank=="inner":continue
				if str(primary.get("calibre","")).to_lower().replace(" ","")=="120mm":
					if not primary.get("xb_t4",false):primary.name=("AMWS-21/120 " if primary.get("gs",{}).get("xb_id","")=="amws120" else "JF-120 ")+label
					continue
				var nm:=str(primary.get("name",""))
				if " / " in nm:primary["xb_long_name"]=nm
				elif primary.has("xb_long_name"):nm=primary.xb_long_name
				if " / " in nm:
					var pair:=nm.split(" / ",true,1)
					primary.name=pair[int(en)].replace("双管突击炮","双管炮")

var _tomcat:InnerReadout
func tomcat(sc,xp)->void:
	if DisplayServer.get_name()=="headless" or not is_instance_valid(sc.get("weapons")):return
	var w=sc.weapons
	var pods=xp.rack_ui.pods
	var rack=w.get("pauldron")
	if not is_instance_valid(rack) or not rack.has_method("xb_draw") or rack._used.size()!=2 or w.guns.get("arms",[]).size()!=2 or w.guns.get("pintles",[]).size()!=2:
		if is_instance_valid(_tomcat):_tomcat.attached=false
		return
	if not is_instance_valid(sc.get("hud")):return
	if not is_instance_valid(_tomcat) or _tomcat.scene!=sc or _tomcat.get_parent()!=sc.hud:
		_tomcat=InnerReadout.new()
		_tomcat.scene=sc
		_tomcat.pilot=xp
		_tomcat.tomcat_mode=true
		_tomcat.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_tomcat.name="TomcatAmmo"
		sc.hud.add_child(_tomcat)
		_tomcat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tomcat.attached=true
	var en:bool=xp.account.data.en
	var cells:=[[],[]]
	var mask:Array=xp.rack_ui.PAIRS.get(w.pintle_load,[false,false])
	for i in 2:
		var gun:Dictionary=w.guns.pintles[i]
		cells.append(_cell(gun,en) if mask[i] and not w.use_pintles and gun.get("ammo",0)>0 else [])
	for i in 2:
		var id:String=rack.id
		var cap:int=rack.per
		var n:=maxi(0,cap-int(rack._used[i]))
		var ready:bool=rack.aperture>=1.
		var moving:bool=rack.aperture>0. and not ready
		var status:="CLOSED" if en else "已合盖"
		if n==0:status="EMPTY" if en else "打空"
		elif moving:status="MOVING" if en else "开合中"
		elif ready:status="OPEN" if en else "已开盖"
		var prefix:String=(["L","R"] if en else ["左","右"])[i]
		var warn:bool=n==0
		var label:String=("Phenix" if en else "不死鸟") if id=="phenix" else pods.label(id)
		cells.append([prefix+"  "+label,"%d/%d  %s"%[n,cap,status],ready and n>0,str(n),status,moving,warn,float(n)/maxi(1,cap),("POD" if en else "导弹")])
	if _tomcat.cells==cells and _tomcat.live==w.use_pintles and _tomcat.en==en and _tomcat.shell==xp.ammunition.mode and _tomcat.outer_alt==_mask(w):return
	_tomcat.cells=cells
	_tomcat.en=en
	_tomcat.live=w.use_pintles
	_tomcat.shell=xp.ammunition.mode
	_tomcat.outer_alt=_mask(w)
	_tomcat.queue_redraw()

func _display(sc,xp,live:bool)->void:
	if DisplayServer.get_name()=="headless" or (slots[0].is_empty() and slots[1].is_empty()):return
	if not is_instance_valid(sc.get("hud")):return
	if not is_instance_valid(_counter) or _counter.scene!=sc or _counter.get_parent()!=sc.hud:
		_counter=InnerReadout.new()
		_counter.scene=sc
		_counter.pilot=xp
		_counter.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_counter.name="Phase3Ammo"
		sc.hud.add_child(_counter)
		_counter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var en:bool=xp.account.data.en
	var w=sc.weapons
	var cells:=[[],[]]
	var mask:Array=xp.rack_ui.PAIRS.get(w.pintle_load,[false,false])
	for i in 2:cells.append(_cell(w.guns.pintles[i],en) if mask[i] and not live else [])
	for i in 2:
		var cell:=_cell(slots[i],en)
		if not cell.is_empty():
			var spec:Dictionary=xp.account.gun_defs.get(str(slots[i].get("mod",slots[i].get("id","type87v3"))),{})
			cell[0]=("AMWS-21/120 "+xp.ammunition.mode) if cell[5] else spec.get("en" if en else "zh",cell[0])
		cells.append(cell)
	if _counter.shell==xp.ammunition.mode and _counter.cells==cells and _counter.live==live and _counter.alt==_mode and _counter.outer_alt==_mask(w) and _counter.en==en:return
	_counter.en=en
	_counter.shell=xp.ammunition.mode
	_counter.live=live
	_counter.cells=cells
	_counter.alt=_mode
	_counter.outer_alt=_mask(w)
	_counter.queue_redraw()


func observe(sc,xp,k:String):
	var w=sc.weapons
	if k!=FRAME or w.get("aux")==null or not w.aux.get("guns") is Array:
		if _weapon_id!=0:
			_weapon_id=0
			slots=[{},{}]
		return
	_weapon_id=w.get_instance_id()
	_mode=0
	var pair=[{},{}]
	for i in mini(w.aux.guns.size(),w.aux.arms.size()):
		var gun=w.aux.guns[i]
		if not gun is Dictionary or gun.is_empty():continue
		var side=int(w.aux.arms[i].side)
		if side in [0,1]:
			pair[side]=gun
			if w.xb_inner(i):_mode|=1<<side
	slots=pair
	if is_instance_valid(_counter):_counter.attached=not (pair[0].is_empty() and pair[1].is_empty())
	if w.guns.get("pintles",[]).size()==2:_display(sc,xp,w.use_pintles)

func _mask(w)->int:
	var f:Array=w.pintle_alts
	return (int(bool(f[0])) if f.size()>0 else 0) | (2 if f.size()>1 and f[1] else 0)
