extends SceneTree
## A HIVE MONUMENT'S OUTLINE FROM ITS DRAWN MESH (2026-12-24, the Developer: "hive spires they seem to not have collision / or LOS
## blocking"): the "bands" of a zone's monument "shape" file (scripts/hive_spire_shape.gd) from monument_lod0, for any zone with a
## "hive" block. tools/blender/hive_spire_naval.py bakes the same at 10 m / 64 ways with the model; this one finer, and THE HIVE's own.
## The file's other keys (the naval one's "core", tools/gen_hive.gd's) are kept.
##
##   godot --headless --path . -s tools/bake_spire_shape.gd -- zone=hive [dy=5] [n=128] [dry]
##
## Prints how far the outline is off the mesh (random rays between its samples): 5% / half / 95% of them, m (+: solid past what's drawn).

var _n := 0
var _tm: TriangleMesh
var _far := 0.0


func _physics_process(_d: float) -> bool:
	_n += 1
	if _n < 2:
		return false
	var a := {}
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	_bake(String(a.get("zone", "hive")), float(a.get("dy", "5")), int(a.get("n", "128")), a.has("dry"))
	quit()
	return true


## How far out from (cx, cz) the mesh's outermost surface is at height y toward ang (0 none).
func _out(cx: float, cz: float, y: float, ang: float) -> float:
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	var o := Vector3(cx, y, cz) + dir * _far
	var h := _tm.intersect_ray(o, -dir)
	return maxf(_far - o.distance_to(h["position"]), 0.0) if not h.is_empty() else 0.0


func _bake(zone: String, dy: float, n: int, dry: bool) -> void:
	var z: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zone))
	var mon: Dictionary = z["hive"]["monument"]
	var path := String(mon.get("shape", "res://data/zones/%s_spire_shape.json" % zone))
	var sc := (load(String(mon["model"])) as PackedScene).instantiate()
	var me: Mesh = (sc.find_child("monument_lod0", true, false) as MeshInstance3D).mesh
	_tm = me.generate_triangle_mesh()
	var box := me.get_aabb()
	_far = maxf(box.size.x, box.size.z) * 1.5
	var bands := []
	for b in ceili(box.end.y / dy):
		var c := Vector2(box.get_center().x, box.get_center().z)
		var rs := PackedFloat32Array()
		for go in 4:  # (its centre: the middle of what's round it, found from the last one)
			rs.clear()
			var sum := Vector2.ZERO
			var hit := 0
			for k in n:
				var ang := TAU * k / n
				# (the middle one of three heights in the band: a plate's lip alone doesn't make the whole band stick out)
				var r3 := [_out(c.x, c.y, (b + 0.15) * dy, ang), _out(c.x, c.y, (b + 0.5) * dy, ang), _out(c.x, c.y, (b + 0.85) * dy, ang)]
				r3.sort()
				rs.append(snappedf(r3[1], 0.1))
				if r3[1] > 0.0:
					sum += c + Vector2(cos(ang), sin(ang)) * float(r3[1])
					hit += 1
			if hit == 0 or go == 3:
				break
			c = (sum / hit).snapped(Vector2(0.1, 0.1))
		var row := [snappedf(c.x, 0.1), snappedf(c.y, 0.1)]
		for r in rs:
			row.append(snappedf(r, 0.1))
		bands.append(row)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var off := []
	for i in 6000:
		var y := rng.randf() * minf(box.end.y, bands.size() * dy - 0.01)
		var row: Array = bands[int(y / dy)]
		var u := rng.randf() * n
		var k := int(u) % n
		var m := _out(row[0], row[1], y, TAU * u / n)
		off.append(_chord(row[2 + k], row[2 + (k + 1) % n], u - floorf(u), TAU / n) - m)
	off.sort()
	print("SPIRE SHAPE %s: %d bands of %.0f m, %d ways, top %.0f; off the mesh 5%% %.1f, half %.1f, 95%% %.1f, 99%% %.1f m" % [zone, bands.size(), dy, n, box.end.y,
		off[300], off[3000], off[5700], off[5940]])
	if dry:
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	var head := "Baked by tools/bake_spire_shape.gd from the drawn monument_lod0 (model space, x and z, metres): bands, one every dy m from the ground up, [cx, cz, r_0 .. r_(n-1)], r_k the outermost surface's distance from the band's centre toward angle 2 pi k / n from +x toward +z (scripts/hive_spire_shape.gd)."
	if j.has("core"):
		head += " core (tools/blender/hive_spire_naval.py's): the solid-from-the-ground height, n x n row-major (z rows) from (o, o) every step m (tools/gen_hive.gd)."
	j["_doc"] = head
	j["dy"] = dy
	j["n"] = n
	j["bands"] = bands
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(j, "", false).replace(".0,", ",").replace(".0]", "]"))
	f.close()
	print("SPIRE SHAPE written: %s, %d kB" % [path, FileAccess.get_file_as_bytes(path).size() / 1024])


## (HiveSpireShape._chord: the straight face between two of the ways)
func _chord(r0: float, r1: float, f: float, step: float) -> float:
	var d := r0 * sin(f * step) + r1 * sin((1.0 - f) * step)
	return r0 * r1 * sin(step) / d if d > 1e-6 else 0.0
