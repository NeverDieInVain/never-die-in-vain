extends "res://scripts/swarm_net.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 7 of 7: parity checks, herd/vat test tools, logs, profiling, latch/leap/claw tests, thread verify
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.



func _herd_camera() -> void:
	process_priority = 1000
	var m = get_tree().current_scene
	if m == null or not ("chase_cam" in m):
		return
	var sum := Vector3.ZERO
	var n := 0
	for c in creatures:
		if balive(c) and bkind(c) == "destroyer" and not blobs[bblob(c)].get("asleep", false):
			sum += bpos(c)
			n += 1
	if n == 0:
		return
	var at: Vector3 = sum / n
	at.y = Terrain.height(at.x, at.z)
	var cam: Camera3D = m.chase_cam if m.chase else m.sensor_cam
	if _herd_back > 0.0 and not targets.is_empty():
		var t = targets[0]
		var dir := Vector3(at.x - t.sim_pos.x, 0, at.z - t.sim_pos.z).normalized()
		cam.global_position = at - dir * _herd_back + Vector3(0, _herd_cam, 0) - Game.origin
		cam.look_at(at - Game.origin)
	else:
		cam.global_position = at + Vector3(0, _herd_cam, 0) - Game.origin
		cam.look_at(at - Game.origin, Vector3(0, 0, -1))
	cam.fov = 60.0
	cam.far = maxf(cam.far, _herd_cam * 3.0)
	if m.hud:
		m.hud.visible = false


## A packed block (a formation's "pack", the Developer 2026-12-13): n places in a square of staggered rows, gap m centre to
## centre, each off its place by up to PACK_JITTER of the gap so it reads as a crowd, not a parade. Centred on (0, 0).
const PACK_JITTER := 0.07


static func pack_layout(n: int, gap: float, seed: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var row_h := gap * sqrt(3.0) * 0.5
	var cols := maxi(1, roundi(sqrt(n * row_h / gap)))
	var rows := ceili(float(n) / cols)
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var r := i / cols
		var x := (i % cols - (cols - 1) * 0.5 + (0.25 if r % 2 == 0 else -0.25)) * gap
		var j := gap * PACK_JITTER
		out[i] = Vector2(x + rng.randf_range(-j, j), (r - (rows - 1) * 0.5) * row_h + rng.randf_range(-j, j))
	return out


static func herd_layout(n: int, hw: float, depth: float, seed: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hc := rng.randf_range(-0.4, 0.4)  # where across the front the mass heads (-1..1)
	var ph := PackedFloat32Array()
	for i in 6:
		ph.append(rng.randf() * TAU)
	var dk := PackedFloat32Array()  # how deep it runs there (x de)
	var ld := PackedFloat32Array()  # how hard its leaders surge there (0..1)
	var cdf := PackedFloat32Array()  # how many run there (cumulative)
	dk.resize(HERD_BINS)
	ld.resize(HERD_BINS)
	cdf.resize(HERD_BINS)
	var tot := 0.0
	var dsum := 0.0
	for b in HERD_BINS:
		var x := (b + 0.5) / HERD_BINS * 2.0 - 1.0
		var n1 := 0.5 * sin(x * 2.3 + ph[0]) + 0.3 * sin(x * 5.1 + ph[1]) + 0.2 * sin(x * 10.7 + ph[2])
		var n2 := 0.5 * sin(x * 3.1 + ph[3]) + 0.3 * sin(x * 6.7 + ph[4]) + 0.2 * sin(x * 13.3 + ph[5])
		var head := exp(-pow((x - hc) / 0.5, 2.0))
		dk[b] = clampf(0.55 + 0.8 * n1 + 0.6 * head, 0.12, 2.4)
		ld[b] = clampf(0.3 + n2 + 0.4 * head, 0.0, 1.0)
		var w := dk[b] * (0.45 + 0.9 * head)
		tot += w
		dsum += w * dk[b]
		cdf[b] = tot
	var de := depth * 1.12 * tot / dsum  # (so the weighted mean depth factor is 1)
	# The knots: centres where the herd runs (front-heavy), ~5 to a knot.
	var nk := clampi(roundi(n * HERD_KNOT_SHARE / 5.0), 1, 24)
	var knots := PackedVector2Array()
	for k in nk:
		var b := _herd_bin(cdf, rng.randf() * tot)
		var u := ((b + rng.randf()) / HERD_BINS * 2.0 - 1.0) * hw
		knots.append(Vector2(u, minf(dk[b] * de, depth) * (0.1 + 0.85 * pow(rng.randf(), 1.25))))  # (behind the ragged head: no wall right at the front)
	var su := clampf(hw * 0.12, 14.0, 40.0)  # (a knot's spread across, and along)
	var st := clampf(depth * 0.4, 14.0, 24.0)
	var rr := PackedFloat32Array()  # each one's own radius (half of it is its share of a gap)
	for i in n:
		var role := rng.randf()
		var best := Vector2.ZERO
		var best_q := -INF
		var best_r := 0.0
		for tries in 32:
			var b := _herd_bin(cdf, rng.randf() * tot)
			var u := ((b + rng.randf()) / HERD_BINS * 2.0 - 1.0) * hw
			var dl := minf(dk[b] * de, depth)  # (how deep it runs here)
			var t: float
			var r: float
			if role < HERD_LEAD_SHARE:
				t = -(6.0 + 24.0 * rng.randf()) * (0.3 + ld[b])
				r = rng.randf_range(36.0, 58.0)
			elif role < HERD_LEAD_SHARE + HERD_STRAG_SHARE:
				t = dl * rng.randf_range(1.0, 1.1) + 12.0
				r = rng.randf_range(36.0, 60.0)
			elif role < HERD_LEAD_SHARE + HERD_STRAG_SHARE + HERD_KNOT_SHARE and tries < 20:
				var kc := knots[rng.randi() % nk]
				u = kc.x + rng.randfn(0.0, su)
				t = kc.y + rng.randfn(0.0, st)
				r = rng.randf_range(26.5, 31.0)
			else:
				t = dl * pow(rng.randf(), 1.1)
				r = rng.randf_range(29.0, 48.0)
			u = clampf(u, -hw, hw)
			t = maxf(t, -60.0)
			# How well it fits: the worst of (distance / wanted distance) to the ones already down.
			var q := INF
			for j in out.size():
				var want := minf(r, rr[j])  # (a knot's own packs tight against anyone; loose ones keep their room among the loose)
				q = minf(q, (Vector2(u, t) - out[j]).length() / want)
				if q < best_q:
					break
			if q > best_q:
				best_q = q
				best = Vector2(u, t)
				best_r = r
			if q >= 1.0:
				break
		out.append(best)
		rr.append(best_r)
	# The whole herd shifted (spacing untouched) so its mean depth is the old lines': on average
	# the charge arrives when it did.
	var mt := 0.0
	for v in out:
		mt += v.y
	var shift := depth * 0.5 - mt / n
	for i in n:
		out[i].y += shift
	return out


static func _herd_bin(cdf: PackedFloat32Array, x: float) -> int:
	for b in cdf.size():
		if x <= cdf[b]:
			return b
	return cdf.size() - 1


## A Destroyer herd kicks up its own dust where it runs thickest: a low band over each of its
## densest knots (up to 2, the most crowded first, none within 120 m of another), sized by how many
## are packed there; from far off the head of the charge reads as a surging, uneven mass, not a
## band. Once, at build (O(n^2) over the formation's Destroyers). DUST_STRIDE floats a band.
static func _herd_dust(offs: PackedVector2Array) -> PackedFloat32Array:
	var dust := PackedFloat32Array()
	if offs.size() < 3:
		return dust
	var crowd := PackedInt32Array()
	for i in offs.size():
		var c := 0
		for j in offs.size():
			if (offs[i] - offs[j]).length_squared() < 70.0 * 70.0:
				c += 1
		crowd.append(c)
	var picked := PackedVector2Array()
	for _k in 2:
		var bi := -1
		for i in offs.size():
			if crowd[i] >= 3 and (bi < 0 or crowd[i] > crowd[bi]):
				var clear := true
				for q in picked:
					if (q - offs[i]).length_squared() < 120.0 * 120.0:
						clear = false
						break
				if clear:
					bi = i
		if bi < 0:
			break
		picked.append(offs[bi])
		var sz := 150.0 + 30.0 * minf(float(crowd[bi]), 8.0)
		var hh := sz * DUST_TRAIL_H * 0.8
		dust.append_array([offs[bi].x, offs[bi].y, hh * 0.25, sz * 0.85, hh])
	return dust
static func _dust_band_mesh() -> ArrayMesh:
	if _dust_band != null:
		return _dust_band
	var pts := [Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.0, 0), Vector3(0.25, 0.5, 0), Vector3(-0.25, 0.5, 0), Vector3(-0.5, 0.0, 0)]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var nrm := PackedVector3Array()
	for tri in [[0, 2, 1], [0, 5, 2], [5, 3, 2], [5, 4, 3]]:
		for k in tri:
			var v: Vector3 = pts[k]
			verts.append(v)
			uvs.append(Vector2(v.x + 0.5, 0.5 - v.y))
			nrm.append(Vector3(0, 0, 1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_NORMAL] = nrm
	_dust_band = ArrayMesh.new()
	_dust_band.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _dust_band


## --herdlog: a formation's Destroyer layout as numbers (HERD line). In the herd's own frame
## (u across, t back from its head): nearest-neighbour spacing (mean, coefficient of variation),
## how deep it is in each 40 m strip across the front (count per strip: mean, CV, min-max), the
## spread of t (the arrival spread at a steady charge), and the widest lane clear of frills
## (+-11 m) through its leading 50 m (a rank: a body and a bit).
## (A blob's: t measured back from its curved front edge, arc_rx / arc_rz.)
func _herd_stat(list: Array, back: Vector3, bi: int, arc_rx := 0.0, arc_rz := 0.0) -> void:
	var n := list.size()
	if n < 2:
		return
	var side := Vector3(-back.z, 0, back.x)
	var us := PackedFloat32Array()
	var ts := PackedFloat32Array()
	for c in list:
		us.append(boff(c).dot(side))
		var t := boff(c).dot(back)
		if arc_rx > 0.0:
			var fx := clampf(us[us.size() - 1] / (arc_rx * 0.85), -1.0, 1.0)
			t += arc_rz * sqrt(1.0 - fx * fx * 0.72)
		ts.append(t)
	var nn := PackedFloat32Array()
	for i in n:
		var best := INF
		for j in n:
			if j != i:
				best = minf(best, Vector2(us[i] - us[j], ts[i] - ts[j]).length())
		nn.append(best)
	var ms := _mean_sd(nn)
	var u0 := INF
	var u1 := -INF
	var t0 := INF
	for i in n:
		u0 = minf(u0, us[i])
		u1 = maxf(u1, us[i])
		t0 = minf(t0, ts[i])
	var nb := maxi(1, ceili((u1 - u0) / 40.0))
	var strips := PackedFloat32Array()
	strips.resize(nb)
	for i in n:
		strips[mini(nb - 1, int((us[i] - u0) / 40.0))] += 1.0
	var sm := _mean_sd(strips)
	var smin := INF
	var smax := 0.0
	for x in strips:
		smin = minf(smin, x)
		smax = maxf(smax, x)
	var tm := _mean_sd(ts)
	# The widest clear lane through the head (the leading 50 m), frills +-11 m.
	var iv: Array = []
	for i in n:
		if ts[i] - t0 < 50.0:
			iv.append(Vector2(us[i] - 11.0, us[i] + 11.0))
	iv.sort_custom(func(a, b): return a.x < b.x)
	var gap := 0.0
	var reach := u0 - 11.0
	for v in iv:
		gap = maxf(gap, v.x - reach)
		reach = maxf(reach, v.y)
	LogBatch.out("HERD formation %d: %d Destroyers  nn %.1f m (cv %.2f, min %.1f)  depth/strip %.2f (cv %.2f, %d-%d)  t %.0f..%.0f m (sd %.0f)  head lane %.0f m" % [
		bi, n, ms.x, ms.y / maxf(ms.x, 0.001), _pmin(nn), sm.x, sm.y / maxf(sm.x, 0.001), smin, smax, t0, _pmax(ts), tm.y, gap])


static func _mean_sd(a: PackedFloat32Array) -> Vector2:
	var s := 0.0
	for x in a:
		s += x
	var m := s / maxf(a.size(), 1)
	var v := 0.0
	for x in a:
		v += (x - m) * (x - m)
	return Vector2(m, sqrt(v / maxf(a.size(), 1)))


static func _pmin(a: PackedFloat32Array) -> float:
	var r := INF
	for x in a:
		r = minf(r, x)
	return r


static func _pmax(a: PackedFloat32Array) -> float:
	var r := -INF
	for x in a:
		r = maxf(r, x)
	return r


## --sliplog, a guest, once a second: how far the broken-off ones are drawn from where they are (they're drawn in their formation's
## space: one nobody puts back as it moves rides along with it). "dead" on their live meshes, "alive" the puppets.
func _slip_check(dt: float) -> void:
	_slip_t -= dt
	if _slip_t > 0.0:
		return
	_slip_t = 1.0
	var out := {}
	for b in blobs:
		if b.get("asleep", false) or b.get("gone", false):
			continue
		var np: Vector3 = (b["node"] as Node3D).position
		for c: Dictionary in b["creatures"]:
			var id: int = c["id"]
			if _det[id] == 0 or (_chv[id] as Dictionary).has("mv") or c.has("swing") or (_alive[id] != 0 and int(c.get("pi", -1)) < 0):
				continue
			var o := _xfm[id].origin
			if o.y < -1.0:
				continue  # (hidden)
			var k := ("alive " if _alive[id] != 0 else "dead ") + bkind(c)
			var r: Array = out.get(k, [0, 0, 0.0])
			var d := Vector2(np.x + o.x - _pos[id].x, np.z + o.z - _pos[id].z).length()
			r[0] += 1
			r[1] += 1 if d > 0.5 else 0
			r[2] = maxf(r[2], d)
			out[k] = r
	var s := ""
	for k: String in out:
		s += "  %s %d: %d off, worst %.1f m" % [k, out[k][0], out[k][1], out[k][2]]
	LogBatch.out("SLIP%s" % s)


func _corpse_test(dt: float) -> void:
	_ctest_t -= dt
	if _ctest_t > 0.0 or targets.is_empty():
		return
	var at: Vector3 = targets[0].sim_pos
	var cand: Array = []
	for b in blobs:
		if b.get("asleep", false):
			continue
		for c in b["creatures"]:
			if balive(c) and not ((_fl[c["id"]] & F_LATCHED) != 0) and not c.has("swing"):
				var w: Vector3 = bpos(c) if bdet(c) else (b["pos"] as Vector3) + boff(c)
				cand.append([Vector2(w.x - at.x, w.z - at.z).length_squared(), c])
	cand.sort_custom(func(x, y): return x[0] < y[0])
	var n := mini(_ctest, cand.size())
	for i in n:
		var c: Dictionary = cand[i][1]
		c["dk"] = 1 + (int(c["id"]) * 7) % 3
		c["dd"] = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		c["kd"] = 1.0 if c["dk"] == CAUSE_RIFLE else 10.0
		set_bhp(c, 0.0)
		_die(c, true)
	LogBatch.out("CORPSE TEST: %d killed round %s" % [n, at])
	_ctest = -1
	if _lctest > 0:
		_left_test.call_deferred(cand.slice(0, n).map(func(e): return e[1]), _lctest)


## (tests) --left-corpses=N: N left corpses, copies of the corpse test's dead, over the 900 m ahead of the camera (or 600 m square round --left-at=x,z).
func _left_test(dead: Array, n: int) -> void:
	await get_tree().create_timer(3.0).timeout  # (they've fallen and settled into their corpse chunks)
	dead = dead.filter(func(c): return not balive(c) and int(c.get("mv", 0)) > 0 and not c.get("buried", false))
	if dead.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var fwd := (-cam.global_basis.z * Vector3(1, 0, 1)).normalized()
	for i in n:
		var c: Dictionary = dead[i % dead.size()]
		var id := int(c["id"])
		var was := _xfm[id]
		var p := cam.global_position + Game.origin + fwd * randf_range(80, 900) + fwd.cross(Vector3.UP) * randf_range(-300, 300)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--left-at="):
				p = Vector3(float(a.substr(10).get_slice(",", 0)) + randf_range(-300, 300), 0, float(a.get_slice(",", 1)) + randf_range(-300, 300))
		p.y = was.origin.y
		p.y += Terrain.height(p.x, p.z) - Terrain.height(was.origin.x, was.origin.z)
		_xfm[id] = Transform3D(was.basis, p)
		_leave_corpse(c)
		_xfm[id] = was
	var per := {}
	for ch in _left.values():
		per["%s v%d" % [ch["kind"], ch["mv"]]] = int(per.get("%s v%d" % [ch["kind"], ch["mv"]], 0)) + int(ch["n"])
	LogBatch.out("LEFT TEST KINDS: %s" % per)
	for k in _dead_mesh:
		for v in _dead_mesh[k].size():
			var sf: Dictionary = RenderingServer.mesh_get_surface((_dead_mesh[k][v][0] as Mesh).get_rid(), 0)
			var wide := 4 if int(sf["vertex_count"]) > 65535 else 2
			LogBatch.out("LEFT TEST MESH %s v%d: %d vertices, %d triangles, LODs %s" % [k, v + 1, sf["vertex_count"], int(sf["index_count"]) / 3, sf.get("lods", []).map(func(l): return "%.4f:%d" % [l["edge_length"], (l["index_data"] as PackedByteArray).size() / wide / 3])])
	LogBatch.out("LEFT TEST: %d asked, %d left corpses in %d chunks" % [n, left_n, _left.size()])


## --store-check: see _store_check. (Who wrote the key can't be told after the fact: the first offender and the tick
## narrow it to the last 300 ticks.)
func _store_scan() -> void:
	_store_n += 1
	if _pos.size() != creatures.size() or _alive.size() != creatures.size() or _yaw.size() != creatures.size() or _hp.size() != creatures.size() or _det.size() != creatures.size() or _off.size() != creatures.size() or _v.size() != creatures.size() or _lift.size() != creatures.size():
		_store_bad += 1
		if _store_first == "":
			_store_first = "the arrays' sizes (%d, %d) are not the records' (%d)" % [_pos.size(), _alive.size(), creatures.size()]
	for c: Dictionary in creatures:
		for k: String in _STORE_KEYS:
			if c.has(k):
				_store_bad += 1
				if _store_first == "":
					_store_first = "#%d %s has \"%s\" at tick %d (swarm clock %.1f)" % [c["id"], bkind(c), k, _tick, _herd_t]
					LogBatch.out("STORE CHECK FAIL first: " + _store_first)
				c.erase(k)  # (counted once: the store's value stands)


## --swarm-parity: what a think may change (its Dictionary, its slots in the arrays).
func _par_snap(c: Dictionary, id: int) -> Array:
	return [c.duplicate(), _fl[id], _thk[id], _goal[id], _nd[id], _lod[id], _cd[id], _gin[id], _gk[id], _pos[id], _alive[id], _yaw[id], _hp[id], _det[id], _v[id], _vhas[id], _gz[id], _lift[id], _fx[id], _lpv[id], _spv[id], _dwu[id], _wu[id], _dn[id], _cl[id], _blv[id], _dcd[id], _pst[id], _gtv[id]]


func _par_restore(c: Dictionary, id: int, s: Array) -> void:
	c.clear()
	c.merge(s[0])
	_fl[id] = s[1]
	_thk[id] = s[2]
	_goal[id] = s[3]
	_nd[id] = s[4]
	_lod[id] = s[5]
	_cd[id] = s[6]
	_pos[id] = s[9]  # (THE BETA STORE: its position and alive flag are rows, not keys)
	_alive[id] = s[10]
	_yaw[id] = s[11]
	_hp[id] = s[12]
	_det[id] = s[13]
	_v[id] = s[14]
	_vhas[id] = s[15]
	_gz[id] = s[16]
	_lift[id] = s[17]
	_fx[id] = s[18]  # (STAGE 2b)
	_lpv[id] = s[19]
	_spv[id] = s[20]
	_dwu[id] = s[21]
	_wu[id] = s[22]
	_dn[id] = s[23]
	_cl[id] = s[24]
	_blv[id] = s[25]
	_dcd[id] = s[26]
	_pst[id] = s[27]
	_gtv[id] = s[28]


## The first difference between two snapshots ("": none). A Destroyer-class's stride phase (goff, and gz from it)
## is read off the wall clock (_d_gait): not compared.
func _par_diff(a: Array, b: Array, d_class: bool, placed: bool) -> String:
	var da: Dictionary = a[0]
	var db: Dictionary = b[0]
	for k in da:
		if d_class and (k == "goff" or k == "gz"):
			continue
		if placed and k in _PAR_PLACE:
			continue  # (the native shadow only noted its _place: the GDScript's moved it to another chunk)
		if not db.has(k):
			return "key %s: native has it (%s), GDScript doesn't" % [k, str(da[k])]
		var x = da[k]
		var y = db[k]
		var by_ref := x is Object or x is Dictionary or x is Array  # (a shared chunk, mesh, list: the same one, or not)
		if typeof(x) != typeof(y) or (by_ref and not is_same(x, y)) or (not by_ref and x != y):
			return "key %s: native %s, GDScript %s" % [k, "<%s>" % type_string(typeof(x)) if by_ref else var_to_str(x), "<%s>" % type_string(typeof(y)) if by_ref else var_to_str(y)]
	for k in db:
		if not da.has(k) and not (d_class and (k == "goff" or k == "gz")) and not (placed and k in _PAR_PLACE):
			return "key %s: GDScript has it (%s), native doesn't" % [k, str(db[k])]
	for i in _PAR_ARR.size():
		if a[i + 1] != b[i + 1]:
			return "_%s: native %s, GDScript %s" % [_PAR_ARR[i], var_to_str(a[i + 1]), var_to_str(b[i + 1])]
	if a[9] != b[9]:
		return "_pos: native %s, GDScript %s" % [var_to_str(a[9]), var_to_str(b[9])]
	if a[10] != b[10]:
		return "_alive: native %s, GDScript %s" % [a[10], b[10]]
	for i in range(11, 18):
		if d_class and i == 16:
			continue  # (a Destroyer-class's gait code: off the wall clock, as "gz" was skipped above)
		if a[i] != b[i]:
			return "_%s: native %s, GDScript %s" % [["yaw", "hp", "det", "v", "vh", "gz", "lift"][i - 11], var_to_str(a[i]), var_to_str(b[i])]
	for i in range(18, 29):  # (STAGE 2b)
		if a[i] != b[i]:
			return "_%s: native %s, GDScript %s" % [["fx", "lpv", "spv", "dwu", "wu", "dn", "cl", "bl", "dcd", "pst", "tv"][i - 18], var_to_str(a[i]), var_to_str(b[i])]
	return ""


func _par_fail(what: String) -> void:
	_par["fail"] += 1
	if _par_first == "":
		_par_first = "tick %d (swarm clock %.2f): %s" % [_tick, _herd_t, what]
		LogBatch.out("SWARM PARITY first divergence: " + _par_first)


## --swarm-parity, around one creature's think: the native step on the same state first (a shadow), then put back.
## Returns what to compare the GDScript's think against (empty: the native one called back into GDScript).
func _par_before(c: Dictionary, id: int, dt: float, every: int) -> Array:
	_nx.begin_tick()
	var snap := _par_snap(c, id)
	var s := randi()
	seed(s)
	var why: String = _nx.behave_shadow(c, id, dt)
	var got := _par_snap(c, id) if why == "" else []
	if why == "":
		got.append("place" in String(_nx.get_noted()))
	_par_restore(c, id, snap)
	seed(s)
	_par["creatures"] += 1
	_par_kn[_ki[id]] += 1
	if why != "":
		_par["deferred"] += 1
		(_par["why"] as Dictionary)[why] = int((_par["why"] as Dictionary).get(why, 0)) + 1
	return got


## --swarm-parity: the loop's think rate for it, as the native loop picks it (where the GDScript's picked it: before
## the glide's rewind moves it, which in_zoom reads).
func _par_every(c: Dictionary, id: int, every: int) -> void:
	_nx.begin_tick()
	var ne: int = _nx.every_of(c, id)
	if ne != every:
		_par_fail("#%d %s: think rate native every %d, GDScript every %d" % [id, bkind(c), ne, every])
	_par["every"] += 1


func _par_after(c: Dictionary, id: int, got: Array) -> void:
	if got.is_empty():
		return
	var diff := _par_diff(got, _par_snap(c, id), _ki[id] == K_DESTROYER, got[got.size() - 1])
	if diff != "":
		_par_fail("#%d %s goal %d at (%.1f, %.1f): %s" % [id, bkind(c), _goal[id], bpos(c).x, bpos(c).z, diff])


## (_exit_tree) the parity test's verdict.
func _par_report() -> void:
	if not _nx_par:
		return
	var ok: bool = _par["fail"] == 0 and _par["creatures"] > 0
	LogBatch.out("SWARM PARITY %s: %d thinks compared (%d deferred to GDScript: %s), %d think rates, %d separation passes, %d divergences%s" % [
		"PASS" if ok else "FAIL", _par["creatures"] - _par["deferred"], _par["deferred"], str(_par["why"]), _par["every"], _par["sep"], _par["fail"],
		"" if _par_first == "" else "; first: " + _par_first])
	LogBatch.out("SWARM PARITY thinks by kind (tank, warrior, grappler, destroyer, laser): %s over %d ticks" % [str(_par_kn), _tick])


func _prof_swarm(t0: int, t1: int) -> void:
	var t2 := Time.get_ticks_usec()
	_pf[0] += t1 - t0
	_pf[1] += t2 - t1
	_pf[3] += 1
	_pf[4] = maxi(_pf[4], t2 - t0)
	if _pf[3] >= 120:
		var n: int = _pf[3]
		var sw := "SWARM per tick: activate %.2f ms  step %.2f ms (%d stepped, %.1f us each)  worst %.2f ms  actives %d" % [
			_pf[0] / 1000.0 / n, _pf[1] / 1000.0 / n, _pf[2] / n, float(_pf[1]) / maxf(_pf[2], 1), _pf[4] / 1000.0, _active.size()]
		_pf = [0, 0, 0, 0, 0]
		if native_on and _nx.has_method("take_prof"):
			var np: Dictionary = _nx.take_prof()
			var keys := np.keys()
			keys.sort_custom(func(x, y): return np[x][0] > np[y][0])
			var parts := PackedStringArray()
			for k in keys:
				parts.append("%s %.3f ms (%d, %.1f us)" % [k, np[k][0] / 1000.0 / n, int(np[k][1]), np[k][0] / maxf(np[k][1], 1)])
			sw += "
SWARM NATIVE PROF per tick: " + "  ".join(parts)
		var dead := 0
		var meshed := 0
		var cchunks := 0
		var farn := 0
		for c in creatures:
			if not balive(c) and not ((_fl[c["id"]] & F_LATCHED) != 0):
				dead += 1
				if int(c.get("mv", 0)) > 0:
					meshed += 1
					if c.get("mf", false):
						farn += 1
		for ch in _dead_chunks.values():
			if not (ch["list"] as Array).is_empty():
				cchunks += 1
		# (one print for the three lines, after the window's timing: console output costs milliseconds a
		# call on Windows, and the SEP line printed inside the tick used to show up as a swarm hitch)
		LogBatch.out("%s\n%sCORPSES %d dead, %d as corpse meshes (%d far: the shared corpse) in %d corpse chunks, %d buckets" % [sw,
			_sep_line + "\n" if _sep_line != "" else "", dead, meshed, farn, cchunks, _dead_cells.size()])
		_sep_line = ""


## --seplog: twice a second, the Grapplers near the player: their closest pair (centre to
## centre), how many pairs stand closer than G_SEP / 2 (stacked), how many are within claw reach
## of their prey, waiting in an outer ring, braced, swinging.
func _sep_report(dt: float) -> void:
	_seplog_t -= dt
	if _seplog_t > 0.0:
		return
	_seplog_t = 0.5
	var g: Array = []
	for c in _sep_g:
		if balive(c):
			g.append(c)
	if g.size() < 2:
		return
	var mind := INF
	var stacked := 0
	for i in g.size():
		var pi: Vector3 = bpos(g[i])
		for j in range(i + 1, g.size()):
			var pj: Vector3 = bpos(g[j])
			var d := Vector2(pi.x - pj.x, pi.z - pj.z).length()
			mind = minf(mind, d)
			if d < G_SEP * 0.5:
				stacked += 1
	var reach := 0
	var waiting := 0
	var braced := 0
	var swinging := 0
	for c in g:
		var id: int = c["id"]
		if _nd[id] < SWING_START_R:
			reach += 1
		if int(_slots.get(id, 0)) > 0:
			waiting += 1
		if ((_fx[c["id"]] & X_GB) != 0):
			braced += 1
		if _fl[id] & F_SWING:
			swinging += 1
	LogBatch.out("SEPLOG t %.1f  grapplers %d  min pair %.1f m  stacked pairs %d  in reach %d  waiting %d  braced %d  swinging %d%s" % [
		Time.get_ticks_msec() / 1000.0, g.size(), mind, stacked, reach, waiting, braced, swinging, "" if _sep_on else "  (--nosep)"])


func state_hash() -> String:
	var h := PackedInt64Array()
	for c in creatures:
		var p: Vector3 = bpos(c)
		h.append(int(c["id"]) * 4 + (2 if balive(c) else 0) + (1 if bdet(c) else 0))
		h.append(roundi(p.x * 100.0))
		h.append(roundi(p.z * 100.0))
		h.append(roundi(float(bhp_or(c, 0.0)) * 100.0))
	for c in _active:
		h.append(int(c["id"]))
	for b in blobs:
		var bp: Vector3 = b["pos"]
		h.append(roundi(bp.x * 100.0))
		h.append(roundi(bp.z * 100.0))
	return "%s n%d active%d" % [str(h).md5_text().substr(0, 12), creatures.size(), _active.size()]


func _verify_scan() -> void:
	var got := []
	for bi in _act_todo:
		got.append(blobs[bi]["_act"])
	for i in _act_todo.size():
		_act_scan(i)
	_tv[0] += 1
	for i in _act_todo.size():
		_tv[1] += 1
		var a: Array = got[i]
		var b: Array = blobs[_act_todo[i]]["_act"]
		var same := a.size() == b.size()
		if same:
			for k in a.size():
				if a[k] is Array:
					var x: Array = a[k]
					var y: Array = b[k]
					if x.size() != y.size():
						same = false
						break
					for e in x.size():
						if not is_same(x[e], y[e]):
							same = false
							break
				elif a[k] is Dictionary:
					same = same and is_same(a[k], b[k])
				else:
					same = same and a[k] == b[k]
				if not same:
					break
		if not same:
			_tv[2] += 1


## (--swarm-thread-verify) the Destroyer-class scan against the old serial pass, which read the targets' objects
## and every line point (_d_goal_ref): the same creatures, the same go, the same goals.
func _verify_dact() -> void:
	_tv[0] += 1
	for bi in _act_todo:
		_tv[1] += 1
		var b: Dictionary = blobs[bi]
		var got: Array = b["_dact"]
		var want := []
		var bp: Vector3 = b["pos"]
		var reach := D_VANGUARD_R + float(b["er"])
		var near := false
		for t in targets:
			if _pilot_t(t) and Vector2(t.sim_pos.x - bp.x, t.sim_pos.z - bp.z).length() < reach:
				near = true
				break
		if not near:
			for q in line_pts:
				if absf(q.x - bp.x) < reach and absf(q.y - bp.z) < reach:
					near = true
					break
		if near:
			for c in b["dest"]:
				if bdet(c) or not balive(c):
					continue
				var off: Vector3 = boff(c)
				var wx := bp.x + off.x
				var wz := bp.z + off.z
				var go := false
				for t in targets:
					if not _pilot_t(t):
						continue
					var sp: Vector3 = t.sim_pos
					if (sp.x - wx) * (sp.x - wx) + (sp.z - wz) * (sp.z - wz) < D_ACTIVE_R * D_ACTIVE_R:
						go = true
						break
				var g := [] if go else _d_goal_ref(wx, wz, int(c["id"]))
				if not go and float(g[2]) > D_VANGUARD_R:
					continue
				want.append(c)
				want.append(go)
				want.append(g)
		var same := got.size() == want.size()
		if same:
			for k in range(0, got.size(), 3):
				if not is_same(got[k], want[k]) or got[k + 1] != want[k + 1] or str(got[k + 2]) != str(want[k + 2]):
					same = false
					break
		if not same:
			_tv[2] += 1


func _d_goal_ref(x: float, z: float, id: int) -> Array:
	var r2 := D_VANGUARD_R * D_VANGUARD_R
	var obj := [0.0, 0.0, INF, true]
	var bd := r2
	for q in line_pts:
		var dd := (q.x - x) * (q.x - x) + (q.y - z) * (q.y - z)
		if dd < bd:
			bd = dd
			obj = [q.x, q.y, 0.0, true]
	var pils: Array = []
	for t in targets:
		var sp: Vector3 = t.sim_pos
		var dd := (sp.x - x) * (sp.x - x) + (sp.z - z) * (sp.z - z)
		if not _pilot_t(t):
			if t.alive and dd < bd:
				bd = dd
				obj = [sp.x, sp.z, 0.0, true]
		elif t.alive and not _on_foot(t) and dd < r2:
			pils.append(sp)
	obj[2] = sqrt(bd) if bd < r2 else INF
	var lot := _d_lot(id)
	if lot % int(D_PILOT_LOT[0 if obj[2] < INF else 1]) != 0 or pils.is_empty():
		return obj
	var pp: Vector3 = pils[(lot >> 4) % pils.size()]
	return _d_spot(pp.x, pp.z, lot, x, z)
func _glog_step(dt: float) -> void:
	if _gshoot_on:
		_gshoot(dt)
	_glog_t += dt
	if _glog_t < 1.0:
		return
	_glog_t = 0.0
	var me := _me()
	var n := 0
	var back := 0
	var back_all := 0  # (still in a mass anywhere, moving, facing away from the way it goes)
	var moving_all := 0
	var lines := PackedStringArray()
	for id in mini(creatures.size(), _ki.size()):
		if _ki[id] != K_GRAPPLER:
			continue
		var c: Dictionary = creatures[id]
		if not balive(c) or blobs[bblob(c)].get("asleep", false):
			continue
		var wp: Vector3 = bpos(c)
		var st := "act"
		if not bdet(c):
			st = "mass"
			wp = (blobs[bblob(c)]["pos"] as Vector3) + boff(c)
		elif _dormant.has(c):
			st = "dorm"
		elif ((_fl[c["id"]] & F_LATCHED) != 0):
			st = "latch"
		var d := Vector2(wp.x - me.x, wp.z - me.z).length()
		var last = c.get("g_lp")
		c["g_lp"] = wp
		var yaw := float(byaw(c))
		var mv := "-"
		var off := 0.0
		if last != null:
			var dv: Vector3 = wp - (last as Vector3)
			var dl := Vector2(dv.x, dv.z).length()
			if dl > 60.0:
				mv = "jump"  # (put somewhere: story_bring, a formation put out to roll in)
			elif dl > 2.0:
				var ty := atan2(-dv.x, -dv.z)
				off = rad_to_deg(absf(angle_difference(yaw, ty)))
				mv = "%.0f" % off
		if st == "mass" and mv != "-" and mv != "jump":
			moving_all += 1
			if off > 120.0:
				back_all += 1
		if d > GLOG_R:
			continue
		n += 1
		if off > 120.0:
			back += 1
		lines.append("  #%d %s d %.0f face %.0f moved %s%s hp %.1f hits %d dmg %.1f claw %d shot %d ghost %d" % [id, st, d, rad_to_deg(wrapf(yaw, -PI, PI)), mv,
			" BACK" if off > 120.0 else "", float(bhp(c)), int(c.get("g_n", 0)), float(c.get("g_d", 0.0)), int(c.get("g_cz", 0)),
			int(c.get("g_sh", 0)), int(c.get("g_gh", 0))])
	LogBatch.out("GLOG t %.1f grapplers<%d m: %d backward %d active %d/%d ghosts %d | all masses: %d moving, %d backward" % [Time.get_ticks_msec() / 1000.0, int(GLOG_R), n, back, _active.size(), MAX_ACTIVE, glog_ghosts, moving_all, back_all])
	for l in lines:
		print(l)


## --gshoot (with --glog): ten real 36 mm rounds a second from the player's machine at the
## drawn body of a Grappler-class 60-450 m off (those still in a formation's mass first, in
## turn): does what's drawn there take the hit?
func _gshoot(dt: float) -> void:
	_gshoot_t -= dt
	if _gshoot_t > 0.0 or Game.player == null or Game.weapons == null:
		return
	_gshoot_t = 0.1
	var me: Vector3 = Game.player.pos
	var eye := me + Vector3(0, 12.0, 0)
	var picks: Array = []
	var acts: Array = []
	for id in mini(creatures.size(), _ki.size()):
		if _ki[id] != K_GRAPPLER:
			continue
		var c: Dictionary = creatures[id]
		if not balive(c) or blobs[bblob(c)].get("asleep", false) or ((_fl[c["id"]] & F_LATCHED) != 0):
			continue
		var wp: Vector3 = bpos(c)
		if not bdet(c):
			wp = (blobs[bblob(c)]["pos"] as Vector3) + boff(c)
			wp.y = Terrain.height(wp.x, wp.z)
		var d := Vector2(wp.x - me.x, wp.z - me.z).length()
		if d < 60.0 or d > 450.0:
			continue
		(acts if bdet(c) else picks).append([c, wp + Vector3(0, _HALF_H["grappler"], 0)])
	if picks.is_empty():
		picks = acts
	if picks.is_empty():
		return
	_gshoot_i += 1
	var pk: Array = picks[_gshoot_i % picks.size()]
	var c: Dictionary = pk[0]
	c["g_sh"] = int(c.get("g_sh", 0)) + 1
	var dir: Vector3 = ((pk[1] as Vector3) - eye).normalized()
	Game.weapons._spawn(eye, Weapons.launch(dir, Vector3.ZERO), 1.5, 0.0, 1.0, true, Game.player.slot)


## --glog: did the segment a-b (the player's round, nothing hit) pass through a Grappler-class
## still in its formation's mass? (Brute force: diagnostic only.)
func glog_ghost(a: Vector3, b: Vector3) -> void:
	for id in mini(creatures.size(), _ki.size()):
		if _ki[id] != K_GRAPPLER:
			continue
		var c: Dictionary = creatures[id]
		if not balive(c) or bdet(c) or blobs[bblob(c)].get("asleep", false):
			continue
		var bp: Vector3 = blobs[bblob(c)]["pos"]
		var cp := bp + boff(c)
		cp.y = Terrain.height(cp.x, cp.z) + _HALF_H["grappler"]
		var seg := b - a
		var t := clampf((cp - a).dot(seg) / maxf(seg.length_squared(), 1e-6), 0.0, 1.0)
		if (a + seg * t).distance_to(cp) < _RADIUS["grappler"]:
			glog_ghosts += 1
			c["g_gh"] = int(c.get("g_gh", 0)) + 1
			return


func _tlog_step(dt: float) -> void:
	_tl_t += dt
	if _tshoot_on:
		_tshoot(dt)
	if _tl_t < _tl_next:
		return
	_tl_next = _tl_t + 5.0
	var wl := ""
	for w in Game.wing:
		if w != null and w != Game.player and "callsign" in w:
			wl += " %s:%s/%d" % [w.callsign, "up" if w.alive else "KIA", int(w.latched) if "latched" in w else 0]
	if not authority:
		# (a client: the leaps it drew from the host's snapshots, their mean time in the air and
		# top height, and the kills it tumbled out of the air)
		LogBatch.out("TLOG client t %.0f leaps seen %d (%.2f s in the air, top lift %.1f m) tumbles %d" % [_tl_t, tl["c_leaps"],
			float(tl["c_air_s"]) / maxf(float(tl["c_leaps"]), 1.0), tl["c_lift"], tl["tumbles"]])
		return
	print(tlog_line() + " | wing latches %d%s | tumbles %d" % [tl["latch_w"], wl, tl["tumbles"]])


func tlog_line() -> String:
	var n := maxi(int(tl["leaps"]), 1)
	return "TLOG t %.0f wind %d (%.2f s) leaps %d v %.1f/%.1f m/s apex %.1f m | latch %d (%.2f s) miss %d (%.2f s) latch%% %.0f | air kills %d | shots %d air hits %d (%.0f%%)" % [
		_tl_t, tl["wind"], float(tl["wind_s"]) / maxf(float(tl["wind"]), 1.0), tl["leaps"], float(tl["v"]) / n, tl["vmax"],
		float(tl["apex"]) / n, tl["latch"], float(tl["latch_s"]) / maxf(float(tl["latch"]), 1.0), tl["miss"],
		float(tl["miss_s"]) / maxf(float(tl["miss"]), 1.0), 100.0 * float(tl["latch"]) / n, tl["air_kill"], tl["shots"],
		tl["air_hits"], 100.0 * float(tl["air_hits"]) / maxf(float(tl["shots"]), 1.0)]


func _tshoot(dt: float) -> void:
	_tl_shot -= dt
	if _tl_shot > 0.0 or Game.player == null or Game.weapons == null:
		return
	_tl_shot = 0.1
	var eye: Vector3 = Game.player.pos + Vector3(0, 12.0, 0)
	var picks: Array = []
	for c in _active:
		if not balive(c) or _ki[int(c["id"])] != K_TANK or (_fl[int(c["id"])] & F_AIR) == 0 or c.has("flung"):
			continue
		var d := Vector2(bpos(c).x - eye.x, bpos(c).z - eye.z).length()
		if d > 25.0 and d < 400.0 and _lift[c["id"]] > 1.0:
			picks.append(c)
	if picks.is_empty():
		return
	_tl_i += 1
	var c: Dictionary = picks[_tl_i % picks.size()]
	var lv: Vector3 = c["lv"]
	var aim := Vector3.ZERO
	var t := 0.0
	for k in 3:  # (led: where it'll be when the round gets there)
		var p: Vector3 = bpos(c) + Vector3(lv.x, 0, lv.z) * t
		var lift := maxf(_lift[c["id"]] + lv.y * t - 0.5 * LEAP_G * t * t, 0.0)
		aim = Vector3(p.x, Terrain.height(p.x, p.z) + lift + float(_HALF_H["tank"]), p.z)
		t = eye.distance_to(aim) / Weapons.BULLET_SPEED
	tl["shots"] = int(tl["shots"]) + 1
	Game.weapons._spawn(eye, Weapons.launch((aim - eye).normalized(), Vector3.ZERO), 1.5, 0.0, 1.0, true, Game.player.slot)


## Tests (--pin): the n nearest free Tank-class within 300 m all land on pilot p at once. part (a CLING_PARTS
## name; "": where each lands): every one put on that part instead (debug scenes' latch "part").
func test_latch(p, n: int, part := "") -> int:
	var got := _test_latch(p, n)
	var pi := CLING_PARTS.find(part)
	if pi >= 0 and got > 0:
		var list: Array = latched.get(p.slot, [])
		for c in list.slice(list.size() - got):
			c["part"] = pi
		latched_changed.emit(p.slot, list.size())
	return got


func _test_latch(p, n: int) -> int:
	var cand: Array = []
	for c in _active:
		if balive(c) and bkind(c) == "tank" and not ((_fl[c["id"]] & F_LATCHED) != 0) and (_fl[int(c["id"])] & (F_AIR | F_SWING)) == 0:
			var d := bpos(c).distance_to(p.sim_pos)
			if d < 300.0:
				cand.append([d, c])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var got := 0
	for e in cand.slice(0, n):
		if _cling_full(p):
			break
		# (as if each had leapt from where it stood: ~35 m/s in at the hull, a little rise)
		var from: Vector3 = bpos(e[1] as Dictionary)
		var hit := Vector3(0, randf_range(2.0, 17.0), 0)  # (somewhere up the machine: the parts spread)
		var into: Vector3 = p.sim_pos + hit - from
		_latch_on(e[1], p, into.normalized() * 35.0 + Vector3(0, 4.0, 0), p.sim_pos + hit - into.normalized() * 3.0)
		got += 1
	return got


## Tests: how many free Tank-class within r m of p (counting stops at most).
func count_tanks_near(p: Vector3, r: float, most: int) -> int:
	var n := 0
	for c in _active:
		if balive(c) and bkind(c) == "tank" and not ((_fl[c["id"]] & F_LATCHED) != 0) and bpos(c).distance_to(p) < r:
			n += 1
			if n >= most:
				break
	return n


## Tests (Misconduct's --conduct-test=bus_clingers): the n nearest free Tank-class within r m of an
## allied vehicle u (Allies.Unit: a bus) put on it as if they'd landed (no pounce: a vehicle has no
## hull parts to hit). Returns how many.
func test_latch_unit(u, n: int, r := 600.0) -> int:
	var cand: Array = []
	for c in _active:
		if balive(c) and bkind(c) == "tank" and not ((_fl[c["id"]] & F_LATCHED) != 0) and (_fl[int(c["id"])] & (F_AIR | F_SWING)) == 0:
			var d := bpos(c).distance_to(u.sim_pos)
			if d < r:
				cand.append([d, c])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for e in cand.slice(0, n):
		_latch_on(e[1], u)
	return mini(cand.size(), n)


## Debug scenes ("leap"): the n nearest free Tank-class within leap reach of pilot p spring at it
## now, as their own pounce does (_leap: the real arc, the latch and its slam where it meets the
## hull), set on p as their prey. Unlike test_latch nothing is put on the hull by hand: what
## misses, misses. Returns how many leapt.
func test_leap(p, n: int) -> int:
	var cand: Array = []
	for c in _active:
		if balive(c) and bkind(c) == "tank" and not ((_fl[c["id"]] & F_LATCHED) != 0) and (_fl[int(c["id"])] & (F_AIR | F_SWING)) == 0:
			var d := Vector2(bpos(c).x - p.sim_pos.x, bpos(c).z - p.sim_pos.z).length()
			if d < 85.0:
				cand.append([d, c])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var got := 0
	for e in cand.slice(0, n):
		var c: Dictionary = e[1]
		story_prey(c, p)
		if _fl[int(c["id"])] & F_WIND:
			_end_wind(c)
		_leap(c, p, float(e[0]))
		got += 1
	return got


## --clawtest=off0 / off1 / off2 / off3 (bits: 1 its left claw, 2 its right; 0 none): no volley; every Grappler-class
## near its prey (_sep_g) is left with exactly those claws gone (a trait's lost claw put back first; then _claw_off: the
## stump and the gore, as shot off; online, everyone told). --clawtest=offswing: whole, then the club it swipes with
## taken off in its first swipe's wind-up; --clawtest=offslam: both in its first slam's wind-up (once). Tests: a blow
## can't come from a claw that's gone (--grapplog: GATK / GHIT / GMISS / GDMG).
static func _ct_off_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--clawtest=off"):
			return String(a).substr(14)
	return ""
var _ct_off_s := _ct_off_arg()
var _ct_off := 0 if _ct_off_s == "" else (4 if _ct_off_s in ["swing", "slam"] else 8 + (int(_ct_off_s) & 3))  # (8: off0..off3, 4: mid-attack, -1: done)
var _ct_off_fresh := true


func _claw_test_off() -> void:
	for c in _sep_g:
		if not balive(c):
			continue
		var bits := _ct_off & 3
		var id := int(c["id"])
		if _ct_off == 4:
			if _ct_off_fresh:
				_ct_off_fresh = false
				_cl[id] = 0  # (whole to start with: a trait's lost claw put back)
				c["chl"] = CLAW_HP
				c["chr"] = CLAW_HP
				_claw_show(c)
			var s = c.get("swing")
			if not (s is Dictionary) or int(s["a"]) == ATK_POUNCE or (int(s["a"]) == ATK_SLAM) != (_ct_off_s == "slam") \
					or float(s["t"]) > swing_t(int(s["a"])).x * 0.6:
				continue  # (waits for that attack's wind-up: shot off before the blow comes)
			bits = 3 if int(s["a"]) == ATK_SLAM else (CLAW_BIT_R if float(s["side"]) > 0.0 else CLAW_BIT_L)
			_ct_off = -1  # (once)
		elif _cl[id] == bits:
			continue
		elif (_cl[id] & ~bits) != 0:
			_cl[id] = 0  # (a trait's lost claw that isn't one of these: put back)
			c["chl"] = CLAW_HP
			c["chr"] = CLAW_HP
			_claw_show(c)
		for bit in [CLAW_BIT_L, CLAW_BIT_R]:
			if bits & bit:
				_claw_off(c, bit)
		LogBatch.out("CLAWTEST off: #%d claws lost %d%s" % [id, int(_cl[id]),
			(" (mid %s side %+d, %.2f s in)" % [["SWIPE", "SLAM", "DASH", "HSWIPE"][int(c["swing"]["a"]) & 3], int(c["swing"]["side"]), float(c["swing"]["t"])]) if c.has("swing") else ""])


func _claw_test(dt: float) -> void:
	if _ct_off != 0:
		if _ct_off > 0:
			_claw_test_off()
		return
	if _ct_step < 0:
		return
	if _ct_c.is_empty() or not balive(_ct_c):
		_ct_c = {}
		var bd := 200.0
		for c in _sep_g:
			if balive(c) and _tn > 0:
				var d := Vector2(_tpx[0] - bpos(c).x, _tpz[0] - bpos(c).z).length()
				if d < bd:
					bd = d
					_ct_c = c
		if _ct_c.is_empty():
			return
		_ct_t = 3.0
	_ct_t -= dt
	if _ct_t > 0.0:
		return
	_ct_t = 0.12
	var c := _ct_c
	# [label, lateral (m, its right +), height, from the side (0 ahead, 1 its right flank), AP]
	var plan := [["front centre (the gap) rifle", 0.0, 8.0, 0, false], ["front centre (the gap) rifle", 0.0, 8.0, 0, false],
		["front right claw rifle", 6.0, 8.0, 0, false], ["front right claw rifle", 6.0, 8.0, 0, false],
		["front left claw rifle", -6.0, 8.0, 0, false],
		["right flank rifle", 0.0, 8.0, 1, false], ["right flank rifle", 0.0, 8.0, 1, false],
		["front left claw AP", -6.0, 8.0, 0, true], ["front right claw AP", 6.0, 8.0, 0, true], ["front centre (the gap) AP", 0.0, 8.0, 0, true],
		["right flank AP", 0.0, 8.0, 1, true]]
	var label: String
	var lat: float
	var hy: float
	var flank: int
	var ap: bool
	if _ct_step < plan.size():
		var s: Array = plan[_ct_step]
		label = s[0]
		lat = s[1]
		hy = s[2]
		flank = s[3]
		ap = s[4]
	elif int(_cl[c["id"]]) & (CLAW_BIT_L if _ct_left else CLAW_BIT_R) == 0:
		label = "front %s claw rifle (shoot it off)" % ("left" if _ct_left else "right")
		lat = -6.0 if _ct_left else 6.0
		hy = 8.0
		flank = 0
		ap = false
	else:
		LogBatch.out("CLAWTEST done: #%d claws lost %d, claw hp L %.2f R %.2f" % [c["id"], int(_cl[c["id"]]), float(c.get("chl", CLAW_HP)), float(c.get("chr", CLAW_HP))])
		_ct_step = -1
		return
	var probe := _ct_step < plan.size()  # (a measuring round: the claws can't break on it)
	_ct_step += 1
	var yaw := float(byaw(c))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var aim: Vector3 = bpos(c) + right * lat + Vector3(0, hy, 0)
	var from_dir := right if flank == 1 else fwd  # (where the gun is, from it)
	var a := aim + from_dir * 90.0
	var b := aim - from_dir * 30.0
	var got := trace(a, b)
	if got.is_empty() or not is_same(got, c):
		LogBatch.out("CLAWTEST %s: the trace hit %s" % [label, "nothing" if got.is_empty() else "#%d" % got["id"]])
		return
	var hp_was := float(bhp(c))
	var hp0 := 1000.0  # (for the test round: it mustn't die of it)
	set_bhp(c, hp0)
	var cl_was := [float(c.get("chl", CLAW_HP)), float(c.get("chr", CLAW_HP))]
	if probe:
		c["chl"] = 1000.0
		c["chr"] = 1000.0
	var dmg := Weapons.AP_DMG * Weapons.AP_BIG if ap else 1.5
	var was := hit_cause
	hit_cause = CAUSE_AP if ap else CAUSE_RIFLE
	hit(c, dmg, (b - a).normalized(), 0, hit_point)
	hit_cause = was
	var claw_took := 0.0
	if probe:
		claw_took = 2000.0 - float(c["chl"]) - float(c["chr"])
		c["chl"] = cl_was[0]
		c["chr"] = cl_was[1]
	LogBatch.out("CLAWTEST %s: %.2f in, body took %.2f%s (claws lost %d, claw hp L %.2f R %.2f)" % [label, dmg, hp0 - float(bhp(c)),
		", the claw %.2f" % claw_took if probe else "", int(_cl[c["id"]]), float(c.get("chl", CLAW_HP)), float(c.get("chr", CLAW_HP))])
	set_bhp(c, hp_was)


func _mass_prof(t0: int, n: int) -> void:
	var now := Time.get_ticks_usec()
	_mpf[0] += now - t0
	_mpf[1] += 1
	_mpf[2] += n
	_mpf[4] = maxi(_mpf[4], now - t0)
	if _mpf[3] == 0:
		_mpf[3] = now
	elif now - int(_mpf[3]) > 2000000:
		var frames := maxf((now - int(_mpf[3])) / 1000000.0 * Engine.get_frames_per_second(), 1.0)
		LogBatch.out("MASS fire: %.4f ms/frame  %d checks (worst %d us; %d past the box, %d creatures looked at)  %d struck  %d mass kills total | trace_mass %.4f ms/frame  %d calls (worst %d us)  %d hit" % [
			_mpf[0] / 1000.0 / frames, _mpf[1], _mpf[4], _mtest, _mscan, _mpf[2], mass_kills, _tmpf[0] / 1000.0 / frames, _tmpf[1], _tmpf[3], _tmpf[2]] + _mbuilt)
		_mbuilt = ""
		_mpf = [0, 0, 0, now, 0]
		_tmpf = [0, 0, 0, 0]
		_mtest = 0
		_mscan = 0
