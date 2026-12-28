extends SceneTree
## Prints the node trees, skeletons and animation track paths of the Quaternius packs (do the rigs match?).
## godot --headless --script res://tools/quaternius/probe.gd

func _init() -> void:
	for p in ["res://assets/quaternius/ubc/characters/Superhero_Female_FullBody.gltf", "res://assets/quaternius/ual2/UAL2.glb"]:
		var n: Node = (load(p) as PackedScene).instantiate()
		print("== ", p)
		_tree(n, 0)
		for s: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
			var names := []
			for i in mini(s.get_bone_count(), 12):
				names.append(s.get_bone_name(i))
			print("skeleton ", n.get_path_to(s), " bones ", s.get_bone_count(), ": ", names)
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			var list := ap.get_animation_list()
			print("anims ", list.size(), ": ", list)
			var a := ap.get_animation(list[1])
			print("tracks of ", list[1], ": ", a.track_get_path(0), " | ", a.track_get_path(1))
	quit()


func _tree(n: Node, d: int) -> void:
	if d < 4:
		print("  ".repeat(d), n.name, " (", n.get_class(), ")")
		for c in n.get_children():
			_tree(c, d + 1)
