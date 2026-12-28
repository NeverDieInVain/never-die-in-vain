class_name Set4Reach
extends SkeletonModifier3D
## THE HAND TO THE LIPS (the Developer 2026-11-02: "hand needs positioning around the cigar cigarette etc"): the thing
## stays where it sits in her fingers (Set4Hold's grip); at the top of a sip or a drag (the clip, Sip_R / Drag_R, brings
## the hand up in front of her mouth) the arm reaches the rest of the way so the thing's lip end meets her lips, as the
## old chibi's ChibiSmoke did (two-bone IK to the mouth): the wrist turned so the thing comes to her lips as it should
## (Set4Hold.lip_way: a smoke out and down from them, a drink tipped up to them) and moved by the gap, both weighted by
## how near the clip has brought it, the elbow and shoulder solved for it (the elbow kept on its side). Runs after the
## animation, each frame.

var hold: Set4Hold
var _ua := -1
var _la := -1
var _ha := -1
var _hd := -1
var gap := 0.0  # (the last frame's lip end to lips, skeleton units: the test reads it)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or hold == null or not is_instance_valid(hold) or hold._prop == null:
		return
	if _ua < 0:
		_ua = sk.find_bone("upperarm_r")
		_la = sk.find_bone("lowerarm_r")
		_ha = sk.find_bone("hand_r")
		_hd = sk.find_bone("Head")
	var hand := sk.get_bone_global_pose(_ha)
	var lip_local: Vector3 = hold.grip_sk * hold.lip_end_sk()  # (the lip end in the hand's frame)
	var lip: Vector3 = hand * lip_local
	var hr := sk.get_bone_global_rest(_hd)
	var head := sk.get_bone_global_pose(_hd) * hr.affine_inverse()  # (the head's turn off rest)
	var mouth: Vector3 = head * (hr.origin + hold.lips)
	gap = (mouth - lip).length()
	var w := 1.0 - clampf((gap - hold.near_sk()) / hold.aim_sk(), 0.0, 1.0)
	w = smoothstep(0.0, 1.0, w)
	if w <= 0.0:
		return
	# the wrist turned: the hand to the thing's lip end, that way round
	var want: Vector3 = (head.basis * hold.lip_way()).normalized()
	var now := (hand.basis * (lip_local - hold.grip_sk.origin)).normalized()
	var turn := Quaternion.IDENTITY.slerp(Quaternion(now, want), w)
	var hb := Basis(turn) * hand.basis
	var t := hand.origin.lerp(mouth - hb * lip_local, w)
	hand.basis = hb
	var pa := sk.get_bone_global_pose(_ua).origin
	var pb := sk.get_bone_global_pose(_la).origin
	var pc := hand.origin
	var l1 := pa.distance_to(pb)
	var l2 := pb.distance_to(pc)
	var to := t - pa
	var d := clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var dir := to.normalized()
	var side := (pb - pa) - dir * (pb - pa).dot(dir)  # (the elbow's way off the shoulder-wrist line, kept)
	if side.length() < 0.0001:
		return
	side = side.normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var elbow := pa + dir * l1 * ca + side * l1 * sqrt(1.0 - ca * ca)
	var ga := sk.get_bone_global_pose(_ua)
	var q1 := Quaternion((pb - pa).normalized(), (elbow - pa).normalized())
	sk.set_bone_global_pose(_ua, Transform3D(Basis(q1) * ga.basis, ga.origin))
	var gb := sk.get_bone_global_pose(_la)
	var pc2 := sk.get_bone_global_pose(_ha).origin
	var q2 := Quaternion((pc2 - gb.origin).normalized(), (pa + dir * d - gb.origin).normalized())
	sk.set_bone_global_pose(_la, Transform3D(Basis(q2) * gb.basis, gb.origin))
	var gc := sk.get_bone_global_pose(_ha)
	sk.set_bone_global_pose(_ha, Transform3D(hand.basis, gc.origin))  # (the hand turned as the clip has it)
