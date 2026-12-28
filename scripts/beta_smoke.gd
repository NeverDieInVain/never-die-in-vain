class_name BetaSmoke
extends RefCounted
## BETA smoke (the ARTILLERY's; any big BETA of a mod's may use it): where it lies now, on every machine, and whether a sight line
## goes through it. Asked by the wing's AI (Wingman._sight): it can't pick or shoot at what's in a bank or behind one.
## Costs one empty-array test when there is none.

const NEAR := 70.0  # m: this close you see each other through it anyway
const THICK := 14.0  # m of it on the line before it hides anything

static var live: Array = []  # [[id, the middle, radius], ...]


static func add(id: int, at: Vector3, r: float) -> void:
	drop(id)
	live.append([id, at + Vector3.UP * r * 0.2, r])


static func drop(id: int) -> void:
	for i in range(live.size() - 1, -1, -1):
		if int(live[i][0]) == id:
			live.remove_at(i)


static func hides(a: Vector3, b: Vector3) -> bool:
	var l := a.distance_to(b)
	if l < NEAR:
		return false
	var d := (b - a) / l
	for s in live:
		var c: Vector3 = s[1]
		var r := float(s[2])
		var t := (c - a).dot(d)
		var off2 := c.distance_squared_to(a + d * t)
		if off2 >= r * r:
			continue
		var h := sqrt(r * r - off2)
		if minf(t + h, l) - maxf(t - h, 0.0) > THICK:
			return true
	return false
