extends Control
## T50-1: only expose charges through NDIV's own chaff magazine. The native
## chaff action, deploy(), replication and all cloud effects stay untouched.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const CAPACITY:=5
const INTERVAL:=1.0
var pilot
var game
var sid:=0
var style:=""
var fitted:=false
var remaining:=0
var cooldown:=0.0
var shown:=-1
var magazine
var ui_state:=-1

func _ready()->void:
	pilot=get_parent()
	game=get_node("/root/Game")
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	process_mode=PROCESS_MODE_PAUSABLE
	# Set the magazine before the stock mission samples the chaff action.
	process_physics_priority=-1750
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _physics_process(dt:float)->void:
	var sc=get_tree().current_scene
	if not is_instance_valid(sc) or not sc.is_node_ready() or not sc.has_method("my_tsf"):
		hide()
		return
	var id:int=sc.get_instance_id()
	if sid!=id:
		sid=id
		style=""
		magazine=null
		cooldown=0.
		remaining=CAPACITY
		shown=-1
		ui_state=-1
		fitted=false
	var m=sc.get("player_model")
	if not is_instance_valid(m) or not is_instance_valid(game.chaff):
		hide()
		return
	var key:String=m.style_id()
	if style!=key:
		if fitted and magazine==game.chaff:
			# A player who changes machines mid-sortie cannot take the reserve.
			magazine.loads=mini(1,remaining)
		style=key
		fitted=key==pilot.account.FOIL_MODEL and pilot.account.foil_unlocked()
		shown=-1
		hide()
	if not fitted:return
	if magazine!=game.chaff:
		magazine=game.chaff
		shown=-1
	# A stock deployment decrements loads once, irrespective of the number
	# of launched canisters. Don't accept an upward change from resupply.
	if shown>0 and magazine.loads<shown:
		remaining=maxi(0,remaining-1)
		cooldown=INTERVAL
	cooldown=maxf(0.,cooldown-dt)
	if cooldown<.00001:cooldown=0.
	shown=remaining if cooldown==0. else 0
	magazine.loads=shown
	var p=sc.get("player")
	var hud=sc.get("hud")
	visible=is_instance_valid(p) and p.alive and p.phase=="mech" and not pilot.results and not sc.get("_no_hud") and is_instance_valid(hud) and hud.is_visible_in_tree()
	var state:=remaining*100+ceili(cooldown*10.)*2+int(pilot.account.data.en)
	if state!=ui_state:
		ui_state=state
		queue_redraw()

func _draw()->void:
	if not visible or not fitted:return
	var u:=clampf(minf(size.y/900.,size.x/1440.),.66,2.5)
	var extent:=Vector2(218,30)*u
	var bottom:=size.y-clampf(60.*u,42.,62.)
	if size.x<1024.:bottom=minf(bottom,size.y-109.)
	var b:=Rect2(Vector2((size.x-extent.x)*.5,bottom-extent.y).round(),extent)
	var en:bool=pilot.account.data.en
	var text:=("CHAFF   %d / %d" if en else "箔条   %d / %d")%[remaining,CAPACITY]
	var color:=Color("84e4f5")
	if remaining==0:color=Color("a3b4bd")
	elif cooldown>0.:
		text+="   %.1f s"%(ceili(cooldown*10.)*.1)
		color=Color("ffb65c")
	text=XT.shown(text,en)
	draw_rect(b,Color("061722bf"))
	draw_rect(Rect2(b.position,Vector2(b.size.x*remaining/CAPACITY,2.*u)),color)
	draw_string(pilot.board.bold,b.position+Vector2(0,21)*u,text,HORIZONTAL_ALIGNMENT_CENTER,b.size.x,roundi(16*u),color)
