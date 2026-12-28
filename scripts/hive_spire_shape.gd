class_name HiveSpireShape
extends RefCounted
## THE NAVAL HIVE's SPIRE, HARD (the Developer 2026-11-17: "do the entire thing as a existing model -> GPT refine ->
## meshy ... would need proper collision, texture etc"): the Meshy spire's own outline, baked from its mesh by
## tools/blender/hive_spire_naval.py into the zone's monument "shape" file (JSON):
##   bands   one every dy m up the model: [cx, cz, r_0 .. r_(n-1)], the band's centre (model space, the crown leans) and
##           the outermost surface's distance from it in n directions round it (0: nothing there)
##   core    the model's solid-from-the-ground height on a step m grid (model space), for tools/gen_hive.gd: the
##           heightmap's core inside the mesh, so the flight's ground, laser sight lines and the BETA meet the spire
## (Godot's rotation.y = -yaw: world = (lx cos - lz sin, lx sin + lz cos); _local is its inverse.)
## Props.collide asks collide(): a machine is pushed out of the band it's in (or up onto a ledge when the band over its
## feet is clear). Nothing breaks it.
##
## AND IN THE WAY OF SHOTS AND SIGHT (the Developer 2026-12-24: "hive spires they seem to not have collision / or LOS blocking, its a
## large structure and should function as such"; the heightmap's core is 100-450 m inside the drawn faces, so the ground's own tests
## let every line through the outer rock): cut(), the same outline exactly. Props.trace_building asks it (los_exact, the wing's
## sight and muzzles, AUTO, missiles, beams, the Heavy Laser-class), Weapons._spawn once a round, LaserNet raises its cover with
## column(), CityNav.route takes the AI round it with way_round(). `current` is null on a map with no spire: one test, no more.

const Foot := preload("res://scripts/spire_foot.gd")

static var current: HiveSpireShape = null  # this map's (HiveSite.attach; gone with its HiveSite)

var c := Vector3.ZERO  # the model's origin, world
var yaw := 0.0  # rad: world = c + R(-yaw) * local (HiveSite turns the mesh by -yaw)
var _cy := 1.0  # its cosine and sine
var _sy := 0.0
var dy := 10.0
var n := 64
var bands: Array[PackedFloat32Array] = []
var rmax := PackedFloat32Array()
var rway := PackedFloat32Array()  # each band's reach from the origin, all but its furthest 5% of ways (THE HIVE's few long fins): way_round
var top := 0.0
var _dir := PackedVector2Array()  # the n ways round, flat
var reach := 0.0  # the largest band reach from the origin, m (a cheap first test)


var _foot: Foot = null


## This map's spire as the BETA go round it (spire_foot.gd), worked out the first time it's asked for; null on a map with none.
static func foot() -> Foot:
	if current == null or Foot.off:
		return null
	if current._foot == null:
		var t0 := Time.get_ticks_usec()
		current._foot = Foot.new(current)
		LogBatch.out("SPIRE FOOT: %.0f m at its widest, %d boxes in %d cells, %.1f ms" % [current._foot.r_max, current._foot.whole.size(), current._foot.cells.size(),
			(Time.get_ticks_usec() - t0) / 1000.0])
	return current._foot


static func load_at(path: String, origin: Vector3, yaw_deg: float) -> HiveSpireShape:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("HiveSpireShape: can't read %s" % path)
		return null
	var j = JSON.parse_string(f.get_as_text())
	if not (j is Dictionary) or not j.has("bands"):
		push_error("HiveSpireShape: %s has no bands" % path)
		return null
	var s := HiveSpireShape.new()
	s.c = origin
	s.yaw = deg_to_rad(yaw_deg)
	s._cy = cos(s.yaw)
	s._sy = sin(s.yaw)
	s.dy = float(j["dy"])
	s.n = int(j["n"])
	for k in s.n:
		s._dir.append(Vector2.from_angle(TAU * k / s.n))
	for b in j["bands"]:
		var pa := PackedFloat32Array(b)
		s.bands.append(pa)
		var m := 0.0
		for k in range(2, pa.size()):
			m = maxf(m, pa[k])
		s.rmax.append(m)
		var srt := pa.slice(2)
		srt.sort()
		s.rway.append(Vector2(pa[0], pa[1]).length() + srt[int(srt.size() * 0.95)])
		s.reach = maxf(s.reach, Vector2(pa[0], pa[1]).length() + m)
	s.top = s.dy * s.bands.size()
	return s


func _local(p: Vector3) -> Vector3:
	var q := p - c
	return Vector3(q.x * _cy + q.z * _sy, q.y, -q.x * _sy + q.z * _cy)


func _world_dir(v: Vector3) -> Vector3:
	return Vector3(v.x * _cy - v.z * _sy, v.y, v.x * _sy + v.z * _cy)


## The band's surface distance from its centre toward local flat direction (ang, rad).
func _r(b: int, ang: float) -> float:
	var pa := bands[b]
	var u := fposmod(ang / TAU, 1.0) * n
	var k := int(u) % n
	# (the straight face between the two, as cut() crosses it)
	var r0 := pa[2 + k]
	var r1 := pa[2 + (k + 1) % n]
	var st := TAU / n
	var f := (u - floorf(u)) * st
	var d := r0 * sin(f) + r1 * sin(st - f)
	return r0 * r1 * sin(st) / d if d > 1e-6 else 0.0


## The push-out of a machine at pos (feet), this radius and tall, or ZERO.
func collide(pos: Vector3, radius: float, height: float) -> Vector3:
	var l := _local(pos)
	if l.y > top or l.y + height < 0.0 or Vector2(l.x, l.z).length() > reach + radius:
		return Vector3.ZERO
	var b0 := clampi(floori(l.y / dy), 0, bands.size() - 1)
	var b1 := clampi(floori((l.y + height) / dy), 0, bands.size() - 1)
	var best := 0.0
	var push := Vector3.ZERO
	for b in range(b0, b1 + 1):
		var pa := bands[b]
		var v := Vector2(l.x - pa[0], l.z - pa[1])
		var d := v.length()
		if d > rmax[b] + radius:
			continue
		var r := _r(b, atan2(v.y, v.x))
		var pen := r + radius - d
		if pen <= best:
			continue
		best = pen
		var dir := v / d if d > 0.01 else Vector2(1.0, 0.0)
		push = Vector3(dir.x * pen, 0.0, dir.y * pen)
		if b == b0 and b0 + 1 < bands.size():
			# standing on a ledge: the band over the feet clear here, so up is the short way out
			var up := float(b0 + 1) * dy - l.y
			var pb := bands[b0 + 1]
			var vb := Vector2(l.x - pb[0], l.z - pb[1])
			if up < pen and vb.length() > _r(b0 + 1, atan2(vb.y, vb.x)) + radius * 0.5:
				push = Vector3(0.0, up, 0.0)
	if best <= 0.0:
		return Vector3.ZERO
	return _world_dir(push)


## Where (0..1) the line a -> b first goes into the spire, -1 never; `grow`: its outline that many m wider. A start inside it (a gun
## poking into the face it stands at) going out is let out, going in stops there.
func cut(a: Vector3, b: Vector3, grow := 0.0) -> float:
	# (cheap first: the line's stretch in the round post of `reach` m about it, none for nearly every line on the map)
	var ax := a.x - c.x
	var az := a.z - c.z
	var dx := b.x - a.x
	var dz := b.z - a.z
	var l2 := dx * dx + dz * dz
	var rr := reach + grow
	var ac := ax * ax + az * az - rr * rr
	var t0 := 0.0
	var t1 := 1.0
	if l2 > 1e-6:
		var m := -(ax * dx + az * dz) / l2
		var h := m * m - ac / l2
		if h <= 0.0:
			return -1.0
		h = sqrt(h)
		t0 = maxf(m - h, 0.0)
		t1 = minf(m + h, 1.0)
	elif ac > 0.0:
		return -1.0
	var ay := a.y - c.y
	var dyy := b.y - a.y
	if absf(dyy) > 1e-6:
		var u0 := -ay / dyy
		var u1 := (top - ay) / dyy
		t0 = maxf(t0, minf(u0, u1))
		t1 = minf(t1, maxf(u0, u1))
	elif ay < 0.0 or ay > top:
		return -1.0
	if t0 >= t1:
		return -1.0
	var la := Vector2(ax * _cy + az * _sy, -ax * _sy + az * _cy)
	var ld := Vector2(dx * _cy + dz * _sy, -dx * _sy + dz * _cy)
	# band by band up (or down) the line, each its own stretch of it
	var nb := bands.size()
	var up := 1 if dyy >= 0.0 else -1
	var b0 := clampi(floori((ay + dyy * t0) / dy), 0, nb - 1)
	var b1 := clampi(floori((ay + dyy * t1) / dy), 0, nb - 1)
	var out := t0 <= 0.0  # (still in the rock it started in)
	var bi := b0
	while true:
		var s0 := t0
		var s1 := t1
		if b0 != b1:
			var e0 := (bi * dy - ay) / dyy
			var e1 := ((bi + 1) * dy - ay) / dyy
			s0 = maxf(t0, minf(e0, e1))
			s1 = minf(t1, maxf(e0, e1))
		if s0 <= s1:
			var h := _cut_band(bi, la, ld, s0, s1, grow, out)
			if h >= 0.0:
				return h
			if h > -1.5:
				out = false  # (-2: in the rock it started in all along)
		if bi == b1:
			return -1.0
		bi += up
	return -1.0


## cut()'s one band: the line la + ld t (flat, local) from t0 to t1 against the band's outline, way by way round its centre. Where it
## goes in, -1 it doesn't, -2 it started in the rock (`out`) and is still in it.
func _cut_band(bi: int, la: Vector2, ld: Vector2, t0: float, t1: float, grow: float, out: bool) -> float:
	var pa := bands[bi]
	var rm := rmax[bi] + grow
	var o := la - Vector2(pa[0], pa[1])
	var l2 := ld.length_squared()
	if l2 > 1e-6:
		var m := -o.dot(ld) / l2
		var h := m * m - (o.length_squared() - rm * rm) / l2
		if h <= 0.0:
			return -1.0
		h = sqrt(h)
		if m - h > t0:
			t0 = m - h
			out = false
		t1 = minf(t1, m + h)
		if t0 > t1:
			return -1.0
	var p := o + ld * t0
	var st := TAU / n
	var u := fposmod(p.angle(), TAU) / st
	var k := int(u) % n
	var r0 := pa[2 + k] + grow
	var r1 := pa[2 + (k + 1) % n] + grow
	var f := (u - floorf(u)) * st
	var dn := r0 * sin(f) + r1 * sin(st - f)
	if p.length() * dn < r0 * r1 * sin(st):  # (in it at this stretch's start: down onto a ledge's top, or it began there)
		if not out or (l2 > 1e-6 and p.dot(ld) < 0.0):
			return t0
	elif out:
		out = false
	if l2 <= 1e-6:
		return -2.0 if out else -1.0
	# round the centre from way to way, the way the line passes it: in each, the face (a straight one) and the next way's ray
	var turn := 1 if o.cross(ld) >= 0.0 else -1
	for i in n / 2 + 2:
		var ka := k if turn > 0 else (k + 1) % n
		var kb := (k + 1) % n if turn > 0 else k
		var va := _dir[ka] * (pa[2 + ka] + grow)
		var ray := _dir[kb]
		var e := ray * (pa[2 + kb] + grow) - va
		var q := ld.cross(e)
		if absf(q) > 1e-9:
			var w := va - o
			var t := w.cross(e) / q
			var g := w.cross(ld) / q
			if t > t0 and t <= t1 and g >= -1e-4 and g <= 1.0001:
				if not out:
					return t
				out = false  # (out of the rock it started in; it may go in again further on)
		# (past this way's far side within the stretch?)
		var cr := ld.cross(ray)
		if absf(cr) < 1e-9:
			break
		var tn := -o.cross(ray) / cr
		if tn > t1 or tn < t0 - 1e-6:
			break
		k = (k + turn + n) % n
	return -2.0 if out else -1.0


## Is p in it, or within `grow` m of it?
func inside(p: Vector3, grow := 0.0) -> bool:
	var l := _local(p)
	if l.y < 0.0 or l.y >= top:
		return false
	var b := clampi(floori(l.y / dy), 0, bands.size() - 1)
	var v := Vector2(l.x - bands[b][0], l.z - bands[b][1])
	return v.length() < _r(b, v.angle()) + grow


## Is it on the line a -> b?
static func hides(a: Vector3, b: Vector3) -> bool:
	return current != null and current.cut(a, b) >= 0.0


## How high (world) it's solid from the ground (its height there) up at (x, z), under its overhangs' lips not counted; -INF beside it
## (LaserNet's cover). From the ground, not the model's foot: that's sunk, and THE HIVE (COAST)'s is open underneath.
func column(x: float, z: float, ground: float) -> float:
	var l := _local(Vector3(x, c.y, z))
	if Vector2(l.x, l.z).length() > reach:
		return -INF
	var y := -INF
	for b in range(maxi(floori((ground + 4.0 - c.y) / dy), 0), bands.size()):
		var pa := bands[b]
		var v := Vector2(l.x - pa[0], l.z - pa[1])
		var d := v.length()
		if d > rmax[b] or d > _r(b, v.angle()):
			break
		y = c.y + (b + 1) * dy
	return y


## Its top, if the line from `from` along d (flat, normalised) runs into it within `ahead` m (`lateral` m wide), else -INF
## (Props.obstacle_top: there's no going over it, so FORMATION LOCK lets go).
func obstacle_top(from: Vector3, d: Vector3, ahead: float, lateral: float) -> float:
	return c.y + top if cut(from, from + d * ahead, lateral) >= 0.0 else -INF


## The flat direction nearest `d` with `ln` m clear of it from `from` (EjectPod.plan: the block's way out); d itself if none.
func open_way(from: Vector3, d: Vector3, ln: float) -> Vector3:
	for k in 7:
		for s: float in ([1.0, -1.0] if k > 0 else [1.0]):
			var v := d.rotated(Vector3.UP, s * k * PI / 6.0)
			if cut(from, from + v * ln, 6.0) < 0.0:
				return v
	return d


const ROUND_GAP := 45.0  # m off its widest the AI goes round it
const ROUND_LOOK := 260.0  # m ahead at most the point it heads for on the way


## Where a machine at `from` heads for `goal`: the goal, or with the spire between them (or the goal in it) a point on the way round it,
## the shorter side (CityNav.route: every move of the wing's and the builder's pilots). At its own height: over a narrower stretch of it
## the way's shorter.
func way_round(from: Vector3, goal: Vector3) -> Vector3:
	var a := Vector2(from.x - c.x, from.z - c.z)
	var g := Vector2(goal.x - c.x, goal.z - c.z)
	var ab := g - a
	var l2 := ab.length_squared()
	if from.y > c.y + top or l2 < 1.0:
		return goal
	var m := clampf(-a.dot(ab) / l2, 0.0, 1.0)
	if (a + ab * m).length() > reach + ROUND_GAP:
		return goal  # (nowhere near it)
	# (the outline at the machine's own height: its feet to 60 m over them)
	var r := 0.0
	var b0 := clampi(floori((from.y - c.y) / dy), 0, bands.size() - 1)
	for b in range(b0, mini(b0 + ceili(60.0 / dy), bands.size())):
		r = maxf(r, rway[b])
	r += ROUND_GAP
	if g.length() < reach and _in_rock(goal):  # (its slot's in the rock: the first clear place straight out from there)
		var out := (g if g.length() > 1.0 else a).normalized()
		while g.length() < reach and (_in_rock(goal) or inside(Vector3(goal.x, c.y + 20.0, goal.z), 12.0)):  # (clear at its foot too)
			g += out * 25.0
			goal = Vector3(c.x + g.x, goal.y, c.z + g.y)
		if a.distance_to(g) < 1.0:
			return goal
	if _open(from, Vector3(goal.x - from.x, 0.0, goal.z - from.z)):
		return goal
	var side := 1.0 if a.cross(g) >= 0.0 else -1.0
	var al := maxf(a.length(), 1.0)
	var an := a / al
	var to: Vector2
	if al > r + 1.0:
		to = (-an).rotated(-side * asin(clampf(r / al, 0.0, 1.0)))  # (the line that just clears it)
	else:
		to = (an.rotated(side * PI * 0.5) + an * clampf((r - al) / 40.0, 0.0, 1.0)).normalized()  # (beside it: along, and out)
	for k in 5:  # (a fin of it standing out across the way: out along it, and round its end)
		if _open(from, Vector3(to.x, 0.0, to.y) * 120.0):
			break
		to = to.rotated(-side * PI / 7.0)
	to *= ROUND_LOOK
	return Vector3(from.x + to.x, goal.y, from.z + to.y)


## A machine's way from `from` along v (flat) clear of it, feet and head.
func _open(from: Vector3, v: Vector3) -> bool:
	for h: float in [2.0, 14.0]:
		var f := Vector3(from.x, from.y + h, from.z)
		if cut(f, f + v, 8.0) >= 0.0:
			return false
	return true


## Is a machine's place at p in it, or on the ground's own core within its walls (no way in to there)?
func _in_rock(p: Vector3) -> bool:
	if inside(p + Vector3(0.0, 2.0, 0.0), 12.0) or inside(p + Vector3(0.0, 14.0, 0.0), 12.0):
		return true
	var h := Terrain.height(p.x, p.z)
	return h > c.y + 50.0 and p.y < h + 60.0 and Vector2(p.x - c.x, p.z - c.z).length() < rway[mini(int(20.0 / dy), rway.size() - 1)] and inside(Vector3(p.x, c.y + 20.0, p.z))
