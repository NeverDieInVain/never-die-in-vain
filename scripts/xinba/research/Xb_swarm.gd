extends "res://scripts/swarm.gd"
var xb_bonus
var xb_in_hit:=false

func hit(c:Dictionary,dmg:float,from:Vector3,by:int=0,at:Vector3=Vector3.INF,claw:int=-1)->void:
	var k:float=1. if xb_in_hit or xb_bonus==null else xb_bonus.scale(by,hit_sword)
	super.hit(c,dmg*k,from,by,at,claw)

func blade_hit(c:Dictionary,dmg:float,from:Vector3,by:int,at:Vector3,bits:int,claw:int=-1,chain_stun:float=0.)->void:
	var nested:=xb_in_hit
	xb_in_hit=true
	var k:float=1. if nested or xb_bonus==null else xb_bonus.scale(by,true)
	super.blade_hit(c,dmg*k,from,by,at,bits,claw,chain_stun)
	xb_in_hit=nested

const PAYLOAD=preload("res://scripts/xinba/research/HeavyBlast.gd")
var xb_full_knees:Dictionary={}
var xb_scene
const BLAST=preload("res://scripts/xinba/research/BlastParts.gd")

# Main applies the native body response before the additional four-blade
# contacts. Record only the local pilot's actual contact, before the next
# wingman's body_push replaces push_c. Never suppress the native collision.
var _xb_contact:Dictionary={}
func body_push(p:Vector3,r:float,top:float,no_g:bool=false)->bool:
	var pushed:=super.body_push(p,r,top,no_g)
	if not pushed or not is_instance_valid(xb_scene):return pushed
	var me=xb_scene.player
	if not is_instance_valid(me) or me.pos!=p:return pushed
	_xb_contact={}
	if no_g or not me.noe or me.pivot_t<0. or absf(me.pivot_turn)<TAU-.001 or bkind(push_c)!="grappler":return pushed
	if not is_instance_valid(xb_scene.player_model) or xb_scene.player_model.style_id()!="j20":return pushed
	var n:=push_out.normalized()
	var closing:float=-me.vel.dot(n)
	if closing<=0. or xb_scene._g_skims(me,bpos(push_c),closing):return pushed
	var yaw:=float(byaw(push_c))
	var claw:bool=n.dot(Vector3(-sin(yaw),0.,-cos(yaw)))>xb_scene.G_CLAW_COS and not bfx(push_c,X_DN,"dn")
	var k:float=xb_scene.CLAW_BOUNCE if claw else xb_scene.G_BOUNCE
	_xb_contact={"frame":Engine.get_physics_frames(),"id":int(push_c.id),"n":n,"closing":closing,
		"out":closing*k,"turn":me.pivot_count,"model":xb_scene.player_model.get_instance_id()}
	return pushed

func xb_spin_contact()->Dictionary:
	if _xb_contact.get("frame",-1)!=Engine.get_physics_frames():return {}
	if not is_instance_valid(xb_scene) or not is_instance_valid(xb_scene.player):return {}
	# A skim, a stun, or a second impulse is not a normal rebound.
	if absf(xb_scene.player.vel.dot(_xb_contact.n)-float(_xb_contact.out))>.02:return {}
	return _xb_contact

func xb_finish_spin(contact:Dictionary,victim:int)->bool:
	if contact.is_empty() or not is_same(contact,_xb_contact) or contact.id!=victim:return false
	var sc=xb_scene
	if not is_instance_valid(sc) or not is_instance_valid(sc.player) or not is_instance_valid(sc.player_model):return false
	var me=sc.player
	if not me.alive or me.downed or me.pinned or me.phase!="mech" or me.pivot_count!=contact.turn:return false
	if sc.player_model.get_instance_id()!=contact.model:return false
	var age:int=Engine.get_physics_frames()-int(contact.frame)
	if age<0 or age>12 or (age>0 and (me.pivot_t<0. or not me.noe)):return false
	var out:float=me.vel.dot(contact.n)
	if out<=0. or out>contact.out+.02:return false
	# Undo just the reflected normal component. Retain current drag, slide,
	# vertical motion, collision separation, damage and hit cooldowns.
	var speed:float=contact.closing if age==0 else contact.closing*minf(1.,out/contact.out)
	me.vel-=contact.n*(out+speed)
	_xb_contact={}
	return true

func splash_hit(at:Vector3,radius:float,dmg:float,by:int=0)->void:
	var contact:={"xb_heavy":true} if PAYLOAD.profile(radius,dmg) else {}
	xb_splash(at,radius,dmg,by,contact,Vector3.FORWARD)

func xb_splash(at:Vector3,radius:float,dmg:float,by:int,direct:Dictionary,axis:Vector3)->void:
	var nested:=xb_in_hit
	var k:float=1. if nested or xb_bonus==null else xb_bonus.scale(by,false)
	var sc=xb_scene
	var xp=sc.get_node_or_null("/root/Xinba/XinbaResearch") if is_instance_valid(sc) else null
	var tracked:bool=not nested and by>=0 and radius>0. and dmg>0. and is_instance_valid(xp) and xp.tally!=null and xp.tally.scene==sc and sc.swarm==self and is_instance_valid(sc.get("player")) and (not xp.net.online() or xp.net.is_host())
	var actors:Array=xp.tally.live_actors() if tracked else []
	for key in ["direct_fort","direct_heavy"]:
		if tracked and is_instance_valid(direct.get(key)) and not direct[key] in actors:actors.append(direct[key])
	var before:Array=BLAST.snapshot(sc,actors,at,radius,direct) if not actors.is_empty() else []
	# This synchronous call alone can flatten knee falloff. Never share
	# that treatment with a nested blast, another Fort or a later shot.
	var saved_knees:=xb_full_knees
	xb_full_knees={}
	if tracked and xb_bonus!=null and direct.get("xb_heavy",false):
		for row in before:
			var a=row[0]
			if BLAST.fort(a) and PAYLOAD.covered(a,at,radius):
				xb_bonus._actor(a)
				# Only fully enveloped targets get the half-radius minimum.
				# NDIV 0.8.1: a pilot's blast goes easy on the legs (FortClass.BLAST_LEG_K).
				xb_full_knees[a]=dmg*k*.5*(FortClass.BLAST_LEG_K if by>0 else 1.)
	var prior=xb_bonus.reserved_heavy if xb_bonus!=null else null
	if xb_bonus!=null:
		xb_bonus.reserved_heavy=null
		var heavy=direct.get("direct_heavy")
		if tracked and is_instance_valid(heavy) and heavy.authority() and heavy.hp>0. and heavy.get_parent()==sc.world_root:
			xb_bonus._actor(heavy)
			if heavy.get("xb_bonus")==xb_bonus:xb_bonus.reserved_heavy=heavy
	xb_in_hit=true
	super.splash_hit(at,radius,dmg*k,by)
	if xb_bonus!=null:xb_bonus.reserved_heavy=prior
	if not before.is_empty():
		BLAST.complete(sc,before,at,radius,dmg*k,by,axis)
		if by>0:xp.tally.credit_fallen(by,actors)
	xb_full_knees=saved_knees
	xb_in_hit=nested
