extends RefCounted
## Reuse the shoulder mechanism from the Phase 3 body, driven by NDIV's pivots.
var meshes:=[]
func _load():
	if not meshes.is_empty():return
	var b:=FileAccess.get_file_as_bytes("res://xinba/tsf/t94p3/rack.bin")
	var offset:=0
	var pair:=[]
	for name in ["Link","Claw"]:
		if b.size()<offset+4:return
		var count:=b.decode_u32(offset)
		offset+=4
		if count<=0 or count%3!=0 or count>(b.size()-offset)/32:return
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		var floats:=b.slice(offset,offset+32*count).to_float32_array()
		offset+=32*count
		var v:=PackedVector3Array()
		var n:=PackedVector3Array()
		var uv:=PackedVector2Array()
		var base:=count*3
		for k in count:
			var j:=k*3
			v.append(Vector3(floats[j],floats[j+1],floats[j+2]))
			j+=base
			n.append(Vector3(floats[j],floats[j+1],floats[j+2]))
			j=base*2+k*2
			uv.append(Vector2(floats[j],floats[j+1]))
		arrays[Mesh.ARRAY_VERTEX]=v
		arrays[Mesh.ARRAY_NORMAL]=n
		arrays[Mesh.ARRAY_TEX_UV]=uv
		var part:=ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		part.resource_name="P3"+name
		pair.append(part)
	meshes=pair

func attach(d,m,pp,layer:int,inside:=-1):
	if pp.jian!="gun" or not pp.has("slide") or not pp.has("l1"):return
	var side:int=d.outer.find(pp)
	var gun=m.style_state.v3_t87[side] if side>=0 else null
	if side>=0 and is_instance_valid(gun) and gun.get_parent()==pp.slide:
		if not d.has("outer_seats"):d.outer_seats=[null,null]
		d.outer_seats[side]={"gun":gun,"home":gun.position,"offset":gun.basis.z.normalized()*STOCK_TRAVEL,"raised":false}
	_load()
	if meshes.size()!=2:return
	var mat:=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=.62
	mat.metallic=.22
	mat.albedo_color=Color("eef3fa")
	var weapon=gun if inside<0 else d.gear[inside]
	for mesh in pp.base.find_children("*","MeshInstance3D",true,false):
		if weapon and weapon.is_ancestor_of(mesh):continue
		if not d.has("finishes"):d.finishes=[]
		d.finishes.append([mesh,mesh.material_override])
		mesh.material_override=mat
	for j in 2:
		var node:=MeshInstance3D.new()
		node.mesh=meshes[j]
		node.name=node.mesh.resource_name
		node.layers=layer
		node.material_override=mat
		var pivot=pp.l1 if j==0 else pp.slide
		pivot.add_child(node)
		d.sleeves.append(node)

func detach(d):
	for entry in d.get("finishes",[]):
		if is_instance_valid(entry[0]):entry[0].material_override=entry[1]
	if d.has("outer_seats"):
		for seat in d.outer_seats:
			if seat!=null and seat.raised and is_instance_valid(seat.gun):seat.gun.position=seat.home
	for node in d.sleeves:
		if is_instance_valid(node):node.free()

const STOCK_TRAVEL:=1.06

func _swing(base:Node3D,sg:float,inner:bool,u:float):
	var lift:=smoothstep(.08,.42,u)
	var turn:=smoothstep(.12,.44,u)
	var crest:=smoothstep(.2,.38,u)*(1.-smoothstep(.49,.69,u))
	var x:=lerpf(1.81 if inner else 3.29,1.38 if inner else 2.86,lift)
	var y:=lerpf(5.41,6.08,lift)+.32*crest
	var z:=lerpf(3.71,2.84,lift)
	base.position=Vector3(x*sg,y,z)
	base.basis=Basis(Vector3.BACK,deg_to_rad(15.)*sg*(1.-turn))*Basis(Vector3.RIGHT,deg_to_rad(-23.)*(1.-turn))

func _span(rails,start:Vector3,base:Node3D):
	if rails==null:return
	var axis:=base.position-start
	var length:=axis.length()
	var cover:=minf(length*.74,.87+length*.29)
	var elbow:=start+axis*(cover/length)
	for j in 2:
		var rail=rails[j]
		rail.visible=base.visible
		if not rail.visible:continue
		var from:Vector3=start if j==0 else elbow
		var to:Vector3=elbow if j==0 else base.position
		var rotation:=Basis.looking_at(to-from,Vector3.UP)
		rail.transform=Transform3D(rotation.scaled_local(Vector3(1.,1.,from.distance_to(to)+.25)),(from+to)*.5)

func local_progress(_d,u:float)->float:
	return u

func fit(d,i:int,u:float):
	var pp=d.outer[i]
	var sg:float=-1. if i==0 else 1.
	var root:=Vector3(.9382*sg,4.2446,2.27)
	var pin=d.parts[i]
	var inner:bool=is_instance_valid(d.gear[i]) and is_instance_valid(pin.get("base"))
	var paired:bool=pp.jian=="gun" and is_instance_valid(pp.base)
	if inner:
		_swing(pin.base,sg,true,u)
		if u<=.70:_span(d.braces[i],root,pin.base)
	if not is_instance_valid(pp.base):return
	if paired:
		_swing(pp.base,sg,false,u)
		if d.has("outer_seats"):
			var seat=d.outer_seats[i]
			if seat!=null and is_instance_valid(seat.gun):
				if u<.33:
					seat.gun.position=seat.home+seat.offset*(1.-smoothstep(.03,.33,u))
					seat.raised=true
				elif seat.raised:
					seat.gun.position=seat.home
					seat.raised=false
	else:
		pp.base.basis=Basis(Vector3.BACK,deg_to_rad(8.)*sg)*Basis(Vector3.RIGHT,deg_to_rad(-20.))
		pp.base.position=d.mounts[i]+Vector3(.58*sg,.47,1.12)
	_span(d.beams[i],pin.base.position if inner and paired else root,pp.base)

# Offset the complete articulated mount. fit() restores the fold path each
# frame. Slide inboard only after the barrels have cleared the helmet.
func align(d,i:int,u:float,t:Node3D):
	if u<=.70:return
	var sg:float=-1. if i==0 else 1.
	var seat=d.outer_seats[i] if d.has("outer_seats") else null
	# Empty or sword on the outer slot: use the stock overhead gun seat.
	var target:=Vector3(1.2239*sg,7.05685,.5892)
	var frame:Node3D=d.anchor
	if seat!=null and is_instance_valid(seat.gun):
		target=frame.to_local(seat.gun.global_position)
		target.x/=3.
	var base:Node3D=d.parts[i].base
	base.position+=(target-frame.to_local(t.global_position))*smoothstep(.70,.99,u)
	_span(d.braces[i],Vector3(.9382*sg,4.2446,2.27),base)
