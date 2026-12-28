@tool
extends EditorScenePostImport
## Import script for VRoid pilots (2026-10-28, the Developer: "why is everything from vroid so blurry and jagged"):
## set as import_script/path in a VRoid .glb's .import. Touches only VRoid's own materials (named N00_...), so a
## hardsuit body in the same file keeps its look.
##   - toon diffuse, no specular: the crisp anime shading VRoid's MToon had (the plain PBR read mushy)
##   - hair, lashes, brows, eyeline: alpha DEPTH PRE-PASS (solid core writes depth, soft edges blend over it), so the
##     strands sort right and their edges are smooth with no MSAA (the game runs none)
##   - mouth and iris: alpha scissor; eye highlights: plain blend, unshaded; the rest solid or cut-out as exported
##   - anisotropic filtering: the face and hair stay sharp at the iso camera's slant


func _post_import(scene: Node) -> Object:
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as StandardMaterial3D
			if m != null and m.resource_name.begins_with("N00_"):
				_vroid(m)
	return scene


func _vroid(m: StandardMaterial3D) -> void:
	var n := m.resource_name
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if "EyeHighlight" in n:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	elif ["HAIR", "Eyelash", "FaceBrow", "Eyeline"].any(func(k): return k in n):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	elif "FaceMouth" in n or "EyeIris" in n:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	# (the rest keeps the glTF's choice: solid, or a cut-out where its texture has holes, e.g. a frayed hem)
