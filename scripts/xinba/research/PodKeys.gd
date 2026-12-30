extends "res://scripts/xinba/research/SlugTerrain.gd"

# Keep stock controls when a pod is absent. Pilot receives the main viewport's
# events, while the local weapons node runs in the mission's own world viewport.
var xb_pilot

# Keep the standard lazy lifetime. Never swap out a live pool or its rounds.
func projectiles()->ProjectilePass:
	if _pj==null and is_instance_valid(xb_pilot):
		_pj=preload("res://scripts/xinba/research/BeamContact.gd").new(self)
		if _pj.get_parent()==null:
			_pj.name="ProjectilePass"
			add_child(_pj)
	return super.projectiles()

var xb_block:=[false,false]
# The engine dispatches its 'fired' signal synchronously, with the previous
# last_slot for auxiliary fire. Tie our ammo conversion to the actual muzzle.
var xb_aux_in_flight:=false
var xb_primary_120:=false
func _xb_support_aux(j:int,g:Dictionary,from:Vector3,bore:Vector3,auto_s:bool,prof:Dictionary)->void:
	var before:=_tracers.size()
	xb_aux_in_flight=true
	super.shoot_aux(j,g,from,bore,auto_s,prof)
	xb_aux_in_flight=false
	if _tracers.size()<=before or not is_instance_valid(xb_pilot):return
	var ctrl=xb_pilot.get_node_or_null("SpecialWeapons")
	if not is_instance_valid(ctrl) or ctrl.guns!=self or not is_instance_valid(aux) or j>=aux.arms.size():return
	var t:Dictionary=_tracers.back()
	if not t.get("mine",false) or t.get("age",-1.)!=0. or t.get("life",0.)<=0.:return
	var side:int=aux.arms[j].side
	if side not in [0,1]:return
	if ctrl.net.online():
		# The host applies the one selected payload. Retire the native round
		# before the relayed shot enters the same pool.
		if not ctrl.coop.active:return
		var pos:Vector3=t.start
		var velocity:Vector3=t.vel.normalized()*xb_pilot.ammunition.SPEED
		t.life=0.
		t.dmg=0.
		t.pen=0.
		t.splash=0.
		ctrl.coop.inner_shots.shoot(ctrl.coop,side,"amws120",pos,velocity,true)
	else:
		xb_pilot.ammunition.convert_round(ctrl,g,t,side+4)
static func _pylon_reload_time(g:Dictionary)->float:
	if g.get("mod","")=="amws120" or g.get("gs",{}).get("xb_id","")=="amws120":
		return 3.
	return preload("res://scripts/weapons.gd")._pylon_reload_time(g)

func shoot_aux(j:int,g:Dictionary,from:Vector3,bore:Vector3,auto_s:bool,prof:Dictionary)->void:
	# The 120 mm insert has its own validated muzzle transaction below.
	var reduced:bool=not g.get("xb_feed120",false) and xb_world.standard(g,xb_flash.matches(g))
	if not g.get("xb_feed120",false):xb_world.aux_mount(self,j,reduced)
	if reduced:xb_world.begin(self)
	_xb_shoot_aux(j,g,from,bore,auto_s,prof)
	if reduced:xb_world.finish(self)

func _xb_shoot_aux(j:int,g:Dictionary,from:Vector3,bore:Vector3,auto_s:bool,prof:Dictionary)->void:
	if g.get("mod","")=="amws120":
		_xb_support_aux(j,g,from,bore,auto_s,prof)
		return
	if not g.get("xb_feed120",false):
		super.shoot_aux(j,g,from,bore,auto_s,prof)
		return
	if not auto_s or not pintle_auto or not is_instance_valid(xb_pilot):return
	var host=xb_pilot.get_node_or_null("SpecialWeapons")
	if is_instance_valid(host) and host.guns==self and j>=0 and j<aux.arms.size():
		xb_pilot.fit._extra_shot(host,aux.arms[j].side,j)

# The 0.7.9 sword controller shares fire_l/fire_r with manual racks. Its
# hand mask defaults to both sides even at rest, so also check blade_out.
func xb_blade_input(i:int)->bool:
	return blade_out and i in [0,1] and blade_hands[i]

func xb_manual_blocked(slot:String,i:int)->bool:
	if i not in [0,1] or not is_instance_valid(model):return false
	if slot=="pintles" and not pintle_auto and xb_block[i]:return true
	return false

func gun_ok(slot:String,i:int)->bool:
	if slot=="pintles" and not pintle_auto and xb_blade_input(i) and is_instance_valid(model) and model.style_id()=="t94p3":return false
	return super.gun_ok(slot,i)

# P3 manual forward fire uses the hand and shoulder together. Native 120 mm
# normally alternates these candidates on a shared trigger. Give each the
# same starting gap while retaining the stock firing checks and shot feedback.
func _take_turn(c:Array,side:int)->void:
	if c.size()<2 or pintle_auto or not use_pintles or not xb_barrel(side) or not is_instance_valid(model) or model.style_id()!="t94p3":
		super._take_turn(c,side)
		return
	var gap:float=_alt_gap[side]
	for hit in c:
		_alt_gap[side]=gap
		super._take_turn([hit],side)

# The kit's kick setting controls both view and arm feedback. Change only the
# local cockpit shot, never the shared gun profile or the next camera view.
var xb_flash=preload("res://scripts/xinba/research/Flash36.gd").new()
var xb_world=preload("res://scripts/xinba/research/WorldFlash.gd").new()

func shoot_a10(i:int,g:Dictionary,at:Vector3=Vector3.INF)->void:
	xb_world.rotary(self,i)
	xb_world.begin(self)
	super.shoot_a10(i,g,at)
	xb_world.finish(self)

func xb_inner_muzzle(j:int,p:Vector3,dir:Vector3,carry:Vector3)->void:
	xb_world.aux_mount(self,j,true)
	xb_world.begin(self)
	slug_fx.muzzle(p,dir,1.,carry,true)
	xb_world.finish(self)

func ai_fire(from:Vector3,dir:Vector3,gun:Dictionary,slot:int,port:Array=[],carry:Vector3=Vector3.ZERO)->void:
	var reduced:=xb_world.peer(self,slot,from,float(gun.cal),gun,true)
	if reduced:xb_world.begin(self)
	super.ai_fire(from,dir,gun,slot,port,carry)
	if reduced:xb_world.finish(self)


var xb_before_special:=-1
func _shoot(slot:String,i:int,g:Dictionary)->void:
	if xb_manual_blocked(slot,i):return
	var heavy:bool=slot=="arms" and g.get("calibre","") in ["1200mm","EM-99"]
	if heavy:
		# A service transfer can create a gun between normal fit and fire.
		# Resolve its placeholder before the native projectile selector runs.
		if not g.get("gs",NO_STATS).has("xb_id") and is_instance_valid(xb_pilot) and is_instance_valid(model):
			xb_pilot.fit.apply(xb_pilot.account,model.style_id(),"oth1200" if g.calibre=="1200mm" else "rail99",g)
		xb_before_special=_tracers.size()
	# The stock cartridge drives the counter and fired signal. Only the
	# Type 99's charge transaction should not animate a rifle discharge.
	if slot=="arms" and i in [0,1] and g.get("calibre","")=="EM-99" and int(g.get("mag",0))==1:
		_xb_rail_trigger(slot,i,g)
		xb_before_special=-1
		return
	xb_primary_120=g.get("gs",{}).get("xb_id","")=="amws120" or g.get("mod","")=="amws120"
	var prior=xb_flash.kind
	var rifle:bool=xb_flash.matches(g)
	var first:int=_puffs.size()
	var reduced:=xb_world.standard(g,rifle)
	xb_flash.kind=xb_flash.grade(self,rifle and not reduced)
	xb_world.own(self,slot,i,reduced)
	if not reduced:xb_flash.local(self,slot,i,xb_flash.kind)
	if xb_flash.kind==xb_flash.NORMAL:
		if reduced:xb_world.begin(self)
		_xb_ballistics(slot,i,g)
		if reduced:xb_world.finish(self)
	else:
		# Short seat bursts bypass _rifle_flash. Allocate both paths in the
		# correct pool at creation so each particle releases its own slot.
		var old_fire=_flash_pool
		var old_star=_star_pool
		_flash_pool=xb_flash.pool(old_fire)
		_star_pool=xb_flash.pool(old_star)
		xb_flash.kind=xb_flash.NORMAL
		_xb_seat_36(slot,i,g)
		_flash_pool=old_fire
		_star_pool=old_star
	if heavy:xb_before_special=-1
	xb_primary_120=false
	xb_flash.kind=prior
	if xb_flash.trace:xb_flash.sample(self,first,"local36" if rifle else "other")

# Only local first-person 36 mm shots enter the seat pools above. Use the
# same impulse scale for both flash grades. Changing gs.kick also changes
# the arms, and scaling the whole camera would damp impacts and prior shots.
const XB_SEAT_IMPULSE:=0.5
func _xb_seat_36(slot:String,i:int,g:Dictionary)->void:
	var seat=cockpit
	if not is_instance_valid(seat):
		_xb_ballistics(slot,i,g)
		return
	var head:Vector3=seat.head_vel
	var recoil:Vector3=seat._rc_v
	var shake:float=seat.trauma
	_xb_ballistics(slot,i,g)
	if not is_instance_valid(seat):return
	seat.head_vel=head.lerp(seat.head_vel,XB_SEAT_IMPULSE)
	seat._rc_v=recoil.lerp(seat._rc_v,XB_SEAT_IMPULSE)
	seat.trauma=lerpf(shake,seat.trauma,XB_SEAT_IMPULSE)

func _xb_rail_trigger(slot:String,i:int,g:Dictionary)->void:
	var actor=model
	if not is_instance_valid(actor) or actor._rkick.size()<=i or actor._rflash.size()<=i:
		_xb_ballistics(slot,i,g)
		return
	# Snapshot the current values rather than zeroing other concurrent recoil.
	var kick:float=actor._rkick[i]
	var flash:float=actor._rflash[i]
	var hands=fp
	var has_fp:bool=is_instance_valid(hands) and hands._kick.size()>i
	var hand_kick:float=hands._kick[i] if has_fp else 0.
	var seat=cockpit
	var prior:Dictionary={}
	if is_instance_valid(seat):
		for key in ["head_vel","_rc_v","trauma","_gun_flash","fov_kick"]:prior[key]=seat.get(key)
	var start:int=_puffs.size()
	var last_flash:int=_seat_flash_ms
	_xb_ballistics(slot,i,g)
	# No change when the extended beam controller did not take the shot.
	var controller=get_node_or_null("/root/Xinba/XinbaResearch/SpecialWeapons")
	if not is_instance_valid(controller) or controller.rail.is_empty() or not is_same(controller.rail.gun,g):return
	if is_instance_valid(actor):
		actor._rkick[i]=kick
		actor._rflash[i]=flash
	if has_fp and is_instance_valid(hands):hands._kick[i]=hand_kick
	if is_instance_valid(seat):
		for key in prior:seat.set(key,prior[key])
	_seat_flash_ms=last_flash
	# Expire only new puffs. NDIV releases the slots in their owning pools.
	for j in range(start,_puffs.size()):_puffs[j].life=0.

func _xb_ballistics(slot:String,i:int,g:Dictionary)->void:
	# Same classification as Ammo.fire. A 1200 mm OTH is not a 120 mm gun.
	var secondary:bool=g.get("slug",false) and is_equal_approx(float(g.get("cal",0.)),2.4)
	var primary:bool=str(g.get("calibre","")).strip_edges().to_lower().replace(" ","")=="120mm"
	if (not secondary and not primary) or slot not in ["arms","pintles"] or i not in [0,1]:
		_xb_dispatch_120(slot,i,g)
		return
	var actor=model
	var first_person=fp
	var seat=cockpit
	var pylon:=slot=="pintles"
	var channel:=i+2 if pylon else i
	var has_gun:bool=is_instance_valid(actor) and (actor._pkick.size() if pylon else actor._rkick.size())>i
	var gun_impulse:float=(actor._pkick[i] if pylon else actor._rkick[i]) if has_gun else 0.
	var has_fp:bool=is_instance_valid(first_person) and first_person._kick.size()>channel
	var fp_impulse:float=first_person._kick[channel] if has_fp else 0.
	var head:=Vector3.ZERO
	var camera:=Vector3.ZERO
	var shake:=0.
	var fov:=0.
	if is_instance_valid(seat):
		head=seat.head_vel
		camera=seat._rc_v
		shake=seat.trauma
		fov=seat.fov_kick
	_xb_dispatch_120(slot,i,g)
	# Keep existing motion, impacts and simultaneous fire on the other side.
	if has_gun and is_instance_valid(actor):
		if pylon:actor._pkick[i]=lerpf(gun_impulse,actor._pkick[i],.5)
		else:actor._rkick[i]=lerpf(gun_impulse,actor._rkick[i],.5)
	if has_fp and is_instance_valid(first_person):
		first_person._kick[channel]=lerpf(fp_impulse,first_person._kick[channel],.5)
	if is_instance_valid(seat):
		seat.head_vel=head.lerp(seat.head_vel,.5)
		seat._rc_v=camera.lerp(seat._rc_v,.5)
		seat.trauma=lerpf(shake,seat.trauma,.5)
		seat.fov_kick=lerpf(fov,seat.fov_kick,.5)

func _xb_dispatch_120(slot:String,i:int,g:Dictionary)->void:
	if XB_FIXED.T4.mounted(model):
		if slot!="arms" or i not in [0,1] or xb_block[i]:return
		xb_hardpoint=i
		super._shoot(slot,i,g)
		xb_hardpoint=-1
		return
	if XB_FIXED.active(model):
		if slot!="arms" or g.get("slug",false) or g.get("cal",0.)!=1.:return
		xb_hardpoint=i
		super._shoot(slot,i,g)
		xb_hardpoint=-1
		return
	if slot!="arms" or g.get("calibre","")!="J36-L" or not g.get("gs") is Dictionary or not g.gs.has("kick"):
		super._shoot(slot,i,g)
		return
	var stage=get_tree().current_scene
	if not is_instance_valid(stage) or stage.get("weapons")!=self or stage.get("chase")!=false:
		super._shoot(slot,i,g)
		return
	var original:Dictionary=g.gs
	var cockpit_stats:=original.duplicate()
	cockpit_stats.kick=0.5*float(original.kick)
	g.gs=cockpit_stats
	super._shoot(slot,i,g)
	if is_same(g.get("gs"),cockpit_stats):g.gs=original

const XB_FIXED=preload("res://scripts/xinba/research/BMPT.gd")
var xb_fixed_ready:=false

# Every stock A-10 rotary has a separate 3,900-round drum. Keep the
# controller, counters, ammo fractions and service reload on the same
# dictionaries. Only provision a complete new drum, never a spent one.
const XB_A10_DRUM := {"a10":7800,"a10k":7800,"a10c":5850}

func _xb_rotaries()->void:
	if not is_instance_valid(model):return
	var capacity:int=XB_A10_DRUM.get(model.style_id(),0)
	if capacity==0:return
	for drum in guns.get("pintles",[]):
		if not drum is Dictionary or int(drum.get("ammo",0))!=3900:continue
		if int(drum.get("left",-1))==3900:drum.left=capacity
		drum.ammo=capacity

func _xb_engine_back()->bool:
	return is_instance_valid(model) and model.has_meta(&"xb_actv")

func rack_pylon_for(i:int)->int:
	return -1 if _xb_engine_back() else super.rack_pylon_for(i)

func take_pylon_for(i:int)->int:
	return -1 if _xb_engine_back() else super.take_pylon_for(i)

func rack(i:int,j:int)->void:
	if not _xb_engine_back():super.rack(i,j)

func set_pintle_load(kind:String)->void:
	super.set_pintle_load("bare" if _xb_engine_back() else kind)

func xb_fit()->void:
	if _xb_engine_back():
		var sc=get_tree().current_scene
		if is_instance_valid(sc) and sc.get("player_model")==model:
			if is_instance_valid(sc.get("player")):sc.player.pintles_fitted=false
			var blade=sc.get("sword")
			if is_instance_valid(blade) and blade.model==model and not blade.has_meta(&"xb_actv"):
				if model.hand_sword==0 and not blade.drawn:blade.sword_lost=true
				blade.set_meta(&"xb_actv",true)
		if pylon_guns.size()==2 and (pylon_guns[0]!="" or pylon_guns[1]!=""):
			pylon_guns=pylon_guns.duplicate()
			pylon_guns.fill("")
		if pintle_load!="bare":set_pintle_load("bare")
		use_pintles=false
		pintle_auto=false
		if is_instance_valid(aux):
			for idx in mini(aux.arms.size(),aux.guns.size()):
				if not aux.guns[idx].is_empty():aux.guns[idx]={}
				aux.arms[idx].kind="none"
				aux.arms[idx].mod=""
				if is_instance_valid(aux.arms[idx].base):aux.arms[idx].base.hide()
	if a10:
		_xb_rotaries()
		return
	var arm:=XB_FIXED.T4.mounted(model)
	if not (arm or XB_FIXED.active(model)) or guns.get("arms",[]).size()!=2:return
	model.gun_two_hand=false
	model.rifle_two_hand=false
	model._bare_hands=false
	model.unarmed=false
	if not _own.is_empty():
		_own={}
		_fit_mode()
	blade_hands.fill(false)
	holstered_arm.fill(false)
	if not xb_fixed_ready:
		xb_fixed_ready=true
		XB_FIXED.prepare(model)
		if arm:
			# The native selector reads mission loadouts, not model.livery.
			# Select normal dual triggers only on this P100, leaving all
			# saved profiles and non-integral weapon lookups untouched.
			mission_rifle="type87v3"
			mission_rifle_l="type87v3"
		set_pintle_load("bare")
	for i in 2:
		if arm:
			if not guns.arms[i].get("xb_t4",false):
				guns.arms[i]=XB_FIXED.T4.arsenal()
			continue
		if guns.arms[i].get("xb_equipment","")!="type87v3":
			guns.arms[i]=XB_FIXED.T4.arsenal(true)
		guns.arms[i].erase("alt")
	shield_arm=-1
	use_pintles=false
	pintle_auto=false

func _rifle_muzzle(i:int)->Vector3:
	if i in [0,1] and XB_FIXED.T4.mounted(model) and model.forearms.size()==2:
		return get_node("/root/Game").world_root.to_local(XB_FIXED.T4.origin(model,i,true))
	if i in [0,1] and XB_FIXED.active(model):
		return get_node("/root/Game").world_root.to_local(model.to_global(XB_FIXED.Body.muzzle(i)))
	return super._rifle_muzzle(i)

func marksman()->bool:
	return false if XB_FIXED.active(model) or XB_FIXED.T4.mounted(model) else super.marksman()

func melee_hand(i:int)->bool:
	return false if XB_FIXED.active(model) or XB_FIXED.T4.mounted(model) else super.melee_hand(i)

# The stock controller reserves both triggers for manually deployed pylons
# even when the two mounts hold Type-79 blades. Keep the T deployment state
# and all SwordCqb checks, including the normal controls on mixed gun racks.
func pintles_over_melee()->bool:
	if pintle_load=="dualsword" and is_instance_valid(model) and model.style_id()=="j20":
		return false
	return super.pintles_over_melee()

func toggle_alt()->String:
	if XB_FIXED.active(model) or XB_FIXED.T4.mounted(model):return ""
	return super.toggle_alt()

func toggle()->void:
	if not XB_FIXED.active(model) and not XB_FIXED.T4.mounted(model):super.toggle()

var xb_hardpoint:=-1
func _spawn(start:Vector3,vel:Vector3,dmg:float,splash:float,cal:float,mine:bool,by:int=0,tint:Color=Color(0,0,0,0),life:float=2.2,pen:float=0.,slug:bool=false)->void:
	if xb_hardpoint>=0 and mine and (XB_FIXED.T4.mounted(model) or (not slug and cal==1.)):
		start=_rifle_muzzle(xb_hardpoint)
	super._spawn(start,vel,dmg,splash,cal,mine,by,tint,life,pen,slug)

func remote_shot(from:Vector3,vel:Vector3,cal:float,splash:float,slot:int=0,port:Array=[],own:Dictionary={})->void:
	var prior=xb_flash.kind
	var first:int=_puffs.size() if xb_flash.trace else 0
	var reduced:=xb_world.peer(self,slot,from,cal,own,false)
	var level=xb_flash.NORMAL if reduced else xb_flash.watched(self,slot,xb_flash.remote_round(cal,own))
	if reduced:xb_world.begin(self)
	# Stock remote shots can allocate puffs directly. Swap both pools
	# for just this call and leave the native per-shot branch unscaled.
	var fire_bank=_flash_pool
	var star_bank=_star_pool
	if level!=xb_flash.NORMAL:
		xb_flash.kind=level
		_flash_pool=xb_flash.pool(fire_bank)
		_star_pool=xb_flash.pool(star_bank)
	xb_flash.kind=xb_flash.NORMAL
	super.remote_shot(from,vel,cal,splash,slot,port,own)
	_flash_pool=fire_bank
	_star_pool=star_bank
	xb_flash.kind=prior
	if reduced:xb_world.finish(self)
	if xb_flash.trace:xb_flash.sample(self,first,"remote36" if xb_flash.remote_round(cal,own) else "remote_other")

func xb_inner_flash(at:Vector3,dir:Vector3,slug:bool,vel:Vector3,remote:=false,owner_slot:=0)->void:
	var first:int=_puffs.size() if xb_flash.trace else 0
	var prior=xb_flash.kind
	if slug:
		xb_flash.kind=xb_flash.NORMAL
		xb_world.begin(self)
		_rifle_flash(at,dir,2.4,vel)
		xb_world.finish(self)
	else:
		xb_flash.kind=xb_flash.watched(self,owner_slot,true) if remote else xb_flash.grade(self,true)
		_rifle_flash(at,dir,1.,vel)
	xb_flash.kind=prior
	if xb_flash.trace and remote:xb_flash.sample(self,first,"remote_inner120" if slug else "remote_inner36")

func _rifle_flash(at:Vector3,dir:Vector3,k:float,vel:Vector3=Vector3.ZERO)->void:
	if xb_flash.kind==0 or k>1.:
		super._rifle_flash(at,dir,k,vel)
		return
	var old_fire=_flash_pool
	var old_star=_star_pool
	_flash_pool=xb_flash.pool(old_fire)
	_star_pool=xb_flash.pool(old_star)
	super._rifle_flash(at,dir,k,vel)
	_flash_pool=old_fire
	_star_pool=old_star

# Rack swaps rebuild the Type 87 instead of moving its dictionary. Even a
# completely full chamber is a transfer, not a freshly issued gun.
func _pylon_of(rounds:int,r120:int)->Dictionary:
	var g:=super._pylon_of(rounds,r120)
	g.xb_transferred=true
	if g.has("mag") and is_instance_valid(xb_pilot):
		var delta:int=xb_pilot.account.carry_delta("type87v3")
		if delta!=0:
			var parts:=_split_mags(rounds,int(g.mag),maxi(0,PYLON_SPARES+delta))
			g.left=parts.x
			g.spare=parts.y
	return g

func _xb_extra(g:Dictionary)->int:
	return int(g.get("gs",NO_STATS).get("xb_extra",0))

# A mixed pair owns one hip apiece. A single remaining gun can use both
# original hips, plus its own signed adjustment exactly once.
func _xb_limit(g:Dictionary,i:int,held:int)->int:
	var base:=hip_mags(i) if _mixed else hip_mags()*(2 if held==1 else 1)
	return maxi(0,base+_xb_extra(g))

func _fill_hand(i:int,rounds:int,r120:int)->void:
	var g:=main_barrel(guns.arms[i])
	var old:=int(g.get("spare",0))
	super._fill_hand(i,rounds,r120)
	if _xb_extra(g)==0 or int(g.get("mag",0))<=0 or g.get("calibre","")=="EM-99":return
	# A pylon can carry more than the original _fill_hand permits. Split
	# only the rounds actually transferred and retain existing hip stock.
	var room:=_xb_limit(g,i,1 if hand_gun_out(1-i) else 2)-old
	var parts:=_split_mags(rounds,int(g.mag),maxi(0,room))
	g.left=parts.x
	g.spare=old+parts.y

# The stock controller recomputes capacity every tick. Use its original
# implementation for a stock load, and apply signed caps before any clamp
# for an adjusted load. Never reissue spent magazines.
func _pool_hip_mags()->void:
	# The two integral feeds have separate reserves. Do not redistribute
	# their magazines through the stock rifle's shared hip pool.
	if XB_FIXED.T4.mounted(model):return
	var arms=guns.get("arms",[])
	if arms.size()!=2:
		super._pool_hip_mags()
		return
	var l:=main_barrel(arms[0])
	var r:=main_barrel(arms[1])
	# A two-handed EM-99 has one chamber and one finite reserve.
	# Never redistribute its cells through the stock three-per-hip pool.
	var pair:=[l,r]
	for g in pair:
		if g.get("calibre","")=="EM-99" and int(g.get("mag",0))==1 and int(g.get("ammo",0))>0:return
	if _xb_extra(l)==0 and _xb_extra(r)==0:
		for g in pair:
			if g.get("gs",NO_STATS).get("xb_id","")=="amws120":return
		super._pool_hip_mags()
		return
	var keep:=[false,false]
	var held:=0
	for i in 2:
		if pair[i].has("mag") and not pair[i].get("single",false) and not hand_gun_out(i):
			keep[i]=true
			held+=1
	if held==0:return
	var loose:=0
	for i in 2:
		var g:Dictionary=pair[i]
		if not g.has("mag") or g.get("single",false):continue
		var cap:=_xb_limit(g,i,held) if keep[i] or _mixed else 0
		var total:=int(g.mag)*(cap+1) if keep[i] else 0
		if int(g.ammo)!=total:
			g.ammo=total
			_racks_synced=false
		if int(g.spare)>cap:
			loose+=int(g.spare)-cap
			g.spare=cap
			_racks_synced=false
		if not keep[i] and (int(g.left)>0 or float(g.reload)>0.):
			g.left=0
			g.reload=0.
			_racks_synced=false
	if _mixed or loose==0:return
	for i in 2:
		if keep[i] and loose>0:
			var g:Dictionary=pair[i]
			var moved:=mini(loose,_xb_limit(g,i,held)-int(g.spare))
			g.spare+=moved
			loose-=moved


# Stock missile guns and ordinary paired launchers share this controller.
# Existing heavy launchers already have their own subclass attached.
func missile_lock_get()->MissileLock:
	if missile_lock==null:missile_lock=preload("res://scripts/xinba/research/YF23Lock.gd").new(self)
	return missile_lock

# Read the actual selection on the appropriate side. In 0.7.11 the two
# outer guns are independent, including a fallback to 36 after the last slug.
func xb_barrel(side:int)->bool:
	return side in [0,1] and side<pintle_alts.size() and bool(pintle_alts[side])

const XB_ORDERS=preload("res://scripts/tsf_os.gd")
func xb_inner(j:int)->bool:
	if j not in [0,1] or not is_instance_valid(aux) or j>=aux.guns.size() or j>=aux.arms.size():return false
	var main=aux.guns[j]
	if not main is Dictionary:return false
	var sub=main.get("alt",{})
	if not sub.get("slug",false) or int(sub.get("left",0))<=0:return false
	# G links all six guns for manual fire only. In AUTO the OS owns
	# each auxiliary station, including an empty list (120 mm OFF).
	if not pintle_auto:return alt_mode or xb_barrel(aux.arms[j].side)
	var classes=XB_ORDERS.big(j+2)
	if classes.is_empty():return false
	if j>=aux.tgt.size() or aux.tgt[j].is_empty():return classes.size()>=4
	var aim=aux.tgt[j]
	var room=get_tree().current_scene
	if aim.get("_b",false) and is_instance_valid(room) and is_instance_valid(room.get("swarm")):
		return room.swarm.bkind(aim) in classes
	return str(aim.get("kind",aim.get("type",""))) in classes

func pylon_has_120(i:int)->bool:
	if i in [2,3] and is_instance_valid(aux) and i-2<aux.guns.size() and is_instance_valid(model) and model.style_id()=="t94p3":
		var g=aux.guns[i-2]
		if g is Dictionary and g.get("alt",{}).get("slug",false):return true
	return super.pylon_has_120(i)
