extends RefCounted
## 0.7.12 mission-editor BETA have independent, native script registries.
## Keep their actors separate from the reward table. Only the existing
## world watcher discovers them, on the simulation authority.
const FORT:="res://scripts/big_fort_laser.gd"
const GROUP:="res://scripts/big_creature.gd"
const ALPHA:="res://scripts/alpha_tank.gd"
const REAVER:="res://scripts/reaver.gd"
var actors:Array=[]
var forts:Array=[]
var groups:Dictionary={}

func clear()->void:
	actors.clear()
	forts.clear()
	groups.clear()

func track(a,path:String)->void:
	if path==FORT:
		if not a in forts:forts.append(a)
		return
	if a in actors:return
	var source=a.get_script()
	if path!=ALPHA and path!=REAVER:
		source=source.get_base_script()
		if not source or source.resource_path!=GROUP:return
	actors.append(a)
	groups[source]=true

func prune(world)->void:
	for list in [actors,forts]:
		for i in range(list.size()-1,-1,-1):
			if not is_instance_valid(list[i]) or list[i].get_parent()!=world:list.remove_at(i)
	if actors.is_empty():groups.clear()

func append_forts(list:Array,world)->void:
	for a in forts:
		if is_instance_valid(a) and a.get_parent()==world and not a.dead and not a.submerged and a.authority() and not a in list:list.append(a)

static func live(a,world)->bool:
	if not is_instance_valid(a) or a.get_parent()!=world or a.puppet or a.dead or a.hp<=0.:return false
	return not a.has_method("can_be_hit") or a.can_be_hit()

static func damage(sc,a,part:String,amount:float,at:Vector3,d:Vector3,slot:int)->void:
	if not live(a,sc.world_root) or amount<=0.:return
	var bonus=sc.swarm.get("xb_bonus")
	if bonus!=null and sc.swarm.get("xb_in_hit")!=true:amount*=bonus.scale(slot,false)
	var mine:bool=slot==sc.player.slot
	if a.get_script().resource_path==REAVER:a.hit(amount,at,d,mine,part)
	else:a.hit(part,amount,at,d,mine)
	if is_instance_valid(a) and a.dead:a.set_meta("_xb_owner",slot)

# Stock trace_all returns the closest part in each family. Never extend the
# segment beyond the first terrain/other hit. A penetrator can still reach
# a second member of the same family while leaving a previously hit body.
func trace(world,origin:Vector3,d:Vector3,res:Dictionary,seen:Dictionary={})->void:
	for source in groups:
		var span:float=d.dot(res.point-origin)
		var offset:=0.
		while offset+.0001<span:
			var ray:Array=source.trace_all(origin+d*offset,res.point)
			if ray.size()<3 or not ray[2] is Vector3 or not is_instance_valid(ray[0]):break
			var at:Vector3=ray[2]
			var t:=d.dot(at-origin)
			if not at.is_finite() or t<offset-.002 or t>span+.002:break
			var key:int=-ray[0].get_instance_id()
			if seen.has(key) or not live(ray[0],world):
				offset=maxf(offset,t)+.25
				continue
			for attr in ["actor","part","direct_body","direct_fort","fort_part"]:res.erase(attr)
			res.merge({"direct_variant":ray[0],"variant_part":ray[1],"uid":key,"point":at,"hits":[at],"ids":[],"terrain":false,"did_hit":true},true)
			break

# Only use the anchors to aim probes. The native part test, not a centre
# distance or a replacement box, decides whether to deliver the hit.
static func anchors(a)->Array:
	var out:=[]
	match a.get_script().resource_path:
		ALPHA:out.append(a.pos+Vector3.UP*3.3*a.size)
		REAVER:
			for h in [10.5,18.5,3.]:out.append(a.pos+Vector3.UP*h)
		_:
			for entry in a.parts():out.append(entry[0])
	return out

static func probe(a,p:Vector3,to:Vector3,r:float)->Array:
	var v:=p.direction_to(to)
	if v.is_zero_approx():v=Vector3.UP
	var length:=minf(r,maxf(.01,p.distance_to(to)))
	var ray:Array=a.get_script().trace_all(p,p+v*length)
	if ray.size()<3 or ray[0]!=a or not ray[2] is Vector3:return []
	var pt:Vector3=ray[2]
	if not pt.is_finite() or pt.distance_squared_to(p)>r*r+.0001:return []
	return ray

func blast(sc,p:Vector3,r:float,amount:float,slot:int,marked:Dictionary,fallback:Vector3)->int:
	var hits:=0
	for a in actors.duplicate():
		if not live(a,sc.world_root) or marked.has(-a.get_instance_id()):continue
		var best:=[]
		for aim in anchors(a):
			var ray:=probe(a,p,aim,r)
			if not ray.is_empty() and (best.is_empty() or p.distance_squared_to(ray[2])<p.distance_squared_to(best[2])):best=ray
		if best.is_empty():continue
		var d:=p.direction_to(best[2])
		marked[-a.get_instance_id()]=true
		damage(sc,a,best[1],amount,best[2],fallback if d.is_zero_approx() else d,slot)
		hits+=1
	return hits

# Only a native part within the finite terrain-clipped cylinder counts.
# Preserve Type 99's per-target cooldown and original slug/soak calculation.
func rail(hit,sc,p:Vector3,d:Vector3,span:float,r:float,elapsed:float,interval:float,due:Dictionary,slot:int,res:Dictionary)->void:
	for a in actors.duplicate():
		if not live(a,sc.world_root):continue
		var key:int=-a.get_instance_id()
		var next:=float(due.get(key,elapsed))
		if elapsed+.000001<next:continue
		var ray:Array=a.get_script().trace_all(p,res.point)
		if ray.size()<3 or ray[0]!=a or hit.rail_contact(ray[2]-p,d,span,r,0.)<0.:
			ray=[]
			for aim in anchors(a):
				var t:=d.dot(aim-p)
				if t<0. or t>span:continue
				ray=probe(a,p+d*t,aim,r)
				if not ray.is_empty() and hit.rail_contact(ray[2]-p,d,span,r,0.)>=0.:break
				ray=[]
		if ray.is_empty():continue
		due[key]=(next if elapsed-next<=.035 else elapsed)+interval
		res.ids.append(key)
		res.hits.append(ray[2])
		res.did_hit=true
		var share:=1.
		if a.has_method("parts"):
			for info in a.parts():
				if info[3]==ray[1] and info[2]>0.:
					share=info[2]
					break
		damage(sc,a,ray[1],hit._rail_lethal(a.hp,share),ray[2],d,slot)
