extends RefCounted
# The main mesh owns each cannon. Keep the stock controls, never draw a second rifle.
const POINTS = [[Vector3(0.15574,-8.41067,1.51355),Vector3(0.12762,-14.32371,2.06904)],[Vector3(-0.15574,-8.41067,1.51355),Vector3(-0.12762,-14.32371,2.06904)]]
const HOLDER=^"T4Cannons"

static func mounted(m)->bool:
	return is_instance_valid(m) and m.has_method("style_id") and m.style_id()=="su30t4"

static func exterior(m):
	for pair in [m.rifles,m.hands]:
		for part in pair:
			if is_instance_valid(part):part.visible=false
	for item in m.style_state.get("v3_pint",[]):
		if is_instance_valid(item.get("base")):item.base.visible=false

static func configure(m):
	if not m.livery is Dictionary or m.has_meta(&"xb_t4_kit"):return
	m.livery=m.livery.duplicate(true)
	m.livery.merge({"rifle":"type87v3","rifle_l":"type87v3","rifle_r":"type87v3","pintle":"bare","shield":false,"hand_sword":"none","hand_empty":"none"},true)
	# The stock constructor already cached support-hand and holster flags
	# from the previous loadout. Reset once, on this model only, before posing.
	m.gun_two_hand=false
	m.rifle_two_hand=false
	m._two_k=0.
	m._arm_free.fill(false)
	m.holster_arm.fill(false)
	m.unarmed=false
	m.hand_sword=0
	m.sword_held=false
	m.sword2_held=false
	m.sword_one_hand=false
	m.sword_two_hand=false
	if m.shield_fitted:
		var sh=m.find_child("shield_mi",true,false)
		if is_instance_valid(sh):sh.hide()
		m.shield_fitted=false
	m.set_meta(&"xb_t4_kit",true)

# A dedicated 120 mm primary uses the same common AP/HE/CAN dispatcher
# as the JF-120. Each arm owns its ammunition, reload and fire timers.
static func arsenal(bmpt:=false)->Dictionary:
	var id:="type87v3" if bmpt else "xb_p100"
	var eq=load("res://scripts/equipment.gd")
	var entry:Dictionary
	if bmpt:
		entry=eq.gun(id)
	else:
		# The public hand inventory replaces non-issued rifles with Type 87 during wire conversion.
		# A built-in barrel stays outside hand inventory. Parse with the same game gun reader.
		var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://xinba/data/ndiv_armory/integral/xb_p100.json"))
		source.id=id
		entry=eq._gun(source)
	var profile:Dictionary=entry.stats.duplicate(true)
	# The registry supplies cyclic rate, spread, penetration, ammo, reserves,
	# reload and speed. Only the body muzzle and F8 payload use the adapter.
	var mag:=int(profile.mag)
	var spare:=int(profile.spares)
	var g:={"name":entry.name,"cal":1. if bmpt else 2.4,"sound":"rifle" if bmpt else "ap_cannon",
		"rate":profile.rate,"ammo":mag*(1+spare),"left":mag,"mag":mag,"spare":spare,"spread":profile.spread,
		"pen":profile.pen,"dmg":profile.dmg,"reload":0.,"cool":0.,"quiet":9.1,"gs":profile,"xb_equipment":id}
	if bmpt:return g
	profile.merge({"xb_id":id,"xb_damage":1.,"xb_rate":1.,"xb_spread":1.,"xb_extra":0,
		"xb_bonus":0.,"xb_frame":"su30t4"},true)
	g.xb_t4=true
	g.calibre="120mm"
	g.name="AC 120mm APFSDS"
	return g

static func origin(m,i:int,slug:bool)->Vector3:
	var local:Vector3=POINTS[i][int(slug)]
	return m.forearms[i].to_global(local)

class ArmView extends Node3D:
	var actor
	var halves:=[null,null]
	func _process(_dt):
		if not is_instance_valid(actor) or actor.style_id()!="su30t4":
			queue_free()
			return
		var fp=get_parent()
		if not is_instance_valid(fp) or not fp.is_visible_in_tree():return
		if fp._rifle.size()!=2 or actor.forearms.size()!=2:return
		for i in 2:
			var anchor=fp._rifle[i]
			if not is_instance_valid(anchor) or not is_instance_valid(actor.forearms[i]):continue
			var shell=halves[i]
			if not is_instance_valid(shell):
				for piece in actor.forearms[i].get_children():
					if not piece is MeshInstance3D or not piece.mesh or piece.get_aabb().size.y<10.:continue
					shell=MeshInstance3D.new()
					shell.name="Arm"+str(i)
					shell.mesh=piece.mesh
					for s in piece.get_surface_override_material_count():
						shell.set_surface_override_material(s,piece.get_surface_override_material(s))
					shell.material_override=piece.material_override
					shell.layers=fp._fore[i].layers
					shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(shell)
					halves[i]=shell
					break
			if not is_instance_valid(shell):continue
			fp.arms[i].hide()
			var base:Transform3D=anchor.global_transform.orthonormalized()
			shell.global_transform=base*Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(.5 if i==0 else -.5,1.64,3.65))
			
static func cabin(sc):
	var fp=sc.get("fp_arms")
	if not is_instance_valid(fp) or fp.has_node(HOLDER):return
	fp._two_gun=false
	var view=ArmView.new()
	view.name="T4Cannons"
	view.actor=sc.player_model
	view.process_priority=996
	fp.add_child(view)

