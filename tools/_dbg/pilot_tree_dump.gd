extends SceneTree
## Prints each KagariWalk pilot's node tree (skeletons, meshes and their skin paths): why a pilot doesn't animate.
func _init() -> void:
	for p in (load("res://scripts/kagari_walk.gd") as GDScript).get_script_constant_map()["MODELS"]:
		print("== ", p)
		var s: Node = (load(p) as PackedScene).instantiate()
		for n in s.find_children("*", "", true, false):
			if n is Skeleton3D or n is MeshInstance3D or n is AnimationPlayer:
				var extra := ""
				if n is MeshInstance3D:
					extra = " skel=%s" % str(n.skeleton)
				if n is Skeleton3D:
					extra = " bones=%d" % n.get_bone_count()
				print("  ", s.get_path_to(n), " ", n.get_class(), extra)
	quit()
