class_name DriftCavern
extends Node3D
## THE DRIFT'S CAVERN (the Developer 2026-11-13, OPERATION: BEACHHEAD's drift mouth g02: "an underground cavern, i.e. you go
## through the gate, down a slight tunnel, then into the cavern", "cavernous pillars", "the scale ... looks good ... so the alpha
## tank can jump around off the ceiling and the pillars"): deep under the land behind the drift mouth, the zone's gate "cavern" block
## (data/zones/hive_naval.json): THE TRUNK KIT's pieces (the Developer 2026-11-13: "use some pieces from the hive tunnel ... the
## rebuild"), assembled and raycast by tools/blender/drift_cavern_kit.py: its meshes are what's drawn, their floor and roof (baked
## to a grid) what this keeps a body in, so the rough floor and the walls' bulges are the ones underfoot:
##   floor_at(x, z, y)   the floor under feet at y inside it (Terrain.ground / decked / ground_look / ground_top ask it, as they
##                       ask THE SEAWALL's tubes): the hill's surface over it never counts down here; -INF outside
##   collide(p, r, h)    off its walls, its far end and its roof (Props.collide)
##   ceil_at(x, z)       its roof over (x, z), world y; -INF outside (for things that climb or leap off it)
##   inside(p)           a point in it (Weather: no rain; this node: the daylight dims)
##   pillars             [{"at": foot (world), "r", "top"}] (their boxes are HiveRocks', from data/hive_drift_boxes.json)
## The frame: bk metres behind the cut face (into the hill), lat across (the gate's side, as gen_hive's).
## The BETA's swarm walks the heightmap: it doesn't know this floor (a creature down here needs it asked for).

const DIM_RATE := 1.5  # per second
const LAMP_E := 0.0  # (the wall lamps: off - the Developer 2026-11-13, "make that cave darker, so only the TSF flashlights light the area", "bit of ambient light from the entrance but not much that far down in the cave"; was 6)

static var on := false
static var _o := Vector3.ZERO  # the gate's point on its floor (world)
static var _out := Vector2.ZERO
static var _side := Vector2.ZERO
static var _face := 40.0
static var _cv := {}
static var pillars: Array = []

var _k := 0.0
var _m: Node = null


## HiveSite, building the drift mouth: the gate at o (its floor), out (the way the mouth faces, flat), its face and its cavern block.
## THE SHAPE is the trunk kit's, raycast off its meshes (tools/blender/drift_cavern_kit.py): data/drift_cavern_kit.json (the
## grid's frame, where the cavern opens out and closes, the pillars) and data/drift_cavern_grid.bin (floor, roof per cell).
const KIT_META := "res://data/drift_cavern_kit.json"
const KIT_GRID := "res://data/drift_cavern_grid.bin"
const STEP := 7.0  # m: a floor this far over the feet is still underfoot (the kit's floor is rough); more is wall
const NO := -1.0e8
static var _g := PackedFloat32Array()  # floor, roof (model y: over the gate's floor) per cell, bk rows of nlat
static var _gs := 4.0
static var _lat0 := -320.0
static var _nbk := 0
static var _nlat := 0
static var _meta := {}
static var _row_half := PackedFloat32Array()  # per bk row: how far across it's open (either side, the most)
static var _row_crown := PackedFloat32Array()  # per bk row: the most room floor to roof
static var _row_floor := PackedFloat32Array()  # per bk row: the floor at its middle (model y)


static func setup_at(o: Vector3, out: Vector2, face: float, cv: Dictionary, _pil: Array = []) -> void:
	_o = o
	_out = out.normalized()
	_side = Vector2(_out.y, -_out.x)  # (the meshes' +x: hive_site's mi_yaw turns the model's +z to out, its +x to this)
	_face = face
	_cv = cv
	_meta = Mods.read_json(KIT_META) if FileAccess.file_exists(KIT_META) else {}
	if _meta.is_empty() or not FileAccess.file_exists(KIT_GRID):
		push_warning("DriftCavern: no kit shape (run tools/blender/drift_cavern_kit.py)")
		on = false
		return
	_g = FileAccess.get_file_as_bytes(KIT_GRID).to_float32_array()
	_gs = float(_meta["grid"])
	_lat0 = float(_meta["lat0"])
	_nbk = int(_meta["nbk"])
	_nlat = int(_meta["nlat"])
	_row_half.resize(_nbk)
	_row_crown.resize(_nbk)
	_row_floor.resize(_nbk)
	for ib in _nbk:
		var h := 0.0
		var c := 0.0
		var mid := (ib * _nlat + _nlat / 2) * 2
		var f0: float = _g[mid] if _g[mid] > NO else NO
		for il in _nlat:
			var k := (ib * _nlat + il) * 2
			if _g[k] <= NO:
				continue
			if f0 <= NO:
				f0 = _g[k]
			h = maxf(h, absf(_lat0 + il * _gs))
			c = maxf(c, _g[k + 1] - _g[k])
		_row_half[ib] = h
		_row_crown[ib] = c
		_row_floor[ib] = f0 if f0 > NO else (_row_floor[ib - 1] if ib > 0 else 0.0)
	pillars = []
	for p in _meta.get("pillars", []):
		var w := _world(float(p[0]), float(p[1]))
		var c := cell(float(p[0]), float(p[1]))
		pillars.append({"at": Vector3(w.x, _o.y + c.x, w.y), "r": float(p[2]), "top": _o.y + float(p[3])})
	on = true


func _exit_tree() -> void:
	if _terrain_hid and _m != null and "terrain_view" in _m and _m.terrain_view != null:
		_m.terrain_view.visible = true
	on = false
	pillars = []
	_restore()


# --- the shape -------------------------------------------------------------------------------------------------------
static func _t1() -> float:  # (where the tunnel opens into the cavern, m behind the face)
	return float(_meta.get("t1", 0.0))


static func _end() -> float:  # (where the cavern closes to the way down)
	return float(_meta.get("end", 0.0))


static func back() -> float:  # (the throat's black, the far end)
	return float(_meta.get("back", 0.0))


static func _row(bk: float) -> int:
	return clampi(int(round(bk / _gs)), 0, maxi(_nbk - 1, 0))


## The floor and roof (model y) at (bk, lat): bilinear where the four cells round it are all open, the nearest open one else;
## (NO, NO): rock.
## THE LINING (the face to LINING m in, the drift's own arch: tools/blender/hive_drift.py's LINE_OPEN, ARCH x S): drawn with a
## flat floor under a pointed arch, but the grid there is the trunk kit's port carried out to the face, its floor rising up the
## sides (10 m at 40 m out, 20 m at 48) and its roof 20 m over the arch's crown. A TSF walking in by a wall was lifted onto a
## step that isn't there (one running in over 40 m/s: COLLISION), and one flying low over the crown was pulled down onto it
## (a player's report on 0.7.8). In the lining: the floor never over the gate's own, the roof never over the drawn arch.
const LINING := 16.0
const ARCH := [Vector2(-51.0, 0.0), Vector2(-53.55, 18.7), Vector2(-47.6, 39.1), Vector2(-32.3, 54.4), Vector2(-10.2, 62.9),
	Vector2(8.5, 62.05), Vector2(28.9, 52.7), Vector2(45.05, 35.7), Vector2(51.85, 15.3), Vector2(50.15, 0.0)]
static func cell(bk: float, lat: float) -> Vector2:
	var c := _cell(bk, lat)
	if bk < LINING and c.x > NO and not _old:
		c.x = minf(c.x, 0.0)
		c.y = minf(c.y, _arch_top(lat))
	return c


## The drawn arch's inside at lat (model y over the gate's floor: its highest crossing); INF out past its sides.
static func _arch_top(lat: float) -> float:
	var best := -INF
	for i in ARCH.size() - 1:
		var a: Vector2 = ARCH[i]
		var b: Vector2 = ARCH[i + 1]
		if a.x != b.x and lat >= minf(a.x, b.x) and lat <= maxf(a.x, b.x):
			best = maxf(best, lerpf(a.y, b.y, (lat - a.x) / (b.x - a.x)))
	return best if best > -INF else INF


static func _cell(bk: float, lat: float) -> Vector2:
	if _nbk < 2:
		return Vector2(NO, NO)
	var fb := clampf(bk / _gs, 0.0, _nbk - 1.001)
	var fl := (lat - _lat0) / _gs
	if fl < 0.0 or fl > _nlat - 1.001:
		return Vector2(NO, NO)
	var ib := int(fb)
	var il := int(fl)
	var tb := fb - ib
	var tl := fl - il
	var k00 := (ib * _nlat + il) * 2
	var k01 := k00 + 2
	var k10 := k00 + _nlat * 2
	var k11 := k10 + 2
	if _g[k00] > NO and _g[k01] > NO and _g[k10] > NO and _g[k11] > NO:
		var f := lerpf(lerpf(_g[k00], _g[k01], tl), lerpf(_g[k10], _g[k11], tl), tb)
		var r := lerpf(lerpf(_g[k00 + 1], _g[k01 + 1], tl), lerpf(_g[k10 + 1], _g[k11 + 1], tl), tb)
		return Vector2(f, r)
	var k0: int = (k11 if tl > 0.5 else k10) if tb > 0.5 else (k01 if tl > 0.5 else k00)
	if _g[k0] <= NO:
		return Vector2(NO, NO)
	return Vector2(_g[k0], _g[k0 + 1])


## OUT ON THE LAND OVER IT (a player's report on 0.7.8, HIVE BEACH: "the pit/hole collision model ... blocks TSFs and causes them
## to crash for no apparent reason"): the hill over the drift's first ~170 m is as little as 5 m over the tunnel's roof, and in the
## notch behind the face the bore stands out of the ground. The 15 m over the roof every question here allows (a look ahead down a
## falling ramp, inside the rock) took in a TSF walking or flying low over that open hill: pushed down 6 m a tick or sideways onto
## the tunnel's line, its ground the tunnel's floor under the hill. Feet (world y) at or over the land's surface and over `top`
## (world y, the roof there): out on the hill, nothing of the cavern's. Still under the land (a look ahead, a body in a wall): as before.
const LAND_TOL := 1.0  # m: feet this near the land's surface (the heightmap) count as on it
static var _old := "--drift-collide=old" in OS.get_cmdline_user_args()  # (tests: as it was, tools/pit_collision_check.gd's before)
static func _on_land(x: float, z: float, y: float, top: float) -> bool:
	return not _old and y > top and y >= Terrain.height(x, z) - LAND_TOL


static func half_at(bk: float) -> float:
	return _row_half[_row(bk)] if _nbk > 0 else 0.0


static func crown_at(bk: float) -> float:
	return _row_crown[_row(bk)] if _nbk > 0 else 0.0


## The floor down the middle (model y, over the gate's floor): 0 in front of the face.
static func floor_rel(bk: float) -> float:
	if bk <= 0.0 or _nbk == 0:
		return 0.0
	return _row_floor[_row(bk)]


## The roof over the middle's floor at lat across (0 where it's rock).
static func ceil_rel(bk: float, lat: float) -> float:
	var c := cell(bk, lat)
	return c.y - floor_rel(bk) if c.x > NO else 0.0


static func _frame(x: float, z: float) -> Vector2:
	var d := Vector2(x - _o.x, z - _o.z)
	return Vector2(-_face - d.dot(_out), d.dot(_side))


static func _world(bk: float, lat: float) -> Vector2:
	return Vector2(_o.x, _o.z) + _out * (-_face - bk) + _side * lat


# --- the game's questions ---------------------------------------------------------------------------------------------
## The floor under feet at y (INF: whatever height, placing a body or looking ahead) inside it, world y; else -INF.
static func floor_at(x: float, z: float, y := INF) -> float:
	if not on:
		return -INF
	var f := _frame(x, z)
	if f.x < 2.0 or f.x > back():
		return -INF
	var c := cell(f.x, f.y)
	if c.x <= NO:
		return -INF
	if y != INF and (y > _o.y + c.y + 15.0 or y < _o.y + c.x - 40.0 or _on_land(x, z, y, _o.y + c.y)):
		return -INF  # (up in the land over it, out on the hill over it, or nowhere near)
	return _o.y + c.x


static func ceil_at(x: float, z: float) -> float:
	if not on:
		return -INF
	var f := _frame(x, z)
	if f.x < 0.0 or f.x > back():
		return -INF
	var c := cell(f.x, f.y)
	return _o.y + c.y if c.x > NO else -INF


static func inside(p: Vector3) -> bool:
	return floor_at(p.x, p.z, p.y) > -INF and p.y < ceil_at(p.x, p.z) + 2.0


## Open for a body with its feet at fy (model y), this tall, at (bk, lat): the floor not over its knees, the roof not below its head.
static func _open(bk: float, lat: float, fy: float, height: float) -> bool:
	var c := cell(bk, lat)
	return c.x > NO and c.x < fy + maxf(STEP, height * 0.9) and c.y > fy + height * 0.6  # (a rock pile lower than the body is climbed: the feet follow the floor; only the walls' rise stops it)


## The push out of its walls, its far end and its roof for a body (feet at p, this radius and tall); ZERO when clear or not in it.
## Round it at its radius, eight ways: the shut ones against the open ones give the way out; a push of a few metres a tick.
static func collide(p: Vector3, radius: float, height: float) -> Vector3:
	if not on:
		return Vector3.ZERO
	var f := _frame(p.x, p.z)
	if f.x < 0.0 or f.x > back() + radius:
		return Vector3.ZERO
	var fy := p.y - _o.y
	var c0 := cell(clampf(f.x, 0.0, back()), f.y)
	if c0.x <= NO:
		# (out in the rock: only if it's down at the cavern's level, back toward the middle; up in the land it's nothing to us)
		var rf := floor_rel(f.x)
		if fy > rf + crown_at(f.x) + 15.0 or fy < rf - 40.0 or absf(f.y) > half_at(f.x) + 60.0:
			return Vector3.ZERO
		var lr := f.y  # (the roof nearest it, in toward the middle)
		while absf(lr) > 0.0 and cell(f.x, lr).x <= NO:
			lr -= signf(lr) * minf(absf(lr), _gs)
		var c1 := cell(f.x, lr)
		if _on_land(p.x, p.z, p.y, _o.y + (c1.y if c1.x > NO else rf + crown_at(f.x))) or (absf(f.y) > half_at(f.x) + radius + 2.0 and _on_land(p.x, p.z, p.y, -INF)):
			return Vector3.ZERO  # (out on the hill over it, or on the land beside the bore: the notch's open floor)
		var w0 := _side * (-signf(f.y) * minf(absf(f.y), maxf(radius, 3.0)))
		return Vector3(w0.x, 0.0, w0.y)
	if fy > c0.y + 15.0 or fy < c0.x - 40.0 or _on_land(p.x, p.z, p.y, _o.y + c0.y):
		return Vector3.ZERO
	var push := Vector2.ZERO
	var climb := 0.0
	var duck := 0.0
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2(cos(a), sin(a))
		if f.x + d.x * radius > back():
			push -= d
			continue
		var c := cell(f.x + d.x * radius, f.y + d.y * radius)
		if c.x > NO and c.y - c.x > height * 1.05:
			# (room there for the body, only higher or lower than it is now: the kit's rough floor rising, a rock pile, a ramp's
			# roof coming down ahead: climbed onto or ducked under, never a wall)
			if c.x > fy + STEP:
				climb = maxf(climb, c.x - fy)
			elif c.y < fy + height + 2.0:
				duck = maxf(duck, fy + height + 2.0 - c.y)
			continue
		if not _open(f.x + d.x * radius, f.y + d.y * radius, fy, height):
			push -= d
	if push.length() < 0.01 and climb > 0.0:
		return Vector3(0.0, minf(climb, 6.0), 0.0)  # (up onto it a few metres a tick)
	if push.length() < 0.01 and duck > 0.0:
		return Vector3(0.0, -minf(duck, 6.0), 0.0)  # (down under it: the roof's push, as any)
	if push.length() > 0.01:
		push = push.normalized() * minf(radius * 0.5, 3.0)
		var w := -_out * push.x + _side * push.y
		return Vector3(w.x, 0.0, w.y)
	var head := p.y + height
	var roof := _o.y + c0.y
	if head > roof:
		return Vector3(0.0, roof - head, 0.0)
	return Vector3.ZERO


# --- the way through it, for the AI (the Developer 2026-11-13: "make sure allied TSFs etc can navigate inside it properly") ----
## The next point to make for from `from` to `to` when rock is between them (one in it and one out: by the mouth; the tunnel
## and the far side of the flare; a pillar on the line): the point to fly to, world, its y a safe height there; INF: go straight.
static func guide(from: Vector3, to: Vector3) -> Vector3:
	if not on:
		return Vector3.INF
	var ia := inside(from)
	var ib := inside(to)
	if not ia and not ib:
		return Vector3.INF
	var a := _frame(from.x, from.z)
	var b := _frame(to.x, to.z)
	var tw := half_at(_t1() - 40.0)  # (the tunnel's half width, just short of where it opens out)
	if ib and not ia:
		# in: out in front of the face first (from beside or over the hill), then down the tunnel's line
		var lined := absf(a.y) < tw - 10.0 if a.x > -20.0 else absf(a.y) < 40.0 + (-a.x) * 0.7  # (in front of the mouth, or in its throat)
		if not lined or (a.x > 2.0 and from.y > _o.y + floor_rel(a.x) + crown_at(a.x) + 10.0):  # (beside it, or up on the land over it)
			return _wp(-220.0, 0.0, 25.0)  # (beside or up over the hill: out in front of the face first)
		return _via(from, _wp(minf(b.x, 60.0), 0.0, 18.0))
	if ia and not ib:
		# out: back round the flare into the tunnel's line, then out of the mouth
		if a.x > _t1() - 20.0 and absf(a.y) > tw - 12.0:
			return _via(from, _wp(_t1() - 40.0, 0.0, 20.0))
		return _via(from, _wp(-160.0, 0.0, 25.0))
	# both in it: round the corner where the tunnel opens out (the flare's wall between them)
	var a_t := a.x < _t1() + 30.0
	var b_t := b.x < _t1() + 30.0
	if a_t != b_t:
		var c := a if not a_t else b  # (the one out in the cavern)
		if absf(c.y) > tw - 12.0:
			return _via(from, _wp(_t1() + (60.0 if a_t else -10.0), 0.0, 20.0))
	return pillar_wp(from, to)


## A pillar on the line from -> to (flat): the point beside it to make for (its side nearer the line); INF: the line is clear.
static func pillar_wp(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector2(to.x - from.x, to.z - from.z)
	var ln := d.length()
	if ln < 1.0:
		return Vector3.INF
	d /= ln
	var best := INF
	var out := Vector3.INF
	for p in pillars:
		var at: Vector3 = p["at"]
		var r := float(p["r"]) * 1.6 + 14.0  # (its buttressed foot, and a machine's own width)
		var rel := Vector2(at.x - from.x, at.z - from.z)
		var along := rel.dot(d)
		if along < 0.0 or along > ln or along > best:
			continue
		var off := rel.x * d.y - rel.y * d.x  # (signed: which side of the line its centre is)
		if absf(off) > r:
			continue
		best = along
		var side := Vector2(d.y, -d.x) * (-signf(off) if off != 0.0 else 1.0)
		var w := Vector2(at.x, at.z) + side * (r + 25.0) - d * 10.0
		var fw := _frame(w.x, w.y)
		if cell(fw.x, fw.y).x <= NO:  # (that side's in the wall: round the other)
			w = Vector2(at.x, at.z) - side * (r + 25.0) - d * 10.0
		var bk := _frame(w.x, w.y).x
		out = Vector3(w.x, _o.y + floor_rel(clampf(bk, 0.0, back())) + 20.0, w.y)
	return out


## wp, or the way round a pillar on the line to it first.
static func _via(from: Vector3, wp: Vector3) -> Vector3:
	var pw := pillar_wp(from, wp)
	return pw if pw != Vector3.INF else wp


static func _wp(bk: float, lat: float, up: float) -> Vector3:
	var w := _world(bk, lat)
	return Vector3(w.x, _o.y + floor_rel(clampf(bk, 0.0, back())) + up, w.y)


## The highest the FEET of a body this tall may go, here and a little ahead along vel (in it, or low in front of the
## mouth flying in): under the roof with room; INF where the roof is nothing to it (out on the plain, up over the hill).
static func roof_cap(p: Vector3, vel: Vector3, body: float) -> float:
	if not on:
		return INF
	var f := _frame(p.x, p.z)
	var low_in_front := f.x < 2.0 and f.x > -260.0 and absf(f.y) < 120.0 and p.y < _o.y + crown_at(0.0) + 10.0
	if not inside(p) and not low_in_front:
		return INF
	var cap := INF
	var hv := Vector3(vel.x, 0.0, vel.z)
	for t in [0.0, 0.6, 1.4]:
		var q: Vector3 = p + hv * t
		var c := ceil_at(q.x, q.z)
		if c > -INF:
			cap = minf(cap, c - body - 4.0)
	return cap if cap == INF else maxf(cap, _o.y + floor_rel(clampf(f.x, 0.0, back())))


# --- inside it: the daylight down, a little light of its own -----------------------------------------------------------
func _ready() -> void:
	name = "DriftCavern"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cavern-off="):
			_off = a.substr(13)
	_m = get_tree().current_scene
	# cool lamps down it, no shadows (the BETA's own glow-less dark, lit just enough to read the rock): two in the tunnel,
	# then pairs along the cavern's walls, low, and one at the inner mouth; only on while the camera is inside
	var spots := [[_t1() * 0.35, 0.0, 0.55], [_t1() * 0.8, 0.0, 0.55], [_end() - 20.0, 0.0, 0.5]]
	var bk := _t1() + 90.0
	var side := 1.0
	while bk < _end() - 60.0:
		spots.append([bk, side * half_at(bk) * 0.62, 0.32])
		bk += 130.0
		side = -side
	for s in spots:
		var b := float(s[0])
		var w := _world(b, float(s[1]))
		var l := OmniLight3D.new()
		l.light_color = Color(0.74, 0.8, 0.9)
		l.light_energy = LAMP_E
		l.set_meta("lamp", true)
		l.light_indirect_energy = 0.0
		l.omni_range = 300.0
		l.omni_attenuation = 0.5  # (Godot's falloff is distance^-attenuation: a broad wash across a cavern this size)
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		var at := Vector3(w.x, _o.y + floor_rel(b) + crown_at(b) * float(s[2]), w.y)
		l.set_meta("world", at)
		l.global_position = Game.to_render(at)
	# THE DAYLIGHT SPILLING IN (the Developer 2026-11-13: "have some ambient light spilling through the tunnel that leads to
	# outside"): a broad grey-daylight beam in from the mouth down the tunnel's line, and a soft fill fading down the tunnel
	var sp := SpotLight3D.new()
	sp.light_color = Color(0.86, 0.86, 0.84)
	sp.light_energy = 9.0
	sp.light_indirect_energy = 0.0
	sp.spot_range = 560.0
	sp.spot_angle = 30.0
	sp.spot_attenuation = 0.3
	sp.shadow_enabled = false
	sp.visible = false
	sp.set_meta("day", 9.0)
	add_child(sp)
	var m0 := _world(-30.0, 0.0)
	var m1 := _world(_t1(), 0.0)
	var a0 := Vector3(m0.x, _o.y + crown_at(0.0) * 0.8, m0.y)
	sp.set_meta("world", a0)
	sp.set_meta("aim", Vector3(m1.x, _o.y + floor_rel(_t1()) + 8.0, m1.y))
	for f in [[30.0, 5.0], [140.0, 3.0], [250.0, 1.5]]:
		var w := _world(float(f[0]), 0.0)
		var l := OmniLight3D.new()
		l.light_color = Color(0.82, 0.83, 0.82)
		l.light_energy = float(f[1])
		l.light_indirect_energy = 0.0
		l.omni_range = 170.0
		l.omni_attenuation = 0.5
		l.shadow_enabled = false
		l.visible = false
		l.set_meta("day", float(f[1]))
		add_child(l)
		l.set_meta("world", Vector3(w.x, _o.y + floor_rel(float(f[0])) + crown_at(float(f[0])) * 0.5, w.y))
	# the inner mouth's cold breath: the faintest near-grey light up out of the dark the tunnels go down into
	var g := OmniLight3D.new()
	g.light_color = Color(0.64, 0.71, 0.69)
	g.light_energy = 1.2  # (was 3.5: the dark's own now)
	g.light_indirect_energy = 0.0
	g.omni_range = 220.0
	g.omni_attenuation = 0.6
	g.shadow_enabled = false
	g.visible = false
	add_child(g)
	var gw := _world(_end() + 60.0, 0.0)
	g.set_meta("world", Vector3(gw.x, _o.y + floor_rel(_end()) + 25.0, gw.y))
	_haze()
	_motes()
	# THE TSF'S LAMPS (as in the Hive's tunnels, HiveTunnels._lamp / _fill): a spotlight out from the cockpit along the view, and
	# a small fill round the machine; on while the camera's in here (the cavern's own light near nothing deep in)
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(0.92, 0.94, 1.0)
	_lamp.light_energy = 21.0
	_lamp.spot_range = 380.0
	_lamp.spot_angle = 34.0
	_lamp.spot_attenuation = 0.75
	_lamp.shadow_enabled = false
	_lamp.light_indirect_energy = 0.0
	_lamp.visible = false
	add_child(_lamp)
	_fill = OmniLight3D.new()
	_fill.light_color = Color(0.85, 0.88, 0.95)
	_fill.light_energy = 1.6
	_fill.omni_range = 70.0
	_fill.omni_attenuation = 1.4
	_fill.light_indirect_energy = 0.0
	_fill.visible = false
	add_child(_fill)


## The ground haze: dark sheets a few metres over the floor down the cavern's length (shaders/cavern_haze.gdshader), lying
## with the floor's fall. Only drawn while the camera's in it.
func _haze() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cavern_haze.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(half_at((_t1() + _end()) * 0.5) * 1.8, 150.0)
	var yaw := atan2(_out.x, _out.y)
	var bk := _t1() + 60.0
	var i := 0
	while bk < _end() - 40.0:
		for up in [5.0, 13.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = pm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			var slope := (floor_rel(bk - 20.0) - floor_rel(bk + 20.0)) / 40.0  # (how fast the floor rises toward the mouth)
			mi.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -atan(slope))
			var w := _world(bk, 25.0 * sin(i * 1.7))
			mi.set_meta("world", Vector3(w.x, _o.y + floor_rel(bk) + up, w.y))
			mi.set_meta("haze", true)
			add_child(mi)
			i += 1
		bk += 120.0


## Dust motes hanging round the camera while it's in here: a drift of tiny pale flecks, barely moving.
var _mote: GPUParticles3D
var _lamp: SpotLight3D
var _fill: OmniLight3D
func _motes() -> void:
	_mote = GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(70.0, 30.0, 70.0)
	pm.direction = Vector3(0.3, -0.2, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0.0, -0.04, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	_mote.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var m := StandardMaterial3D.new()
	var dot := GradientTexture2D.new()  # (a soft round fleck, not a square)
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = gr
	dot.width = 32
	dot.height = 32
	m.albedo_texture = dot
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.5, 0.51, 0.5, 0.22)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 70.0
	m.distance_fade_max_distance = 4.0
	q.material = m
	_mote.draw_pass_1 = q
	_mote.amount = 320
	_mote.lifetime = 12.0
	_mote.preprocess = 12.0
	_mote.local_coords = false
	_mote.visibility_aabb = AABB(Vector3(-90, -40, -90), Vector3(180, 80, 180))
	_mote.emitting = false
	_mote.visible = false
	add_child(_mote)


## The scene's light and haze (the weather's, rewritten by it each frame): each scaled while the camera is inside, its base
## re-taken whenever something else wrote it (the cloud shade, the day cycle), so the two never fight.
const DIMS := {"sun": [0.97, "light_energy"], "amb": [0.93, "ambient_light_energy"], "fog_d": [0.5, "fog_density"],  # (deep in: near black but for the lamps; was sun 0.75, amb 0.15)
	"vfog": [0.85, "volumetric_fog_density"]}
var _shafts_hid := false
var _terrain_hid := false
const TERRAIN_OFF_BK := 250.0  # (m behind the face, down the tunnel: past here the land's never seen)
const FOG_COL_K := 0.3  # (the haze's colour this much of the daylight's: the cavern's air dark, not a grey glow)
var _base := {}
var _wrote := {}


## A debug scene's "cavern_start" ({"bk", "lat", "alt"}: data/debug_scenes.json, beachhead_cavern_fly): the player put there once
## the story has set up, hovering alt m over the floor (or the gate's floor in front of the face), facing into the hill.
var _start_done := false
var _start_t := 0.0
func _debug_start(dt: float) -> void:
	_start_t += dt
	if _start_done or _start_t < 0.6 or DebugScenes.current == "" or _m == null or not ("player" in _m) or _m.player == null:
		return
	_start_done = true
	var st: Dictionary = DebugScenes.preset(DebugScenes.current).get("cavern_start", {})
	if st.is_empty():
		return
	var bk := float(st.get("bk", -160.0))
	var w := _world(bk, float(st.get("lat", 0.0)))
	var alt := float(st.get("alt", 25.0))
	var p = _m.player
	p.pos = Vector3(w.x, _o.y + (floor_rel(bk) if bk > 0.0 else 0.0) + alt, w.y)
	p.prev_pos = p.pos
	p.vel = Vector3.ZERO
	if p.noe:
		p.set_noe(false)
	p.set_hover(true)
	p.hover_alt = alt
	p.grounded = false
	p.yaw = atan2(_out.x, _out.y)  # (facing -out: into the hill)
	p.yaw_target = p.yaw
	var over := 0
	var cells := 0
	for ib in _nbk:
		for il in _nlat:
			var q := cell(ib * _gs, _lat0 + il * _gs)
			if q.x > NO:
				var qw := _world(ib * _gs, _lat0 + il * _gs)
				cells += 1
				over += 1 if _o.y + q.x > Terrain.height(qw.x, qw.y) else 0
	LogBatch.out("DRIFT CAVERN: %d of %d floor cells over the hill's surface (at the mouth: a round there ends on the hill, a little lower)" % [over, cells])
	LogBatch.out("DEBUG SCENE: the drift's cavern, you %.0f m %s the face, %.0f m up" % [absf(bk), "in from" if bk > 0.0 else "out in front of", alt])


func _process(dt: float) -> void:
	_debug_start(dt)
	_tt_p += dt
	if _test:
		_test_tick(dt)
	for l in get_children():
		if l is Node3D and l.has_meta("world"):
			l.global_position = Game.to_render(l.get_meta("world"))  # (the floating origin moves under them)
			if l.has_meta("aim"):
				l.look_at(Game.to_render(l.get_meta("aim")))
	var cam := get_viewport().get_camera_3d()
	if cam == null or _m == null or not ("sun" in _m) or _m.sun == null or not ("env" in _m) or _m.env == null:
		return
	var cp := cam.global_position + Game.origin
	var cf := _frame(cp.x, cp.z)
	var want := smoothstep(10.0, 240.0, cf.x) if inside(cp) else 0.0  # (the daylight going as you go down the tunnel, not at the face)
	var near_mouth := inside(cp) or (cf.x > -400.0 and absf(cf.y) < 200.0 and cp.y < _o.y + crown_at(0.0) + 60.0)
	# deep in, no land drawn (the clipmap, its rings 300 m and more over the camera, draws ground down in the cavern: grey slabs
	# of terrain hanging between the pillars); near the mouth it stays, the land seen out of it
	var deep := inside(cp) and cf.x > TERRAIN_OFF_BK
	if "terrain_view" in _m and _m.terrain_view != null and deep != _terrain_hid:
		_terrain_hid = deep
		_m.terrain_view.visible = not deep
	for l in get_children():
		if l.has_meta("day"):
			l.visible = near_mouth
	if _probe:
		_probe_t -= dt
		if _probe_t <= 0.0 and not _probed and _tt_p > 8.0:
			_probed = true
			for bkp in [860.0, 900.0, 940.0]:  # (what's drawn round a spot on the floor: everything whose box takes it in)
				var w := _world(bkp, 50.0)
				var at := Game.to_render(Vector3(w.x, _o.y + floor_rel(bkp) + 8.0, w.y))
				for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
					var gi := n as GeometryInstance3D
					if gi.is_visible_in_tree() and (gi.global_transform * gi.get_aabb()).grow(6.0).has_point(at):
						LogBatch.out("CAVPROBE at bk %.0f: %s (%s)" % [bkp, gi.get_path(), gi.get_class()])
		if _probe_t <= 0.0:
			_probe_t = 2.0
			var nl := 0
			for l in get_children():
				nl += 1 if l is OmniLight3D and l.visible else 0
			LogBatch.out("CAVPROBE want %.0f k %.2f sun %.2f amb %.2f fogd %.5f lamps %d shelter %s ash %.2f amb_src %d vfog %s %.4f ssil %s shafts %s hid %s rain %.2f" % [want, _k, _m.sun.light_energy,
				_m.env.ambient_light_energy, _m.env.fog_density, nl, _m.weather.sheltered if "weather" in _m else "?", _m.weather.ash if "weather" in _m else -1.0, _m.env.ambient_light_source, _m.env.volumetric_fog_enabled, _m.env.volumetric_fog_density, _m.env.ssil_enabled, _m.weather.shafts.visible if _m.weather.shafts != null else null, _shafts_hid, _m.weather.rain])
	if want == 0.0 and _k == 0.0:
		_base.clear()
		if _shafts_hid and _m.get("weather") != null and _m.weather.shafts != null:
			_shafts_hid = false
			_m.weather.shafts.visible = true
		return
	_k = move_toward(_k, want, dt * DIM_RATE)
	for l in get_children():
		if l is OmniLight3D and not l.has_meta("day"):
			l.visible = _k > 0.0  # (only lit from inside: no light through the rock onto the hill over it)
			if l.has_meta("lamp"):
				l.light_energy = LAMP_E * _k
		elif l.has_meta("haze"):
			l.visible = _k > 0.0 and not _nohaze
	for l in get_children():  # (tests: --cavern-off=lamp / day / glow, the one kind of light off)
		if l is Light3D and _off != "" and ((_off == "lamp" and l.has_meta("lamp")) or (_off == "day" and l.has_meta("day")) 				or (_off == "glow" and not l.has_meta("lamp") and not l.has_meta("day"))):
			l.visible = false
	if _off in ["terrain", "rocks", "wrecks", "other"] and _tt_p > 2.0:  # (tests: whole groups hidden, finding what's drawn where)
		var site := get_parent()
		for c in site.get_children():
			var nm := String(c.name)
			if (_off == "rocks" and nm == "HiveRocks") or (_off == "wrecks" and nm.begins_with("Wrecks")) 					or (_off == "other" and c != self and not nm.begins_with("Cavern") and not nm.begins_with("Gate") and c is Node3D):
				c.visible = false
		if _off == "terrain" and "terrain_view" in _m and _m.terrain_view != null:
			_m.terrain_view.visible = false
	if _lamp != null:
		_lamp.visible = _k > 0.05
		_fill.visible = _k > 0.05
		if _lamp.visible:
			Weapons.TsfOs.dim([_lamp, _fill])  # (LIGHTS OFF at the TSF OS)
			var cb := cam.global_transform.basis
			_lamp.global_transform = Transform3D(cb, cam.global_position + cb.y * 2.5 + cb.z * 1.0)
			var pl = _m.get("player")
			if pl != null:
				_fill.global_position = Game.to_render(pl.pos + Vector3(0, 10.0, 0))
	if _mote != null:
		_mote.emitting = _k > 0.3
		_mote.visible = _k > 0.0
		_mote.global_position = cam.global_position
	# no sunbeams through the clouds down here (Weather's light shafts follow the camera)
	var wx = _m.get("weather")
	if wx != null and wx.shafts != null:
		if _k > 0.3:
			if wx.shafts.visible:
				_shafts_hid = true
				wx.shafts.visible = false
		elif _shafts_hid:
			_shafts_hid = false
			wx.shafts.visible = true
	for key in DIMS:
		var obj: Object = _m.sun if key == "sun" else _m.env
		var prop: String = DIMS[key][1]
		var now: float = obj.get(prop)
		if not _base.has(key) or not is_equal_approx(now, float(_wrote.get(key, -1.0))):
			_base[key] = now
		var v := float(_base[key]) * (1.0 - float(DIMS[key][0]) * _k)
		obj.set(prop, v)
		_wrote[key] = v
	var fc: Color = _m.env.fog_light_color
	if not _base.has("fog_c") or not fc.is_equal_approx(_wrote.get("fog_c", Color(-1, -1, -1)) as Color):
		_base["fog_c"] = fc
	var c2 := (_base["fog_c"] as Color).lerp((_base["fog_c"] as Color) * FOG_COL_K, _k)
	c2.a = 1.0
	_m.env.fog_light_color = c2
	_wrote["fog_c"] = c2
	if _k == 0.0:
		_restore()


func _restore() -> void:
	if _m == null or _base.is_empty():
		return
	for key in DIMS:
		if _base.has(key):
			var obj: Object = _m.sun if key == "sun" else _m.env
			if obj != null:
				obj.set(DIMS[key][1], float(_base[key]))
	if _base.has("fog_c") and _m.env != null:
		_m.env.fog_light_color = _base["fog_c"]
	_base.clear()
	_wrote.clear()


# --- TEST: --cavern-test (the Developer 2026-11-13: "make sure allied TSFs etc can navigate inside it properly") ----------
## With the drift mouth taken (debug scene beachhead_cavern): at 3 s every wingman is posted deep in the cavern (380 m in from
## where the tunnel opens out, spread across it: in by the mouth and the tunnel, round the flare and the pillars); at TEST_OUT s posted back out
## in front of the face. Every 2 s a CAVERNTEST line each (where it is in the cavern's frame, its feet over the floor and its
## head under the roof, the time it spent steered round the rock); the end: how many got in, how many got out, the worst
## roof and wall overlap. CAVERNTEST PASS / FAIL, then quits.
const TEST_OUT := 40.0
const TEST_END := 66.0
var _test := "--cavern-test" in OS.get_cmdline_user_args()
var _probe := "--cavern-probe" in OS.get_cmdline_user_args()
var _off := ""
var _nohaze := "--cavern-nohaze" in OS.get_cmdline_user_args()  # (tests: the ground haze off)
var _probe_t := 0.0
var _probed := false
var _tt_p := 0.0
var _tt := 0.0
var _tlog := 0.0
var _phase := 0
var _in_n := 0
var _out_n := 0
var _worst_roof := 0.0
var _worst_wall := 0.0


func _test_wing() -> Array:
	var out_w := []
	var lead := -1
	if _m != null and "story" in _m and _m.story != null and _m.story.radio != null:
		lead = int(_m.story.radio.leader_slot)  # (the story's flight lead is the story's: its plan puts her down at her post)
	for w in Game.wing:
		if w is Wingman and w.alive and w.slot != lead:
			out_w.append(w)
	return out_w


func _test_tick(dt: float) -> void:
	_tt += dt
	var wing := _test_wing()
	if _phase in [1, 2]:
		for i in wing.size():  # (held: the story's own posts would move them on)
			wing[i].story_post = _wp(_t1() + 380.0, -150.0 + 50.0 * i, 0.0) if _phase == 1 else _wp(-320.0, -90.0 + 60.0 * i, 0.0)
	if _phase == 0 and _tt >= 3.0:
		_phase = 1
		for i in wing.size():
			wing[i].story_post = _wp(_t1() + 380.0, -150.0 + 50.0 * i, 0.0)
		LogBatch.out("CAVERNTEST in: %d wingmen posted 380 m into the cavern" % wing.size())
	elif _phase == 1 and _tt >= TEST_OUT:
		_phase = 2
		for w in wing:
			_in_n += 1 if inside(w.pos) and _frame(w.pos.x, w.pos.z).x > _t1() else 0
		for i in wing.size():
			wing[i].story_post = _wp(-320.0, -90.0 + 60.0 * i, 0.0)
		LogBatch.out("CAVERNTEST out: %d of %d were in the cavern; posted back out" % [_in_n, wing.size()])
	elif _phase == 2 and _tt >= TEST_END:
		_phase = 3
		for w in wing:
			_out_n += 1 if _frame(w.pos.x, w.pos.z).x < -40.0 else 0
		var ok := _in_n == wing.size() and _out_n == wing.size() and _worst_roof < 3.0 and _worst_wall < 6.0
		LogBatch.out("CAVERNTEST %s: in %d/%d, out %d/%d, worst roof overlap %.1f m, worst wall overlap %.1f m" % [
			"PASS" if ok else "FAIL", _in_n, wing.size(), _out_n, wing.size(), _worst_roof, _worst_wall])
		get_tree().quit()
	for w in wing:
		var f := _frame(w.pos.x, w.pos.z)
		if f.x > 2.0 and f.x < back() and absf(f.y) < half_at(f.x) + 30.0 and w.pos.y < _o.y + floor_rel(f.x) + crown_at(f.x):
			# (the shape's own: how far its feet are into rock across (the nearest open cell toward the middle), its head into the roof)
			var c := cell(f.x, f.y)
			if c.x <= NO:
				var d := 0.0
				while d < 60.0 and cell(f.x, f.y - signf(f.y) * d).x <= NO:
					d += 2.0
				_worst_wall = maxf(_worst_wall, d)
			else:
				var top := float(w.pos.y) + LaserNet.body_top(w.model.stance)
				_worst_roof = maxf(_worst_roof, top - (_o.y + c.y))
	_tlog -= dt
	if _tlog <= 0.0 and _phase > 0:
		_tlog = 2.0
		for w in wing:
			var f := _frame(w.pos.x, w.pos.z)
			var fl := floor_at(w.pos.x, w.pos.z, w.pos.y)
			var c := ceil_at(w.pos.x, w.pos.z)
			LogBatch.out("CAVERNTEST %.0f %s bk %.0f lat %.0f %s agl %.0f roof gap %s steered %.1f s v %.0f" % [_tt, w.callsign, f.x, f.y,
				"IN" if inside(w.pos) else "out", w.pos.y - (fl if fl > -INF else Terrain.height(w.pos.x, w.pos.z)),
				("%.0f" % (c - w.pos.y - LaserNet.body_top(w.model.stance))) if c > -INF and inside(w.pos) else "-", w.cav_steer_s,
				Vector2(w.vel.x, w.vel.z).length()])
