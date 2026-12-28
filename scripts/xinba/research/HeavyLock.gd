extends "res://scripts/xinba/research/YF23Lock.gd"
# Let the stock MissileLock advance the progress, tones, reticle and shared input.
# Its ordinary actor list lacks Fort and Heavy Laser. Only the rack uses these rules.
const TYPES:=["phenix","r376m","aim54cpp","xb_bmpt54","xb_r77"]
const IMPACT_ONLY:=preload("res://scripts/xinba/research/HeavyBlast.gd").IDS
var sight
var ordered:=[]
var outbound:={}
var selection:=[]
var debug_on:="--xinba-lids" in OS.get_cmdline_user_args()
var cached_view:={}
var cached_frame:=-1
var aperture_was:=false

func _init(weapons):
	super(weapons)

func _special()->bool:
	var rack=w.get("pauldron")
	return rack!=null and rack.id in TYPES and pk==rack.pk and sight!=null

func begin(pilot,scene)->void:
	sight=pilot.rack_ui.pods.missiles
	sight.bind_stage(scene)

func _view_info()->Dictionary:
	var stamp:=Engine.get_physics_frames()
	if stamp!=cached_frame:
		cached_frame=stamp
		cached_view=sight._view()
	return cached_view

func _origin(i:int=0)->Vector3:
	var rack=w.pauldron
	var scene=sight.sc
	if rack.nodes.size()>0:
		var side:int=(rack._next+i)%rack.nodes.size()
		var node=rack.nodes[side]
		if is_instance_valid(node):
			var cell=node.get_node_or_null("Missile"+str(int(rack._used[side])+1))
			return scene.world_root.to_local(cell.global_position if is_instance_valid(cell) else node.to_global(rack.muzzle))
	return scene.player.pos

func _valid(t:Dictionary,i:int=0,cone:bool=true)->bool:
	if t.is_empty() or not sight._alive(t) or sight.reserved.has(t.uid) or sight.previous.has(t.uid):return false
	var view:=_view_info()
	if view.is_empty():return false
	var at:Vector3=sight._aim(t)
	if _origin(i).distance_to(at)>3000.0:return false
	return (not cone or _inside(at)) and sight._in_sight(view.eye,at)

func _inside(at:Vector3)->bool:
	var v:=_view_info()
	if v.is_empty():return false
	var delta:Vector3=at-v.eye
	var axis:Vector3=v.axis
	var right:=axis.cross(Vector3.UP)
	right=right.normalized() if right.length_squared()>1e-10 else Vector3.RIGHT
	var forward:=delta.dot(axis)
	return forward>0.0 and absf(delta.dot(right))<=forward*tan(deg_to_rad(5.))+.002 and absf(delta.dot(right.cross(axis)))<=forward*tan(deg_to_rad(v.degrees))+.002

func _find(excluded:Array)->Dictionary:
	var view:=_view_info()
	if view.is_empty():return {}
	var skip:=[]
	for t in excluded:
		if not sight.reserved.has(t.uid):
			sight.reserved[t.uid]=true
			skip.append(t.uid)
	var id:String=w.pauldron.id
	var z:Dictionary=sight._acquire("bmpt54" if id=="xb_bmpt54" else id.trim_prefix("xb_"),_origin(excluded.size()),view)
	for uid in skip:sight.reserved.erase(uid)
	return z

func _pick()->void:
	if not _special():
		super._pick()
		return
	cap=mini(cap,mini(6,w.pauldron.left))
	if n>=cap:
		cand=null
		return
	var used:=[]
	for i in n:used.append(tg[i])
	var best:=_find(used)
	cand=null
	if best.is_empty():return
	best.seeker=sight
	cand=best
	cand_id=int(best.uid) if best.has("body") else -1-int(best.actor.get_instance_id() & 0x3fffffff)
	cand_hh=0.0
	cand_t=0.
	cand_out=0.
	if debug_on:print("XB LOCK CAND ",best.kind," uid ",best.uid," range ",_origin(n).distance_to(sight._aim(best)))

func _alive(t)->bool:
	if t is Dictionary and t.has("uid"):return sight._alive(t)
	return super._alive(t)

static func _at(t,hh:float)->Vector3:
	if t is Dictionary and t.has("uid"):return t.seeker._aim(t)
	return super._at(t,hh)

static func _name(t)->String:
	if t is Dictionary and t.has("uid"):return str(t.kind)
	return super._name(t)

func _in_cone(at:Vector3)->bool:
	if _special():
		var view:=_view_info()
		return not view.is_empty() and _origin().distance_to(at)<=3000.0 and _inside(at) and sight._in_sight(view.eye,at)
	return super._in_cone(at)

func _payload(t:Dictionary)->Array:
	if t.has("body") and sight.sc.swarm.bdet(t.body):return [t.body,Vector3.INF]
	return [{},sight._aim(t)]

func _entry(i:int)->Array:
	if tg[i] is Dictionary and tg[i].has("uid"):return _payload(tg[i])
	return super._entry(i)

func release(src:int)->Array:
	if src!=0 or not _special():return super.release(src)
	selection.clear()
	for i in n:
		if selection.size()>=mini(6,w.pauldron.left):break
		var t=tg[i]
		if t is Dictionary and t.has("uid") and _valid(t,selection.size()):selection.append(t)
	super.release(src)
	if selection.is_empty() and w.pauldron.clock-w.pauldron.last_press<=.42:
		var first:=_find([])
		if not first.is_empty():selection.append(first)
	ordered=selection.duplicate()
	var answer:=[]
	for item in selection:answer.append(_payload(item))
	if debug_on:print("XB LOCK RELEASE ",selection.map(func(v):return [v.uid,v.kind]))
	return answer

# The launch gate can outlive a target. Preserve order and leave ammunition
# in the tubes if no living, visible member of the requested group remains.
func ready_round(rack,k:int)->bool:
	while not ordered.is_empty():
		var t:Dictionary=ordered.front()
		if _valid(t,0,false):
			if k>=rack._targets.size():return false
			rack._targets[k]=_payload(t)
			return true
		ordered.pop_front()
	return false

func flight(rack,ok:bool)->void:
	if not ok or ordered.is_empty():return
	var chosen:Dictionary=ordered.pop_front()
	var pj=w.get("_pj")
	if not is_instance_valid(pj) or pj._live.is_empty():return
	var p
	for candidate in pj._live:
		if candidate.mine and candidate.pk==rack.pk and candidate not in rack.xb_warhead.prior:
			p=candidate
			break
	if p==null:return
	outbound[chosen.uid]=[p,chosen]
	sight.reserved[chosen.uid]=true
	sight.previous[chosen.uid]=sight.owner
	if rack.id in IMPACT_ONLY:
		# Keep the actual lock for guidance, but give the stock proximity
		# check no aim point. Stock terrain and unit collisions stay armed.
		rack.xb_warhead.contact_target=chosen
		p.t0=sight._aim(chosen)
		p.tgt={}
		p.tpt=Vector3.INF
		p.tlast=Vector3.INF
	elif chosen.has("actor") or not sight.sc.swarm.bdet(chosen.body):
		var aim:Vector3=sight._aim(chosen)
		p.tgt={}
		p.tpt=aim
		p.tlast=aim
		p.t0=aim
	# Never let the stock retargeter steal a different salvo round's lock.
	p.reacq=0
	if debug_on:print("XB HEAVY FIRED ",rack.id," ",chosen.kind," uid ",chosen.uid," at ",sight._aim(chosen)," range ",p.pos.distance_to(sight._aim(chosen)))

func steering(rack)->void:
	if aperture_was and rack.aperture<=0.:sight.previous.clear()
	aperture_was=rack.aperture>0.
	var pj=w.get("_pj")
	if outbound.is_empty() or not is_instance_valid(pj):return
	for uid in outbound.keys():
		var p=outbound[uid][0]
		var t:Dictionary=outbound[uid][1]
		if p not in pj._live:
			outbound.erase(uid)
			sight.reserved.erase(uid)
		elif rack.id not in IMPACT_ONLY and (t.has("actor") or p.tgt.is_empty()) and sight._alive(t):
			p.tpt=sight._aim(t)
			p.tlast=p.tpt
			p.reacq=0
