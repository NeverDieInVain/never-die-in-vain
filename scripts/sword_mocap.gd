class_name SwordMocap
## Motion-captured sword moves (the Developer 2026-11-21: "show our TSF with a 2h sword", off Mixamo's two-handed Great
## Sword Slash): a clip's keys (tools/blender/mocap_sword_keys.py -> assets/anim/mocap/<name>.json) turned into SwordMoves
## poses on this machine: the upper hand's place from the shoulders scaled from the human's arm to this one's, the blade's
## line and edge as captured, the chest's turn, lean and crouch (kept within what the TSF's waist will do). The hips' turn
## ("hy") is the whole machine's: SwordCqb turns the hull with it.

const DIR := "res://assets/anim/mocap/%s.json"
const DIR_GROUND := "res://assets/anim/%s.json"  # ("ground/<clip>": THE GROUND SWORD STYLE's, SwordGround)
const SLOW := 1.3  # (a 20 m machine: the human clip played this much slower)
const BLEND_IN := 0.05  # (of the move: from wherever the sword was into the clip's first key)
const BLEND_OUT := 0.92  # (and from here back into the guard)
const TWIST_MAX := 55.0
const LEAN := Vector2(-15.0, 35.0)
const CROUCH_K := 1.3

static var _clips := {}
static var current := "great_sword_slash"  # (the clip the "mocap" act plays)


static func clip(name: String) -> Dictionary:
	if not _clips.has(name):
		_clips[name] = _load(name)
	return _clips[name]


## THE 360 SLASH's clips (Codex's GS_*_spin, the Developer 2026-12-15: "wire it in"; "I hold down Q+E and I spin for a few
## seconds, tapping q+E just does the move as is"). "<style>_spin" is the clip as authored, its last key held SPIN_PAD keys more so
## the blend back to the guard comes after the authored hold, not through it. Two more are cut from it here, nothing new keyed:
## "<style>_spin_loop": one full turn, played over and over while the keys are held. It starts and ends on the clip's key SPIN_B
##   exactly (the pose the slash is in as the turn takes over, and the one the finish starts from), turning at one steady rate
##   (360 degrees in SPIN_TURN keys, on from SPIN_B's own facing); between, it leans SPIN_LIFE of the way into the clip's sweep
##   (keys SPIN_A..SPIN_B) and back, eased at both ends, so one turn runs into the next with no step in the pose or the speed
##   (the Developer 2026-12-15: "make the repeat spins look a bit more seamlessly"; the first cut of it eased keys 11..25 at one
##   end only and turned at the clip's own uneven rate). On the spot (no travel).
## "<style>_spin_end": the clip from SPIN_B on (the catch, the plant and the held finish), after the last turn.
## A "_left" on any of them: the companion file's (the other hand: the second sword's, the gun's), cut the same way.
## Each carries its own blend in / out ("b_in", "b_out": none inside the spinning).
const SPIN_A := 13
const SPIN_B := 22
const SPIN_TURN := 13  # keys a turn held on (0.43 s: the clip's own rate at SPIN_B)
const SPIN_LIFE := 0.5
const SPIN_PAD := 3


static func _load(name: String) -> Dictionary:
	var file := name
	var part := ""
	var spin := false
	if name.begins_with("ground/"):
		var base := name.trim_suffix("_left")
		for sfx: String in ["_loop", "_end"]:
			if base.ends_with("_spin" + sfx):
				part = sfx
				base = base.trim_suffix(sfx)
		spin = base.ends_with("_spin")
		if spin:
			file = base + ("_left" if name.ends_with("_left") else "")
	var f := FileAccess.open((DIR_GROUND if name.begins_with("ground/") else DIR) % file, FileAccess.READ)
	if f == null:
		return {}
	var c: Dictionary = JSON.parse_string(f.get_as_text())
	return _spin_part(c, part) if spin else c


static func _key_lerp(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k: String in a:
		if a[k] is Array:
			var r := []
			for i in (a[k] as Array).size():
				r.append(lerpf(float(a[k][i]), float(b[k][i]), t))
			o[k] = r
		else:
			o[k] = lerpf(float(a[k]), float(b[k]), t)
	return o


static func _spin_part(c: Dictionary, part: String) -> Dictionary:
	var ks: Array = c["keys"]
	var n := ks.size() - 1
	if n < SPIN_B + 1:
		return c
	var out := c.duplicate()
	var keys := []
	var lv: Array = c.get("live", [0.1, 0.5])
	if part == "_loop":
		var seam: Dictionary = ks[SPIN_B]
		for j in SPIN_TURN + 1:
			var t := float(j) / float(SPIN_TURN)
			var x := float(SPIN_A) + t * float(SPIN_B - SPIN_A)
			var i0 := mini(int(x), SPIN_B - 1)
			var src := _key_lerp(ks[i0], ks[i0 + 1], x - float(i0))
			var k := _key_lerp(seam, src, SPIN_LIFE * sin(PI * t) * sin(PI * t))
			k["hy"] = float(seam["hy"]) + 360.0 * t
			k["rt"] = [0.0, 0.0]
			keys.append(k)
		out["chain"] = 2.0
		out["live"] = [0.0, 1.0]
		out["b_in"] = 0.0
		out["b_out"] = 2.0
	elif part == "_end":
		var m := n - SPIN_B
		var tot := float(m + SPIN_PAD)
		var r0: Array = ks[SPIN_B].get("rt", [0.0, 0.0])
		for j in m + 1 + SPIN_PAD:
			var k: Dictionary = (ks[mini(SPIN_B + j, n)] as Dictionary).duplicate()
			if k.has("rt"):
				k["rt"] = [float(k["rt"][0]) - float(r0[0]), float(k["rt"][1]) - float(r0[1])]
			keys.append(k)
		out["chain"] = clampf((float(c.get("chain", 0.8)) * n - SPIN_B) / tot, 0.05, 1.0)
		out["live"] = [0.0, maxf(float(lv[1]) * n - SPIN_B, 0.0) / tot]
		out["b_in"] = 0.0
		out["b_out"] = float(m) / tot
	else:
		var tot := float(n + SPIN_PAD)
		for j in n + 1 + SPIN_PAD:
			keys.append(ks[mini(j, n)])
		out["chain"] = float(c.get("chain", 0.8)) * n / tot
		out["live"] = [float(lv[0]) * n / tot, float(lv[1]) * n / tot]
		out["b_out"] = float(n) / tot
	out["keys"] = keys
	return out


## A clip's blend in from where the sword was and out into the guard, of the move (its own, or BLEND_IN / BLEND_OUT).
static func blends(name: String) -> Vector2:
	var c := clip(name)
	return Vector2(float(c.get("b_in", BLEND_IN)), float(c.get("b_out", BLEND_OUT)))


static func length(name: String) -> float:
	var c := clip(name)
	if c.is_empty():
		return 0.5
	return float((c["keys"] as Array).size() - 1) / float(c["fps"]) * float(c.get("slow", SLOW))  # (a clip may carry its own)


## The clip's keys at u (0..1), blended between frames.
static func _sample(name: String, u: float) -> Dictionary:
	var ks: Array = clip(name)["keys"]
	var x := clampf(u, 0.0, 1.0) * float(ks.size() - 1)
	var i := mini(int(x), ks.size() - 2)
	var t := x - float(i)
	var a: Dictionary = ks[i]
	var b: Dictionary = ks[i + 1]
	var v := func(k: String) -> Vector3:
		return Vector3(a[k][0], a[k][1], a[k][2]).lerp(Vector3(b[k][0], b[k][1], b[k][2]), t)
	return {"o": v.call("o"), "d": v.call("d").normalized(), "e": v.call("e"), "hy": lerpf(a["hy"], b["hy"], t),
		"tw": lerpf(a["tw"], b["tw"], t), "ln": lerpf(a["ln"], b["ln"], t), "cr": lerpf(a["cr"], b["cr"], t),
		"left": float(a.get("left", 1))}


## The feet (the Developer 2026-11-21: "follow the feet because otherwise its tippytoeing a lot"): leg i's (0 left, 1 right)
## ankle from its hip joint in leg lengths, in the hips' frame (x right, y up, -z forward), its turn on the hips and its pitch
## (deg, + left / + toe up); empty for a clip keyed without them.
## mirrored: the clip played on the other side (the left sword's cut, dual): the other leg's, turned over left for right.
static func foot(name: String, u: float, i: int, mirrored := false) -> Dictionary:
	var ks: Array = clip(name).get("keys", [])
	if ks.size() < 2 or not (ks[0] as Dictionary).has("fl"):
		return {}
	var x := clampf(u, 0.0, 1.0) * float(ks.size() - 1)
	var j := mini(int(x), ks.size() - 2)
	var t := x - float(j)
	var a: Dictionary = ks[j]
	var b: Dictionary = ks[j + 1]
	var s := "l" if (i == 0) != mirrored else "r"
	var fa: Array = a["f" + s]
	var fb: Array = b["f" + s]
	var an := Vector3(fa[0], fa[1], fa[2]).lerp(Vector3(fb[0], fb[1], fb[2]), t)
	var ya := float(a["y" + s])
	var yb := float(b["y" + s])
	if name in ["ground/2h_a", "ground/2h_b", "ground/2h_c", "ground/2h_fin"]:
		ya = _boot_turn(ya)
		yb = _boot_turn(yb)
	var yw := lerpf(ya, yb, t)
	if mirrored:
		an.x = -an.x
		yw = -yw
	return {"a": an, "y": yw, "p": lerpf(a["p" + s], b["p" + s], t)}


## How much the clip has the legs: eased in and out with the move.
static func leg_w(u: float, name := "") -> float:
	var io := blends(name) if name != "" else Vector2(BLEND_IN, BLEND_OUT)
	if u < io.x:
		return SwordMoves.soft(u / io.x)
	if u > io.y and io.y < 1.0:
		return 1.0 - SwordMoves.soft((u - io.y) / (1.0 - io.y))
	return 1.0


## The hips' travel from the move's start, [right, forward] in leg lengths in the start's facing.
static func root(name: String, u: float) -> Vector2:
	var ks: Array = clip(name).get("keys", [])
	if ks.size() < 2 or not (ks[0] as Dictionary).has("rt"):
		return Vector2.ZERO
	var x := clampf(u, 0.0, 1.0) * float(ks.size() - 1)
	var j := mini(int(x), ks.size() - 2)
	var a: Array = ks[j]["rt"]
	var b: Array = ks[j + 1]["rt"]
	return Vector2(a[0], a[1]).lerp(Vector2(b[0], b[1]), x - float(j))


## The hull's turn (degrees, + left) from the move's start at u.
static func hull_yaw(name: String, u: float) -> float:
	return 0.0 if clip(name).is_empty() else float(_sample(name, u)["hy"])


static func pose_at(m: MechModel, name: String, u: float) -> Dictionary:
	var k := _sample(name, u)
	var mid := (m.shoulder(-1.0) + m.shoulder(1.0)) * 0.5
	var reach := (m.rig["elbow"] as Vector3).length() + m._grip.length()
	var d: Vector3 = k["d"]
	return {"f": mid + (k["o"] as Vector3) * reach, "yaw": rad_to_deg(atan2(-d.x, -d.z)), "pitch": rad_to_deg(asin(clampf(d.y, -1.0, 1.0))),
		"edge": k["e"], "twist": clampf(k["tw"], -TWIST_MAX, TWIST_MAX), "lean": clampf(k["ln"], LEAN.x, LEAN.y),
		"crouch": clampf(float(k["cr"]) * CROUCH_K, 0.0, 1.0), "left": k["left"]}


## SwordMoves' pose for the "mocap" act: eased in from where the sword was, out into the guard.
## left_raw: a companion clip keyed for the left hand as it is (the 360 slash's second sword): turned into the right hand's
## terms here, less the dual spread, because the second sword's pose is mirrored and spread after (MechModel._sword_frame).
static func pose(from: Dictionary, rest: Dictionary, m: MechModel, name: String, u: float, left_raw := false) -> Dictionary:
	if clip(name).is_empty():
		return rest
	var p := pose_at(m, name, u)
	if left_raw:
		p = SwordMoves.unspread(SwordMoves.mirror(p))
	var io := blends(name)
	if u < io.x:
		return SwordMoves.lerp_pose(from, p, SwordMoves.soft(u / io.x))
	if u > io.y and io.y < 1.0:
		return SwordMoves.lerp_pose(p, rest, SwordMoves.soft((u - io.y) / (1.0 - io.y)))
	return p


## A rear-facing Mixamo foot can cross +/-180 between keys. Ease that
## twist to neutral before interpolating within the ankle's 50 degree limit.
static func _boot_turn(yaw: float) -> float:
	return clampf(yaw, -50.0, 50.0) * (1.0 - smoothstep(60.0, 160.0, absf(yaw)))
