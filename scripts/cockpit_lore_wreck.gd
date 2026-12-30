class_name CockpitLoreWreck
extends RefCounted
## THE LORE COCKPIT WRECKED (the Developer 2026-12-15: "needs proper breaching for tank and soldier class, and proper
## deformation / crushing for the crush appropriate sequences"). The CLASSIC cockpit is loose panels and frames: its deaths
## hide a screen for the hole and fold the pieces in. The LORE one (COCKPIT LAYOUT LORE and the TSF BODY trial) is a real room,
## its walls one mesh, so:
##   THE BREACH (cut_hole; HatchCam._tear for the Tank-class, the Soldier-class at the hatch and the pod; CockpitDeath.soldier_in):
##     a ragged hole really cut out of the front wall, the metal round it bent in toward the pilot in torn tongues, daylight
##     and the BETA through it.
##   THE CRUSH (prepare_crush / apply; CockpitDeath's crush, smash, laser and stinger): the walls themselves buckle. Each
##     bang on the hull drives a dent in (three, one each), then the whole room is crumpled in on the pilot, the roof down
##     and the front back. Blend shapes on the walls' own meshes, worked out once on a worker thread from the moment the
##     death starts (ready well inside the 1.9 s before the first bang; taken as soon as they are); every frame after that
##     is four weights.
## The walls are found by size (the liner and its lights: over WALL_MIN across), whichever interior is built. Everything is in
## lore_root's space (the eye at (0, 0, CockpitLore.EYE_Z)). restore() puts the room back as built.

const WALL_MIN := 1.5  # m across: the room's liner (2.06) and its glow strips (1.58); the seat block and cradle are under 1.1
const FRONT_Z := -0.95  # ahead of this is the front wall (the seat's console ends at -0.93)
const HOLE_AT := Vector2(0.0, -0.05)  # the hole's middle on the front wall (x, y)
const HOLE_R := Vector2(0.64, 0.56)  # its half width and half height
const HOLE_LIP := 0.75  # the bent metal round it reaches this much further out (in hole radii)
const HOLE_IN := 0.34  # m: how far the lip's inner edge is driven in toward the pilot
const CORE := Vector3(0.0, -0.3, 0.1)  # the pilot's chest: what it all folds in on
const DENTS := [[Vector3(-0.8, 0.25, -1.1), 0.8, 0.34], [Vector3(0.98, -0.15, -0.35), 0.75, 0.3], [Vector3(0.1, 0.5, -0.45), 0.85, 0.32]]  # [where on the wall, radius, depth] a bang
const DENT_RATE := 14.0  # a dent goes in over ~0.07 s

static var _orig := {}  # MeshInstance3D -> the mesh it was built with
static var _task := -1
static var _jobs: Array = []
static var _ready_ck: Cockpit
static var _w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
static var _log := "--crushlog" in OS.get_cmdline_user_args() or "--breachlog" in OS.get_cmdline_user_args()


## A LORE cockpit with its room (not the old panel one).
static func on(ck: Cockpit) -> bool:
	return ck != null and ck.lore and ck.lore_root != null and ck.panels.is_empty()


static func _walls(ck: Cockpit) -> Array:
	var out := []
	for mi: MeshInstance3D in ck.lore_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and mi.skin == null and mi.mesh.get_surface_count() == 1 and (_orig.get(mi, mi.mesh) as Mesh).get_aabb().size.x >= WALL_MIN:
			out.append(mi)
	return out


static func _to_root(ck: Cockpit, mi: MeshInstance3D) -> Transform3D:
	return ck.lore_root.global_transform.affine_inverse() * mi.global_transform


# --- the breach ---

## The hole cut in the front wall. Returns its middle in the cockpit's space (INF: no LORE room).
static func cut_hole(ck: Cockpit) -> Vector3:
	if not on(ck):
		return Vector3.INF
	var t0 := Time.get_ticks_usec()
	var front := 0.0
	for mi: MeshInstance3D in _walls(ck):
		var src: Mesh = _orig.get(mi, mi.mesh)
		var xf := _to_root(ck, mi)
		var inv := xf.affine_inverse()
		var plain := xf.is_equal_approx(Transform3D.IDENTITY)
		var arr := src.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			continue
		var gone := PackedByteArray()  # 1: inside the hole; 2: on the front wall, outside it
		gone.resize(vs.size())
		var hx := PackedFloat32Array()  # where each front-wall vertex is from the hole's middle, in hole radii
		hx.resize(vs.size())
		var hy := PackedFloat32Array()
		hy.resize(vs.size())
		var lip := 1.0 + HOLE_LIP
		for i in vs.size():
			var v := vs[i] if plain else xf * vs[i]
			if v.z > FRONT_Z:
				continue
			front = minf(front, v.z)
			var dx := (v.x - HOLE_AT.x) / HOLE_R.x
			var dy := (v.y - HOLE_AT.y) / HOLE_R.y
			gone[i] = 2
			hx[i] = dx
			hy[i] = dy
			if absf(dx) > lip * 1.4 or absf(dy) > lip * 1.4:
				continue
			var a := atan2(dy, dx)
			var d := sqrt(dx * dx + dy * dy) / (1.0 + 0.2 * sin(a * 5.0 + 1.3) + 0.1 * sin(a * 11.0 + 0.4) + 0.06 * sin(a * 23.0))
			if d < 1.0:
				gone[i] = 1
			elif d < lip:
				# the torn tongues: driven in toward the pilot, more at the tear, each a little its own way, splayed out
				var k := (lip - d) / HOLE_LIP
				var tongue := 0.55 + 0.45 * sin(a * 7.0 + 0.8) * sin(a * 3.0)
				v.z += HOLE_IN * k * k * tongue
				v.x += cos(a) * 0.06 * k * tongue
				v.y += sin(a) * 0.06 * k * tongue
				vs[i] = v if plain else inv * v
		var keep := PackedInt32Array()
		keep.resize(idx.size())
		var n := 0
		for t in range(0, idx.size(), 3):
			var a := idx[t]
			var b := idx[t + 1]
			var c := idx[t + 2]
			var out := gone[a] == 1 or gone[b] == 1 or gone[c] == 1
			if not out and gone[a] == 2 and gone[b] == 2 and gone[c] == 2:
				# (a big flat panel behind the padding has its corners well outside the hole: it goes if it lies across it)
				out = _across(hx[a], hy[a], hx[b], hy[b], hx[c], hy[c])
			if not out:
				keep[n] = a
				keep[n + 1] = b
				keep[n + 2] = c
				n += 3
		keep.resize(n)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if not _orig.has(mi):
			_orig[mi] = mi.mesh
		mi.mesh = am
	if _log:
		LogBatch.out("LORE WRECK: the hole cut in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	return ck.lore_root.transform * Vector3(HOLE_AT.x, HOLE_AT.y, front)


## A front-wall triangle (in hole radii, the hole's middle at 0, 0) that lies across the hole: the middle inside it, or an
## edge passing through the inner part of the hole.
static func _across(ax: float, ay: float, bx: float, by: float, cx: float, cy: float) -> bool:
	var d1 := ax * by - bx * ay
	var d2 := bx * cy - cx * by
	var d3 := cx * ay - ax * cy
	if (d1 >= 0.0 and d2 >= 0.0 and d3 >= 0.0) or (d1 <= 0.0 and d2 <= 0.0 and d3 <= 0.0):
		return true
	return _edge_near(ax, ay, bx, by) or _edge_near(bx, by, cx, cy) or _edge_near(cx, cy, ax, ay)


static func _edge_near(ax: float, ay: float, bx: float, by: float) -> bool:
	var ex := bx - ax
	var ey := by - ay
	var l2 := ex * ex + ey * ey
	var k := clampf(-(ax * ex + ay * ey) / l2, 0.0, 1.0) if l2 > 0.000001 else 0.0
	var px := ax + ex * k
	var py := ay + ey * k
	return px * px + py * py < 0.72  # (inside 0.85 of the hole's radius)


# --- the crush ---

## The buckled shapes, started on a worker thread (once a death; nothing if they're under way or made).
static func prepare_crush(ck: Cockpit) -> void:
	if not on(ck) or _task >= 0 or _ready_ck == ck:
		return
	_jobs = []
	Crash.note_step("cockpit_lore_wreck.gd: the walls read back")  # (it waits for the render thread)
	for mi: MeshInstance3D in _walls(ck):
		var src: Mesh = _orig.get(mi, mi.mesh)
		_jobs.append({"mi": mi, "arr": src.surface_get_arrays(0), "xf": _to_root(ck, mi), "seed": randi()})
	if _jobs.is_empty():
		return
	_w.fill(0.0)
	_task = WorkerThreadPool.add_task(_crush_job.bind(_jobs), true, "lore cockpit crush shapes")


static func _crush_job(jobs: Array) -> void:
	for j: Dictionary in jobs:
		var arr: Array = j["arr"]
		var xf: Transform3D = j["xf"]
		var inv := xf.affine_inverse()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var low := FastNoiseLite.new()
		low.seed = int(j["seed"])
		low.frequency = 1.1
		var fine := FastNoiseLite.new()
		fine.seed = int(j["seed"]) + 7
		fine.frequency = 5.5
		var shapes := []
		for s in 4:
			var out := vs.duplicate()
			var on_ := ns.duplicate()
			for i in vs.size():
				var v := xf * vs[i]
				var k := 0.0  # how crumpled it is here (the normals roughed up by as much)
				if s < 3:
					var dn: Array = DENTS[s]
					var c: Vector3 = dn[0]
					var d := v.distance_to(c) / float(dn[1])
					if d >= 1.0:
						continue
					k = (1.0 - d) * (1.0 - d) * (3.0 - 2.0 * (1.0 - d))
					v += (CORE - c).normalized() * float(dn[2]) * k * (0.8 + 0.35 * fine.get_noise_3dv(v))
				else:
					var off := v - CORE
					var squeeze := 0.56 + 0.26 * low.get_noise_3dv(v)  # (0.3 .. 0.82 of the way out it was: uneven, one side further than another)
					v = CORE + off * squeeze
					if off.y > 0.2:
						v.y -= 0.3 * smoothstep(0.2, 0.8, off.y)  # the roof down
					if off.z < -0.7:
						v.z += 0.22 * smoothstep(-0.7, -1.4, off.z)  # the front back at the seat
					var ridge := 1.0 - absf(fine.get_noise_3dv(v * 1.0))  # (creases: sharp where the noise crosses zero)
					v += off.normalized() * 0.09 * (ridge * ridge - 0.5)
					k = 1.0
				out[i] = inv * v
				if not on_.is_empty() and k > 0.02:
					var p := vs[i] * 9.0
					on_[i] = (ns[i] + Vector3(fine.get_noise_3dv(p), fine.get_noise_3dv(p + Vector3(31.0, 0.0, 0.0)), fine.get_noise_3dv(p + Vector3(0.0, 57.0, 0.0))) * 1.4 * k).normalized()
			var sh := []
			sh.resize(Mesh.ARRAY_MAX)
			sh[Mesh.ARRAY_VERTEX] = out
			if not on_.is_empty():
				sh[Mesh.ARRAY_NORMAL] = on_
			if arr[Mesh.ARRAY_TANGENT] != null:
				sh[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
			shapes.append(sh)
		j["shapes"] = shapes


## The shapes taken up once the thread's done with them (true from then on).
static func _take(ck: Cockpit) -> bool:
	if _ready_ck == ck:
		return true
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	Crash.note_step("cockpit_lore_wreck.gd: the buckled walls taken up")
	var t0 := Time.get_ticks_usec()
	for j: Dictionary in _jobs:
		if not is_instance_valid(j["mi"]) or not j.has("shapes"):
			continue
		var mi: MeshInstance3D = j["mi"]
		var am := ArrayMesh.new()
		for nm in ["dent1", "dent2", "dent3", "crush"]:
			am.add_blend_shape(nm)
		am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, j["arr"], j["shapes"])
		if not _orig.has(mi):
			_orig[mi] = mi.mesh
		mi.mesh = am
	_jobs = []
	_ready_ck = ck
	if _log:
		LogBatch.out("LORE WRECK: the buckled walls taken up in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	return true


## Per frame: `dents` of the three driven in (each eased in as it comes), the room crumpled by `crush` 0..1.
static func apply(ck: Cockpit, dents: int, crush: float, dt: float) -> void:
	if not on(ck):
		return
	prepare_crush(ck)
	for i in 3:
		_w[i] = move_toward(_w[i], 1.0 if i < dents else 0.0, dt * DENT_RATE)
	_w[3] = clampf(crush, 0.0, 1.0)
	if not _take(ck):
		return
	for mi in _orig:
		if is_instance_valid(mi) and (mi as MeshInstance3D).mesh is ArrayMesh and (mi as MeshInstance3D).get_blend_shape_count() == 4:
			for i in 4:
				(mi as MeshInstance3D).set_blend_shape_value(i, _w[i])


## The room as it was built (the simulator's fresh machine, the next sortie).
static func restore(_ck: Cockpit = null) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for mi in _orig:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).mesh = _orig[mi]
	_orig.clear()
	_jobs = []
	_ready_ck = null
	_w.fill(0.0)
