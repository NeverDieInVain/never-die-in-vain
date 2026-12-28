extends SceneTree
## Loads one of these tests once the game's autoloads are up: -s tools/player_scale/run.gd -- --ps-run=<unit | page> --ps-dir=<out>
## Refuses to run unless the game's save folder is inside --ps-dir.

var _up := false


func _process(_dt: float) -> bool:
	if _up:
		return false
	_up = true
	var a := {}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var dir := String(a.get("--ps-dir", "")).replace("\\", "/").to_lower()
	if dir == "" or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(dir):
		print("PSCALE TEST refuses to run on %s" % OS.get_user_data_dir())
		quit(2)
		return true
	var sc: GDScript = load("res://tools/player_scale/%s.gd" % a["--ps-run"])
	if sc == null or not sc.can_instantiate():
		quit(2)
		return true
	var n: Node = sc.new()
	n.name = "PlayerScaleTest"
	n.set("dir", a["--ps-dir"])
	n.set("args", a)
	root.add_child(n)
	return false
