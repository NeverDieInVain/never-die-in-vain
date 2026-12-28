class_name TsfHands
extends RefCounted
## The TSF finger skeleton (the Developer 2026-11-11: "is it worth putting a proper finger skeleton on the hand of the Gekishin (we'd
## just reuse it for other mechs)"): each hand one skinned mesh on a Skeleton3D of 16 bones (the palm and three segments for each of
## five fingers), posed from the shared hand poses (data/tsf_hand_poses.json: open, gun, reload, sword, knife, point), so the hand
## that holds the Type 87 wraps its grip with the trigger finger on the trigger, the sword's fist closes round the Type-79's grip, and
## a free hand hangs open. One shared system: any TSF whose Blender export wrote a hands table beside its torso
## (tools/blender/f4_game_export.py HANDS: "<model>_hands.json") gets it; the poses are absolute finger curls, the same on every model
## (tools/blender/tsf_hands.py measures each model's own rest).
##
## Where the hand is: free, on the bare-hand node at the wrist (MechModel.hands) as built; holding something, on the rifle node (the
## wrist turned to the aim), turned so the fist's hole lies along the weapon's grip, the palm on the grip's back, the fingers ahead;
## and every weapon in that hand moved out by grip_offset so its grip sits in the fist (the F-4's hand is a hand long past the wrist,
## where the old box fists sat at the wrist).
##
## Performance (the weak PCs): one draw per hand (the palm and fingers one skinned mesh, built once a palette), small enough to drop out
## at the mid range with the other fittings, and hidden with the arms at the far range. The fingers only move close up: the player's
## machine and machines within NEAR m of the camera blend between poses over BLEND s; every other one snaps to its pose when its hold
## changes and is left alone otherwise (no bone touched while nothing changes).

const POSES_JSON := "res://data/tsf_hand_poses.json"
const BLEND := 0.16  # s from one pose to the next, close up
const NEAR := 70.0  # m from the camera (at a 70 degree view; zoomed in counts as nearer) within which a machine's fingers move
const FOV_REF := 70.0
const AS_BUILT := "as_built"  # the pose that leaves every finger as the model built it (the free hand)
static var _poses := {}  # pose name -> its fingers, data/tsf_hand_poses.json
static var _tables := {}  # torso glb path -> the hands table ({} if the model has none)
static var _built := {}  # palm mesh id|side -> [ArrayMesh, Skin]
static var _quats := {}  # table path|side|pose -> Array[Quaternion], a bone's each


## The model's hands table ({} for one with none): beside its torso glb, "<model>_hands.json".
static func table(m: MechModel) -> Dictionary:
	if not MechModel.is_v3(m.style):
		return {}
	var tp := MechV3.asset(m, "torso")
	if not _tables.has(tp):
		var jp := tp.replace("_torso.glb", "_hands.json")
		var t := {}
		if tp.ends_with("_torso.glb") and FileAccess.file_exists(jp):
			var d = JSON.parse_string(FileAccess.get_file_as_string(jp))
			if d is Dictionary and (d as Dictionary).has("sides"):
				t = d["sides"]
				t["path"] = jp
		_tables[tp] = t
	return _tables[tp]


## Off in the game for now (the Developer 2026-11-11: "keep the hand work as a separate project so right now the gekishin uses its
## original hand"): only with --fingerhands. Off, the model's hands are its rigid parts as built (MechV3: the finger parts on the palm).
## On since the Developer 2026-11-12 ("lets try to plug in your skeletonised hands, but keep the hand pose the same"): the free hand
## as built (AS_BUILT). --nofingerhands for the old rigid hands.
static var enabled := not "--nofingerhands" in OS.get_cmdline_user_args()


## The Developer's grips off the Pose Lab (data/tsf_hand_grips.json, the Developer 2026-11-12: "mirror this position on each hand"):
## per model style and rifle type, each hand's grip on its gun ("gun_l" / "gun_r": the gun in the hand's frame as built, grip_xf, and
## each finger bone's turn and place) and the two-handed gun's supporting hand ("support_l": that hand in the gun's frame, its fingers).
## A side not posed takes the other's mirror image. {} if this model and rifle have none.
const GRIPS_JSON := "res://data/tsf_hand_grips.json"
static var _grips := {}


static func grip_data(m: MechModel, hand := 1) -> Dictionary:
	if _grips.is_empty():
		var d = Mods.read_json(GRIPS_JSON) if FileAccess.file_exists(GRIPS_JSON) else null
		_grips = d if d is Dictionary else {"none": {}}
	var s = _grips.get(m.style, {})
	if not s is Dictionary:
		return {}
	var rt := Livery.gun_of(m.livery, hand) if m.livery.has("rifle") else MechV3.RIFLE  # (hand's own gun's grips: A GUN EACH HAND, list item 40)
	if not (s as Dictionary).has(rt) and (s as Dictionary).has("t87s") and WeaponMeshes.two_handed(rt):
		s[rt] = _fit_two_handed(m, s["t87s"], rt)  # (once: a modded gun)
	return (s as Dictionary).get(rt, {})


## A TWO-HANDED GUN WITH NO POSED GRIP (a modder's: the Developer 2026-12-16, "Fix those too", after the AMWS-21 Support's tangled
## arms): the Type 87 Support's hold as the Developer posed it on this machine, moved onto this gun by the points its file gives
## (Equipment "points"), as tools/amws21_grips.py did by hand. The right hand from that gun's "grip" to this one's, leaning half as
## much more as this grip does (the rest is the wrist's); the left from where it lies under that fore-end (FIT_PALM) to "two_palm",
## or under the gun at "two_support", no further out than FIT_REACH past the Type 87 Support's; the gun carried by its grip where that
## one is, drawn back FIT_PULL of what the left hand has further to go. Without it: the hands off the bare points, the right elbow
## up beside the head.
## Its "two_butt", if it gives one, goes where that gun's butt is (a player's report 2026-12-17: nothing in a gun's file moved the
## trigger arm; the Developer: "Fix both"): the gun and both hands with it, up, down, forward or back, as far as the arms keep their
## shape (FIT_UP_BACK, FIT_DOWN_ON); the down and the back of it eased off as the gun aims up ("low", MechModel._two_hand_arm: held low and
## near, the right elbow came up past the shoulder there). Sideways (x) isn't used.
## Past that box (the Developer 2026-12-19, "Try it", after a modder's MK.57 asked for its butt 1.8 m higher and 2 m nearer than the Type
## 87 Support's and was held 0.37 m lower and 0.5 m back): the hold goes on toward what the gun asks, along that line FIT_STEP at a time,
## for as long as the arms keep their shape at every aim in FIT_AIMS (_arms_fit: the right elbow under its shoulder and not folded up
## much further than at the box's edge, each hand within its arm's reach). Once per machine and gun (grip_data's cache: nothing a frame),
## on the standard machine's joints (MechModel.RIGS), so it comes out the same on every PC. A gun inside the box is held as before.
## (Held lower and nearer, the right arm folds and its elbow swings up and out, a chicken wing, long before it nears the shoulder: the
## MK.57 gets 5 to 25 cm more, the F-4 the most; a butt asked only lower, or only nearer the grip, gets 0.3 to 1 m more.)
const FIT_PALM := Vector3(0.0, -0.3, -2.65)  # (its posed left hand's middle on the Type 87 Support's underside, rifle units)
const FIT_MID := Vector3(0.0, 0.965, -0.98)  # (its mesh's middle: what its carry's "gun" places)
const FIT_REACH := 1.0  # rifle units (0.62 m)
const FIT_PULL := 0.4
const FIT_LEAN := 0.5
const FIT_BUTT := Vector3(0.0, 0.62, 6.2)  # (its butt plate's middle, rifle units)
const FIT_UP_BACK := Vector3(0.0, -1.0, -0.8)  # rifle units: the gun 0.62 m up, 0.5 m back
const FIT_DOWN_ON := Vector3(0.0, 0.6, 1.0)  # 0.37 m down, 0.62 m forward
const FIT_STEP := 0.1  # rifle units (6 cm)
const FIT_STEPS := 80  # (5 m past the box at most)
const FIT_SLACK := 0.1  # m: how far past its arm's reach a hand may be asked, where the box's edge was already past it
const FIT_ELBOW := 0.05  # m: the right elbow at least this far under its shoulder
const FIT_FOLD := 0.4  # m: how much higher over the line from shoulder to wrist the right elbow may go than at the box's edge
## The gun's turn in the chest's frame (pitch, yaw, roll: degrees, Euler YXZ, off the carry's own turn, two_twist) at which a hold's
## arms are tried, as the game turns it (measured on the Type-94 and F-15; the F-4's within 1.5 degrees): standing level, aimed up 30 and
## down 40, 50 to each side, and in NOE aimed up 25 to the right and down 35 to the left (the chest leaned over: the gun 63 up and rolled).
const FIT_AIMS := [[4.5, 0.0, 2.0], [34.5, 1.5, 2.5], [-35.5, -1.5, 2.5], [2.0, 37.5, 4.5], [5.0, -37.5, -1.0], [63.0, 41.0, 38.0], [9.0, -8.0, -11.0]]


static func _fit_two_handed(m: MechModel, src: Dictionary, rtype: String) -> Dictionary:
	if not (src.has("gun_r") and src.has("support_l") and (src["support_l"] as Dictionary).has("stance")):
		return {}
	var g0: Vector3 = WeaponMeshes.info("t87s", "grip", Vector3(0, 0.82, -0.2))
	var g1: Vector3 = WeaponMeshes.info(rtype, "grip", g0)
	var lean := float(WeaponMeshes.info(rtype, "rake", 0.0)) - float(WeaponMeshes.info("t87s", "rake", 0.0))
	# (the hand on the gun: turned about the grip and moved with it; grip_xf turns it by the whole lean as well: taken off first)
	var on := Transform3D(Basis.IDENTITY, g1) * Transform3D(Basis(Vector3.RIGHT, -lean * FIT_LEAN), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -g0)
	var gr: Dictionary = (src["gun_r"] as Dictionary).duplicate()
	gr["gun_xf"] = _xf_array(Transform3D(Basis(Vector3.RIGHT, -lean), Vector3.ZERO) * _xf(gr["gun_xf"]) * on.affine_inverse())
	var palm := _fit_palm(rtype, g1, g0.z - FIT_PALM.z)
	var su: Dictionary = (src["support_l"] as Dictionary).duplicate()
	var hg := _xf(su["hand_in_gun"])
	hg.origin += palm - FIT_PALM
	su["hand_in_gun"] = _xf_array(hg)
	var bt = WeaponMeshes.info(rtype, "two_butt")
	var want := Vector3.ZERO  # (how much further from its grip this gun's butt is)
	if bt is Vector3:
		want = (bt as Vector3) - g1 - (FIT_BUTT - g0)
		want.x = 0.0
	var further := (g1.z - palm.z) - (g0.z - FIT_PALM.z)
	var st: Dictionary = (su["stance"] as Dictionary).duplicate()
	var rig: Dictionary = MechModel.RIGS.get(m.style, m.rig)  # (not a custom machine's own joints: the first one built would set it)
	var turn := Basis(Vector3.UP, -float(rig.get("two_twist", MechModel.TWO_HAND_TWIST)))
	var mid := FIT_MID + g1 - g0
	var gun0 := _v(st["gun"])
	var butt := want.clamp(FIT_UP_BACK, FIT_DOWN_ON)
	var past := want - butt
	if past.length() > 0.001:  # (past the box: on while the arms keep their shape)
		var hint := (_v(st["elbow_r"]) - _v(st["shoulder_r"])).normalized()
		var wr := _xf(gr["gun_xf"]).affine_inverse().origin
		var aims: Array = FIT_AIMS.map(func(v: Array) -> Basis: return turn * Basis.from_euler(_v(v) * (PI / 180.0), EULER_ORDER_YXZ))
		var h0 := _butt_hold(gun0, turn, butt, further)
		var base := _arms_at(rig, hint, h0[0], h0[1], mid, wr, hg.origin, aims)
		var edge := butt
		for i in range(1, mini(ceili(past.length() / FIT_STEP), FIT_STEPS) + 1):
			var c := edge + past * minf(float(i) * FIT_STEP / past.length(), 1.0)
			var h := _butt_hold(gun0, turn, c, further)
			if not _arms_fit(rig, _arms_at(rig, hint, h[0], h[1], mid, wr, hg.origin, aims), base):
				break
			butt = c
	var hold := _butt_hold(gun0, turn, butt, further)
	var at: Vector3 = hold[0]
	st["gun"] = [at.x, at.y, at.z]
	st["mid"] = [mid.x, mid.y, mid.z]
	if hold[1] != Vector3.ZERO:
		st["low"] = hold[1]
	su["stance"] = st
	return {"gun_r": gr, "support_l": su}


## The carry moved for a butt shift (rifle units): [the gun's middle (chest frame, metres), "low": the part of it eased off aiming up].
static func _butt_hold(gun0: Vector3, turn: Basis, butt: Vector3, further: float) -> Array:
	var back := maxf(further + butt.z, 0.0) * MechModel.RIFLE_MESH_SCALE * FIT_PULL
	var low := Vector3(0.0, maxf(butt.y, 0.0), minf(butt.z, 0.0))
	return [gun0 + turn * (Vector3(0, 0, back) - (butt - low) * MechModel.RIFLE_MESH_SCALE), turn * low * -MechModel.RIFLE_MESH_SCALE]


## The arms of a carry at each of `aims` (the gun's turn in the chest's frame), as MechModel._two_hand_arm and arm_ik put them: per aim
## [the right elbow's height over the right shoulder, the right wrist's distance from that shoulder, the left wrist's from its own, the
## right elbow's height over the line from shoulder to wrist] (metres). at: the gun's middle `mid` (chest frame), low: its part eased
## off aiming up; wr, lw: the wrists on the gun (rifle units). (Checked against the posed model: the same elbow to the centimetre.)
static func _arms_at(rig: Dictionary, hint: Vector3, at: Vector3, low: Vector3, mid: Vector3, wr: Vector3, lw: Vector3, aims: Array) -> Array:
	var sh_r := MechModel._sx(rig["arm"], 1.0)
	var sh_l := MechModel._sx(rig["arm"], -1.0)
	var a := (rig["elbow"] as Vector3).length()
	var b := (rig["grip"] as Vector3).length()
	var out: Array = []
	for gb: Basis in aims:
		var c := at + low * (1.0 - smoothstep(0.0, 0.4, (gb * Vector3.FORWARD).y))
		var to := c + gb * ((wr - mid) * MechModel.RIFLE_MESH_SCALE) - sh_r
		var d := clampf(to.length(), 0.5, a + b - 0.01)
		var tn := to.normalized()
		var perp := hint - tn * hint.dot(tn)
		perp = perp.normalized() if perp.length_squared() > 0.0001 else Vector3.RIGHT
		var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
		out.append([(tn.y * ca + perp.y * sqrt(1.0 - ca * ca)) * a, to.length(), (c + gb * ((lw - mid) * MechModel.RIFLE_MESH_SCALE) - sh_l).length(), perp.y * sqrt(1.0 - ca * ca) * a])
	return out


## The arms still in shape at every aim, against the box's edge (`base`): the right elbow FIT_ELBOW under its shoulder (or no higher
## than at the edge), no more than FIT_FOLD higher over the line from shoulder to wrist than at the edge (folded further, it swung up and
## out), each wrist within its arm's reach (or within FIT_SLACK of how far past it the edge was).
static func _arms_fit(rig: Dictionary, arms: Array, base: Array) -> bool:
	var reach := (rig["elbow"] as Vector3).length() + (rig["grip"] as Vector3).length() - 0.01
	for i in arms.size():
		var a: Array = arms[i]
		var b: Array = base[i]
		if a[0] > maxf(-FIT_ELBOW, b[0]) or a[3] > b[3] + FIT_FOLD or a[1] > maxf(reach, b[1] + FIT_SLACK) or a[2] > maxf(reach, b[2] + FIT_SLACK):
			return false
	return true


## Where the left palm goes on gun rtype (rifle units): its "two_palm" as given; else its underside at "two_support"'s station (at the
## Type 87 Support's, `out` ahead of the grip, if it gives neither), held near that point's height: the mesh may have a magazine there.
static func _fit_palm(rtype: String, g1: Vector3, out: float) -> Vector3:
	var far := g1.z - out - FIT_REACH
	var given = WeaponMeshes.info(rtype, "two_palm")
	if given is Vector3 and (given as Vector3).z >= far:
		return given
	var by = given if given is Vector3 else WeaponMeshes.info(rtype, "two_support")
	var p: Vector3 = by if by is Vector3 else Vector3(0.0, g1.y - 1.1, g1.z - out)
	p = Vector3(0.0, p.y, maxf(p.z, far))
	var under := _underside(WeaponMeshes.equip_gun(rtype)[0], p.z)
	if is_finite(under):
		p.y = clampf(under, p.y - 0.5, p.y + 0.5)
	return p


## The lowest the mesh comes near its middle line at z (its triangles cut there); INF if it has nothing there.
static func _underside(mesh: Mesh, z: float) -> float:
	var low := INF
	var f := mesh.get_faces() if mesh != null else PackedVector3Array()
	for t in range(0, f.size() - 2, 3):
		for e in 3:
			var a := f[t + e]
			var b := f[t + (e + 1) % 3]
			if (a.z <= z) != (b.z <= z):
				var q := a.lerp(b, (z - a.z) / (b.z - a.z))
				if absf(q.x) < 0.5:
					low = minf(low, q.y)
	return low


static func _xf_array(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, t.origin.x, t.origin.y, t.origin.z]


## [the grip entry for hand k ("gun" / "support"), whether it's the other hand's (to mirror)]; [{}, false] if none.
static func _grip_entry(m: MechModel, what: String, k: String) -> Array:
	var g := grip_data(m, 0 if k == "l" else 1)
	if g.has(what + "_" + k):
		return [g[what + "_" + k], false]
	var o := "r" if k == "l" else "l"
	if g.has(what + "_" + o):
		return [g[what + "_" + o], true]
	return [{}, false]


static func _xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


static func _mirror_x(t: Transform3D) -> Transform3D:
	var mx := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(mx * t.basis * mx, Vector3(-t.origin.x, t.origin.y, t.origin.z))


## Hand i holding its gun with a posed grip: the wrist's frame in the rifle node (the gun stays where the game puts it, aimed; the wrist
## and the hand go round it as posed: MechModel puts this frame's origin at the forearm's end, update() the hand on it).
## Identity otherwise (no grip posed for this model and rifle, or the hand not on a gun).
static var _nogrip := "--nogrip" in OS.get_cmdline_user_args()  # (comparisons: the posed gun grips off)


static func gun_wrist(m: MechModel, i: int) -> Transform3D:
	if not enabled or i >= m.rifles.size() or _nogrip:
		return Transform3D.IDENTITY
	var hs: Array = m.style_state.get("finger_hands", [])
	if hs.is_empty() and not has(m):
		return Transform3D.IDENTITY
	var rn := m.rifles[i]
	if m.hands[i].visible or not rn.visible or m.knife_hand == i:
		return Transform3D.IDENTITY
	var gun := MechV3._rifle_mesh(rn)
	if gun == null or not gun.visible:
		return Transform3D.IDENTITY
	var h: Dictionary = hs[i] if i < hs.size() else {}
	return _wrist(m, i, _gun_pose(m, i), gun, h)


## The grip is fixed for this hand, weapon and hold. Cache only the inverse of
## the authored transform. The gun itself can move or be replaced at any time.
static func _wrist(m: MechModel, i: int, pose: String, gun: MeshInstance3D, h: Dictionary) -> Transform3D:
	if not enabled or _nogrip or gun == null or (pose != "gun" and pose != "reload" and pose != "gun2h"):
		return Transform3D.IDENTITY
	var rt := Livery.gun_of(m.livery, i) if m.livery.has("rifle") else MechV3.RIFLE
	var what := "gun2h" if pose == "gun2h" else "gun"
	if h.get("wrist_type") != rt or h.get("wrist_hold") != what:
		var e := _grip_entry(m, what, "l" if i == 0 else "r")
		h["wrist_type"] = rt
		h["wrist_hold"] = what
		h["wrist_inv"] = null
		if not (e[0] as Dictionary).is_empty():
			var gs := _xf(e[0]["gun_xf"])
			h["wrist_inv"] = (_mirror_x(gs) if e[1] else gs).affine_inverse()
	if h["wrist_inv"] == null:
		return Transform3D.IDENTITY
	return gun.transform * (h["wrist_inv"] as Transform3D)


## The two-handed gun's supporting hand as posed, in the gun mesh's frame (its hand node's whole transform); null if none posed.
static func support_hand(m: MechModel) -> Variant:
	if not has(m):
		return null
	var e := _grip_entry(m, "support", "l")
	if (e[0] as Dictionary).is_empty() or e[1]:
		return null
	return _xf(e[0]["hand_in_gun"])


## The two-handed gun's carry as posed (torso frame: "gun" the gun mesh's middle, or its point "mid" if named, the shoulders and elbows); {} if none. The Support's
## with its supporting hand ("support_l"), the AC Type 87's on its own ("stance2h", the Developer's Pose Lab 2026-11-13_01-44-47).
static func support_stance(m: MechModel) -> Dictionary:
	if not has(m):
		return {}
	var e := _grip_entry(m, "support", "l")
	if not (e[0] as Dictionary).is_empty() and not e[1] and (e[0] as Dictionary).has("stance"):
		return e[0]["stance"]
	return grip_data(m).get("stance2h", {})


## The shield arm's pose as the Developer posed it ("carry" / "block", data/tsf_hand_grips.json shield_<which>_r, any shield), mirrored
## for a shield on the left: {"arm": the upper arm's basis (torso frame), "fore": the forearm's (arm frame), "palm" / "shield": their
## transforms in the forearm's frame}; {} if none.
static func shield_pose(m: MechModel, which: String) -> Dictionary:
	if not has(m):
		return {}
	if _grips.is_empty():
		grip_data(m)
	var s = _grips.get(m.style, {})
	var e: Dictionary = (s as Dictionary).get("shield_" + which + "_r", {}) if s is Dictionary else {}
	var own_l: Dictionary = (s as Dictionary).get("shield_" + which + "_l", {}) if s is Dictionary and m.shield_side == 0 else {}
	if not own_l.is_empty():  # (the left hand's own, posed on the left: the Developer 2026-11-13 "fixed shield pose positions"; not mirrored)
		e = own_l
	if e.is_empty():
		return {}
	var out := {}
	for k in ["arm", "fore", "palm", "shield"]:
		if not e.has(k):  # (a pose without the free hand: the hand as the game has it)
			continue
		var v: Dictionary = e[k]
		var t := Transform3D(Basis.from_euler(_v(v["rot_deg"]) * (PI / 180.0)).scaled_local(_v(v.get("scale", [1, 1, 1]))), _v(v["pos"]))
		out[k] = _mirror_x(t) if m.shield_side == 0 and own_l.is_empty() else t
	return out


## Which grip entry a hand pose takes: "gun" (gun_l / gun_r), "gun2h" (the right hand on a two-handed gun, gun2h_r), "support"; "" none.
static func _grip_what(pose: String) -> String:
	if pose in ["gun", "reload"]:
		return "gun"
	return pose if pose in ["gun2h", "support"] else ""


## The posed fingers' places (bone index -> its pose position) for hand k in this pose; {} for the rest's (a named pose, or a mirrored grip).
static func pose_positions(m: MechModel, k: String, pose: String) -> Dictionary:
	var what := _grip_what(pose)
	if what == "":
		return {}
	var e := _grip_entry(m, what, k)
	if (e[0] as Dictionary).is_empty() or e[1]:
		return {}
	var bs: Dictionary = e[0].get("bones", {})
	var out := {}
	var bl := _bones(table(m)[k])
	for b in range(1, bl.size()):
		var nm := String(bl[b][0])
		if bs.has(nm) and (bs[nm] as Dictionary).has("p"):
			out[b] = _v(bs[nm]["p"])
	return out


## The hand on its gun as third person holds it (pose "gun" / "gun2h"), in the gun MESH's frame (the cockpit's guns are that mesh at
## their own size, FpArms: the hand comes out at the gun's size): the posed grip's (gun_wrist and grip_xf, as update), else the gun
## out in the fist as built (grip_offset).
static func gun_hand_in_mesh(m: MechModel, k: String, rtype: String, pose := "gun") -> Transform3D:
	var e := _grip_entry(m, _grip_what(pose), k)
	if (e[0] as Dictionary).has("gun_xf") and not _nogrip:
		var gs := _xf(e[0]["gun_xf"])
		if e[1]:
			gs = _mirror_x(gs)
		return gs.affine_inverse() * grip_xf(m, k, rtype)
	var g := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MechModel.RIFLE_MESH_SCALE),
		WeaponMeshes.info(rtype, "mesh_pos", MechModel.RIFLE_MESH_POS) + grip_offset(m, rtype, k == "l", true))
	return g.affine_inverse() * grip_xf(m, k, rtype)


static func has(m: MechModel) -> bool:
	return enabled and not table(m).is_empty()


static func poses() -> Dictionary:
	if _poses.is_empty():
		var d = Mods.read_json(POSES_JSON)
		_poses = d["poses"] if d is Dictionary else {"open": {}}
	return _poses


## The bones of one side, in skeleton order: [name, parent index, head (hand frame)]; 0 the palm at the wrist.
static func _bones(side: Dictionary) -> Array:
	var out := [["palm", -1, Vector3.ZERO]]
	for fname in ["thumb", "index", "middle", "ring", "pinky"]:
		var parent := 0
		for sg: Dictionary in side["fingers"][fname]["segs"]:
			out.append([String(sg["part"]), parent, _v(sg["head"])])
			parent = out.size() - 1
	return out


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Each finger's bending plane and rest, in the hand's frame (cached): {finger: {"h": hinge, "r0": the palm's line in its plane,
## "a": [the rest's angle from r0 at each segment, summed down the finger], "fix": [the turn that lays each rest segment into the
## plane]}}. The hinges are made to mirror between the two hands (each the mean of its own and the other hand's mirrored): a model's
## two hands are rarely curled alike at rest, and a pose should come out the same in both. The thumb closes round the same bar as
## the fingers: its hinge the fingers' own, reversed (it wraps the grip from the other side; the F-4's left thumb was modelled
## curling in another plane, and stuck up off the grip).
static var _planes := {}


static func _plane(m: MechModel, k: String) -> Dictionary:
	var t := table(m)
	var key := "%s|%s" % [t.get("path", ""), k]
	if _planes.has(key):
		return _planes[key]
	var o := "r" if k == "l" else "l"
	var side: Dictionary = t[k]
	var P := _v(side["palm_dir"]).normalized()
	var out := {}
	var hf := Vector3.ZERO
	var hs := {}
	for fname in ["index", "middle", "ring", "pinky"]:
		var h := _v(side["fingers"][fname]["hinge"]).normalized()
		if t.has(o):
			var ho := _v(t[o]["fingers"][fname]["hinge"]).normalized()
			ho = Vector3(ho.x, -ho.y, -ho.z)  # (an axis seen in the mirror across x)
			h = (h + ho * signf(ho.dot(h))).normalized()
		hs[fname] = h
		hf += h
	hs["thumb"] = -hf.normalized()
	for fname in ["thumb", "index", "middle", "ring", "pinky"]:
		var h: Vector3 = hs[fname]
		var r0 := (P - h * P.dot(h)).normalized()
		var a := []
		var fix := []
		var prev := r0
		var acc := 0.0
		for sg: Dictionary in side["fingers"][fname]["segs"]:
			var d := (_v(sg["tail"]) - _v(sg["head"])).normalized()
			var dp := (d - h * d.dot(h)).normalized()
			acc += atan2(h.dot(prev.cross(dp)), prev.dot(dp))
			a.append(acc)
			fix.append(Quaternion(d, dp) if d.dot(dp) < 0.99999 else Quaternion.IDENTITY)
			prev = dp
		out[fname] = {"h": h, "r0": r0, "a": a, "fix": fix}
	_planes[key] = out
	return out


## A pose's rotation for each bone (the palm's identity), local to the bone before: each segment laid into its finger's plane and
## turned in it to the pose's curls (absolute: from the palm's line, summed down the finger), the thumb's base swung first. The
## same pose so means the same shape on any model and on either hand, whatever its rest (tools/blender/tsf_hands.py: the same sums).
static func pose_quats(m: MechModel, k: String, pose: String) -> Array:
	var t := table(m)
	var key := "%s|%s|%s" % [t.get("path", ""), k, pose]
	if not _quats.has(key) and pose == AS_BUILT:  # (every bone at its rest: the hand exactly as the model built it)
		var ids: Array = []
		ids.resize(_bones(t[k]).size())
		ids.fill(Quaternion.IDENTITY)
		_quats[key] = ids
	var what := _grip_what(pose)
	var ge: Array = _grip_entry(m, what, k) if what != "" else [{}, false]
	if not (ge[0] as Dictionary).is_empty():  # (the Developer's posed grip; the other hand's mirrored)
		key += "|" + (Livery.gun_of(m.livery, 0 if k == "l" else 1) if m.livery.has("rifle") else MechV3.RIFLE)  # (this hand's own gun: list item 40)
	if not _quats.has(key) and not (ge[0] as Dictionary).is_empty():
		# (by finger, not bone name: the F-4's right hand numbers them otherwise. The other hand: each segment's turn in the hand's frame
		# mirrored across x, then turned so its own rest segment lies along the posed one's mirror: its rest isn't the posed hand's mirror)
		var k0 := k if not ge[1] else ("r" if k == "l" else "l")
		var bs: Dictionary = ge[0].get("bones", {})
		var out: Array = (_posed_quats(m, k, pose) as Array).duplicate()
		if t.has(k0):
			var fi := 0
			for fname in ["thumb", "index", "middle", "ring", "pinky"]:
				var s0: Array = t[k0]["fingers"][fname]["segs"]
				var s1: Array = t[k]["fingers"][fname]["segs"]
				var gl := Basis.IDENTITY
				var gr_par := Basis.IDENTITY
				for j in 3:
					var nm := String(s0[j]["part"])
					if not bs.has(nm):
						break
					var qa: Array = bs[nm]["q"]
					var q0 := Quaternion(qa[0], qa[1], qa[2], qa[3]).normalized()
					gl = gl * Basis(q0)
					var q := q0
					if k != k0:
						var mx := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
						var d0 := _v(s0[j]["tail"]) - _v(s0[j]["head"])
						var d1 := (_v(s1[j]["tail"]) - _v(s1[j]["head"])).normalized()
						var dm := Vector3(-d0.x, d0.y, d0.z).normalized()
						var fix := Basis(Quaternion(d1, dm)) if d1.dot(dm) < 0.99999 else Basis.IDENTITY
						var gr := (mx * gl * mx).orthonormalized() * fix
						q = (gr_par.inverse() * gr).get_rotation_quaternion()
						gr_par = gr
					out[1 + fi * 3 + j] = q
				fi += 1
		_quats[key] = out
	if not _quats.has(key):
		_quats[key] = _posed_quats(m, k, pose)
	return _quats[key]


## A named pose's quats (data/tsf_hand_poses.json), built.
static func _posed_quats(m: MechModel, k: String, pose: String) -> Array:
	var t := table(m)
	var key := "%s|%s|%s|named" % [t.get("path", ""), k, pose]
	if not _quats.has(key):
		var side: Dictionary = t[k]
		var pl := _plane(m, k)
		var p: Dictionary = poses().get(pose, {})
		var out: Array = [Quaternion.IDENTITY]
		for fname in ["thumb", "index", "middle", "ring", "pinky"]:
			var fd: Dictionary = side["fingers"][fname]
			var fp: Dictionary = p.get(fname, {})
			var f: Dictionary = pl[fname]
			var h: Vector3 = f["h"]
			var a: Array = f["a"]
			var curl: Array = fp.get("curl", [])
			var sw := Quaternion.IDENTITY
			if fp.has("swing"):
				sw = Quaternion(_v(fd["swing_axis"]).normalized(), deg_to_rad(float(fp["swing"])))
			var parent := Quaternion.IDENTITY
			var acc := 0.0
			for j in 3:
				# (a finger left out of the pose keeps the rest's curl, laid in its plane)
				acc += deg_to_rad(float(curl[j])) if curl.size() == 3 else (float(a[j]) - (float(a[j - 1]) if j > 0 else 0.0))
				var g := sw * Quaternion(h, acc - float(a[j])) * (f["fix"][j] as Quaternion)
				out.append(parent.inverse() * g)
				parent = g
		_quats[key] = out
	return _quats[key]


## The hand on the rifle node when it holds something (side k: "l" / "r"), for this rifle type: the wrist at the node, turned so the
## fist's hole lies along the grip's raked axis, the hand reaching forward along the barrel, the palm toward the body.
static func grip_xf(m: MechModel, k: String, rtype: String) -> Transform3D:
	var side: Dictionary = table(m)[k]
	var fist := posed_fist(m, k)
	var a: Vector3 = fist[1]
	var p := _v(side["palm_dir"])
	p = (p - a * p.dot(a)).normalized()
	var n := a.cross(p)
	var c: Vector3 = fist[0]
	var curl_side := 1.0  # (which way the fingers close across the palm: a curl is positive toward hinge x finger, so a x p, n itself)
	var gb := Basis(Vector3.RIGHT, -float(WeaponMeshes.info(rtype, "rake", 0.0)))
	var fwd := gb * Vector3.FORWARD
	var ga := gb.y
	var inward := 1.0 if k == "l" else -1.0  # (the palm toward the body: +x for the left hand, -x the right)
	if signf(curl_side * ga.cross(fwd).x) != inward:
		ga = -ga
	var src := Basis(a, p, a.cross(p))
	var dst := Basis(ga, fwd, ga.cross(fwd))
	return Transform3D(dst * src.inverse(), Vector3.ZERO)


## The Type-65 down through a finger hand's fist (MechV3.hold_knife), metres down the grip from where the old fist held it: the
## Developer 2026-11-12: "knife held too low", the fist down the handle with most of it standing out above the thumb. Now the
## pommel KNIFE_TOP above the fist's thumb side (posed_fist "knife": its middle and reach), the fist round the top of the handle.
const KNIFE_TOP := 0.12


static func knife_drop(m: MechModel) -> float:
	if not has(m):
		return 0.0
	var pommel: float = -(MechV3.knife()[0] as ArrayMesh).get_aabb().position.y  # (above the knife's grip point, turned point down)
	var below := absf(MechV3.SWORD_FIST.y) * MechModel.RIFLE_MESH_SCALE  # (the fist's middle under the grip point, grip_offset)
	return maxf(pommel + below - (float(posed_fist(m, "r", "knife")[2]) + KNIFE_TOP), 0.0)


## Where the weapons in a hand move to on a model with these hands (0 on any other): from where the rifle's grip sits by the wrist
## (WeaponMeshes "grip", the old fists' middle MechV3.SWORD_FIST under its top) out to the fist's hole in grip_xf. Mirrored for the
## left so both hands match.
## gun: the rifle itself, its pistol grip up into the fist as far as it goes (the index finger's side of the fist GUN_GAP under the
## grip's top, the receiver), where the old fists' middle sat low on it; the sword and the knife keep the old fists' middle, their
## handles running on through the fist.
const GUN_GAP := 0.03  # m between the fist's top and the receiver


static func grip_offset(m: MechModel, rtype: String, left: bool, gun := false) -> Vector3:
	if not has(m):
		return Vector3.ZERO
	var g0: Vector3 = WeaponMeshes.info(rtype, "grip", Vector3(0, 0.82, -0.2))
	var gb := Basis(Vector3.RIGHT, -float(WeaponMeshes.info(rtype, "rake", 0.0)))
	var old := (g0 + gb * MechV3.SWORD_FIST) * MechModel.RIFLE_MESH_SCALE
	if gun:
		old = g0 * MechModel.RIFLE_MESH_SCALE - gb.y * (float(posed_fist(m, "r", "gun")[2]) + GUN_GAP)
	var d := grip_xf(m, "r", rtype) * (posed_fist(m, "r")[0] as Vector3) - old
	return Vector3(-d.x, d.y, d.z) if left else d


## The fist's hole closed on a grip (the "sword" pose, a full fist; the gun's fingers close the same but the trigger finger), in the hand's
## frame: [its middle, its axis, how far the fist reaches from its middle along the axis on the index finger's side, its radius, the axis the index finger's way]. From the posed fingers, not the model's rest (its two hands were curled unalike): the four fingers'
## joints in the pose, seen down their mean hinge, a circle through them (tools/blender/f4_game_export.py fits the rest's the same way).
static var _fists := {}


static func posed_fist(m: MechModel, k: String, pose := "sword") -> Array:
	var key := "%s|%s|%s" % [table(m).get("path", ""), k, pose]
	if _fists.has(key):
		return _fists[key]
	var side: Dictionary = table(m)[k]
	var bones := _bones(side)
	var qs := _posed_quats(m, k, pose)  # (the named pose's fist, not a posed grip's: the gun's place on the hand is fixed off it, grip_offset)
	var gx: Array = [Transform3D.IDENTITY]
	for b in range(1, bones.size()):
		var par: int = bones[b][1]
		gx.append((gx[par] as Transform3D) * Transform3D(Basis(qs[b] as Quaternion), (bones[b][2] as Vector3) - (bones[par][2] as Vector3)))
	var pts: Array[Vector3] = []
	var ax := Vector3.ZERO
	var b0 := 4  # (the index's first bone: the thumb's three come first, _bones)
	for fname in ["index", "middle", "ring", "pinky"]:
		var fd: Dictionary = side["fingers"][fname]
		ax += (_plane(m, k)[fname]["h"] as Vector3)
		for j in 3:
			var sg: Dictionary = fd["segs"][j]
			var g: Transform3D = gx[b0 + j]
			pts.append(g.origin)
			pts.append(g * (_v(sg["tail"]) - _v(sg["head"])))
		b0 += 3
	ax = ax.normalized()
	var o := Vector3.ZERO
	for q in pts:
		o += q
	o /= float(pts.size())
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u)
	# (the least-squares circle: 2 pu cu + 2 pw cw + cc = pu^2 + pw^2, its normal equations solved by Cramer's rule)
	var M := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	var r := [0.0, 0.0, 0.0]
	for q in pts:
		var row := [2.0 * (q - o).dot(u), 2.0 * (q - o).dot(w), 1.0]
		var rhs := pow((q - o).dot(u), 2.0) + pow((q - o).dot(w), 2.0)
		for i in 3:
			for j in 3:
				M[i][j] += row[i] * row[j]
			r[i] += row[i] * rhs
	var det := func(A: Array) -> float:
		return A[0][0] * (A[1][1] * A[2][2] - A[1][2] * A[2][1]) - A[0][1] * (A[1][0] * A[2][2] - A[1][2] * A[2][0]) + A[0][2] * (A[1][0] * A[2][1] - A[1][1] * A[2][0])
	var dm: float = det.call(M)
	var sol := [0.0, 0.0, 0.0]
	for c in 3:
		var Mc := [M[0].duplicate(), M[1].duplicate(), M[2].duplicate()]
		for i in 3:
			Mc[i][c] = r[i]
		sol[c] = det.call(Mc) / dm if absf(dm) > 1e-9 else 0.0
	var mid := o + u * float(sol[0]) + w * float(sol[1])
	# (the index finger's side: which way along the axis the index lies from the pinky; its reach, the farthest of its joints)
	var ip: Array = pts.slice(0, 6)
	var pp: Array = pts.slice(18, 24)
	var si := 0.0
	for q in ip:
		si += (q - mid).dot(ax)
	for q in pp:
		si -= (q - mid).dot(ax)
	var reach := 0.0
	for q in ip:
		reach = maxf(reach, (q - mid).dot(ax) * signf(si))
	var rad := sqrt(maxf(float(sol[2]) + float(sol[0]) * float(sol[0]) + float(sol[1]) * float(sol[1]), 0.0))
	_fists[key] = [mid, ax, reach, rad, ax * signf(si)]
	return _fists[key]


## One hand baked rigid in a pose (the cockpit's hands, FpArms, the Developer 2026-11-12: "improve first person cockpit wrists and
## hands for swords, its the old model and very ugly"): the model's own palm and fingers (meshes as in build) turned to the pose, one
## mesh in the hand's frame (the wrist at the origin), with posed_fist's hole for placing it on a grip. Null on a model with no table.
static func baked(m: MechModel, meshes: Dictionary, k: String, pose := "sword") -> ArrayMesh:
	var t := table(m)
	if t.is_empty() or not meshes.has("hand" + k):
		return null
	return baked_q(m, meshes, k, pose_quats(m, k, pose))


## baked with each bone's turn given (qs: as pose_quats; the cockpit's own copy of a grip, FpArms).
static func baked_q(m: MechModel, meshes: Dictionary, k: String, qs: Array) -> ArrayMesh:
	var t := table(m)
	if t.is_empty() or not meshes.has("hand" + k):
		return null
	var bones := _bones(t[k])
	var gx: Array = [Transform3D.IDENTITY]
	for b in range(1, bones.size()):
		var par: int = bones[b][1]
		gx.append((gx[par] as Transform3D) * Transform3D(Basis(qs[b] as Quaternion), (bones[b][2] as Vector3) - (bones[par][2] as Vector3)))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	for bi in bones.size():
		var part: String = "hand" + k if bi == 0 else String(bones[bi][0])
		if meshes.has(part):
			var xf: Transform3D = (gx[bi] as Transform3D) * Transform3D(Basis.IDENTITY, -(bones[bi][2] as Vector3))
			MechV2.append_mesh(["g", meshes[part], xf, Color.WHITE, true], verts, norms, cols, uvs, idx, uv2s, c0)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, MechModel.CUSTOM0_FLAGS)
	return am


## The skinned hands, made with the model (MechV3, in place of the rigid "hand<side>" parts): meshes the model's parts ("hand<side>",
## "fing<side><finger><segment>", in the hand's frame). The material is the armour's (MechModel._merge_parts: "finger_mis").
static func build(m: MechModel, meshes: Dictionary) -> void:
	var t := table(m)
	var hs: Array = []
	var mis: Array = []
	for i in 2:
		var k := "l" if i == 0 else "r"
		if not meshes.has("hand" + k):
			return
		var bones := _bones(t[k])
		var sk := Skeleton3D.new()
		sk.name = "fingers"
		for b: Array in bones:
			var bi := sk.add_bone(b[0])
			var par: int = b[1]
			if par >= 0:
				sk.set_bone_parent(bi, par)
			sk.set_bone_rest(bi, Transform3D(Basis.IDENTITY, (b[2] as Vector3) - ((bones[par][2] as Vector3) if par >= 0 else Vector3.ZERO)))
		sk.reset_bone_poses()
		var key := "%d|%s" % [(meshes["hand" + k] as Object).get_instance_id(), k]
		if not _built.has(key):
			_built[key] = _skinned(meshes, bones, k)
		var mi := MeshInstance3D.new()
		mi.name = "hand"
		mi.mesh = _built[key][0]
		mi.skin = _built[key][1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sk.add_child(mi)
		mi.skeleton = NodePath("..")  # (its skeleton, the parent: a new MeshInstance3D's path is empty, and with no skeleton it never bends)
		var holder := Node3D.new()
		holder.name = "finger_hand"
		holder.add_child(sk)
		m.hands[i].add_child(holder)
		mis.append(mi)
		hs.append({"node": holder, "sk": sk, "k": k, "on": "bare", "pose": "", "from": [], "cur": [], "t": 1.0, "xf_from": Transform3D.IDENTITY})
	m.style_state["finger_hands"] = hs
	m.style_state["finger_mis"] = mis


## One hand's mesh, skinned: each part's triangles (MechV2.append_mesh: the colours, the bake's UVs, the surface detail) on its bone,
## and its Skin (each bone bound at its rest).
static func _skinned(meshes: Dictionary, bones: Array, k: String) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var bw := PackedInt32Array()
	var ww := PackedFloat32Array()
	var skin := Skin.new()
	var glob := []  # (each bone's rest in the hand's frame: its head, no turn)
	for bi in bones.size():
		var part: String = "hand" + k if bi == 0 else String(bones[bi][0])
		glob.append(bones[bi][2])
		skin.add_named_bind(bones[bi][0], Transform3D(Basis.IDENTITY, -(bones[bi][2] as Vector3)))
		if not meshes.has(part):
			continue
		var n0 := verts.size()
		MechV2.append_mesh(["g", meshes[part], Transform3D.IDENTITY, Color.WHITE, true], verts, norms, cols, uvs, idx, uv2s, c0)
		for j in verts.size() - n0:
			bw.append_array([bi, 0, 0, 0])
			ww.append_array([1.0, 0.0, 0.0, 0.0])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_BONES] = bw
	a[Mesh.ARRAY_WEIGHTS] = ww
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, MechModel.CUSTOM0_FLAGS)
	return [am, skin]


static func _gun_pose(m: MechModel, i: int) -> String:
	if m.reloading(i):
		return "reload"
	if i == 1 and (m.gun_two_hand or m.rifle_two_hand) and m._two_k > 0.0 and grip_data(m).has("gun2h_r"):
		return "gun2h"
	return "gun"


## What hand i holds: [where ("bare": its bare-hand node, "grip": the rifle node), the pose].
static func _hold(m: MechModel, i: int, gun: MeshInstance3D) -> Array:
	var rn: Node3D = m.rifles[i]
	if i == 0 and (m.gun_two_hand or m.rifle_two_hand) and m._two_k > 0.0 and m.hands[0].visible:  # (the AC Type 87 held two-handed too)
		return ["bare", "support"]  # (the Type 87 Support's fore-end in the cupped left hand: MechModel._support_fist turns it palm up)
	if m.hands[i].visible or not rn.visible:
		return ["bare", AS_BUILT]  # (the free hand exactly as modelled: the Developer 2026-11-12, "keep the hand pose the same")
	if m.knife_hand == i:
		return ["grip", "knife"]
	if gun and gun.visible:
		return ["grip", _gun_pose(m, i)]
	if i == 0 and m.sword_two_hand and m._sword_pose.has("half"):
		return ["grip", "support" if float(m._sword_pose.half) > 0.72 else "open"]
	return ["grip", "sword"]


## Every frame (MechV3 posing, close or not): each hand to where it should be and its pose; blended close up, snapped at range.
static func update(m: MechModel, delta: float) -> void:
	var hs: Array = m.style_state.get("finger_hands", [])
	if hs.is_empty():
		return
	var near := _near(m)
	for i in hs.size():
		var h: Dictionary = hs[i]
		var gun := MechV3._rifle_mesh(m.rifles[i])
		var want := _hold(m, i, gun)
		var node: Node3D = h["node"]
		var on_xf := Transform3D.IDENTITY
		if want[0] == "grip":
			# The fist axis and palm belong to the built skeleton. Refit only
			# when this hand changes rifle, including asymmetric loadouts.
			var rt := Livery.gun_of(m.livery, i) if m.livery.has("rifle") else MechV3.RIFLE
			if h.get("grip_type") != rt:
				h["grip_type"] = rt
				h["grip_basis"] = grip_xf(m, h["k"], rt)
			on_xf = _wrist(m, i, want[1], gun, h) * (h["grip_basis"] as Transform3D)
		if want[0] != h["on"] or node.get_parent() == null:
			var gx := node.global_transform if node.is_inside_tree() else Transform3D.IDENTITY
			var par: Node3D = m.rifles[i] if want[0] == "grip" else m.hands[i]
			node.get_parent().remove_child(node)
			par.add_child(node)
			h["on"] = want[0]
			h["xf_to"] = on_xf
			h["xf_from"] = par.global_transform.affine_inverse() * gx if near and node.is_inside_tree() else h["xf_to"]
			h["xt"] = 0.0
		elif not on_xf.is_equal_approx(h.get("xf_to", on_xf)):  # (the same hold, another place on it: gun <-> sword, a grip posed or not)
			h["xf_from"] = node.transform if near else on_xf
			h["xf_to"] = on_xf
			h["xt"] = 0.0
		if want[1] != h["pose"] and OS.get_cmdline_user_args().has("--handlog"):
			print("TSFHANDS %s %s -> %s %s near %s" % [m.style, h["k"], want[0], want[1], near])
		if want[1] != h["pose"]:
			h["from"] = (h["cur"] as Array).duplicate() if not (h["cur"] as Array).is_empty() else pose_quats(m, h["k"], want[1])
			h["pose"] = want[1]
			var pp := pose_positions(m, h["k"], want[1])  # (a posed grip's fingers where the Developer put them; else at their rest)
			var skp: Skeleton3D = h["sk"]
			for b in range(1, skp.get_bone_count()):
				skp.set_bone_pose_position(b, pp.get(b, skp.get_bone_rest(b).origin))
			h["t"] = 0.0 if near else 1.0
			if not near:
				_apply(h, pose_quats(m, h["k"], want[1]))
		if float(h["t"]) < 1.0:
			h["t"] = minf(1.0, float(h["t"]) + delta / BLEND)
			var s := smoothstep(0.0, 1.0, float(h["t"]))
			var to := pose_quats(m, h["k"], h["pose"])
			var fr: Array = h["from"]
			var cur := []
			for b in to.size():
				cur.append((fr[b] as Quaternion).slerp(to[b], s))
			_apply(h, cur)
		if float(h.get("xt", 1.0)) < 1.0:
			h["xt"] = minf(1.0, float(h["xt"]) + delta / BLEND) if near else 1.0
			var s2 := smoothstep(0.0, 1.0, float(h["xt"]))
			node.transform = (h["xf_from"] as Transform3D).interpolate_with(h["xf_to"], s2)
		elif node.transform != h.get("xf_to", node.transform):
			node.transform = h["xf_to"]


static func _apply(h: Dictionary, qs: Array) -> void:
	var sk: Skeleton3D = h["sk"]
	for b in qs.size():
		sk.set_bone_pose_rotation(b, qs[b])
	h["cur"] = qs


## Close enough for the fingers to move: within NEAR of the camera (zoomed in nearer).
static func _near(m: MechModel) -> bool:
	if not m.is_inside_tree():
		return false
	var cam := m.get_viewport().get_camera_3d()
	if cam == null:
		return false
	var d := cam.global_position.distance_to(m.global_position)
	if cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		d *= tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(FOV_REF) * 0.5)
	return d < NEAR



## The two-handed gun's support hand (MechModel._two_hand_arm, the Type 87 Support): the wrist goes where the cupped hand's palm
## sits under the fore-end, not the wrist itself (a long hand like the F-4's would hold the gun on its fingertips). Returns the world
## offset to take off the support point: the cup's middle (posed_fist "support") one cup radius above it, the hand turned as
## MechModel._support_fist turns it (its palm, +x, up the gun's y; its fingers, -y, across the underside and up the barrel); the
## point itself in under the fore-end's middle (its "two_support" sits out to the left of it, where the old box hand's wrist went).
static func support_shift(m: MechModel, gun: Node3D, support: Vector3) -> Vector3:
	if not has(m) or m.hands.is_empty():
		return Vector3.ZERO
	var cup := posed_fist(m, "l", "support")
	var gb := gun.global_basis.orthonormalized()
	var n := gb.y
	var f := gb.x + (-gb.z) * 0.5
	f = (f - n * f.dot(n)).normalized()
	var hw := Basis(n, -f, n.cross(-f))
	var sc := (m.hands[0] as Node3D).global_basis.x.length()
	return (hw * (cup[0] as Vector3) - n * float(cup[3])) * sc - gun.global_basis * Vector3(support.x, 0.0, 0.0)
