extends RefCounted
## The global ammo setting applies once, only while a supported gun is fitted.
# BMPT mounts two Type 87s. Rotary drums and integral P100s use dedicated ammo.
const FIXED := ["su30t4"]
const EMPTY := {}
const NONE := []

func fuel(delta:float)->float:
	return 1.0-0.05*delta

func agility(delta:float)->float:
	return 1.0-0.025*delta

func _gun(ac,g:Dictionary,hand:String="")->bool:
	# G swaps the primary with its 120 mm barrel. Inspect capacity, not
	# remaining rounds, so firing, reloading and holstering change nothing.
	var main:Dictionary=g.alt if g.get("slug",false) and g.has("alt") else g
	if main.get("ammo",0)<=0 or main.get("melee",false) or main.get("xb_t4",false):return false
	var id:String=main.get("gs",EMPTY).get("xb_id",main.get("mod",main.get("xb_equipment",hand)))
	if id=="" and main.get("sound","")=="rifle" and is_equal_approx(float(main.get("cal",0.)),1.0):
		id="type87v3"
	return not id.is_empty() and ac.carry_supported(id)

func _equipped(ac,w,pilot,model)->bool:
	if not is_instance_valid(w) or not w.get("guns") is Dictionary:return false
	if not is_instance_valid(model) or not model.has_method("style_id") or model.style_id() in FIXED:return false
	var arms:Array=w.guns.get("arms",NONE)
	for i in mini(2,arms.size()):
		# Exclude the support hand, shield, dropped gun and lost arm.
		if arms[i] is Dictionary and not w.hand_gun_out(i) and _gun(ac,arms[i],w._rifle_type(i)):return true
	# Rotary drums do not take spare magazines. A real hand gun above does.
	if model.style_id() in ["a10","a10c","a10k"]:return false
	var racks:Array=w.guns.get("pintles",NONE)
	for i in mini(2,racks.size()):
		if racks[i] is Dictionary and pilot.part_ratio("l_pintle" if i==0 else "r_pintle")>0.0 and _gun(ac,racks[i]):return true
	# Native auxiliary arms have their own gun dictionaries and no part HP.
	var aux=w.get("aux")
	if not is_instance_valid(aux) or not aux.get("guns") is Array:return false
	for i in mini(aux.arms.size(),aux.guns.size()):
		if aux.guns[i] is Dictionary and _gun(ac,aux.guns[i]):return true
	return false

func sync(xp,sc,w)->void:
	if not sc.is_node_ready():return
	var pilot=sc.get("player")
	if not is_instance_valid(pilot):return
	var delta:int=xp.account.carry_level()
	var scales:=Vector2.ONE
	if delta!=0 and _equipped(xp.account,w,pilot,sc.get("player_model")):
		scales=Vector2(fuel(delta),agility(delta))
	if pilot.get_meta(&"xb_carry",Vector2.ONE)!=scales:
		pilot.set_meta(&"xb_carry",scales)
