extends "res://scripts/projectile_pass.gd"
## The game owns the projectile pool, recoil, beam falloff, penetration,
## visuals and replication. Restrict compensation to a live J36-L beam
## on the local authority and only to an untouched native part on its path.
func _beam(pk:ProjectileKind,from:Vector3,d:Vector3,dmg:float,mine:bool,by:int)->float:
	if not mine or dmg<=0. or not is_instance_valid(w) or not is_instance_valid(w.xb_pilot):
		return super._beam(pk,from,d,dmg,mine,by)
	var xp=w.xb_pilot
	var sc=xp.tally.scene
	var extras=xp.tally.variants
	if extras.actors.is_empty() or not is_instance_valid(sc) or not is_inside_tree() or get_tree().current_scene!=sc or (xp.net.online() and not xp.net.is_host()):
		return super._beam(pk,from,d,dmg,mine,by)
	var def=preload("res://scripts/equipment.gd").gun("j36l")
	if pk!=def.get("stats",{}).get("pj") or not from.is_finite() or not d.is_finite() or d.is_zero_approx():
		return super._beam(pk,from,d,dmg,mine,by)
	var axis:=d.normalized()
	var probe:={"point":from+axis*pk.range_m}
	extras.trace(sc.world_root,from,axis,probe)
	if not probe.has("direct_variant"):return super._beam(pk,from,d,dmg,mine,by)
	var target=probe.direct_variant
	var hp:float=target.hp
	var span:float=super._beam(pk,from,d,dmg,mine,by)
	if span<=0. or not is_finite(span) or not extras.live(target,sc.world_root) or target.hp!=hp:return span
	var stop:=minf(span,pk.range_m)
	var at:Vector3=probe.point
	var travel:=axis.dot(at-from)
	if not at.is_finite() or travel<0. or travel>stop+.001:return span
	var part:Array=target.get_script().trace_all(from,from+axis*stop)
	if part.size()<3 or part[0]!=target:return span
	extras.damage(sc,target,probe.variant_part,dmg,at,axis,by if by>0 else int(sc.player.slot))
	return span
