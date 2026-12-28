extends RefCounted
## The two extra ACTV nozzles are slots in the torso, separate from the
## rotating jump units. Keep the plume fixtures in the animated local frame.
const PORTS := [
	[Vector3(-1.05000000,1.94000000,5.05000000),Vector3(0.00000000,-0.39073113,0.92050485)],
	[Vector3(1.05000000,1.94000000,5.05000000),Vector3(0.00000000,-0.39073113,0.92050485)]
]
const PAIR := &"XinbaActvJets"

static func active(p)->bool:
	return p.alive and p.phase=="mech" and p.noe and not p.haf and not p.grounded and not p.overheated and p.propellant>0. and not p.units_cut and not p.jump_lost

static func display(factory,m,on:bool)->void:
	var pair=m.torso.get_node_or_null(NodePath(PAIR))
	on=on and not m.units_dead and not m.hide_units and not m.no_units
	if not on:
		if pair:pair.hide()
		return
	if not pair:
		pair=Node3D.new()
		pair.name=PAIR
		m.torso.add_child(pair)
		for i in 2:
			var jet:MeshInstance3D=factory._make(m)
			jet.reparent(pair,false)
			jet.name="Left" if i==0 else "Right"
			var axis:Vector3=PORTS[i][1].normalized()
			var tall:=Vector3.UP.slide(axis).normalized()
			var narrow:=tall.cross(axis).normalized()
			# CenterJet shader forms a 1.06 x .329 m elliptical throat.
			jet.transform=Transform3D(Basis(tall*0.973962,axis,narrow*2.559088),PORTS[i][0]-axis*.06)
			jet.custom_aabb=AABB(Vector3(-2,-.5,-2),Vector3(4,21,4))
			jet.material_override.set_shader_parameter("plume_width",.33)
			jet.material_override.set_shader_parameter("intensity",.76)
			jet.material_override.set_shader_parameter("duct_m",1.69)
	pair.show()
	var length_m:=8.
	for flame in m.flames:
		if is_instance_valid(flame) and flame.visible and flame.mesh is CylinderMesh:
			length_m=maxf(length_m,flame.mesh.height*flame.basis.y.length()*.78)
	for jet in pair.get_children():
		jet.material_override.set_shader_parameter("length_m",minf(17.,length_m))

