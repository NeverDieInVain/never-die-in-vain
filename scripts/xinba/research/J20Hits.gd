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

func reset()->void:
	_action=""
	_seq=-1
	_elapsed=0.
	_prune_at=0.
	_last.clear()
	_actors.clear()
	for seen in _seen:seen.clear()

func tick(sc,segments:Array,action:String,seq:int,delta:float,seat:int=0)->void:
	if action!=_action or seq!=_seq:reset()
	if action.is_empty() or segments.is_empty():
		_last.clear()
		return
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
	var sweep:bool=action=="noe" or action=="dash"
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
	var seen:Dictionary=_seen[k]
	var fresh:bool=not seen.has(id) or (_action=="noe" and _elapsed-seen[id]>cooldown)
	# Refresh on contact, including a blocked hit. Riding alongside the
	# same target never ticks damage. Re-entry needs a real separation.
	seen[id]=_elapsed
	return fresh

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
			sw.blade_hit(c,damage,_pos,_slot,at,_bits)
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
