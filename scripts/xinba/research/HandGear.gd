extends RefCounted
## A world pickup changes only the live weapon. The ground-item system still
## owns the hold gesture, reach, permission, handoff and removal of the item.
const Ground=preload("res://scripts/gear_ground.gd")
const WeaponSet=preload("res://scripts/weapons.gd")
const V3=preload("res://scripts/mech_v3.gd")
const RACK_RIFLE:="type87v3"
const FIXED=["a10","a10c","a10k","bmpt","su30t4"]
var pending:Dictionary={}
var waiting:Dictionary={}

func watch(xp)->void:
	# Subscribe before Ground.reset binds the mission. Observe its actual item
	# ID, never a gun name sent in a take request. Send no extra packets.
	if is_instance_valid(xp.net):xp.net.sortie_ev.connect(_exchange.bind(xp))

func _exchange(kind,event,from_slot,xp)->void:
	if kind!="gg" or not event is Dictionary or not xp.net.online():return
	var host:bool=xp.net.is_host()
	if event.get("k2")!=("take" if host else "took"):return
	if not host and from_slot!=xp.net.slot_of_peer(1):return
	var slot=from_slot if host else event.get("slot",-1)
	var side=event.get("h",-1)
	var key=event.get("id",-1)
	if side not in [0,1] or not Ground.items.has(key):return
	var it:Dictionary=Ground.items[key]
	if it.get("k")!="rifle":return
	var m=Ground.model_of(slot)
	if not is_instance_valid(m) or m.style_id() in FIXED:return
	# Only commit after the native handler has actually transferred the gun.
	_confirm.call_deferred(xp,slot,m.get_instance_id(),side,it.duplicate())

func _confirm(xp,slot:int,owner:int,side:int,it:Dictionary)->void:
	if not xp.net.online() or Ground.items.has(it.id):return
	var m=Ground.model_of(slot)
	if not is_instance_valid(m) or m.get_instance_id()!=owner or m.gun_dropped[side]:return
	if slot==xp.net.my_slot:
		var request:Dictionary=waiting.get(side,{})
		if request.get("owner")!=owner or request.item.id!=it.id:return
		waiting.erase(side)
		if is_same(request,pending):pending={}
		var sc=xp.get_tree().current_scene
		if not is_instance_valid(sc) or sc.get("player_model")!=m:return
		m.livery=request.next
		_equip(xp,sc,sc.weapons,m,side,it)
		return
	var id:String=it.gun
	var spec:Dictionary=xp.account.gun_defs.get(id,{})
	if not spec.has("stats") or spec.get("pod",false) or not xp.account.gun_installed.has(id):return
	var right:String=m.livery.get("rifle","type87v3")
	var left:String=m.livery.get("rifle_l","")
	if left.is_empty():left=right
	if id==(left if side==0 else right):return
	m.livery=_livery(m,side,id,spec.two,right,left)
	var donor=m.get_script().new(Color.WHITE,Color.BLACK,false,m.livery,slot,m.style_id())
	_exterior(m,donor,side)
	donor.free()

func _livery(m,side:int,id:String,two:bool,right:String,left:String)->Dictionary:
	var next:Dictionary=m.livery.duplicate(true)
	next.rifle=id if side==1 else right
	next.rifle_l=id if side==0 or m.rifle_two_hand or two else left
	if next.has("rifle_r"):next.rifle_r=next.rifle
	return next

# The supply rack issues a Type 87, regardless of which rifle was dropped.
# The support hand of a two-handed weapon is only free after the right gun falls.
func rack_loadout(m,side:int)->Dictionary:
	if not is_instance_valid(m) or m.style_id() in FIXED or side not in [0,1]:return {}
	if m.rifles.size()<2 or not m.gun_dropped[1 if m.gun_two_hand else side]:return {}
	if V3.hand_item(m,side)!="" or m._carry[side] or m.holstering() or m.knife_hand==side:return {}
	var right:String=m.livery.get("rifle",RACK_RIFLE)
	var left:String=m.livery.get("rifle_l",right)
	if left.is_empty():left=right
	if m.gun_two_hand:
		right=RACK_RIFLE
		left=RACK_RIFLE
	elif (left if side==0 else right)==RACK_RIFLE:return {}
	return _livery(m,side,RACK_RIFLE,false,right,left)

func issue_rack(xp,sc,m,slot:int,side:int)->void:
	var next:=rack_loadout(m,side)
	if next.is_empty():return
	var paired:bool=m.gun_two_hand
	m.livery=next
	if paired:
		# Both hands must still be empty when the original grant counts drops.
		m.gun_dropped[0]=true
		m.holster_hand(0,true,false)
	if slot==sc.player.slot:
		_equip(xp,sc,sc.weapons,m,side,{"gun":RACK_RIFLE})
	else:
		var donor=m.get_script().new(Color.WHITE,Color.BLACK,false,next,slot,m.style_id())
		_exterior(m,donor,side)
		if paired:_exterior(m,donor,1-side)
		donor.free()

func prepare(xp,sc,w,dt:float)->void:
	if not is_instance_valid(w) or not sc.is_node_ready():return
	var sword=sc.get("sword")
	if not is_instance_valid(sword) or not sword._hk_mask:return
	var m=sc.get("player_model")
	if not is_instance_valid(m) or m.style_id() in FIXED:return
	for side in 2:
		if not (sword._hk_mask & (1<<side)) or sword._hk_down[side]+dt<0.69999:continue
		if not m.gun_dropped[side] or not w.hand_gun_out(side) or not sword.hand_empty(side):continue
		var it:Dictionary=Ground.reach(sc,side,true)
		if it.get("k")!="rifle":continue
		var id:String=it.get("gun","")
		var ac=xp.account
		var spec:Dictionary=ac.gun_defs.get(id,{})
		if id==w._rifle_type(side) or not spec.has("stats") or spec.get("pod",false):continue
		if not ac.gun_installed.has(id) or ac.gun_locked(id):continue
		if spec.two and (side!=1 or not w.hand_gun_out(0) or not sword.hand_empty(0)):continue
		if side==0 and m.rifle_two_hand:continue
		# Supply the replacement type for just the native take tick. Keep the
		# saved livery untouched even when both hands shared its default gun.
		var old:Dictionary=m.livery
		var next:=_livery(m,side,id,spec.two,w._rifle_type(1),w._rifle_type(0))
		m.livery=next
		if Ground.block(sc,side,it)!="":
			m.livery=old
			continue
		pending={"owner":m.get_instance_id(),"old":old,"next":next,"side":side,"item":it.duplicate()}
		if xp.net.online() and not xp.net.is_host():waiting[side]=pending
		break

func finish(xp,sc,w)->void:
	if pending.is_empty():return
	var request:=pending
	pending={}
	var m=sc.get("player_model")
	if not is_instance_valid(m) or m.get_instance_id()!=request.owner:return
	var side:int=request.side
	if not is_instance_valid(w) or m.gun_dropped[side] or w.hand_gun_out(side) or Ground.items.has(request.item.id):
		m.livery=request.old
		return
	waiting.erase(side)
	_equip(xp,sc,w,m,side,request.item)

func _mesh(target,source)->void:
	if target.get_child_count()==0 or source.get_child_count()==0:return
	var to=target.get_child(0)
	var from=source.get_child(0)
	if to is MeshInstance3D and from is MeshInstance3D:
		to.mesh=from.mesh
		to.material_override=from.material_override
		to.transform=from.transform

func _equip(xp,sc,w,m,side:int,it:Dictionary)->void:
	# Use the game's normal builders detached from the tree. Copy just this
	# hand, leaving the other hand, pylons, ammo and cooldowns undisturbed.
	var l:Dictionary=m.livery
	var donor=m.get_script().new(Color.WHITE,Color.BLACK,false,l,sc.player.slot,m.style_id())
	var d=WeaponSet.new()
	d.model=donor
	d.player=sc.player
	d.mission_rifle=l.rifle
	d.mission_rifle_l=l.rifle_l
	d.set_loadout(w.loadout_name)
	var g:Dictionary=d.guns.arms[side]
	xp.fit.apply(xp.account,m.style_id(),it.gun,g)
	g.spare=0
	# Ground items own their ammunition. The rack fills only the granted hand
	# through the original take_rack_rifle after installing this instance.
	if it.has("l"):d.hand_rounds(side,int(it.l),int(it.a))
	if w.alt_mode:w._swap_barrel(g)
	w.mission_rifle=d.mission_rifle
	w.mission_rifle_l=d.mission_rifle_l
	w._own=d._own
	w._own_h=d._own_h
	w._mixed=d._mixed
	w.guns.arms[side]=g
	var slots:=[side]
	if m.gun_two_hand and not donor.gun_two_hand:
		var other:=1-side
		slots.append(other)
		m.gun_dropped[other]=true
		m.holster_hand(other,true,false)
		var empty:Dictionary=d.guns.arms[other]
		w.guns.arms[other]=empty
		empty.ammo=0
		for arm in [empty,empty.get("alt",{})]:
			if not arm.is_empty():
				arm.left=0
				arm.spare=0
		if w.alt_mode:w._swap_barrel(empty)
	for i in slots:_exterior(m,donor,i)
	var fp=sc.get("fp_arms")
	if is_instance_valid(fp):
		var hands=fp.get_script().new()
		hands.rifle_type=l.rifle
		hands.rifle_type_l=l.rifle_l
		hands._ready()
		for i in slots:
			_mesh(fp._rifle[i],hands._rifle[i])
			for field in ["_tip","_tip2","_port","_hand_h"]:
				fp.get(field)[i]=hands.get(field)[i]
		for field in ["rifle_type","rifle_type_l","_two_gun","_two_support"]:
			fp.set(field,hands.get(field))
		hands.free()
	w._fit_mode()
	d.free()
	donor.free()

func _exterior(m,donor,side:int)->void:
	m._build_holsters()
	donor._build_holsters()
	_mesh(m.rifles[side],donor.rifles[side])
	_mesh(m._holster_mi[side],donor._holster_mi[side])
	m._rflash_mi[side].transform=donor._rflash_mi[side].transform
	for field in ["_rifle_muzzle","_rifle_muzzle2","_rifle_mag","_rifle_port","_wrist"]:
		m.get(field)[side]=donor.get(field)[side]
	for field in ["rifle_two_hand","gun_two_hand","_two_support","_two_butt","_two_palm","_two_at"]:
		m.set(field,donor.get(field))
