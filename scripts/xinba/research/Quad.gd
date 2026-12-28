extends RefCounted
## Four-pylon controller shared by Phase 3 and Tomcat.
const PATH:="user://Xinba_Quad_400.cfg"
const BIND:="_xinba_phase3_inner"
const STEPS:=36
const LINKS:=["l1","l1m","l1i","l2","l2m","l2i","slide"]
var xp
var guns=preload("res://scripts/xinba/research/QuadGuns.gd").new()
const InnerSlots = preload("res://scripts/xinba/research/InnerSlots.gd")
var config:=ConfigFile.new()
var playing:Dictionary={}
var recoil:=[0.,0.]
var root
var cache:={}
var revision:=0

func _init(pilot):
	xp=pilot
	if FileAccess.file_exists(PATH):
		config.load(PATH)
		for frame in InnerSlots.FRAMES:
			for side in ["left","right"]:
				var id:=str(config.get_value(frame,side,"bare"))
				if not InnerSlots.accepts(frame,id):config.set_value(frame,side,"bare")

func allowed(id:String,frame:="t94p3")->bool:
	if not InnerSlots.accepts(frame,id):return false
	if id=="bare":return true
	if frame=="f14":return xp.rack_ui.pods.can_equip(frame,id)
	return xp.account.can_mount(id)

func get_slot(i:int,frame:="t94p3")->String:
	if i not in [0,1] or frame not in InnerSlots.FRAMES:return "bare"
	var id:=str(config.get_value(frame,["left","right"][i],"bare"))
	if frame=="f14" and xp.rack_ui.pods.get_slot(frame,i)!="":return "bare"
	return id if allowed(id,frame) else "bare"

func pair(frame:String)->Array:
	return [get_slot(0,frame),get_slot(1,frame)]

func choose(i:int,id:String,frame:="t94p3")->bool:
	if i not in [0,1] or not allowed(id,frame):return false
	if frame=="f14" and id!="bare" and xp.rack_ui.pods.get_slot(frame,i)!="":return false
	var key:String=["left","right"][i]
	var old=config.get_value(frame,key,"bare")
	config.set_value(frame,key,id)
	if config.save(PATH)!=OK:
		config.set_value(frame,key,old)
		return false
	revision+=1
	return true

func shoulder_mask(frame:String,outer:Array,inner:Array=[])->int:
	if frame!="f14":return 0
	if inner.is_empty():inner=pair(frame)
	if not InnerSlots.valid(frame,inner):return 0
	var mask:=0
	for side in 2:
		if inner[side]=="phenix" and outer[side] not in xp.rack_ui.pods.IDS:mask|=1<<side
	return mask

var high_rack=preload("res://scripts/xinba/research/P3Visual.gd").new()
var cabin=preload("res://scripts/xinba/research/P3Cockpit.gd").new()

func update(sc,_dt:float):
	# Hull collects these before either late rig pass. Pose samples can
	# register new actors without modifying this frame's snapshot.
	for ref in xp.hulls.phase3_refs:
		var mech=ref.get_ref()
		if is_instance_valid(mech) and mech.is_node_ready() and mech.is_inside_tree() and mech.style_id()=="t94p3":
			high_rack.render(mech)
	if xp.combat and is_instance_valid(sc.get("player_model")) and sc.player_model.style_id()=="t94p3":
		cabin.update(sc,sc.player_model,sc.get("weapons"))

func physics(sc,dt:float):
	var w=sc.get("weapons")
	if not is_instance_valid(w) or not is_instance_valid(w.get("model")) or not w.model.has_method("style_id"):return
	var k:String=w.model.style_id()
	if k=="f14":guns.tomcat(sc,xp)
	guns.observe(sc,xp,k)
