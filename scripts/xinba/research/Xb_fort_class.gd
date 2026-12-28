extends "res://scripts/fort_class.gd"
var xb_bonus
func _init(a=null,b:Vector3=Vector3.ZERO,c:float=0.):
	if a!=null:super(a,b,c)
func hit(what:Dictionary,dmg:float,at:Vector3,dir:Vector3,mine:bool=true)->void:
	var k:=1.
	if xb_bonus!=null:
		var sc=get_tree().current_scene
		var sw=sc.get("swarm") if is_instance_valid(sc) else null
		k=xb_bonus.actor_scale(mine,sw)
		if what.has("knee") and is_instance_valid(sw) and sw.get("xb_in_hit")==true:
			dmg=maxf(dmg,sw.xb_full_knees.get(self,0.))
	super.hit(what,dmg*k,at,dir,mine)

# Keep target selection and warnings intact. Check the actual victim at
# contact so a sweep can still hit an unprotected teammate next to the pilot.
func _xb_protected(who:Object)->bool:
	return xb_bonus!=null and is_instance_valid(who) and who.has_method("_xb_cocoon_guard") and who._xb_cocoon_guard()

func _xb_block(who:Object)->bool:
	return _xb_protected(who) and who._xb_cocoon_spend()

func _shield_took(who:Object)->bool:
	if _xb_protected(who):return false
	return super._shield_took(who)

func _impale(who:Object)->void:
	if _xb_block(who):
		# Impalement starts a delayed death, not an ordinary HP hit.
		_retract()
		return
	super._impale(who)

func _slam(who:Object)->void:
	if not _xb_block(who):super._slam(who)

func _pilot_hit(p:PilotMech,part:String,amount:float,kind:String="fort")->void:
	if not _xb_block(p):super._pilot_hit(p,part,amount,kind)

func _slapped_me(p:PilotMech,barb:bool,push:Vector3)->void:
	if not _xb_block(p):super._slapped_me(p,barb,push)

func _acid_on_me(p:PilotMech,secs:float)->void:
	if not _xb_block(p):super._acid_on_me(p,secs)

# The glass overlay is updated independently of the local damage callback.
# Leave the actual acid cloud, its timer and other victims alone.
func _acid_screen_tick()->void:
	if _xb_protected(m.player):
		_acid_k=0.
		_acid_glass=-1.
		if is_instance_valid(_acid_screen):_acid_screen.hide()
		return
	super._acid_screen_tick()

# Leg strikes can knock the pilot down even without applying damage.
# Filter only this impact list. The wind-up still gives the usual warning.
var _xb_stab_contact:=false
func _stab_blow()->void:
	_xb_stab_contact=true
	super._stab_blow()
	_xb_stab_contact=false

func _stabbable(near:Vector3=Vector3.INF,r:float=INF)->Array:
	var actors:=super._stabbable(near,r)
	if _xb_stab_contact and m.player in actors and _xb_block(m.player):
		actors=actors.duplicate()
		actors.erase(m.player)
	return actors

# Owner-side application of a networked blow. Never suppress the outgoing
# event or the host's other victims on account of the host's own Cocoon.
func _blow_me(kind:int,away:Vector3)->void:
	if not _xb_block(m.player):super._blow_me(kind,away)
