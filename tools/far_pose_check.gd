extends Node3D
## THE FAR POSE (scripts/far_pose.gd) against the full one: two machines of each style moved alike, one posed each way; and a third with the crude pose a far machine gets now
## (what the far pose has to beat).
## Per move: us a pose, how far the joints are apart (m, mean / worst, the gait's phase included), the gun's bore apart (deg).
##   godot --path . --headless --audio-driver Dummy res://tools/far_pose_check.tscn -- [style ...]

const DT := 1.0 / 15.0  # (about how often a machine that far is posed)
## name: velocity (right, up, forward), stance, throttle, grounded, aim (pitch, yaw), arms up
const MOVES := [
	["stand", Vector3.ZERO, 0.0, 0.3, true, Vector2(0.05, 0.4), 1.0],
	["walk", Vector3(0, 0, 10), 0.0, 0.35, true, Vector2(0.0, -0.3), 1.0],
	["walk diagonal", Vector3(7, 0, 7), 0.0, 0.35, true, Vector2.ZERO, 1.0],
	["run", Vector3(0, 0, 25), 0.0, 0.42, true, Vector2.ZERO, 1.0],
	["run right", Vector3(25, 0, 0), 0.0, 0.42, true, Vector2.ZERO, 1.0],
	["run back", Vector3(0, 0, -22), 0.0, 0.42, true, Vector2.ZERO, 1.0],
	["hover", Vector3.ZERO, 0.0, 0.5, false, Vector2(-0.3, 0.2), 1.0],
	["climb", Vector3(0, 15, 0), 0.0, 0.6, false, Vector2(-0.3, 0.0), 1.0],
	["jump fwd", Vector3(0, 0, 60), 0.0, 0.6, false, Vector2(-0.1, 0.0), 1.0],
	["glide", Vector3(0, 0, 90), 1.0, 0.75, false, Vector2.ZERO, 0.0],
	["glide aiming", Vector3(0, 0, 90), 1.0, 0.75, false, Vector2(-0.2, 0.5), 1.0],
]


func _ready() -> void:
	var styles := OS.get_cmdline_user_args()
	styles = PackedStringArray(Array(styles).filter(func(a: String) -> bool: return not a.begins_with("--")))
	if styles.is_empty():
		styles = PackedStringArray(["f4", "k89", "f15"])
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	for st in styles:
		var ms: Array[MechModel] = []
		for k in 3:
			var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, st)
			m.anim_lod = false
			add_child(m)
			m.set_process(false)
			ms.append(m)
		ms[1]._anim_px = 50.0
		var tab := FarPose.table_for(ms[1])
		print("FARCHECK %s table %s %s: %d joints, %.0f ms, cycles (m) %s" % [st, "ok" if tab.ok else "NONE", tab.why, tab.joints, tab.ms, str(tab.cycle_m)])
		if not tab.ok:
			continue
		for mv: Array in MOVES:
			_run(st, ms, mv)
		for m in ms:
			m.queue_free()
	get_tree().quit()


func _run(st: String, ms: Array[MechModel], mv: Array) -> void:
	var v: Vector3 = mv[1]
	var us := [0, 0, 0]
	var n := 0
	var far := 0
	var sum := 0.0
	var worst := 0.0
	var bore := 0.0
	var tr: Array = [[], [], []]
	for i in 75:
		for k in 3:
			var m := ms[k]
			m._crude = k == 2
			m._plain = k == 2
			m.stance = mv[2]
			m.throttle = mv[3]
			m.grounded = mv[4]
			m.aim = mv[5]
			m.arms_up = mv[6]
			m.thrust_dir = Vector3(0, 0.37, 0)
			m.position += Vector3(v.x, v.y, -v.z) * DT
			if m.grounded:
				m.stride += Vector2(v.x, v.z).length() * DT / 7.0
			var t0 := Time.get_ticks_usec()
			var f := k == 1 and FarPose.run(m, DT)
			if not f:
				m._pose(DT)
			if i >= 45:
				us[k] += Time.get_ticks_usec() - t0
				far += 1 if f else 0
				tr[k].append(_joints(m))
		if i >= 45:
			n += 1
			bore = maxf(bore, rad_to_deg((-ms[0].rifles[0].global_basis.z).angle_to(-ms[1].rifles[0].global_basis.z)))
	# the gaits may be at different points of the stride: each far pose against the nearest full one of the run
	for b: PackedVector3Array in tr[1]:
		var least := INF
		var lw := 0.0
		for a: PackedVector3Array in tr[0]:
			var s := 0.0
			var w := 0.0
			for j in a.size():
				var d := a[j].distance_to(b[j])
				s += d
				w = maxf(w, d)
			if s < least:
				least = s
				lw = w
		sum += least / b.size()
		worst = maxf(worst, lw)
	print("FARCHECK %-4s %-14s full %4.0f  crude now %4.0f  far %4.0f us (%d of %d far)  joints apart %.2f m mean, %.2f worst  bore %.1f deg" % [st, mv[0],
		float(us[0]) / n, float(us[2]) / n, float(us[1]) / n, far, n, sum / n, worst, bore])


func _joints(m: MechModel) -> PackedVector3Array:
	var inv := m.global_transform.affine_inverse()
	var a := PackedVector3Array()
	for l: Array in [[m.hips, m.torso, m.head], m.shins, m.feet, m.forearms, m.rifles, m.units]:
		for nd: Node3D in l:
			a.append(inv * nd.global_position)
	for i in 2:
		a.append(inv * m.rifles[i].to_global(m._rifle_muzzle[i]))
	return a
