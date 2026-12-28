extends RefCounted
# Evaluate the pilot's current speed only twice per simulated second.
const SW=preload("res://scripts/xinba/research/Xb_swarm.gd")
const FORT=preload("res://scripts/xinba/research/Xb_fort_class.gd")
const LASER=preload("res://scripts/xinba/research/Xb_heavy_laser.gd")
var arm=preload("res://scripts/xinba/research/ContactArm.gd").new()
var next:=0.
var scene_id:=0
var gains:={}
var melee:={}
var primary:=-1
# The native Fort/HeavyLaser hit() API has only "mine". During one
# synchronous projectile step carry the actual seat, then restore it.
var shot_slot:=0
var blade_slot:=0
var reserved_heavy
var account
var peer_speed:={}
var active:=false
var world:Node

static func factor(kmh:float)->float:
	return 1.+.01*floorf(maxf(0.,kmh-700.+.0001)/10.)

func perks_for(style:String)->Array:
	if account==null:return []
	return account.fleet.balance.roster.get(account.key_for(style),{}).get("perks",[])

func remote_style(net,slot:int,model)->String:
	# A remote mesh can still be the fallback. The native hangar serializes
	# the selected TSF as |style~fallback in the sortie's livery roster.
	if net!=null and net.get("liveries") is Dictionary and account!=null:
		var wire=net.liveries.get(slot)
		if wire is String and wire.contains("|"):
			var key:String=wire.get_slice("|",1).get_slice("~",0)
			if account.entries.has(account.key_for(key)):return key
	return model.style_id()

func _sample(slot:int,model,person,net=null)->void:
	if not is_instance_valid(model) or not model.has_method("style_id"):return
	var k:String=remote_style(net,slot,model) if slot!=primary else model.style_id()
	if account==null:return
	var perks:Array=perks_for(k)
	# The common hit path includes gunfire, explosions, missiles and blades.
	# Do not also multiply projectile damage at creation.
	var mult:=1.1 if "eo_pod" in perks else 1.0
	if k=="j36" and (account.speed_unlocked() if slot==primary else bool(peer_speed.get(slot,false))):
		var kmh:float=person.speed_kmh() if person.has_method("speed_kmh") else person.vel.length()*3.6
		mult*=factor(kmh)
	if not is_equal_approx(mult,1.):gains[slot]=mult
	# Blade and hit_sword events use this shared factor once, including shield blades.
	var blade_factor:=1.15 if "local" in perks else 1.0
	if "contact" in perks or "carbon_blade" in perks:blade_factor+=.10
	if blade_factor!=1.:melee[slot]=blade_factor*mult

func scale(slot:int,close:bool)->float:
	if close and melee.has(slot):return melee[slot]
	return gains.get(slot,1.)

func actor_scale(mine:bool,swarm)->float:
	# Native splash_hit has already scaled the whole blast, including
	# its callbacks to independent actors. Do not apply another pilot bonus.
	if is_instance_valid(swarm) and swarm.get("xb_in_hit")==true:return 1.
	if blade_slot>0:return scale(blade_slot,true)
	if shot_slot>0:return scale(shot_slot,false)
	if not mine:return 1.
	return scale(primary,is_instance_valid(swarm) and swarm.hit_sword)

func tick(sc,dt:float)->void:
	if not is_instance_valid(sc.get("player")):return
	if scene_id!=sc.get_instance_id():
		scene_id=sc.get_instance_id()
		next=0.
		active=false
		world=null
	arm.tick(sc,dt,account)
	next-=dt
	if next>0.000001:return
	next=.5
	gains.clear()
	melee.clear()
	primary=sc.player.slot
	_sample(primary,sc.player_model,sc.player)
	var net=sc.get_node_or_null("/root/Net") if not sc.remotes.is_empty() else null
	for i in sc.remotes:
		var other=sc.remotes[i]
		if not is_instance_valid(other):continue
		var m=other.get("model")
		if not is_instance_valid(m):m=other.get("mech")
		if other.has_method("speed_kmh") or other.get("vel") is Vector3:_sample(i,m,other,net)
	if is_instance_valid(sc.swarm):
		if sc.swarm.get_script()==SW:sc.swarm.xb_bonus=self
		if sc.swarm.get_script()==SW:sc.swarm.xb_scene=sc
	if gains.is_empty() and melee.is_empty():return
	watch_actors(sc)

# Cocoon also needs incoming Fort hooks on TSFs without a damage perk.
# Keep this independent from the outgoing damage and swarm adapters.
func watch_actors(sc)->void:
	if not active or world!=sc.world_root:
		world=sc.world_root
		if not is_instance_valid(world):return
		active=true
		if not world.child_entered_tree.is_connected(_added):world.child_entered_tree.connect(_added)
		for actor in world.get_children():_actor(actor)

func _added(actor:Node)->void:
	if actor.get_script()==FORT or actor.get_script()==LASER:_actor.call_deferred(actor)

func _actor(actor)->void:
	if not is_instance_valid(actor):return
	if actor.get_script()==FORT or actor.get_script()==LASER:actor.xb_bonus=self
