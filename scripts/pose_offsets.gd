class_name PoseOffsets
## POSE FIXES (the Developer 2026-12-04: "someone play testing could see 'ah this shield is held upside down' jump into pose
## studio, fix it, save their offset changes as their own mod, enable their own mod, and its fixed"): data/pose_offsets.json,
## extra turns and moves on a machine's parts, laid on top of the game's own pose every time it's posed (MechModel._pose).
## The game ships the file empty; the Pose Lab's SAVE TO <NAME> MOD writes a whole one into a mod (docs/MODDING.md).
##
##   { "format": 1, "<style>": { "<left>|<right>": { "<part>": {"pos": [x,y,z], "rot": [x,y,z,w]} } } }
##   style: the machine's (MechModel.style: f4, f15, k89...). left / right: what each hand holds as the machine shows it
##   (hand_kind: empty, gun, sword, shield). part: the Pose Lab's joint keys (nodes()): hips, torso, head, arm/fore/hand/
##   thigh/shin/foot/unit/palm/pad + l/r, gun l/r, sword, sword2, shield, the pylon parts. Each the part's own (local) change:
##   its place and turn = the game's * this.
## Only machines whose style has an entry pay anything (one look-up a pose otherwise). Fingers aren't covered (TsfHands
## blends them itself). The fix holds in every action with that loadout (blocking, swinging): set it in the READY pose.

const PATH := "res://data/pose_offsets.json"
const FORMAT := 1

static var raw := {}  # the file as JSON (what a save writes back, with its changes)
static var fixes := {}  # style -> loadout -> part -> Transform3D
static var _read := false


static func _ensure() -> void:
	if _read:
		return
	_read = true
	raw = {"format": FORMAT}
	if FileAccess.file_exists(PATH):
		var d: Variant = Mods.read_json(PATH)
		if d is Dictionary:
			raw = d
	_parse()


static func _parse() -> void:
	fixes = {}
	for style in raw:
		if not raw[style] is Dictionary:
			continue
		var per := {}
		for load_key in raw[style]:
			var parts := {}
			var src = raw[style][load_key]
			if not src is Dictionary:
				continue
			for part in src:
				var e = src[part]
				if e is Dictionary:
					parts[part] = xf_of(e)
			if not parts.is_empty():
				per[load_key] = parts
		if not per.is_empty():
			fixes[style] = per


static func xf_of(e: Dictionary) -> Transform3D:
	var p: Array = e.get("pos", [0, 0, 0])
	var r: Array = e.get("rot", [0, 0, 0, 1])
	if p.size() < 3 or r.size() < 4:
		return Transform3D.IDENTITY
	return Transform3D(Basis(Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3])).normalized()), Vector3(float(p[0]), float(p[1]), float(p[2])))


static func entry_of(t: Transform3D) -> Dictionary:
	var q := t.basis.orthonormalized().get_rotation_quaternion()
	return {"pos": [snappedf(t.origin.x, 0.0001), snappedf(t.origin.y, 0.0001), snappedf(t.origin.z, 0.0001)],
		"rot": [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)]}


## What hand i holds as the machine shows it now: shield, sword, gun or empty.
static func hand_kind(m: MechModel, i: int) -> String:
	var sh: Node3D = m.style_state.get("v3_shield")
	if sh != null and sh.visible and m.shield_side == i:
		return "shield"
	var sw := m.sword_node()
	if sw != null and sw.visible and m.sword_hand == i:
		return "sword"
	if i == 0:
		var sw2 := m.sword2_node()
		if sw2 != null and sw2.visible:
			return "sword"
	if i < m.rifles.size() and (m.rifles[i] as Node3D).visible:
		var g := MechV3._rifle_mesh(m.rifles[i])
		if g != null and g.visible:
			return "gun"
	return "empty"


static func loadout(m: MechModel) -> String:
	return hand_kind(m, 0) + "|" + hand_kind(m, 1)


## The parts a fix can move, by the Pose Lab's joint keys.
static func nodes(m: MechModel) -> Dictionary:
	var out := {"hips": m.hips, "torso": m.torso, "head": m.head}
	for i in 2:
		var k := "l" if i == 0 else "r"
		for pair in [["arm", m.arms], ["fore", m.forearms], ["hand", m.rifles], ["thigh", m.legs], ["shin", m.shins], ["foot", m.feet],
				["unit", m.units], ["palm", m.hands]]:
			if i < (pair[1] as Array).size():
				out[pair[0] + k] = pair[1][i]
		if i < m.rifles.size():
			out["gun" + k] = MechV3._rifle_mesh(m.rifles[i])
	out["sword"] = m.sword_node()
	out["sword2"] = m.sword2_node()
	out["shield"] = m.style_state.get("v3_shield")
	var pads: Array = m.style_state.get("v3_pads", [])
	var pgs: Array = m.style_state.get("v3_t87", [])
	var pms: Array = m.style_state.get("v3_pint", [])
	for i in 2:
		var k := "l" if i == 0 else "r"
		if i < pads.size():
			out["pad" + k] = pads[i]
		if i < pgs.size() and pgs[i] is Node3D:
			out["pylgun" + k] = pgs[i]
		if i < pms.size():
			var pm: Dictionary = pms[i]
			if pm.has("l1"):
				out["pylarm1" + k] = pm.get("l1")
				out["pylarm2" + k] = pm.get("l2")
				out["pylplate" + k] = pm.get("slide")
			if String(pm.get("jian", "")) == "sword":
				out["swhinge" + k] = pm.get("link")
				out["swplate" + k] = pm.get("slide")
				out["swpyl" + k] = pm.get("sword")
	return out


## The fixes for this machine as it is now (part -> Transform3D), or {}.
static func current(m: MechModel) -> Dictionary:
	_ensure()
	var per = fixes.get(m.style)
	return per.get(loadout(m), {}) if per != null else {}


## MechModel._pose's end: each fixed part moved on from where the game just put it (undone at the next pose's start).
static func apply(m: MechModel) -> void:
	_ensure()
	var per = fixes.get(m.style)
	if per == null:
		return
	var key := loadout(m)
	var parts = per.get(key)
	if parts == null:
		return
	if m._poff_key != key:
		m._poff_key = key
		m._poff_nodes = nodes(m)
	for part in parts:
		var n = m._poff_nodes.get(part)
		if n is Node3D and is_instance_valid(n):
			m._poff_undo.append([n, (n as Node3D).transform])
			(n as Node3D).transform = (n as Node3D).transform * (parts[part] as Transform3D)


## MechModel._pose's start: every part back where the game had it (a part the pose doesn't set would gain the fix twice).
static func restore(m: MechModel) -> void:
	for i in range(m._poff_undo.size() - 1, -1, -1):
		var e: Array = m._poff_undo[i]
		if is_instance_valid(e[0]):
			(e[0] as Node3D).transform = e[1]
	m._poff_undo.clear()


## The Pose Lab's save: this style and loadout's parts set to these (part -> Transform3D; identity ones dropped). The whole
## file as text, and the game's copy in memory changed too (so the next machine built shows it).
static func set_fixes(style: String, load_key: String, parts: Dictionary) -> String:
	_ensure()
	var per: Dictionary = raw.get(style, {}) if raw.get(style) is Dictionary else {}
	var out := {}
	for part in parts:
		var t: Transform3D = parts[part]
		if not t.is_equal_approx(Transform3D.IDENTITY):
			out[part] = entry_of(t)
	if out.is_empty():
		per.erase(load_key)
	else:
		per[load_key] = out
	if per.is_empty():
		raw.erase(style)
	else:
		raw[style] = per
	raw["format"] = FORMAT
	_parse()
	return JSON.stringify(raw, "\t", true) + "\n"
