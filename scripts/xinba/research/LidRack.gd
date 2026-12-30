extends "res://scripts/pauldron_rack.gd"
# The stock seeker owns the locks, salvo targets, cadence, inventory and refill.
# Delay only the first physical launch until the animated doors clear the rail.
const Heavy=preload("res://scripts/xinba/research/HeavyLock.gd")
const Hatch=preload("res://scripts/xinba/research/Hatch.gd")
const Fixed=preload("res://scripts/xinba/research/FixedRack.gd")
const TRAVEL:=0.50
const DWELL:=0.50
const FROM_RELEASE:=false
const KEEP_OPEN:=false
const LOG:="--xinba-lids"
var xb_warhead=preload("res://scripts/xinba/research/Warhead.gd").new()
var aperture:=0.0
var xb_permission:=false
var xb_reader
var rest:=0.0
var integrated:=false
var p100
var _shed:=[false,false]
var _clear_at:=[-1.,-1.]
var _dropper
var buffered:=[]
var cycles:=0
var clock:=0.
var last_draw:=-1.
var fired_at:=-1.
var last_press:=-1.
var last_release:=-1.
var trace:=LOG in OS.get_cmdline_user_args()

static func attach(gun,body,key:String)->void:
	var old=gun.get("pauldron")
	var builtin:=key in ["su30t4","bmpt"]
	if old!=null and old.has_method("xb_draw") and old.model==body and (not builtin or old.integrated):return
	if not builtin and (old==null or str(old.id) not in Hatch.LENGTH):return
	var obj=load("res://scripts/xinba/research/LidRack.gd").new()
	if builtin:
		obj.integrated=true
		if not Fixed.create(gun,body,key,obj):return
	else:
		for prop in old.get_script().get_script_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:obj.set(prop.name,old.get(prop.name))
	gun.pauldron=obj
	obj.xb_warhead.prepare_sound(gun)
	if not builtin:
		obj._dropper=gun.get_node("/root/Xinba/XinbaResearch").rack_ui.pods.missiles
		obj._dropper.bind_stage(gun.get_tree().current_scene)
	if obj.id=="xb_r77":
		obj.p100=preload("res://scripts/xinba/research/P100Stage.gd").new()
		obj.p100.on_mount(obj)
	if obj.id in Heavy.TYPES:
		var seeker=Heavy.new(gun)
		seeker.begin(gun.get_node("/root/Xinba/XinbaResearch"),gun.get_tree().current_scene)
		gun.missile_lock=seeker
	obj.xb_draw()

func xb_draw()->void:
	if not is_instance_valid(model):return
	if integrated:Fixed.draw(self,aperture)
	elif last_draw!=aperture:
		Hatch.show_lids(model,aperture)
		last_draw=aperture

func tick(dt:float,can:bool)->void:
	xb_permission=can
	clock+=dt
	var down:=Input.is_action_pressed("rack_fire")
	var rise:=down and not _held_was and can and left>0
	var drop:=not down and _held_was
	if rise:
		last_press=clock
		if trace:print("XB PRESS ",id," ",clock," ammo ",left," lid ",aperture)
	if drop:
		last_release=clock
		if trace:print("XB RELEASE ",id," ",clock," ammo ",left," lid ",aperture)
	var driven:=(_queue>0 or ((down or drop) and can and not FROM_RELEASE)) and left>0
	if driven:
		if not rise or aperture>0.:aperture=move_toward(aperture,1.,dt/TRAVEL)
	elif rest>0.000001:rest=maxf(0.,rest-dt)
	elif not drop and (not KEEP_OPEN or left==cap):aperture=move_toward(aperture,0.,dt/TRAVEL)
	if aperture>.999998:aperture=1.
	if aperture<.000002:aperture=0.
	xb_draw()
	super.tick(dt,can)
	if not buffered.is_empty():
		_queue=buffered[0]
		_k=buffered[1]
		_targets=buffered[2]
		_t=maxf(.0,(1.-aperture)*TRAVEL-.000001)
		buffered.clear()
	xb_warhead.advance(self,dt)
	if id in Heavy.TYPES or p100!=null:w.missile_lock.steering(self)
	if p100!=null:p100.tick(self,dt)
	if _dropper!=null:_empty_shells()
	if integrated:xb_draw()

func _empty_shells()->void:
	# The native rack retains its numbered cells for a later supply truck.
	# Release an empty visual copy after the last missile has cleared its rail.
	for side in mini(2,mini(nodes.size(),_used.size())):
		var shell=nodes[side]
		if not is_instance_valid(shell):continue
		if _used[side]<per:
			if _shed[side]:shell.show()
			_shed[side]=false
			_clear_at[side]=-1.
		elif not _shed[side]:
			if _clear_at[side]<0.:_clear_at[side]=clock+_dropper.CLEAR_RAIL
			if clock<_clear_at[side]:continue
			var visual:=shell.duplicate(0) as Node3D
			if is_instance_valid(visual):
				shell.get_parent().add_child(visual)
				visual.global_transform=shell.global_transform
				_dropper.cast_off(visual,_dropper.owner,side)
			shell.hide()
			_shed[side]=true
			if trace:print("XB JETTISON ",id," ",side," left ",left)

func refill()->void:
	if p100==null:super.refill()
	if _dropper!=null:
		_empty_shells()
		last_draw=-1.
		xb_draw()

# Read-only UI. Opening needs the real input or an accepted queued tap.
# Released, empty salvos never turn green just because their lids opened.
func xb_indicator()->int:
	var down:=Input.is_action_pressed("rack_fire")
	var launching:=_queue>0 or not buffered.is_empty()
	if fired_at>=0. and clock-fired_at<.34 and fired_at>=last_press:return 4
	if not down and not launching:return 0
	if left<=0:return 5
	if not xb_permission and not launching:return 6
	if aperture<1.:return 1
	var seeker=w.missile_lock
	if launching:
		if fired_at>=last_press and fired_at>=0.:return 4
		return 7
	if not is_instance_valid(seeker) or seeker.pk!=pk:return 2
	if seeker.n>0:
		if id not in Heavy.TYPES:return 3
		# Existing lock list only. A destroyed or occluded target is not ready.
		for i in mini(seeker.n,seeker.tg.size()):
			var t=seeker.tg[i]
			if t is Dictionary and t.has("uid") and seeker._valid(t):return 3
	return 7 if seeker.cand!=null else 2

func xb_owns_hud()->bool:
	return is_instance_valid(xb_reader) and xb_reader.is_visible_in_tree()

func hud_text()->String:
	if xb_owns_hud():return xb_reader.combined()
	return xb_native_text()

func xb_native_text()->String:
	var text:=super.hud_text()
	if p100==null:return text
	var tag:="MICRO" if p100.detached else "R-77"
	return tag+"  %d+%d  "%[maxi(0,per-_used[0]),maxi(0,per-_used[1])]+text.substr(text.find("[")) if "[" in text else tag+"  %d+%d"%[maxi(0,per-_used[0]),maxi(0,per-_used[1])]

func _fire_one(k:int)->bool:
	if id in Heavy.TYPES:
		var lk=w.missile_lock
		if lk.ordered.is_empty() or _targets.is_empty():return false
	if aperture<1.:
		buffered=[_queue,_k,_targets.duplicate()]
		return false
	if id in Heavy.TYPES and not w.missile_lock.ready_round(self,k):return false
	if p100!=null and p100.detached:
		muzzle=p100.Parts.cell(_next%2,mini(31,_used[_next%2]))
	xb_warhead.before(self,k)
	var ok:=super._fire_one(k)
	if id in Heavy.TYPES:w.missile_lock.flight(self,ok)
	xb_warhead.after(self,k,ok)
	if ok:
		cycles+=1
		rest=DWELL
		fired_at=clock
		if trace:print("XB FIRED ",id," ",clock," after press ",clock-last_press," release ",clock-last_release," aperture ",aperture," left ",left," used ",_used)
	return ok
