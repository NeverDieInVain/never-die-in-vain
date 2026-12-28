class_name FloatProbe
extends RefCounted
## THE FLOATING-ROCK PROBE (the Developer 2026-11-04: "check for any floating stones and rocks"): --float-probe[=s] (main.gd)
## s seconds into a mission (default 6) walks every static mesh and MultiMesh instance in the world (the props, the hive's
## rocks and wrecks, the site's plates, ground detail; not the BETA, the army, the wing, the fleet or the sky) and reports any
## whose whole underside stands clear of the ground under its footprint by more than GAP m: FLOAT lines, worst first, with the
## node, the instance, the place and the gap; FLOAT PROBE: n checked, n floating. Then quits.

const GAP := 0.6
## --float-probe-middle: the ground under the middle only (a piece hanging off a slope or an edge counts)
static var MIDDLE := "--float-probe-middle" in OS.get_cmdline_user_args()
const SKIP := ["Swarm", "Allies", "Wing", "Fleet", "ZoneFleet", "Sky", "Cockpit", "Hud", "HUD", "Weather", "Clouds", "Corpses",
	"FortClass", "HeavyLaser", "CarrierShip", "Escort_", "Wingman", "PilotMech", "LandingCraft", "Gore", "Bombing", "FrontLife"]


static func run(main) -> void:
	for fa in OS.get_cmdline_user_args():
		if fa.begins_with("--collide-probe="):
			_collide_probe(main, fa.get_slice("=", 1))
			return
	var out: Array = []  # [gap, where, node path, instance]
	var checked := 0
	var root: Node = main.world_root
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if _skipped(n, root) or not (n as Node3D).is_visible_in_tree():
			continue
		if n is MultiMeshInstance3D:
			var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null:
				continue
			var ab := mm.mesh.get_aabb()
			var gx := (n as Node3D).global_transform
			for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
				checked += 1
				var r := _gap(gx * mm.get_instance_transform(i), ab)
				if r[0] > GAP:
					out.append([r[0], r[1], str(root.get_path_to(n)), i])
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			checked += 1
			var r := _gap(mi.global_transform, mi.mesh.get_aabb())
			if r[0] > GAP:
				out.append([r[0], r[1], str(root.get_path_to(n)), -1])
	out.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	for k in mini(out.size(), 60):
		var o: Array = out[k]
		var w: Vector3 = o[1]
		LogBatch.out("FLOAT %.1f m over the ground at (%.0f, %.0f) y %.1f: %s%s" % [o[0], w.x, w.z, w.y, o[2], "" if int(o[3]) < 0 else " #%d" % int(o[3])])
	var by := {}
	for o in out:
		var key := String(o[2]).get_slice("/", 0) + "/" + String(o[2]).get_slice("/", 1)
		by[key] = int(by.get(key, 0)) + 1
	LogBatch.out("FLOAT PROBE: %d checked, %d floating over %.1f m; by node: %s" % [checked, out.size(), GAP, str(by)])


static func _skipped(n: Node, root: Node) -> bool:
	var p := n
	while p != null and p != root:
		for s in SKIP:
			if String(p.name).begins_with(s) or p.get_class() == s or (p.get_script() != null and String(p.get_script().get_global_name()) == s):
				return true
		p = p.get_parent()
	return false


## [the underside's gap over the ground under it (the highest ground at its corners and middle), the underside's middle]
static func _gap(x: Transform3D, ab: AABB) -> Array:
	var lo := INF
	var ground := -INF
	var c := Vector3.ZERO
	for k in 8:
		var q := x * (ab.position + ab.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1))
		lo = minf(lo, q.y)
		c += q / 8.0
	var w := c + Game.origin  # (render space -> world: the floating origin)
	var lo_w := lo + (w.y - c.y)
	var hw := ab.size.length() * 0.35 * x.basis.get_scale().x
	var pts: Array = [Vector2.ZERO] if MIDDLE else [Vector2.ZERO, Vector2(hw, 0), Vector2(-hw, 0), Vector2(0, hw), Vector2(0, -hw)]
	for d in pts:
		ground = maxf(ground, Terrain.height(w.x + d.x, w.z + d.y))
	if Terrain.has_sea() and ground < Terrain.sea_level:
		return [0.0, w]  # (in the sea: not a rock on the ground)
	return [lo_w - ground, Vector3(w.x, lo_w, w.z)]


## --float-probe=s --collide-probe=x,y,z;x,y,z (the Developer's playtest 2026-11-21, "wtf just happened": two COLLISIONs about 11 m up
## on open ground): what's solid at each point for a TSF (radius 4, its body height), layer by layer, and how high it stands.
static func _collide_probe(main, spec: String) -> void:
	var pr = main.props
	for s in spec.split(";", false):
		var v := s.split(",")
		var p := Vector3(float(v[0]), float(v[1]), float(v[2]))
		var gy := Terrain.height(p.x, p.z)
		var h := 14.0
		var parts := []
		for k in ["solids", "sturdy", "fort", "landmarks", "rocks", "spire"]:
			var r := Vector3.ZERO
			match k:
				"solids":
					for box: AABB in pr.solids:
						if box.grow(4.0).has_point(p + Vector3(0, 7, 0)):
							parts.append("solid box %s" % str(box))
				"sturdy":
					r = pr._sturdy_collide(p, 4.0, h)
				"fort":
					r = FortClass.collide_all(p, 4.0, h)
				"landmarks":
					r = pr.landmarks.collide(p, 4.0, h) if pr.landmarks != null else Vector3.ZERO
				"rocks":
					r = pr.hive_rocks.collide(p, 4.0, h) if pr.hive_rocks != null else Vector3.ZERO
				"spire":
					r = pr.hive_spire.collide(p, 4.0, h) if pr.hive_spire != null else Vector3.ZERO
			if r != Vector3.ZERO:
				parts.append("%s push %s" % [k, str(r)])
		print("COLLIDE PROBE (%.0f, %.0f, %.0f) ground %.1f agl %.1f: %s  total %s" % [p.x, p.y, p.z, gy, p.y - gy, ", ".join(parts) if not parts.is_empty() else "nothing", str(pr.collide(p, 4.0, h))])
	print("COLLIDE PROBE: done")
