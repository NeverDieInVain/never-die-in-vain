extends RefCounted
## Non-issuable equipment is fitted to sockets already present on the hull.
## NDIV's PauldronRack alone owns locks, shots, projectiles, ammo and refills.
const R77=preload("res://scripts/xinba/research/R77.gd")
const Body=preload("res://scripts/xinba/research/BMPTBody.gd")
const IDS:={"su30t4":"xb_r77","bmpt":"xb_bmpt54"}
const TAG:="XbFixedPauldron"
static var _paints:Dictionary={}

static func _color(role:String,hex:String)->StandardMaterial3D:
	if not _paints.has(role):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(hex)
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.metallic=.42
		mat.roughness=.48
		_paints[role]=mat
	return _paints[role]

static func _anchors(m,kind:String)->Array:
	if kind=="xb_r77":
		var pads:Array=m.style_state.get("v3_pads",[])
		if pads.size()==2 and is_instance_valid(pads[0]) and is_instance_valid(pads[1]):return pads
		return []
	Body.apply(m)
	var body=m.get_meta(Body.STATE,{}).get("body")
	if not is_instance_valid(body):return []
	return [body,body]

static func _mount(slot:Node3D,side:int,entry:Dictionary)->Node3D:
	var slot_name:=TAG+str(side)
	var root:=slot.get_node_or_null(slot_name) as Node3D
	if is_instance_valid(root):return root
	var scene=load(entry.model)
	if not scene is PackedScene:return null
	root=scene.instantiate() as Node3D
	if root==null:return null
	root.name=slot_name
	_color("frame","282d30")
	_color("round","cbc9bd")
	root.set_meta("paints",_paints)
	root.set_meta("side",side)
	root.set_meta("aperture",0.)
	for i in int(entry.missiles):
		var cell:=root.get_node_or_null("Missile"+str(i+1)) as Node3D
		if cell==null:
			root.free()
			return null
		if entry.id=="xb_r77":
			cell.transform=R77.local_cell(side,i)
		else:
			cell.position=Body.tube(side,i)
			_tube(root,cell,i)
	slot.add_child(root)
	return root

static func _entry(kind:String)->Dictionary:
	var eq=load("res://scripts/equipment.gd")
	if kind not in eq.ids("racks",false):return {}
	var row:Dictionary=eq.rack(kind)
	if row.get("id","")!=kind or row.get("pj")==null or int(row.get("missiles",0))!=(6 if kind=="xb_r77" else 2):return {}
	return row

static func create(w, m, key:String, rack)->bool:
	if not is_instance_valid(m) or not is_instance_valid(w) or not is_instance_valid(rack):return false
	var machine:String=m.style_id()
	var kind:String=IDS.get(machine,"")
	if kind=="" or key not in [kind,machine,kind.trim_prefix("xb_")]:return false
	var def:=_entry(kind)
	if def.is_empty():return false
	var anchors:=_anchors(m,kind)
	if anchors.size()!=2:return false
	var roots:=[]
	for side in 2:
		var root:=_mount(anchors[side],side,def)
		if not is_instance_valid(root):return false
		roots.append(root)
	rack.w=w
	rack.model=m
	rack.id=kind
	rack.pk=def.pj
	rack.per=int(def.missiles)
	rack.cap=rack.per*2
	rack.left=rack.cap
	rack.muzzle=def.muzzle
	rack.salvo=def.salvo
	rack.gap=def.gap
	rack.nodes.clear()
	rack._cells.clear()
	rack._used=PackedInt32Array([0,0])
	for root in roots:
		rack.nodes.append(root)
		var cells:Array[Node3D]=[]
		for i in rack.per:cells.append(root.get_node("Missile"+str(i+1)))
		rack._cells.append(cells)
	rack._load(true)
	w._rack_model=m
	w.pauldron=rack
	draw(rack,0.)
	return true

static func draw(rack,fraction:float)->void:
	if not is_instance_valid(rack) or rack.id not in ["xb_r77","xb_bmpt54"]:return
	for i in mini(rack.nodes.size(),rack._used.size()):
		var root=rack.nodes[i]
		if not is_instance_valid(root):continue
		if rack.id=="xb_r77":
			R77.draw_at(root,fraction,rack._used[i])
		else:_tube_pose(root,fraction)

static func hangar(m)->void:
	if not is_instance_valid(m):return
	var kind:String=IDS.get(m.style_id(),"")
	if kind=="":return
	var anchors:=_anchors(m,kind)
	for i in anchors.size():
		var root:=anchors[i].get_node_or_null(TAG+str(i)) as Node3D
		if kind=="xb_r77":
			# The standing FBX is already closed. Only reset a reused preview.
			if root:R77.draw_at(root,0.,0)
			continue
		if not is_instance_valid(root):
			var def:=_entry(kind)
			if def.is_empty():return
			root=_mount(anchors[i],i,def)
		if root:_tube_pose(root,0.)

# BMPT's GLB ends in a stationary, unarticulated pair of tube faces.
# Match their sixteen-sided 0.2466 m rims. The loaded cone is a child of
# MissileN, so the native rack hides the spent round and restores it on refill.
static func _cylinder(parent:Node3D, r:float, end:float, depth:float, at:Vector3, mat:Material)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.bottom_radius=r
	mesh.top_radius=end
	mesh.height=depth
	mesh.radial_segments=16
	mesh.rings=1
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	item.material_override=mat
	item.position=at
	item.rotation.x=-PI/2.
	parent.add_child(item)
	return item

static func _tube(root:Node3D,cell:Node3D,i:int)->void:
	var skin:=_color("skin","585f48")
	var rim:=_color("rim","343b30")
	var pin:=_color("pin","7a8176")
	_cylinder(root,.243,.243,.009,cell.position+Vector3(0,0,.018),_color("bore","10151a"))
	var tip:=_cylinder(cell,.143,.022,.173,Vector3.ZERO,_paints.round)
	tip.name="Seeker"
	var hinge:=Node3D.new()
	hinge.name="Door"+str(i)
	hinge.position=cell.position+Vector3(0,.254,-.038)
	root.add_child(hinge)
	_cylinder(hinge,.251,.251,.034,Vector3(0,-.254,0),rim)
	_cylinder(hinge,.233,.208,.023,Vector3(0,-.254,-.028),skin)
	_cylinder(hinge,.154,.145,.012,Vector3(0,-.254,-.042),rim)
	_cylinder(hinge,.134,.119,.010,Vector3(0,-.254,-.052),skin)
	var axle:=_cylinder(root,.034,.034,.176,hinge.position,pin)
	axle.rotation=Vector3(0.,0.,PI/2.)
	var pairs:Array=root.get_meta("xb_doors",[])
	pairs.append([hinge,tip])
	root.set_meta("xb_doors",pairs)

static func _tube_pose(root:Node3D,fraction:float)->void:
	var f:=clampf(fraction,0.,1.)
	if f==root.get_meta("xb_pose",-1.):return
	root.set_meta("xb_pose",f)
	root.set_meta("aperture",f)
	for pair in root.get_meta("xb_doors",[]):
		pair[0].rotation.x=deg_to_rad(106.)*smoothstep(0.,.8,f)
		pair[1].position.z=lerpf(.079,-.078,smoothstep(.48,1.,f))
