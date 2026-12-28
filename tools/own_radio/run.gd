extends SceneTree
## Loads one of these tests once the game's autoloads are up: -s tools/own_radio/run.gd -- --or-run=<unit | lobby | page> --or-dir=<out>
## Refuses to run unless the game's save folder is inside --or-dir.

var _up := false


func _process(_dt: float) -> bool:
	if _up:
		return false
	_up = true
	var a := {}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var dir := String(a.get("--or-dir", "")).replace("\\", "/").to_lower()
	if dir == "" or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(dir):
		print("OWNRADIO TEST refuses to run on %s" % OS.get_user_data_dir())
		quit(2)
		return true
	var n: Node = load("res://tools/own_radio/%s.gd" % a["--or-run"]).new()
	n.name = "OwnRadioTest"
	n.set("dir", a["--or-dir"])
	n.set("args", a)
	root.add_child(n)
	return false
