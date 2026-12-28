extends RefCounted
## NDIV 0.7.10. Offline or on a confirmed stock co-op host only.
const BLAST=preload("res://scripts/xinba/research/BlastParts.gd")
const MAX_PILOTS := 8
var network_host:=false
var variants
## Caller consumes the native projectile and owns visuals and projectile motion.
## impact() is read-only: test each traversed segment and explode only once.

const RAIL_RANGE := 1000.0
const BEAM_RANGE := 2200.0
const STEP := 0.02

# Independent actors receive only a native "mine" flag. Preserve it for
# the stock hit/part/kill logic, and supply the shooter for the perk only.
func owned_hit(actor,part,damage:float,point:Vector3,dir:Vector3,mine:bool,slot:int)->void:
	var bonus=actor.get("xb_bonus")
	if bonus==null or slot<=0:
		actor.hit(part,damage,point,dir,mine)
		return
	var saved:int=bonus.shot_slot
	bonus.shot_slot=slot
	actor.hit(part,damage,point,dir,mine)
	bonus.shot_slot=saved

func _enabled(sc: Node) -> bool:
	if not is_instance_valid(sc) or not sc.is_inside_tree() or sc.get_tree().current_scene != sc or not sc.is_node_ready() or not sc.has_method("my_tsf"):
		return false
	var net = sc.get_node_or_null("/root/Net")
	if not is_instance_valid(net) or not net.has_method("online") or (net.online() and (not network_host or not net.is_host() or net.get_script().resource_path!="res://scripts/net.gd" or net.roster.size()>MAX_PILOTS or not net.in_sortie())):
		return false
	var mp = sc.get_multiplayer()
	if mp == null or (not network_host and mp.multiplayer_peer != null and not mp.multiplayer_peer is OfflineMultiplayerPeer):
		return false
	var sw = sc.get("swarm")
	var player = sc.get("player")
	var terrain = sc.get_node_or_null("/root/Terrain")
	return is_instance_valid(sw) and is_instance_valid(player) and player.get("slot") is int and int(player.slot)>=0 and is_instance_valid(terrain) and terrain.has_method("ground") and sw.has_method("trace") and sw.has_method("trace_mass") and sw.has_method("hit") and sw.has_method("splash_hit") and sw.has_method("near") and sw.has_method("balive") and sw.has_method("bpos") and sw.has_method("bhp")

func _empty(point: Vector3) -> Dictionary:
	return {"ok":false,"did_hit":false,"point":point,"terrain":false,"hits":[],"ids":[],"kills":0}

func _clip(terrain: Node, a: Vector3, b: Vector3, out: Dictionary) -> void:
	# Sample height along the horizontal projection. Refine the first crossing.
	if a.y <= terrain.ground(a):
		out.terrain=true
		out.point=a
		return
	var dxz := Vector2(b.x-a.x,b.z-a.z).length()
	var n := maxi(1,ceili(dxz))
	var j := 1
	var last := a
	while j<=n:
		var p := a.lerp(b,float(j)/n)
		var clearance := p.y-float(terrain.ground(p))
		if clearance<=0.0:
			# A vertical shot spans the entire slant range in a single sample.
			for it in 21:
				if last.distance_squared_to(p)<0.000004:break
				var mid := last.lerp(p,0.5)
				if mid.y > terrain.ground(mid):
					last=mid
				else:
					p=mid
			out.terrain=true
			out.point=last
			return
		if j==n:break
		last=p
		# Coarser intervals only well above ground and far from a steep descent.
		var stride := 4 if clearance>30.0 and absf(b.y-a.y)<n*2.0 else 1
		j=mini(n,j+stride)
	out.point=b

func _ray(sc: Node, a: Vector3, dir: Vector3, reach: float, damage: float, stop_on_first: bool, shot_by:int=-1, excluded:Dictionary={}) -> Dictionary:
	var result := _empty(a)
	if not _enabled(sc) or not a.is_finite() or not dir.is_finite() or dir.is_zero_approx() or not is_finite(reach) or reach<=0.0:
		return result
	var unit := dir.normalized()
	var sw = sc.swarm
	var owner_slot := (shot_by if shot_by>0 else int(sc.player.slot))
	var old_kills := int(sc.kills)
	var previous_point: Vector3 = sw.hit_point
	_clip(sc.get_node("/root/Terrain"),a,a+unit*reach,result)
	if stop_on_first:preload("res://scripts/xinba/research/HiveContact.gd").mark(sc,a,result)
	result.ok=true
	result.did_hit=result.terrain
	var end: Vector3 = result.point
	var limit := maxf(0.0,(end-a).dot(unit))
	var cursor := 0.0
	var skip_a := -1
	var skip_b := -1
	var visited := excluded.duplicate()
	for uid in excluded:
		if uid>=0:
			skip_b=skip_a
			skip_a=int(uid)
	# Both trace functions return a creature. Copy hit_point before the next query.
	# Preserve the order of active and mass-simulated contacts and skip repeats.
	while cursor<limit:
		var start := a+unit*cursor
		var body: Dictionary = sw.trace(start,end,0.0,skip_a,skip_b)
		var p: Vector3 = sw.hit_point
		var mass: Dictionary = sw.trace_mass(start,end,0.0,skip_a,skip_b)
		var q: Vector3 = sw.hit_point
		if not mass.is_empty() and q.is_finite() and (body.is_empty() or not p.is_finite() or start.distance_squared_to(q)<start.distance_squared_to(p)):
			body=mass
			p=q
		if body.is_empty() or not p.is_finite() or not body.has("id"):break
		var id := int(body.id)
		var t := (p-a).dot(unit)
		if t>limit+0.002:break
		var seen := visited.has(id)
		skip_b=skip_a
		skip_a=id
		if not seen and t>=cursor-0.002 and sw.balive(body):
			p=a+unit*clampf(t,0.0,limit)
			visited[id]=true
			result.hits.append(p)
			result.ids.append(id)
			result.did_hit=true
			if stop_on_first:
				result.direct_body=body
				result.point=p
				result.terrain=false
				break
			sw.hit_point=p
			sw.hit(body,damage,a,owner_slot,p)
		cursor=maxf(cursor+(0.25 if seen else STEP),t+STEP)
	sw.hit_point=previous_point
	result.kills=int(sc.kills)-old_kills
	return result

func pierce(sc: Node, id: String, origin: Vector3, dir: Vector3, damage: float, max_range: float = BEAM_RANGE, shot_by:int=-1) -> Dictionary:
	if id!="j36l" or damage<=0.0 or not is_finite(damage):
		return _empty(origin)
	var result:=_ray(sc,origin,dir,minf(BEAM_RANGE,max_range),damage,false,shot_by)
	if not result.ok:return result
	# The swarm does not contain Forts or Heavy Lasers. Ask each independent
	# actor once, over the same terrain-clipped segment. Never shorten the beam.
	var end:Vector3=result.point
	var axis:=dir.normalized()
	var span:=axis.dot(end-origin)
	if span<=.001:return result
	var tally=sc.get_node("/root/Xinba/XinbaResearch").tally
	if tally.scene!=sc:return result
	var owner:=shot_by if shot_by>0 else int(sc.player.slot)
	var before:=int(sc.kills)
	for actor in tally.forts:
		if not is_instance_valid(actor) or actor.get_parent()!=sc.world_root or not actor.authority():continue
		var fort:bool=actor.get_script().resource_path.ends_with("fort_class.gd")
		if fort:
			if actor.dead or actor.submerged:continue
		elif not actor.get_script().resource_path.ends_with("heavy_laser.gd") or actor.hp<=0.:continue
		# Fort.trace returns [part, point], HeavyLaser.trace [actor, part, point].
		var ray:Array=actor.trace(origin,end)
		if fort:
			if ray.size()<2 or not ray[0] is Dictionary or not ray[1] is Vector3:continue
		elif ray.size()<3 or ray[0]!=actor or not ray[1] is String or not ray[2] is Vector3:continue
		var point:Vector3=ray[1 if fort else 2]
		var travel:=axis.dot(point-origin)
		if not point.is_finite() or travel<-.002 or travel>span+.002:continue
		result.hits.append(point)
		result.ids.append(-actor.get_instance_id())
		result.did_hit=true
		owned_hit(actor,ray[0 if fort else 1],damage,point,axis,owner==int(sc.player.slot),owner)
		if (actor.dead if fort else actor.hp<=0.):
			actor.set_meta("_xb_owner",owner)
	result.kills+=int(sc.kills)-before
	return result

# Cache only membership in native child order, never collision state. A removed
# or added child invalidates this tick too. A fresh physics tick also catches
# actors assigned their script after entering the tree.
var _fort_world:Node
var _fort_frame:=-1
var _fort_nodes:Array=[]
func _invalidate_forts()->void:
	_fort_frame=-1

func _fort_members(sc:Node)->Array:
	var world=sc.get("world_root")
	if not is_instance_valid(world):return []
	if not is_instance_valid(_fort_world) or _fort_world!=world:
		if is_instance_valid(_fort_world) and _fort_world.child_order_changed.is_connected(_invalidate_forts):
			_fort_world.child_order_changed.disconnect(_invalidate_forts)
		_fort_world=world
		_fort_world.child_order_changed.connect(_invalidate_forts)
		_invalidate_forts()
	var frame:=Engine.get_physics_frames()
	if _fort_frame!=frame:
		_fort_frame=frame
		_fort_nodes.clear()
		for f in world.get_children():
			var script=f.get_script()
			if script and (script.resource_path.ends_with("fort_class.gd") or script.resource_path=="res://scripts/big_fort_laser.gd"):_fort_nodes.append(f)
	return _fort_nodes

func _forts(sc: Node) -> Array:
	# An explosion can mutate the scene. Preserve the pre-blast snapshot.
	var list:Array=[]
	for f in _fort_members(sc):
		if is_instance_valid(f) and not f.dead and not f.submerged and f.authority():list.append(f)
	return list

func impact(sc: Node, origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var result:=_ray(sc,origin,dir,max_range,0.0,true)
	if not result.ok:return result
	# Swarm.trace omits FortClass. Keep the closest contact in the traversed
	# segment, already clipped to terrain and regular BETA. No damage in prediction.
	var axis:=dir.normalized()
	for f in _fort_members(sc):
		if not is_instance_valid(f) or f.dead or f.submerged or not f.authority():continue
		var limit:=origin.distance_to(result.point)
		if limit<0.001:break
		var ray=f.trace(origin,result.point)
		if ray.size()<2 or not ray[1] is Vector3:continue
		var p:Vector3=ray[1]
		var travel:=axis.dot(p-origin)
		if not p.is_finite() or travel< -0.002 or travel>limit+0.002:continue
		result.point=p
		result.terrain=false
		result.did_hit=true
		result.erase("direct_body")
		result.direct_fort=f
		if ray[0] is Dictionary:result.fort_part=ray[0]
		result.hits=[p]
		result.ids=[]
	if variants!=null and not variants.groups.is_empty():variants.trace(sc.world_root,origin,axis,result)
	return result

# NDIV 0.7.9 stores Heavy Lasers outside the normal swarm. Its own
# trace_all returns [actor, part, point]. Trace only the portion still
# visible after terrain, other BETA and Forts have clipped this step.
var _heavy_script = load("res://scripts/heavy_laser.gd")
func trace_heavy(sc:Node,origin:Vector3,dir:Vector3,res:Dictionary)->void:
	if not res.get("ok",false) or not is_instance_valid(sc):return
	var span:float=origin.distance_to(res.point)
	if span<=0.0001:return
	var ray:Array=_heavy_script.trace_all(origin,res.point)
	if ray.size()<3 or not is_instance_valid(ray[0]) or not ray[2] is Vector3:return
	var actor=ray[0]
	if actor.hp<=0. or not actor.authority() or not actor.is_inside_tree() or actor.get_parent()!=sc.world_root:return
	var p:Vector3=ray[2]
	if not p.is_finite() or (p-origin).dot(dir)<0. or origin.distance_to(p)>span+0.001:return
	res.erase("direct_body")
	res.erase("direct_fort")
	res.erase("fort_part")
	res.erase("direct_variant")
	res.erase("variant_part")
	res.erase("uid")
	res.merge({"point":p,"terrain":false,"did_hit":true,"direct_heavy":actor,"heavy_part":ray[1],"hits":[p],"ids":[]},true)

func oth_contact(sc:Node,origin:Vector3,dir:Vector3,reach:float)->Dictionary:
	var contact:=impact(sc,origin,dir,reach)
	trace_heavy(sc,origin,dir,contact)
	return contact

func explode(sc: Node, point: Vector3, damage: float, radius: float, direct_fort=null, direction: Vector3=Vector3.FORWARD, shot_by:int=-1, contact:Dictionary={}) -> Dictionary:
	var result := _empty(point)
	if not _enabled(sc) or not point.is_finite() or not is_finite(radius) or not is_finite(damage) or radius<=0.0 or damage<=0.0:
		return result
	var sw = sc.swarm
	var old_kills := int(sc.kills)
	var observed := []
	for c in sw.near(point,radius):
		if sw.balive(c):
			observed.append([c,sw.bpos(c),sw.bhp(c)])
	var shooter:=shot_by if shot_by>0 else int(sc.player.slot)
	var direct:=contact
	if is_instance_valid(direct_fort) and not contact.has("direct_fort"):
		direct=contact.duplicate()
		direct.direct_fort=direct_fort
	# Observe actual damage for the shot report. BlastParts handles armour,
	# missing surface contacts, pilot bonuses and credit for fallen actors.
	var forts_before:=_forts(sc)
	var heavy=direct.get("direct_heavy")
	var prior_hp:float=heavy.hp if is_instance_valid(heavy) else 0.
	var extra=direct.get("direct_variant")
	var extra_hp:float=extra.hp if is_instance_valid(extra) else 0.
	var saved:Vector3=sw.hit_point
	preload("res://scripts/xinba/research/HiveContact.gd").apply(direct)
	BLAST.splash(sc,point,radius,damage,shooter,direct,direction)
	sw.hit_point=saved
	result.forts=0
	if is_instance_valid(extra) and extra.hp<extra_hp:
		result.hits.append(point)
		result.ids.append(-extra.get_instance_id())
	for f in forts_before:
		if is_instance_valid(f) and f.dead:result.forts+=1
	if is_instance_valid(heavy) and heavy.hp<prior_hp:
		result.hits.append(point)
		result.ids.append(-heavy.get_instance_id())
	for row in observed:
		var c: Dictionary = row[0]
		if not sw.balive(c) or sw.bhp(c)<row[2]:
			result.hits.append(row[1])
			result.ids.append(c.id)
	result.ok=true
	result.kills=int(sc.kills)-old_kills
	result.did_hit=not result.hits.is_empty() or result.kills>0 or result.forts>0
	return result


# Intersect a BETA's upright hit segment with a finite cylinder. Both caps
# are flat. A body behind the muzzle or beyond the terrain cut cannot enter.
const RAIL_HEIGHTS := {"warrior":2.5,"soldier":2.3,"tank":2.8,"laser":3.0,"heavy_laser":21.0,"heavy":21.0,"grappler":12.0,"destroyer":16.0,"fort":66.0,"fortress":66.0}
func rail_contact(rel: Vector3, d: Vector3, reach: float, radius: float, height: float) -> float:
	var t := rel.dot(d)
	var lo := 0.0
	var hi := height
	if absf(d.y)>0.000001:
		var m := -t/d.y
		var n := (reach-t)/d.y
		lo=maxf(lo,minf(m,n))
		hi=minf(hi,maxf(m,n))
		if hi<lo:return -1.0
	elif t<0.0 or t>reach:return -1.0
	var cross_section := rel-d*t
	var axis := Vector3.UP-d*d.y
	var h := clampf(-cross_section.dot(axis)/maxf(0.0000001,axis.length_squared()),lo,hi)
	return h if (cross_section+axis*h).length_squared()<=radius*radius else -1.0

# Fortresses and Heavy Lasers are world actors outside Swarm.near().
# One cooldown per actor, even when several knees and the body overlap.
# A Type 99 contact is lethal. The stock damage routines still own death,
# kill attribution and mission events. Allow for the 0.7.10 flat soak cap
# and use at least a slug-class hit. The crest passes 2% of a square hit.
func _rail_lethal(hp:float, transmitted:float=1.0)->float:
	return maxf(5000.,(maxf(hp,0.)+101.)/transmitted)

func _rail_actors(sc:Node, a:Vector3, d:Vector3, span:float, radius:float, damage:float, elapsed:float, interval:float, due:Dictionary, owner:int, result:Dictionary)->void:
	var tracker=sc.get_node("/root/Xinba/XinbaResearch").tally
	if tracker.scene!=sc:return
	var tracked:Array=tracker.forts
	if variants!=null and not variants.forts.is_empty():
		tracked=tracked.duplicate()
		variants.append_forts(tracked,sc.world_root)
	for actor in tracked:
		if not is_instance_valid(actor) or not actor.is_inside_tree():continue
		var script=actor.get_script()
		if not script:continue
		var big:bool=BLAST.fort(actor)
		if not big and not script.resource_path.ends_with("heavy_laser.gd"):continue
		if not actor.authority():continue
		if big:
			if actor.dead or actor.submerged:continue
		elif actor.hp<=0.:continue
		var key:int=-actor.get_instance_id()
		var next:=float(due.get(key,elapsed))
		if elapsed+.000001<next:continue
		var point:Vector3=actor.body_at() if big else actor.pos
		var part:Variant={"hide":true} if big else "body"
		var touched:=false
		# Prefer the native contact if the centre line intersects the model.
		var ray=actor.trace(a,result.point)
		if ray is Array and ray.size()>=2 and ray[1] is Vector3 and (ray[0] is Dictionary if big else ray[0] is String):
			if rail_contact(ray[1]-a,d,span,radius,0.)>=0.:
				part=ray[0]
				point=ray[1]
				touched=true
		if not touched:
			var height:=rail_contact(point-a,d,span,radius,0. if big else float(RAIL_HEIGHTS.heavy_laser))
			if height>=0.:
				point.y+=height
				touched=true
			elif big:
				var best:=INF
				for j in actor.knee_hp.size():
					if actor.knee_hp[j]<=0. or (int(actor.severed)&(1<<j))!=0:continue
					var at:Vector3=actor.knee_at(j)
					if rail_contact(at-a,d,span,radius,0.)<0.:continue
					var off:float=(at-a).cross(d).length_squared()
					if off<best:
						best=off
						point=at
						part={"knee":j}
						touched=true
		if not touched:continue
		due[key]=(next if elapsed-next<=.035 else elapsed)+interval
		result.ids.append(key)
		result.hits.append(point)
		result.did_hit=true
		# Even a knee-only contact must destroy the Fort, rather than
		# just one leg. Retain the true contact point for the effect.
		if big:
			owned_hit(actor,{"hide":true},_rail_lethal(actor.body_hp,0.5),point,d,owner==int(sc.player.slot),owner)
		else:
			owned_hit(actor,part,_rail_lethal(actor.hp),point,d,owner==int(sc.player.slot),owner)
		if (actor.dead if big else actor.hp<=0.):
			actor.set_meta("_xb_owner",owner)

func rail_volume(sc: Node, a: Vector3, dir: Vector3, damage: float, radius: float, elapsed: float, interval: float, due: Dictionary, shot_by:int=-1) -> Dictionary:
	var result := _empty(a)
	if not _enabled(sc) or not a.is_finite() or not dir.is_finite() or dir.is_zero_approx() or radius<=0.0 or interval<=0.0 or damage<=0.0:return result
	var d := dir.normalized()
	_clip(sc.get_node("/root/Terrain"),a,a+d*RAIL_RANGE,result)
	preload("res://scripts/xinba/research/HiveContact.gd").mark(sc,a,result)
	if result.has("superior") and elapsed>=float(due.get("superior",-1.)):
		preload("res://scripts/xinba/research/HiveContact.gd").apply(result)
		due["superior"]=elapsed+interval
	result.ok=true
	result.did_hit=result.terrain
	var span := minf(RAIL_RANGE,a.distance_to(result.point))
	if span<0.001:return result
	var sw = sc.swarm
	var owner := (shot_by if shot_by>0 else int(sc.player.slot))
	var previous: Vector3=sw.hit_point
	var before := int(sc.kills)
	# Copy candidates before damage, since a kill can modify the swarm.
	var candidates: Array=sw.near(a+d*(span*0.5),span*0.5+76.0).duplicate()
	for c in candidates:
		if not c is Dictionary or not c.has("id") or not sw.balive(c):continue
		var id := int(c.id)
		var next := float(due.get(id,elapsed))
		if elapsed+0.000001<next:continue
		var foot: Vector3=sw.bpos(c)
		var height := float(RAIL_HEIGHTS.get(str(sw.bkind(c)),2.8))
		var h := rail_contact(foot-a,d,span,radius,height)
		if h<0.0:continue
		var point := foot+Vector3.UP*h
		due[id]=(next if elapsed-next<=0.035 else elapsed)+interval
		result.hits.append(point)
		result.ids.append(id)
		result.did_hit=true
		sw.hit_point=point
		var share:=0.02 if sw.bkind(c)=="destroyer" else 1.0
		sw.hit(c,_rail_lethal(sw.bhp(c),share),a,owner,point)
	sw.hit_point=previous
	_rail_actors(sc,a,d,span,radius,damage,elapsed,interval,due,owner,result)
	if variants!=null and not variants.actors.is_empty():variants.rail(self,sc,a,d,span,radius,elapsed,interval,due,owner,result)
	result.kills=int(sc.kills)-before
	return result

