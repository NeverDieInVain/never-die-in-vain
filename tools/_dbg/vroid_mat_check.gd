extends SceneTree
## Prints each VRoid material's transparency and diffuse mode after import (checks tools/vroid_post_import.gd ran).
func _init() -> void:
	var s: Node = (load("res://assets/pilots/vroid/ponytail_rigged.glb") as PackedScene).instantiate()
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		var me: Mesh = mi.mesh
		for i in me.get_surface_count():
			var m := me.surface_get_material(i) as StandardMaterial3D
			print(m.resource_name.substr(4, 20), " tr=", m.transparency, " diff=", m.diffuse_mode)
	quit()
