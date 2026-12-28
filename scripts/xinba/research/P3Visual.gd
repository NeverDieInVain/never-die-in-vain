extends RefCounted
## P3 rendering only. The two auxiliary yokes, muzzle data, reloads,
## target selection and shot timing stay with 0.7.10's auxiliary pylons.
const BIND:=&"_xb_high_rack"
const STEPS:=36
const LINKS:=["l1","l1m","l1i","l2","l2m","l2i","slide"]
var arms=preload("res://scripts/xinba/research/P3Arm.gd").new()
var cache:={}
# The overhead grip faces downward. Fit the actual kit weapon, including
# its own flash and muzzle points, to this grip without changing any aim.
const GRIP_SHIFT:=Vector3(0,-1.602,-1.953)-Vector3(0,.6138,-.8308)
const GRIP:=Transform3D(Basis(Vector3.BACK,PI),Vector3.ZERO)*Transform3D(Basis.IDENTITY,GRIP_SHIFT)
const WEAPONS:=[^"AuxPylon0/swing/seat/yaw/pitch/pylon_t87/gun",^"AuxPylon1/swing/seat/yaw/pitch/pylon_t87/gun"]

func _rail(parent:Node3D,layer:int,outer:bool):
	var beam:=MeshInstance3D.new()
	beam.name="Crossmember" if outer else "Extension"
	var shape:=BoxMesh.new()
	shape.size=Vector3(.39,.44,1.) if outer else Vector3(.25,.29,1.)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("eef2f7") if outer else Color("c6d0dc")
	mat.metallic=.48
	mat.roughness=.67
	shape.material=mat
	beam.mesh=shape
	beam.layers=layer
	parent.add_child(beam)
	return beam

func _bridge(parent:Node3D,layer:int):
	return [_rail(parent,layer,true),_rail(parent,layer,false)]

func _collect(dummy,layout:String):
	if cache.has(layout):return
	var bank:=[[],[]]
	dummy.pintles_out=true
	for j in STEPS+1:
		dummy.pintle_deploy=Vector2.ONE*(float(j)/STEPS)
		dummy._pose_pintles(0.,0.)
		for i in 2:
			var side=dummy.style_state.v3_pint[i]
			var keys:Array=[]
			for k in LINKS:keys.append(side[k].transform)
			keys.append(dummy.style_state.v3_t87[i].transform)
			bank[i].append(keys)
	cache[layout]=bank

func _release(d):
	arms.detach(d)
	for entry in d.hidden:
		if is_instance_valid(entry[0]):entry[0].visible=entry[1]
	for i in 2:
		if is_instance_valid(d.skins[i]):
			d.skins[i].transform=d.home[i]
			d.skins[i].get_parent().transform=d.seats[i]
		if is_instance_valid(d.outer[i].base):d.outer[i].base.transform=d.origins[i]
	if is_instance_valid(d.anchor):d.anchor.free()

func render(m):
	if not is_instance_valid(m.get("torso")):return
	var sides:Array=m.style_state.get("v3_pint",[])
	if sides.size()!=2:return
	var d:Dictionary=m.get_meta(BIND,{})
	var rebuild:bool=d.is_empty() or not is_instance_valid(d.anchor)
	for i in 2:
		var pp=sides[i]
		if not is_instance_valid(pp.get("base")):return
		if rebuild:continue
		var skin=m.torso.get_node_or_null(WEAPONS[i])
		rebuild=d.bases[i]!=pp.base or d.kind[i]!=pp.jian or d.skins[i]!=skin
	if rebuild:
		if not d.is_empty():
			_release(d)
			m.remove_meta(BIND)
		var skins:=[m.torso.get_node_or_null(WEAPONS[0]),m.torso.get_node_or_null(WEAPONS[1])]
		d=_build(m,sides,skins)
	if not d.is_empty():
		_pose(d,m.pintles_deployed())

func _build(m,sides,skins)->Dictionary:
	var layout:="overhead"
	var anchor:=Node3D.new()
	anchor.name="Phase3ExtraMounts"
	m.torso.add_child(anchor)
	var d:={
		"bases":[sides[0].base,sides[1].base],"kind":[sides[0].jian,sides[1].jian],
		"skins":skins,"hidden":[],"home":[null,null],"seats":[null,null],
		"anchor":anchor,"parts":[{},{}],"origins":[null,null],"mounts":[null,null],
		"sleeves":[],"beams":[null,null],"braces":[null,null],"gear":[null,null],
		"layout":layout,"outer":sides.duplicate()
	}
	var layer:int=1
	var panels=m.torso.find_children("*","MeshInstance3D",true,false)
	if not panels.is_empty():layer=panels[0].layers
	for i in 2:
		var pp=sides[i]
		var sgn:float=-1. if i==0 else 1.
		var p0:=Vector3(.9382*sgn,4.2446,2.7471) if pp.jian=="gun" else Vector3(.9319*sgn,3.8431,3.2913)
		d.origins[i]=pp.base.transform
		d.mounts[i]=p0+Vector3(1.48*sgn,.09,.39)
		if pp.jian in ["gun","sword"]:
			d.beams[i]=_bridge(anchor,layer)
			arms.attach(d,m,pp,layer)
	# Sample the stock overhead rig only during a rig change. The game
	# still animates and aims the actual two outer weapons each tick.
	var coat:Dictionary=m.livery.duplicate(true)
	coat.pintle="t87"
	coat.sweep=layout
	coat.hand_sword="none"
	coat.shield=false
	var donor=m.get_script().new(Color.WHITE,Color("434e61"),true,coat,4,"t94p3")
	donor.visible=false
	m.add_child(donor)
	_collect(donor,layout)
	for i in 2:
		var pp=donor.style_state.v3_pint[i]
		if sides[i].jian=="gun" and sides[i].get("mode")!="over":
			for field in ["ext1","ext2","qp","mode","la","lb","pre","ct","qf","q1","q2","qh","over","yoke_q","yoke_at","slide_at"]:
				if pp.has(field):sides[i][field]=pp[field].duplicate() if pp[field] is Array else pp[field]
		if not is_instance_valid(skins[i]):continue
		d.home[i]=skins[i].transform
		var weapon:Node3D=skins[i].get_parent()
		d.seats[i]=weapon.transform
		weapon.transform=GRIP*d.seats[i]
		for node in m.torso.get_node("AuxPylon%d/swing"%i).get_children():
			if node is MeshInstance3D:
				d.hidden.append([node,node.visible])
				node.hide()
		pp.base.reparent(anchor,false)
		d.parts[i]=pp
		var t=donor.style_state.v3_t87[i]
		# Keep only an empty transform reference. The sole exterior gun
		# remains a child of the real Mod Kit yoke.
		for child in t.get_children():child.free()
		d.gear[i]=t
		d.braces[i]=_bridge(anchor,layer)
		arms.attach(d,m,pp,layer,i)
		for n in pp.base.find_children("*","MeshInstance3D",true,false):n.layers=layer
	m.remove_child(donor)
	donor.free()
	m.set_meta(BIND,d)
	return d

func _pose(d:Dictionary,u:float):
	if d.is_empty():return
	var f:=clampf(arms.local_progress(d,u),0.,1.)*STEPS
	var a:=mini(int(f),STEPS-1)
	for i in 2:
		arms.fit(d,i,u)
		var t=d.gear[i]
		if not is_instance_valid(t):continue
		var pp=d.parts[i]
		var frames=cache[d.layout][i]
		for j in LINKS.size():
			pp[LINKS[j]].transform=frames[a][j].interpolate_with(frames[a+1][j],f-a)
		t.transform=frames[a][-1].interpolate_with(frames[a+1][-1],f-a)
		arms.align(d,i,u,t)
		if u<.33:t.position+=t.basis.z.normalized()*arms.STOCK_TRAVEL*(1.-smoothstep(.03,.33,u))
		var skin:Node3D=d.skins[i]
		var current:Transform3D=t.global_transform
		if u>.8:
			# The native mast takes longer to fold than the shoulder rig.
			# Follow yaw and pitch without adding its swing a second time.
			var pitch:Node3D=skin.get_parent().get_parent()
			var aim:Basis=d.anchor.global_basis*pitch.get_parent().basis*pitch.basis
			var end:=aim.orthonormalized()*Basis(Vector3.BACK,PI)
			current.basis=current.basis.orthonormalized().slerp(end,smoothstep(.8,1.,u))
		skin.global_transform=current*Transform3D(Basis.IDENTITY,GRIP_SHIFT)*d.seats[i]*d.home[i]
