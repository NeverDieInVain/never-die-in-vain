class_name DanceClip
## Full-body dance clips on a TSF (the Developer 2026-12-08: "record a scene of four TSFs (two F15 two F4) in all different
## liveries dancing in a hive map", off Mixamo dances: tools/blender/mixamo_dance_keys.py -> assets/anim/dance/<name>.json).
## Each key holds every bone's world turn from its T-pose; here that turn goes onto the TSF's own T-pose (its arms out
## sideways, the rest straight) and is broken back down into the joints' local turns (hips, torso, head, arm, forearm, hand,
## thigh, shin, foot). The hips travel as the dancer's did, in leg lengths; the lower foot is kept at the dancer's lower
## ankle height, so the machine stands on the ground whatever its proportions. The cutscenes use it (CutsceneStage
## "dance" segments) and the RADIO WHEEL's DANCE (TsfDance): the machine's own pose is replaced, then its followers (pauldrons, hip guards, knee guards) re-posed.

const DIR := "res://assets/anim/dance/%s.json"
const ROLES := ["hips", "chest", "head", "arm_l", "fore_l", "hand_l", "arm_r", "fore_r", "hand_r",
	"thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
## Each bone's T-pose on the TSF (model frame): its arms out sideways (they hang along -y at rest), palms down.
static var TPOSE := {
	"arm_l": Basis(Vector3.BACK, -PI / 2.0), "fore_l": Basis(Vector3.BACK, -PI / 2.0), "hand_l": Basis(Vector3.BACK, -PI / 2.0),
	"arm_r": Basis(Vector3.BACK, PI / 2.0), "fore_r": Basis(Vector3.BACK, PI / 2.0), "hand_r": Basis(Vector3.BACK, PI / 2.0)}

static var _clips := {}
static var _soles := {}  # (style -> DanceClip._sole)


static func clip(name: String) -> Dictionary:
	if not _clips.has(name):
		var f := FileAccess.open(DIR % name, FileAccess.READ)
		_clips[name] = JSON.parse_string(f.get_as_text()) if f != null else {}
	return _clips[name]


static func length(name: String) -> float:
	var c := clip(name)
	return float(c.get("length", 0.0))


## The clip at ct s (looped): {"q": {role: Quaternion}, "h": hips' travel (leg lengths), "a": lower ankle's lift (leg lengths)}.
static func sample(name: String, ct: float) -> Dictionary:
	var c := clip(name)
	var ks: Array = c.get("keys", [])
	if ks.size() < 2:
		return {}
	var n := ks.size() - 1
	var x := fposmod(ct * float(c["fps"]), float(n))
	var i := mini(int(x), n - 1)
	var u := x - float(i)
	var a: Dictionary = ks[i]
	var b: Dictionary = ks[i + 1]
	var q := {}
	for r: String in ROLES:
		var qa: Array = a["q"][r]
		var qb: Array = b["q"][r]
		q[r] = Quaternion(qa[0], qa[1], qa[2], qa[3]).slerp(Quaternion(qb[0], qb[1], qb[2], qb[3]), u)
	var ha: Array = a["h"]
	var hb: Array = b["h"]
	return {"q": q, "h": Vector3(ha[0], ha[1], ha[2]).lerp(Vector3(hb[0], hb[1], hb[2]), u), "a": lerpf(a["a"], b["a"], u)}


## Two samples mixed (k 0: a, 1: b).
static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	if a.is_empty() or b.is_empty():
		return b if a.is_empty() else a  # (a clip that isn't there: the Mixamo ones aren't in the public repo)
	var q := {}
	for r: String in ROLES:
		q[r] = (a["q"][r] as Quaternion).slerp(b["q"][r], k)
	return {"q": q, "h": (a["h"] as Vector3).lerp(b["h"], k), "a": lerpf(a["a"], b["a"], k)}


## How far the ankle stands over the sole with the foot flat: the foot's meshes' lowest point in the foot's own frame
## (measured once per style; the F-15's feet are deeper than the F-4's).
static func _sole(m: MechModel) -> float:
	if _soles.has(m.style):
		return _soles[m.style]
	var lo := INF
	var ft: Node3D = m.feet[0]
	var inv := ft.global_transform.affine_inverse()
	for c in ft.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var ab := (inv * mi.global_transform) * mi.get_aabb()
		lo = minf(lo, ab.position.y)
	var d := -lo if lo < INF else m._hip_h - m._thigh - m._shin
	_soles[m.style] = d
	return d


## Poses m from sample s, weighted w over the pose it already has (0: its own, 1: the dance's). armed: a hand with a gun
## in it keeps its own turn on the forearm (the gun is held there, not on the hand).
static func apply(m: MechModel, s: Dictionary, w: float, armed := false) -> void:
	if s.is_empty() or w <= 0.0 or m.arms.size() < 2 or m.legs.size() < 2:
		return
	var W := {}
	for r: String in ROLES:
		W[r] = Basis(s["q"][r] as Quaternion) * (TPOSE.get(r, Basis()) as Basis)
	var loc := {
		"hips": [m.hips, W["hips"]], "torso": [m.torso, W["hips"].inverse() * W["chest"]],
		"head": [m.head, (W["chest"] as Basis).inverse() * W["head"]]}
	for i in 2:
		var sd := "_l" if i == 0 else "_r"
		loc["arm%d" % i] = [m.arms[i], (W["chest"] as Basis).inverse() * W["arm" + sd]]
		loc["fore%d" % i] = [m.forearms[i], (W["arm" + sd] as Basis).inverse() * W["fore" + sd]]
		if i < m.hands.size() and m.hands[i] != null and m.hands[i].get_parent() == m.forearms[i] and (not armed or m.hands[i].visible):
			loc["hand%d" % i] = [m.hands[i], (W["fore" + sd] as Basis).inverse() * W["hand" + sd]]
		loc["leg%d" % i] = [m.legs[i], (W["hips"] as Basis).inverse() * W["thigh" + sd]]
		if i < m.shins.size():
			loc["shin%d" % i] = [m.shins[i], (W["thigh" + sd] as Basis).inverse() * W["shin" + sd]]
		if i < m.feet.size():
			loc["foot%d" % i] = [m.feet[i], (W["shin" + sd] as Basis).inverse() * W["foot" + sd]]
	for k: String in loc:
		var n: Node3D = loc[k][0]
		if n == null:
			continue
		var want: Basis = loc[k][1]
		if w >= 1.0:
			n.basis = want
		else:
			n.basis = Basis(n.basis.orthonormalized().get_rotation_quaternion().slerp(want.get_rotation_quaternion(), w))
	# The hips: their travel, then the lower foot down at the dancer's lower ankle height.
	var L := m._thigh + m._shin
	var h: Vector3 = s["h"] * L
	var hp := m.hips.position
	hp.x = lerpf(hp.x, h.x, w)
	hp.z = lerpf(hp.z, h.z, w)
	m.hips.position = hp
	var low := INF
	for i in mini(2, m.feet.size()):
		low = minf(low, (m.global_transform.affine_inverse() * m.feet[i].global_position).y)
	if low < INF:
		var want_y := _sole(m) + float(s["a"]) * L
		m.hips.position.y += (want_y - low) * w
	if MechModel.is_v3(m.style):
		MechV3.pose_extra(m)  # (its pauldrons, hip guards and knee guards follow the limbs just posed)
	elif m.style_state.has("skel"):  # (t89n's own: MechModel)
		MechT89N.pose_extra(m)

## THE SAME CLIPS ON A PILOT (the Developer 2026-12-15: "some female pilots in the new hardsuit doing the various mixamo
## dance anims"): sample s put on a set 4 pilot's skeleton (Set4Pilot's bone names; its rest an A-pose, facing +Z in the
## model's frame). Every bone starts from its rest, the arms first swung level and the legs straight down (the clip's
## T-pose); the spine's and the neck's bones share the turn between the hips, the chest and the head.
const FIG_BONE := {"hips": "pelvis", "chest": "spine_03", "head": "Head", "arm_l": "upperarm_l", "fore_l": "lowerarm_l", "hand_l": "hand_l",
	"arm_r": "upperarm_r", "fore_r": "lowerarm_r", "hand_r": "hand_r", "thigh_l": "thigh_l", "shin_l": "calf_l", "foot_l": "foot_l",
	"thigh_r": "thigh_r", "shin_r": "calf_r", "foot_r": "foot_r"}
const FIG_NEXT := {"arm_l": "lowerarm_l", "fore_l": "hand_l", "arm_r": "lowerarm_r", "fore_r": "hand_r",
	"thigh_l": "calf_l", "shin_l": "foot_l", "thigh_r": "calf_r", "shin_r": "foot_r"}


## What a skeleton needs worked out once: {"c": the clip's frame -> the skeleton's, "role": {bone: role}, "t": {bone: its
## T-pose turn}, "leg": hip to ankle, "up": the skeleton's up, "ank": the ankles' rest height}. to_model: skeleton -> model.
static func figure_rig(sk: Skeleton3D, to_model: Basis) -> Dictionary:
	var c := to_model.orthonormalized().inverse() * Basis(Vector3.UP, PI)
	var up := (c * Vector3.UP).normalized()
	var rest := func(b: String) -> Transform3D: return sk.get_bone_global_rest(sk.find_bone(b))
	var rig := {"c": c, "up": up, "role": {}, "t": {}}
	for r: String in FIG_BONE:
		var b := sk.find_bone(String(FIG_BONE[r]))
		if b < 0:
			return {}
		rig["role"][b] = r
		var fix := Basis()
		var like := r.replace("hand", "fore")  # (the hand goes on in line with its forearm)
		if FIG_NEXT.has(like):
			var dir: Vector3 = ((rest.call(FIG_NEXT[like]) as Transform3D).origin - (rest.call(FIG_BONE[like]) as Transform3D).origin).normalized()
			var want := -up
			if not like.begins_with("thigh") and not like.begins_with("shin"):
				want = c * (Vector3.LEFT if like.ends_with("_l") else Vector3.RIGHT)
			fix = Basis(Quaternion(dir, want.normalized()))
		rig["t"][b] = fix
	var hip: Vector3 = (rest.call("thigh_l") as Transform3D).origin
	var knee: Vector3 = (rest.call("calf_l") as Transform3D).origin
	var ank: Vector3 = (rest.call("foot_l") as Transform3D).origin
	rig["leg"] = hip.distance_to(knee) + knee.distance_to(ank)
	rig["ank"] = minf(ank.dot(up), (rest.call("foot_r") as Transform3D).origin.dot(up))
	return rig


static func apply_figure(sk: Skeleton3D, rig: Dictionary, s: Dictionary) -> void:
	if s.is_empty() or rig.is_empty():
		return
	var c: Basis = rig["c"]
	var ci := c.inverse()
	var q := {}
	for r: String in ROLES:
		q[r] = (c * Basis(s["q"][r] as Quaternion) * ci).get_rotation_quaternion()
	var between := {"spine_01": (q["hips"] as Quaternion).slerp(q["chest"], 0.33), "spine_02": (q["hips"] as Quaternion).slerp(q["chest"], 0.67),
		"neck_01": (q["chest"] as Quaternion).slerp(q["head"], 0.5)}
	var glob: Array[Transform3D] = []
	glob.resize(sk.get_bone_count())
	var pelvis := sk.find_bone("pelvis")
	for pass_i in 2:  # (the second with the hips moved, so the lower foot is at the dancer's lower ankle's height)
		for b in sk.get_bone_count():
			var par := sk.get_bone_parent(b)
			var pg := glob[par] if par >= 0 else Transform3D()
			var loc := sk.get_bone_rest(b)
			var bn := sk.get_bone_name(b)
			var turn = q[rig["role"][b]] if (rig["role"] as Dictionary).has(b) else between.get(bn)
			if turn != null:
				var g := Basis(turn as Quaternion) * (rig["t"].get(b, Basis()) as Basis) * sk.get_bone_global_rest(b).basis.orthonormalized()
				loc.basis = Basis((pg.basis.orthonormalized().inverse() * g).get_rotation_quaternion()).scaled_local(sk.get_bone_rest(b).basis.get_scale())
			if b == pelvis:
				if pass_i == 0:
					var h: Vector3 = s["h"]
					loc.origin = pg.affine_inverse() * (sk.get_bone_global_rest(b).origin + c * Vector3(h.x, 0.0, h.z) * float(rig["leg"]))
				else:
					loc.origin = sk.get_bone_pose_position(b)
			glob[b] = pg * loc
			sk.set_bone_pose_position(b, loc.origin)
			sk.set_bone_pose_rotation(b, loc.basis.get_rotation_quaternion())
		if pass_i == 0:
			var up: Vector3 = rig["up"]
			var low := minf(glob[sk.find_bone("foot_l")].origin.dot(up), glob[sk.find_bone("foot_r")].origin.dot(up))
			var lift := float(rig["ank"]) + float(s["a"]) * float(rig["leg"]) - low
			var pp := sk.get_bone_parent(pelvis)
			var pb := glob[pp].basis if pp >= 0 else Basis()
			sk.set_bone_pose_position(pelvis, sk.get_bone_pose_position(pelvis) + pb.inverse() * (up * lift))
