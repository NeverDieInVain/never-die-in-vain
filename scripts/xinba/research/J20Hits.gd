extends RefCounted
## Extra blade contacts only. All damage still goes through the stock hit
## handlers, which also own armour, kill attribution and pilot bonuses.
var _action:=""
var _seq:=-1
var _elapsed:=0.
var _prune_at:=0.
var _seen:=[{},{},{},{}]
var _last:={}
var _actors:=[]
var _bits:=0
var _slot:=0
var _remote:=false
var _pos:=Vector3.ZERO
const ARC=preload("res://scripts/xinba/research/J20Arc.gd")
var _area=ARC.new()
var spin_fallen:Array[int]=[]

func reset()->void:
	spin_fallen.clear()
	_action=""
	_seq=-1
	_elapsed=0.
	_prune_at=0.
	_last.clear()
	_actors.clear()
	_area.reset()
	for seen in _seen:seen.clear()

func tick(sc,segments:Array,action:String,seq:int,delta:float,seat:int=0,arc:int=0,pose:Transform3D=Transform3D.IDENTITY)->void:
	spin_fallen.clear()
	if action!=_action or seq!=_seq:reset()
	if action.is_empty() or segments.is_empty():
		# The remote sampler drops stale geometry before it drops the
		# move. Keep the hit ledger for this wave, never its trajectory.
		if seat>0 and not action.is_empty():_area.linked=false
		else:_area.reset()
		_last.clear()
		return
	if segments.size()!=4 or arc!=_area.active:_area.reset()
	var xp=sc.get_node("/root/Xinba/XinbaResearch")
	var net=xp.net
	if not is_instance_valid(sc.swarm) or (net.online() and (not net.is_host() or not xp.get_node("SpecialWeapons").coop.active)):
		reset()
		return
	_remote=seat>0
	var pilot=sc.remotes.get(seat) if _remote else sc.player
	if not is_instance_valid(pilot) or not pilot.alive or pilot.phase!="mech":
		reset()
		return
	_slot=seat if _remote else int(pilot.slot)
	_pos=pilot.pos
	_action=action
	_seq=seq
	_elapsed+=delta
	var s=sc.sword
	if action=="noe" and _elapsed>=_prune_at:
		_prune_at=_elapsed+s.BRACE_REHIT
		for seen in _seen:
			for id in seen.keys():
				if _elapsed-seen[id]>s.BRACE_REHIT:seen.erase(id)
	_bits=s.blade_bits(pilot.model if _remote else sc.player_model)
	var tally=xp.tally
	if tally.scene==sc:
		for actor in tally.forts:
			if not is_instance_valid(actor) or actor.pos.distance_squared_to(_pos)>160.*160.:continue
			if not actor.authority():continue
			var fort:bool=actor.get_script().resource_path.ends_with("fort_class.gd")
			if fort:
				if actor.dead or actor.submerged:continue
			elif actor.hp<=0.:continue
			_actors.append([actor,fort])
	var point:Vector3=sc.swarm.hit_point
	var was:bool=sc.swarm.hit_sword
	var frames:Array[Transform3D]=[]
	var damage:=0.
	if arc!=ARC.NONE and segments.size()==4:
		damage=s._edge() if not _remote else _remote_edge(s,arc,pilot)
		if damage>0.:
			var last_plane:Transform3D=_area.previous
			var continued:bool=_area.linked and _area.active==arc
			frames=_area.advance(arc,pose,segments)
			# Resolve actual knees / hide / eye before a generic back-blade
			# trace can apply ordinary damage for the same contact.
			if not _actors.is_empty():_large(sc,frames)
			if not continued or last_plane.origin.distance_to(frames.back().origin)>=36.:last_plane=frames.back()
			_cover(sc,frames,damage,last_plane)
		else:_area.reset()
	var sweep:bool=(action=="noe" and segments.size()==4) or action=="dash"
	for seg in segments:
		var k:int=seg.id
		# A hand on an unmodified swing is wholly handled by SwordCQB.
		var a:Vector3=seg.a if sweep or k>=2 else seg.stock
		var b:Vector3=seg.b
		if not a.is_finite() or not b.is_finite() or a.distance_squared_to(b)<.0001:
			_last.erase(k)
			continue
		var old:Array=_last.get(k,[])
		if not old.is_empty():
			# Interpolate the moving edge, never a ray from the machine's
			# centre. Drop discontinuities such as respawns or teleports.
			var advance:=maxf(a.distance_to(old[0]),b.distance_to(old[1]))
			if advance<36.:
				var steps:=clampi(ceili(advance/s.HIT_PAD),1,12)
				for n in range(1,steps):
					var f:=float(n)/steps
					_trace(sc,k,a.lerp(old[0],f),b.lerp(old[1],f))
		_trace(sc,k,a,b)
		_last[k]=[a,b]
	sc.swarm.hit_point=point
	sc.swarm.hit_sword=was
	_actors.clear()

func _fresh(k:int,id:int,cooldown:float)->bool:
	if _area.seen.has(id):return false
	var seen:Dictionary=_seen[k]
	var fresh:bool=not seen.has(id) or (_action=="noe" and _elapsed-seen[id]>cooldown)
	# Refresh on contact, including a blocked hit. Riding alongside the
	# same target never ticks damage. Re-entry needs a real separation.
	seen[id]=_elapsed
	return fresh

# Supplemental contacts never multiply the four existing traces. Share
# hand ledgers with SwordCqb and remember one additional hit per target.
func _already(sc,id:int)->bool:
	if _area.seen.has(id):return true
	for ledger in _seen:
		if ledger.has(id) and (_action!="noe" or _elapsed-ledger[id]<=sc.sword.BRACE_REHIT):return true
	if not _remote:
		for ledger in [sc.sword._hits,sc.sword._hits2]:
			if ledger.has(id) and (_action!="noe" or sc.sword._t-ledger[id]<=sc.sword.BRACE_REHIT):return true
	return false

func _cover(sc,frames:Array[Transform3D],damage:float,last_plane:Transform3D):
	var s=sc.sword
	var sw=sc.swarm
	# Same nearby list, body dimensions, armour and scoring as the stock
	# hand blades. Test the full swept sheet once per candidate, not per ray.
	var here:Vector3=frames.back().origin
	var span:=here.distance_to(frames.front().origin)
	for c in sw.near(here,ARC.OUTER+span+30.):
		var id:int=c.id
		if not sw.balive(c) or _area.seen.has(id):continue
		var kind:=str(sw.bkind(c))
		var dims:Dictionary=sw.KINDS.get(kind,{})
		var half:=float(dims.get("h",3.))*.5
		var r:=float(dims.get("r",3.))*.85
		var center:Vector3=sw.bpos(c)+Vector3.UP*half
		var radius:=r+.7+(4. if kind=="destroyer" else maxf(half-r,0.))
		var point:=ARC.contact(frames,center,maxf(ARC.DEPTH,radius))
		if not point.is_finite():continue
		var prior:=_already(sc,id)
		_area.seen[id]=true
		# A late packet can briefly interrupt the active cut. Keep its
		# per-swing record as well as the geometry's live contact set.
		for ledger in _seen:ledger[id]=_elapsed
		if prior:continue
		if not _remote:
			s._hits[id]=s._t
			s._hits2[id]=s._t
		var cause=sw.hit_cause
		sw.hit_cause=sw.CAUSE_AP
		# Give directional armour the travel direction of this side of
		# the moving plane, falling back to the pilot's forward axis.
		var current:Transform3D=frames.back()
		var way:=point-last_plane*(current.inverse()*point)
		way=way.normalized() if way.length_squared()>.0001 else -current.basis.z
		_blade_hit(sw,c,s.vs(kind,damage),way,point)
		sw.hit_cause=cause

# Both callers require a living victim and an unused blade contact. Only a
# death inside this exact native damage call can settle the pilot's rebound.
func _blade_hit(sw,c:Dictionary,damage:float,way:Vector3,point:Vector3):
	var spin:bool=(_area.active==ARC.ROLL or _area.active==ARC.AIR) and sw.bkind(c)=="grappler" and sw.balive(c)
	sw.blade_hit(c,damage,way,_slot,point,_bits)
	if not spin or sw.balive(c):return
	if _remote:
		spin_fallen.append(int(c.id))
	elif sw.has_method("xb_finish_spin"):
		sw.xb_finish_spin(sw.xb_spin_contact(),int(c.id))

# Large actors do not belong to the swarm. Use the same animated volumes
# and thresholds as FortClass.sword_cut and HeavyLaser._sword_cut. A
# side-sheet contact never means every part of the actor was touched.
func _large(sc,frames:Array[Transform3D]):
	var xp=sc.get_node("/root/Xinba/XinbaResearch")
	var saved:int=xp.attack_bonus.blade_slot
	xp.attack_bonus.blade_slot=_slot
	var shred:bool=_area.active==ARC.AIR
	for row in _actors:
		var actor=row[0]
		if not is_instance_valid(actor) or not actor.authority():continue
		var id:int=-actor.get_instance_id()
		var met:=false
		if row[1]:
			if actor.dead or actor.submerged or actor.vat.is_empty():continue
			met=_fort(actor,frames,shred)
		else:
			if actor.state=="dead" or actor.hp<=0. or actor.t-actor._sword_t<=.6 or _area.seen.has(id):continue
			met=_heavy(actor,frames,shred)
		if met:
			_area.seen[id]=true
			if not is_instance_valid(actor):continue
			if not row[1] and actor.state=="dead" and actor.hp>0.:
				# A native eye cut can be lethal with HP still positive.
				# The HP-based tally will never see this particular death.
				actor.set_meta("_xb_owner",_slot)
				xp.tally.add(_slot,xp.tally.MAP.heavy_laser)
			else:xp.tally.credit_fallen(_slot,[actor])
	xp.attack_bonus.blade_slot=saved

func _fort(f,frames:Array[Transform3D],shred:bool)->bool:
	if shred:
		var xf:Transform3D=f._xf()
		# 0.7.11 uses the stock constant; 0.7.12 can replace it per actor.
		var hides=f.get("hide_s")
		if not hides is Array:hides=preload("res://scripts/fort_class.gd").HIDE
		for i in hides.size():
			var pt:=ARC.contact(frames,xf*f._hide_at(i),float(hides[i][1])+f.SHRED_SLACK)
			if pt.is_finite():return _fort_cut(f,pt,f.SHRED_CODE)
	var met:=false
	for i in 8:
		if f.dead:break
		if f.severed&(1<<i):continue
		var pt:=ARC.contact(frames,f.knee_at(i),f.SWORD_KNEE_R)
		if pt.is_finite():met=_fort_cut(f,pt,i) or met
	return met

func _fort_cut(f,pt:Vector3,part:int)->bool:
	if _remote:
		# Run the stock authority handler locally after validating contact.
		# The host must not take the remote pilot's personal awards.
		if f.by_id(f.net_id)!=f:return false
		f.on_fx("fthit",Vector3(part,0,3+4*f.net_id),pt)
		return true
	var tip:=pt+Vector3.UP*.001
	return f.sword_cut(pt,tip,pt,tip,part==f.SHRED_CODE)

func _heavy(hl,frames:Array[Transform3D],shred:bool)->bool:
	var xf:Transform3D=hl.transform
	var pt:=ARC.contact(frames,xf*hl._eye,hl.SWORD_EYE_R)
	var eye:=pt.is_finite()
	if not eye:
		pt=ARC.contact(frames,xf*Vector3(0.,12.3,1.),7.2)
		if not pt.is_finite():pt=ARC.contact(frames,xf*Vector3(0.,17.,0.),4.8)
	if not pt.is_finite():return false
	if _remote:
		if hl.idx<0 or hl.idx>=hl.all.size() or hl.all[hl.idx]!=hl:return false
		hl._sword_t=hl.t
		hl.on_fx("hlhit",Vector3(hl.idx,hl.SWORD_DMG,1. if eye or shred else 0.),pt)
		return true
	var tip:=pt+Vector3.UP*.001
	return hl._sword_cut(pt,tip,pt,tip,shred)

func _remote_edge(s,mode:int,pilot)->float:
	# Derive the damage on the host. No numeric hit values are in a pose.
	match mode:
		ARC.AIR:return s.KILL_DMG
		ARC.ROLL:
			var speed:float=pilot.vel.length()
			if speed<s.BRACE_MIN:return 0.
			return s.BRACE_DMG*clampf(speed/s.BRACE_FULL,.4,1.6)
		ARC.GROUND,ARC.LOOP:
			var rule=preload("res://scripts/sword_ground.gd")
			return rule.DMG[rule.SPIN if mode==ARC.GROUND else rule.SPIN_LOOP]
	return 0.

func _trace(sc,k:int,a:Vector3,b:Vector3)->void:
	if a.distance_squared_to(b)<.0001:return
	var s=sc.sword
	var sw=sc.swarm
	# In 0.7.12 _hits belongs to the primary hand (normally right);
	# _hits2 is the other. Native sword hits store sword time by BETA ID.
	var stock=null if _remote else (s._hits if k==sc.player_model.sword_hand else s._hits2)
	for mass in 2:
		var skip:=-1
		var skip2:=-1
		for n in 3:
			var c:Dictionary=sw.trace_mass(a,b,s.HIT_PAD,skip,skip2) if mass else sw.trace(a,b,s.HIT_PAD,skip,skip2)
			if not c.has("id"):break
			var id:int=c.id
			skip2=skip
			skip=id
			var at:Vector3=sw.hit_point
			if not at.is_finite() or not sw.balive(c) or not _fresh(k,id,s.BRACE_REHIT):continue
			if k<2 and not _remote:
				if stock.has(id) and (_action=="spin" or s._t-stock[id]<=s.BRACE_REHIT):continue
				# An extended tip may arrive one frame before the stock
				# edge. Share the same ledger for that hand and swing.
				if _action=="spin":stock[id]=s._t
			var damage:float=s.KILL_DMG if _action=="spin" else s.SLASH_DMG
			_blade_hit(sw,c,damage,_pos,at)
	for row in _actors:
		var actor=row[0]
		if not is_instance_valid(actor):continue
		var id:int=-actor.get_instance_id()
		if _action!="noe" and _seen[k].has(id):continue
		var fort:bool=row[1]
		if (actor.dead or actor.submerged) if fort else actor.hp<=0.:continue
		var ray=actor.trace(a,b)
		if not ray is Array or ray.size()<2:continue
		var i:=1 if not fort and ray.size()==3 and ray[0]==actor else 0
		if not ray[i+1] is Vector3 or not (ray[i] is Dictionary if fort else ray[i] is String):continue
		var pt:Vector3=ray[i+1]
		if not pt.is_finite() or pt.distance_squared_to(Geometry3D.get_closest_point_to_segment(pt,a,b))>.01:continue
		if not _fresh(k,id,s.BRACE_REHIT):continue
		var before:bool=sw.hit_sword
		sw.hit_sword=true
		var xp=sc.get_node("/root/Xinba/XinbaResearch")
		var saved:int=xp.attack_bonus.blade_slot
		xp.attack_bonus.blade_slot=_slot
		actor.hit(ray[i],s.SLASH_DMG,pt,(b-a).normalized(),not _remote)
		xp.attack_bonus.blade_slot=saved
		if is_instance_valid(actor):xp.tally.credit_fallen(_slot,[actor])
		sw.hit_sword=before
