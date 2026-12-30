extends RefCounted
# All flight coordinates are local to the rebased mission world. Only the host
# allocates targets, consumes tubes and applies blast damage in co-op.
const LIGHT_LOCK_M:=1000.
const HEAVY_LOCK_M:=3000.
var SPECS:={}
var gaps:={}
const INTEGRAL:={"r77":"xb_r77","bmpt54":"xb_bmpt54"}
const PAYLOAD=preload("res://scripts/xinba/research/HeavyBlast.gd")
const CHILD_COUNT:=12
var host
var sc
var co
var special
var round_model
var art
var time:=0.
var online:=false
var owner:=0
var ids:=[]
var fired:={}
var cooldown:={}
var next:=[0.,0.]
var requests:={}
var reserved:={}
var previous:={}
var shots:={}
var trace:=false
var launches:=0
var impacts:=0
var last_fail:=[0.,0.]
var locks
var _client_actors:=[]

func _observe_replica(node:Node)->void:
	var script=node.get_script()
	if not script:return
	var path:String=script.resource_path
	if path.ends_with("fort_class.gd") or path.ends_with("heavy_laser.gd") or node.has_meta("big_beta"):
		_client_actors.append(node)

func _seek_actors(big:=false)->Array:
	# Host tally deliberately excludes client replicas. A client may aim at
	# them locally without taking over hits, health, score or AI updates.
	if not online or host.net.is_host():
		var live:Array=host.tally.live_actors()
		if big:
			# Reuse the existing mission registry. Never scan the scene tree
			# per lock, and never add the new targets to the score table.
			live.append_array(host.tally.variants.forts)
			live.append_array(host.tally.variants.actors)
		return live
	for i in range(_client_actors.size()-1,-1,-1):
		var f=_client_actors[i]
		if not is_instance_valid(f) or not f.is_inside_tree():_client_actors.remove_at(i)
	return _client_actors

func _init(pilot):
	var eq=load("res://scripts/equipment.gd")
	for key in ["pod16","mltms18","r376m","aim54cpp","phenix","r77","bmpt54"]:
		var id:String=INTEGRAL.get(key,key)
		if id not in eq.ids("racks",false):continue
		var item:Dictionary=eq.rack(id)
		if item.is_empty() or item.get("pj")==null:continue
		var pj=item.pj
		var heavy:bool=id in PAYLOAD.IDS
		var radius:float=PAYLOAD.radius_for(id) if heavy else pj.radius
		var damage:float=PAYLOAD.POWER if heavy else pj.damage
		SPECS[key]=[int(item.missiles),radius,damage,float(pj.speed),float(pj.lock_range)]
		gaps[key]=float(item.gap)
	host=pilot
	round_model=load("res://scripts/xinba/research/PodRound.gd").new()
	art=load("res://scripts/xinba/research/PodFX.gd").new()
	trace="--pod-log" in OS.get_cmdline_user_args()

# Tubes belong to a pilot and side for the whole sortie, even when the
# shoulder mesh is rebuilt by repair, resupply or a remote model swap.
var release_at:Dictionary={}
var detached:Array=[]
const CLEAR_RAIL:=.13

func bind_stage(stage)->bool:
	if not is_instance_valid(stage.get("player")) or not is_instance_valid(stage.get("world_root")):return false
	if not is_instance_valid(sc) or sc!=stage:_begin(stage)
	return true

func _consume(k:Vector2i,id:String,index:int)->void:
	if not SPECS.has(id) or index<0 or index>=SPECS[id][0]:return
	if index<int(fired.get(k,0)):return
	fired[k]=index+1
	if index+1==SPECS[id][0]:
		# Let the last round clear the rail. Its flight and trail are independent.
		release_at[k]=time+CLEAR_RAIL

func discarded(slot:int,side:int)->bool:
	var k:=Vector2i(slot,side)
	return release_at.has(k) and time>=release_at[k]

func cast_off(root:Node3D,slot:int,side:int)->void:
	# Keep the painted empty shell. Its new parent follows world rebasing,
	# but it no longer follows the shoulder or occupies a firing socket.
	var carrier=sc.player if slot==owner else sc.remotes.get(slot)
	var inherited:=Vector3.ZERO
	if is_instance_valid(carrier):
		var v=carrier.get("vel")
		if v is Vector3 and v.is_finite():inherited=v
	var sign_x:float=-1. if side==0 else 1.
	root.reparent(sc.world_root,true)
	root.name="XBEmptyPod_"+str(slot)+"_"+str(side)
	var lateral:=root.basis.x.normalized()*sign_x
	var impulse:=lateral*9.+Vector3.UP*2.+root.basis.z.normalized()*3.
	detached.append({"node":root,"v":inherited+impulse,"age":0.,"roll":-sign_x*1.8})

func _fall_away(dt:float)->void:
	if detached.is_empty():return
	var terrain=sc.get_node_or_null("/root/Terrain")
	for i in range(detached.size()-1,-1,-1):
		var part:Dictionary=detached[i]
		var box:Node3D=part.node
		if not is_instance_valid(box):
			detached.remove_at(i)
			continue
		part.age+=dt
		part.v*=exp(-.48*dt)
		part.v.y-=9.81*dt
		box.position+=part.v*dt
		box.rotate_object_local(Vector3.BACK,part.roll*dt)
		box.rotate_object_local(Vector3.RIGHT,.8*dt)
		if part.age>=2.4 or (is_instance_valid(terrain) and box.position.y<=terrain.ground(box.position)):
			box.queue_free()
			detached.remove_at(i)

func _begin(stage):
	quad_status=[[],[]]
	release_at.clear()
	detached.clear()
	sc=stage
	special=host.get_node("SpecialWeapons")
	co=special.coop
	owner=int(sc.player.slot)
	online=host.net.online()
	if online:owner=host.net.my_slot
	_client_actors.clear()
	if online and not host.net.is_host():
		if not sc.world_root.child_entered_tree.is_connected(_observe_replica):
			sc.world_root.child_entered_tree.connect(_observe_replica)
		for child in sc.world_root.get_children():_observe_replica(child)
	time=0.
	next=[0.,0.]
	last_fail=[0.,0.]
	fired.clear()
	requests.clear()
	cooldown.clear()
	reserved.clear()
	previous.clear()
	shots.clear()
	launches=0
	impacts=0
	art.clear()

func _mount(slot:int,side:int):
	var m=sc.player_model
	if slot!=owner:
		var remote=sc.remotes.get(slot)
		if not is_instance_valid(remote):return null
		m=remote.get("model")
		if not is_instance_valid(m):m=remote.get("mech")
	if not is_instance_valid(m) or not m.has_method("style_id"):return null
	if online and co.inner_racks.get(slot,["bare","bare"])[side]=="phenix" and m.style_id()!="f14":return null
	if m.style_id()=="su30t4":return host.rack_ui.pods.r77_mount(m,side)
	if m.style_id()=="bmpt":return host.rack_ui.pods.bmpt_mount(m,side)
	if not host.rack_ui.pods.mounts.has(m.style_id()):return null
	var pads=m.style_state.get("v3_pads",[])
	if pads.size()!=2 or not is_instance_valid(pads[side]):return null
	return pads[side].get_node_or_null(host.rack_ui.pods.NODE[side])

var quad_status:=[[],[]]
func tick(stage,m,picks:Array,opened:Array):
	if not bind_stage(stage):return
	if online and not co.active:return
	if host.get_tree().paused or sc.get("world_stopped")==true:return
	var dt:float=host.get_physics_process_delta_time()
	time+=dt
	art.tick_trails(dt)
	_fall_away(dt)
	ids=picks.duplicate()
	# A fresh lid cycle can reacquire a survivor. Never reuse an active lock.
	for uid in previous.keys():
		var shooter:int=previous[uid]
		var lids:Array=co.covers.get(shooter,[false,false]) if online else opened
		if not lids.has(true):previous.erase(uid)
	var state:=[]
	for i in 2:
		if not SPECS.has(ids[i]):continue
		var pod=_mount(owner,i)
		if not is_instance_valid(pod):continue
		var cap:int=SPECS[ids[i]][0]
		var remaining:int=cap-fired.get(Vector2i(owner,i),0)
		var aperture:float=pod.get_meta("aperture",0.)
		var ready:bool=opened[i] and aperture>=.99999
		var trigger:bool=host.pod_keys.firing[i] if SPECS[ids[i]][4]==LIGHT_LOCK_M else host.pod_keys.pressed[i]
		if ready and sc.player.alive and remaining>0 and trigger and time+.00001>=next[i]:
			next[i]=time+float(gaps[ids[i]])
			var view:=_view()
			if view.is_empty():last_fail[i]=time+.6
			elif online:co.ask_missile(i,view)
			else:request(owner,i,view)
		var waiting:bool=not ready and (opened[i] or aperture>0.)
		state.append([i,ids[i],remaining,cap,ready,waiting,time<last_fail[i]])
	
	for side_key in requests.keys():
		if not _fire(side_key.x,side_key.y,requests[side_key].view) and requests[side_key].until>time:continue
		requests.erase(side_key)
	for key in shots.keys():
		if shots.has(key):_advance(key,shots[key],dt)
	if state.size()>0:
		for a in state:a[2]=a[3]-fired.get(Vector2i(owner,a[0]),0)
		if m.style_id()=="f14" and "phenix" in ids:
			quad_status=[[],[]]
			for a in state:quad_status[a[0]]=a
			if is_instance_valid(art.hud):art.hud.hide()
		else:art.display(host,sc,state)
	elif is_instance_valid(art.hud):art.hud.hide()
	if not locks and not shots.is_empty():locks=load("res://scripts/xinba/research/PodLocks.gd").new()
	if locks:locks.tick(sc,owner,shots)

func _view()->Dictionary:
	var world:Node3D=sc.world_root
	var viewport:=world.get_viewport()
	var camera:=viewport.get_camera_3d()
	if not is_instance_valid(camera):return {}
	var rect:=viewport.get_visible_rect()
	var center:=preload("res://scripts/xinba/research/LockSight.gd").sight_pixel(sc,camera,rect)
	if not center.is_finite():return {}
	var inverse:=world.global_transform.affine_inverse()
	var ray:=camera.project_ray_normal(center)
	# Preserve the existing vertical cone and network field at every zoom.
	# Moving the reference to an off-axis sight would shrink its angular width.
	var reference:=rect.get_center()
	if sc.get("chase_cam")==camera:reference.y-=.021*rect.size.y
	var rim:=camera.project_ray_normal(reference+Vector2(0,rect.size.y*.128))
	var degrees:=clampf(rad_to_deg(camera.project_ray_normal(reference).angle_to(rim)),.5,10.)
	return {"eye":inverse*camera.project_ray_origin(center),"axis":(inverse.basis*ray).normalized(),"degrees":degrees}

func request(slot:int,side:int,view:Dictionary):
	if not is_instance_valid(sc) or side<0 or side>1:return
	if online and (not host.net.is_host() or not co.active or not co._alive(slot)):return
	var k:=Vector2i(slot,side)
	if time+.0001<cooldown.get(k,0.):return
	# Wait briefly for a remote lid animation that started one packet late.
	requests[k]={"until":time+(.18 if slot!=owner else 0.),"view":view}

func _fire(slot:int,side:int,view:Dictionary)->bool:
	var k:=Vector2i(slot,side)
	if not sc.player.alive and slot==owner:return true
	if online and (not co._alive(slot) or not co.covers.get(slot,[false,false])[side]):return true
	var pod=_mount(slot,side)
	if not is_instance_valid(pod) or pod.get_meta("aperture",0.)<.99999:return false
	var id:String=pod.get_meta("pod")
	if not SPECS.has(id) or (online and co.pod_id(slot,side)!=id):return true
	var idx:int=fired.get(k,0)
	if idx>=SPECS[id][0] or idx>=round_model.count(pod):return true
	cooldown[k]=time+(.24 if online and slot!=owner else float(gaps[id]))
	var to_sim:Transform3D=sc.world_root.global_transform.affine_inverse()
	var p:Vector3
	var d:Vector3
	if id=="bmpt54":
		var model=pod.get_parent()
		p=to_sim*host.bmpt.launch(model,side,idx)
		d=(to_sim.basis*host.bmpt.forward(model)).normalized()
		if not p.is_finite() or not d.is_finite() or d.is_zero_approx():return true
	else:
		var pose:Transform3D=to_sim*round_model.entry(pod,idx)
		p=pose.origin
		d=-pose.basis.z.normalized()
	var target:=_acquire(id,p,view)
	if target.is_empty():
		if slot==owner:last_fail[side]=time+.6
		elif online:co.no_lock(slot,side)
		return true
	var key:=Vector3i(slot,side,idx)
	var aim:Vector3=_aim(target)
	if not _spawn(key,pod,id,p,d,aim,target):return true
	if slot==owner:last_fail[side]=0.
	reserved[target.uid]=key
	previous[target.uid]=slot
	if online:co.emit_missile(slot,side,idx,p,d,aim)
	if trace:print("POD_LAUNCH ",key," ",id," t=",time," uid=",target.uid," ",target.kind," origin=",p," d=",d," aim=",aim," open=",pod.get_meta("aperture"))
	return true

func _aim(t:Dictionary)->Vector3:
	if t.has("actor"):
		if t.kind in ["fort","fort_laser"]:return t.actor.body_at()
		if t.kind=="heavy_laser":return t.actor.eye_world()
		if t.kind in ["aberrant_alpha","aberrant_brute"]:return t.actor.pos+Vector3.UP*3.3*t.actor.size
		if t.kind=="reaver":return t.actor.pos+Vector3.UP*10.5
		var parts:Array=t.actor.parts()
		if parts.is_empty():return t.actor.pos
		var center=parts[0]
		for part in parts:
			if part[1]>center[1]:center=part
		return center[0]
	var sw=sc.swarm
	var foot:Vector3=sw.bpos(t.body)
	if not sw.bdet(t.body):
		foot=sw._where_c(t.body)
		foot.y=host.get_node("/root/Terrain").ground(foot)
	return foot+Vector3.UP*float({"destroyer":6.,"grappler":4.,"laser":1.5}.get(t.kind,1.))

func _alive(t:Dictionary)->bool:
	if t.is_empty():return false
	if t.has("actor"):
		if not is_instance_valid(t.actor) or not t.actor.is_inside_tree():return false
		if t.actor.get_parent()!=sc.world_root or t.actor.get("asleep")==true:return false
		if t.kind in ["fort","fort_laser"]:return not t.actor.dead and not t.actor.submerged
		if t.kind=="heavy_laser":return t.actor.hp>0.
		if t.actor.dead or t.actor.hp<=0.:return false
		return not t.actor.has_method("can_be_hit") or t.actor.can_be_hit()
	return not t.body.is_empty() and t.body.get("id") == t.uid and sc.swarm.balive(t.body)

func _in_sight(eye:Vector3,at:Vector3)->bool:
	var terrain=host.get_node("/root/Terrain")
	var steps:=clampi(ceili(eye.distance_to(at)/15.),2,280)
	for j in range(1,steps):
		var p:=eye.lerp(at,float(j)/steps)
		if p.y<terrain.ground(p):return false
	return true

# Long-range missiles only. Mission IDs are assigned by the operation
# spawner. Ignore unknown scripted enemies without known aim geometry.
const BIG_TARGETS:=["fort_laser","artillery","spitter","tunneler","reaver","aberrant_brute","aberrant_alpha"]
const NEAREST:=13
const HORIZONTAL_LIMIT:=tan(deg_to_rad(5.))
const LOCK_ORDER:={
	"fort_laser":0,
	"heavy_laser":1,"heavy":1,"heavy laser":1,"h_laser":1,"laser_heavy":1,
	"laser":2,"artillery":3,"spitter":4,"tunneler":5,
	"fort":6,"fortress":6,"reaver":7,"aberrant_brute":8,"aberrant_alpha":9,
	"destroyer":10,"grappler":11,"tank":12
}

func _acquire(id:String,p:Vector3,view:Dictionary)->Dictionary:
	var best_rank:=NEAREST
	var max_dist:float=SPECS[id][4]
	var big:bool=SPECS[id][4]==HEAVY_LOCK_M
	var eye:Vector3=view.eye
	var axis:Vector3=view.axis
	# Use the shooter's reticle ray in both solo and co-op, never the
	# launch direction or the host's camera. A vertical ray has no yaw.
	var right:=axis.cross(Vector3.UP)
	right=right.normalized() if right.length_squared()>1e-10 else Vector3.RIGHT
	var up:=right.cross(axis)
	var pitch:=deg_to_rad(view.degrees)
	var vertical:=tan(pitch)
	var minimum:=cos(pitch)
	# The broad test must include the corners of the aiming window.
	var corner_cos:=1./sqrt(1.+HORIZONTAL_LIMIT*HORIZONTAL_LIMIT+vertical*vertical)
	var best:={}
	var score:=INF
	var sw=sc.swarm
	# Use the reticle, independent of the tube's own launch orientation.
	var candidates:=[]
	for f in _seek_actors(big):
		if not is_instance_valid(f) or not f.is_inside_tree():continue
		var uid:int=-f.get_instance_id()
		if reserved.has(uid) or previous.has(uid):continue
		var kind:String=str(f.get_meta("big_beta",""))
		if kind!="":
			if not big or kind not in BIG_TARGETS:continue
		else:
			var path:String=f.get_script().resource_path
			if path.ends_with("fort_class.gd"):kind="fort"
			elif path.ends_with("heavy_laser.gd"):kind="heavy_laser"
			else:continue
		var entry:={"uid":uid,"kind":kind,"actor":f}
		if _alive(entry):candidates.append(entry)
	for body in sw.near(p,max_dist):
		if not body is Dictionary or not body.has("id") or reserved.has(body.id) or previous.has(body.id) or not sw.balive(body):continue
		var rel:Vector3=sw.bpos(body)-eye
		if rel.dot(axis)+7.<rel.length()*corner_cos:continue
		candidates.append({"body":body,"uid":body.id,"kind":str(sw.bkind(body))})
	# Only detached, individually simulated enemies enter near(). Distant
	# formations are still live targets. Cull entire formations in XZ first.
	if big:
		var flat:=Vector3(axis.x,0.,axis.z).normalized()
		for group in sw.blobs:
			if group.get("asleep",false):continue
			var center:Vector3=group.pos-eye
			center.y=0.
			var radius:=float(group.er)+25.
			var along:=flat.dot(center)
			if along < -radius or center.length_squared()>pow(max_dist+radius,2.):continue
			if absf(right.dot(center))>maxf(0.,along)*HORIZONTAL_LIMIT*1.3+radius:continue
			for body in group.creatures:
				if not body is Dictionary or body.is_empty() or sw.bdet(body) or not sw.balive(body):continue
				var uid:int=body.id
				if reserved.has(uid) or previous.has(uid):continue
				var at:Vector3=sw._where_c(body)
				if absf(right.dot(at-eye))>max_dist*HORIZONTAL_LIMIT+.01:continue
				candidates.append({"body":body,"uid":uid,"kind":str(sw.bkind(body))})
	for t in candidates:
		var rank:=int(LOCK_ORDER.get(t.kind,NEAREST)) if big else 0
		if rank>best_rank:continue
		var at:=_aim(t)
		var dist:=p.distance_to(at)
		if dist>max_dist:continue
		var delta:Vector3=at-eye
		var forward:=delta.dot(axis)
		if forward<=0.:continue
		# Allow for sub-centimetre rounding at exact angular boundaries.
		if absf(delta.dot(right))>forward*HORIZONTAL_LIMIT+.002:continue
		if absf(delta.dot(up))>forward*vertical+.002:continue
		var dot:=forward/delta.length()
		var rate:=dist if rank==NEAREST else sqrt(maxf(0.,1.-dot)/(1.-minimum))+.012*dist/max_dist
		if rank==best_rank and rate>=score:continue
		if not _in_sight(eye,at):continue
		best_rank=rank
		score=rate
		best=t
	return best

func _spawn(key:Vector3i,root,id:String,p:Vector3,d:Vector3,aim:Vector3,target:Dictionary)->bool:
	if shots.has(key) or key.z<fired.get(Vector2i(key.x,key.y),0):return false
	var k:=Vector2i(key.x,key.y)
	var length:float=round_model.length_m(root)
	var body=round_model.create(root,key.z)
	if not is_instance_valid(body):return false
	sc.world_root.add_child(body)
	round_model.launch(root,key.z)
	_consume(k,id,key.z)
	launches+=1
	var shot:={"p":p,"d":d,"aim":aim,"target":target,"age":0.,"body":body,"id":id,"length":length,"remote":target.is_empty(),"speed":48.}
	shots[key]=shot
	art.start(sc,special,shot)
	return true

func receive(slot:int,side:int,index:int,origin:Vector3,forward:Vector3,aim:Vector3):
	if not online or host.net.is_host() or not is_instance_valid(sc):return
	# A reliable launch event spends the tube even when the remote mesh
	# is temporarily absent. Never turn missing visuals into a reload.
	if side<0 or side>1 or not co.racks.has(slot):return
	var id:String=co.pod_id(slot,side)
	var k:=Vector2i(slot,side)
	if not SPECS.has(id) or index<fired.get(k,0) or index>=SPECS[id][0]:return
	if slot==owner:last_fail[side]=0.
	var root=_mount(slot,side)
	if is_instance_valid(root) and root.get_meta("pod","")==id:
		if _spawn(Vector3i(slot,side,index),root,id,origin,forward.normalized(),aim,{}):return
	_consume(k,id,index)

func track(slot:int,side:int,index:int,aim:Vector3):
	var key:=Vector3i(slot,side,index)
	if not online or host.net.is_host() or not shots.has(key) or shots[key].has("cluster") or not aim.is_finite():return
	shots[key].aim=aim

func _advance(key:Vector3i,a:Dictionary,dt:float):
	var spec:Array=SPECS[a.id]
	a.age+=dt
	if a.has("cluster"):
		_fall(key,a,dt)
		return
	if not a.remote and _alive(a.target):
		a.aim=_aim(a.target)
		if online:co.track_missile(key.x,key.y,key.z,a.aim)
	var v:Vector3=a.aim-a.p
	var dist:=v.length()
	var end:Vector3
	var reach:=false
	if not round_model.data[a.id].vertical and a.age>.115:
		# Both Phoenix launchers first clear the rail. Use a raised arc
		# between its exit and the moving aim, with a steep final descent.
		if not a.has("exit"):
			a.exit=a.p
			a.rise=clampf(dist*.34,12.,420.)+maxf(0.,a.exit.y-a.aim.y)*.12
			a.span=maxf(1.,dist+a.rise*.64)
			a.phase=0.
		a.speed=move_toward(a.speed,float(spec[3]),dt*560.)
		a.phase=minf(1.,a.phase+dt*a.speed/a.span)
		var t:float=a.phase
		var along:=t+.92*t*t*(1.-t)
		end=a.exit.lerp(a.aim,along)
		end.y=lerpf(a.exit.y,a.aim.y,smoothstep(0.,1.,t))+6.75*a.rise*t*t*(1.-t)
		if a.p.distance_squared_to(end)>.000001:a.d=(end-a.p).normalized()
		if not a.remote and a.id=="phenix" and t>=.72 and a.d.y<0.:
			if online:co.split_missile(key,a.p,a.aim)
			_split(key,a,a.p,a.aim)
			return
		reach=t>=1.
	else:
		# Clear the immediate ridge after leaving the tube and descend onto the lock.
		var loft:=minf(120.,dist*.45)*smoothstep(12.,270.,dist)
		var desired:Vector3=(v+Vector3.UP*loft).normalized()
		# The first segment follows the actual tube, even for a nearly vertical shot.
		if a.age>.115 and dist>.01:
			var u:Vector3=a.d
			var axis:=u.cross(desired)
			if axis.length_squared()<.00000001:axis=u.cross(Vector3.RIGHT if absf(u.x)<.9 else Vector3.UP)
			var angle:=minf(u.angle_to(desired),dt*(6.8+minf(16.,220./maxf(1.,dist))))
			a.d=u.rotated(axis.normalized(),angle).normalized()
		var aligned:bool=a.d.dot(desired)>.86
		var top:float=spec[3]
		if not aligned:top=minf(top,maxf(46.,dist*1.55))
		a.speed=move_toward(a.speed,top,dt*560.)
		var step:float=dt*a.speed
		end=a.p+a.d*step
		reach=aligned and dist<=step+1.5
		if reach:end=a.aim
	if a.remote:
		if a.age>17.:
			_drop(key)
			return
		if a.get("arrived",false):return
		if reach:
			a.arrived=true
			a.body.hide()
	else:
		var terrain=host.get_node("/root/Terrain")
		if end.y<=terrain.ground(end):
			end.y=terrain.ground(end)
			reach=true
		if reach or a.age>15.:
			_blast(key,a,end)
			if online:co.finish_missile(key.x,key.y,key.z,end)
			finish(key.x,key.y,key.z,end)
			return
	a.p=end
	art.move(a)

func receive_split(key:Vector3i,pos:Vector3,goal:Vector3):
	if not online or host.net.is_host() or not shots.has(key):return
	var a:Dictionary=shots[key]
	if a.id!="phenix" or a.has("cluster"):return
	_split(key,a,pos,goal)

func _split(key:Vector3i,a:Dictionary,pos:Vector3,goal:Vector3):
	# One lock and one spent tube survive the visual separation. Only the
	# host resolves the twelve bursts. No extra detonation for the carrier.
	art.linger(a,pos)
	if is_instance_valid(a.trail):a.trail.queue_free()
	a.p=pos
	a.aim=goal
	a.cluster=[]
	a.elapsed=0.
	a.duration=clampf(pos.distance_to(goal)/495.,.38,1.28)
	var terrain=host.get_node("/root/Terrain")
	# Preserve one centre hit, fan the other eleven across a wider footprint.
	var spread:=1.30*1.30*clampf(pos.distance_to(goal)*.19,12.,46.)
	for i in CHILD_COUNT:
		var theta:=float(i)*2.39996323
		var radial:=Vector3(cos(theta),0.,sin(theta))*sqrt(float(i)/(CHILD_COUNT-1))
		var at:=goal+radial*spread
		if i>0:at.y=terrain.ground(at)
		var body:Node3D=a.body.duplicate(0)
		body.name="PhenixChild"+str(i)
		body.get_child(0).scale*=.38
		sc.world_root.add_child(body)
		body.show()
		var sub:={"p":pos,"d":a.d,"length":a.length*.38,"small":true,"body":body,"aim":at,
			"radial":radial,"id":"phenix","target":a.target if i==0 else {}}
		art.create_trail(sc,sub)
		art.move(sub)
		a.cluster.append(sub)
	a.body.queue_free()
	a.body=a.cluster[0].body
	a.trail=a.cluster[0].trail
	if trace:print("POD_SPLIT ",key," descending=",a.d.y," count=",a.cluster.size()," pos=",pos," goal=",goal)

func _fall(key:Vector3i,a:Dictionary,dt:float):
	if a.age>17.:
		_drop(key)
		return
	if a.get("arrived",false):return
	a.elapsed+=dt
	var t:=minf(1.,a.elapsed/a.duration)
	for sub in a.cluster:
		var end:Vector3=a.p.lerp(sub.aim,t)+sub.radial*11.7*sin(PI*t)
		if sub.p.distance_squared_to(end)>.000001:sub.d=(end-sub.p).normalized()
		sub.p=end
		art.move(sub)
	if t<1.:return
	a.arrived=true
	if a.remote:
		for sub in a.cluster:sub.body.hide()
		return
	for sub in a.cluster:_blast(key,sub,sub.aim)
	if online:co.finish_missile(key.x,key.y,key.z,a.aim)
	finish(key.x,key.y,key.z,a.aim)

const BLAST=preload("res://scripts/xinba/research/BlastParts.gd")
func _blast(key:Vector3i,a:Dictionary,p:Vector3):
	if a.get("remote",false) or not p.is_finite():return
	if online and (not host.net.is_host() or not co.active):return
	var sw=sc.swarm
	var spec:Array=SPECS[a.id]
	var r:float=spec[1]
	var damage:float=spec[2]
	var saved:Vector3=sw.hit_point
	var t:Dictionary=a.target
	var direct:bool=_alive(t) and p.distance_squared_to(_aim(t))<9.
	if a.id in ["r376m","aim54cpp","bmpt54"] and not a.get("small",false):
		BLAST.splash(sc,p,r,damage,key.x,{"xb_heavy":true},a.d)
	else:
		var contact:={}
		var hp:=0.
		if direct:
			if t.has("actor") and t.kind=="heavy_laser":contact={"direct_heavy":t.actor,"heavy_part":"hide"}
			elif t.has("actor") and t.kind in ["fort","fort_laser"]:contact={"direct_fort":t.actor,"fort_part":{"hide":true}}
			elif t.has("body"):hp=sw.bhp(t.body)
		BLAST.splash(sc,p,r,damage,key.x,contact,a.d)
		if direct and hp>0. and _alive(t) and sw.bhp(t.body)==hp:
			sw.hit_point=p
			sw.hit(t.body,damage,p-a.d*2.,key.x,p)
	sw.hit_point=saved
	if trace:
		if a.get("small",false):print("POD_CHILD ",key," r=",r," damage=",damage," pos=",p)
		if t.has("uid"):print("POD_HIT ",key," ",a.id," uid=",t.uid," dir=",direct," r=",r," damage=",damage," pos=",p," alive=",_alive(t))

func finish(slot:int,side:int,index:int,position:Vector3):
	var key:=Vector3i(slot,side,index)
	if not shots.has(key):return
	var spec:Array=SPECS[shots[key].id]
	special.prepare_fx()
	var a:Dictionary=shots[key]
	if a.has("cluster"):
		for sub in a.cluster:
			if is_instance_valid(special.effects):special.effects.explode(sub.aim,spec[1])
			art.linger(sub,sub.aim)
		a.trail=null
	else:
		if is_instance_valid(special.effects):special.effects.explode(position,spec[1])
		art.linger(a,position)
	special._sound(position,-5. if spec[4]==HEAVY_LOCK_M else -10.)
	impacts+=1
	_drop(key)

func _drop(key:Vector3i):
	var a:Dictionary=shots[key]
	if a.target.has("uid"):reserved.erase(a.target.uid)
	for piece in a.get("cluster",[a]):
		if is_instance_valid(piece.body):piece.body.queue_free()
		if is_instance_valid(piece.trail):piece.trail.queue_free()
	shots.erase(key)
