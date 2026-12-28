extends RefCounted
## A dash sweeps the actual limb joints through the native BETA hit volumes.
## No second knife multiplier: Xb_swarm.blade_hit applies AttackBonus once.
var _seen:={}
var _previous:={}
var _scene:=0
var _pilot:=0
var _dash:=-1
var _style:=""
var _fitted:=false
var _legs:=false
var _actors:=[]
const Knife:=preload("res://scripts/cqb_knife.gd")

func tick(sc,_dt:float,account)->void:
	var p=sc.player
	if not is_instance_valid(p) or p.hd_phase!=2:
		if _dash>=0:
			_previous.clear()
			_actors.clear()
			_dash=-1
		return
	var m=sc.player_model
	if account==null or not is_instance_valid(m) or not is_instance_valid(sc.world_root) or not is_instance_valid(sc.swarm):return
	var key:String=m.style_id()
	if _scene!=sc.get_instance_id() or _pilot!=p.get_instance_id() or _style!=key:
		_scene=sc.get_instance_id()
		_pilot=p.get_instance_id()
		_style=key
		_dash=-1
		var perks:Array=account.fleet.balance.roster.get(account.key_for(key),{}).get("perks",[])
		_legs="carbon_blade" in perks
		_fitted=_legs or "contact" in perks
	if not _fitted or not p.alive or p.phase!="mech" or p.locked_out or not p.input_enabled or sc.get("paused") or sc.get_tree().paused:return
	if _dash!=p.hd_count:
		_dash=p.hd_count
		_seen.clear()
		_previous.clear()
		_actors.clear()
		var tracker=sc.get_node("/root/Xinba/XinbaResearch").tally
		if tracker.scene==sc:
			for a in tracker.forts:
				if is_instance_valid(a) and a.has_method("trace") and a.has_method("authority") and a.authority():_actors.append(a)
	var saved:Vector3=sc.swarm.hit_point
	for i in 2:
		_limb(sc,i,["l_arm","r_arm"][i],m.arms[i],m.forearms[i],m.hands[i])
		if _legs:_limb(sc,i+2,["l_leg","r_leg"][i],m.legs[i],m.shins[i],m.feet[i])
	sc.swarm.hit_point=saved

func _limb(sc,k:int,part:String,root,joint,tip)->void:
	if sc.player.parts.get(part,0.)<=0. or not is_instance_valid(root) or not is_instance_valid(joint) or not is_instance_valid(tip):
		_previous.erase(k)
		return
	var world=sc.world_root
	var now:=[world.to_local(root.global_position),world.to_local(joint.global_position),world.to_local(tip.global_position)]
	var old:Array=_previous.get(k,[])
	for i in 2:_sweep(sc,now[i],now[i+1])
	if not old.is_empty():
		for i in 3:
			var d:float=now[i].distance_squared_to(old[i])
			if d>0.01 and d<24.*24.:_sweep(sc,old[i],now[i])
	_previous[k]=now

func _sweep(sc,a:Vector3,b:Vector3)->void:
	if a.distance_squared_to(b)<0.0001:return
	var sw=sc.swarm
	var p=sc.player
	for mass in 2:
		var skip:=-1
		var skip2:=-1
		for n in 3:
			var c:Dictionary=sw.trace_mass(a,b,Knife.STAB_R,skip,skip2) if mass else sw.trace(a,b,Knife.STAB_R,skip,skip2)
			if not c.has("id"):break
			var id:int=c.id
			skip2=skip
			skip=id
			var at:Vector3=sw.hit_point
			if _seen.has(id) or not at.is_finite() or not sw.balive(c):continue
			_seen[id]=true
			sw.blade_hit(c,Knife.STAB_DMG,p.pos,p.slot,at,sw.HIT_KNIFE_BIT)
	for actor in _actors:
		if not is_instance_valid(actor):continue
		var id:int=-actor.get_instance_id()
		if _seen.has(id) or actor.pos.distance_squared_to(a)>160.*160.:continue
		var fort:bool=actor.get_script().resource_path.ends_with("fort_class.gd")
		if fort:
			if actor.dead or actor.submerged:continue
		elif not actor.get_script().resource_path.ends_with("heavy_laser.gd") or actor.hp<=0.:continue
		var ray=actor.trace(a,b)
		if not ray is Array or ray.size()<2:continue
		# 0.7.10 Fort returns [part, point]. Heavy lasers can include
		# the owner first. Accept only the hit for the queried actor.
		var index:=1 if not fort and ray.size()==3 and ray[0]==actor else 0
		if not ray[index+1] is Vector3 or not (ray[index] is Dictionary if fort else ray[index] is String):continue
		var point:Vector3=ray[index+1]
		if not point.is_finite() or point.distance_squared_to(Geometry3D.get_closest_point_to_segment(point,a,b))>0.01:continue
		_seen[id]=true
		var was:bool=sw.hit_sword
		sw.hit_sword=true
		actor.hit(ray[index],Knife.STAB_DMG,point,(b-a).normalized(),true)
		sw.hit_sword=was