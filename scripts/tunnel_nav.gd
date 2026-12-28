class_name TunnelNav
extends RefCounted
## THE TUNNELS' BETA MOVEMENT LAYER (docs/maps/hive_tunnel_swarm.md): the one shared routing and movement layer for
## BETA in any tunnel map (the Hive's stab today). What a creature does when it gets there (bite, ram, die) is its
## driver's (scripts/tunnel_swarm.gd); WHERE it goes and HOW it moves through the rock is here, the way the surface
## swarm's steering is Swarm's own.
##
##   THE GRAPH, not a navmesh: the layout's "graph" block (tools/gen_hive_tunnels.py graph()): vertices are the
##     chambers' ports and the dead ends' skins; edges are the bores between them (their floor centre line and radii)
##     and each chamber's links between its own ports (across the floor, or `climb`: up or down a shaft's wall).
##   THE FIELD: one distance field per routing group toward the targets (Dijkstra by length over the edges that group
##     may use), recomputed a few times a second (FIELD_EVERY), never per creature. A creature on an edge runs to its
##     end and there takes the edge that is downhill on the field (len + D[other end]); no per-creature search.
##   SIZE: each group's least bore radius (NEED_R) and whether it climbs (CLIMBS): a Destroyer-class never takes a
##     cramped bore or a shaft's wall; it waits at the mouth of a refuge it can't follow into (HOLD).
##   IN A BORE: along the centre line at its own angle round the bore (th: 0 the floor's middle, +-90 deg the walls,
##     180 the crown; a creature that may crawl there eases out to its own angle), on the floor its own lateral place.
##     Cheap: a point on the line, a radius, an angle and the surface's normal; no physics.
##   NEAR THE PREY (the target's own chamber, or its bore within FREE_R): FREE, straight at it over the floors
##     (a look ahead every few ticks for open floor in the open, turning round holes' lips, shelves' edges and walls;
##     every step on the cached floors, floor_q, and in the open, HiveTunnels.is_free): free, it never steps off its
##     level. A ceiling crawler over the prey DROPS on it; one coming into a chamber off a bore's crown drops to the
##     floor; a "dropper" lets go of a shaft's wall; a fall slides down any wall it meets.
##
## Everything per creature is in packed arrays (struct of arrays, a_*), the graph too: the C++ port (the swarm's planned
## GDExtension) is a straight copy of step_all / _arrive / _place / build_fields over the same arrays.

const E_BORE := 0
const E_CHAMBER := 1
const E_CLIMB := 2
## a creature's mode
const M_OFF := 0  # not in yet (a wave's later ones) or gone: not stepped, not drawn
const M_EDGE := 1  # following an edge (a bore, a chamber's link)
const M_FREE := 2  # straight at its prey over the floors
const M_FALL := 3  # falling (off a ceiling, a shaft's wall, a ledge)
const M_HOLD := 4  # at a vertex with nowhere better to go (a refuge's mouth it can't follow into)
const M_DEAD := 5  # dead: falls if it was on a wall, then lies
const M_LEAP := 6  # in the air at its prey (TunnelSwarm's pounce): lands on a floor, or takes hold of the wall it hits
const M_SURF := 7  # over the rock itself, floor, wall or crown, toward its prey (a voxel map: its distance field)
const LEAP_G := 24.0  # m/s2
const SURF_OFF := 0.6  # m its feet are drawn off the rock
const TH_C := 0.9273  # rad (acos 0.6): where a bore's flat floor meets its curve (the floor is 0.6 r under the axis)
const TH_RATE := 1.6  # rad/s a creature works round a bore's section
const TH_CEIL := 1.95  # rad: further round than this it hangs from the crown (drops when over its prey or out of a bore)
const WALL_K := 0.93  # of the bore's radius: where a crawler's feet are on its curve (the drawn walls bulge +-)
const G := 22.0  # m/s2: a falling BETA (a heavy, short fall: no hang time)
const HALL_RUN := 2.2  # x its speed, a small one still far off across the last chamber's floor (its burrows are up to 800 m from the middle)
const FREE_R := 70.0  # m along the target's own bore inside which a floor walker goes straight for it
const DROP_R := 18.0  # m (flat) from the prey a ceiling crawler lets go
const FIELD_EVERY := 0.3  # s
const FAR_R := 380.0  # m from every target: stepped every FAR_EVERY ticks
const FAR_EVERY := 3
const SLEEP_EVERY := 15  # ticks: in a section nobody's near or looking at (TunnelSwarm._sections): still coming, in big steps

## Who may go where. Each kind's routing group; each group's least bore radius (m) and whether it climbs shafts.
## The bores: cramped r 16.7, usual and trunk 27 at their ends (a trunk widens to 41 in its middle), chambers' ports 27.
const KIND_GROUP := {"tank": 0, "warrior": 0, "grappler": 0, "destroyer": 1, "laser": 1, "fort": 2}
const NEED_R := [0.0, 24.0, 60.0]  # (0: anything; 1: no cramped bore; 2: the Fort-class, 66 m tall: no bore at all)
const CLIMBS := [true, false, false]
const GROUPS := 3
## In a bore, where each kind may go round the section: 0 the floor only, 1 the walls too, 2 the crown too.
const SURFACES := {"tank": 2, "warrior": 2, "grappler": 1, "destroyer": 0, "laser": 0, "fort": 0}

var space  # HiveTunnels (floor_at, collide, is_free, bore_r_at)
var a_via := PackedVector3Array()  # (coming out of a burrow: its mouth)
var vf = null  # its rock and floors in C++ (VoxelTunnels.nat), or null: asked straight, not through space
var _ck := 0.6  # how far a bore's axis stands over its floor, of the radius (the layout's graph "axis_k": THE TRUNK's is 0.87)
var _th_c := TH_C  # where its flat floor meets its curve

# --- the graph (packed: the C++ port's) ---
var vp := PackedVector3Array()  # vertex: its floor point
var vnode := PackedInt32Array()  # its chamber (-1: a dead end's skin)
var ea := PackedInt32Array()  # edge: its ends
var eb := PackedInt32Array()
var et := PackedByteArray()  # E_BORE / E_CHAMBER / E_CLIMB
var en := PackedInt32Array()  # a chamber link's chamber (-1: a bore)
var esize := PackedByteArray()  # 0 cramped, 1 usual, 2 trunk
var ermin := PackedFloat32Array()  # the least bore radius along it
var elen := PackedFloat32Array()
var ep0 := PackedInt32Array()  # its points: pp[ep0[e]] .. pp[ep0[e + 1] - 1]
var pp := PackedVector3Array()  # floor centre line
var pr := PackedFloat32Array()  # the bore's radius there
var pm := PackedByteArray()  # the stretch from this point to the next: 0 floor, 1 a shaft's wall
var pc := PackedFloat32Array()  # distance from the edge's start
## THE WALLS AS THEY ARE (a voxel map, tools/gen_hive_voxel.py: the graph's "walls_n"): per point, the rock's distance from the axis
## at walls_n angles round the section (th from -180 deg, the crown, round through 0, the floor). A creature on a bore stands
## there, not on a circle: on the floor (the flat floor's own spread, never past the wall) or on the wall and the crown.
var pw := PackedFloat32Array()  # pp's points x _pwn (an edge with none: 1e9)
var _pwn := 0
var po := PackedByteArray()  # pp's points: 1 nothing round it to crawl on (a cavern, another way's mouth): a crawler comes down to the floor
var adj0 := PackedInt32Array()  # a vertex's edges: adje[adj0[v]] .. adje[adj0[v + 1] - 1]
var adje := PackedInt32Array()
var nwell := PackedFloat32Array()  # 5 a chamber: shaft x, z, radius, floor y, top y (radius 0: none)
var nshaft := PackedByteArray()  # 1: a shaft or the chimney (its floor is all inside its well)
var nodes: Array = []
var spawns: Array = []
var _grid := {}  # Vector2i (GRID m) -> PackedInt32Array of e << 10 | k
const GRID := 48.0

# --- the targets and the fields ---
var tgt_p := PackedVector3Array()  # each target's feet
var tgt_e := PackedInt32Array()  # the edge it's on
var tgt_s := PackedFloat32Array()
var tgt_n := PackedInt32Array()  # its chamber (-1: in a bore)
var fields: Array = []  # per group: PackedFloat32Array D per vertex
var groups_used := PackedByteArray()
var field_us := 0  # (perf: the last fields' cost)

# --- the creatures (struct of arrays) ---
var n_agents := 0
var a_mode := PackedByteArray()
var a_grp := PackedByteArray()
var a_surf := PackedByteArray()
var a_drop := PackedByteArray()  # 1: lets go of a shaft's wall going down (once)
var a_e := PackedInt32Array()
var a_k := PackedInt32Array()
var a_s := PackedFloat32Array()
var a_dir := PackedFloat32Array()  # +1 toward the edge's b, -1 toward a
var a_th := PackedFloat32Array()  # its angle round a bore (rad)
var a_thw := PackedFloat32Array()  # the angle it keeps to
var a_lat := PackedFloat32Array()  # its lateral place on a chamber's floor (m)
var a_spd := PackedFloat32Array()
var a_vmax := PackedFloat32Array()
var a_acc := PackedFloat32Array()
var a_r := PackedFloat32Array()
var a_h := PackedFloat32Array()
var a_tg := PackedInt32Array()  # the target it goes for
var a_pos := PackedVector3Array()  # its feet (world)
var a_up := PackedVector3Array()  # the surface's normal it stands on
var a_fwd := PackedVector3Array()
var a_vel := PackedVector3Array()  # (falling, free)
var a_cool := PackedFloat32Array()  # (free: ticks to the walls' next push)
var a_stop := PackedFloat32Array()  # m from its prey it stops at (its reach)
var held := PackedByteArray()  # 1: its driver holds it still this tick (biting, ramming)
var a_fo := PackedFloat32Array()  # (a voxel map: the floor under it over its line's)
var a_crawl := PackedByteArray()  # 1: near its prey it goes over the walls and the crown (M_SURF), not only the floor
var a_sp := PackedVector3Array()  # (M_SURF: where it was at its last look for being stuck, and s till the next)
var a_st := PackedFloat32Array()
var a_sk := PackedByteArray()  # (... looks running it's been stuck at: which way round it tries, SURF_ROUND)
var a_sf := PackedFloat32Array()  # (... m from its prey at which it goes back to the ways)
var unstuck := 0  # (the tests' count)
var a_air := PackedFloat32Array()  # s: in the air (M_LEAP), or since its surface was last looked at (M_SURF)
# (coming out of a burrow: from a_src to where it steps onto the way, a_em s left of a_emt; a_drp: then it drops)
var a_em := PackedFloat32Array()
var a_emt := PackedFloat32Array()
var a_src := PackedVector3Array()
var a_dst := PackedVector3Array()
var a_drp := PackedByteArray()
var a_fit := PackedVector3Array()  # (on a way: how far the rock pushes it off its lane, looked at every FIT_EVERY ticks)
const FIT_EVERY := 4
var _vox := false  # (the space has a distance field)
var _hall := false  # (the space has a last chamber of open floor: in_hall)
var a_far := PackedByteArray()  # 1: far from every target (as of its last step)
var a_sleep := PackedByteArray()  # 1: its section's switched off
var stepped := 0  # (perf)
var _tick := 0
var _field_t := 0.0


## Built from a tunnel map's layout (data/zones/hive_tunnels_layout.json "graph").
static func from_layout(layout: Dictionary, hive_space) -> TunnelNav:
	var g: Dictionary = layout.get("graph", {})
	if g.is_empty():
		push_error("TunnelNav: the layout has no graph (run tools/gen_hive_tunnels.py)")
		return null
	var nv := TunnelNav.new()
	nv.space = hive_space
	nv._vox = hive_space is VoxelTunnels
	nv._hall = hive_space.has_method("in_hall")
	nv.vf = hive_space.nat if nv._vox else null
	for gt in layout.get("gates", []):
		if gt.has("edge"):
			nv.shut[int(gt["edge"])] = true
	nv._load(g)
	return nv


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _load(g: Dictionary) -> void:
	_ck = float(g.get("axis_k", 0.6))
	_th_c = acos(clampf(_ck, 0.0, 1.0))
	_pwn = int(g.get("walls_n", 0))
	for v in g["verts"]:
		vp.append(_v(v["p"]))
		vnode.append(int(v["n"]))
	nodes = g["nodes"]
	for nd in nodes:
		var kn := String(nd["kind"])
		nshaft.append(1 if (kn.begins_with("well") or kn == "chimney") else 0)
		var w: Array = nd.get("well", [0, 0, 0, 0, 0])
		for x in w:
			nwell.append(float(x))
	spawns = g["spawns"]
	var adj: Array = []
	adj.resize(vp.size())
	for i in vp.size():
		adj[i] = PackedInt32Array()
	for e in g["edges"]:
		var id := ea.size()
		ea.append(int(e["a"]))
		eb.append(int(e["b"]))
		et.append({"bore": E_BORE, "chamber": E_CHAMBER, "climb": E_CLIMB}[String(e["t"])])
		en.append(int(e.get("node", -1)))
		esize.append({"n": 0, "m": 1, "w": 2}[String(e.get("size", "m"))])
		# (how wide it is for a body: its section's radius at its narrowest. "rmin" is the nearest bump of rock at any one angle, and a knob on a
		# wall 100 m off its floor's middle shut BLACK MARROW's nursery to the Destroyer-class, 2026-12-27)
		var rm := float(e["rmin"])
		if (e.get("walls", []) as Array).size() > 0 and (e.get("rad", []) as Array).size() > 0:
			rm = maxf(rm, float((e["rad"] as Array).min()))
		ermin.append(rm)
		ep0.append(pp.size())
		var pts: Array = e["pts"]
		var rad: Array = e.get("rad", [])
		var modes: Array = e.get("modes", [])
		var cum := 0.0
		for k in pts.size():
			var q := _v(pts[k])
			if k > 0:
				cum += q.distance_to(pp[pp.size() - 1])
			pp.append(q)
			pr.append(float(rad[k]) if k < rad.size() else float(e["rmin"]))
			pm.append(int(modes[k]) if k < modes.size() else 0)
			pc.append(cum)
			if _pwn > 0:
				var op: Array = e.get("open", [])
				po.append(int(op[k]) if k < op.size() else 0)
				var wl: Array = e.get("walls", [])
				for j in _pwn:
					pw.append(float(wl[k * _pwn + j]) if wl.size() >= (k + 1) * _pwn else 1e9)
		elen.append(cum)
		for end in [ea[id], eb[id]]:
			var l: PackedInt32Array = adj[end]  # (a packed array is a value: put it back)
			l.append(id)
			adj[end] = l
		# (the grid: every stretch in the cells it passes, for locate)
		for k in pts.size() - 1:
			var a := pp[ep0[id] + k]
			var b := pp[ep0[id] + k + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2(30, 30)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2(30, 30)
			for gz in range(floori(lo.y / GRID), floori(hi.y / GRID) + 1):
				for gx in range(floori(lo.x / GRID), floori(hi.x / GRID) + 1):
					var key := Vector2i(gx, gz)
					var cell: PackedInt32Array = _grid.get(key, PackedInt32Array())
					cell.append((id << 10) | k)
					_grid[key] = cell
	ep0.append(pp.size())
	for i in vp.size():
		adj0.append(adje.size())
		adje.append_array(adj[i])
	adj0.append(adje.size())
	for gi in GROUPS:
		var d := PackedFloat32Array()
		d.resize(vp.size())
		d.fill(INF)
		fields.append(d)
	groups_used.resize(GROUPS)


var shut := {}  # edge -> true: a sealer across it (the layout's gates), till it's shot open


func open_edge(e: int) -> void:
	shut.erase(e)
	build_fields()
	_refresh_agents()  # (those waiting behind it: on at once, not when their prey next moves)


func allowed(e: int, grp: int) -> bool:
	if shut.has(e):
		return false
	if et[e] == E_CLIMB and not CLIMBS[grp]:
		return false
	return ermin[e] >= NEED_R[grp]


## The nearest point on the graph to p (its floor: p's height counts three times its distance across): Vector4(edge,
## stretch, distance along the edge, distance) or edge -1. grp >= 0: only the edges that group may use.
func locate(p: Vector3, grp := -1, maxd := 90.0) -> Vector4:
	var best := Vector4(-1, 0, 0, INF)
	var bd := maxd * maxd
	var cx := floori(p.x / GRID)
	var cz := floori(p.z / GRID)
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			var cell = _grid.get(Vector2i(cx + ox, cz + oz))
			if cell == null:
				continue
			for code in cell:
				var e: int = code >> 10
				var k: int = code & 1023
				if grp >= 0 and not allowed(e, grp):
					continue
				var a := pp[ep0[e] + k]
				var b := pp[ep0[e] + k + 1]
				var ab := b - a
				var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				var q := a + ab * u
				var dd := (p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z) + 9.0 * (p.y - q.y) * (p.y - q.y)
				if dd < bd:
					bd = dd
					best = Vector4(e, k, pc[ep0[e] + k] + ab.length() * u, sqrt(dd))
	return best


## The last chamber's open floor (HiveSpire.in_hall): bigger than locate looks across; there, whoever's after you comes straight over it.
func in_hall(p: Vector3) -> bool:
	return _hall and space.in_hall(p)


## locate, for prey out on the hall's floor: the nearest way in the hall however far (its points, coarsely, then that edge's own).
func _locate_hall(p: Vector3) -> Vector4:
	var best := Vector4(-1, 0, 0, INF)
	for e in ea.size():
		for k in ep0[e + 1] - ep0[e] - 1:
			var a := pp[ep0[e] + k]
			if a.distance_squared_to(p) > 1.0e6 or not space.in_hall(a):
				continue
			var ab := pp[ep0[e] + k + 1] - a
			var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var d := (a + ab * u).distance_to(p)
			if d < best.w:
				best = Vector4(e, k, pc[ep0[e] + k] + ab.length() * u, d)
	return best


## The floor centre line's point at s along edge e.
func edge_point(e: int, s: float) -> Vector3:
	var i0 := ep0[e]
	var n := ep0[e + 1] - i0
	for k in n - 1:
		if s <= pc[i0 + k + 1] or k == n - 2:
			var sl := pc[i0 + k + 1] - pc[i0 + k]
			return pp[i0 + k].lerp(pp[i0 + k + 1], clampf((s - pc[i0 + k]) / maxf(sl, 0.001), 0.0, 1.0))
	return pp[i0]


func _other(e: int, v: int) -> int:
	return eb[e] if ea[e] == v else ea[e]


# --- the targets and the fields ---------------------------------------------------------------------------------------

## The prey: their feet (world). Located on the graph and, every FIELD_EVERY s (or at once with now), the fields rebuilt.
func set_targets(pts: PackedVector3Array, dt: float, now := false) -> void:
	_field_t -= dt
	var moved := pts.size() != tgt_p.size()
	if not moved:
		for i in pts.size():
			if pts[i].distance_squared_to(tgt_p[i]) > 16.0:
				moved = true
				break
	if not now and (_field_t > 0.0 or not moved):
		return
	_field_t = FIELD_EVERY
	tgt_p = pts.duplicate()
	tgt_e.resize(pts.size())
	tgt_s.resize(pts.size())
	tgt_n.resize(pts.size())
	for i in pts.size():
		var fp := pts[i]
		var fl: float = space.floor_at(fp + Vector3(0, 3.0, 0))
		fp.y = minf(fp.y, fl + 2.0)  # (hovering: what's under it)
		var loc := locate(fp, -1, 160.0)
		if loc.x < 0.0 and in_hall(fp):
			loc = _locate_hall(fp)
		tgt_e[i] = int(loc.x)
		tgt_s[i] = loc.z
		tgt_n[i] = en[int(loc.x)] if loc.x >= 0 else -1
	build_fields()
	_refresh_agents()


## Dijkstra by length from the targets, per routing group in use (a binary heap over the few hundred vertices).
func build_fields() -> void:
	var t0 := Time.get_ticks_usec()
	for gi in GROUPS:
		if groups_used[gi] == 0:
			continue
		var d: PackedFloat32Array = fields[gi]
		d.fill(INF)
		var hk := PackedFloat32Array()
		var hv := PackedInt32Array()
		for i in tgt_e.size():
			var e := tgt_e[i]
			if e < 0:
				continue
			if tgt_n[i] >= 0:  # in a chamber: every port of it, straight across (a height to climb counts double)
				for v in nodes[tgt_n[i]]["ports"]:
					var dv := vp[v] - tgt_p[i]
					var c := Vector2(dv.x, dv.z).length() + 2.0 * absf(dv.y)
					if c < d[v]:
						d[v] = c
						_hpush(hk, hv, c, v)
			else:  # in a bore: its ends, along it
				var s := tgt_s[i]
				for end in [[ea[e], s], [eb[e], elen[e] - s]]:
					if float(end[1]) < d[end[0]]:
						d[end[0]] = float(end[1])
						_hpush(hk, hv, float(end[1]), int(end[0]))
		while hk.size() > 0:
			var c := hk[0]
			var v := hv[0]
			_hpop(hk, hv)
			if c > d[v]:
				continue
			for j in range(adj0[v], adj0[v + 1]):
				var e2 := adje[j]
				if not allowed(e2, gi):
					continue
				var w := _other(e2, v)
				var nc := c + elen[e2]
				if nc < d[w]:
					d[w] = nc
					_hpush(hk, hv, nc, w)
		fields[gi] = d
	field_us = Time.get_ticks_usec() - t0


static func _hpush(hk: PackedFloat32Array, hv: PackedInt32Array, k: float, v: int) -> void:
	hk.append(k)
	hv.append(v)
	var i := hk.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hk[p] <= hk[i]:
			break
		var tk := hk[p]
		hk[p] = hk[i]
		hk[i] = tk
		var tv := hv[p]
		hv[p] = hv[i]
		hv[i] = tv
		i = p


static func _hpop(hk: PackedFloat32Array, hv: PackedInt32Array) -> void:
	var n := hk.size() - 1
	hk[0] = hk[n]
	hv[0] = hv[n]
	hk.resize(n)
	hv.resize(n)
	var i := 0
	while true:
		var l := 2 * i + 1
		if l >= n:
			break
		var m := l
		if l + 1 < n and hk[l + 1] < hk[l]:
			m = l + 1
		if hk[i] <= hk[m]:
			break
		var tk := hk[m]
		hk[m] = hk[i]
		hk[i] = tk
		var tv := hv[m]
		hv[m] = hv[i]
		hv[i] = tv
		i = m


## How far along the graph from a point at s on edge e (its group's field), toward the nearer end or the target on it.
func dist_at(e: int, s: float, grp: int) -> float:
	var d: PackedFloat32Array = fields[grp]
	var best := minf(d[ea[e]] + s, d[eb[e]] + elen[e] - s)
	for i in tgt_e.size():
		if tgt_e[i] == e:
			best = minf(best, absf(tgt_s[i] - s))
	return best


## Places on the graph about `dist` m from the prey (by the group's field): [[edge, s], ...] at most one an edge, the
## bores first (size: only those of that size, -1 any). A wave rolling in from out of sight.
func route_points(dist: float, grp: int, size := -1) -> Array:
	var out := []
	var d: PackedFloat32Array = fields[grp]
	for pass_ in 2:
		for e in ea.size():
			if not allowed(e, grp) or (pass_ == 0) != (et[e] == E_BORE) or (size >= 0 and esize[e] != size):
				continue
			var da := d[ea[e]]
			var db := d[eb[e]]
			if da == INF and db == INF:
				continue
			var tries: Array = [dist - da, elen[e] - (dist - db)]
			for ti in tgt_e.size():  # (the prey on this very edge: the core's is 4 km long)
				if tgt_e[ti] == e:
					tries.append(tgt_s[ti] + dist)
					tries.append(tgt_s[ti] - dist)
			for s in tries:
				if s > 2.0 and s < elen[e] - 2.0 and absf(dist_at(e, s, grp) - dist) < 1.0:
					out.append([e, s])
					break
	return out


# --- the creatures --------------------------------------------------------------------------------------------------

func add_agent(kind: String, vmax: float, acc: float, r: float, h: float, stop: float) -> int:
	var i := n_agents
	n_agents += 1
	a_mode.append(0)
	a_grp.append(0)
	a_surf.append(0)
	a_drop.append(0)
	held.append(0)
	a_sleep.append(0)
	a_far.append(0)
	a_e.append(0)
	a_k.append(0)
	a_tg.append(0)
	a_s.append(0.0)
	a_dir.append(0.0)
	a_th.append(0.0)
	a_thw.append(0.0)
	a_lat.append(0.0)
	a_spd.append(0.0)
	a_vmax.append(0.0)
	a_acc.append(0.0)
	a_r.append(0.0)
	a_h.append(0.0)
	a_cool.append(0.0)
	a_stop.append(0.0)
	a_fy.append(0.0)
	a_good.append(Vector3.INF)
	a_pt.append(0)
	a_pos.append(Vector3.ZERO)
	a_up.append(Vector3.ZERO)
	a_fwd.append(Vector3.ZERO)
	a_vel.append(Vector3.ZERO)
	a_crawl.append(0)
	a_air.append(0.0)
	a_em.append(0.0)
	a_sp.append(Vector3.INF)
	a_st.append(0.0)
	a_sk.append(0)
	a_sf.append(0.0)
	a_emt.append(1.0)
	a_src.append(Vector3.ZERO)
	a_dst.append(Vector3.ZERO)
	a_drp.append(0)
	var g := int(KIND_GROUP.get(kind, 0))
	a_grp[i] = g
	groups_used[g] = 1
	a_surf[i] = int(SURFACES.get(kind, 0))
	a_vmax[i] = vmax
	a_acc[i] = acc
	a_r[i] = r
	a_h[i] = h
	a_stop[i] = stop
	a_dir[i] = 1.0
	a_up[i] = Vector3.UP
	a_fwd[i] = Vector3.FORWARD
	return i


## Onto edge e at s heading dir (+1 toward b), keeping to angle thw round a bore (a chamber's floor: lat m aside).
func put_on_edge(i: int, e: int, s: float, dir: float, thw: float, lat: float) -> void:
	a_mode[i] = M_EDGE
	a_e[i] = e
	a_s[i] = clampf(s, 0.0, elen[e])
	a_k[i] = _seg_of(e, a_s[i])
	a_dir[i] = dir
	a_thw[i] = thw if et[e] == E_BORE else 0.0
	a_th[i] = clampf(thw, -0.5, 0.5) if et[e] == E_BORE else 0.0
	a_lat[i] = lat
	a_spd[i] = a_vmax[i] * 0.5
	_place(i, 0.0)


## Out of a vertex (a skin, a shaft's top): onto the edge the field says, as if it had just run in there.
func put_at_vertex(i: int, v: int, thw: float, lat: float, into := Vector3.ZERO) -> void:
	a_thw[i] = thw
	a_lat[i] = lat
	a_th[i] = 0.0
	a_mode[i] = M_EDGE
	a_pos[i] = vp[v] + into * 12.0
	a_spd[i] = a_vmax[i] * 0.5
	if not _arrive(i, v, -1, 0.0):
		a_mode[i] = M_HOLD
		a_e[i] = adje[adj0[v]] if adj0[v + 1] > adj0[v] else 0
		a_s[i] = 0.0 if ea[a_e[i]] == v else elen[a_e[i]]
	a_thw[i] = thw


func _seg_of(e: int, s: float) -> int:
	var i0 := ep0[e]
	var n := ep0[e + 1] - i0 - 1
	var k := 0
	while k < n - 1 and s > pc[i0 + k + 1]:
		k += 1
	return k


## THE ONES OUT (a mission's whole roster is thousands, most of them not in yet or long dead: every tick's loops go over these alone).
## In by wake (TunnelSwarm: it's come in), out by purge (dead and lying).
var act := PackedInt32Array()
var _in_act := PackedByteArray()


func wake(i: int) -> void:
	if _in_act.size() < n_agents:
		_in_act.resize(n_agents)
	if _in_act[i] == 0:
		_in_act[i] = 1
		act.append(i)


func purge(dead_t: PackedFloat32Array, now: float) -> void:
	var keep := PackedInt32Array()
	for i in act:
		if a_mode[i] == M_DEAD and a_cool[i] <= 0.0 and now - dead_t[i] > 6.0:
			_in_act[i] = 0
		else:
			keep.append(i)
	act = keep


func kill(i: int) -> void:
	if a_mode[i] == M_OFF:
		return
	var air := a_mode[i] == M_FALL or a_mode[i] == M_LEAP  # (shot in the air, upright: it hung there)
	var on_floor := a_up[i].y > 0.9 and not air
	a_mode[i] = M_DEAD
	a_vel[i] = Vector3.ZERO if on_floor else (a_vel[i] * 0.6 if air else a_up[i] * 2.0)
	a_spd[i] = 0.0
	a_cool[i] = 0.0 if on_floor else 1.0  # (1: still falling)


## Every creature one tick on (the far ones every FAR_EVERY ticks, with that much time).
func step_all(dt: float) -> void:
	_tick += 1
	stepped = 0
	for i in act:
		var md := a_mode[i]
		if md == M_OFF:
			continue
		if md == M_DEAD:
			if a_cool[i] > 0.0:
				_fall_dead(i, dt)
			continue
		if a_em[i] > 0.0:
			_emerge(i, dt)
			continue
		var every := 1
		if (md == M_FREE or md == M_SURF) and held[i] == 0 and a_tg[i] < tgt_p.size():
			# (the crowd round the prey: the ones at the back, jostling, think less often)
			var q := tgt_p[a_tg[i]]
			var fd := (a_pos[i].x - q.x) * (a_pos[i].x - q.x) + (a_pos[i].z - q.z) * (a_pos[i].z - q.z)
			every = 1 if fd < 40.0 * 40.0 else (2 if fd < 90.0 * 90.0 else 3)
		elif a_sleep[i] == 1 and (md == M_EDGE or md == M_HOLD):
			every = SLEEP_EVERY
		elif md == M_EDGE or md == M_HOLD:
			if a_far[i] == 1 and (_tick + i) % FAR_EVERY != 0:
				continue  # (far as of its last step: looked at again when that comes round)
			a_far[i] = 1
			for q in tgt_p:
				if a_pos[i].distance_squared_to(q) < FAR_R * FAR_R:
					a_far[i] = 0
					break
			if a_far[i] == 1:
				every = FAR_EVERY
		if every > 1 and (_tick + i) % every != 0:
			continue
		stepped += 1
		var sdt := dt * every
		match md:
			M_EDGE:
				if held[i] == 0:
					_step_edge(i, sdt)
			M_FREE:
				_step_free(i, sdt)
			M_FALL:
				_step_fall(i, sdt)
			M_LEAP:
				_step_leap(i, sdt)
			M_SURF:
				_step_surf(i, sdt)
			M_HOLD:
				_face_target(i)


func _step_edge(i: int, dt: float) -> void:
	var e := a_e[i]
	a_spd[i] = minf(a_vmax[i], a_spd[i] + a_acc[i] * dt)
	var s := a_s[i] + a_dir[i] * a_spd[i] * dt
	if s < 0.0 or s > elen[e]:
		var v := eb[e] if a_dir[i] > 0.0 else ea[e]
		var over := (s - elen[e]) if a_dir[i] > 0.0 else -s
		var was_th := a_th[i]
		var was_bore := et[e] == E_BORE
		if not _arrive(i, v, e, over):
			a_s[i] = elen[e] if a_dir[i] > 0.0 else 0.0
			a_mode[i] = M_HOLD
			a_spd[i] = 0.0
			_face_target(i)
			return
		if a_mode[i] != M_EDGE:
			return
		e = a_e[i]
		# off a bore's crown into a chamber: it drops to the floor (a wall crawler just steps down)
		if was_bore and et[e] != E_BORE and absf(was_th) > TH_CEIL:
			falls[F_CROWN] += 1
			_start_fall(i, a_fwd[i] * a_spd[i] * 0.5)
			return
	else:
		a_s[i] = s
	_place(i, dt)
	if a_mode[i] == M_EDGE:
		_goal_check(i)


## At vertex v (in from edge from_e, `over` m past it): onto the edge downhill on the field. False: nowhere better
## (HOLD). Into the target's chamber: FREE.
func _arrive(i: int, v: int, from_e: int, over: float) -> bool:
	var grp := a_grp[i]
	if vnode[v] >= 0:
		for t in tgt_n.size():
			if tgt_n[t] == vnode[v] and absf(vp[v].y - tgt_p[t].y) < 12.0:  # (its own level of a shaft or a pit)
				_go_free(i)
				return true
	var d: PackedFloat32Array = fields[grp]
	var best := -1
	var bestd := INF
	for j in range(adj0[v], adj0[v + 1]):
		var e2 := adje[j]
		if not allowed(e2, grp):
			continue
		var dd := elen[e2] + d[_other(e2, v)]
		for t in tgt_e.size():
			if tgt_e[t] == e2:
				dd = minf(dd, tgt_s[t] if ea[e2] == v else elen[e2] - tgt_s[t])
		if dd < bestd:
			bestd = dd
			best = e2
	if best < 0 or bestd == INF or bestd > d[v] + 1.0:
		# (its prey on the stretch short of a shut sealer: no way for the graph, but open floor from here: a safe spot till 2026-12-26)
		for t in tgt_e.size():
			if tgt_e[t] >= 0 and shut.has(tgt_e[t]) and (ea[tgt_e[t]] == v or eb[tgt_e[t]] == v) and tgt_p[t].distance_to(vp[v]) < FREE_R * 2.0 \
					and not space.ray(vp[v] + Vector3(0, 6, 0), tgt_p[t] + Vector3(0, 6, 0)).is_finite():
				_go_free(i)
				return true
		return false
	var fwd := ea[best] == v
	var nk := ep0[best + 1] - ep0[best] - 2
	a_e[i] = best
	a_dir[i] = 1.0 if fwd else -1.0
	a_s[i] = minf(over, elen[best]) if fwd else maxf(elen[best] - over, 0.0)
	a_k[i] = 0 if fwd else nk
	if et[best] != E_BORE:
		a_th[i] = 0.0
	a_mode[i] = M_EDGE
	return true


## Where it is on its edge: its feet, the surface's normal, its heading.
func _place(i: int, dt: float) -> void:
	var e := a_e[i]
	var i0 := ep0[e]
	var nseg := ep0[e + 1] - i0 - 1
	var s := a_s[i]
	var k := a_k[i]
	while k < nseg - 1 and s > pc[i0 + k + 1]:
		k += 1
	while k > 0 and s < pc[i0 + k]:
		k -= 1
	a_k[i] = k
	var p0 := pp[i0 + k]
	var p1 := pp[i0 + k + 1]
	var sl := pc[i0 + k + 1] - pc[i0 + k]
	var u := clampf((s - pc[i0 + k]) / maxf(sl, 0.001), 0.0, 1.0)
	var c := p0.lerp(p1, u)
	var sd := (p1 - p0) / maxf(sl, 0.001)
	var right := Vector3(-sd.z, 0.0, sd.x)
	right = right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var fwd := sd * a_dir[i]
	var feet: Vector3
	var up := Vector3.UP
	if et[e] == E_BORE and _pwn > 0:
		# (the walls as they are: from the axis out along th to the floor's own spread or the rock, whichever's nearer)
		var rr := lerpf(pr[i0 + k], pr[i0 + k + 1], u)
		var thw := a_thw[i]
		if absf(thw) > _th_c:
			# (open ahead: down the wall to the floor before it gets there)
			var k2 := clampi(k + (3 if a_dir[i] > 0.0 else -2), 0, nseg)
			if po[i0 + k] == 1 or po[i0 + k + 1] == 1 or po[i0 + k2] == 1 or (k2 == nseg and a_dir[i] > 0.0) or (k2 == 0 and a_dir[i] < 0.0):
				thw = clampf(thw, -0.5, 0.5)
		var th := move_toward(a_th[i], thw, TH_RATE * dt)
		a_th[i] = th
		var dv := right * sin(th) - Vector3.UP * cos(th)
		var ax := c + Vector3.UP * (_ck * rr)
		var lim := _wall_at(i0 + k, u, th) - 2.5
		if a_fit.size() < n_agents:
			a_fit.resize(n_agents)
		var raw: Vector3
		var look := dt == 0.0 or (_tick + i) % FIT_EVERY == 0
		if absf(th) <= _th_c:
			feet = ax + dv * minf(_ck * rr / maxf(cos(th), 0.05), lim)
			raw = feet
			# (what stands in the bore, a baffle's lip, a column: round it, not up it)
			if look and vf != null:
				feet = vf.round_it(feet, minf(a_r[i], 6.0) + 1.0)
			for _k in (2 if look and vf == null else 0):
				var cq := feet + Vector3(0, 5.0, 0)
				var cd: float = space.sdf(cq)
				var need := minf(a_r[i], 6.0) + 1.0
				if cd >= need:
					break
				var cn: Vector3 = space.sdf_normal(cq)
				cn.y = 0.0
				if cn.length_squared() < 0.04:
					break
				feet += cn.normalized() * (need - cd)
			# (the floor's own height there: the line's is its middle's)
			if a_fo.size() < n_agents:
				a_fo.resize(n_agents)
			if look:
				var dy: float = space.floor_at(feet + Vector3(0, 4, 0)) - feet.y
				if absf(dy) < 15.0:
					a_fo[i] = dy if dt == 0.0 else lerpf(a_fo[i], dy, 0.5)
				feet.y += a_fo[i]
		else:
			feet = ax + dv * lim
			raw = feet
			if look and vf != null:
				# (the rock as it is along its own line: the outline's 16 points leave out what stands proud between two of them, and it went
				# up to 17 m into it, 2026-12-24)
				var at: Vector3 = vf.ray(ax, feet + dv * 2.5)
				if at.is_finite():
					var hd := ax.distance_to(at) - 2.5
					if hd > 8.0 and hd < lim:
						feet = ax + dv * hd
			up = -dv
		# (between the profile's points, where a narrow way opens off a wide one, the rock can stand proud of it: its body out of it)
		if look and vf != null:
			feet = vf.off_wall(feet, up)
		for _j in (3 if look and vf == null else 0):
			var d: float = space.sdf(feet + up * 3.0) - 1.5
			if d >= 0.0:
				break
			feet += up * maxf(-d, 0.5)
		if look:
			a_fit[i] = feet - raw if dt == 0.0 else a_fit[i].lerp(feet - raw, 0.7)
		feet = raw + a_fit[i]
	elif et[e] == E_BORE:
		var rr := lerpf(pr[i0 + k], pr[i0 + k + 1], u)
		var th := move_toward(a_th[i], a_thw[i], TH_RATE * dt)
		a_th[i] = th
		if absf(th) <= _th_c:
			feet = c + right * (_ck * rr * tan(th))
			if space != null and space.has_solids() and space.in_column(feet, a_r[i]):  # (round what's hard: THE TRUNK's hazards)
				feet = space.out_of_column(feet, a_r[i])
		else:
			var dv := right * sin(th) - Vector3.UP * cos(th)
			var reach := rr * WALL_K
			if space != null:
				reach = minf(reach, space.wall_reach(dv, rr) * 0.96)  # (THE TRUNK: its walls aren't round; on the drawn profile, never in the rock at the crown)
			feet = c + Vector3.UP * (_ck * rr) + dv * reach
			var bc := minf(a_h[i] * 0.5, 6.0)  # (its body's middle, off the wall: what's tested against the growths)
			if space != null and space.has_solids() and space.in_column(feet - dv * bc, a_r[i]):  # (round the growths hanging off the crown, as on the floor)
				feet = space.out_of_column(feet - dv * bc, a_r[i]) + dv * bc
				var ax := c + Vector3.UP * (_ck * rr)
				var rel := feet - ax
				var lim: float = space.wall_reach(rel, rr) * 0.96
				if rel.length() > lim:
					feet = ax + rel.normalized() * lim  # (and still not into the wall beside it)
			up = -dv
	elif pm[i0 + k] == 1:  # up or down a shaft's wall: it faces the shaft's axis
		var nd := en[e] * 5
		var inward := Vector3(nwell[nd] - c.x, 0.0, nwell[nd + 1] - c.z)
		inward = inward.normalized() if inward.length_squared() > 1e-4 else Vector3.FORWARD
		feet = c + inward.cross(Vector3.UP) * a_lat[i] * 0.4
		up = inward
		# a dropper lets go at the top of a shaft it's going down
		if a_drop[i] != 0 and fwd.y < -0.5:
			a_drop[i] = 0
			a_pos[i] = feet
			falls[F_DROP] += 1
			_start_fall(i, inward * 4.0)
			return
	else:
		var lat := a_lat[i]
		var to_end := minf(s, elen[e] - s)
		lat *= clampf(to_end / 25.0, 0.35, 1.0)  # (narrower at the ports: the bores' mouths)
		feet = c + right * lat
		feet.y = c.y
		var nw := en[e] * 5
		if en[e] >= 0 and nshaft[en[e]] != 0:
			# (a shaft's floor or shelf: its spread never through the shaft's wall)
			var off := Vector2(feet.x - nwell[nw], feet.z - nwell[nw + 1])
			var lim := nwell[nw + 2] * 0.93
			if off.length() > lim:
				off = off.normalized() * lim
				feet = Vector3(nwell[nw] + off.x, feet.y, nwell[nw + 1] + off.y)
	a_pos[i] = feet
	a_up[i] = up
	var f := fwd - up * fwd.dot(up)
	a_fwd[i] = f.normalized() if f.length_squared() > 1e-6 else a_fwd[i]


## The rock's distance from the axis at point k + u of the way to k + 1, round at th (the walls' profile).
func _wall_at(k: int, u: float, th: float) -> float:
	var a := fposmod(th + PI, TAU) / TAU * _pwn
	var j := int(a) % _pwn
	var j2 := (j + 1) % _pwn
	var f := a - floorf(a)
	var b0 := k * _pwn
	var b1 := b0 + _pwn
	var w0 := lerpf(pw[b0 + j], pw[b0 + j2], f)
	if b1 + j2 >= pw.size():
		return w0
	return lerpf(w0, lerpf(pw[b1 + j], pw[b1 + j2], f), u)


## On the prey's own bore near it, or in its chamber: straight for it (a ceiling crawler over it lets go; one on a wall
## comes down to the floor first).
func _goal_check(i: int) -> void:
	var e := a_e[i]
	for t in tgt_e.size():
		if tgt_e[t] == e and absf(tgt_s[t] - a_s[i]) < FREE_R:
			var th := absf(a_th[i])
			if a_crawl[i] != 0 and _vox:
				_go_surf(i)
			elif th <= _th_c:
				_go_free(i)
			elif th > TH_CEIL:
				var to := tgt_p[t] - a_pos[i]
				if Vector2(to.x, to.z).length() < DROP_R + a_r[i]:
					var fl := Vector3(to.x, 0.0, to.z).normalized()
					falls[F_PREY] += 1
					_start_fall(i, fl * 6.0)
			else:
				a_thw[i] = 0.0
			return
		if et[e] == E_CHAMBER and en[e] == tgt_n[t]:
			_go_free(i)
			return
		if et[e] == E_CLIMB and en[e] == tgt_n[t] and pm[ep0[e] + a_k[i]] == 0 and absf(a_pos[i].y - tgt_p[t].y) < 10.0:
			_go_free(i)
			return


func _go_free(i: int) -> void:
	if a_crawl[i] != 0 and _vox:
		_go_surf(i)
		return
	if a_up[i].y < 0.9:  # (still up a bore's wall or on its crown: it drops to the floor first)
		falls[F_CROWN] += 1
		_start_fall(i, a_fwd[i] * a_spd[i] * 0.4)
		return
	a_mode[i] = M_FREE
	a_th[i] = 0.0
	a_cool[i] = 0.0
	a_fy[i] = INF
	a_good[i] = Vector3.INF
	a_tg[i] = _nearest_target(a_pos[i])


## Moved by its own attack (TunnelSwings: a step in, a dash, a pounce): d along the floor from where it stands, off the graph and on foot
## from here. False: rock, a ledge or a wall in the way, it stays put.
func slide(i: int, d: Vector3) -> bool:
	if a_up[i].y < 0.9 or a_mode[i] == M_FALL or a_mode[i] == M_LEAP or a_mode[i] == M_DEAD or a_mode[i] == M_OFF:
		return false
	if a_mode[i] != M_FREE:
		a_mode[i] = M_FREE
		a_th[i] = 0.0
		a_cool[i] = 0.0
		a_fy[i] = INF
		a_good[i] = Vector3.INF
		a_tg[i] = _nearest_target(a_pos[i])
	var p := a_pos[i]
	var np := Vector3(p.x + d.x, p.y, p.z + d.z)
	var fl := floor_q(np + Vector3(0, 1.0, 0))
	if fl < p.y - 3.0 or fl > p.y + 5.0 or not space.is_free(Vector3(np.x, fl + minf(a_h[i] * 0.5, 6.0), np.z)):
		return false
	np.y = fl
	a_pos[i] = np
	a_good[i] = np
	return true


# --- coming out, leaping, going over the rock --------------------------------------------------------------------------

## Out of a burrow: from src to where it's just been put (its place on the way; a drop: it lets go there), taking t s; by way of its mouth,
## if there's one given (straight there it cut the corner, up to 15 m into the rock, 2026-12-24).
func emerge(i: int, src: Vector3, dst: Vector3, t: float, drop: bool, mouth := Vector3.INF) -> void:
	if a_via.size() < n_agents:
		a_via.resize(n_agents)
	a_via[i] = src.lerp(dst, 0.5) if drop or not mouth.is_finite() else mouth
	a_src[i] = src
	a_dst[i] = dst
	a_em[i] = t
	a_emt[i] = t
	a_drp[i] = 1 if drop else 0
	a_pos[i] = src


func _emerge(i: int, dt: float) -> void:
	a_em[i] -= dt
	var u := clampf(1.0 - a_em[i] / a_emt[i], 0.0, 1.0)
	var l1 := a_src[i].distance_to(a_via[i])
	var l2 := a_via[i].distance_to(a_dst[i])
	var at := (l1 + l2) * u
	var dv := a_via[i] - a_src[i] if at < l1 else a_dst[i] - a_via[i]
	a_pos[i] = a_src[i] + dv * (at / maxf(l1, 0.001)) if at < l1 else a_via[i] + dv * ((at - l1) / maxf(l2, 0.001))
	a_spd[i] = (l1 + l2) / a_emt[i]
	if at >= l1 and _vox and a_drp[i] == 0:  # (round the wall's bend, over it)
		var d: float = space.sdf(a_pos[i])
		if d < 1.5:
			a_pos[i] += (space.sdf_normal(a_pos[i]) as Vector3) * (1.5 - d)
	if dv.length_squared() > 0.01:
		var f := dv.normalized()
		a_fwd[i] = f
		if a_drp[i] != 0:
			var up := Vector3.UP - f * f.y
			a_up[i] = up.normalized() if up.length_squared() > 0.01 else a_up[i]
	if a_em[i] <= 0.0 and a_drp[i] != 0:
		a_tg[i] = _nearest_target(a_pos[i])
		if a_crawl[i] != 0 and _vox:
			_go_surf(i)  # (out onto the wall it opened in)
		else:
			_start_fall(i, dv.normalized() * 9.0)


## Off whatever it's on, at v.
func start_leap(i: int, v: Vector3) -> void:
	a_mode[i] = M_LEAP
	a_vel[i] = v
	a_air[i] = 0.0
	a_th[i] = 0.0
	a_spd[i] = v.length()


func _step_leap(i: int, dt: float) -> void:
	a_air[i] += dt
	var v := a_vel[i]
	v.y -= LEAP_G * dt
	a_vel[i] = v
	var p := a_pos[i] + v * dt
	var f := v.normalized()
	a_fwd[i] = f
	var up := Vector3.UP - f * f.y
	if up.length_squared() > 0.02:
		a_up[i] = a_up[i].lerp(up.normalized(), minf(1.0, dt * 7.0)).normalized()
	if a_air[i] > 0.12:
		var d: float = space.sdf(p) if _vox else (1.0 if space.is_free(p) else -1.0)
		if d < 1.0:
			if not _vox:
				_start_fall(i, Vector3.ZERO)
				return
			var n: Vector3 = space.sdf_normal(p)
			a_pos[i] = p + n * (SURF_OFF - d)
			if n.y > 0.65:
				a_up[i] = Vector3.UP
				a_pos[i] = p
				_start_fall(i, Vector3(v.x, 0.0, v.z) * 0.2)  # (the last bit down: _step_fall lands it)
			else:
				a_up[i] = n
				_go_surf(i)  # (it has hold of the wall it hit)
			return
	if a_air[i] > 5.0:
		_start_fall(i, v * 0.3)
		return
	a_pos[i] = p


const SURF_STUCK_S := 1.5  # s between looks
const SURF_STUCK_M := 4.0  # m: no further than this since the last one: stuck
const SURF_ROUND := [0.0, 1.6, -1.6, 2.6, -2.6]  # radians off its line, stuck once, twice...
const SURF_STUCK_D := 45.0  # m from its prey, at least


func _go_surf(i: int) -> void:
	a_mode[i] = M_SURF
	a_sp[i] = Vector3.INF
	a_st[i] = SURF_STUCK_S
	a_sk[i] = 0
	a_th[i] = 0.0
	a_air[i] = 0.0
	a_cool[i] = 0.0
	a_vel[i] = Vector3.ZERO
	a_tg[i] = _nearest_target(a_pos[i])
	# (measured from where it set out: near along the way can be far across a wide chamber, and past a flat limit it was sent back to the
	# way, and from there straight back here, every tick, stood still. Six over BLACK MARROW's basin, 2026-12-24)
	a_sf[i] = FREE_R * 2.6
	if a_tg[i] < tgt_p.size():
		a_sf[i] = maxf(a_sf[i], (tgt_p[a_tg[i]] + Vector3(0, 6.0, 0)).distance_to(a_pos[i]) + 40.0)


## Over the rock, whichever way it faces: the way to its prey laid along the surface; up what's in front of it if its prey's high,
## or it's one that likes to be over you (every third). Off an edge it drops.
func _step_surf(i: int, dt: float) -> void:
	var t := a_tg[i]
	if t >= tgt_p.size():
		t = _nearest_target(a_pos[i])
		a_tg[i] = t
	var p := a_pos[i]
	var n := a_up[i]
	var to := tgt_p[t] + Vector3(0, 6.0, 0) - p
	var d := to.length()
	var far := _hall and d > FREE_R * 2.2 and in_hall(p) and in_hall(tgt_p[t])
	if d > a_sf[i] and not far:
		if n.y > 0.8:
			_relocate(i)
		else:
			_start_fall(i, n * 5.0)
		return
	var stop := held[i] != 0 or Vector2(to.x, to.z).length() < a_stop[i]
	a_spd[i] = move_toward(a_spd[i], 0.0 if stop else (a_vmax[i] * (_hall_k(i) if far else 1.0)), a_acc[i] * dt)
	a_st[i] -= dt
	if a_st[i] <= 0.0:
		# (going flat out and nowhere, in a pocket of the rock its prey lies straight through: round it, one way then the other, then back
		# to the ways. Not in the crowd at its prey: they jostle)
		var been := a_sp[i]
		a_sp[i] = p
		a_st[i] = SURF_STUCK_S
		if not stop and been.is_finite() and d > SURF_STUCK_D and been.distance_squared_to(p) < SURF_STUCK_M * SURF_STUCK_M:
			unstuck += 1
			a_sk[i] += 1
			if a_sk[i] >= SURF_ROUND.size():
				a_sk[i] = 0
				if n.y > 0.8:
					_relocate(i)
				else:
					_start_fall(i, n * 5.0)
				return
		else:
			a_sk[i] = 0
	a_air[i] += 1.0
	if a_air[i] >= 3.0 or a_air[i] <= 1.0:
		a_air[i] = 1.0
		var nn: Vector3 = _sdfn(p + n * 2.5, 3.0)
		n = n.lerp(nn, 0.6).normalized() if n.dot(nn) > -0.5 else nn
		a_up[i] = n
	var push := a_vel[i]
	a_vel[i] = Vector3.ZERO
	if a_spd[i] < 0.2 and push.length_squared() < 0.01:
		var ff := to - n * to.dot(n)
		if ff.length_squared() > 1.0:
			a_fwd[i] = ff.normalized()
		return
	var want := to / maxf(d, 0.1)
	if i % 3 == 0 and d > 18.0 and n.y < 0.75:
		want.y += 0.9  # (up over you)
	elif i % 3 == 0 and d > 26.0:
		# (on the floor: to the nearer wall, then up it)
		var side := Vector3(-want.z, 0.0, want.x) * (1.0 if (i & 1) == 0 else -1.0)
		want += side * 0.8
	var dir := want - n * want.dot(n)
	if dir.length_squared() < 0.01:
		dir = a_fwd[i] - n * a_fwd[i].dot(n)
	dir = dir.normalized() if dir.length_squared() > 1e-4 else a_fwd[i]
	if a_sk[i] > 0:
		dir = dir.rotated(n, SURF_ROUND[a_sk[i]])
	a_fwd[i] = a_fwd[i].lerp(dir, minf(1.0, dt * 6.0)).normalized()
	var q := p + dir * a_spd[i] * dt + (push - n * push.dot(n)) * dt
	# (what's ahead rises in front of it: its surface leans up to meet it)
	var ah: float = _sdf(q + n * 2.0 + dir * 4.0)
	if ah < 1.6:
		var an: Vector3 = _sdfn(q + n * 2.0 + dir * 4.0, 3.0)
		n = n.lerp(an, minf(1.0, dt * 7.0)).normalized()
		a_up[i] = n
	var h: float = _sdf(q + n * 2.0) - 2.0 - SURF_OFF
	if h > 6.0:
		_start_fall(i, dir * a_spd[i] * 0.6)
		return
	a_pos[i] = q - n * clampf(h, -4.0, 14.0 * dt if h > 0.0 else 4.0)


func _sdf(p: Vector3) -> float:
	return vf.sdf(p) if vf != null else space.sdf(p)


func _sdfn(p: Vector3, h: float) -> Vector3:
	return vf.normal(p, h) if vf != null else space.sdf_normal(p, h)


func _nearest_target(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for t in tgt_p.size():
		var d := p.distance_squared_to(tgt_p[t])
		if d < bd:
			bd = d
			best = t
	return best


func _start_fall(i: int, vel: Vector3) -> void:
	a_mode[i] = M_FALL
	a_vel[i] = vel
	a_th[i] = 0.0


func _step_fall(i: int, dt: float) -> void:
	var v := a_vel[i]
	v.y -= G * dt
	var p := a_pos[i] + v * dt
	if (v.x != 0.0 or v.z != 0.0) and not space.is_free(p + Vector3(0, 2.0, 0)):
		p = Vector3(a_pos[i].x, p.y, a_pos[i].z)  # (into a wall: it slides down it)
		v = Vector3(0.0, v.y, 0.0)
	a_vel[i] = v
	# (it turns feet-down as it falls)
	a_up[i] = a_up[i].lerp(Vector3.UP, minf(1.0, dt * 4.0)).normalized()
	var fl: float = space.floor_at(p + Vector3(0, 2.0, 0))
	if fl < p.y - NO_FLOOR:  # (fell out of the map's volumes: back onto the graph)
		_relocate(i)
		a_up[i] = Vector3.UP
		if a_mode[i] == M_EDGE:
			_place(i, 0.0)
		return
	if p.y <= fl:
		p.y = fl
		a_pos[i] = p
		a_up[i] = Vector3.UP
		_land(i)
		return
	a_pos[i] = p


func _fall_dead(i: int, dt: float) -> void:
	var v := a_vel[i]
	v.y -= G * dt
	var p := a_pos[i] + v * dt
	if (v.x != 0.0 or v.z != 0.0) and not space.is_free(p + Vector3(0, 2.0, 0)):
		p = Vector3(a_pos[i].x, p.y, a_pos[i].z)
		v = Vector3(0.0, v.y, 0.0)
	a_vel[i] = v
	a_up[i] = a_up[i].lerp(Vector3.UP, minf(1.0, dt * 5.0)).normalized()
	var fl: float = space.floor_at(p + Vector3(0, 2.0, 0))
	if p.y <= fl or fl < p.y - NO_FLOOR:
		p.y = maxf(fl, p.y - 0.5)
		a_up[i] = Vector3.UP
		a_cool[i] = 0.0
	a_pos[i] = p


## Down on a floor: back onto the graph (or straight for the prey if it's near).
func _land(i: int) -> void:
	for t in tgt_p.size():
		if a_pos[i].distance_to(tgt_p[t]) < FREE_R:
			_go_free(i)
			return
	_relocate(i)


## Onto the nearest edge it may use, heading downhill on the field.
func _relocate(i: int) -> void:
	var loc := locate(a_pos[i], a_grp[i])
	if loc.x < 0:
		_go_free(i)
		return
	var e := int(loc.x)
	a_mode[i] = M_EDGE
	a_e[i] = e
	a_k[i] = int(loc.y)
	a_s[i] = loc.z
	a_th[i] = 0.0
	a_lat[i] = float(i % 7 - 3) * 3.5  # (free, it was its way round things: back to a lateral place)
	var d: PackedFloat32Array = fields[a_grp[i]]
	a_dir[i] = 1.0 if d[eb[e]] + elen[e] - loc.z < d[ea[e]] + loc.z else -1.0
	for t in tgt_e.size():
		if tgt_e[t] == e:
			a_dir[i] = 1.0 if tgt_s[t] > loc.z else -1.0


## The nearest point of any way it may use, however far (its own level first: a way's height counts three times).
var _back := {}
func _way_near(p: Vector3, grp: int) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for e in ea.size():
		if not allowed(e, grp):
			continue
		for k in ep0[e + 1] - ep0[e]:
			var q := pp[ep0[e] + k]
			var dd := (p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z) + 9.0 * (p.y - q.y) * (p.y - q.y)
			if dd < bd:
				bd = dd
				best = q
	return best


## (the Tank-class runs at the surface's 80 km/h everywhere since 2026-12-27: no more on top of it)
func _hall_k(i: int) -> float:
	return HALL_RUN if a_vmax[i] < 20.0 else 1.0


func _face_target(i: int) -> void:
	if tgt_p.is_empty():
		return
	var to := tgt_p[_nearest_target(a_pos[i])] - a_pos[i]
	to.y = 0.0
	if to.length_squared() > 1.0 and a_up[i].y > 0.9:
		a_fwd[i] = to.normalized()


## Straight for its prey over the floors: off a ledge it falls; the walls push it back every few ticks; a big one never
## into a bore too small for it.
func _step_free(i: int, dt: float) -> void:
	var t := a_tg[i]
	if t >= tgt_p.size():
		t = _nearest_target(a_pos[i])
		a_tg[i] = t
	var p := a_pos[i]
	var to := tgt_p[t] - p
	to.y = 0.0
	var d := to.length()
	var far := d > FREE_R * 2.2
	if far and not (_hall and in_hall(p) and in_hall(tgt_p[t])):  # (the prey has gone on: back onto the graph)
		if locate(p, a_grp[i]).x >= 0.0:
			_relocate(i)
			return
		# (down off a wall out in a wide chamber, further from every way than locate looks: it was sent back to the ways and from there
		# back here each tick, stood still. On foot to the nearest one)
		if not _back.has(i) or p.distance_squared_to(_back[i]) < 100.0:
			_back[i] = _way_near(p, a_grp[i])
		if (_back[i] as Vector3).is_finite():
			to = (_back[i] as Vector3) - p
			to.y = 0.0
			d = to.length()
	elif not _back.is_empty():
		_back.erase(i)
	var want := 0.0 if (d < a_stop[i] or held[i] != 0) else (a_vmax[i] * (_hall_k(i) if far and a_grp[i] == 0 else 1.0))
	a_spd[i] = move_toward(a_spd[i], want, a_acc[i] * dt * (1.0 if want > a_spd[i] else 3.0))
	var dirv := to / d if d > 0.01 else a_fwd[i]
	a_up[i] = Vector3.UP
	a_cool[i] -= 1.0
	var push := a_vel[i]  # (the driver's separation push this tick)
	a_vel[i] = Vector3.ZERO
	if held[i] != 0 and a_fy[i] != INF:
		if d > 0.01:
			a_fwd[i] = dirv
		return  # (biting: it stands where it is)
	var walking := a_spd[i] > 0.3
	var moving := walking or push.length_squared() > 0.0025
	if a_cool[i] <= 0.0 and (moving or a_fy[i] == INF):
		# THE LOOK AHEAD (every PROBE_EVERY ticks): the floor under it (pushed over a hole's edge: it falls), and the way
		# on: straight at the prey, or the nearest turn either side that is open floor in the open (round a pit's hole,
		# a shelf's edge, a pillar, a bore's wall; a big one never into a bore too small for it). Kept till the next look.
		a_cool[i] = PROBE_EVERY if walking else PROBE_IDLE
		var here := floor_q(p + Vector3(0, 1.0, 0))  # (the cached floor: its cells are only floor where all their corners agree)
		if here < p.y - 4.0:
			# (pushed or stepped over a hole's lip or a shelf's edge, or onto a port's mouth with a skin across it: back
			# to where it last stood; free, it keeps to its prey's level and never steps off)
			if a_good[i] != Vector3.INF:
				p = a_good[i]
				a_pos[i] = p
				here = p.y
			else:
				falls[F_LEDGE] += 1
				if _vox and here > p.y - NO_FLOOR:
					_start_fall(i, Vector3.ZERO)  # (off its way with the floor some way under it: down to it)
					return
				_relocate(i)
				return
		p.y = here
		a_pos[i] = p
		a_good[i] = p
		a_lat[i] = INF
		if moving:
			var side := 1.0 if (i & 1) == 0 else -1.0
			var k0 := a_pt[i]
			for kk in PROBE_TURNS.size() + 1:
				var k := 0 if kk == 0 else (k0 + kk - 1) % PROBE_TURNS.size()  # (straight at it first, then on round)
				var ang: float = PROBE_TURNS[k] * side
				var dv := dirv.rotated(Vector3.UP, ang)
				var fl := _open_floor(i, p + dv * PROBE_AHEAD, p.y)
				if fl > -1e8 and _open_floor(i, p + dv * PROBE_NEAR, p.y) > -1e8:
					a_lat[i] = ang
					a_fy[i] = fl
					a_pt[i] = k
					break
		else:
			a_lat[i] = 0.0
			a_fy[i] = p.y
	if d > 0.01:
		a_fwd[i] = dirv
	if a_lat[i] == INF:  # (hemmed in: it waits)
		a_spd[i] = 0.0
		return
	var mv := dirv.rotated(Vector3.UP, a_lat[i]) * a_spd[i] * dt + push * dt
	if mv.length_squared() < 1e-6:
		return
	# every step onto floor (the cached floors: a lookup), its body in the open: never shoved over a lip or into the rock
	var np := p + mv
	var fl := floor_q(np)
	if fl < p.y - 3.0 or fl > p.y + 5.0 or not space.is_free(Vector3(np.x, fl + minf(a_h[i] * 0.5, 6.0), np.z)):
		a_cool[i] = 0.0  # (look again next tick, from the next turn round)
		a_pt[i] = (a_pt[i] + 1) % PROBE_TURNS.size()
		return
	np.y = fl
	a_pos[i] = np


## THE FLOORS, CACHED: floor_at (HiveTunnels: ~13 us, every volume in the cell looked at) on a FQ m grid and FQY m of
## height, filled as the creatures go (the map never changes). A step's floor in well under a microsecond.
const FQ := 1.0
const FQY := 3.0
var _fq := {}


func floor_q(p: Vector3) -> float:
	if vf != null:
		return vf.floor_cell(p)  # (worked out in C++ quicker than it was looked up)
	var key := Vector3i(floori(p.x / FQ), floori(p.y / FQY), floori(p.z / FQ))
	var f = _fq.get(key)
	if f == null:
		if _fq.size() > 400000:
			_fq.clear()
		# (conservative: a cell whose corners don't share its floor, a lip, a gap, a step, a bore's wall curving up, is no
		# floor at all: nothing is shoved into a gap narrower than a cell)
		var c := Vector3((key.x + 0.5) * FQ, (key.y + 1.0) * FQY + 1.0, (key.z + 0.5) * FQ)
		var cf: float = space.floor_at(c)
		if cf > c.y + 7.5:
			cf = -INF  # (floor_at's fallback, the lowest floor over it when none is in reach: no floor here)
		for o in _FQ_CORNERS:
			if absf(float(space.floor_at(c + o)) - cf) > 2.5:
				cf = -INF
				break
		f = cf
		_fq[key] = f
	return f


const _FQ_CORNERS := [Vector3(-0.5, 0, -0.5) * FQ, Vector3(0.5, 0, -0.5) * FQ, Vector3(-0.5, 0, 0.5) * FQ, Vector3(0.5, 0, 0.5) * FQ]


const PROBE_EVERY := 4.0
const PROBE_AHEAD := 7.0  # m
const PROBE_NEAR := 2.0
const PROBE_TURNS := [0.0, 0.55, -0.55, 1.1, -1.1, 1.7, -1.7, 2.4, -2.4]
var a_fy := PackedFloat32Array()  # (free: the floor ahead its last look found; INF: not looked yet)
var a_good := PackedVector3Array()  # (free: where it last stood on its floor)
var a_pt := PackedByteArray()  # (free: the turn its next look starts from: after a step that failed, the next one round)
const PROBE_IDLE := 10.0  # (ticks: one only jostled by the crowd looks less often)
const NO_FLOOR := 500.0  # m: a "floor" this far under it is the heightmap's bed far below the map: no floor
## (tests, the log: falls by why) off a bore's crown into a chamber, letting go of a shaft's wall, off a ledge or a
## hole's lip, onto the prey from the crown
const F_CROWN := 0
const F_DROP := 1
const F_LEDGE := 2
const F_PREY := 3
var falls := PackedInt32Array([0, 0, 0, 0])


## The floor at q if it is open going there from height y (no drop, no wall, the creature's body in the open, a big one
## in a bore big enough), else -INF.
func _open_floor(i: int, q: Vector3, y: float) -> float:
	var fl := floor_q(Vector3(q.x, y + 1.0, q.z))
	if fl < y - 3.0:
		return -INF
	if not space.is_free(Vector3(q.x, fl + minf(a_h[i] * 0.5, 6.0), q.z)):
		return -INF
	if space.in_column(Vector3(q.x, fl + 1.0, q.z), minf(a_r[i], 8.0)):
		return -INF  # (a hall's column: round it)
	if NEED_R[a_grp[i]] > 0.0 and space.bore_r_at(Vector3(q.x, fl + 8.0, q.z)) < NEED_R[a_grp[i]]:
		return -INF
	return fl


## After the fields change: each creature on an edge heads whichever way is now downhill; one holding tries again.
func _refresh_agents() -> void:
	for i in act:
		var md := a_mode[i]
		if md == M_EDGE:
			var e := a_e[i]
			var on_t := false
			for t in tgt_e.size():
				if tgt_e[t] == e:
					a_dir[i] = 1.0 if tgt_s[t] > a_s[i] else -1.0
					on_t = true
			if not on_t:
				var d: PackedFloat32Array = fields[a_grp[i]]
				var via_b := d[eb[e]] + elen[e] - a_s[i]
				var via_a := d[ea[e]] + a_s[i]
				if via_b < INF or via_a < INF:
					a_dir[i] = 1.0 if via_b < via_a else -1.0
		elif md == M_HOLD:
			var e := a_e[i]
			var v := eb[e] if a_s[i] > elen[e] * 0.5 else ea[e]
			if _arrive(i, v, e, 0.0):
				if a_mode[i] == M_EDGE:
					_place(i, 0.0)
