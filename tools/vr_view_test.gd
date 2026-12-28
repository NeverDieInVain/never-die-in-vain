extends Node
## VR WITH NO HEADSET: what's really drawn in the cockpit room and in front of the machine's own sensor. VRVIEW lines.
##   godot --headless --audio-driver Dummy --path . res://tools/vr_view_test.tscn -- --vr-dry --debug-scene=<id> [--gfx=cklayout:classic] [--vv-at=4,8] [--vv-gear] [--vv-pintles]
## At each --vv-at second: the HUD's sheet shown (is_visible_in_tree), the rig's other parts, whatever is within 1.2 m of the eyes, and flat
## things left on the window (2D over a headset's picture is drawn in one eye). --vv-gear: also every first-person piece in the headset's view.

var _at: Array = [4.0]
var _bad := 0
var _done := false


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vv-at="):
			_at = Array(a.substr(8).split_floats(","))


func _go() -> void:
	var t := get_tree()
	t.root.add_child((get_script() as GDScript).new())
	t.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _process(_dt: float) -> void:
	var r := VrRig.me
	if get_tree().current_scene == self or r == null or not is_instance_valid(r) or not r.worn:
		return
	var m := get_tree().current_scene
	if r._t > 0.5 and m.chase and m.player.alive:  # (a scene that starts outside: into the seat)
		m._toggle_chase()
	if "--vv-pintles" in OS.get_cmdline_user_args() and r._t > 1.0:
		m.weapons.use_pintles = true
	if "--vv-crush" in OS.get_cmdline_user_args() and r._t > 1.5 and CockpitDeath.inst.kind == "" and m.player.alive and not _done:
		_done = true
		CockpitDeath.inst.crush("grappler")
		m.last_resort._death_t = CockpitDeath.CRUSH_T
		m.last_resort._death_cause = "CRUSHED"
	if "--vv-reset" in OS.get_cmdline_user_args() and not m.player.alive and _at.size() == 1:  # (a sim's fresh machine: the room back)
		m.player.alive = true
		m.last_resort.reset()
	if r._t < float(_at[0]):
		return
	_look(m, r)
	_at.pop_front()
	if _at.is_empty():
		print("VRVIEW %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
		get_tree().quit(1 if _bad > 0 else 0)


func _look(m: Node, r: VrRig) -> void:
	var ck := r.cockpit
	var cd := CockpitDeath.inst
	print("VRVIEW at %.1f: lore %s alive %s inside %s standing %s screens %s death '%s' black %.2f" % [r._t, ck.lore, m.player.alive, r.inside, r.menu.standing, ck.screens, cd.kind, cd._black_t])
	var ok := r._sheet.is_visible_in_tree()
	_bad += 0 if ok else 1
	print("VRVIEW %s sheet %s, hud on it %s, dots %s %s, bars %s, %.2f x %.2f m at %.2f m" % ["ok " if ok else "BAD", ok, m.hud.is_visible_in_tree(),
		r._dots[0].is_visible_in_tree(), r._dots[1].is_visible_in_tree(), r._bars.map(func(b): return b.is_visible_in_tree()),
		(r._sheet.mesh as QuadMesh).size.x, (r._sheet.mesh as QuadMesh).size.y, r._sheet.global_position.distance_to(r.cam.global_position)])
	# the room: how near the eyes anything drawn comes
	var eye := r.cam.global_position
	var near := []
	for mi: MeshInstance3D in ck.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or r.is_ancestor_of(mi):
			continue
		var d := _dist(mi, eye)
		if d < 1.2:
			near.append([d, String(ck.get_path_to(mi)).left(60)])
	near.sort_custom(func(a, b): return a[0] < b[0])
	print("VRVIEW room: %d drawn within 1.2 m of the eyes, nearest %s" % [near.size(), near.slice(0, 5)])
	if cd._black_t < 0.0 and m.player.alive and r.inside and near.is_empty():
		_bad += 1
		print("VRVIEW BAD no cockpit round the seat")
	if cd._black_t >= 0.0 and not near.is_empty():
		_bad += 1
		print("VRVIEW BAD the wreck is still drawn round the eyes behind the black")
	# flat things on the window itself
	for ci: CanvasItem in get_tree().root.find_children("*", "CanvasItem", true, false):
		if not ci.is_visible_in_tree() or ci.get_viewport() != get_tree().root or ci.get_parent() is CanvasItem:
			continue
		var l := ci.get_canvas_layer_node()
		if l == null or l.custom_viewport == null or l.custom_viewport == get_tree().root:
			print("VRVIEW on the window: %s (%s)" % [ci.get_path(), ci.get_class()])
	if "--vv-gear" in OS.get_cmdline_user_args():
		_gear(m, ck)


func _dist(mi: MeshInstance3D, eye: Vector3) -> float:
	var g := mi.global_transform
	var p := g.affine_inverse() * eye
	var bx := mi.mesh.get_aabb()
	return (g * p.clamp(bx.position, bx.end)).distance_to(eye)


## Every piece the main sensor draws of our own machine: where (the hull's axes, m from the eye), and how much of it a level headset sees that the monitor doesn't.
func _gear(m: Node, ck: Cockpit) -> void:
	var inv := Transform3D(ck._vr_world, ck.eye_mount).affine_inverse()
	var roots := [m.fp_arms, m.player_model]
	if is_instance_valid(m.get("_fp_ghost")):
		roots.append(m._fp_ghost)
	for root: Node3D in roots:
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.is_visible_in_tree() or not (mi.layers & m.sensor_cam.cull_mask):
				continue
			var g := inv * mi.global_transform
			var vr := 0
			var flat := 0
			var n := 0
			var zn := INF
			for s in mi.mesh.get_surface_count():
				var vs: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for i in range(0, vs.size(), maxi(vs.size() / 1500, 1)):
					var q := g * vs[i]
					n += 1
					if q.z > -0.5:
						continue
					var a := Vector2(absf(q.x), absf(q.y)) / -q.z
					if a.x < VrRig.SEE_TAN.x and a.y < VrRig.SEE_TAN.y:
						vr += 1
						zn = minf(zn, -q.z)
						if a.x < 1.07 and a.y < 0.6:
							flat += 1
			if vr > 0:
				var c := g * mi.mesh.get_aabb().get_center()
				print("VRVIEW gear %-60s at %s: %d%% in the headset, %d%% on a monitor, nearest %.1f m  %s" % [String(root.get_path_to(mi)).right(60), c.snappedf(0.1), 100 * vr / n, 100 * flat / n, zn, mi.mesh.resource_path.get_file()])
