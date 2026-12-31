extends RefCounted
## Flight, ordered contacts and impact visuals for Mk.57. The native barrel owns
## aiming, fire selector, heat, recoil, sound, drum and reload. Only its
## emitted projectile is replaced, and only in a negotiated game or solo.
const MK = preload("res://scripts/xinba/research/Mk57.gd")
const Bodies=preload("res://scripts/xinba/research/BlastBodies.gd")
const LIFE := 2.2
const DART := Color(1.,.86,.55,.87)
const TRACER := Color(1.,.62,.24,.92)
var flying:Array[Dictionary]=[]
var serial:=0

func reset()->void:
	flying.clear()
	serial=0

func intercept(host,cal:float)->bool:
	var w=host.guns
	if w.last_slot!="arms" or not w.last_gun in [0,1] or w._tracers.is_empty() or not is_equal_approx(cal,1.):return false
	var barrel:Dictionary=w.guns.arms[w.last_gun]
	var gs:Dictionary=barrel.get("gs",{})
	if not gs.has("xb_mk") or gs.get("xb_id")!="mk57":return false
	var t:Dictionary=w._tracers.back()
	if not t.get("mine",false) or t.get("by",-1)!=host.sc.player.slot or t.get("age",-1)!=0 or t.get("life",0.)<=0.:return false
	# The four pylon layout may emit another native shot before last_slot is updated.
	if not is_equal_approx(float(t.get("dmg",0.)),float(gs.dmg)) or not is_equal_approx(float(t.cal),1.):return false
	var p:Vector3=t.start
	var v:Vector3=t.vel
	var code:int=gs.xb_mk
	if not MK.known(code) or not p.is_finite() or not v.is_finite() or v.is_zero_approx():return false
	v=v.normalized()*MK.VELOCITY
	var gain:=float(gs.get("xb_damage",1.))
	if host.net.online():
		if not host.coop.active:return true
		host.coop.mk_request(code,w.last_gun,p,v,gain)
	else:
		if not host.hit._enabled(host.sc):return true
		serial+=1
		launch(host,t.by,serial,code,w.last_gun,p,v,true,gain)
	t.life=0.
	t.dmg=0.
	t.pen=0.
	t.splash=0.
	return true

func launch(host,slot:int,seq:int,code:int,hand:int,p:Vector3,v:Vector3,live:bool,gain:=1.)->void:
	if not MK.known(code) or not p.is_finite() or not v.is_finite() or v.is_zero_approx():return
	if not live and DisplayServer.get_name()=="headless":return
	host.prepare_fx()
	flying.append({"owner":slot,"seq":seq,"code":code,"hand":hand,"p":p,"dir":v.normalized(),"left":LIFE*MK.VELOCITY,"seen":{},"live":live,"start":p,"gain":gain})
	if host.verbose:print("MK57 flight ",slot,"/",seq," ",MK.label(code)," live=",live," p=",p," dir=",v.normalized())

func end_view(host,slot:int,seq:int,code:int,p:Vector3,dir:Vector3)->void:
	for i in range(flying.size()-1,-1,-1):
		var a:Dictionary=flying[i]
		if not a.live and a.seq==seq and a.owner==slot:
			flying.remove_at(i)
			break
	visual(host,code,p,dir.normalized())

func visual(host,code:int,p:Vector3,d:Vector3)->void:
	host.prepare_fx()
	var fx=host.effects
	if not is_instance_valid(fx):return
	match MK.kind(code):
		0:
			# A small impact mark. No blast, fragments, or splash on AP.
			fx._line(p-d*.6,p+d*.4,.055,DART,.045)
		1:
			fx._puff(fx.FLARE,p,.45,3.8,Color(1.,.7,.34,.9),.107)
			fx._puff(fx.SMOKE,p,1.35,4.,Color(.43,.39,.35,.55),.52,.033,Vector3.UP*3.)
			fx._loop(p,d,.3,MK.area(code),Color(.97,.73,.47,.34),.18)
			host._sound(p,-13.)
		2:
			fx.explode(p,MK.area(code))
			host._sound(p,-7.)

func _actors(host)->Array:
	var tally=host.get_parent().tally
	if tally==null:return []
	var list:Array=tally.live_actors()
	if not tally.variants.forts.is_empty():tally.variants.append_forts(list,host.sc.world_root)
	return list

func _fort(actor)->bool:
	return preload("res://scripts/xinba/research/BlastParts.gd").fort(actor)

func _valid(host,actor)->bool:
	if not is_instance_valid(actor) or actor.get_parent()!=host.sc.world_root or not actor.authority():return false
	if _fort(actor):return not actor.dead and not actor.submerged
	return actor.get_script().resource_path.ends_with("heavy_laser.gd") and actor.hp>0.

func _contact(host,a:Dictionary,step:float,big:Array)->Dictionary:
	var c:Dictionary=host.hit._ray(host.sc,a.p,a.dir,step,0.,true,a.owner,a.seen)
	if not c.ok:return c
	for actor in big:
		if not _valid(host,actor):continue
		var uid:int=-actor.get_instance_id()
		if a.seen.has(uid):continue
		var fort:=_fort(actor)
		var ray:Array=actor.trace(a.p,c.point)
		if fort:
			if ray.size()<2 or not ray[0] is Dictionary or not ray[1] is Vector3:continue
		elif ray.size()<3 or ray[0]!=actor or not ray[1] is String or not ray[2] is Vector3:continue
		var point:Vector3=ray[1 if fort else 2]
		if not point.is_finite() or (point-a.p).dot(a.dir)<-.002 or point.distance_squared_to(a.p)>a.p.distance_squared_to(c.point)+.001:continue
		c={"ok":true,"terrain":false,"did_hit":true,"point":point,"uid":uid,"actor":actor,"part":ray[0 if fort else 1]}
	if not host.hit.variants.groups.is_empty():host.hit.variants.trace(host.sc.world_root,a.p,a.dir,c,a.seen)
	if c.has("direct_body"):c.uid=int(c.direct_body.id)
	return c

# Deal the post-penetration amount to a Destroyer's core. Its standard ventral
# damage channel passes 0.8. Native hit() still owns HP, pilot perks, death,
# scoring and replication. Never apply a second hit for compensation.
func _body(host,unit:Dictionary,amount:float,point:Vector3,axis:Vector3,owner:int,through:bool)->void:
	var sw=host.sc.swarm
	if not sw.balive(unit):return
	var old:Vector3=sw.hit_point
	var at:=point
	if through and sw.bkind(unit)=="destroyer":
		at=Bodies.foot(sw,unit)+Vector3.UP*2.
		amount/=.8
	sw.hit_point=point
	sw.hit(unit,amount,point-axis*40.,owner,at)
	sw.hit_point=old

func _actor(host,actor,part,amount:float,p:Vector3,dir:Vector3,owner:int,through:bool)->void:
	var fort:=_fort(actor)
	if through:
		if fort:
			if part.has("hide"):amount/=.5
			elif part.has("leg"):amount/=.35
	host.hit.owned_hit(actor,part,amount,p,dir,owner==host.sc.player.slot,owner)
	if is_instance_valid(actor) and (actor.dead if fort else actor.hp<=0.):actor.set_meta("_xb_owner",owner)

func _power(a:Dictionary)->float:
	return MK.power(a.code)*float(a.get("gain",1.))

func _blast(host,a:Dictionary,p:Vector3,big:Array)->int:
	var sw=host.sc.swarm
	var r:=MK.area(a.code)
	if r<=0.:return 0
	var he:=MK.kind(a.code)==2
	var damage:=_power(a) if he else float(MK.FRAG[MK.bore(a.code)])*float(a.get("gain",1.))
	var hits:=0
	# Flat damage inside the actual sphere. Test against the standing
	# target, not its feet only. All HE calibres use native splash on forts.
	var marked:Dictionary=a.seen.duplicate()
	for unit in Bodies.collect(sw,p,r+18.):
		if not unit is Dictionary or not unit.has("id") or marked.has(unit.id) or not sw.balive(unit):continue
		var at:Vector3=Bodies.foot(sw,unit)
		if not at.is_finite():continue
		at.y=clampf(p.y,at.y,at.y+float(host.hit.RAIL_HEIGHTS.get(str(sw.bkind(unit)),2.8)))
		if at.distance_squared_to(p)>r*r:continue
		marked[unit.id]=true
		var d:=p.direction_to(at)
		_body(host,unit,damage,at,a.dir if d.is_zero_approx() else d,a.owner,false)
		hits+=1
	for actor in big:
		if not _valid(host,actor):continue
		var uid:int=-actor.get_instance_id()
		if marked.has(uid):continue
		marked[uid]=true
		if he and _fort(actor):
			if _fort_he(host,a,actor,p,{}):hits+=1
			continue
		var contact:=preload("res://scripts/xinba/research/BlastParts.gd").closest(actor,p,r)
		if contact.is_empty():continue
		_actor(host,actor,contact.part,damage,contact.at,a.dir,a.owner,false)
		hits+=1
	if not host.hit.variants.actors.is_empty():hits+=host.hit.variants.blast(host.sc,p,r,damage,a.owner,marked,a.dir)
	return hits

# Use the fort's own splash once. A swarm-wide blast here would also hit
# the ordinary BETA already processed by Mk.57. Reuse the 120 HE hook for
# missed contacts and for direct hits, including the native armour factors.
func _fort_he(host,a:Dictionary,fort,p:Vector3,direct:Dictionary)->bool:
	const BLAST=preload("res://scripts/xinba/research/BlastParts.gd")
	var sc=host.sc
	var r:=MK.area(a.code)
	if not BLAST.live(fort,sc.world_root) or p.distance_squared_to(fort.pos)>(r+105.)*(r+105.):return false
	var before:=BLAST.snapshot(sc,[fort],p,r,direct)
	if before.is_empty():return false
	var sw=sc.swarm
	var wrapped:bool=sw.has_method("xb_splash")
	var nested:bool=wrapped and sw.xb_in_hit
	var bonus=sw.get("xb_bonus")
	var power:=_power(a)
	var knees=fort.knee_hp.duplicate()
	if wrapped:
		if not nested and bonus!=null:power*=bonus.scale(a.owner,false)
		sw.xb_in_hit=true
	fort.splash(p,r,power,FortClass.BLAST_LEG_K)
	BLAST.complete(sc,before,p,r,power,a.owner,a.dir)
	if wrapped:sw.xb_in_hit=nested
	if not is_instance_valid(fort):return true
	if fort.dead:fort.set_meta("_xb_owner",a.owner)
	return fort.dead or fort.body_hp!=before[0][1][-1] or fort.knee_hp!=knees

func _impact(host,a:Dictionary,c:Dictionary,big:Array)->void:
	var hits:=0
	preload("res://scripts/xinba/research/HiveContact.gd").apply(c)
	var k:=MK.kind(a.code)
	if c.has("uid") and not a.seen.has(c.uid):
		a.seen[c.uid]=true
		if c.has("direct_body"):_body(host,c.direct_body,_power(a),c.point,a.dir,a.owner,k!=2)
		elif c.has("direct_variant"):host.hit.variants.damage(host.sc,c.direct_variant,c.variant_part,_power(a),c.point,a.dir,a.owner)
		elif k==2 and _fort(c.actor):
			_fort_he(host,a,c.actor,c.point,{"direct_fort":c.actor,"fort_part":c.part})
		else:_actor(host,c.actor,c.part,_power(a),c.point,a.dir,a.owner,k!=2)
	if k!=0:hits=_blast(host,a,c.point,big)
	if host.verbose:print("MK57 contact ",a.owner,"/",a.seq," ",MK.label(a.code)," at=",c.point," through=",a.seen.size()," extra=",hits," r=",MK.area(a.code))

func _travel(host,a:Dictionary,step:float,big:Array)->bool:
	var stop:=false
	var origin:Vector3=a.p
	if not a.live:a.p+=a.dir*step
	else:
		# At most four different bodies. Preserve unused flight distance
		# when several contacts occur in the same simulation step.
		var left:=step
		while left>.0001:
			var c:=_contact(host,a,left,big)
			if not c.ok:return true
			left-=float(a.p.distance_to(c.point))
			a.p=c.point
			if not c.did_hit:break
			_impact(host,a,c,big)
			stop=MK.kind(a.code)!=0 or c.terrain or not c.has("uid") or a.seen.size()>=MK.MAX_BODIES
			if stop:
				visual(host,a.code,c.point,a.dir)
				if host.net.online():host.coop.mk_end(a)
				break
			var advance:=minf(.025,maxf(0.,left))
			a.p+=a.dir*advance
			left-=advance
	if is_instance_valid(host.effects) and origin.distance_squared_to(a.p)>.001:
		host.effects._line(origin,a.p,.035+MK.bore(a.code)*.017,DART if MK.kind(a.code)==0 else TRACER,.041)
	a.left-=step
	return stop or a.left<=.0001

func advance(host,dt:float)->void:
	if flying.is_empty() or dt<=0.:return
	var active:bool=host.hit._enabled(host.sc)
	var big:=_actors(host) if active else []
	for i in range(flying.size()-1,-1,-1):
		var a:Dictionary=flying[i]
		if (a.live and not active) or _travel(host,a,minf(a.left,MK.VELOCITY*dt),big):flying.remove_at(i)

