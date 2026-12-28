extends Node3D
## The game's own TSFs written out for Blender (tools/blender/carry_poses.py): each joint a node named as the Pose Lab names it,
## at rest (no turns), its meshes under it. godot --headless --path . res://tools/support_carry/rig_dump.tscn -- <out dir> [style ...]

var _f := 0
var _m := {}


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	for st in (a.slice(1) if a.size() > 1 else PackedStringArray(["f4", "k89", "f15", "t94"])):
		var liv := Livery.normalize(Livery.DEFAULT)
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, st)
		m.grounded = false
		m.stance = 1.0
		m.anim_lod = false
		add_child(m)
		_m[st] = m


func _process(_dt: float) -> void:
	_f += 1
	if _f < 5:
		return
	for st in _m:
		var m: MechModel = _m[st]
		m.set_process(false)
		m._pose(0.016)
		var n := PoseOffsets.nodes(m)
		for k in ["hips", "torso", "head", "arml", "armr", "forel", "forer", "thighl", "thighr", "shinl", "shinr", "footl", "footr", "unitl", "unitr", "padl", "padr"]:
			if n.get(k) != null:
				(n[k] as Node3D).rotation = Vector3.ZERO
				(n[k] as Node3D).name = "J_" + k
		var root := Node3D.new()
		root.name = "tsf_" + st
		_copy(m, root)
		var doc := GLTFDocument.new()
		var s := GLTFState.new()
		var err := doc.append_from_scene(root, s)
		if err == OK:
			err = doc.write_to_filesystem(s, "%s/%s.glb" % [OS.get_cmdline_user_args()[0], st])
		print("RIGDUMP %s %d thigh %.2f shin %.2f arm %s elbow %s grip %s" % [st, err, m._thigh, m._shin, m.rig["arm"], m.rig["elbow"], m._grip])
	get_tree().quit()


func _copy(a: Node, to: Node3D) -> void:
	for c in a.get_children():
		if not c is Node3D or (c is VisualInstance3D and not c is MeshInstance3D) or not (c as Node3D).visible:
			continue
		var n: Node3D
		if c is MeshInstance3D:
			if c.mesh == null or c.mesh.get_surface_count() == 0:
				continue
			n = MeshInstance3D.new()
			n.mesh = c.mesh
		else:
			n = Node3D.new()
		n.name = c.name
		n.transform = c.transform
		to.add_child(n)
		_copy(c, n)
