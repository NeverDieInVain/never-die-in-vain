extends RefCounted
## THE LASER-CLASS UNDERGROUND (0.7.12, a modder's report: "TSFs underground are height-limited by lasers that can't see them"; the
## Developer: "fix it to allow laser class to function underground in hive tunnels, still firing if they have reasonable LOS"). On a map with
## Terrain.interior (HiveTunnels, VoxelTunnels, HiveSpire) LaserNet asks this instead of the heightmap, which there is a flat bed far
## under the tunnels. LINE OF SIGHT DECIDES, nothing else: no ops ceiling, no firing angle, no lookahead; a machine with its feet under
## the floor rule (LaserNet.floor_feet over the floor it's really over) is no target, as on the surface.
##
## WHO: the tunnels' own Laser-class (TunnelSwarm's "laser" kind) where they stand, and any of the surface swarm's whose eye is in the
## open. One in the rock (all of them, on the maps the game has: the heightmap's bed is under everything) sees nothing.
##
## REASONABLE SIGHT (look): five points of the machine's body, its chest, its head, its hips and both shoulders. Seen when the chest and two of
## the others are clear of rock and shut gates; once seen, it stays seen while two of the five are (a rough wall's edge doesn't flicker),
## and then the charge runs off as it does behind a hill. BETA in the way: masked(), with the numbers of laser.fire.sight.bodies*.
##
## COST: each machine keeps a list of up to KEEP that have it in sight (asked again every KEEP_T s) and goes through the rest a few a tick,
## all of it out of one budget a tick (BUDGET, in rays of the voxel field; the older maps' analytic rock costs more: UNIT_AT); a look
## that goes over it is paid off by the next ticks.

const BUDGET := 24.0  # rays a tick, for every machine together
const KEEP := 3
const KEEP_T := 0.15  # s
const HOLD_S := 0.6  # s a Laser-class stands and lets the walk be, from the last time it had someone
const LOW_MEM := 4.0  # s: the wing keeps low this long after the last look that had her
const SIDE := 3.0  # m from its middle to a shoulder point
const PIECE := 45.0  # m: the field's ray takes 64 steps of 0.75 m at the least: a line along a wall longer than this is asked in pieces
const AT_STEP := 3.0  # m: the analytic maps, between two looks at whether it's open
const AT_COARSE := 8  # (every this many first: most lines that end in rock end there)
const UNIT_AT := 1.6  # an is_free of theirs, in rays of the field
const MOVED := 36.0  # m2: a machine or an eye moved this far: asked again
const CELL := 32.0  # TunnelSwarm's

var net  # LaserNet
var space  # Terrain.interior
var ix := {}  # a Laser-class's id -> its site this tick
var feet := {}  # slot -> Seen
var rays := 0  # (tests) rays and points asked since the start
var looks := 0
var _left := BUDGET
var _vox := false
var _open := {}  # the surface swarm's: id -> [where, is its eye in the open]
var _bodies_us := 0


## What a machine's in sight of.
class Seen:
	var by := PackedInt32Array()  # ids, those that have it
	var at := PackedFloat32Array()  # ... when each was last asked
	var cur := 0  # the next site to look at
	var last := -1.0e6  # when one last had it
	var pos := Vector3.INF


func _init(n, s) -> void:
	net = n
	space = s
	_vox = s is VoxelTunnels


## The tick's start (LaserNet._place): its sites.
func place() -> void:
	_left = minf(maxf(_left, -BUDGET * 4.0) + BUDGET, BUDGET)
	var n = net
	n.sites.clear()
	n._who.clear()
	n._who_id.resize(0)
	n._site_conf.resize(0)
	n._site_ready.resize(0)
	n.ops_on = false
	ix.clear()
	if _gn != (space._caps as Array).size():
		_gates()
	var sw: Swarm = Game.swarm
	for c in sw.lasers if sw != null else []:
		var id: int = c["id"]
		if sw._alive[id] == 0 or (n.ignore_asleep and sw.blobs[sw._bl[id]].get("asleep", false)):
			continue
		var w: Vector3 = LaserNet._where(sw, id)
		var e := Vector3(w.x, Terrain.base_height(w.x, w.z) + LaserNet.EYE, w.z)
		var o = _open.get(id)
		if o == null or (o[0] as Vector3).distance_squared_to(e) > 16.0:
			o = [e, LaserNet.SEES_THROUGH or space.is_free(e)]
			_open[id] = o
		if o[1]:
			_site(id, e, c, sw.blade_stunned(id), sw._bl[id])
	var ts := TunnelSwarm.live
	if ts != null and not ts.lasers.is_empty():
		var up := LaserTell.eye_height() * LaserNet.EYE / LaserNet.EYE_GAME
		var gaps := LaserNet.GROUP_GAP > 0.0
		for i in ts.lasers:
			if ts.released[i] == 0 or not ts.laser_up(i):
				continue
			var id := LaserNet.TUN_ID + i
			ix[id] = n.sites.size()
			n.sites.append(ts.nav.a_pos[i] + Vector3(0, up, 0))
			n._who.append(ts.laser_rec(i))
			n._who_id.append(id)
			n._site_conf.append(1)
			n._site_ready.append(1 if n.now >= float(n._ready_at.get(id, -1.0)) and not (gaps and n.now < float(n._gap_until.get(LaserNet.TUN_ID + ts.lgroup[i], -1.0))) else 0)
	n._sites_sig = hash(n._who_id)
	n._sites_pk = PackedVector3Array(n.sites)


func _site(id: int, e: Vector3, c: Dictionary, stunned: bool, group: int) -> void:
	var n = net
	ix[id] = n.sites.size()
	n.sites.append(e)
	n._who.append(c)
	n._who_id.append(id)
	n._site_conf.append(1)
	var held: bool = LaserNet.GROUP_GAP > 0.0 and n.now < float(n._gap_until.get(group, -1.0))
	n._site_ready.append(1 if n.now >= float(n._ready_at.get(id, -1.0)) and not held and not stunned else 0)


## The shut gates, packed (again when one opens).
var _gn := -1
var _gp := PackedVector3Array()
var _gd := PackedVector3Array()
var _gr := PackedFloat32Array()


func _gates() -> void:
	_gn = space._caps.size()
	_gp.clear()
	_gd.clear()
	_gr.clear()
	for cp in space._caps:
		if not cp.get("machines", false):  # (the main shaft's lip: only machines stop there)
			_gp.append(cp["p"])
			_gd.append(cp["n"])
			_gr.append(float(cp["r"]))


## Could a gate be in the way of a body seen from a: does the line to its middle cross one's plane near it?
func _gate_by(a: Vector3, b: Vector3) -> bool:
	for k in _gp.size():
		var da := (a - _gp[k]).dot(_gd[k])
		var db := (b - _gp[k]).dot(_gd[k])
		if (da * db < 0.0 or absf(db) < 20.0) and a.lerp(b, clampf(da / (da - db), 0.0, 1.0) if absf(da - db) > 1e-4 else 1.0).distance_to(_gp[k]) < _gr[k] + 20.0:
			return true
	return false


# --- the rock ----------------------------------------------------------------------------------------------------------

## Is the line from a to b clear of rock and of shut gates? (laser.fire.sight.ground 0: always)
func clear(a: Vector3, b: Vector3, gates := true) -> bool:
	if LaserNet.SEES_THROUGH:
		return true
	if _vox:
		_left -= 1.0
		rays += 1
	return line_open(space, a, b, self, gates)


## The same for anyone (the Heavy Laser-class, the fort-laser). `meter`: whose budget it comes out of.
static func line_open(sp, a: Vector3, b: Vector3, meter = null, gates := true) -> bool:
	var L := a.distance_to(b)
	if L < 0.01:
		return true
	if gates and not _gates_open(sp, a, b):
		return false
	if sp is VoxelTunnels:
		if sp._ray_rock(a, b).is_finite():
			return false
		var k := ceili(L / PIECE)
		if k > 1:
			# (a ray that runs along a wall can run out of steps and say it's clear: in pieces it can't)
			var p := a
			for j in range(1, k + 1):
				var q := a.lerp(b, float(j) / k)
				if sp._ray_rock(p, q).is_finite():
					return false
				p = q
			if meter != null:
				meter._left -= k
				meter.rays += k
		return true
	for s in sp._solids if not sp._solid_rounds else []:  # (THE TRUNK has them in is_free; the halls' pillars: upright, round)
		var c: Vector2 = s["c"]
		var d := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf((c - Vector2(a.x, a.z)).dot(d) / maxf(d.length_squared(), 1e-6), 0.0, 1.0)
		var y := lerpf(a.y, b.y, t)
		if y > float(s["y0"]) - 2.0 and y < float(s["y1"]) and Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), t).distance_squared_to(c) < float(s["r"]) * float(s["r"]):
			return false
	var n := maxi(ceili(L / AT_STEP), 1)
	for pass_ in 2:
		for j in n + 1:
			if (j % AT_COARSE == 0) != (pass_ == 0):
				continue
			if meter != null:
				meter._left -= UNIT_AT
				meter.rays += 1
			if not sp.is_free(a.lerp(b, float(j) / n)):
				return false
	return true


## No shut gate or sealer across it (either way through: light, not a machine).
static func _gates_open(sp, a: Vector3, b: Vector3) -> bool:
	for cp in sp._caps:
		if cp.get("machines", false):
			continue  # (the main shaft's lip: only machines stop there)
		var cc: Vector3 = cp["p"]
		var cn: Vector3 = cp["n"]
		var da := (a - cc).dot(cn)
		var db := (b - cc).dot(cn)
		if da * db < 0.0 and (a.lerp(b, da / (da - db)) - cc).length() < float(cp["r"]):
			return false
	return true


## The body's points: the chest first, the rest of them after.
static func body(eye: Vector3, f: Vector3, top: float) -> PackedVector3Array:
	var side := Vector3(f.z - eye.z, 0.0, eye.x - f.x)
	side = side.normalized() * SIDE if side.length_squared() > 0.01 else Vector3(SIDE, 0, 0)
	var chest := f + Vector3(0, top * LaserNet.TORSO_K, 0)
	return PackedVector3Array([chest, f + Vector3(0, top * 0.92, 0), chest + side, chest - side, f + Vector3(0, top * 0.35, 0)])


## REASONABLE SIGHT of a machine with its feet at f, `top` m tall. `was`: it had it already.
func look(eye: Vector3, f: Vector3, top: float, was: bool) -> bool:
	looks += 1
	return _look(space, eye, f, top, was, self)


static func body_seen(eye: Vector3, f: Vector3, top: float) -> bool:
	return _look(Terrain.interior, eye, f, top, false, null)


static func _look(sp, eye: Vector3, f: Vector3, top: float, was: bool, meter) -> bool:
	var pts := body(eye, f, top)
	var gates: bool = meter == null or meter._gate_by(eye, pts[0])
	var need := 2 if was else 3
	var got := 0
	for k in pts.size():
		var ok: bool = meter.clear(eye, pts[k], gates) if meter != null else line_open(sp, eye, pts[k])
		if ok:
			got += 1
			if got >= need:
				return true
		elif (k == 0 and not was) or got + pts.size() - 1 - k < need:
			return false
	return false


## Where on it the beam goes: the point every beam is aimed at if that's clear, else the first of its body's that is.
func aim_up(eye: Vector3, f: Vector3, top: float) -> Vector3:
	var at := f + Vector3(0, 5, 0)
	if clear(eye, at):
		return at
	for p in body(eye, f, top):
		if clear(eye, p):
			return p
	return at


# --- who sees whom -----------------------------------------------------------------------------------------------------

func floor_y(f: Vector3) -> float:
	return space.floor_at(f + Vector3(0, 2.0, 0))


## The feet's height under which a machine there is no target.
func cap(f: Vector3, top: float) -> float:
	return floor_y(f) + LaserNet.floor_feet(top)


## A machine's list brought up to date, as far as this tick's budget goes. `share`: a so-manieth of all
## the Laser-class looked at this time (your own machine every tick, a wingman's four times a second).
func scan(slot: int, f: Vector3, top: float, share := 3) -> Seen:
	var s: Seen = feet.get(slot)
	if s == null:
		s = Seen.new()
		s.cur = slot * 7
		feet[slot] = s
	var n = net
	var moved := s.pos.distance_squared_to(f) > MOVED
	s.pos = f if moved or not s.pos.is_finite() else s.pos
	# those that have it, still?
	for q in range(s.by.size() - 1, -1, -1):
		var id := s.by[q]
		var i := int(ix.get(id, -1))
		if i < 0:
			s.by.remove_at(q)
			s.at.remove_at(q)
			continue
		if not moved and n.now - s.at[q] < KEEP_T:
			continue
		if look(n.sites[i], f, top, true):
			s.at[q] = n.now
		else:
			s.by.remove_at(q)
			s.at.remove_at(q)
	# the rest, in turn
	var m: int = n.sites.size()
	var done := 0
	var most := ceili(float(m) / share)
	while done < most and _left > 0.0 and s.by.size() < KEEP:
		done += 1
		s.cur = (s.cur + 1) % m
		var id: int = n._who_id[s.cur]
		if s.by.has(id):
			continue
		var e: Vector3 = n.sites[s.cur]
		if Vector2(e.x - f.x, e.z - f.z).length_squared() > n.max_range * n.max_range:
			continue
		if look(e, f, top, false):
			s.by.append(id)
			s.at.append(n.now)
	if not s.by.is_empty():
		s.last = n.now
	return s


## The first of those that have it that's charged and has no BETA in its line (a site; -1 none).
func shooter(f: Vector3, _top: float, slot: int) -> int:
	var s: Seen = feet.get(slot)
	if s == null:
		return -1
	for id in s.by:
		var i := int(ix.get(id, -1))
		if i >= 0 and net.site_ready(i) and not net.site_masked(i, f + Vector3(0, 5, 0), slot):
			hold(id)
			return net._mark_busy(i)
	return -1


## It has someone: a walking one stands.
func hold(id: int) -> void:
	if id >= LaserNet.TUN_ID and TunnelSwarm.live != null:
		TunnelSwarm.live.laser_hold(id - LaserNet.TUN_ID, HOLD_S)


## The last look before a shot: is any of it still in sight, now?
func gone(i: int, slot: int, f: Vector3) -> bool:
	var who = _whose(slot)
	return not look(net.sites[i], f, _top_of(who), true)


static func _whose(slot: int) -> Object:
	if Game.player != null and is_instance_valid(Game.player) and Game.player.slot == slot:
		return Game.player
	for w in Game.wing:
		if is_instance_valid(w) and w.slot == slot:
			return w
	return null


static func _top_of(who: Object) -> float:
	if who == null:
		return LaserNet.body_top(1.0)
	if who is Wingman:
		return LaserNet.body_top((who as Wingman).model.stance)
	return LaserNet.body_top(float(who.get("stance")))


## This machine's own pilot (LaserNet.update_player): the site that has it over the floor rule, or -1. The HUD's figures: none unless one
## has it in sight, and then the height under which it can't be fired at.
func player(p: PilotMech) -> int:
	var n = net
	var top := LaserNet.body_top(p.stance)
	var s := scan(p.slot, p.pos, top, 12)
	n.ceiling = INF
	n.margin = INF
	n.margin_ahead = INF
	n.burn = INF
	n.burn_margin = INF
	n.ceil_src = 0
	if s.by.is_empty() or not p.alive:
		return -1
	n.ceiling = cap(p.pos, top)
	n.margin = n.ceiling - p.pos.y
	n.burn = n.ceiling
	n.burn_margin = n.margin
	return int(ix.get(s.by[0], -1))


## The wing's (LaserNet.feet_both's answer): how high she may be: under the floor rule while one has her in sight, and a little after.
func wing(f: Vector3, top: float, slot: int) -> Array:
	var s := scan(slot, f, top)
	if s.by.is_empty():
		var c := INF if net.now - s.last > LOW_MEM else cap(f, top)
		return [c, -1, false, INF, -1]
	var c := cap(f, top)
	var i := int(ix.get(s.by[0], -1))
	return [c, i, true, c, i]


## (host) The other players' machines: their own machines decide the shots at them; here the one that has them stands, turns and is busy.
func remotes(dt: float) -> void:
	for w in Game.wing:
		if not (w is RemotePilot and Net.is_human(w.slot) and w.alive and w.phase == "mech"):
			continue
		var top := _top_of(w)
		var s := scan(w.slot, w.pos, top, 20)
		if s.by.is_empty() or w.pos.y <= cap(w.pos, top):
			continue
		var i := shooter(w.pos, top, w.slot)
		if i >= 0 and net._who_id[i] >= LaserNet.TUN_ID and net._who_id[i] != net._aim_id:
			TunnelSwarm.live.laser_turn(net._who_id[i] - LaserNet.TUN_ID, w.pos, LaserNet.AIM_TURN * dt)


# --- BETA in the way ---------------------------------------------------------------------------------------------------

## Does one of the tunnels' BETA stand in the line from eye to `to`, or at its end? The numbers are the surface's (laser.fire.sight:
## bodies_margin round each, bodies_contact round the target, the point-blank crowd); `me` the one firing (an id; -1 none of them).
func masked(eye: Vector3, to: Vector3, me: int, tight: bool) -> bool:
	var ts := TunnelSwarm.live
	if ts == null or ts.nav == null:
		return false
	if ts._grid_dirty:
		ts._grid()
	var self_i := me - LaserNet.TUN_ID
	var side := 0.0 if tight else (LaserNet.LORE_MASK_MH if LaserNet.lore else LaserNet.BODY_M)
	var near := 0.0 if tight else LaserNet.BODY_NEAR
	var L := eye.distance_to(to)
	if L < 0.5:
		return false
	if not tight and (LaserNet.lore or (LaserNet.POINT_BLANK_R > 0.0 and L < LaserNet.POINT_BLANK_R + LaserNet.POINT_BLANK_EDGE)):
		near = maxf(near, LaserNet.LORE_SPLASH if LaserNet.lore else LaserNet.POINT_BLANK_CROWD)
	var dir := (to - eye) / L
	var reach := 11.0 + maxf(side, 0.0)  # (the widest body)
	var seen := {}
	var s := 0.0
	while true:
		var last := s >= L
		var r := reach if not last else maxf(reach, 11.0 + near)
		var p := eye + dir * minf(s, L)
		s += CELL * 0.75
		r += CELL * 0.375 if not last else 0.0
		for cx in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			for cy in range(floori((p.y - r) / CELL), floori((p.y + r) / CELL) + 1):
				for cz in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
					var key := Vector3i(cx, cy, cz)
					if seen.has(key):
						continue
					seen[key] = true
					var l = ts._cell.get(key)
					if l == null:
						continue
					for i: int in l:
						if i == self_i or ts.alive[i] == 0:
							continue
						var c: Vector3 = ts._centre(i)
						var h: float = ts.hit_r[i]
						var t := clampf((c - eye).dot(dir), 0.0, L)
						if c.distance_squared_to(eye + dir * t) < (h + side) * (h + side) or c.distance_squared_to(to) < (h + near) * (h + near):
							net.mask_by = ts.kind[i]
							return true
		if last:
			break
	return false


# --- ordnance ----------------------------------------------------------------------------------------------------------

## The Laser-class that burns what's at p (its id, -1 none): LaserNet._pick_gd's rule, with a clear line through the open.
func pick(p: Vector3, r: float, fl: int) -> int:
	var n = net
	var near: Array = []
	for i in n.sites.size():
		if n._site_ready[i] == 0:
			continue
		var id: int = n._who_id[i]
		if fl & LaserNet.IC_BUSY and n.now < float(n._busy.get(id, -1.0)):
			continue
		var own: float = n._own(id, LaserNet.CF_SHELLS, NAN)
		if (fl & LaserNet.IC_OPEN) == 0 if is_nan(own) else own < 0.5:
			continue
		var d: float = n.sites[i].distance_to(p)
		if d < r:
			near.append([d, i])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for q in near.slice(0, LaserNet.INTERCEPT_TRACES):
		var e: Vector3 = n.sites[q[1]]
		if not clear(e, p) or (Game.chaff != null and Game.chaff.blocks(e, p)):
			continue
		if fl & LaserNet.IC_NO_MASK == 0 and n.masked_line(e, p, n._who_id[q[1]], true, true):
			continue
		return n._who_id[q[1]]
	return -1
