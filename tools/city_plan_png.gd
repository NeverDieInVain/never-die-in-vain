extends SceneTree
## THE CITY PLANNER: a plan (data/cities/<id>.json) laid out and checked, its top-down picture written to docs/cities/<id>_plan.png
## (north up). No game, no window: the plan alone (scripts/city_plan.gd).
##
##   godot --headless --path . -s tools/city_plan_png.gd -- --plan=lab_01 [--zone=city_lab] [--px=2]
## (--zone: the plan as that zone builds it, the map's roads that end on its nodes come in as its gates)


func _init() -> void:
	_draw.call_deferred()  # (once the autoloads are up, the planner loaded by path: city_plan.gd's own imports name them)


func _draw() -> void:
	var CP: GDScript = load("res://scripts/city_plan.gd")
	var id := "lab_01"
	var px := 2.0
	var zone := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--plan="):
			id = a.substr(7)
		elif a.begins_with("--zone="):
			zone = a.substr(7)
		elif a.begins_with("--px="):
			px = float(a.substr(5))
	var cp = null
	if zone != "":
		var zd = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zone))
		for f in zd.get("features", []):
			if String(f.get("type", "")) == "city" and String(f.get("plan", "")).ends_with("/%s.json" % id):
				cp = CP.for_feature(f, zd)
	else:
		cp = CP.load_file("res://data/cities/%s.json" % id)
	if cp == null:
		quit(1)
		return
	var out := "res://docs/cities/%s_plan.png" % id
	cp.plan_image(px).save_png(out)
	print("CITYPLAN %s: %d problems, picture %s" % [id, cp.problems.size(), ProjectSettings.globalize_path(out)])
	quit()
