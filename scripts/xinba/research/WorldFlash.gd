extends "res://scripts/xinba/research/Flash36.gd"
## Native ballistic muzzle flashes in all cameras. Keep these banks separate
## from the 36 mm seat banks, which restore full output on a camera change.
const CUSTOM_IDS:=["j36l","oth1200","rail99"]
const DIRECT_IDS:=["jf120","amws120","mk57","xb_p100","p100_fixed"]
var _depth:=0
var _fire
var _star
var _first:=0
var _hot:Array=[]

static func weapon_id(g:Dictionary)->String:
	var stats=g.get("gs")
	return str(g.get("mod",g.get("id",stats.get("xb_id","") if stats is Dictionary else g.get("xb_id",""))))

static func standard(g:Dictionary,rifle:bool)->bool:
	if g.get("xb_t4",false) or g.get("slug",false):return true
	var id:=weapon_id(g)
	if id in CUSTOM_IDS or g.get("calibre","") in ["EM-99","J36-L","1200mm"]:return false
	if id in DIRECT_IDS or g.get("name","")=="30 MM ROTARY":return true
	return not rifle

func _bank(src):
	var bank=pool(src)
	if bank!=src:
		# Switching graphics presets changes the native material in place.
		var row:Array=_materials[bank.get_instance_id()]
		if row[0]!=src.node.material_override:
			row[0]=src.node.material_override
			row[1]=dim_material(row[0],HALF)
			bank.node.material_override=row[1]
	return bank

func begin(w)->void:
	_depth+=1
	# A hand or shoulder discharge may synchronously trigger the inner gun.
	if _depth>1:return
	kind=HALF
	_first=w._puffs.size()
	_fire=w._flash_pool
	_star=w._star_pool
	w._flash_pool=_bank(_fire)
	w._star_pool=_bank(_star)

func finish(w)->void:
	_depth-=1
	if _depth>0:return
	if w._rich==1:
		for n in range(_first,w._puffs.size()):
			var puff:Dictionary=w._puffs[n]
			if puff.pool==w._flash_pool:_hot.append(puff)
	w._flash_pool=_fire
	w._star_pool=_star
	_fire=null
	_star=null
	kind=NORMAL

func after_frame()->void:
	# The engine recognizes rich fire by pool identity. Preserve its actual
	# fade and size curve on these private banks, including late slug bursts.
	for j in range(_hot.size()-1,-1,-1):
		var f:Dictionary=_hot[j]
		if f.life<=0.:
			_hot.remove_at(j)
			continue
		var k:=1.-float(f.life)/float(f.max)
		var mm:MultiMesh=f.pool.mm
		mm.set_instance_transform(f.slot,Transform3D(Basis.from_scale(Vector3.ONE*float(f.size)*(1.+1.2*k)),f.at))
		mm.set_instance_color(f.slot,Color(1.,1.,1.,(1.-k)*(1.-.5*k)))
	# Rack pose can replace the material after every shot. Re-apply it only
	# while a muzzle is active. Never recolor the shared damage spark material.
	var now:=Engine.get_physics_frames()
	for j in range(recent.size()-1,-1,-1):
		var mi=recent[j]
		if not is_instance_valid(mi):
			recent.remove_at(j)
			continue
		var mats:Array=mi.get_meta(SHADE)
		if now>mats[5]:
			paint(mi,NORMAL)
		elif mi.material_override!=mats[HALF]:
			mi.material_override=mats[HALF]

func _light(w,l,reduced:=true):
	if not is_instance_valid(l):return
	if not reduced:
		# A barrel or camera may have changed since the previous cannon shot.
		# Relinquish that channel before applying the normal 36 mm policy.
		if _lights.has(l):
			_lights.erase(l)
			if not w.xb_flash._lights.has(l):l.light_color=l.get_meta(SHADE)[NORMAL]
		return
	# Do not restore a world flash to full brightness on a cockpit cut.
	w.xb_flash._lights.erase(l)
	# The native barrel replaces its light on each shot. The old full-power
	# lock belongs to the 36 mm seat policy and cannot mask a second muzzle.
	if l.has_meta(SHADE):l.get_meta(SHADE)[3]=-1
	light(l,HALF)

func _rack(part,level:int):
	if part is Dictionary:
		paint(part.get("flash"),level)
		for key in ["t87","t87_off","yoke"]:
			if part.has(key):_rack(part[key],level)
	elif part is Node3D and is_instance_valid(part):
		paint(part.get_node_or_null(^"gun/barrel/flash"),level)

func _mesh(m,rack:bool,i:int,level:int):
	if not is_instance_valid(m):return
	paint(emitter(m,rack,i),level)
	if rack and m.pintle_parts.size()>i:_rack(m.pintle_parts[i],level)

func own(w,slot:String,i:int,reduced:bool):
	if i not in [0,1]:return
	if not reduced and recent.is_empty() and _lights.is_empty():return
	var rack:=slot=="pintles"
	var level:=HALF if reduced else NORMAL
	_mesh(w.model,rack,i,level)
	if rack and is_instance_valid(w.fp) and i<w.fp.pintles.size():
		_rack(w.fp.pintles[i],level)
	var j:=i+(2 if rack else 0)
	if is_instance_valid(w.fx) and j<w.fx._lights.size():_light(w,w.fx._lights[j],reduced)
	if is_instance_valid(w.cockpit):_light(w,w.cockpit._gun_light,reduced)

func aux_mount(w,j:int,reduced:bool):
	if not is_instance_valid(w.aux) or j<0 or j>=w.aux.arms.size():return
	var arm:Dictionary=w.aux.arms[j]
	_rack(arm,HALF if reduced else NORMAL)
	var i:=int(arm.side)+2
	if is_instance_valid(w.fx) and i<w.fx._lights.size():_light(w,w.fx._lights[i],reduced)

func rotary(w,i:int):
	if is_instance_valid(w.fx) and i in [0,1] and i+2<w.fx._lights.size():_light(w,w.fx._lights[i+2])

# Network packets may use cal=1 for both a basic rifle and a custom cannon.
# Prefer the exact stats object. Only use the actor's livery as a fallback
# at its actual hand muzzle. Never turn a 36 mm secondary into a heavy flash.
func peer(w,slot:int,at:Vector3,cal:float,g:Dictionary,ai:bool)->bool:
	var rifle:=remote_round(cal,g)
	# Stock wingman rifles fire frequently. They never need a pose lookup
	# unless a slug on that gun still has a dimmed mesh.
	if ai and rifle and not g.has("own") and recent.is_empty():return standard(g,true)
	var m
	var sc=w.get_tree().current_scene
	var game=w.get_node_or_null("/root/Game")
	if slot>0 and is_instance_valid(sc):
		var peers=sc.get("remotes")
		var receiver=peers.get(slot) if peers is Dictionary else null
		if receiver is Object and is_instance_valid(receiver):m=receiver.get("model")
		if ai and not is_instance_valid(m) and is_instance_valid(game):
			for wing in game.wing:
				if wing is Object and is_instance_valid(wing) and wing.get("slot")==slot:
					m=wing.get("model")
					break
	if not is_instance_valid(m) or not m.is_inside_tree() or not is_instance_valid(game):
		return standard(g,rifle)
	if rifle and recent.is_empty() and m.style_id()!="su30t4" and not m.style_state.has("a10_guns"):
		if Livery.gun_of(m.livery,0) not in DIRECT_IDS and Livery.gun_of(m.livery,1) not in DIRECT_IDS \
		and Livery.pylon_gun(m.livery,0) not in DIRECT_IDS and Livery.pylon_gun(m.livery,1) not in DIRECT_IDS \
		and not m.style_state.has("aux"):return standard(g,true)
	var p:Vector3=at-game.origin
	var hand:=-1
	var rack:=false
	var extra:Dictionary={}
	var distance:=INF
	var active_slug:bool=cal>=2. or g.get("slug",false)
	for i in mini(2,m.rifles.size()):
		var d:float=m.rifle_muzzle(i,active_slug).distance_squared_to(p)
		if d<distance:
			distance=d
			hand=i
	if m.pintle_parts.size()>=2 and m.pintles_deployed()>.5:
		for i in 2:
			var d:float=m.pintle_muzzle(i).distance_squared_to(p)
			if d<distance:
				distance=d
				rack=true
				hand=i
	for a in m.style_state.get("aux",[]):
		if not is_instance_valid(a.get("yoke")):continue
		var d:float=AuxPylons.muzzle(a).distance_squared_to(p)
		if d<distance:
			distance=d
			extra=a
	var reduced:=standard(g,rifle)
	if not extra.is_empty():
		if extra.get("mod","") in DIRECT_IDS:reduced=true
		_rack(extra,HALF if reduced else NORMAL)
		return reduced
	if hand<0:return reduced
	if rifle and not active_slug:
		for gun in m.style_state.get("a10_guns",[]):
			if is_instance_valid(gun) and gun.to_global(Vector3(0,0,A10Guns.muzzle_z(m))).distance_squared_to(p)<minf(100.,distance):
				return true
		if weapon_id(g)=="":
			var id:String=Livery.pylon_gun(m.livery,hand) if rack else Livery.gun_of(m.livery,hand)
			if id in DIRECT_IDS or m.style_id()=="su30t4":reduced=true
			elif id in CUSTOM_IDS:reduced=false
	_mesh(m,rack,hand,HALF if reduced else NORMAL)
	return reduced
