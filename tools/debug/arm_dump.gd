extends Node3D
## Prints a machine's arm joints standing armed (shoulder, elbow, wrist / grip, rifle) in the model's frame, for checking holds.
##   godot --path . --headless res://tools/debug/arm_dump.tscn -- <style>
var m: MechModel
var frames := 0


func _ready() -> void:
	var st := "f4"
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			st = a
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, st)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)


func _process(_d: float) -> void:
	frames += 1
	if frames == 60:
		var inv := m.global_transform.affine_inverse()
		for i in 2:
			var sh := inv * m.arms[i].global_position
			var el := inv * m.forearms[i].global_position
			var gr := inv * (m.forearms[i].global_transform * Vector3(0, -float((m.rig["grip"] as Vector3).length()), 0))
			print("ARMDUMP ", m.style, " side ", i, " shoulder ", sh, " elbow ", el, " grip ", gr, " upper dir ", (el - sh).normalized(), " fore dir ", (gr - el).normalized())
		get_tree().quit()
