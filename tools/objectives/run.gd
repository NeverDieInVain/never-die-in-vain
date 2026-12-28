extends SceneTree
## Loads one of these tests once the game's autoloads are up: -s tools/objectives/run.gd -- --ob-run=<unit | page | hud> --ob-dir=<out>
## Refuses to run unless the game's save folder is inside --ob-dir.

var _up := false


func _process(_dt: float) -> bool:
	if _up:
		return false
	_up = true
	var a := {}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var dir := String(a.get("--ob-dir", "")).replace("\\", "/").to_lower()
	if dir == "" or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(dir):
		print("OBJECTIVES TEST refuses to run on %s" % OS.get_user_data_dir())
		quit(2)
		return true
	var sc: GDScript = load("res://tools/objectives/%s.gd" % a["--ob-run"])
	if sc == null or not sc.can_instantiate():
		quit(2)
		return true
	var n: Node = sc.new()
	n.name = "ObjectivesTest"
	n.set("dir", a["--ob-dir"])
	n.set("args", a)
	root.add_child(n)
	return false
