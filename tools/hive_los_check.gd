extends SceneTree
## THE HIVE's laser umbrella, checked on the baked ground (docs/maps/hive_plan.md section 4): along each approach
## route, the share of the way a TSF is in plain sight of at least one Laser-class site (the zone's laser_* points,
## the eye EYE m up) at three heights: walking (head at 18 m), NOE (5 m off the ground + 18 m), hover (60 m).
## A straight sight line over the heightmap (no curvature, no BETA walls: a lower bound on exposure; laser_net.gd's
## own trace adds the earth's curve and the herd), only within RANGE m.
##
##   godot --headless --path . -s tools/hive_los_check.gd

const EYE := 6.0
const RANGE := 12000.0
const ROUTES := {
	"A south river bed": [[-15500, 2600], [-11000, 4600], [-6000, 5200], [-4997, 3499]],
	"B wreck line": [[0, 14600], [600, 11000], [2407, 8983], [-903, 5121]],
	"C quarry steps": [[14500, 9000], [12600, 10300], [7200, 6600], [5075, 2367]],
	"(open plain, straight in from the south)": [[0, 14600], [0, 2400]],
}
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var T = root.get_node("Terrain")
	T.set_zone("hive")
	var lasers: Array = []
	for k in T.points_by_role("laser"):
		var p: Dictionary = T.point(k)
		lasers.append(Vector3(float(p["x"]), float(p["y"]) + EYE, float(p["z"])))
	print("HIVE LOS: %d Laser-class sites, eye %.0f m, range %.0f m" % [lasers.size(), EYE, RANGE])
	for name in ROUTES:
		var pts: Array = ROUTES[name]
		var res := {"walk 18 m": [0, 0], "NOE +5 m": [0, 0], "hover 60 m": [0, 0]}
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := int(a.distance_to(b) / 100.0) + 1
			for s in n:
				var q := a.lerp(b, float(s) / n)
				var g: float = T.height(q.x, q.y)
				for mode in res:
					var h := 18.0 if mode == "walk 18 m" else (23.0 if mode == "NOE +5 m" else 60.0)
					var tgt := Vector3(q.x, g + h, q.y)
					var seen := false
					for l in lasers:
						if Vector2(l.x, l.z).distance_to(q) < RANGE and _clear(T, l, tgt):
							seen = true
							break
					res[mode][1] += 1
					if seen:
						res[mode][0] += 1
		var line := "  %-42s" % name
		for mode in res:
			line += "  %s exposed %3.0f%%" % [mode, 100.0 * res[mode][0] / maxf(res[mode][1], 1)]
		print(line)
	quit()
	return true


func _clear(T, a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var n := int(d / 25.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if T.height(p.x, p.z) > p.y:
			return false
	return true
