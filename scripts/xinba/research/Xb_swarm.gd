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
				xb_full_knees[a]=dmg*k*.5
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
