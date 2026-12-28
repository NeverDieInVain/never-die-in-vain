@tool
extends EditorScenePostImport
## The import script of the pilots' .glb files (tools/pilot_tex.py sets it): each material's pictures swapped for the one
## shared, compressed copy with the same bytes (assets/pilots/set4/shared/<md5's first 12>_<name>). None there: its own.

const SHARED := "res://assets/pilots/set4/shared"

static var _by := {}


func _post_import(scene: Node) -> Object:
	_by = {}
	for f in DirAccess.get_files_at(SHARED):
		if not f.ends_with(".import"):
			_by[f.left(12)] = SHARED + "/" + f
	var done := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			for m in [mi.mesh.surface_get_material(s), mi.get_surface_override_material(s)]:
				if m is BaseMaterial3D and not done.has(m):
					done[m] = true
					for t in BaseMaterial3D.TEXTURE_MAX:
						var was: Texture2D = (m as BaseMaterial3D).get_texture(t)
						if was == null or not FileAccess.file_exists(was.resource_path):
							continue
						var to: String = _by.get(FileAccess.get_md5(was.resource_path).left(12), "")
						if to == "" or to == was.resource_path:
							continue
						var now := load(to) as Texture2D
						if now != null:
							(m as BaseMaterial3D).set_texture(t, now)
						else:
							push_error("PILOT TEX: %s won't load for %s" % [to, get_source_file()])
	return scene
