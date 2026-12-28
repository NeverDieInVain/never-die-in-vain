extends "res://scripts/laser_net.gd"
var xb_bound:=false # the game's own until Tuning binds it (_xb_bind_shield)

# Keep the stock exposure calculation for non-player targets. Never leave
# the shared blind flag set for other pilots, wingmen or mission scripts.
func update_player(p:PilotMech,dt:float)->void:
	if not xb_bound or not is_instance_valid(p) or not p.has_method("_xb_laser") or p.get("_xb_guard_left")<=0.:
		super.update_player(p,dt)
		return
	var previous:=blind
	blind=true
	super.update_player(p,dt)
	blind=previous
