extends SceneTree
## TIME OF DAY (scripts/weather.gd, custom missions' "time_of_day"): -s tools/time_of_day/run.gd -- --tod-dir=<out> [--tod-run=unit | lobby] [--tod-shots=<dir>]
## Refuses to run unless the game's save folder is inside --tod-dir. <out>/old_weather.gd: the weather.gd to compare with (test.sh writes HEAD's).

var _up := false


func _process(_dt: float) -> bool:
	if _up:
		return false
	_up = true
	var a := {}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var dir := String(a.get("--tod-dir", "")).replace("\\", "/").to_lower()
	if dir == "" or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(dir):
		print("TOD TEST refuses to run on %s" % OS.get_user_data_dir())
		quit(2)
		return true
	print("TOD saves: ", OS.get_user_data_dir())
	var n: Node = load("res://tools/time_of_day/%s.gd" % a.get("--tod-run", "unit")).new()
	n.name = "TodTest"
	n.set("args", a)
	root.add_child(n)
	return false
