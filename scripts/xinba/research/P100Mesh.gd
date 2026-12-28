extends RefCounted
## Project100. All transforms and offsets below are local to the shoulder pad.
## Six empty launch tubes detach together, with their open doors. The mounting
## rails, drum, small missile grid and shoulder armour stay on the machine.
const R77=preload("res://scripts/xinba/research/R77.gd")

# 31 / shoulder rack. Model has 4 x 16 real squares. Use one opening in
# each successive pair of rows for 32 launch positions, mirrored across X.
const FIRST:=Vector3(-.41171909,1.85151249,-2.55994990)
const ACROSS:=Vector3(.178228,.024270,.0086876)
const BACK:=Vector3(-.00848964,.00554142,.15868525)

static func cell(side:int,i:int)->Vector3:
	var ii:=clampi(i,0,31)
	var at:=FIRST+ACROSS*(ii%4)+BACK*((ii>>2)*2)
	if side==0:at.x=-at.x
	return at

static func normal(side:int)->Vector3:
	var up:=BACK.cross(ACROSS).normalized()
	if side==0:up.x=-up.x
	return up

# Ranges [first,end) in the unmasked 12706-triangle rigid shoulder.
# Traced against source group 28. Leave its bolts, braces and slides on
# the drum. Omit the six movable front plates and all six loaded rounds.
const RETAINED:=[Vector2i(0,520),Vector2i(1000,1852),Vector2i(3100,3144),
	Vector2i(3768,4574),Vector2i(7694,8476),Vector2i(12688,12706)]
const EMPTY:=[Vector2i(520,1000),Vector2i(1852,3100),Vector2i(3144,3768),
	Vector2i(4574,4700),Vector2i(4878,5220),Vector2i(5398,5740),
	Vector2i(5918,6260),Vector2i(6438,6780),Vector2i(6958,7300),Vector2i(7478,7694)]
const OLD:="p100_attached_pad"

static func _mesh(base:ArrayMesh,source:Array,ranges:Array)->ArrayMesh:
	var arrays:=source.duplicate()
	var old=source[Mesh.ARRAY_INDEX]
	if old is PackedInt32Array and not old.is_empty():
		var indices:=PackedInt32Array()
		for r in ranges:indices.append_array(old.slice(r.x*3,r.y*3))
		arrays[Mesh.ARRAY_INDEX]=indices
	else:
		# For the stock rigid mesh copy only active triangles, retaining the
		# vertex paint, normals, UVs and any tangents in their original order.
		for channel in Mesh.ARRAY_INDEX:
			var data=source[channel]
			if data==null or data.is_empty():continue
			var stride:=int(data.size()/12706)
			var keep=data.slice(0,0)
			for r in ranges:keep.append_array(data.slice(r.x*stride,r.y*stride))
			arrays[channel]=keep
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},base.surface_get_format(0))
	mesh.surface_set_material(0,base.surface_get_material(0))
	mesh.resource_name=base.resource_name
	return mesh

static func _root(pad:MeshInstance3D)->Node3D:
	if not is_instance_valid(pad.get_parent()):return null
	for root in pad.get_parent().get_children():
		if root is Node3D and root.has_meta("r77_base") and root.get_meta("r77_pad",null)==pad:
			return root
	return null

static func jettison(pad:MeshInstance3D)->MeshInstance3D:
	if not is_instance_valid(pad) or pad.has_meta(OLD):return null
	var root:=_root(pad)
	if not root:return null
	var base:=root.get_meta("r77_base") as ArrayMesh
	if not base or base.get_surface_count()!=1:return null
	if maxi(base.surface_get_array_len(0),base.surface_get_array_index_len(0))!=12706*3:return null
	var leaves:Array=root.get_meta("r77_doors",[])
	if leaves.size()!=6:return null
	for d in leaves:
		if not is_instance_valid(d[0]):return null
	var source:=base.surface_get_arrays(0)
	var box:=MeshInstance3D.new()
	box.name="EmptyR77_"+str(root.get_meta("side"))
	box.mesh=_mesh(base,source,EMPTY)
	box.layers=pad.layers
	box.cast_shadow=pad.cast_shadow
	box.material_override=pad.material_override
	box.material_overlay=pad.material_overlay
	box.set_surface_override_material(0,pad.get_surface_override_material(0))
	for d in leaves:
		var original:MeshInstance3D=d[0]
		var door:=MeshInstance3D.new()
		door.mesh=original.mesh
		door.name=original.name
		door.layers=original.layers
		door.cast_shadow=original.cast_shadow
		door.transform=original.transform
		box.add_child(door)
		original.hide()
	pad.set_meta(OLD,pad.mesh)
	pad.mesh=_mesh(base,source,RETAINED)
	return box

static func reset(pad:MeshInstance3D)->void:
	if not is_instance_valid(pad) or not pad.has_meta(OLD):return
	var root:=_root(pad)
	pad.mesh=pad.get_meta(OLD)
	pad.remove_meta(OLD)
	if root:
		for d in root.get_meta("r77_doors",[]):
			if is_instance_valid(d[0]):d[0].show()
		root.remove_meta("r77_last")
		root.remove_meta("r77_spent")
		R77.draw_at(root,0.,0)

