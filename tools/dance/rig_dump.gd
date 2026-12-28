extends Node
## Dumps a TSF's joint chain (MechModel hips/torso/head/arms/forearms/hands/legs + their Node3D children) with rest
## transforms, after the model has settled idle. godot --headless --path . res://tools/dance/rig_dump.tscn -- <style>
var m: MechModel
var f := 0
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var st := a[0] if a.size() > 0 else "f4"
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, st)
	m.anim_lod = false
	add_child(m)
	m.set_unarmed(true)
func _show(ind: String, n: Node3D) -> void:
	print("%s%-28s pos=%s rot=%s gpos=%s" % [ind, n.name, n.position.snapped(Vector3.ONE * 0.01), n.rotation_degrees.snapped(Vector3.ONE * 0.1), n.global_position.snapped(Vector3.ONE * 0.01)])
func _walk(n: Node, ind: String, depth: int) -> void:
	for c in n.get_children():
		if c is Node3D and not (c is GeometryInstance3D) and not (c is Light3D):
			_show(ind, c)
			if depth < 8:
				_walk(c, ind + "  ", depth + 1)
func _process(_d: float) -> void:
	f += 1
	if f < 30:
		return
	print("STYLE ", m.style, " hip_h ", m._hip_h, " thigh ", m._thigh, " shin ", m._shin, " hips.y ", m.hips.position.y)
	for i in m.feet.size(): print("FOOT ", i, " local ", m.to_local(m.feet[i].global_position), " shin ", m.shins[i].position, " foot ", m.feet[i].position, " parent ", m.feet[i].get_parent() == m.shins[i])
	for i in m.feet.size():
		var lo := INF
		for c in m.feet[i].find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var ab := mi.global_transform * mi.get_aabb()
			lo = minf(lo, ab.position.y)
		print("SOLE ", i, " lowest mesh y ", lo)
	get_tree().quit()
	return
	var named := {"hips": m.hips, "torso": m.torso, "head": m.head}
	for i in m.arms.size(): named["arm%d" % i] = m.arms[i]
	for i in m.forearms.size(): named["fore%d" % i] = m.forearms[i]
	for i in m.hands.size(): named["hand%d" % i] = m.hands[i]
	for i in m.legs.size(): named["leg%d" % i] = m.legs[i]
	for k in named:
		var n: Node3D = named[k]
		print("VAR ", k, " -> ", m.get_path_to(n) if n else "null")
	print("TREE")
	_walk(m, "", 0)
	get_tree().quit()
