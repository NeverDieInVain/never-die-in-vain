extends RefCounted
## BUILDINGS AND WALLS BETWEEN A LASER-CLASS AND ITS TARGET (0.7.12, the Developer 2026-12-25: "buildings and other stuff should block LOS as
## well", "buildings in general, seawall concrete wall"). LaserNet's terrain sight line is a height field 31 m a cell: hills and woods, no
## houses, and THE SEAWALL as a smeared ridge that let a TSF close behind it be seen (the trace lets the target's last NEAR_TGT m off).
## This asks the real things, for a line that has already passed the terrain, the range and the charge:
##   the hard props (laser.fire.sight.buildings), the ones that stop the Heavy Laser-class (HeavyLaser.hard_block): the standing buildings, the works'
##     and hangars' boxes, a Hive's rocks and spire, the landmarks. A building that has come down is no cover;
##   THE SEAWALL's concrete (laser.fire.sight.ground), exactly (SeawallSite.cut): only over the top or through a breach is open.
## HIDDEN is the body, not a point of it: five points (LaserTunnels.body: chest, head, the shoulders, hips). To be seen: the chest and two
## more; it stays seen until fewer than two are. One pole or a wall's edge flickers nothing.
## LaserNet keeps the answers (SOLID_TTL) and has a budget of lines a tick. The ceiling the HUD shows is the terrain's still.

const LaserTunnels = preload("res://scripts/laser_tunnels.gd")
const LET_EYE := 4.0  # m: what's this close to its eye never blocks it (its own rubble)
const LET_END := 0.5  # ... and to the point on the machine
const LET_WORK := 12.0  # an installation or a ship: its own walls are no cover for it (HeavyLaser.LET_END)

const CELL := 64.0  # m: the index's
const SKIN := 0.05  # m: a line this shallow in a box's edge isn't stopped

var lines := 0  # asked since the start
# THE INDEX of what's hard: every item in each cell its footprint is in, and each cell's highest top (a line over it there passes
# with one look). A building's box is read as it stands now (Props.tree_solids: a big one loses its top, BuildingWounds; broken: gone).
var _pr = null
var _sig := -1
var _has := false
var _n := 0  # cells a side
var _top := PackedFloat32Array()  # cell -> its highest top (world)
var _at := PackedInt32Array()  # cell -> where its items start in _items (one more at the end)
var _items := PackedInt32Array()
var _id := PackedInt32Array()  # item -> its breakable id; -1 a works' box, a rock, a landmark
var _c := PackedVector3Array()
var _h := PackedVector3Array()
var _cs := PackedFloat32Array()
var _sn := PackedFloat32Array()


## Is there anything here to hide behind? (a zone with none: nothing is ever asked)
func any() -> bool:
	if LaserNet.BUILDINGS and _props():
		return true
	return not LaserNet.SEES_THROUGH and SeawallSite.current != null and is_instance_valid(SeawallSite.current)


func _props() -> bool:
	var pr = Game.props
	if pr == null or not is_instance_valid(pr):
		_pr = null
		return false
	var sig: int = pr.solids.size() * 100003 + pr._bld_grid.size() * 31 + pr.tree_solids.size()
	if is_same(pr, _pr) and sig == _sig:
		return _has
	_pr = pr
	_sig = sig
	_index()
	return _has


func _add(id: int, c: Vector3, h: Vector3, cs: float, sn: float) -> void:
	_id.append(id)
	_c.append(c)
	_h.append(h)
	_cs.append(cs)
	_sn.append(sn)


func _index() -> void:
	var t0 := Time.get_ticks_usec()
	for a in [_id, _c, _h, _cs, _sn]:
		a.clear()
	var seen := {}
	for k in _pr._bld_grid:
		for id: int in _pr._bld_grid[k]:
			if not seen.has(id):
				seen[id] = true
				var b: AABB = _pr.tree_solids[id]
				_add(id, b.get_center(), Vector3(_pr.prop_hx[id], b.size.y * 0.5, _pr.prop_hz[id]), cos(_pr.prop_yaw[id]), sin(_pr.prop_yaw[id]))
	for b: AABB in _pr.solids:
		_add(-1, b.get_center(), b.size * 0.5, 1.0, 0.0)
	for src in [_pr.hive_rocks, _pr.landmarks]:
		if src != null:
			for i in src._ob_c.size():
				_add(-1, src._ob_c[i], src._ob_h[i], src._ob_cs[i], src._ob_sn[i])
	_has = not _id.is_empty() or _pr.hive_spire != null
	_n = ceili(Terrain.HALF * 2.0 / CELL)
	_top.resize(_n * _n)
	_top.fill(-INF)
	var cnt := PackedInt32Array()
	cnt.resize(_n * _n + 1)
	var spans := PackedInt32Array()
	for i in _id.size():
		var c := _c[i]
		var h := _h[i]
		var ex := absf(h.x * _cs[i]) + absf(h.z * _sn[i])
		var ez := absf(h.x * _sn[i]) + absf(h.z * _cs[i])
		var x0 := clampi(floori((c.x - ex + Terrain.HALF) / CELL), 0, _n - 1)
		var x1 := clampi(floori((c.x + ex + Terrain.HALF) / CELL), 0, _n - 1)
		var z0 := clampi(floori((c.z - ez + Terrain.HALF) / CELL), 0, _n - 1)
		var z1 := clampi(floori((c.z + ez + Terrain.HALF) / CELL), 0, _n - 1)
		spans.append_array([x0, x1, z0, z1])
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				cnt[z * _n + x] += 1
				_top[z * _n + x] = maxf(_top[z * _n + x], c.y + h.y)
	_at.resize(_n * _n + 1)
	var s := 0
	for k in _n * _n + 1:
		_at[k] = s
		s += cnt[k]
	_items.resize(s)
	var put := _at.duplicate()
	for i in _id.size():
		for z in range(spans[i * 4 + 2], spans[i * 4 + 3] + 1):
			for x in range(spans[i * 4], spans[i * 4 + 1] + 1):
				_items[put[z * _n + x]] = i
				put[z * _n + x] += 1
	LogBatch.out("LASERCOVER buildings in the sight lines: %d hard props, %d entries, indexed in %.0f ms" % [_id.size(), s, (Time.get_ticks_usec() - t0) / 1000.0])


## Is the straight line a -> b stopped? (`let`: m at b's end let off)
func blocked(a: Vector3, b: Vector3, let := LET_END) -> bool:
	lines += 1
	if not LaserNet.SEES_THROUGH and SeawallSite.current != null and is_instance_valid(SeawallSite.current) and SeawallSite.current.cut(a, b) >= 0.0:
		return true
	if not LaserNet.BUILDINGS or not _props():
		return false
	var d := a.distance_to(b)
	if d <= LET_EYE + let + 1.0:
		return false
	var s := a.lerp(b, LET_EYE / d)
	var e := a.lerp(b, 1.0 - let / d)
	if _pr.hive_spire != null and _pr.hive_spire.cut(s, e) >= 0.0:
		return true
	# cell by cell from the target's end (what hides it is mostly close to it)
	var dx := s.x - e.x
	var dy := s.y - e.y
	var dz := s.z - e.z
	var gx := (e.x + Terrain.HALF) / CELL
	var gz := (e.z + Terrain.HALF) / CELL
	var cx := floori(gx)
	var cz := floori(gz)
	var sx := 1 if dx > 0.0 else -1
	var sz := 1 if dz > 0.0 else -1
	var stx := CELL / absf(dx) if absf(dx) > 1e-6 else INF
	var stz := CELL / absf(dz) if absf(dz) > 1e-6 else INF
	var nx := (float(cx + (1 if sx > 0 else 0)) - gx) * CELL / dx if absf(dx) > 1e-6 else INF
	var nz := (float(cz + (1 if sz > 0 else 0)) - gz) * CELL / dz if absf(dz) > 1e-6 else INF
	var t := 0.0
	while t < 1.0:
		var t1 := minf(minf(nx, nz), 1.0)
		if cx >= 0 and cz >= 0 and cx < _n and cz < _n:
			var k := cz * _n + cx
			if minf(e.y + dy * t, e.y + dy * t1) < _top[k]:
				for q in range(_at[k], _at[k + 1]):
					if _hit(_items[q], s, e):
						return true
		if nx < nz:
			cx += sx
			nx += stx
		else:
			cz += sz
			nz += stz
		t = t1
	return false


## Does s -> e go into item i?
func _hit(i: int, s: Vector3, e: Vector3) -> bool:
	var c := _c[i]
	var h := _h[i]
	var id := _id[i]
	if id >= 0:
		if _pr.broken[id] != 0:
			return false
		var b: AABB = _pr.tree_solids[id]
		c.y = b.position.y + b.size.y * 0.5
		h.y = b.size.y * 0.5
	if minf(s.y, e.y) > c.y + h.y or maxf(s.y, e.y) < c.y - h.y:
		return false
	var cs := _cs[i]
	var sn := _sn[i]
	var ax := s.x - c.x
	var az := s.z - c.z
	var bx := e.x - s.x
	var bz := e.z - s.z
	var t0 := 0.0
	var t1 := 1.0
	var o := ax * cs - az * sn
	var v := bx * cs - bz * sn
	var r := h.x - SKIN
	if absf(v) < 1e-6:
		if absf(o) > r:
			return false
	else:
		t0 = maxf(t0, (-r - o) / v if v > 0.0 else (r - o) / v)
		t1 = minf(t1, (r - o) / v if v > 0.0 else (-r - o) / v)
		if t0 > t1:
			return false
	o = ax * sn + az * cs
	v = bx * sn + bz * cs
	r = h.z - SKIN
	if absf(v) < 1e-6:
		if absf(o) > r:
			return false
	else:
		t0 = maxf(t0, (-r - o) / v if v > 0.0 else (r - o) / v)
		t1 = minf(t1, (r - o) / v if v > 0.0 else (-r - o) / v)
		if t0 > t1:
			return false
	o = s.y - c.y
	v = e.y - s.y
	r = h.y
	if absf(v) < 1e-6:
		return absf(o) <= r
	t0 = maxf(t0, (-r - o) / v if v > 0.0 else (r - o) / v)
	t1 = minf(t1, (r - o) / v if v > 0.0 else (-r - o) / v)
	return t0 <= t1


## Is a machine with its feet at f, `top` m tall, hidden from `eye`? `was`: it had it a moment ago.
func hidden(eye: Vector3, f: Vector3, top: float, was: bool) -> bool:
	var pts := LaserTunnels.body(eye, f, top)
	var need := 2 if was else 3
	var got := 0
	for k in pts.size():
		if not blocked(eye, pts[k]):
			got += 1
			if got >= need:
				return false
		elif (k == 0 and not was) or got + pts.size() - 1 - k < need:
			return true
	return true


## Where on it the beam goes (m over its feet): the usual 5 m if that's in the open, else the first of its body's points that is.
func aim_up(eye: Vector3, f: Vector3, top: float) -> Vector3:
	var at := Vector3(0, 5, 0)
	if any() and blocked(eye, f + at):
		for p in LaserTunnels.body(eye, f, top):
			if not blocked(eye, p):
				return p - f
	return at
