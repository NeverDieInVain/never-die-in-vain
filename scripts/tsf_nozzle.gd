class_name TsfNozzle
## A custom TSF's nozzle adjust (0.7.10, C_C's request: tilted / rotated jump units): where each unit's exhaust plume sits and
## which way it points, over what the model's JOINT_nozzlel / r says. tsf.json:
##   "nozzle": {"r": {"x": 0, "y": 0, "z": 0, "pitch": 0, "yaw": 0, "size": 1,
##     "roll": 0, "width": 1, "thickness": 1}, "l": {...}}
## Every key optional. x / y / z: metres, out from the machine's middle / up / back, added to the nozzle joint's place (unit frame).
## pitch / yaw: degrees, the tip up / outward. size: the plume's width and length, a multiple. roll (0.7.11, Mr.Wasp's request: the
## F-15's and the Type-94's plume is flat, and nothing lined it up with a slot that isn't level): degrees round the plume's own length,
## its outer edge up. width / thickness: the plume across the unit and through it, multiples of the base's own (a round one's too). One side given: the other is its
## mirror (the same numbers: "out" is out on each side), as the builder's one set of sliders. The model's own empty JOINT_nozzle
## empty rotated (not an armature bone) points the plume the way it points (rig "nozzle_dir", the right unit's, written by the builder).
## Built into MechModel.nozzle_fx (rig "nozzle_fx"): per unit [offset, basis, size, basis * the roll * the flame's turn, the model's turn alone,
## width, thickness].
## Built-in machines have none: their flames are placed as ever.

const KEYS := ["x", "y", "z", "pitch", "yaw", "size", "roll", "width", "thickness"]
const LIMITS := {"x": Vector2(-3, 3), "y": Vector2(-3, 3), "z": Vector2(-3, 3), "pitch": Vector2(-60, 60), "yaw": Vector2(-60, 60), "size": Vector2(0.4, 2.5),
	"roll": Vector2(-90, 90), "width": Vector2(0.2, 4), "thickness": Vector2(0.2, 4)}
const NEUTRAL := {"x": 0.0, "y": 0.0, "z": 0.0, "pitch": 0.0, "yaw": 0.0, "size": 1.0, "roll": 0.0, "width": 1.0, "thickness": 1.0}


## One side's values from JSON: only the known keys, numbers, clamped. {} if none.
static func clean(v) -> Dictionary:
	var out := {}
	if not v is Dictionary:
		return out
	for k: String in KEYS:
		if (v as Dictionary).has(k) and ((v[k] is float) or (v[k] is int)):
			var lim: Vector2 = LIMITS[k]
			out[k] = clampf(float(v[k]), lim.x, lim.y)
	return out


## tsf.json's "nozzle": {"l": {...}, "r": {...}} (a side left out is the other's), each side's full set. {} for none.
static func parse(d) -> Dictionary:
	if not d is Dictionary:
		return {}
	var l := clean((d as Dictionary).get("l", null))
	var r := clean((d as Dictionary).get("r", null))
	if l.is_empty() and r.is_empty():
		return {}
	if l.is_empty():
		l = r
	if r.is_empty():
		r = l
	return {"l": _full(l), "r": _full(r)}


static func _full(s: Dictionary) -> Dictionary:
	var o := NEUTRAL.duplicate()
	for k in s:
		o[k] = s[k]
	return o


## For the file: a side's values less the neutral ones.
static func json(nz: Dictionary) -> Dictionary:
	var out := {}
	for sd: String in ["l", "r"]:
		if not nz.has(sd):
			continue
		var o := {}
		for k: String in KEYS:
			var v := float(nz[sd].get(k, NEUTRAL[k]))
			if absf(v - float(NEUTRAL[k])) > 0.0005:
				o[k] = snappedf(v, 0.001)
		if not o.is_empty():
			out[sd] = o
	return out


## MechModel.nozzle_fx: per unit (0 left, 1 right) [offset, basis, size, basis * the roll * the flame's turn, the model's turn
## alone, width, thickness], or [] when
## nothing is set (the flames placed as a built-in machine's). dir: the right unit's exhaust direction from the model (unit frame), or null.
static func fx(nz: Dictionary, dir) -> Array:
	var has_dir: bool = dir is Vector3 and (dir as Vector3).length_squared() > 1e-6 and (dir as Vector3).normalized().distance_to(Vector3(0, 0, 1)) > 0.001
	if nz.is_empty() and not has_dir:
		return []
	var turn := Basis(Vector3.RIGHT, deg_to_rad(90.0))  # (the flame cone's own: its length along the unit's +z)
	var out := []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var s: Dictionary = (nz.get("l" if i == 0 else "r", NEUTRAL) as Dictionary) if not nz.is_empty() else NEUTRAL
		var b0 := Basis.IDENTITY
		if has_dir:
			var dv: Vector3 = (dir as Vector3).normalized()
			b0 = Basis(Quaternion(Vector3(0, 0, 1), Vector3(dv.x * side, dv.y, dv.z)))
		var ba := Basis(Vector3.UP, deg_to_rad(float(s["yaw"])) * side) * Basis(Vector3.RIGHT, -deg_to_rad(float(s["pitch"])))
		var b := ba * b0
		var roll := Basis(Vector3.BACK, deg_to_rad(float(s["roll"])) * side)  # (round the plume's own way: where it points is as it was)
		out.append([Vector3(float(s["x"]) * side, float(s["y"]), float(s["z"])), b, float(s["size"]), b * roll * turn, b0, float(s["width"]), float(s["thickness"])])
	return out
