extends RefCounted
## Local to each foot, in metres. The bell ends 0.50 m inside the sole.
## Keep a short narrow throat in that recess. The foot node owns the
## transform, including NOE pitch and bank. No thrust or fuel is applied.
const PORT := Vector3(0., -1.935055, 0.)
const NAMES := [^"M78FootJetL", ^"M78FootJetR"]

static func display(factory, m, on: bool) -> void:
	on = on and not m.units_dead and not m.hide_units and not m.no_units
	if m.feet.size() != 2: return
	var plume := 5.2
	if on:
		for main in m.flames:
			if is_instance_valid(main) and main.visible and main.mesh is CylinderMesh:
				plume = maxf(plume, main.mesh.height * main.basis.y.length() * .58)
		plume = minf(10.0, plume)
	for i in 2:
		var foot: Node3D = m.feet[i]
		if not is_instance_valid(foot): continue
		var jet := foot.get_node_or_null(NAMES[i]) as MeshInstance3D
		if not on:
			if jet and jet.visible: jet.hide()
			continue
		if not jet:
			jet = factory._make(m)
			jet.reparent(foot, false)
			jet.name = String(NAMES[i])
			jet.transform = Transform3D(Basis(Vector3.RIGHT * .77, Vector3.DOWN, Vector3.FORWARD * 2.48), PORT)
			jet.custom_aabb = AABB(Vector3(-1.5,-.2,-1.5),Vector3(3.,11.,3.))
			jet.material_override.set_shader_parameter("intensity",.83)
			jet.material_override.set_shader_parameter("plume_width",.31)
			jet.material_override.set_shader_parameter("duct_m",.52)
		if not jet.visible: jet.show()
		if absf(float(jet.get_meta(&"m78_length", 0.)) - plume) >= .025:
			jet.set_meta(&"m78_length", plume)
			jet.material_override.set_shader_parameter("length_m", plume)

