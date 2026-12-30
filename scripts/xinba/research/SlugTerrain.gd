extends "res://scripts/weapons.gd"
## Keep native collision, movement and score attribution. Only the marked 120 AP can pierce a crest.
var xb_ground:=0
var xb_burst:=0
func xb_ap_dust(at:Vector3,v:Vector3,owner:int)->void:
	# Native Mk.57 dust puff and soil plume. No splash, sparks, crater or extra sound.
	_puff(at+Vector3.UP*1.5,_puff_mat,3.2,0.5)
	var debris=get_node("/root/Game").gore
	if is_instance_valid(debris):
		var local:bool=is_instance_valid(player) and player.slot==owner
		debris.dirt_spike(at,v,local)
		debris.churn(at,v,local)
	if "--shell-log" in OS.get_cmdline_user_args():print("SHELL120 AP dust ",at)

func _slug_ground(t:Dictionary,at:Vector3,v:Vector3)->void:
	if is_equal_approx(float(t.get("cal",0)),2.4) and t.get("slug",false):
		xb_ground+=1
		t.blown=true
		# Stock remote tracers are visual copies (even for HE or CAN).
		# Only a live host/solo projectile can schedule the impact.
		if t.get("mine",true) and t.get("dmg",1.)>0.:
			xb_ap_dust(at,v,int(t.get("by",0)))
			if t.has("xb_soil"):
				var send_impact:Callable=t.xb_soil
				t.erase("xb_soil")
				if send_impact.is_valid():send_impact.call(at,v)
		if "--shell-log" in OS.get_cmdline_user_args():print("SHELL120 AP soil no blast ",at)
		return
	super._slug_ground(t,at,v)
func xb_he_fx(at:Vector3,v:Vector3)->void:
	xb_burst+=1
	# Same stock impact rendering as a 120 mm needle, with no live projectile.
	var cosmetic:Dictionary={"slot":-1,"start":at-v.normalized(),"pos":at,"vel":v,"dmg":0.,"splash":0.,"pen":0.,"life":0.,"age":0.01,"max":2.2,"mine":false,"by":0,"sc":1.56,"cal":2.4,"heavy":true,"slug":true,"blown":false,"big":false,"paint":false,"n":0,"k":0,"s0":-1,"s1":-1,"passed":true,"sid":0,"sim":false,"tsf":false,"thru":0}
	super._slug_ground(cosmetic,at,v)

# The host simulates clients' AP rounds and pellets as "mine" for native collision.
# Only attribute actors that actually died during this exact native step.
# No second ray, no change to damage, no client-side scoring.
var xb_tally
func _penetrate(t:Dictionary,np:Vector3,v:Vector3,c:Dictionary)->bool:
	if not t.get("xb_ap120",false):return super._penetrate(t,np,v,c)
	var sw:Swarm=get_node("/root/Game").swarm
	var axis:=v.normalized()
	var at:Vector3=sw.hit_point
	var kind:=Swarm.bkind(c)
	var before:=float(Swarm.bhp(c))
	var energy:=float(t.pen)
	t.n+=1
	t.s1=t.s0
	t.s0=int(c.id)
	t.pen=0.
	# AP penetrates armour at first contact. Retain normal hit credit and
	# wound effects, with no exit wound, second trace or actor override.
	sw.hit(c,t.dmg,Vector3.ZERO,t.by,Vector3.INF)
	_pen_note(t,c,t.dmg,energy,before,at)
	_slug_wound(at,at+axis*2.,axis,kind,true,false)
	if player:flesh.hit(kind,at.distance_to(player.pos),not Swarm.balive(c),true)
	return true

func _tracer_step(i:int,t:Dictionary,dt:float,swarm:Swarm,hs:bool)->bool:
	if not xb_tally or not t.get("mine",false) or t.get("dmg",0.)<=0.:
		return super._tracer_step(i,t,dt,swarm,hs)
	var slot:=int(t.get("by",0))
	if slot<=0 or slot==xb_tally.host.net.my_slot or xb_tally.forts.is_empty():
		return super._tracer_step(i,t,dt,swarm,hs)
	# Keep a separate snapshot for every pellet and every owner. A frame-wide
	# snapshot could award an earlier kill to the next shooter's projectile.
	var bonus=xb_tally.host.attack_bonus
	var saved:int=bonus.shot_slot
	bonus.shot_slot=slot
	if xb_tally.forts.size()<=xb_tally.MASK_LIMIT:
		var mask:int=xb_tally.tracer_mask()
		var stepped:bool=super._tracer_step(i,t,dt,swarm,hs)
		bonus.shot_slot=saved
		if mask!=0:xb_tally.credit_tracer(slot,mask)
		return stepped
	# Large custom encounters retain the unbounded native attribution path.
	var alive:Array=xb_tally.live_actors()
	var result:=super._tracer_step(i,t,dt,swarm,hs)
	bonus.shot_slot=saved
	xb_tally.credit_fallen(slot,alive)
	return result
