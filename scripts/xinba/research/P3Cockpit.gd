extends RefCounted
## A cockpit-only view of the live auxiliary guns and high mounts. No second
## weapon controller, aiming state, fired signal or tracer origin.
const RIG := ^"Phase3Cockpit"

class InnerView extends Node3D:
	# 0.7.10 mounts the AUX gun at a different grip from the FP pylon.
	# Both already use scale .62. Translate the grip, not the weapon mesh.
	const GRIP_SHIFT := Vector3(0, -1.602, -1.953) - Vector3(0, .6138, -.8308)
	var actor
	var weapons
	var guns := [null, null]
	var sources := [null, null]
	var bodies := [null, null]
	var racks := [{}, {}]
	var lay := [Vector2.ZERO, Vector2.ZERO]
	var previous_sweep
	var previous_forward
	var stamp := -1

	func clear_slot(i:int) -> void:
		if is_instance_valid(guns[i]):
			guns[i].free()
		guns[i] = null
		sources[i] = null
		bodies[i] = null
		racks[i] = {}
		lay[i] = Vector2.ZERO

	# Sample the open linkage once per donor. Its exterior fold runs on
	# another clock; replaying it on the FP rail would fold the braces twice.
	func sync_rack(i:int, gun:Node3D, rig:Dictionary, carriage:Transform3D) -> void:
		var ref = rig.gear[i] if rig.has("gear") else null
		var rack:Dictionary = racks[i]
		if not rack.is_empty() and (not is_instance_valid(ref) or not is_instance_valid(rack.ref) or rack.ref != ref):
			if is_instance_valid(rack.root):
				rack.root.free()
			rack.clear()
		if not is_instance_valid(ref) or not ref.is_inside_tree() or ref.is_queued_for_deletion():
			return
		if rack.is_empty():
			if actor.pintles_deployed() < .999:
				return
			var base = rig.parts[i].base
			if not is_instance_valid(base) or not base.is_inside_tree():
				return
			var to_grip:Transform3D = ref.global_transform.affine_inverse()
			var root := Node3D.new()
			root.name = "HighMount"
			gun.add_child(root)
			var links:Array = base.find_children("*", "MeshInstance3D", true, false)
			# The long braces bridge to the external torso. Only the short
			# linkage belongs on the cockpit rail, which has no torso anchor.
			for src in links:
				if not is_instance_valid(src) or ref.is_ancestor_of(src) or src.mesh == null:
					continue
				var part := MeshInstance3D.new()
				if not src.name.begins_with("@"):
					part.name = src.name
				part.mesh = src.mesh
				part.material_override = src.material_override
				part.layers = 2
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				part.visible = src.visible
				part.transform = to_grip * src.global_transform
				root.add_child(part)
			rack.ref = ref
			rack.root = root
		# Share the gun's lifetime and visibility, never its tracking rotation.
		rack.root.transform = gun.transform.affine_inverse() * carriage

	func bind_gun(i:int, source:Node3D) -> void:
		clear_slot(i)
		# Duplicate only the gun subtree. Do not copy scripts or signals.
		var copy := source.duplicate(0) as Node3D
		copy.name = "InnerLeft" if i == 0 else "InnerRight"
		var body := copy.get_node_or_null(^"gun") as Node3D
		if is_instance_valid(body):
			# Do not inherit the exterior linkage's animated offset.
			body.transform = Transform3D.IDENTITY
			for part in body.get_children():
				if part is Node3D:
					part.position += GRIP_SHIFT
			for key in ["muzzle", "muzzle2"]:
				if copy.has_meta(key) and copy.get_meta(key) is Vector3:
					copy.set_meta(key, copy.get_meta(key) + GRIP_SHIFT)
		# The native shot already emits effects. The exterior flash quad
		# has no cockpit animator and appears as an opaque square here.
		var flash := copy.get_node_or_null(^"gun/barrel/flash") as Node3D
		if is_instance_valid(flash):
			flash.hide()
		for mesh in copy.find_children("*", "GeometryInstance3D", true, false):
			mesh.layers = 2
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(copy)
		guns[i] = copy
		sources[i] = source
		bodies[i] = body

	func outer_gun(fp, i:int) -> Node3D:
		var mounts:Array = actor.style_state.get("v3_pint", [])
		if i >= mounts.size() or mounts[i].get("jian") != "gun" or i >= fp.pintles.size():
			return null
		var yoke = fp.pintles[i].get("yoke")
		if not is_instance_valid(yoke):
			return null
		var peer := yoke.get_node_or_null(^"pylon_t87") as Node3D
		return peer if is_instance_valid(peer) and peer.is_visible_in_tree() else null

	# The outer AUTO mount can travel off screen or be absent altogether.
	# Keep one local overhead rail per AUX slot throughout deployment.
	func rail(i:int, progress:float) -> Transform3D:
		var grip := Vector3(-1.90 if i == 0 else 1.90, 3.666, -5.435)
		grip.z += 6.8 * (1.0 - smoothstep(.42, 1.0, progress))
		var fold := lerpf(45.0, 1.5, smoothstep(0.0, .55, progress))
		return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(fold)) * Basis(Vector3.BACK, PI), grip)

	func aim(fp, i:int, arm:Dictionary, tracking:bool, dt:float) -> Basis:
		var want := Vector2.ZERO
		var pivot = arm.get("pitch_n")
		if tracking and is_instance_valid(pivot) and pivot.is_inside_tree():
			# Same overhead viewing limits and damping as the native FP guns.
			# The live AUX pivot is read only and still fires over its full arc.
			var d:Vector3 = (fp.global_basis.orthonormalized().inverse() * -pivot.global_basis.z).normalized()
			want.x = clampf(atan2(-d.x, -d.z), deg_to_rad(-18.0), deg_to_rad(18.0))
			want.y = clampf(asin(clampf(d.y, -1.0, 1.0)), deg_to_rad(-20.0), deg_to_rad(20.0))
		var angle:Vector2 = (lay[i] as Vector2).lerp(want, 1.0 - exp(-11.0 * dt))
		lay[i] = angle
		return Basis(Vector3.UP, angle.x) * Basis(Vector3.RIGHT, angle.y)

	func _process(dt:float) -> void:
		var fp = get_parent()
		if not is_instance_valid(actor) or not is_instance_valid(weapons) or actor.style_id() != "t94p3" or Engine.get_process_frames() - stamp > 1:
			if previous_sweep != null:
				fp._sweep_over = previous_sweep
			if previous_forward != null:
				fp._sweep_fwd = previous_forward
			hide()
			queue_free()
			return
		var aux = weapons.get("aux")
		# A refit replaces the model before AuxPylons.make binds its live
		# arms. Identity is safe to check even if the old nodes are freed.
		if actor.is_queued_for_deletion() or not is_instance_valid(aux) or not is_same(aux.arms, actor.style_state.get("aux")):
			hide()
			for i in 2:
				if is_instance_valid(guns[i]):
					clear_slot(i)
			return
		visible = not actor.is_visible_in_tree() and fp.is_visible_in_tree()
		if not visible:
			return
		var mask := 0
		var rig:Dictionary = actor.get_meta(&"_xb_high_rack", {})
		for j in aux.arms.size():
			var arm:Dictionary = aux.arms[j]
			var i:int = arm.side
			if i not in [0, 1] or arm.get("kind", "none") in ["none", "bare", "empty"]:
				continue
			# Validate the untyped reference before any Node3D conversion.
			var source = arm.get("yoke")
			if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion():
				continue
			var base = arm.get("base")
			if not is_instance_valid(base) or not base.is_inside_tree() or not actor.is_ancestor_of(source):
				continue
			mask |= 1 << i
			if not is_instance_valid(sources[i]) or sources[i] != source or not is_instance_valid(guns[i]):
				bind_gun(i, source)
			var gun:Node3D = guns[i]
			var progress:float = arm.get("k", 0.0)
			gun.visible = progress > .001 and source.visible and base.visible
			if not gun.visible:
				lay[i] = Vector2.ZERO
				continue
			var carriage := rail(i, progress)
			var tracking:bool = progress >= .99 and weapons.pintle_auto and j < aux.tgt.size() and not aux.tgt[j].is_empty()
			gun.transform = Transform3D(aim(fp, i, arm, tracking, dt) * carriage.basis, carriage.origin)
			sync_rack(i, gun, rig, carriage)
			if is_instance_valid(bodies[i]):
				var peer := outer_gun(fp, i)
				var slide := peer.get_node_or_null(^"gun") as Node3D if is_instance_valid(peer) else null
				bodies[i].transform = slide.transform if is_instance_valid(slide) else Transform3D.IDENTITY
		for i in 2:
			if (mask & (1 << i)) == 0 and is_instance_valid(guns[i]):
				clear_slot(i)
		visible = (is_instance_valid(guns[0]) and guns[0].visible) or (is_instance_valid(guns[1]) and guns[1].visible)

func update(sc, m, w) -> void:
	var fp = sc.get("fp_arms")
	if not is_instance_valid(fp) or not is_instance_valid(m) or not is_instance_valid(w):
		return
	var view := fp.get_node_or_null(RIG) as InnerView
	if not is_instance_valid(view):
		view = InnerView.new()
		view.name = "Phase3Cockpit"
		view.process_priority = 997
		view.hide()
		view.previous_sweep = fp.get("_sweep_over")
		view.previous_forward = fp.get("_sweep_fwd")
		fp.add_child(view)
	elif not is_instance_valid(view.actor) or view.actor != m or view.weapons != w:
		view.hide()
		for i in 2:
			view.clear_slot(i)
	if view.previous_sweep != null:
		fp._sweep_over = true
	if view.previous_forward != null:
		fp._sweep_fwd = false
	view.actor = m
	view.weapons = w
	view.stamp = Engine.get_process_frames()
