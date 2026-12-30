extends RefCounted
# Original 3.5.1 shoulder trajectories on 0.7.10 projectile objects. Only
# velocity is guided here. The engine advances the round and owns collision,
# smoke, network snapshots, scoring and the centre hit of a Phenix cluster.
const PAYLOAD=preload("res://scripts/xinba/research/HeavyBlast.gd")
const LIGHT := ["pod16","mltms18"]
const COUNT := 12
const SPLIT := 0.72
const CLEAR := .115
var flight_skin=preload("res://scripts/xinba/research/FlightPaint.gd").new()
var watching:=[]
var packs:=[]
var prior:=[]
var contact_target:Dictionary={}
var log_on:="--pod-log" in OS.get_cmdline_user_args()
var ribbon:StandardMaterial3D
var tube:=Vector3.ZERO
var ignition:AudioStreamPlayer

func prepare_sound(w:Node)->void:
	if is_instance_valid(ignition):return
	var path:="res://xinba".path_join("NDIV_Research/Pods/ignition.wav")
	if not FileAccess.file_exists(path):return
	var sample:=AudioStreamWAV.load_from_file(path)
	if not sample:return
	ignition=AudioStreamPlayer.new()
	ignition.name="RackIgnition"
	ignition.stream=sample
	ignition.max_polyphony=3
	ignition.volume_db=-2.
	if AudioServer.get_bus_index("SFX")>=0:ignition.bus="SFX"
	w.add_child(ignition)

func before(rack,_k:int)->void:
	contact_target={}
	prior.clear()
	var pj=rack.w.get("_pj")
	if is_instance_valid(pj):prior.assign(pj._live)
	# Sample the occupied cell before the stock launcher advances its cursor.
	tube=Vector3.ZERO
	if rack.nodes.is_empty():return
	var side:int=rack._next%rack.nodes.size()
	if side>=rack._used.size() or not is_instance_valid(rack.nodes[side]):return
	var root=rack.nodes[side]
	var cell=root.get_node_or_null("Missile"+str(1+rack._used[side]))
	if not is_instance_valid(cell):return
	var world=rack.w.get_tree().current_scene.world_root
	var xf:Basis=world.global_transform.basis.inverse()*cell.global_basis
	if rack.id in LIGHT:
		# Standard pods have upright cells (Y). The P100 grid already has
		# each local -Z axis aligned with its sloping launch plate.
		tube=(-xf.z if rack.integrated else xf.y).normalized()
	else:tube=-xf.z.normalized()
	rack.muzzle=cell.position

func after(rack,_k:int,ok:bool)->void:
	if ok and is_instance_valid(ignition):
		ignition.play()
		if log_on:print("XB IGNITION ",rack.id," ",ignition.bus," ",ignition.playing)
	var pj=rack.w.get("_pj")
	if ok and is_instance_valid(pj):
		for p in pj._live:
			if p in prior or not p.mine or p.pk!=rack.pk:continue
			# Per-round settings must never leak into the registry or other shots.
			var individual=p.pk.get_script().new()
			for prop in p.pk.get_script().get_script_property_list():
				if prop.usage&PROPERTY_USAGE_SCRIPT_VARIABLE:
					individual.set(prop.name,p.pk.get(prop.name))
			if rack.id in PAYLOAD.IDS:
				individual.radius=PAYLOAD.radius_for(rack.id)
				individual.damage=PAYLOAD.POWER
				# One stock burst. Do not create an inner explosion.
				individual.falloff=0.
			var axis:Vector3=tube if not tube.is_zero_approx() else p.vel.normalized()
			individual.turn=0.
			individual.accel=0.
			p.pk=individual
			preload("res://scripts/xinba/research/BeamContact.gd").xb_tag_missile(p,str(rack.id))
			var rec:={"p":p,"id":rack.id,"mid":p.mid,"d":axis,"speed":48.,"age":0.,"phase":0.}
			if not contact_target.is_empty():
				rec.contact=contact_target
				rec.aim=p.t0
			elif not p.t0.is_finite() and not p.tlast.is_finite() and rack.w._aim_point.is_finite():rec.free=rack.w._aim_point
			watching.append(rec)
			flight_skin.launch(rack,rec)
			if log_on:print("XB PAYLOAD ",rack.id," #",p.mid," radius=",p.pk.radius," damage=",p.pk.damage," before debit=",rack.left," axis=",axis)
			break
	contact_target={}
	prior.clear()

func advance(rack,dt:float)->void:
	if dt<=0. or (watching.is_empty() and packs.is_empty()):return
	var w=rack.w
	var pj=w.get("_pj")
	var sc=w.get_tree().current_scene
	if not is_instance_valid(pj) or not is_instance_valid(sc) or not is_instance_valid(sc.get("world_root")):return
	for j in range(watching.size()-1,-1,-1):
		var a:Dictionary=watching[j]
		var p=a.p
		if p not in pj._live or p.mid!=a.mid:
			flight_skin.retire(a)
			watching.remove_at(j)
			continue
		var goal:Vector3=p.tlast
		if a.has("contact"):
			goal=_contact_aim(sc,rack.w.missile_lock.sight,a)
		if not goal.is_finite():goal=p.t0
		if not goal.is_finite():
			if a.has("free"):_unlocked(a,dt)
			p.vel=a.d*a.speed
			flight_skin.move(a)
			continue
		_guide(sc,a,goal,dt)
		flight_skin.move(a)
	for j in range(packs.size()-1,-1,-1):
		if _step(sc,pj,packs[j],dt):packs.remove_at(j)

func _contact_aim(sc,sight,a:Dictionary)->Vector3:
	# A salvo can lose its second lock to the first explosion. Commit to
	# the last known X/Z on loss, even if that unit slot is recycled.
	if not a.contact.is_empty():
		if sight._alive(a.contact):
			a.aim=sight._aim(a.contact)
		else:
			a.contact={}
			a.aim.y=sc.get_node("/root/Terrain").ground(a.aim)
			if log_on:print("XB IMPACT ground #",a.mid," ",a.aim)
	return a.aim

# No lock: out of the tube, over towards the point the pilot aimed at, then straight on.
func _unlocked(a:Dictionary,dt:float)->void:
	var p=a.p
	a.age+=dt
	if a.age<=CLEAR:return
	var v:Vector3=a.free-p.pos
	if not a.has("past") and v.length()>60.:
		var want:=v.normalized()
		var axis:Vector3=a.d.cross(want)
		if axis.length_squared()>.00000001:
			a.d=a.d.rotated(axis.normalized(),minf(a.d.angle_to(want),dt*6.8)).normalized()
		a.speed=move_toward(a.speed,p.pk.speed if a.d.dot(want)>.86 else minf(p.pk.speed,maxf(46.,v.length()*1.55)),dt*560.)
	else:a.past=true

func _guide(sc,a:Dictionary,goal:Vector3,dt:float)->void:
	var p=a.p
	a.age+=dt
	if a.has("separated"):
		var bundle:Dictionary=a.separated
		var t:=minf(1.,(bundle.age+dt)/bundle.duration)
		p.vel=(bundle.origin.lerp(bundle.goal,t)-p.pos)/dt
		return
	var v:Vector3=goal-p.pos
	var dist:=v.length()
	var top:float=p.pk.speed
	if a.id not in LIGHT and a.age>CLEAR:
		# Preserve the 3.5.1 rise, distance scaling and terminal dive.
		if not a.has("exit"):
			a.exit=p.pos
			a.rise=clampf(dist*.34,12.,420.)+maxf(0.,a.exit.y-goal.y)*.12
			a.span=maxf(1.,dist+a.rise*.64)
		a.speed=move_toward(a.speed,top,dt*560.)
		a.phase=minf(1.,a.phase+dt*a.speed/a.span)
		var t:float=a.phase
		var along:=t+.92*t*t*(1.-t)
		var end:Vector3=a.exit.lerp(goal,along)
		end.y=lerpf(a.exit.y,goal.y,smoothstep(0.,1.,t))+6.75*a.rise*t*t*(1.-t)
		if a.has("contact") and t>=1.:
			# Continue through the aim point into terrain if no solid body
			# intercepted the dive. Never hover or restore proximity fusing.
			if p.pos.distance_to(goal)<=top*dt:a.dive=true
			if a.has("dive"):
				end.y=sc.get_node("/root/Terrain").ground(goal)-1.
		var step:Vector3=end-p.pos
		if a.id=="phenix" and t>=SPLIT and step.y<0. and p.gone>=p.pk.arm:
			# The stock centre charge is now one of twelve children.
			p.set_meta(&"xb_intercept_rate",0.0)
			_split(sc,p,goal)
			a.separated=packs.back()
			flight_skin.retire(a)
			p.vel=(goal-p.pos)/a.separated.duration
			if log_on:print("XB SPLIT PHASE ",t," descending ",step.y," spread ",a.separated.spread)
			return
		p.vel=step/dt
		return
	# Light tubes leave the lid vertically and pitch over toward the live aim.
	var loft:=minf(120.,dist*.45)*smoothstep(12.,270.,dist)
	var desired:Vector3=(v+Vector3.UP*loft).normalized()
	if a.age>CLEAR and dist>.01:
		var u:Vector3=a.d
		var axis:=u.cross(desired)
		if axis.length_squared()<.00000001:axis=u.cross(Vector3.RIGHT if absf(u.x)<.9 else Vector3.UP)
		var angle:=minf(u.angle_to(desired),dt*(6.8+minf(16.,220./maxf(1.,dist))))
		a.d=u.rotated(axis.normalized(),angle).normalized()
	var aligned:bool=a.d.dot(desired)>.86
	if not aligned:top=minf(top,maxf(46.,dist*1.55))
	a.speed=move_toward(a.speed,top,dt*560.)
	p.vel=v/dt if aligned and dist<=dt*a.speed+1.5 else a.d*a.speed

func _split(sc,p,goal:Vector3,visual_only:=false)->void:
	# The original guided round IS the centre charge. The other eleven
	# detach in the terminal phase, with no extra burst at separation.
	var origin:Vector3=p.pos
	var distance:=origin.distance_to(goal)
	var duration:=clampf(distance/495.,.38,1.28)
	var spread:=1.69*clampf(distance*.19,12.,46.)
	var terrain=sc.get_node("/root/Terrain")
	var rays:=[]
	for i in range(1,COUNT):
		var th:=float(i)*2.39996323
		var radial:=Vector3(cos(th),0.,sin(th))*sqrt(float(i)/(COUNT-1))
		var end:=goal+radial*spread
		end.y=terrain.ground(end)
		rays.append([radial,end])
	var view=MeshInstance3D.new()
	view.name="PhenixSubmunitions"
	view.mesh=ImmediateMesh.new()
	if not ribbon:
		ribbon=StandardMaterial3D.new()
		ribbon.cull_mode=BaseMaterial3D.CULL_DISABLED
		ribbon.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ribbon.vertex_color_use_as_albedo=true
		ribbon.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	view.material_override=ribbon
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sc.world_root.add_child(view)
	view.position=origin
	packs.append({"visual_only":visual_only,"p":p,"carrier_id":p.mid,"view":view,"origin":origin,"duration":duration,"goal":goal,"spread":spread,"rays":rays,"age":0.})
	if log_on:print("XB REMOTE SPLIT #" if visual_only else "XB SPLIT #",p.mid," centre 1 + ",rays.size()," origin ",origin.round()," aim ",goal.round())

func _step(sc,pj,a:Dictionary,dt:float)->bool:
	if not is_instance_valid(a.view):return true
	a.age+=dt
	var t:=minf(1.,a.age/a.duration)
	var mesh:ImmediateMesh=a.view.mesh
	mesh.clear_surfaces()
	var origin:Vector3=a.origin
	if t>=1.:
		if a.visual_only:
			a.view.queue_free()
			return true
		for ray in a.rays:
			var end:Vector3=ray[1]
			pj._burst(a.p,end,(end-origin).normalized(),sc.swarm)
		if log_on:print("XB DETONATE #",a.carrier_id," secondary ",a.rays.size())
		a.view.queue_free()
		return true
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for ray in a.rays:
		var delta:Vector3=ray[1]-origin
		var tip:Vector3=delta*t+ray[0]*(11.7*sin(PI*t))
		var dir:Vector3=(delta+ray[0]*(11.7*PI*cos(PI*t))).normalized()
		var across:=dir.cross(Vector3.UP if absf(dir.y)<.97 else Vector3.RIGHT).normalized()
		var tail:=tip-dir*minf(19.,tip.length())
		for norm in [across,dir.cross(across)]:
			mesh.surface_set_color(Color(1.,.84,.50,1.))
			mesh.surface_add_vertex(tip)
			mesh.surface_set_color(Color(.97,.96,.9,.75))
			mesh.surface_add_vertex(tip-dir*2.1+norm*.48)
			mesh.surface_set_color(Color(.91,.88,.82,.04))
			mesh.surface_add_vertex(tail-norm*.90)
	mesh.surface_end()
	return false

