extends Node
## THE FAR POSE's jump units turn with the thrust as the full pose's do (2026-12-30: a table's glide had them 25 deg too steep pushing ahead).
## FARUNITS PASS / FAIL. Headless: godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/far_pose_units_test.tscn

const TOL := 4.0  # degrees


func _ready() -> void:
	var fails := 0
	for st: String in ["t94", "k89", "f4", "f15"]:
		var ms: Array = []
		for k in 2:
			var m := MechModel.new(Color.WHITE, Color.WHITE, false, {}, 4, st)
			add_child(m)
			m.set_process(false)
			m.auto_pose = false
			ms.append(m)
		FarPose.table_for(ms[1])
		var out := ""
		for c: Array in [["glide fwd", 1.0, Vector3(0, 0.25, -1), 0.8, false], ["glide coast", 1.0, Vector3.ZERO, 0.2, false], ["glide side", 1.0, Vector3(0.7, 0.3, -0.3), 0.8, false], ["glide back", 1.0, Vector3(0, 0.3, 0.09), 0.8, false], ["hover", 0.0, Vector3(0, 0.37, 0), 0.5, false], ["hover fwd", 0.0, Vector3(0, 0.37, -0.6), 0.7, false], ["hover side", 0.0, Vector3(0.7, 0.37, 0), 0.7, false], ["stand", 0.0, Vector3.ZERO, 0.0, true]]:
			for k in 2:
				var m: MechModel = ms[k]
				m.stance = c[1]
				m.thrust_dir = c[2]
				m.throttle = c[3]
				m.grounded = c[4]
				m._anim_px = 50.0
				for i in 120:
					if k == 0 or not FarPose.run(m, 1.0 / 30.0):
						m._pose(1.0 / 30.0)
			var w := 0.0
			for i in 2:
				w = maxf(w, rad_to_deg((ms[0].hips.basis * ms[0].units[i].basis).get_rotation_quaternion().angle_to((ms[1].hips.basis * ms[1].units[i].basis).get_rotation_quaternion())))
			var far: bool = ms[1]._fp != null and ms[1]._fp.on
			if not far or w > TOL:
				fails += 1
			out += "%s %.0f%s  " % [c[0], w, "" if far else "(full)"]
		print("FARUNITS %s apart, deg: %s" % [st, out])
	print("FARUNITS %s" % ("PASS" if fails == 0 else "FAIL: %d" % fails))
	get_tree().quit(mini(fails, 1))
