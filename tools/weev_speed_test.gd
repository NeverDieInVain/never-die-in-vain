extends SceneTree
## The W.E.E.V. against Tank-class BETA: holding W it keeps pace with them, and boost outruns the fastest of them.
##   godot --headless --audio-driver Dummy --path . -s tools/weev_speed_test.gd

var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		bad += 1


func _run() -> void:
	var Sc = load("res://scripts/evac_scooter.gd")
	var kinds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/beta_kinds.json"))
	var tank := 0.0
	for key in kinds:
		if kinds[key] is Dictionary and kinds[key].has("tank"):
			tank = float(kinds[key]["tank"]["speed"])
	var fastest := tank * 1.08 * 1.08 * 1.12  # (Swarm._apply_traits: the size of its stride, a fresh one, a spearhead's)
	print("Tank-class %.0f km/h, the fastest of them %.0f; W.E.E.V. %.0f, boost %.0f" % [tank * 3.6, fastest * 3.6, Sc.CRUISE * 3.6, Sc.BOOST * 3.6])
	_check("the Tank-class's speed was read", tank > 0.0)
	_check("W alone keeps pace with a Tank-class", Sc.CRUISE >= tank)
	_check("boost outruns the fastest", Sc.BOOST > fastest)
	# a full boost from cruising, by the scooter's own numbers: how much further than an ordinary Tank-class it gets
	var v: float = Sc.CRUISE
	var charge := 1.0
	var gain := 0.0
	while charge > 0.0:
		v = move_toward(v, Sc.BOOST, 22.0 / 60.0)
		charge -= 0.32 / 60.0
		gain += (v - tank) / 60.0
	print("a full boost gains %.0f m on an ordinary Tank-class" % gain)
	_check("a full boost opens 30 m or more", gain >= 30.0)
	print("WEEV SPEED TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad else 0)
