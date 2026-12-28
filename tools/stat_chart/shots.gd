extends Node
## The hangar's PERFORMANCE chart (scripts/stat_chart.gd): its figures checked, and with --shots=<folder> photographed.
##   godot --headless --path . res://tools/stat_chart/shots.tscn -- --aero=off
##   godot --path . --resolution 1280x720 --audio-driver Dummy res://tools/stat_chart/shots.tscn -- --shots=<folder> [--machines=f4,test_tsf] [--name=<suffix>] [--extra=<more machines in the list>]
## "test_tsf" is a made-up machine registered for the run only. Prints "STAT CHART: PASS | FAIL" last.
const TEST := {"id": "test_tsf", "name": "TEST TSF", "base": "f4", "hidden": true, "armour": {"torso": 105, "back": 77, "l_arm": 80, "r_arm": 80, "l_leg": 80, "r_leg": 80},
	"move": {"run_speed": 1.2, "hover_speed": 1.2, "hover_top": 1.2, "noe_speed": 1.3, "noe_accel": 1.25, "hover_accel": 1.2, "turn": 1.3, "noe_turn": 1.3,
		"noe_carve": 1.4, "roll_rate": 1.4, "jink": 1.3, "hop": 1.3, "dash": 1.2, "burn": 1.4}}
const StatChart := preload("res://scripts/stat_chart.gd")
var fails := 0


func _ok(what: String, cond: bool, more := "") -> void:
	print("STAT CHART %s: %s  %s" % ["PASS" if cond else "FAIL", what, more])
	fails += 0 if cond else 1


func _arg(k: String, d := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)  # (a headless window is 64 x 64)
	var why := TsfCustom.register(TEST)
	_ok("the test machine registers", why == "", why)
	var one := PackedFloat32Array([1, 1, 1, 1, 1, 1])
	for id: String in ["f4", "f15", "t94", "a10k", "test_tsf"]:
		var v := StatChart.values(id)
		print("STAT CHART %s: %s" % [id, Array(v).map(func(x): return "%.3f" % x)])
		if id in ["f4", "f15", "t94"] and TsfStats.standard(id) and not Game.aero_trial:
			_ok(id + " is the standard", v == one)
	for i in int(_arg("extra", "0")):  # (a long MACHINE list, as with many mods: the chart goes beside the column)
		TsfCustom.register({"id": "extra_%d" % i, "name": "EXTRA %d" % i, "base": "f4"})
	var ed := LoadoutEditor.new(Livery.normalize(Livery.DEFAULT), 4)
	var was := MechModel.style_default
	MechModel.style_default = "f4"
	add_child(ed)
	var draws := [0]
	ed._chart.draw.connect(func(): draws[0] += 1)
	await get_tree().create_timer(1.0).timeout
	var n: int = draws[0]
	await get_tree().create_timer(1.0).timeout
	_ok("it isn't redrawn while nothing changes", draws[0] == n, "%d" % n)
	var out := _arg("shots")
	for id: String in _arg("machines", "f4,test_tsf").split(","):
		MechModel.style_default = id
		ed._built = {}
		ed.set_liv(ed.liv)
		await get_tree().create_timer(1.5).timeout
		_ok(id + ": the pick's figures are on it", ed._chart.visible and ed._chart.vals == StatChart.values(id))
		var c := Rect2(ed._chart.position, ed._chart.size)
		_ok(id + ": clear of the column, on the page", Rect2(Vector2.ZERO, ed._root.size).encloses(c) and not Rect2(ed._left.position, ed._left.get_combined_minimum_size()).intersects(c), str(c))
		if out != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("hangar_%s%s.png" % [id, _arg("name")]))
	ed._show_tab("paint")
	_ok("LOADOUT only", not ed._chart.visible)
	MechModel.style_default = was
	TsfCustom.unregister("test_tsf")
	print("STAT CHART: %s" % ("PASS" if fails == 0 else "FAIL"))
	get_tree().quit(0 if fails == 0 else 1)
