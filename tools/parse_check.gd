extends SceneTree
## Parse-check scripts headless: loads each path given after `--` and reports whether it compiled.
##   "$G" --headless --path . -s tools/parse_check.gd -- scripts/lounge.gd scripts/lounge_core.gd
## Prints "PARSE OK <path>" or "PARSE FAIL <path>"; the engine prints the parse error itself.
## Ends with "PARSE SUMMARY ok=N fail=M" and exit code 1 on any failure.

func _initialize() -> void:
	var ok := 0
	var bad := 0
	for a in OS.get_cmdline_user_args():
		var p: String = a if a.begins_with("res://") else "res://" + a
		var s = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		if s is GDScript and (s as GDScript).can_instantiate():
			ok += 1
			print("PARSE OK ", p)
		else:
			bad += 1
			print("PARSE FAIL ", p)
	print("PARSE SUMMARY ok=%d fail=%d" % [ok, bad])
	quit(1 if bad > 0 else 0)
