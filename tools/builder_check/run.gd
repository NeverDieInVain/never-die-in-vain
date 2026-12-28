extends SceneTree
## Loads one of these tests once the game's autoloads are up: -s tools/builder_check/run.gd -- --bc-run=<make | lobby> --bc-dir=<out>
## Refuses to run unless the game's save folder is inside --bc-dir.

var _up := false


func _process(_dt: float) -> bool:
	if _up:
		return false
	_up = true
	var a := {}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var dir := String(a.get("--bc-dir", "")).replace("\\", "/").to_lower()
	if dir == "" or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(dir):
		print("BCHECK refuses to run on %s" % OS.get_user_data_dir())
		quit(2)
		return true
	var sc: GDScript = load("res://tools/builder_check/%s.gd" % a["--bc-run"])
	if sc == null or not sc.can_instantiate():
		quit(2)
		return true
	var n: Node = sc.new()
	n.name = "BuilderCheck"
	n.set("dir", a["--bc-dir"])
	n.set("args", a)
	root.add_child(n)
	return false
