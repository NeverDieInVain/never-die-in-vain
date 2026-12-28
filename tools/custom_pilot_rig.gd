extends SceneTree
## Writes data/custom_pilot_rig.json: the lobby pilots' skeleton at rest (bone names, parents, rest transforms in the
## model's frame, off master_bob.glb), which CustomPilots fits players' own characters to without loading a pilot model.
## Run again only if the pilots' skeleton changes:
##   godot --headless --path . -s tools/custom_pilot_rig.gd

func _init() -> void:
	var sc := (load("res://assets/pilots/set4/master_bob.glb") as PackedScene).instantiate()
	var sk := sc.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rows := []
	for i in sk.get_bone_count():
		var g := sk.get_bone_global_rest(i)
		var q := g.basis.get_rotation_quaternion()
		rows.append([String(sk.get_bone_name(i)), sk.get_bone_parent(i), [snappedf(g.origin.x, 1e-5), snappedf(g.origin.y, 1e-5), snappedf(g.origin.z, 1e-5)],
			[snappedf(q.x, 1e-6), snappedf(q.y, 1e-6), snappedf(q.z, 1e-6), snappedf(q.w, 1e-6)]])
	var f := FileAccess.open("res://data/custom_pilot_rig.json", FileAccess.WRITE)
	f.store_string("{\"_doc\": \"tools/custom_pilot_rig.gd: the lobby pilots' skeleton at rest. Each bone: name, parent, global origin, global rotation.\",\n\"bones\": [\n" + ",\n".join(rows.map(func(r): return JSON.stringify(r))) + "\n]}\n")
	f.close()
	print("RIG %d bones" % rows.size())
	sc.free()
	quit()
