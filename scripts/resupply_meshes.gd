extends RefCounted
## Low-poly meshes for the resupply modules (scripts/resupply.gd), in the game's PS2-era style:
## flat-shaded faces with vertex colours, built once, cheap. (The convoy's trucks are Allies
## vehicles: scripts/ally_meshes.gd "supply_frame" / "supply_ammo" / "supply_fuel".)
##
## frame_base(bays)   the reloading frame's static steel: a column at each bay edge, the top beam
##                    over every bay, the deck plates and the stand marks (one mesh)
## frame_arm()        one swing arm (pivot at its root, reaching along +X), its cradle at the tip
## frame_mag()        a TSF rifle magazine on the arm's cradle (36 mm, 500 rounds: a 2 m box)
## frame_boom()       the propellant boom: a hose hanging from the beam, 1 m long (scaled in Y)
## (No class_name: preload it.)

const STEEL := Color(0.3, 0.31, 0.3)
const STEEL_DK := Color(0.17, 0.18, 0.18)
const YELLOW := Color(0.78, 0.6, 0.12)
const BLACK := Color(0.08, 0.08, 0.08)
const OLIVE := Color(0.31, 0.34, 0.21)
const DECK := Color(0.24, 0.24, 0.23)
const RED := Color(0.55, 0.1, 0.08)
const CANVAS := Color(0.74, 0.7, 0.55)
const CHUTE_A := Color(0.62, 0.55, 0.32)
const CHUTE_B := Color(0.42, 0.45, 0.27)
const HOSE := Color(0.1, 0.1, 0.1)

## The frame's layout (metres): bays side by side along X, each BAY_W wide; the TSF stands at
## the bay's centre, facing -Z (out of the frame), the arms' pivots ARM_H up the columns.
const BAY_W := 17.0
const COL_H := 24.0
const ARM_H := 11.5
const ARM_L := 6.4
const BEAM_Z := 2.0  # the beam and the columns stand this far behind the stand mark


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.set_color(col)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	var h := s * 0.5
	var p := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	for i in 8:
		p[i] = xf * (c + p[i])
	var top := col.lightened(0.08)
	var side := col.darkened(0.12)
	_quad(st, p[3], p[2], p[1], p[0], side)  # -z
	_quad(st, p[4], p[5], p[6], p[7], side)  # +z
	_quad(st, p[0], p[1], p[5], p[4], col.darkened(0.3))  # bottom
	_quad(st, p[7], p[6], p[2], p[3], top)  # top
	_quad(st, p[1], p[2], p[6], p[5], col)  # +x
	_quad(st, p[4], p[7], p[3], p[0], col)  # -x


static func _cyl(st: SurfaceTool, a: Vector3, b: Vector3, r: float, n: int, col: Color, caps := true) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.95 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var o0 := (u * cos(a0) + v * sin(a0)) * r
		var o1 := (u * cos(a1) + v * sin(a1)) * r
		_quad(st, a + o0, a + o1, b + o1, b + o0, col if i % 2 == 0 else col.darkened(0.06))
		if caps:
			st.set_normal(-ax)
			st.set_color(col.darkened(0.2))
			st.add_vertex(a)
			st.add_vertex(a + o1)
			st.add_vertex(a + o0)
			st.set_normal(ax)
			st.set_color(col.lightened(0.05))
			st.add_vertex(b)
			st.add_vertex(b + o0)
			st.add_vertex(b + o1)


## A lattice column: four corner posts and cross-braces every few metres (cheap: boxes).
static func _lattice(st: SurfaceTool, base: Vector3, h: float, w: float) -> void:
	var hw := w * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, base + Vector3(sx * hw, h * 0.5, sz * hw), Vector3(0.32, h, 0.32), STEEL)
	var y := 2.5
	var k := 0
	while y < h - 1.0:
		var c := base + Vector3(0, y, 0)
		_box(st, c + Vector3(0, 0, -hw), Vector3(w, 0.22, 0.22), STEEL_DK)
		_box(st, c + Vector3(0, 0, hw), Vector3(w, 0.22, 0.22), STEEL_DK)
		_box(st, c + Vector3(-hw, 0, 0), Vector3(0.22, 0.22, w), STEEL_DK)
		_box(st, c + Vector3(hw, 0, 0), Vector3(0.22, 0.22, w), STEEL_DK)
		# a diagonal brace on the inner face (alternating)
		var d0 := c + Vector3(-hw, -1.2, -hw)
		var d1 := c + Vector3(-hw, 1.2, hw)
		if k % 2 == 1:
			d0 = c + Vector3(-hw, -1.2, hw)
			d1 = c + Vector3(-hw, 1.2, -hw)
		var mid := (d0 + d1) * 0.5
		var dir := (d1 - d0)
		var bas := Basis.looking_at(dir.normalized(), Vector3.RIGHT if absf(dir.normalized().y) > 0.9 else Vector3.UP)
		_box(st, Vector3.ZERO, Vector3(0.16, 0.16, dir.length()), STEEL_DK, Transform3D(bas, mid))
		y += 3.2
		k += 1
	# the hazard band at the foot (yellow and black)
	for i in 4:
		_box(st, base + Vector3(0, 0.3 + i * 0.6, 0), Vector3(w + 0.1, 0.3, w + 0.1), YELLOW if i % 2 == 0 else BLACK)


## The frame's static steel for `bays` bays (centred on the origin along X).
static func frame_base(bays: int) -> ArrayMesh:
	var st := _begin()
	var w := BAY_W * bays
	var x0 := -w * 0.5
	for i in bays + 1:
		_lattice(st, Vector3(x0 + i * BAY_W, 0, BEAM_Z), COL_H, 1.8)
	# the top beam (a box girder) over every bay, a walkway rail on it
	_box(st, Vector3(0, COL_H + 0.8, BEAM_Z), Vector3(w + 2.2, 1.6, 1.9), STEEL)
	_box(st, Vector3(0, COL_H + 1.75, BEAM_Z - 0.8), Vector3(w + 2.2, 0.12, 0.12), YELLOW)
	_box(st, Vector3(0, COL_H + 1.75, BEAM_Z + 0.8), Vector3(w + 2.2, 0.12, 0.12), YELLOW)
	# rear outriggers (the frame is braced against the ground behind it)
	for i in bays + 1:
		var x := x0 + i * BAY_W
		var a := Vector3(x, COL_H * 0.55, BEAM_Z + 0.9)
		var b := Vector3(x, 0.2, BEAM_Z + 9.0)
		var dir := b - a
		_box(st, Vector3.ZERO, Vector3(0.5, 0.5, dir.length()), STEEL_DK, Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), (a + b) * 0.5))
		_box(st, Vector3(x, 0.25, BEAM_Z + 9.0), Vector3(1.6, 0.5, 1.6), STEEL_DK)
	# the deck: steel plates under each bay and the stand marks (a yellow box outline, the feet)
	for i in bays:
		var cx := x0 + (i + 0.5) * BAY_W
		_box(st, Vector3(cx, 0.08, -1.0), Vector3(BAY_W - 2.4, 0.16, 10.0), DECK)
		for sz in [-1.0, 1.0]:
			_box(st, Vector3(cx, 0.18, -1.0 + sz * 3.6), Vector3(7.2, 0.04, 0.35), YELLOW)
		for sx in [-1.0, 1.0]:
			_box(st, Vector3(cx + sx * 3.6, 0.18, -1.0), Vector3(0.35, 0.04, 7.2), YELLOW)
		# the bay number board on the beam: N bars
		for k in i + 1:
			_box(st, Vector3(cx - 1.0 + k * 0.7, COL_H + 0.8, BEAM_Z - 0.97), Vector3(0.4, 1.0, 0.04), Color(0.9, 0.88, 0.8))
		# the boom's trolley on the beam
		_box(st, Vector3(cx, COL_H - 0.3, BEAM_Z - 1.4), Vector3(2.2, 0.8, 1.4), YELLOW)
	return st.commit()


## THE RIG TRUCKS' deck (convoy "rigs": scripts/resupply.gd): only the steel plates and stand marks of frame_base, the
## rig trucks parked behind them doing the gantry's work.
## `pitch`: the bays' spacing (the G-05's bays stand wider apart than BAY_W: Resupply.G05_BAY_W; the plates the same size).
static func rig_deck(bays: int, pitch := BAY_W) -> ArrayMesh:
	var st := _begin()
	var x0 := -pitch * bays * 0.5
	for i in bays:
		var cx := x0 + (i + 0.5) * pitch
		_box(st, Vector3(cx, 0.08, -1.0), Vector3(BAY_W - 2.4, 0.16, 10.0), DECK)
		for sz in [-1.0, 1.0]:
			_box(st, Vector3(cx, 0.18, -1.0 + sz * 3.6), Vector3(7.2, 0.04, 0.35), YELLOW)
		for sx in [-1.0, 1.0]:
			_box(st, Vector3(cx + sx * 3.6, 0.18, -1.0), Vector3(0.35, 0.04, 7.2), YELLOW)
		for k in i + 1:
			_box(st, Vector3(cx - 1.0 + k * 0.7, 0.19, 3.2), Vector3(0.4, 0.04, 1.0), Color(0.9, 0.88, 0.8))  # the bay number, painted
	return st.commit()


## One swing arm: its root at the origin, reaching along +X (the arm swings about Y at the column);
## the cradle (where the magazine rides) at the tip.
static func frame_arm() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0, 0, 0), Vector3(1.4, 1.4, 1.4), STEEL_DK)  # the hub on the column
	_box(st, Vector3(ARM_L * 0.5, 0, 0), Vector3(ARM_L, 0.7, 0.9), YELLOW)
	_box(st, Vector3(ARM_L * 0.5, -0.45, 0), Vector3(ARM_L * 0.9, 0.2, 0.5), STEEL_DK)  # the hydraulic ram
	_box(st, Vector3(ARM_L, -0.6, 0), Vector3(1.0, 1.6, 1.4), STEEL)  # the cradle
	_box(st, Vector3(ARM_L + 0.55, -1.2, 0), Vector3(0.2, 0.6, 1.4), BLACK)
	return st.commit()


## A TSF rifle magazine (36 mm, 500 rounds): a big curved box, olive with a yellow band.
static func frame_mag() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0, -0.4, 0), Vector3(0.9, 2.2, 1.6), OLIVE)
	_box(st, Vector3(0, -0.3, 0), Vector3(0.94, 0.25, 1.64), YELLOW)
	_box(st, Vector3(0, 0.8, -0.3), Vector3(0.6, 0.4, 0.5), STEEL_DK)  # the feed lips
	return st.commit()


## The propellant boom: a hose 1 m long hanging from its top (scaled in Y as it pays out), the nozzle.
static func frame_boom() -> ArrayMesh:
	var st := _begin()
	_cyl(st, Vector3(0, 0, 0), Vector3(0, -1, 0), 0.32, 6, HOSE, false)
	return st.commit()


static func frame_nozzle() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0, -0.6, 0), Vector3(1.0, 1.2, 1.0), YELLOW)
	_box(st, Vector3(0, -1.3, 0), Vector3(0.5, 0.4, 0.5), STEEL_DK)
	return st.commit()


## A vertex-coloured material for all of these (flat, the PS2-era look).
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
