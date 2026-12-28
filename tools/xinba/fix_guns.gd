extends SceneTree
## XINBA'S MOD, BUILT IN: his guns' converted scenes look for their texture at the pack's own path (res://assets/mods/...). This
## saves each again with the texture where import_mod.py put it (res://xinba/assets/mods/...). Run once after an import:
##   python -I tools/xinba/scene_check.py xinba     (must say ok first)
##   godot --headless --path . -s tools/xinba/fix_guns.gd -- --xinba-fix

const TOP := "res://xinba/assets/mods"


func _init() -> void:
	var bad := 0
	for pack in DirAccess.get_directories_at(TOP):
		var at := TOP.path_join(pack)
		var tex: Array = []
		for f in DirAccess.get_files_at(at):
			if f.get_extension() in ["png", "webp"]:
				var t = load(at.path_join(f))
				if t is Texture2D:
					t.take_over_path("res://assets/mods/%s/%s.png" % [pack, f.get_basename()])  # (where the scene looks)
					tex.append([t, at.path_join(f)])
				else:
					print("FIXGUNS FAIL %s: no texture" % at.path_join(f))
					bad += 1
		for f in DirAccess.get_files_at(at):
			if f.get_extension() != "scn":
				continue
			var p := at.path_join(f)
			var s = ResourceLoader.load(p, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
			for t: Array in tex:
				t[0].take_over_path(t[1])
			var err := ResourceSaver.save(s, p, ResourceSaver.FLAG_COMPRESS) if s is PackedScene else ERR_CANT_OPEN
			print("FIXGUNS %s %s  needs %s" % ["ok" if err == OK else "FAIL", p, ResourceLoader.get_dependencies(p)])
			bad += int(err != OK)
	print("FIXGUNS %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(1 if bad else 0)
