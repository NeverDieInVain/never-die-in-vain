class_name AwardsSalute
extends SkeletonModifier3D
## THE SALUTE on a lobby pilot model (Set4Pilot: the Quaternius UAL rig has no salute clip): the right hand brought to the
## brow over whatever clip is playing, by a two-bone IK in the skeleton's space (axis-agnostic: each arm bone turned
## from where the clip has it to where the salute wants it). Its influence eases it in and out. Used by the award
## ceremony (scripts/awards_ceremony.gd); the procedural chibi has its own (Chibi.drill "salute").

var on := false


static func put_on(ch: Chibi, want: bool) -> void:
	if ch == null:
		return
	var s4 = ch.get("_s4")
	if s4 == null or not is_instance_valid(s4) or s4.get("_sk") == null:
		ch.drill = "salute" if want else ""
		return
	var sk: Skeleton3D = s4._sk
	var m: AwardsSalute = null
	for c in sk.get_children():
		if c is AwardsSalute:
			m = c
	if m == null:
		if not want:
			return
		m = AwardsSalute.new()
		m.influence = 0.0
		sk.add_child(m)
	m.on = want


func _process(dt: float) -> void:
	influence = move_toward(influence, 1.0 if on else 0.0, dt * 3.5)
	active = influence > 0.001


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var ua := sk.find_bone("upperarm_r")
	var la := sk.find_bone("lowerarm_r")
	var hd := sk.find_bone("hand_r")
	var hl := sk.find_bone("upperarm_l")
	var head := sk.find_bone("Head")
	var pel := sk.find_bone("pelvis")
	if ua < 0 or la < 0 or hd < 0 or hl < 0 or head < 0 or pel < 0:
		return
	var pu := sk.get_bone_global_pose(ua)
	var pl := sk.get_bone_global_pose(la)
	var ph := sk.get_bone_global_pose(hd)
	var a := pu.origin.distance_to(pl.origin)
	var b := pl.origin.distance_to(ph.origin)
	var arm := a + b
	var right := (pu.origin - sk.get_bone_global_pose(hl).origin).normalized()
	var up := (sk.get_bone_global_pose(head).origin - sk.get_bone_global_pose(pel).origin).normalized()
	var fwd := up.cross(right).normalized()
	var hpos := sk.get_bone_global_pose(head).origin
	var target := hpos + up * 0.24 * arm + fwd * 0.2 * arm + right * 0.16 * arm  # (the brow, over the right eye)
	var s := pu.origin
	var to := target - s
	var d := clampf(to.length(), absf(a - b) + 0.001, arm * 0.999)
	var dir := to.normalized()
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var pole := right + fwd * 0.35 - up * 0.1  # (the elbow out to the side, a little forward)
	var n := pole - dir * dir.dot(pole)
	n = n.normalized() if n.length() > 0.001 else -up
	var e := s + dir * a * ca + n * a * sqrt(1.0 - ca * ca)
	var hand := s + dir * d
	var q1 := Quaternion((pl.origin - s).normalized(), (e - s).normalized())
	sk.set_bone_global_pose(ua, Transform3D(Basis(q1) * pu.basis, s))
	pl = sk.get_bone_global_pose(la)
	ph = sk.get_bone_global_pose(hd)
	var q2 := Quaternion((ph.origin - pl.origin).normalized(), (hand - pl.origin).normalized())
	sk.set_bone_global_pose(la, Transform3D(Basis(q2) * pl.basis, pl.origin))
