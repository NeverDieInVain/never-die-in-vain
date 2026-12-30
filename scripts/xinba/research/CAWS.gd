extends "res://scripts/sidearm.gd"
## NDIV 0.7.10 sidearm extension. The game handles ownership, HUD, ROF,
## ammo, line of sight and Soldier hits. Only add the Tank impact.
const CAWS_ID := "caws"
var _shot_serial:=0
const FILE := "res://xinba/mod_assets/ndiv_xinba/caws.json"

static func register_caws() -> void:
	if not FileAccess.file_exists(FILE) or not item(CAWS_ID).is_empty():return
	var row=JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if row is Dictionary and row.get("id")==CAWS_ID and ResourceLoader.exists("res://xinba/assets/sidearms/caws.res"):
		items().append(row)

static func describe_caws(english:bool) -> void:
	var row:=item(CAWS_ID)
	if row.get("model")!="caws":return
	var artist:=str(row.get("model_credit","delanke stuke"))
	row.desc=("Slugs · 12 + 2 mags · Soldier 1 hit, Tank 2 hits · Model by %s" if english else "独头弹 · 12 发＋2 备匣 · 兵士级 1 发，战车级 2 发 · 模型 %s") % artist

func _fit_hand()->void:
	super._fit_hand()
	if spec.get("id")==CAWS_ID and is_instance_valid(_glove) and is_instance_valid(_forearm):
		_forearm.position-=_glove.position
		_glove.position=Vector3.ZERO

func _strike(eye:Vector3,dir:Vector3,reach:float)->Vector3:
	if spec.get("id")!=CAWS_ID or not is_instance_valid(m) or not is_instance_valid(m.swarm):
		return super._strike(eye,dir,reach)
	var sw=m.swarm
	var near_hit:=_ray_near(sw,eye,dir,reach)
	var at:Vector3=_ray_at
	var end:=super._strike(eye,dir,reach)
	# A wall or another class in front will have stopped the stock ray sooner.
	if near_hit.is_empty() or not at.is_finite() or not sw.balive(near_hit) or sw.bkind(near_hit)!="tank":return end
	if at.distance_squared_to(end)>.0025:return end
	var net=get_node("/root/Net")
	if net.online() and not net.is_host():
		var weapons=get_node_or_null("/root/Xinba/XinbaResearch/SpecialWeapons")
		if weapons and weapons.coop.active:
			_shot_serial+=1
			var co=weapons.coop
			co._send(1,co._packet(co.CAWS_RAY,net.my_slot,_shot_serial,0,0,eye,at))
	else:
		_tank(near_hit,p.slot,dir,at)
	return end

func remote_slug(slot:int,eye:Vector3,at:Vector3)->void:
	# Recheck the same ray in the host's world. The sender supplies neither
	# the enemy's ID nor a damage number. Never add another hit to a Soldier.
	var dist:=eye.distance_to(at)
	if dist<.001 or dist>float(item(CAWS_ID).get("range",0.))+.01:return
	var dir:Vector3=eye.direction_to(at)
	var sw=m.swarm
	var c:=_ray_near(sw,eye,dir,dist+1.)
	if c.is_empty() or not sw.balive(c) or sw.bkind(c)!="tank" or _ray_at.distance_squared_to(at)>9.:return
	var terrain=get_node("/root/Terrain")
	var steps:=ceili(dist/2.)
	for i in range(1,steps):
		var spot:=eye.lerp(at,float(i)/steps)
		if terrain.ground(spot)>spot.y:return
	_tank(c,slot,dir,_ray_at)

func _tank(c:Dictionary,slot:int,dir:Vector3,at:Vector3)->void:
	var sw=m.swarm
	var hp:=float(sw.bhp(c))
	if hp<=0.:return
	# Hold the first half across hits, including a second shot from a different pilot.
	if not c.has("_xb_slug_hp") or c._xb_slug_hp<hp:c._xb_slug_hp=hp
	var amount:float=c._xb_slug_hp*.5+.0001
	var bonus=sw.get("xb_bonus")
	if bonus!=null:amount/=maxf(1.,bonus.scale(slot,false))
	var saved:Vector3=sw.hit_point
	sw.hit_point=at
	sw.hit(c,amount,at-dir*2.,slot,at)
	sw.hit_point=saved

func _flash_node(k:float)->Node3D:
	var unit:=super._flash_node(k)
	for part in unit.get_children():
		if part is OmniLight3D:
			part.light_energy*=.5
		elif part is MeshInstance3D and part.material_override is BaseMaterial3D:
			part.material_override=part.material_override.duplicate()
			part.material_override.albedo_color.a*=.5
	return unit
