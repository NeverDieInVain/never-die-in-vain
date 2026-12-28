extends RefCounted
## Integrated Project100 launchers. Local coordinates are in the rigid shoulder
## joints, in matching order to the FBX cap and missile groups.
const CELLS:=[
	Vector3(1.4825,4.507,.246),Vector3(1.362,5.307,.212),
	Vector3(.6835,4.383,.207),Vector3(.5643,5.181,.173),
	Vector3(-.115,4.262,.169),Vector3(-.234,5.060,.135)
]
# Pad triangle count, then [first, end) for covers and the six loaded rounds.
const RANGES:=[[12706, [8476, 9100], [9100, 9698], [9698, 10296], [10296, 10894], [10894, 11492], [11492, 12090], [12090, 12688]], [12706, [8476, 9100], [9100, 9698], [9698, 10296], [10296, 10894], [10894, 11492], [11492, 12090], [12090, 12688]]]

static func local_cell(side:int,index:int)->Transform3D:
	var sign_x:float=-1. if side==0 else 1.
	var point:Vector3=CELLS[index]
	point.x*=sign_x
	var axis:=Vector3(.04*sign_x,-.029,-.999).normalized()
	return Transform3D(Basis.looking_at(axis,Vector3.UP),point+axis*.12)

static func entry(root:Node3D,index:int)->Transform3D:
	var pose:=root.global_transform*local_cell(root.get_meta("side"),index)
	return Transform3D(Basis.looking_at(-pose.basis.z.normalized(),pose.basis.y.normalized()),pose.origin)

# Each shoulder has six octagonal doors. The FBX batches the face of each
# door into the outer armour, separately from its hinge pins and X-brace.
const FACE:=4700
const FACE_STRIDE:=520
const FACE_SIZE:=178
const PIN_SIZE:=104
const TRAVEL:=.40
const DELAYS:=[.06,.08,.0,.02,.04,.0]
const ARMOUR_CENTER:=[Vector3(.6290,4.7208,.2631),Vector3(-.1690,4.6003,.2246),
	Vector3(.5099,5.5188,.2288),Vector3(-.2881,5.3984,.1903),
	Vector3(1.4280,4.8448,.3015),Vector3(1.3073,5.6454,.2671)]

static func _flap(source:Array,i:int,mat:Material,back:Material,pivot:Vector3,axis:Vector3,normal:Vector3)->ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var tex:=PackedVector2Array()
	var tex2:=PackedVector2Array()
	var tangents:=PackedFloat32Array()
	var indices=source[Mesh.ARRAY_INDEX]
	var indexed:bool=indices is PackedInt32Array and not indices.is_empty()
	var front:=ArrayMesh.new()
	for pair in [Vector2i(FACE+FACE_STRIDE*i,FACE_SIZE),Vector2i(8476+PIN_SIZE*i,PIN_SIZE)]:
		for k in range(pair.x*3,(pair.x+pair.y)*3):
			var v:int=indices[k] if indexed else k
			vertices.append(source[Mesh.ARRAY_VERTEX][v])
			if source[Mesh.ARRAY_NORMAL]!=null:normals.append(source[Mesh.ARRAY_NORMAL][v])
			if source[Mesh.ARRAY_COLOR]!=null:colors.append(source[Mesh.ARRAY_COLOR][v])
			if source[Mesh.ARRAY_TEX_UV]!=null:tex.append(source[Mesh.ARRAY_TEX_UV][v])
			if source[Mesh.ARRAY_TEX_UV2]!=null:tex2.append(source[Mesh.ARRAY_TEX_UV2][v])
			if source[Mesh.ARRAY_TANGENT]!=null:
				for t in 4:tangents.append(source[Mesh.ARRAY_TANGENT][v*4+t])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	if not normals.is_empty():arrays[Mesh.ARRAY_NORMAL]=normals
	if not colors.is_empty():arrays[Mesh.ARRAY_COLOR]=colors
	if not tex.is_empty():arrays[Mesh.ARRAY_TEX_UV]=tex
	if not tex2.is_empty():arrays[Mesh.ARRAY_TEX_UV2]=tex2
	if not tangents.is_empty():arrays[Mesh.ARRAY_TANGENT]=tangents
	front.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if mat:front.surface_set_material(0,mat)
	# The original stationary caps have no reverse side. Seal the underside
	# using the same octagonal opening, visible only while the leaf is raised.
	var down:=normal.cross(axis).normalized()
	var center:=pivot+down*.341-normal*.101
	var edge:=[Vector2(-.285,-.345),Vector2(.285,-.345),Vector2(.345,-.285),Vector2(.345,.285),
		Vector2(.285,.345),Vector2(-.285,.345),Vector2(-.345,.285),Vector2(-.345,-.285)]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(-normal)
	for j in 8:
		st.add_vertex(center)
		for p in [edge[j],edge[(j+1)%8]]:
			st.add_vertex(center+axis*p.x+down*p.y)
	st.set_material(back)
	st.commit(front)
	return front

static func _prepare(root:Node3D,side:int)->void:
	var pad:MeshInstance3D
	var parts:Array=RANGES[side]
	for child in root.get_parent().get_children():
		if not child is MeshInstance3D or not child.mesh is ArrayMesh or child.mesh.get_surface_count()!=1:continue
		var mesh:ArrayMesh=child.mesh
		if maxi(mesh.surface_get_array_len(0),mesh.surface_get_array_index_len(0))!=parts[0]*3:continue
		pad=child
		break
	if not pad:return
	var base:ArrayMesh=pad.mesh
	var arrays:=base.surface_get_arrays(0)
	var sign_x:float=-1. if side==0 else 1.
	var axis:=Vector3(.34355,sign_x*.0525,sign_x*.01655).normalized()
	var normal:=Vector3(sign_x*.053,-.035,-.998).normalized()
	var doors:=[]
	for i in 6:
		var pivot:Vector3=ARMOUR_CENTER[i]
		pivot.x*=sign_x
		var leaf:=MeshInstance3D.new()
		leaf.name="R77Door"+str(i)
		leaf.layers=pad.layers
		leaf.cast_shadow=pad.cast_shadow
		leaf.mesh=_flap(arrays,i,pad.get_active_material(0),root.get_meta("paints").frame,pivot,axis,normal)
		pad.add_child(leaf)
		doors.append([leaf,pivot])
	root.set_meta("r77_doors",doors)
	root.set_meta("r77_pad",pad)
	root.set_meta("r77_base",base)
	root.set_meta("r77_axis",axis)

static func _mask(root:Node3D,used:int)->void:
	var side:int=root.get_meta("side")
	var parts:Array=RANGES[side]
	var pad:MeshInstance3D=root.get_meta("r77_pad")
	var base:ArrayMesh=root.get_meta("r77_base")
	var arrays:=base.surface_get_arrays(0)
	var old=arrays[Mesh.ARRAY_INDEX]
	var index:=PackedInt32Array()
	var position:=0
	for i in 8:
		var limit:int=FACE+FACE_STRIDE*i if i<6 else (parts[1][0] if i==6 else parts[0])
		if old is PackedInt32Array and not old.is_empty():
			index.append_array(old.slice(3*position,3*limit))
		else:
			for j in range(3*position,3*limit):index.append(j)
		position=limit+FACE_SIZE if i<6 else parts[1+used][1]
	arrays[Mesh.ARRAY_INDEX]=index
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},base.surface_get_format(0))
	result.surface_set_material(0,base.surface_get_material(0))
	result.resource_name=base.resource_name
	pad.mesh=result
	root.set_meta("r77_spent",used)

static func update(root:Node3D,opened:bool,fired:int)->void:
	var used:=clampi(fired,0,6)
	var target:=1. if opened else 0.
	var current:float=root.get_meta("aperture",0.)
	if current==target and root.get_meta("r77_state",0)==used*2+int(opened):return
	var side:int=root.get_meta("side")
	var fraction:=move_toward(current,target,minf(.08,root.get_physics_process_delta_time())/TRAVEL)
	root.set_meta("r77_state",used*2+int(opened))
	draw_at(root,fraction,used)

static func draw_at(root:Node3D,travel:float,spent:int)->void:
	var fraction:=clampf(travel,0.,1.)
	var used:=clampi(spent,0,6)
	if root.get_meta("r77_last",-1.)==fraction and root.get_meta("r77_last_used",-1)==used:return
	root.set_meta("r77_last",fraction)
	root.set_meta("r77_last_used",used)
	root.set_meta("aperture",fraction)
	var side:int=root.get_meta("side")
	if not root.has_meta("r77_pad") and not root.has_meta("r77_fallback"):
		_prepare(root,side)
		if not root.has_meta("r77_pad"):root.set_meta("r77_fallback",true)
	if root.has_meta("r77_fallback"):
		_fallback(root,fraction>.5,used)
		return
	if root.get_meta("r77_spent",-1)!=used:_mask(root,used)
	var axis:Vector3=root.get_meta("r77_axis")
	var doors:Array=root.get_meta("r77_doors")
	for i in 6:
		var t:=smoothstep(DELAYS[i],.92+DELAYS[i],fraction)
		var pivot:Vector3=doors[i][1]
		var rot:=Basis(axis,deg_to_rad(99.)*t)
		doors[i][0].transform=Transform3D(rot,pivot-rot*pivot)


# Older workshop imports can re-batch the armour. In that case leave the pad
# geometry untouched and only reveal the openings and loaded nose cones.
static func _fallback(root:Node3D,opened:bool,fired:int)->void:
	var side:int=root.get_meta("side")
	for i in CELLS.size():
		var n:="Aperture"+str(i)
		var hole:=root.get_node_or_null(n) as MeshInstance3D
		if not hole:
			if not opened:continue
			hole=MeshInstance3D.new()
			hole.name=n
			var disk:=CylinderMesh.new()
			disk.top_radius=.32
			disk.bottom_radius=.32
			disk.height=.04
			disk.radial_segments=12
			hole.mesh=disk
			hole.material_override=root.get_meta("paints").frame
			root.add_child(hole)
			hole.transform=local_cell(side,i)*Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3.ZERO)
			var tip:=MeshInstance3D.new()
			var nose:=CylinderMesh.new()
			nose.top_radius=.058
			nose.bottom_radius=.20
			nose.height=.23
			nose.radial_segments=12
			tip.mesh=nose
			tip.position.y=.12
			tip.material_override=root.get_meta("paints").round
			hole.add_child(tip)
		hole.visible=opened
		hole.get_child(0).visible=i>=fired

