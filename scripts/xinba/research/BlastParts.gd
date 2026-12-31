extends RefCounted
## Native splash is authoritative. Supplement only an untouched damage pool
## on verified surface contact. Direct contacts subtract actual HP already
## lost in that pool. A knee and its shin share the same pool.
static func fort(actor)->bool:
	var path:String=actor.get_script().resource_path
	return path.ends_with("fort_class.gd") or path=="res://scripts/big_fort_laser.gd"

static func live(a,world)->bool:
	if not is_instance_valid(a) or a.get_parent()!=world or not a.authority():return false
	if fort(a):return not a.dead and not a.submerged and a.body_hp>0.
	return a.get_script().resource_path.ends_with("heavy_laser.gd") and a.hp>0.

static func leg_ok(a,i:int)->bool:
	return i>=0 and i<a.knee_hp.size() and a.knee_hp[i]>0. and (int(a.severed)&(1<<i))==0

static func _put(out:Dictionary,i:int,part,pt:Vector3,p:Vector3,r:float)->void:
	var d2:=pt.distance_squared_to(p)
	if pt.is_finite() and d2<=r*r and (not out.has(i) or out[i].d2>d2):
		out[i]={"part":part,"at":pt,"d2":d2}

static func _ray(a,is_fort:bool,p:Vector3,end:Vector3,r:float,out:Dictionary)->void:
	var length:=p.distance_to(end)
	if length<=0.001 or not end.is_finite():return
	var point:=p.lerp(end,1.+.2/length)
	var hit:Array=a.trace(p,point)
	if is_fort:
		if hit.size()<2 or not hit[0] is Dictionary or not hit[1] is Vector3:return
		var part:Dictionary=hit[0]
		var i:=int(part.get("knee",part.get("leg",-1)))
		if i>=0 and not leg_ok(a,i):return
		if i<0 and not part.has("hide"):return
		_put(out,i,part,hit[1],p,r)
	elif hit.size()>=3 and hit[0]==a and hit[2] is Vector3:
		# Area damage never acquires the x5 direct-hit eye multiplier.
		_put(out,-1,"hide",hit[2],p,r)

static func _limb(a,i:int,origin:Vector3,p:Vector3,r:float,out:Dictionary)->void:
	var knee:Vector3=a.knee_at(i)
	if p.distance_squared_to(knee)>(r+55.)*(r+55.):return
	_put(out,i,{"knee":i},knee,p,r)
	_ray(a,true,p,knee,r,out)
	if not a.has_method("_posed") or a.get("_foot_tr")==null or i>=a._foot_tr.size() or i>=a._knee_tr.size():return
	# The animated tracks are local. Align using the measured world knee,
	# including heading changes. Never substitute a static downward pillar.
	var local:Vector3=a._posed(a._knee_tr[i])
	var h:Vector3=knee-origin
	if absf(local.y-h.y)>1. or not local.is_finite():return
	var yaw:=atan2(h.x,h.z)-atan2(local.x,local.z)
	var foot:Vector3=origin+a._posed(a._foot_tr[i]).rotated(Vector3.UP,yaw)
	var ends:=[foot]
	if i<a._hip_tr.size():ends.append(origin+a._posed(a._hip_tr[i]).rotated(Vector3.UP,yaw))
	for end in ends:
		var pt:=Geometry3D.get_closest_point_to_segment(p,knee,end)
		if p.distance_squared_to(pt)>(r+6.)*(r+6.):continue
		# An origin inside the leg can be beyond the native entry face.
		# Check the actual leg axis as well as the surface of the collision tube.
		_put(out,i,{"leg":i},pt,p,r)
		_ray(a,true,p,pt,r,out)

static func contacts(a,p:Vector3,r:float,missing:Array=[])->Dictionary:
	var out:={}
	var base:Vector3=a.pos
	if fort(a):
		if p.distance_squared_to(base)>(r+105.)*(r+105.):return out
		if missing.is_empty() or -1 in missing:
			var trunk:Vector3=a.body_at()
			_put(out,-1,{"hide":true},trunk,p,r)
			_ray(a,true,p,trunk,r,out)
		for i in a.knee_hp.size():
			if (missing.is_empty() or i in missing) and leg_ok(a,i):_limb(a,i,base,p,r,out)
	else:
		if p.distance_squared_to(base)>(r+36.)*(r+36.):return out
		var eye:Vector3=a.eye_world()
		var mid:=base+Vector3.UP*clampf(p.y-base.y,2.,18.)
		_put(out,-1,"hide",mid,p,r)
		_put(out,-1,"hide",eye,p,r)
		# Radial tests cover the head, the raised eye and the underside.
		for v in [mid,eye,base+Vector3.UP*15.,base+Vector3.UP*10.,base+Vector3.UP*6.,base,Vector3(p.x,base.y+10.,p.z)]:
			_ray(a,false,p,v,r,out)
	return out

static func closest(a,p:Vector3,r:float)->Dictionary:
	var parts:=contacts(a,p,r)
	var best:={}
	for x in parts.values():
		if best.is_empty() or x.d2<best.d2:best=x
	return best

static func snapshot(sc,actors:Array,p:Vector3,r:float,direct:Dictionary)->Array:
	var before:=[]
	for a in actors:
		if not live(a,sc.world_root) or p.distance_squared_to(a.pos)>(r+105.)*(r+105.):continue
		var pools:={}
		var slot:=-2
		var part:Variant
		if fort(a):
			pools[-1]=a.body_hp
			for i in a.knee_hp.size():
				if leg_ok(a,i):pools[i]=a.knee_hp[i]
			if direct.get("direct_fort")==a:
				part=direct.get("fort_part",{"hide":true})
				slot=int(part.get("knee",part.get("leg",-1)))
		else:
			pools[-1]=a.hp
			if direct.get("direct_heavy")==a:
				slot=-1
				part=direct.get("heavy_part","hide")
		# A Laser Fort eye is an independent pool, not its torso or a knee.
		if part is Dictionary and part.has("node") and a.get_script().resource_path=="res://scripts/big_fort_laser.gd":
			var idx:=int(part.node)
			if idx>=0 and idx<a.eyes.size():
				before.append([a,pools,-3,part,a.eyes[idx].hp])
				continue
		before.append([a,pools,slot,part])
	return before

static func _recipient(a,idx:int)->float:
	if not fort(a):return a.hp
	return a.body_hp if idx==-1 else a.knee_hp[idx]

static func _factor(part)->float:
	if part is String:return 5. if part=="eye" else 1.
	if part.has("leg"):return .35
	return 1. if part.has("knee") else .5

# Called synchronously inside one splash. 'power' already has the launcher's
# multiplier applied. The swarm keeps xb_in_hit true until all top-ups finish.
static func complete(sc,before:Array,p:Vector3,r:float,power:float,by:int,d:Vector3)->void:
	var mine:bool=by==int(sc.player.slot)
	for row in before:
		var a=row[0]
		if not live(a,sc.world_root):continue
		var pools:Dictionary=row[1]
		var idx:int=row[2]
		if idx==-3 and row.size()>4 and row[4]>0.:
			var node:=int(row[3].node)
			if node<a.eyes.size() and a.eyes[node].hp==row[4]:a.hit(row[3],power,p,d,mine)
		if pools.has(idx) and (idx<0 or leg_ok(a,idx)):
			var factor:=_factor(row[3])
			var lost:=maxf(0.,float(pools[idx])-_recipient(a,idx))
			var due:float=power-lost/factor
			if absf(float(pools[idx])-power*factor)<1.e-8:due+=1.e-8
			if due>0. and (lost==0. or a.get_script().resource_path!="res://scripts/big_fort_laser.gd"):a.hit(row[3],due,p,d,mine)

		if not live(a,sc.world_root):continue
		var missing:=[]
		for i in pools:
			if i==idx or (i>=0 and not leg_ok(a,i)):continue
			if _recipient(a,i)==pools[i]:missing.append(i)
		if missing.is_empty():continue
		var near:=contacts(a,p,r,missing)
		for i in near:
			if i not in missing or not live(a,sc.world_root) or (i>=0 and not leg_ok(a,i)):continue
			if _recipient(a,i)!=pools[i]:continue
			var x:Dictionary=near[i]
			var axis:=p.direction_to(x.at)
			var amount:=power*maxf(.2,1.-sqrt(x.d2)/r)
			# NDIV 0.8.1: as FortClass.splash, only a leg the burst is on takes it all.
			if i>=0 and by>0 and x.d2>FortClass.BLAST_ON*FortClass.BLAST_ON:amount*=FortClass.BLAST_LEG_K
			a.hit(x.part,amount,x.at,d if axis.is_zero_approx() else axis,mine)

static func splash(sc,p:Vector3,r:float,dmg:float,by:int,direct:Dictionary,axis:Vector3)->void:
	# The stock explosion already visits the independent native registries.
	# Only supplement a verified direct contact if that very actor lost no HP.
	var extra=direct.get("direct_variant")
	var hp:float=extra.hp if is_instance_valid(extra) else 0.
	_apply_splash(sc,p,r,dmg,by,direct,axis)
	if hp>0. and is_instance_valid(extra) and extra.hp==hp:
		preload("res://scripts/xinba/research/BigContacts.gd").damage(sc,extra,direct.variant_part,dmg,p,axis,by)

static func _apply_splash(sc,p:Vector3,r:float,dmg:float,by:int,direct:Dictionary,axis:Vector3)->void:
	var sw=sc.swarm
	if sw.has_method("xb_splash"):
		sw.xb_splash(p,r,dmg,by,direct,axis)
		return
	# Fallback for the first frame or other compatible swarm implementations.
	var xp=sc.get_node_or_null("/root/Xinba/XinbaResearch")
	var tracked:bool=is_instance_valid(xp) and xp.tally!=null and xp.tally.scene==sc
	var actors:Array=xp.tally.live_actors() if tracked else []
	for key in ["direct_fort","direct_heavy"]:
		if is_instance_valid(direct.get(key)) and not direct[key] in actors:actors.append(direct[key])
	var before:=snapshot(sc,actors,p,r,direct)
	sw.splash_hit(p,r,dmg,by)
	complete(sc,before,p,r,dmg,by,axis)
	if tracked and by>0:xp.tally.credit_fallen(by,actors)

