extends Node
## Xinba • rigged USSR gun / sword carriers. Geometry from 挂架.blend.
## Only the art is substituted. Gun, pylon, sword and muzzle nodes stay native.
const FLEET:=["mig21","mig23","mig29","mig29ovt","su27","su37m2","su37ub","su47e","su57_022"]
const RIG:=&"xb_soviet_rig"
const SOCKET:=Basis(Vector3.LEFT,Vector3.DOWN,Vector3.BACK)
const PALETTE:=[Color("414c57"),Color("6f808d"),Color("b1bbc1"),Color("232b32"),Color("848c91")]
# Local armoured standoffs to the first continuous section of back plate.
# The stock gun and sword sockets have separate offsets on every hull.
const FEET:={"mig21":[.59,1.12],"mig23":[.88,1.27],"mig29":[0.,.88],"mig29ovt":[.54,.77],"su57_022":[.62,.81]}
var foot:CylinderMesh
var mesh:ArrayMesh
var skin:Skin
var nodes:Array
var bone_link:Array
var lengths:PackedFloat32Array
var reach:=0.

func _ready()->void:
	process_priority=7400

func _process(_dt:float)->void:
	for ref in get_parent().hulls.soviet_refs:
		var m=ref.get_ref()
		if is_instance_valid(m) and m.is_inside_tree() and m.is_node_ready():
			render(m)

func _build()->void:
	var d=JSON.parse_string(FileAccess.get_file_as_string("res://xinba/NDIV_Research/SovietRack.json"))
	if not d is Dictionary:
		set_process(false)
		return
	nodes=d.nodes
	bone_link=d.bone_link
	lengths=PackedFloat32Array(d.length)
	for length in lengths:reach+=length
	var xyz:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var vs:=PackedVector3Array()
	for v in d.verts:vs.append(Vector3(v[1],v[2],v[3]))
	for row in d.faces:
		var normal:Vector3=(vs[int(row[2])]-vs[int(row[1])]).cross(vs[int(row[3])]-vs[int(row[1])]).normalized()
		for j in [1,3,2]:
			var idx:int=row[j]
			xyz.append(vs[idx])
			normals.append(normal)
			colors.append(PALETTE[int(row[0])])
			indices.append_array(PackedInt32Array([d.verts[idx][0],0,0,0]))
			weights.append_array(PackedFloat32Array([1.,0.,0.,0.]))
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=xyz
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_BONES]=indices
	data[Mesh.ARRAY_WEIGHTS]=weights
	mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.metallic=.32
	mat.roughness=.51
	mesh.surface_set_material(0,mat)
	skin=Skin.new()
	for i in nodes.size():skin.add_bind(i,Transform3D.IDENTITY)
	foot=CylinderMesh.new()
	foot.radial_segments=8
	foot.rings=0
	foot.height=1.
	foot.top_radius=.20
	foot.bottom_radius=.31
	var frame:=StandardMaterial3D.new()
	frame.albedo_color=PALETTE[0]
	frame.metallic=.42
	frame.roughness=.55
	foot.material=frame

func _attach(side:Dictionary,id:String)->Dictionary:
	if mesh==null:_build()
	if mesh==null:return {}
	var base:Node3D=side.base
	var hidden:Array=[]
	for k in ["base","l1","l1m","l1i","l2","l2m","l2i","link","slide"]:
		var part=side.get(k)
		if not is_instance_valid(part):continue
		for ch in part.get_children():
			if ch is MeshInstance3D and ch!=side.get("sword") and not str(ch.name).begins_with("pylon_"):
				hidden.append(ch)
	if hidden.is_empty():return {}
	var rig:=Skeleton3D.new()
	rig.name="SovietCarrier"
	for row in nodes:
		var idx:=rig.get_bone_count()
		rig.add_bone(row[0])
		if int(row[1])>=0:rig.set_bone_parent(idx,int(row[1]))
	var body:=MeshInstance3D.new()
	body.name="FoldingMount"
	body.layers=hidden[0].layers
	body.mesh=mesh
	body.skin=skin
	body.skeleton=NodePath("..")
	body.custom_aabb=AABB(Vector3(-7,-7,-7),Vector3.ONE*14.)
	rig.add_child(body)
	var depth:float=FEET.get(id,[0.,0.])[int(side.get("jian","")=="sword")]
	if depth>0.:
		var seat:=MeshInstance3D.new()
		seat.name="Backplate"
		seat.mesh=foot
		seat.layers=body.layers
		var pivot:=Vector3(0.,.24,-.08)
		var anchor:=Vector3(0.,-.33,-depth)
		var arm:=pivot-anchor
		seat.transform=Transform3D(Basis(Vector3.RIGHT,arm,Vector3.RIGHT.cross(arm).normalized()*.77),(pivot+anchor)*.5)
		rig.add_child(seat)
	base.add_child(rig)
	for item in hidden:item.visible=false
	var state:={"rig":rig,"body":body,"hidden":hidden,"last":Transform3D.IDENTITY,"elbow":Vector3.INF,"error":0.}
	state.root=Vector3(0.,.12,.23)
	if id=="su47e":state.root=Vector3(-.135 if side.get("side")=="l" else .135,.12,.76)
	base.set_meta(RIG,state)
	return state

func render(m)->void:
	if m.style_id() not in FLEET or not m.style_state is Dictionary:return
	var sides=m.style_state.get("v3_pint")
	if not sides is Array:return
	for side in sides:
		if not side is Dictionary or not is_instance_valid(side.get("base")) or not is_instance_valid(side.get("slide")):continue
		var sword:bool=side.get("jian","")=="sword"
		var hand=side.get("sword") if sword else side.get("gajaw"+str(side.get("side","")))
		if not is_instance_valid(hand) or not hand.is_inside_tree():continue
		var base:Node3D=side.base
		if not base.is_inside_tree():continue
		var state:Dictionary=base.get_meta(RIG,{})
		if state.is_empty() or not is_instance_valid(state.rig):state=_attach(side,m.style_id())
		if state.is_empty():continue
		for original in state.hidden:
			if is_instance_valid(original) and original.visible:original.visible=false
		var inv:=base.global_transform.affine_inverse()
		var slide:Transform3D=inv*side.slide.global_transform
		var clamp_pose:Transform3D
		var elbow:Vector3
		if sword:
			var rack:=slide.basis.orthonormalized()*SOCKET
			clamp_pose=Transform3D(rack,slide.origin+rack.z*.54)
			elbow=Vector3(0,-.78,.27)
		else:
			if not is_instance_valid(side.get("l2")):continue
			var gun:Transform3D=inv*hand.global_transform
			var grip:=gun.basis.orthonormalized()
			var rack:=Basis(-grip.x,-grip.z,-grip.y)
			clamp_pose=Transform3D(rack,gun.origin+rack.z*.20)
			elbow=inv*side.l2.global_position
		if state.last.is_equal_approx(clamp_pose) and state.elbow.is_equal_approx(elbow):continue
		_pose(state,clamp_pose,slide,elbow)
		state.last=clamp_pose
		state.elbow=elbow

func _pose(state:Dictionary,carrier:Transform3D,slide:Transform3D,elbow:Vector3)->void:
	# Five rigid links. Re-seed from the moving stock elbow and wrist, not
	# from the previous frame. A seek in the hangar gives the identical pose.
	var end:=carrier.translated_local(Vector3(0.,-.324,-.553))
	var wrist:=end.origin
	var root:Vector3=state.root
	# At full extension a low/recoiling receiver can reach past the five
	# original links. Keep reserve travel without moving the socket or jaw.
	var travel:=maxf(1.,root.distance_to(wrist)/(reach-.25))
	var lift:=smoothstep(.30,1.22,-slide.origin.z)*smoothstep(-.40,.38,slide.origin.y)
	var rocker:=elbow.lerp(Vector3(elbow.x*.43,.93,.81),lift)
	var hinge:=slide.origin.lerp(Vector3(elbow.x*.53,1.58,.12),lift)
	var fold:=(wrist+end.basis.y*.34-end.basis.z*.35).lerp(Vector3(wrist.x,1.07,-.51),lift)
	var slider:=(wrist-end.basis.y*.88-end.basis.z*.08).lerp(wrist+Vector3(0.,-.19,.88),lift)
	var low:=smoothstep(.28,2.38,-wrist.z)*smoothstep(.90,2.12,-wrist.y)
	rocker=rocker.lerp(Vector3(wrist.x*.26,-.82,.31),low)
	hinge=hinge.lerp(Vector3(wrist.x*.46,-1.67,-.17),low)
	fold=fold.lerp(Vector3(wrist.x*.68,-2.16,-.82),low)
	slider=slider.lerp(wrist+Vector3(0.,.08,.91),low)
	var points:=[root,rocker,hinge,fold,slider,wrist]
	for iteration in 42:
		points[5]=wrist
		for i in range(4,-1,-1):
			points[i]=points[i+1]+(points[i]-points[i+1]).normalized()*lengths[i]*travel
		points[0]=root
		for i in 5:
			points[i+1]=points[i]+(points[i+1]-points[i]).normalized()*lengths[i]*travel
		if points[5].distance_squared_to(wrist)<.000001:break
	state.error=points[5].distance_to(wrist)
	var parts:=[Transform3D(SOCKET,root)]
	for i in 5:
		var dir:Vector3=(points[i+1]-points[i]).normalized()
		var axis:=Vector3.LEFT if i<2 else end.basis.x
		if absf(axis.dot(dir))>.98:axis=Vector3.BACK if absf(dir.z)<.93 else Vector3.UP
		var thick:=axis.cross(dir).normalized()
		parts.append(Transform3D(Basis(dir.cross(thick),dir,thick).scaled(Vector3.ONE*travel),points[i]))
	parts.append(end)
	var rig:Skeleton3D=state.rig
	for i in nodes.size():
		var t:Transform3D=parts[int(bone_link[i])]
		var parent:int=nodes[i][1]
		if parent>=0:t=parts[int(bone_link[parent])].affine_inverse()*t
		rig.set_bone_pose(i,t)
