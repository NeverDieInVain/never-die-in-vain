extends SceneTree
## Prints the pelvis rest height of the animation pack and of each KagariWalk pilot (feet sinking = a hip mismatch).
func _init() -> void:
	var gd := (load("res://scripts/kagari_walk.gd") as GDScript).get_script_constant_map()
	var src: Node = (load(gd["WALK_LIB"]) as PackedScene).instantiate()
	var ps := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("PACK pelvis y %.4f" % ps.get_bone_rest(ps.find_bone("pelvis")).origin.y)
	for p in gd["MODELS"]:
		var s: Node = (load(p) as PackedScene).instantiate()
		var sk := s.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var ball := sk.get_bone_global_rest(sk.find_bone("ball_l")).origin.y
		print("%s pelvis y %.4f ball y %.4f" % [p.get_file(), sk.get_bone_rest(sk.find_bone("pelvis")).origin.y, ball])
	quit()
