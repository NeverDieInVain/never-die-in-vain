extends RefCounted
## The defences' picture of the BETA and of which of their units the BETA go for (owned by
## scripts/defences.gd; the units join the shared Allies registry, scripts/allies.gd).
##
## - A BETA PICTURE for target selection (host): every BETA_EVERY s the living individuals
##   (swarm._active) are copied into flat arrays and counting-sorted into a coarse grid over the
##   defended area. nearest_beta() / pick_target() / pick_mass() answer from it with no
##   allocation.
## - EXPOSURE: every BETA individual looks at every swarm target each think (the swarm's cost is
##   per target), so of the line's ~100 units only MAX_EXPOSED are prey at once (unit.exposed:
##   Allies.swarm_targets takes those): the ones the BETA are closest to (unit.threat: distance
##   to the nearest individual or a formation's mass edge), refreshed round-robin.
## (No class_name: preloaded.)

const MAX_EXPOSED := 6
const EXPOSE_R := 520.0  # a unit further than this from every BETA is never exposed
const EXPOSE_EVERY := 1.0  # s: every unit's threat is refreshed this often (round-robin)
const BETA_EVERY := 0.15  # s between BETA pictures
const CELL := 128.0
const MAX_DIM := 160  # grid cells per side at most (the cell grows instead)
const MARGIN := 2600.0  # the grid covers the units' area plus this

var units: Array = []  # the defences' units (anything with pos, alive, radius, threat, exposed, targetable)
var _exposed: Array = []  # this moment's exposed units
var _rr := 0
var _expose_t := 0.0
var _beta_t := 0.0

# The BETA picture: flat arrays, rebuilt every BETA_EVERY.
var bn := 0
var bx := PackedFloat32Array()
var bz := PackedFloat32Array()
var by := PackedFloat32Array()
var bid := PackedInt32Array()
var bk := PackedByteArray()  # Swarm.KIND_I
# Grid: cell c's individuals are _ghead[c], then _gnext[that], ... until -1 (indices into the arrays above).
var _gx0 := 0.0
var _gz0 := 0.0
var _gcell := CELL
var _gw := 0
var _gh := 0
var _ghead := PackedInt32Array()
var _gnext := PackedInt32Array()
var last_d := INF  # distance of the last nearest_beta() / pick_target() answer
var us_picture := 0  # --prof: usec this tick
var us_threat := 0


## Host, every tick: the picture (every BETA_EVERY), then a slice of the threats.
func update(dt: float) -> void:
	var swarm = Game.swarm
	if swarm == null:
		return
	var t0 := Time.get_ticks_usec()
	_beta_t -= dt
	if _beta_t <= 0.0:
		_beta_t = BETA_EVERY
		_beta_picture(swarm)
	var t1 := Time.get_ticks_usec()
	_refresh_threat(dt)
	us_picture = t1 - t0
	us_threat = Time.get_ticks_usec() - t1


## A unit died or stopped being prey: drop it from the exposed set now.
func withdraw(u) -> void:
	u.exposed = false
	_exposed.erase(u)


## Round-robin: a slice of the units gets its threat (distance to the nearest BETA, individuals
## or a formation's mass) refreshed each tick; every EXPOSE_EVERY the exposed set is re-picked.
func _refresh_threat(dt: float) -> void:
	var n := units.size()
	if n == 0:
		return
	_count_mass()
	var per := ceili(float(n) * dt / EXPOSE_EVERY) + 1
	var swarm = Game.swarm
	for k in mini(per, n):
		_rr = (_rr + 1) % n
		var u = units[_rr]
		if not u.alive or not u.targetable:
			u.threat = INF
			continue
		var d := INF
		if nearest_beta(u.pos.x, u.pos.z, EXPOSE_R + u.radius) >= 0:
			d = last_d - u.radius
		var bi := -1
		# The formations' masses: distance to the edge of each one's ellipse, along the line
		# from its centre.
		for b in swarm.blobs:
			bi += 1
			if b.get("asleep", false) or (bi < _mass.size() and _mass[bi] == 0):
				continue  # asleep, or nobody left in its mass
			var bp: Vector3 = b["pos"]
			var dx: float = u.pos.x - bp.x
			var dz: float = u.pos.z - bp.z
			var l := sqrt(dx * dx + dz * dz)
			if l < 0.01:
				d = -1.0
				continue
			var cx: float = dx / l / float(b["rx"])
			var cz: float = dz / l / float(b["rz"])
			d = minf(d, l - 1.0 / sqrt(cx * cx + cz * cz) - u.radius)
		u.threat = d
	_expose_t -= dt
	if _expose_t > 0.0:
		return
	_expose_t = EXPOSE_EVERY
	# The MAX_EXPOSED nearest (within EXPOSE_R). A small partial selection, no allocation.
	for u in _exposed:
		u.exposed = false
	_exposed.clear()
	for k in MAX_EXPOSED:
		var best = null
		var bd := EXPOSE_R
		for u in units:
			if u.alive and u.targetable and not u.exposed and u.threat < bd:
				bd = u.threat
				best = u
		if best == null:
			break
		best.exposed = true
		_exposed.append(best)


## How many are still in each formation's mass (alive, not broken off), counted a slice at a
## time (MASS_SLICE creatures a tick): a formation shot to pieces stops counting as a threat.
const MASS_SLICE := 60
var _mass := PackedInt32Array()
var _mc_b := 0
var _mc_i := 0
var _mc_n := 0


func _count_mass() -> void:
	var blobs: Array = Game.swarm.blobs
	if blobs.is_empty():
		return
	if _mass.size() != blobs.size():
		_mass.resize(blobs.size())
		_mass.fill(1)
	if _mc_b >= blobs.size():
		_mc_b = 0
	var list: Array = blobs[_mc_b]["creatures"]
	var end := mini(_mc_i + MASS_SLICE, list.size())
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var dt := Swarm._cur._det
	for i in range(_mc_i, end):
		var id: int = list[i]["id"]
		if al[id] != 0 and dt[id] == 0:
			_mc_n += 1
	_mc_i = end
	if _mc_i >= list.size():
		_mass[_mc_b] = _mc_n
		_mc_n = 0
		_mc_i = 0
		_mc_b = (_mc_b + 1) % blobs.size()


## The formation's mass count (as last counted; 1 until counted).
func mass_left(bi: int) -> int:
	return _mass[bi] if bi < _mass.size() else 1


# --- the BETA picture ------------------------------------------------------------------------

func _beta_picture(swarm) -> void:
	# The grid's extent: the units' bounding box plus MARGIN (units can move: vehicles).
	var x0 := INF
	var z0 := INF
	var x1 := -INF
	var z1 := -INF
	for u in units:
		x0 = minf(x0, u.pos.x)
		z0 = minf(z0, u.pos.z)
		x1 = maxf(x1, u.pos.x)
		z1 = maxf(z1, u.pos.z)
	if x0 == INF:
		bn = 0
		return
	x0 -= MARGIN
	z0 -= MARGIN
	x1 += MARGIN
	z1 += MARGIN
	var cell := maxf(CELL, maxf(x1 - x0, z1 - z0) / MAX_DIM)
	var w := ceili((x1 - x0) / cell)
	var h := ceili((z1 - z0) / cell)
	if w != _gw or h != _gh or cell != _gcell:
		_gw = w
		_gh = h
		_gcell = cell
		_ghead.resize(w * h)
	_gx0 = x0
	_gz0 = z0
	# Copy the living, free individuals inside the area.
	var act: Array = swarm._active
	var n := 0
	var cap := act.size()
	if bx.size() < cap:
		bx.resize(cap)
		bz.resize(cap)
		by.resize(cap)
		bid.resize(cap)
		bk.resize(cap)
		_gnext.resize(cap)
	# (perf pass 3: a list per cell, its head in _ghead and the rest chained through _gnext. The counting sort's
	# two passes over every cell, up to 25,600 a picture in GDScript, were the defences' 1-1.5 ms every 0.15 s
	# in the battle; this is one native fill and a pass over the individuals.)
	_ghead.fill(-1)
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var fl := Swarm._cur._fl
	var pa := Swarm._cur._pos
	var lf := Swarm._cur._lift
	var kk := Swarm._cur._ki
	for c: Dictionary in act:
		var id: int = c["id"]
		if al[id] == 0 or (fl[id] & Swarm.F_LATCHED) != 0:
			continue
		var p: Vector3 = pa[id]
		var cx := int((p.x - x0) / cell)
		var cz := int((p.z - z0) / cell)
		if cx < 0 or cz < 0 or cx >= w or cz >= h:
			continue
		bx[n] = p.x
		bz[n] = p.z
		by[n] = p.y + lf[id]
		bid[n] = id
		bk[n] = kk[id]
		var ci := cz * w + cx
		_gnext[n] = _ghead[ci]
		_ghead[ci] = n
		n += 1
	bn = n


## The nearest BETA individual to (x, z) within r whose kind is in `mask` (see pick_target):
## its index in the picture (bx, bz, by, bid, bk), or -1. last_d = its distance. Searches the
## grid ring by ring outward and stops once a ring can't hold anything nearer.
func nearest_beta(x: float, z: float, r: float, mask := 0xFF) -> int:
	last_d = INF
	if bn == 0:
		return -1
	var cell := _gcell
	var fx := (x - _gx0) / cell
	var fz := (z - _gz0) / cell
	var cx := int(floorf(fx))
	var cz := int(floorf(fz))
	var best := -1
	var bd2 := r * r
	var rings := ceili(r / cell) + 1
	for ring in rings:
		# Anything in this ring is at least (ring - 1) cells away.
		var near := maxf(float(ring - 1), 0.0) * cell
		if near * near > bd2:
			break
		for dz in range(-ring, ring + 1):
			var gz := cz + dz
			if gz < 0 or gz >= _gh:
				continue
			var step := 1 if absi(dz) == ring else ring * 2
			var dx := -ring
			while dx <= ring:
				var gx := cx + dx
				if gx >= 0 and gx < _gw:
					var i := _ghead[gz * _gw + gx]
					while i >= 0:
						var nx := _gnext[i]
						if (mask >> bk[i]) & 1 == 0:
							i = nx
							continue
						var ex := bx[i] - x
						var ez := bz[i] - z
						var d2 := ex * ex + ez * ez
						if d2 < bd2:
							bd2 = d2
							best = i
						i = nx
				dx += step if step > 0 else 1
	if best >= 0:
		last_d = sqrt(bd2)
	return best


## A target for a gun at (x, z): the nearest individual between rmin and rmax whose kind is in
## `mask` (bit per Swarm.KIND_I: 1 tank, 2 warrior, 4 grappler, 8 destroyer, 16 laser). With
## `big`, the bigger kinds win (each kind step is worth 150 m). Returns an index into the
## picture (bid[i] = the creature id), or -1. last_d = its distance.
func pick_target(x: float, z: float, rmin: float, rmax: float, mask: int, big: bool) -> int:
	last_d = INF
	if bn == 0:
		return -1
	var cell := _gcell
	var cx0 := maxi(int((x - rmax - _gx0) / cell), 0)
	var cz0 := maxi(int((z - rmax - _gz0) / cell), 0)
	var cx1 := mini(int((x + rmax - _gx0) / cell), _gw - 1)
	var cz1 := mini(int((z + rmax - _gz0) / cell), _gh - 1)
	if cx0 > cx1 or cz0 > cz1:
		return -1
	var best := -1
	var bs := INF
	var r2max := rmax * rmax
	var r2min := rmin * rmin
	for cz in range(cz0, cz1 + 1):
		var row := cz * _gw
		for cx in range(cx0, cx1 + 1):
			var i := _ghead[row + cx]
			while i >= 0:
				var k := bk[i]
				var nx := _gnext[i]
				if (mask >> k) & 1 == 0:
					i = nx
					continue
				var dx := bx[i] - x
				var dz := bz[i] - z
				var d2 := dx * dx + dz * dz
				if d2 > r2max or d2 < r2min:
					i = nx
					continue
				var s := sqrt(d2)
				if big:
					s -= float(k if k != 4 else 1) * 150.0  # (a Laser-class isn't a gun's priority)
				if s < bs:
					bs = s
					best = i
				i = nx
	if best >= 0:
		var dx := bx[best] - x
		var dz := bz[best] - z
		last_d = sqrt(dx * dx + dz * dz)
	return best


## The nearest formation mass in range of (x, z) for indirect fire: [blob index, an aim point
## on a living creature still in its mass] or [] if none. Host.
func pick_mass(x: float, z: float, rmin: float, rmax: float) -> Array:
	var swarm = Game.swarm
	if swarm == null:
		return []
	var bi := -1
	var bd := INF
	for i in swarm.blobs.size():
		var b: Dictionary = swarm.blobs[i]
		if b.get("asleep", false) or mass_left(i) == 0:
			continue
		var bp: Vector3 = b["pos"]
		var d := Vector2(bp.x - x, bp.z - z).length()
		if d < bd and d < rmax + minf(float(b["rx"]), float(b["rz"])) and d > rmin:
			bd = d
			bi = i
	if bi < 0:
		return []
	var b: Dictionary = swarm.blobs[bi]
	var list: Array = b["creatures"]
	if list.is_empty():
		return []
	var bp: Vector3 = b["pos"]
	for k in 6:
		var c: Dictionary = list[randi() % list.size()]
		if Swarm.balive(c) and not Swarm.bdet(c):
			var at: Vector3 = bp + Swarm.boff(c)
			if Vector2(at.x - x, at.z - z).length() <= rmax:
				return [bi, Vector3(at.x, Terrain.height(at.x, at.z), at.z)]
	return []
