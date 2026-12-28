extends "res://scripts/shield_block.gd"
var xb_bound:=false # the game's own shield until Tuning or Cocoon binds it

func _xb_protected()->bool:
	return xb_bound and is_instance_valid(player) and player.has_method("_xb_cocoon_guard") and player._xb_cocoon_guard()

func fort_crash(n:Vector3,v:float)->bool:
	if _xb_protected() and player._xb_cocoon_spend():return true
	return super.fort_crash(n,v)

func stinger_block(way:Vector3)->bool:
	if _xb_protected() and player._xb_cocoon_spend():return true
	return super.stinger_block(way)

# (His cover_laser is left out: the game's is static, called on ShieldBlock itself, so his was never reached.)

# Let the strike handler see a successful interception before cockpit loss.
func laser_block(from:Vector3, heavy:bool=false)->bool:
	if not xb_bound:return super.laser_block(from,heavy)
	if is_instance_valid(player) and player.is_inside_tree():
		var cocoon=player.get_node_or_null("/root/Xinba/XinbaResearch/Cocoon")
		if is_instance_valid(cocoon) and cocoon.block_beam(player,from,heavy):return true
	if is_instance_valid(player) and player.has_method("_xb_laser"):
		if player.get("_abm_trace"):print("ABM shield intercept ",heavy," ",fitted())
		if player.call("_xb_laser","HEAVY LASER" if heavy else "LASER"):return true
	return super.laser_block(from,heavy)
