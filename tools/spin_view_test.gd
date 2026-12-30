extends Node
## SWORD SPIN VIEW: how far the cockpit's camera and the hull turn in a 360 slash in jump mode, the option off then on. SPINVIEW lines, PASS / FAIL.
##   godot --headless --audio-driver Dummy --path . res://tools/spin_view_test.tscn -- --debug-scene=destroyer_impact

const SV := preload("res://scripts/spin_view.gd")
var t := 0.0
var run := -1
var last := 0.0
var turned := 0.0
var hull := 0.0
var hull0 := 0.0
var fails := 0
var spun := false


func _ready() -> void:
	process_priority = 90
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _yaw() -> float:
	var z: Vector3 = (get_tree().current_scene.cockpit.feeds[0]["cam"] as Camera3D).global_basis.z
	return atan2(z.x, z.z)


func _process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or Game.sword == null or run > 1:
		return
	t += dt
	var p: PilotMech = Game.player
	if run < 0:
		if t < 3.0 or not p.grounded:
			return
		Game.sword.draw()
		run = 0
		t = -5.0  # (the sword out first)
		return
	if t < 0.0:
		p.set_hover(true)
		SV._on = run
		last = _yaw()
		hull0 = p.yaw
		turned = 0.0
		hull = 0.0
		if t + dt >= 0.0:
			t = 0.0
			spun = Game.sword.ground_spin()
			print("SPINVIEW      %s: the slash %s, in the air %s" % ["on" if run == 1 else "off", spun, not p.grounded])
		return
	var y := _yaw()
	turned += wrapf(y - last, -PI, PI)
	last = y
	hull = maxf(hull, absf(wrapf(p.yaw - hull0, -PI, PI)))
	if t > 3.0:
		var deg := absf(rad_to_deg(turned))
		var ok := spun and (absf(deg - 360.0) < 8.0 if run == 1 else deg < 8.0) and rad_to_deg(hull) < 5.0
		fails += 0 if ok else 1
		print("SPINVIEW %s %s: the view turned %.0f deg, the hull %.0f" % ["ok " if ok else "BAD", "on" if run == 1 else "off", deg, rad_to_deg(hull)])
		run += 1
		t = -2.0
		if run > 1:
			print("SPINVIEW %s" % ("PASS" if fails == 0 else "FAIL"))
			SV._on = -1
			get_tree().quit()
