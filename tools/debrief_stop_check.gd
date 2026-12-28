extends SceneTree
## What still runs behind the debrief? Plays a mission to its debrief, then lists every node with a script whose own
## per-frame loop is still going once the simulation has stopped (main_debrief.gd, _stopped_tick), and what the log says.
##   "$G" --headless --audio-driver Dummy --path . -s tools/debrief_stop_check.gd -- --mission=seawall --kia=me@12
## Add --watch=S: how long to watch after the stop (default 20 s).

var _t := -1.0
var _watch := 20.0
var _was := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--watch="):
			_watch = float(a.get_slice("=", 1))
	change_scene_to_file("res://menu.tscn")


func _process(dt: float) -> bool:
	var m := current_scene
	if m == null or not bool(m.get("world_stopped") if m.get("world_stopped") != null else false):
		return false
	if _t < 0.0:
		_t = 0.0
		print("STOPCHECK the simulation has stopped: watching %.0f s" % _watch)
		_was = _state()
	_t += dt
	if _t < _watch:
		return false
	var by := {}
	_list(root, by)
	var ks := by.keys()
	ks.sort()
	for k in ks:
		print("STOPCHECK still running: %-34s x%d   %s" % [k, by[k][0], by[k][1]])
	var now := _state()
	for k in now:
		print("STOPCHECK %-27s at the stop %s, %.0f s later %s%s" % [k, _was.get(k), _watch, now[k], "" if str(now[k]) == str(_was.get(k)) else "   <- MOVED"])
	print("STOPCHECK done")
	quit()
	return true


func _list(n: Node, by: Dictionary) -> void:
	var s := n.get_script() as Script
	if s != null and n.can_process() and ((n.is_processing() and n.has_method("_process")) or (n.is_physics_processing() and n.has_method("_physics_process"))):
		var k := s.resource_path.get_file()
		if not by.has(k):
			by[k] = [0, str(n.get_path()).left(110)]
		by[k][0] += 1
	for c in n.get_children():
		_list(c, by)


## The battle's own clocks and counts.
func _state() -> Dictionary:
	var out := {}
	_find(root, out)
	return out


func _find(n: Node, out: Dictionary) -> void:
	var s := n.get_script() as Script
	if s != null:
		match s.resource_path.get_file():
			"seawall_site.gd":
				out["site clock"] = snappedf(float(n.get("_clock")), 0.1)
			"seawall_towers.gd":
				out["towers dish"] = snappedf(float(n.get("_dish_a")), 0.01)
			"bombardment.gd":
				var k := "fleet far" if bool(n.get("far")) else "fleet"
				out[k + " clock"] = snappedf(float(n.get("clock")), 0.1)
				out[k + " shells fired"] = int(n.get("shots"))
				out[k + " shells landed"] = int(n.get("landed"))
			"fleet_damage.gd":
				out["fleet damage clock"] = snappedf(float(n.get("_clock")), 0.1)
			"fort_class.gd":
				var fp: Vector3 = n.get("pos")
				out["Fort-class clocks, summed"] = snappedf(float(out.get("Fort-class clocks, summed", 0.0)) + float(n.get("t")), 0.1)
				out["Fort-class places, summed"] = snappedf(float(out.get("Fort-class places, summed", 0.0)) + fp.x + fp.z, 0.1)
			"heavy_laser.gd":
				out["Heavy Laser clocks, summed"] = snappedf(float(out.get("Heavy Laser clocks, summed", 0.0)) + float(n.get("t")), 0.1)
	for c in n.get_children():
		_find(c, out)
