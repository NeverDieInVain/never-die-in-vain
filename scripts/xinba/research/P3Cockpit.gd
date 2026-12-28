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

	# The articulated donor is hidden with the pilot's exterior. Only mirror
	# its geometry, in the same local grip frame as the cockpit weapon.
	func sync_rack(i:int, gun:Node3D, rig:Dictionary) -> void:
		var ref:Node3D = rig.gear[i] if rig.has("gear") else null
		var rack:Dictionary = racks[i]
		if not rack.is_empty() and (not is_instance_valid(ref) or rack.ref != ref):
			rack.root.free()
			rack.clear()
		if not is_instance_valid(ref) or not ref.is_inside_tree():
			return
		if rack.is_empty():
			var base:Node3D = rig.parts[i].base
			var root := Node3D.new()
			root.name = "HighMount"
			gun.add_child(root)
			var parts := []
			var links := base.find_children("*", "MeshInstance3D", true, false)
			links.append_array(rig.braces[i])
			for src in links:
				if ref.is_ancestor_of(src) or src.mesh == null:
					continue
				var part := MeshInstance3D.new()
				if not src.name.begins_with("@"):
					part.name = src.name
				part.mesh = src.mesh
				part.material_override = src.material_override
				part.layers = 2
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(part)
				parts.append([src, part])
			rack.ref = ref
			rack.root = root
			rack.parts = parts
		var to_grip := ref.global_transform.affine_inverse()
		for pair in rack.parts:
			var src:MeshInstance3D = pair[0]
			var part:MeshInstance3D = pair[1]
			part.visible = src.visible
			part.transform = to_grip * src.global_transform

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

	func pose(fp, i:int, source:Node3D, peer:Node3D, progress:float, tracking:bool) -> Transform3D:
		var inv:Transform3D = fp.global_transform.affine_inverse()
		# Follow the first-person carriage through walk, aim and recoil. Using
		# the torso as a second parent here doubles the walking oscillation.
		var seat := Transform3D(Basis(Vector3.BACK, PI), Vector3(-1.90 if i == 0 else 1.90, 3.666, -5.435))
		if is_instance_valid(peer):
			seat = inv * peer.global_transform
			seat.origin.x /= 3.0
			if not tracking or progress < .99:
				return seat
		# Each AUTO arm can track a different target. Preserve the seat's
		# roll convention on a level gun, including an empty outer slot.
		# Read the native pitch joint before the exterior yoke's grip transform.
		var raw:Transform3D = inv * source.get_parent().global_transform
		seat.basis = raw.basis.orthonormalized() * Basis(Vector3.BACK, PI)
		var sweep := smoothstep(.42, .99, progress)
		if sweep >= 1.0:
			return seat
		var tip:Vector3 = source.get_meta("muzzle", Vector3.ZERO)
		var folded := raw
		folded.basis = raw.basis.scaled(Vector3.ONE * .69)
		folded.origin = raw * tip - folded.basis * (tip + GRIP_SHIFT)
		return folded.interpolate_with(seat, sweep)

	func _process(_dt:float) -> void:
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
		visible = is_instance_valid(aux) and not actor.is_visible_in_tree() and fp.is_visible_in_tree()
		if not visible:
			return
		var mask := 0
		var rig:Dictionary = actor.get_meta(&"_xb_high_rack", {})
		for j in aux.arms.size():
			var arm:Dictionary = aux.arms[j]
			var i:int = arm.side
			if i not in [0, 1] or arm.get("kind", "none") in ["none", "bare", "empty"]:
				continue
			var source := arm.get("yoke") as Node3D
			if not is_instance_valid(source) or not source.is_inside_tree():
				continue
			mask |= 1 << i
			if sources[i] != source or not is_instance_valid(guns[i]):
				bind_gun(i, source)
			var gun:Node3D = guns[i]
			var peer := outer_gun(fp, i)
			var progress:float = actor.pintles_deployed() if is_instance_valid(peer) else arm.get("k", 0.0)
			gun.visible = progress > .001 and source.visible and arm.base.visible
			if not gun.visible:
				continue
			var tracking:bool = weapons.pintle_auto and j < aux.tgt.size() and not aux.tgt[j].is_empty()
			gun.transform = pose(fp, i, source, peer, progress, tracking)
			sync_rack(i, gun, rig)
			if is_instance_valid(bodies[i]):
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
		view.previous_sweep = fp.get("_sweep_over")
		view.previous_forward = fp.get("_sweep_fwd")
		fp.add_child(view)
	if view.previous_sweep != null:
		fp._sweep_over = true
	if view.previous_forward != null:
		fp._sweep_fwd = false
	view.actor = m
	view.weapons = w
	view.stamp = Engine.get_process_frames()
