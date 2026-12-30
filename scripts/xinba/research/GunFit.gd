extends RefCounted
const MK=preload("res://scripts/xinba/research/Mk57.gd")
const P3_AUTO=preload("res://scripts/xinba/research/P3Aux.gd")
const FIXED_FEEDS=preload("res://scripts/xinba/research/CarryWeight.gd").FIXED
const XAMWS_120_CAPACITY:=7

func _connect_p3(aux)->void:
	if aux.get_script()==P3_AUTO:aux.xb_bound=true

const NGAD_DAMAGE := 1.10
const NO_STATS:={}
const NO_GUNS:=[]
const EO_BIT:=1
const NGAD_BIT:=2
func _ngad(ac,frame:String)->bool:
	return frame=="f47" and "ngad" in ac.fleet.balance.roster.f47.perks

## Materialize the loadout on an instance, never on the shared equipment definition.
## 0.7.10 preserves the gs dictionary across G and moves it with its barrel.
func stats(ac,frame:String,id:String,provided:Variant=null)->Dictionary:
	var spec:Dictionary=ac.gun_defs.get(id,{})
	if not spec.has("stats") or spec.get("pod",false):return {}
	var s:Dictionary=spec.stats.duplicate(true)
	# Prefer the loaded, merged native equipment over an offline UI table.
	# OTH rate / damage and EM-99 ammo / damage cannot fit the stock ranges.
	var registry=load("res://scripts/equipment.gd")
	if registry and id in registry.ids("guns",false):
		var live:Dictionary=registry.gun(id).get("stats",{})
		for k in s:
			if id=="oth1200" and k in ["rate","dmg","mag"]:continue
			if id=="rail99" and k in ["mag","spares","dmg"]:continue
			if live.has(k):s[k]=live[k]
	var owner:String=ac.fleet.balance.roster.get(ac.key_for(frame),{}).get("nation","")
	var r:=0.
	if spec.get("affinity",false):
		if owner=="EX":r=.02
		elif owner!="" and owner==spec.nation:r=.04
	var picks:Array=ac.data.gun_parts.get(id,[]) if provided==null else provided
	if id=="mk57":
		# The Mk.57 no longer takes general upgrades. Purchase details and
		# legacy choices stay in the save for downgrade, never stack here.
		picks=[]
		MK.profile(s,MK.active(ac))
	s.xb_bonus=r
	s.xb_damage=(1.+r)*(1.+.05*picks.count("damage"))
	s.xb_rate=(1.+r)*(1.+.1*picks.count("cadence"))
	s.xb_spread=(1.-r)*(1.-.1*picks.count("accuracy"))
	s.xb_eo="eo_pod" in ac.fleet.balance.roster.get(ac.key_for(frame),{}).get("perks",[])
	s.xb_ngad=_ngad(ac,frame)
	if s.xb_ngad:
		s.xb_damage*=NGAD_DAMAGE
		s.xb_spread*=.40
	elif s.xb_eo:s.xb_spread*=.8
	# Each physical gun gets one signed adjustment. The stock two-hand pool
	# counts both hips already. Remote damage reconstruction has no local load.
	var delta:int=ac.carry_delta(id) if provided==null else 0
	s.xb_extra=delta+int(spec.get("shared_spares",0))
	s.xb_id=id
	s.xb_frame=frame
	s.dmg*=s.xb_damage
	s.rate*=s.xb_rate
	s.spread*=s.xb_spread
	s.spares=maxi(0,int(s.spares)+int(s.xb_extra))
	for prop in ["pen","speed","bloom_rounds"]:s[prop]*=1.+r
	for prop in ["kick","sway","bloom","reload"]:s[prop]*=1.-r
	s.bloom=maxf(1.,s.bloom)
	return s

func apply(ac,frame:String,id:String,gun:Dictionary,flags:int=-1)->void:
	# Only integrated P100s replace hand guns. A-10 rotaries live on
	# the fixed pylon bank, which sync() excludes separately below.
	if frame in FIXED_FEEDS or gun.get("xb_t4",false):return
	if gun.is_empty() or not ac.gun_defs.has(id) or not ac.gun_defs[id].has("slots"):return
	var slug:bool=gun.get("slug",false)
	var g:Dictionary=gun.get("alt",NO_STATS) if slug else gun
	if g.is_empty():return
	var src:Dictionary=g.get("gs",NO_STATS)
	if src.get("xb_id","")==id and src.get("xb_frame","")==frame:
		# Direct equip/pickup callers can run independently of the physics tick.
		if flags<0:
			var perks:Array=ac.fleet.balance.roster.get(ac.key_for(frame),NO_STATS).get("perks",NO_GUNS)
			flags=_flags(ac,frame,perks)
		if src.get("xb_ngad",false)==bool(flags & NGAD_BIT) and src.get("xb_eo",false)==bool(flags & EO_BIT):return
	var s:=stats(ac,frame,id)
	if s.is_empty():return
	var gs:=src.duplicate()
	gs.merge(s,true)
	# These two guns have a data-only projectile in plain 0.7.10. In the
	# extended game a single custom shot replaces it on this instance only.
	if id in ["oth1200","rail99"]:gs.erase("pj")
	g.gs=gs
	if id=="mk57":MK.fit(g,gs)
	# Special weapons retain the native placeholder projectile until the mod resolves the shot.
	for p in ["rate","dmg","spread","pen"]:
		if id in ["oth1200","rail99"] and p=="dmg":continue
		g[p]=s[p]
	if s.xb_extra!=0 and not src.has("xb_id") and g.get("ammo",0)>0 and id!="rail99":
		_carry(g,s,gun.get("xb_transferred",false))
	var alt:Dictionary=gun if slug else gun.get("alt",NO_STATS)
	if alt.is_empty() or not alt.get("slug",false):return
	# Hands inherit the native six-round secondary. Resize its instance once.
	# Ground pickups restore their own remaining rounds after fitting.
	if id=="yf23ac" and alt.mag!=XAMWS_120_CAPACITY:
		if alt.left==alt.mag:alt.left=XAMWS_120_CAPACITY
		alt.mag=XAMWS_120_CAPACITY
		alt.ammo=XAMWS_120_CAPACITY
	alt.rate=.8*s.xb_rate
	alt.dmg=60.*s.xb_damage
	alt.spread=.001875*s.xb_spread
	alt.pen=1.+s.xb_bonus
	alt.gs={"xb_id":id,"xb_damage":s.xb_damage,"xb_rate":s.xb_rate,"xb_spread":s.xb_spread,
		"xb_bonus":s.xb_bonus,"xb_frame":frame,"speed":1100.*(1.+s.xb_bonus),"spread":alt.spread,
		"rate":alt.rate,"dmg":alt.dmg,"pen":alt.pen,"reload":2.8*(1.-s.xb_bonus),"kick":1.-s.xb_bonus,
		"bloom":1.,"bloom_rounds":1,"mag":alt.mag,"spares":0,"pellets":1,"sway":0.}

# New barrels receive their initial reserve once. Transfers, recovered rounds
# and already loaded guns only change their capacity, never gain free rounds.
func _carry(g:Dictionary,s:Dictionary,transferred:bool)->void:
	var extra:=int(s.xb_extra)
	if not g.has("mag"):
		# Original Type 87-P uses a continuous 4000-round feed on some frames.
		if s.xb_id!="type87v3":return
		var feed_full:=not transferred and int(g.left)==int(g.ammo)
		g.ammo=maxi(1,int(g.ammo)+extra*int(s.mag))
		g.left=int(g.ammo) if feed_full else mini(int(g.left),int(g.ammo))
		return
	var mag:=maxi(1,int(g.mag))
	var base:=maxi(0,int(g.ammo)/mag-1)
	var cap:=maxi(0,base+extra) if not transferred else maxi(0,int(s.spares))
	var full:=not transferred and int(g.left)==mag and int(g.spare)==base and float(g.get("reload",0.))<=0.
	g.spare=cap if full else clampi(int(g.spare),0,cap)
	g.ammo=mag*(1+cap)

# Keep the native magazine, cooldown and pylon mechanism. A modded pylon
# in 0.7.10 has no second barrel until a 120 mm dictionary is attached.
func _add_barrel(g:Dictionary,id:String)->void:
	if g.has("alt") or g.get("slug",false):return
	var n:=XAMWS_120_CAPACITY if id=="yf23ac" else 6
	g.alt={"name":"AC 120mm APFSDS","rate":.8,"ammo":n,"cal":2.4,"dmg":60.,"pen":1.,
		"slug":true,"spread":.001875,"sound":"ap_cannon","mag":n,"single":true,
		"left":n,"spare":0,"reload":0.}

func _flags(ac,frame:String,perks:Array)->int:
	return (EO_BIT if "eo_pod" in perks else 0) | (NGAD_BIT if _ngad(ac,frame) else 0)

func _pylon(xp,frame:String,g:Dictionary,flags:int)->void:
	if g.is_empty() or int(g.get("ammo",0))<=0:return
	var id:=str(g.get("mod",""))
	if id.is_empty() and is_equal_approx(float(g.get("cal",0.)),1.) and g.get("sound","")=="rifle":
		id="type87v3"
	if g.get("slug",false):id=str(g.get("alt",NO_STATS).get("gs",NO_STATS).get("xb_id",id))
	if id=="amws120":
		apply(xp.account,frame,id,g,flags)
		g.calibre="120mm"
		return
	if not xp.account.gun_defs.get(id,NO_STATS).get("dual",false):
		_fixed_spread(g,bool(flags & EO_BIT))
		return
	_add_barrel(g,id)
	apply(xp.account,frame,id,g,flags)
	xp.ammunition.bind_shell(g,xp.account.data.en)

func sync(xp,sc,w)->void:
	if not is_instance_valid(w) or not sc.is_node_ready() or not w.get("guns") is Dictionary:return
	var model=sc.get("player_model")
	if not is_instance_valid(model) or not model.has_method("style_id") or not model.get("livery") is Dictionary:return
	var frame:String=model.style_id()
	var perks:Array=xp.account.fleet.balance.roster.get(xp.account.key_for(frame),NO_STATS).get("perks",NO_GUNS)
	var flags:=_flags(xp.account,frame,perks)
	var enhanced:bool="advanced_fcs" in perks
	if frame in ["a10c","a10k","a10"] and is_instance_valid(w.a10):
		_xb_rotary_control(w,frame=="a10c" and enhanced)
	if enhanced or _was_fcs:
		_profile(w._fcs,enhanced)
		if is_instance_valid(w.get("aux")):_profile(w.aux.prof,enhanced)
		_was_fcs=enhanced
	var l:Dictionary=model.livery
	var arms:Array=w.guns.get("arms",NO_GUNS)
	for i in mini(2,arms.size()):
		var g=arms[i]
		if not g is Dictionary or g.is_empty():continue
		var id:String=l.get("rifle_l" if i==0 else "rifle_r","")
		if id=="":id=l.get("rifle","type87v3")
		if frame=="bmpt":id="type87v3"
		xp.ammunition.bind_shell(g,xp.account.data.en)
		if frame in ["su30t4","bmpt"] or g.get("xb_t4",false):
			_fixed_spread(g,"eo_pod" in perks)
		if frame=="su30t4" or g.get("xb_t4",false):continue
		if g.get("ammo",0)>0:
			apply(xp.account,frame,id,g,flags)
		if g.has("calibre") and str(g.get("calibre","")).replace(" ","").to_lower()=="120mm":
			g.name=("AMWS-21/120 " if id=="amws120" else "JF-120 ")+str((xp.ammunition.LABEL_EN if xp.account.data.en else xp.ammunition.LABEL_ZH)[xp.ammunition.mode])
	if frame in ["su30t4","bmpt","a10","a10k","a10c"]:
		for drum in w.guns.get("pintles",NO_GUNS):
			if drum is Dictionary:_fixed_spread(drum,"eo_pod" in perks)
		return
	for g in w.guns.get("pintles",NO_GUNS):
		if g is Dictionary:_pylon(xp,frame,g,flags)
	var aux=w.get("aux")
	if not is_instance_valid(aux) or not aux.get("guns") is Array:return
	if not aux.guns.size():return
	if frame=="t94p3":
		_connect_p3(aux)
		_link_pair(xp,aux)
	# Keep both native pylon pairs in the same mode when this TSF uses the P3 layout.
	if w.get("aux_mode")!=null:w.aux_mode="auto" if w.pintle_auto else "fwd"
	for j in mini(aux.arms.size(),aux.guns.size()):
		var g=aux.guns[j]
		if not g is Dictionary:continue
		_pylon(xp,frame,g,flags)
		if not g.get("alt",NO_STATS).get("slug",false):continue
		# AUTO is dispatched by the arm's own shoot_aux callback. When a
		# manual outer has no round, the same-side trigger can still fire.
		if w.xb_inner(j):
			if not (aux.get_script()==P3_AUTO and aux.xb_bound):g.cool=maxf(.10,float(g.get("cool",0.)))
			if w.pintle_auto:continue
			var i:int=aux.arms[j].side
			if i<0 or i>=w.guns.get("pintles",NO_GUNS).size():continue
			var outer=w.guns.pintles[i]
			if outer.get("left",0)>0 and outer.get("slug",false):continue
			if not Input.is_action_just_pressed("fire_l" if i==0 else "fire_r"):continue
			var host=xp.get_node_or_null("SpecialWeapons")
			if is_instance_valid(host) and host.guns==w:_extra_shot(host,i)

# Native AUX guns already replicate 36 mm. Announce the two optional
# alternate barrels to the existing paired-slot co-op channel only.
func _link_pair(xp,aux)->void:
	var controller=xp.get_node_or_null("SpecialWeapons")
	if not is_instance_valid(controller) or not controller.net.online():return
	var co=controller.coop
	if not co.inner_ready or co.inner_racks.has(co.net.my_slot):return
	var pair:=["bare","bare"]
	for j in mini(aux.arms.size(),aux.guns.size()):
		var g=aux.guns[j]
		if not g is Dictionary or g.is_empty() or g.get("ammo",0)<=0:continue
		var id:=str(g.get("mod",""))
		if id=="" and g.get("sound","")=="rifle" and g.get("cal",0.)==1.:id="type87v3"
		if xp.account.fits_pylon(id):
			pair[aux.arms[j].side]=id
	co.inner_equip(pair)

# A stock extra arm fires 36 mm through its own FCS. It cannot emit an AP
# slug. Match only a live shoulder AP pulse, never a stale last_slot value.
func pair_shot(host,cal:float)->void:
	var w=host.guns
	if not is_equal_approx(cal,2.4) or w.last_slot!="pintles" or w.last_gun not in [0,1]:return
	if w._tracers.is_empty():return
	var t:Dictionary=w._tracers.back()
	if not t.get("slug",false) or not t.get("mine",false) or t.get("age",-1.)!=0.:return
	if not w.xb_barrel(w.last_gun) or w.pintle_auto:return
	_extra_shot(host,w.last_gun)

func _extra_shot(host,i:int,auto_index:=-1)->void:
	var w=host.guns
	var sc=host.sc
	if not is_instance_valid(w) or not is_instance_valid(sc) or not is_instance_valid(sc.get("player")):return
	var aux=w.get("aux")
	if not is_instance_valid(aux) or not sc.player.alive:return
	if i not in [0,1] or w.pintle_auto!=(auto_index>=0):return
	if not w.use_pintles or w.safe.pintles:return
	if auto_index<0 and not w.gun_ok("pintles",i):return
	if w.iff!=0 or not w.pintle_lock.is_empty() or w.pintle_lag[i]>0.:return
	for j in mini(aux.arms.size(),aux.guns.size()):
		var mount:Dictionary=aux.arms[j]
		if mount.side!=i or not w.xb_inner(j) or float(mount.get("k",0.))<.96:continue
		var main:Dictionary=aux.guns[j]
		var g:Dictionary=main.get("alt",{})
		if not g.get("slug",false) or g.get("left",0)<=0:return
		var time:=Engine.get_physics_frames()
		if int(g.get("xb_next",0))>time:return
		if auto_index>=0 and (auto_index!=j or j>=aux.tgt.size() or j>=aux.lay.size() or aux.tgt[j].is_empty()):return
		var t=mount.get("yoke")
		if not is_instance_valid(t):return
		var tip=t.get_meta("muzzle2",t.get_meta("muzzle",Vector3.ZERO))
		if not tip is Vector3:return
		# 0.7.10 caches the primary muzzle only. Reuse the official pylon
		# model transform to place the 120 mm body at its own muzzle.
		var point:Vector3=t.to_global(tip) if tip!=Vector3.ZERO else aux.muzzle(mount)
		var mi=t.get_node_or_null("gun/t87mi")
		if is_instance_valid(mi):
			var registry=load("res://scripts/equipment.gd")
			var pts:Dictionary=registry.gun(g.gs.xb_id).get("points",{})
			if pts.get("muzzle2") is Vector3 and pts.get("muzzle") is Vector3:
				point+=mi.global_transform.basis*(pts.muzzle2-pts.muzzle)
		var p:Vector3=host.game.world_root.to_local(point)
		var speed:=float(g.gs.get("speed",1100.))
		var saved:Vector3=w._aim_point
		if auto_index>=0:w._aim_point=aux.lay[j]
		var line:Vector3=w._lay(p,speed)
		w._aim_point=saved
		if not line.is_finite() or line.is_zero_approx():return
		var dir:Vector3=w._spread_dir(line,g.spread)
		var carry:Vector3=sc.player.vel
		var vel:Vector3=w.launch(dir,carry,speed)
		var online:bool=host.net.online()
		if online:
			var co=host.coop
			if not co.inner_shots.shoot(co,i,g.gs.xb_id,p,vel,true):return
		else:
			var before:int=w._tracers.size()
			w._spawn(p,vel,g.dmg,0.,2.4,true,sc.player.slot,Color(0,0,0,0),2.2,g.pen,true)
			if w._tracers.size()<=before:return
		g.left-=1
		g.xb_next=time+ceili(float(Engine.physics_ticks_per_second)/maxf(g.rate,.01))
		w.fx.heavy("slug120b",-2.,2.4,i)
		w.xb_inner_muzzle(j,p,dir,carry)
		mount.flash=.1
		if online:return
		# Supply the listener a scoped view of this barrel only. Do not
		# emit a second controller signal or deduct another outer round.
		var outer:Array=w.guns.pintles
		var bank:=outer.duplicate()
		var slot=w.last_slot
		var index=w.last_gun
		bank[i]=g
		w.guns.pintles=bank
		w.last_slot="pintles"
		w.last_gun=i
		host.get_parent().ammunition.fire(host)
		w.guns.pintles=outer
		w.last_slot=slot
		w.last_gun=index
		if host.verbose:print("XB AUX120 side=",i," id=",g.gs.xb_id," left=",g.left," pos=",p," auto=",w.pintle_auto)
		return


# Compact upgrade counts only. Damage, cadence, national bonus and the cap are always
# derived from the host's own table and the replicated frame.
const IDS:=["","type87v3","amws21","yf23ac","type82","j11ac","j36ac","gws9","a97","t87s","amws21s","mk57","jf120","j36l","oth1200","rail99","a97m2b","p100_fixed","amws120"]
func code(ac,id:String)->int:
	if id=="mk57":return MK.active(ac)
	if id=="p100_fixed":return 0
	var list:Array=ac.data.gun_parts.get(id,[])
	return list.count("damage")+4*list.count("cadence")

func remote_stats(ac,frame:String,id:String,flags:int)->Dictionary:
	if id=="mk57":return {"xb_mk":flags,"xb_damage":NGAD_DAMAGE if _ngad(ac,frame) else 1.} if MK.known(flags) else {}
	var a:=flags&3
	var b:=flags>>2
	if a>2 or b<0 or b>2 or a+b>int(ac.gun_defs.get(id,{}).get("slots",-1)):return {}
	var mods:=[]
	for i in a:mods.append("damage")
	for i in b:mods.append("cadence")
	return stats(ac,frame,id,mods)

# Replace the individual weapon's references, never the shared profile.
var _was_fcs:=false
func _profile(profiles:Array,enabled:bool)->void:
	for i in profiles.size():
		var p:Dictionary=profiles[i]
		if p.has("xb_base_fcs"):
			if not enabled:profiles[i]=p.xb_base_fcs
		elif enabled and p.has("scan_s") and p.has("slew_deg_s") and p.has("spread"):
			var q:=p.duplicate(false)
			q.xb_base_fcs=p
			q.scan_s=float(p.scan_s)/1.2
			q.slew_deg_s=float(p.slew_deg_s)*1.2
			q.spread=float(p.spread)*.5
			profiles[i]=q

func _fixed_spread(g:Dictionary,enabled:bool)->void:
	if not g.has("spread"):return
	if enabled and not g.has("xb_fixed_base"):
		g.xb_fixed_base=g.spread
		g.spread=float(g.spread)*.8
	elif not enabled and g.has("xb_fixed_base"):
		g.spread=g.xb_fixed_base
		g.erase("xb_fixed_base")

const XB_ROTARY=preload("res://scripts/a10_guns.gd")
const XB_ROTARY_FCS=preload("res://scripts/xinba/research/RotaryFCS.gd")

func _xb_rotary_control(weapons,enhanced:bool)->void:
	var prior=weapons.a10
	if prior.get_script()!=(XB_ROTARY if enhanced else XB_ROTARY_FCS):return
	var replacement=XB_ROTARY_FCS.new(weapons) if enhanced else XB_ROTARY.new(weapons)
	# Do not call fit() again. Keep live targets, heat, spin, audio and ammo.
	var native_script:Script=XB_ROTARY
	for field in native_script.get_script_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			replacement.set(field.name,prior.get(field.name))
	weapons.a10=replacement
