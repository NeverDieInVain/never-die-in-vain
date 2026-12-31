extends SceneTree
## Parse-check scripts headless: loads each path given after `--` and reports whether it compiled.
##   "$G" --headless --path . -s tools/parse_check.gd -- scripts/lounge.gd scripts/lounge_core.gd
##   "$G" --headless --path . -s tools/parse_check.gd -- scripts/       (a folder: every script under it)
## Prints "PARSE OK <path>" or "PARSE FAIL <path>"; the engine prints the parse error itself.
## Ends with "PARSE SUMMARY ok=N fail=M" and exit code 1 on any failure, or if there was nothing to check.

func _initialize() -> void:
	var paths := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		var p: String = a if a.begins_with("res://") else "res://" + a
		if p.ends_with("/"):
			_add_scripts(p, paths)
		else:
			paths.append(p)
	var ok := 0
	var bad := 0
	for p in paths:
		var s = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		if s is GDScript and (s as GDScript).can_instantiate():
			ok += 1
			print("PARSE OK ", p)
		else:
			bad += 1
			print("PARSE FAIL ", p)
	print("PARSE SUMMARY ok=%d fail=%d" % [ok, bad])
	quit(1 if bad > 0 or ok == 0 else 0)


func _add_scripts(folder: String, paths: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(folder):
		if f.ends_with(".gd"):
			paths.append(folder + f)
	for d in DirAccess.get_directories_at(folder):
		_add_scripts(folder + d + "/", paths)
