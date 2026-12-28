extends "res://scripts/heavy_laser.gd"
var xb_bonus
func _init(a=null,b:Vector3=Vector3.ZERO,c:float=0.):
	if a!=null:super(a,b,c)
func hit(what:String,dmg:float,at:Vector3,dir:Vector3,mine:bool=true)->void:
	# Reserve the directly struck hull for a single hit. Sending a tiny
	# remainder as another shot would trigger the small-arms armour rule.
	if xb_bonus!=null and xb_bonus.get("reserved_heavy")==self:return
	var k:=1.
	if xb_bonus!=null:
		var sc=get_tree().current_scene
		k=xb_bonus.actor_scale(mine,sc.get("swarm") if is_instance_valid(sc) else null)
	super.hit(what,dmg*k,at,dir,mine)
