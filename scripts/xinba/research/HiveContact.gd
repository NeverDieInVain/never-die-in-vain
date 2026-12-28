extends RefCounted
static func mark(sc,a:Vector3,res:Dictionary)->void:
	var h=sc.get_node("/root/Terrain").get("interior")
	if not is_instance_valid(h) or h.get_script()==null or h.get_script().resource_path!="res://scripts/hive_spire.gd":return
	var boss=h.defences
	if not is_instance_valid(boss) or not boss.authority or boss.dead:return
	var b:Vector3=res.point
	var at:Vector3=h.ray(a,b,false)
	if not at.is_finite() or a.distance_to(at)>a.distance_to(b)+.002 or not boss._shell(at):return
	res.merge({"did_hit":true,"terrain":true,"point":at,"superior":boss},true)
static func apply(c:Dictionary)->void:
	if not c.get("terrain",false) or not c.has("superior"):return
	var boss=c.superior
	if is_instance_valid(boss) and boss.authority and not boss.dead:boss.round_hit(c.point)
