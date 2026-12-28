class_name MechV2
extends RefCounted
## TSF v2: the same Raijin (identity, colours, proportions, liveries, decals, skeleton) with
## shaped armour instead of plain boxes: tapered, chamfered and swept panels, wedge shoulders
## and greaves, a visored head with antennae, octagonal jump units with shaped nozzle bells,
## panel lines (dark grooves in the vertex colour), vents, intakes, hardpoints and lenses.
##
## Only the geometry differs. MechModel builds its v1 node tree (same names, same transforms,
## same pivots), then calls build(), which drops v1's boxes and decals from the parts it
## reshapes (parts it doesn't know, e.g. ones added later, keep their v1 boxes) and records its
## own shapes: every shape here is recorded on the part it belongs to and merged with the rest of that part into ONE vertex-coloured
## mesh (one draw per rigid part, shared armour shader), exactly like v1's boxes. The spare
## magazines on the hip racks are one mesh per rack too (v1: two draws per magazine).
##
## Shapes are lofts: a ring (a rectangle, or an octagon when chamfered) at each section along
## the shape's local Y, flat-shaded faces between rings, optional caps. A thin segment in a
## darker shade is a panel line.

const GROOVE := 0.52  # panel lines: the paint this much darker
const OCT := 0.586  # chamfer for a regular octagon of half-width 1

# Loft axes (a loft runs along its local Y):
const AX_Y := Basis()
static var AX_BACK := Basis(Vector3.RIGHT, PI * 0.5)  # Y -> +Z (Z -> -Y: oz is DOWN)
static var AX_FWD := Basis(Vector3.RIGHT, -PI * 0.5)  # Y -> -Z (Z -> +Y: oz is up)
static var AX_X := Basis(Vector3.BACK, -PI * 0.5)  # Y -> +X


static func S(y: float, hx: float, hz: float, ox := 0.0, oz := 0.0) -> Array:
	return [y, hx, hz, ox, oz]


static func line(c: Color) -> Color:
	return Color(c.r * GROOVE, c.g * GROOVE, c.b * GROOVE, c.a)


# --- Recording --------------------------------------------------------------------------------

## A loft on `part`: secs (ascending y) of [y, hx, hz, ox, oz]; ch the ring chamfer (0: square
## rings); col one Color or one per segment; caps bit 1 the bottom, bit 2 the top; inside: faces
## point inward (a nozzle bell's inner wall).
static func loft(m: MechModel, part: Node3D, secs: Array, ch: float, col, xf := Transform3D.IDENTITY, caps := 3, inside := false) -> void:
	m._items[part].append(["l", {"s": secs, "c": ch, "k": col, "caps": caps, "in": inside}, xf, col if col is Color else col[0]])


## A box with chamfered vertical edges (bevel: every edge chamfered).
static func cbox(m: MechModel, part: Node3D, size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO, ch := 0.1, bevel := false) -> void:
	var h := size * 0.5
	var xf := Transform3D(Basis.from_euler(rot), pos)
	if bevel:
		var c := minf(ch, h.y * 0.45)
		loft(m, part, [S(-h.y, h.x - c, h.z - c), S(-h.y + c, h.x, h.z), S(h.y - c, h.x, h.z), S(h.y, h.x - c, h.z - c)], ch, col, xf)
	else:
		loft(m, part, [S(-h.y, h.x, h.z), S(h.y, h.x, h.z)], ch, col, xf)


## An octagonal cylinder of radius r and length h along the basis' Y (AX_X: along X ...).
static func cyl(m: MechModel, part: Node3D, r: float, h: float, pos: Vector3, col: Color, ax := Basis(), caps := 3) -> void:
	loft(m, part, [S(-h * 0.5, r, r), S(h * 0.5, r, r)], r * OCT, col, Transform3D(ax, pos), caps)


# --- Meshing (called from MechModel._merge) ----------------------------------------------------

static func _ring(s: Array, ch: float, oct: bool, n_sides := 0) -> PackedVector3Array:
	var y: float = s[0]
	var hx: float = s[1]
	var hz: float = s[2]
	var ox: float = s[3] if s.size() > 3 else 0.0
	var oz: float = s[4] if s.size() > 4 else 0.0
	var r := PackedVector3Array()
	if n_sides > 2:
		for k in n_sides:
			var a := -PI * 0.5 + TAU * (k + 0.5) / n_sides
			r.append(Vector3(hx * cos(a) + ox, y, hz * sin(a) + oz))
		return r
	if oct:
		var c := minf(ch, minf(hx, hz) * 0.98)
		for p: Vector2 in [Vector2(hx - c, -hz), Vector2(hx, -hz + c), Vector2(hx, hz - c), Vector2(hx - c, hz),
				Vector2(-hx + c, hz), Vector2(-hx, hz - c), Vector2(-hx, -hz + c), Vector2(-hx + c, -hz)]:
			r.append(Vector3(p.x + ox, y, p.y + oz))
	else:
		for p: Vector2 in [Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz), Vector2(-hx, -hz)]:
			r.append(Vector3(p.x + ox, y, p.y + oz))
	return r


## Append one recorded loft to the merge arrays (part frame).
static func append_loft(it: Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array, pattern_scale: float, uv2s := PackedVector2Array(), c0 := PackedFloat32Array()) -> void:
	var d: Dictionary = it[1]
	var xf: Transform3D = it[2]
	_facet = 0.8 if d.get("shell", false) else 0.9
	var secs: Array = d["s"]
	var ch: float = d["c"]
	var kc = d["k"]
	var flip: bool = d["in"]
	var oct := ch > 0.0
	var n_sides: int = d.get("n", 0)  # (a round loft: a regular n-gon of radii hx, hz; MechT89N's joint drums)
	var rings: Array[PackedVector3Array] = []
	for s: Array in secs:
		rings.append(_ring(s, ch, oct, n_sides))
	var n := rings[0].size()
	for k in rings.size() - 1:
		var col: Color = kc if kc is Color else (kc as Array)[mini(k, (kc as Array).size() - 1)]
		var a := rings[k]
		var b := rings[k + 1]
		var cen := Vector3.ZERO
		for j in n:
			cen += a[j] + b[j]
		cen /= 2.0 * n
		for j in n:
			var j1 := (j + 1) % n
			var quad := PackedVector3Array([a[j], a[j1], b[j1], b[j]])
			var mid := (a[j] + a[j1] + b[j1] + b[j]) * 0.25
			var outw := mid - cen
			outw.y = 0.0
			_poly(quad, outw, col, xf, flip, verts, norms, cols, uvs, idx, pattern_scale, uv2s, c0)
	var caps: int = d["caps"]
	var cap0: Color = kc if kc is Color else (kc as Array)[0]
	var cap1: Color = kc if kc is Color else (kc as Array)[(kc as Array).size() - 1]
	if caps & 1:
		_poly(rings[0], Vector3.DOWN, cap0, xf, flip, verts, norms, cols, uvs, idx, pattern_scale, uv2s, c0)
	if caps & 2:
		_poly(rings[rings.size() - 1], Vector3.UP, cap1, xf, flip, verts, norms, cols, uvs, idx, pattern_scale, uv2s, c0)


## Append a recorded ready mesh (["g", ArrayMesh, Transform3D, colour, detail?]): its own vertex colours;
## detail (optional, true): the armour's surface detail laid over it (Blender parts).
static func append_mesh(it: Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array, uv2s := PackedVector2Array(), c0 := PackedFloat32Array()) -> void:
	var arr := (it[1] as ArrayMesh).surface_get_arrays(0)
	var xf: Transform3D = it[2]
	var base := verts.size()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tuv = arr[Mesh.ARRAY_TEX_UV]  # (the t89n's Meshy UVs for its detail map; none on the rest)
	var has_uv: bool = tuv != null and (tuv as PackedVector2Array).size() == v.size()
	var detail: bool = it.size() > 4 and bool(it[4])
	var puv: bool = detail and (it[1] as ArrayMesh).has_meta("puv")
	# (Whole arrays at a time wherever Godot can, 2026-12-24: a machine is ~200,000 corners, and one by one they were most of the time it took to build.)
	var cnt := v.size()
	verts.append_array(xf * v)
	var tn: PackedVector3Array = Transform3D(xf.basis, Vector3.ZERO) * n
	for j in cnt:
		tn[j] = tn[j].normalized()
	norms.append_array(tn)
	var ub := uvs.size()
	if has_uv:
		uvs.append_array(tuv)
	else:
		var flat := PackedVector2Array()
		flat.resize(cnt)
		flat.fill(Vector2(-1.0, -1.0) if detail else Vector2.ZERO)  # (a detail part with no bake: UV.x < 0, the shader skips its bake)
		uvs.append_array(flat)
	var u0 := uv2s.size()
	var k := c0.size()
	uv2s.resize(u0 + cnt)
	c0.resize(k + cnt * 4)
	if not detail:  # (no surface detail on these)
		for j in cnt:
			uv2s[u0 + j] = Vector2.ZERO
		for j in cnt * 4:
			c0[k + j] = 0.0
	else:
		# Surface detail on a Blender-built part (V3 / the Kagerou, the Developer 2026-10-14: wear, grime
		# and chipping over the paint, no UV work): the armour shader's face frame, projected. A side face
		# runs u along the part's dominant horizontal axis, v metres down from the part's top (its grime
		# gathers toward the bottom); a top or underside face is laid out flat. The armour's `clean` mode
		# keeps the box era's plate seams, rivets and stencils off.
		var top := -1e9  # (the part's height: the grime gathers down it; its own seed for the noise)
		var bot := 1e9
		for j in cnt:
			var y := v[j].y
			if y > top:
				top = y
			if y < bot:
				bot = y
		var seed := fposmod(float(cnt) * 0.6180339 + top * 0.37, 1.0)
		var h := maxf(top - bot, 0.5)
		for j in cnt:
			var q := v[j]
			var nn := n[j]
			c0[k] = 4.0
			c0[k + 2] = seed
			if absf(nn.y) > 0.7:
				uv2s[u0 + j] = Vector2(q.x, q.z)
				c0[k + 1] = 4.0
				c0[k + 3] = 0.5 if nn.y > 0.0 else 0.25
			else:
				uv2s[u0 + j] = Vector2(q.z * signf(nn.x) if absf(nn.x) > absf(nn.z) else -q.x * signf(nn.z), top - q.y)
				c0[k + 1] = h
				c0[k + 3] = 1.0
			k += 4
		if puv:  # (a custom machine has no bake: the pattern's one 16 px tile a 6 m on the same frame, as the shader does it for a baked one)
			for j in cnt:
				uvs[ub + j] = uv2s[u0 + j] / 6.0 + Vector2(seed * 3.7, seed * 1.9)
	cols.append_array(arr[Mesh.ARRAY_COLOR])
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if base > 0:
		for j in ix.size():
			ix[j] += base
	idx.append_array(ix)


## One flat convex polygon (a fan), its normal turned to the `outw` side.
## The side-facet value _poly writes into the surface-detail frame (append_loft sets it per loft: 0.8 for a
## loft marked "shell", one smooth plate with no seams or rivets; else 0.9).
static var _facet := 0.9


static func _poly(p: PackedVector3Array, outw: Vector3, col: Color, xf: Transform3D, flip: bool, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array, ps: float, uv2s := PackedVector2Array(), c0 := PackedFloat32Array()) -> void:
	var q := PackedVector3Array()
	for v in p:
		var w := xf * v
		if q.is_empty() or q[q.size() - 1].distance_squared_to(w) > 1e-8:
			q.append(w)
	if q.size() > 2 and q[0].distance_squared_to(q[q.size() - 1]) < 1e-8:
		q.resize(q.size() - 1)
	if q.size() < 3:
		return
	# Newell's normal (fine for the slightly bent quads of a twisted loft).
	var nn := Vector3.ZERO
	for i in q.size():
		var c := q[i]
		var e := q[(i + 1) % q.size()]
		nn += Vector3((c.y - e.y) * (c.z + e.z), (c.z - e.z) * (c.x + e.x), (c.x - e.x) * (c.y + e.y))
	if nn.length_squared() < 1e-10:
		return
	nn = nn.normalized()
	var want := xf.basis * outw
	if flip:
		want = -want
	if nn.dot(want) < 0.0:
		nn = -nn
	var an := nn.abs()
	var base := verts.size()
	# The surface-detail frame (MechModel._merge, shaders/mech.gdshader): u right and v down as you
	# look at the polygon from outside, from the top-left of its bounding rectangle, in metres.
	var rt := Vector3.UP.cross(nn) if an.y < 0.7 else Vector3.RIGHT - nn * nn.x
	rt = rt.normalized() if rt.length_squared() > 1e-6 else Vector3.RIGHT
	var dn := rt.cross(nn)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for w in q:
		var f := Vector2(w.dot(rt), w.dot(dn))
		lo = lo.min(f)
		hi = hi.max(f)
	var fsz := hi - lo
	var lit := col.a > 0.25
	var fseed := fposmod(sin(q[0].x * 12.9898 + q[0].y * 78.233 + q[0].z * 37.719) * 43758.5453, 1.0)
	var facing := (_facet if an.y < 0.7 else (0.5 if nn.y > 0.0 else 0.25)) if lit else 0.0  # (0.9: a loft facet; 0.8 a smooth shell's)
	for w in q:
		verts.append(w)
		norms.append(nn)
		cols.append(col)
		uv2s.append(Vector2(w.dot(rt), w.dot(dn)) - lo)
		c0.append_array([fsz.x, fsz.y, fseed, facing])
		var pp := w * ps
		if an.z >= an.x and an.z >= an.y:
			uvs.append(Vector2(pp.x, -pp.y))
		elif an.y >= an.x:
			uvs.append(Vector2(pp.x, pp.z))
		else:
			uvs.append(Vector2(-pp.z, -pp.y))
	# Godot's front faces wind clockwise seen from the front: (b - a) x (c - a) points away.
	var rev := (q[1] - q[0]).cross(q[2] - q[0]).dot(nn) > 0.0
	for i in range(1, q.size() - 1):
		idx.append(base)
		if rev:
			idx.append(base + i + 1)
			idx.append(base + i)
		else:
			idx.append(base + i)
			idx.append(base + i + 1)


# --- The machine ---------------------------------------------------------------------------------

## Record every part's v2 armour on the model's (already built) node tree. P: paint Colors
## {lt, lo, dk, fr, red, glow, visor} as MechModel._paint gives them.
static func build(m: MechModel, P: Dictionary) -> void:
	var lt: Color = P["lt"]
	var lo: Color = P["lo"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var red: Color = P["red"]
	var glow: Color = P["glow"]
	var visor: Color = P["visor"]
	var rtype := String(m.livery.get("rifle", ""))
	strip(m)

	# --- Hips / pelvis ---------------------------------------------------------------------
	var h := m.hips
	loft(m, h, [S(-0.7, 1.15, 0.8), S(-0.35, 1.4, 1.0), S(0.55, 1.4, 1.0), S(0.7, 1.3, 0.9)], 0.3, fr)
	cbox(m, h, Vector3(0.7, 0.5, 1.3), Vector3(0, -0.85, 0.35), line(fr), Vector3.ZERO, 0.15)  # keel
	# Groin armour: a tapered shield, a panel line across it.
	loft(m, h, [S(-1.2, 0.4, 0.2, 0, -1.26), S(-0.62, 0.62, 0.3, 0, -1.22), S(-0.55, 0.63, 0.3, 0, -1.21), S(0.35, 0.72, 0.36, 0, -1.08)],
		0.14, [lo, line(lo), lo])
	tri(m, h, 0.45, Vector3(0, -0.2, -1.52), red)
	for side in [-1.0, 1.0]:
		# Side skirt: a plate swept back at the bottom, flaring out.
		var sk := Transform3D(Basis(Vector3.BACK, side * deg_to_rad(5.0)), Vector3(side * 2.35, -0.45, -0.25))
		loft(m, h, [S(-0.95, 0.18, 0.7, 0, 0.12), S(-0.7, 0.25, 0.92), S(0.42, 0.25, 0.95), S(0.48, 0.25, 0.95), S(0.95, 0.24, 0.9)],
			0.1, [lo, lo, line(lo), lo], sk)
		cbox(m, h, Vector3(0.18, 1.25, 2.0), Vector3(side * 2.68, -0.5, -0.25), fr, Vector3.ZERO, 0.05)  # magazine rail plate
		cbox(m, h, Vector3(0.3, 0.16, 2.0), Vector3(side * 2.75, 0.12, -0.25), fr, Vector3.ZERO, 0.05)
		cbox(m, h, Vector3(0.5, 0.35, 0.5), Vector3(side * 1.45, 0.62, -0.55), line(fr), Vector3.ZERO, 0.1)  # hardpoint

	# --- Torso -----------------------------------------------------------------------------
	var t := m.torso
	# Waist: ribbed, an armoured spine.
	loft(m, t, [S(-0.2, 0.95, 0.8, 0, 0.1), S(0.3, 1.02, 0.86, 0, 0.1), S(0.38, 0.9, 0.76, 0, 0.1), S(0.48, 1.04, 0.88, 0, 0.1),
		S(0.95, 1.08, 0.92, 0, 0.1), S(1.03, 0.94, 0.8, 0, 0.1), S(1.12, 1.1, 0.94, 0, 0.1), S(1.55, 1.2, 0.98, 0, 0.1)],
		0.25, [fr, line(fr), fr, fr, line(fr), fr, fr])
	# Chest: a chamfered barrel tapering to the waist, a panel line round it.
	loft(m, t, [S(1.25, 1.6, 1.05, 0, 0.14), S(2.1, 2.15, 1.45), S(3.12, 2.22, 1.5), S(3.2, 2.22, 1.5), S(4.0, 2.2, 1.48), S(4.35, 1.95, 1.28, 0, 0.06)],
		0.45, [lt, lt, line(lt), lt, lt])
	loft(m, t, [S(4.15, 1.25, 1.2, 0, 0.2), S(4.7, 1.2, 1.15, 0, 0.22), S(5.05, 0.95, 0.95, 0, 0.32)], 0.3, dk)  # collar
	# Back pack, with side vents and two exhaust ports underneath.
	loft(m, t, [S(1.6, 1.42, 0.58, 0, 1.95), S(2.0, 1.7, 0.75, 0, 2.0), S(4.1, 1.7, 0.75, 0, 2.0), S(4.45, 1.42, 0.58, 0, 1.92)], 0.3, dk)
	m._decal(t, "back", Vector3(0, 3.0, 2.77), 0.0, 1.9)
	loft(m, t, [S(-0.7, 0.12, 0.42), S(0.7, 0.1, 0.4)], 0.04, fr, Transform3D(Basis(), Vector3(0, 3.0, 2.78)), 3)  # spine strake (behind the decal's edge)
	for side in [-1.0, 1.0]:
		for k in 3:
			cbox(m, t, Vector3(0.08, 0.12, 1.0), Vector3(side * 1.72, 2.5 + k * 0.35, 2.0), line(dk), Vector3.ZERO, 0.0)
		cyl(m, t, 0.3, 0.4, Vector3(side * 0.95, 1.45, 2.1), fr)
		cyl(m, t, 0.2, 0.05, Vector3(side * 0.95, 1.23, 2.1), glow)
	loft(m, t, [S(1.25, 0.5, 0.22, 0, -1.08), S(2.3, 0.68, 0.32, 0, -1.18)], 0.12, dk)  # cockpit hatch underside
	tri(m, t, 0.5, Vector3(0, 1.95, -1.55), red)
	# The V prow is the cockpit hatch (MechModel's boarding hooks): on its pivot, hinged along
	# its top edge; the dark bay behind it, the inner face and its hazard lip as v1's.
	var hp: Node3D = m.hatch_pivot if m.hatch_pivot else t
	var hinge: Vector3 = MechModel.HATCH_HINGE if m.hatch_pivot else Vector3.ZERO
	if m.hatch_pivot:
		cbox(m, t, Vector3(2.0, 2.1, 0.06), Vector3(0, 3.2, -1.52), Color(0.03, 0.035, 0.04, 1.0), Vector3.ZERO, 0.0)  # bay
		cbox(m, hp, Vector3(2.3, 1.9, 0.08), Vector3(0, -1.0, 0.1), fr, Vector3.ZERO, 0.0)  # inner face
		cbox(m, hp, Vector3(2.3, 0.14, 0.1), Vector3(0, -1.9, 0.12), Color(0.95, 0.72, 0.1, 1.0), Vector3.ZERO, 0.0)  # hazard lip
	for side in [-1.0, 1.0]:
		var prow_yaw := deg_to_rad(side * 14.0)  # V-shaped chest front
		var prow_pos := Vector3(side * 0.85, 3.25, -1.7) - hinge
		var pb := Basis(Vector3.UP, prow_yaw) * Basis(Vector3.RIGHT, deg_to_rad(9.0))
		loft(m, hp, [S(-1.0, 0.62, 0.22, side * 0.08, 0.1), S(-0.7, 0.85, 0.35), S(0.62, 0.86, 0.35), S(0.68, 0.86, 0.35), S(1.0, 0.8, 0.26, 0, 0.1)],
			0.07, [lt, lt, line(lt), lt], Transform3D(pb, prow_pos))
		if side < 0.0:
			var n0 := hp.get_child_count()
			m._decal(hp, "chest", prow_pos + pb * Vector3(0, -0.05, -0.38), PI + prow_yaw, 1.2)
			if hp.get_child_count() > n0:  # lie on the plate's lean
				(hp.get_child(n0) as Node3D).rotation.x = -deg_to_rad(9.0)
		# Intake: a tapered dark frame, the glowing duct behind louvres.
		loft(m, t, [S(-0.75, 0.5, 0.25), S(0.75, 0.56, 0.28)], 0.12, dk, Transform3D(Basis(), Vector3(side * 1.75, 2.35, -1.6)))
		cbox(m, t, Vector3(0.72, 1.15, 0.06), Vector3(side * 1.75, 2.35, -1.89), glow, Vector3.ZERO, 0.0)
		for k in 3:
			cbox(m, t, Vector3(0.82, 0.1, 0.1), Vector3(side * 1.75, 1.97 + k * 0.38, -1.93), dk, Vector3(deg_to_rad(-25.0), 0, 0), 0.0)
		cbox(m, t, Vector3(0.35, 0.35, 0.5), Vector3(side * 2.1, 4.38, -0.6), fr, Vector3.ZERO, 0.08)  # shoulder hardpoint
	for i in 2:
		var bf: Node3D = m.back_fins[i]
		loft(m, bf, [S(-0.2, 0.15, 1.1, 0, 0.2), S(2.7, 0.11, 0.78, 0, 0.72), S(2.76, 0.1, 0.76, 0, 0.74), S(3.3, 0.08, 0.55, 0, 0.95)], 0.05, [lt, red, red])

	# --- Head --------------------------------------------------------------------------------
	var hd := m.head
	cyl(m, hd, 0.45, 0.6, Vector3(0, -0.1, 0.1), fr)
	loft(m, hd, [S(-0.05, 0.58, 0.7, 0, 0.08), S(0.55, 0.68, 0.78), S(0.85, 0.6, 0.7, 0, 0.05), S(1.1, 0.38, 0.48, 0, 0.18)], 0.22, lt)
	loft(m, hd, [S(0.02, 0.36, 0.2, 0, -0.74), S(0.35, 0.52, 0.25, 0, -0.82), S(0.64, 0.5, 0.2, 0, -0.78)], 0.1, dk)  # face mask
	loft(m, hd, [S(-0.02, 0.05, 0.16, 0, -0.9), S(0.3, 0.12, 0.26, 0, -0.98)], 0.04, dk)  # chin prow
	for k in 2:
		cbox(m, hd, Vector3(0.5, 0.05, 0.06), Vector3(0, 0.12 + k * 0.1, -1.0), line(dk), Vector3.ZERO, 0.0)  # chin vents
	for side in [-1.0, 1.0]:
		cbox(m, hd, Vector3(0.46, 0.17, 0.08), Vector3(side * 0.22, 0.44, -1.0), visor, Vector3(0, -side * deg_to_rad(24.0), 0), 0.0)
		cyl(m, hd, 0.2, 0.12, Vector3(side * 0.66, 0.5, -0.3), fr, AX_X)  # side sensor
		cyl(m, hd, 0.12, 0.14, Vector3(side * 0.67, 0.5, -0.3), visor, AX_X)
		# V-fin antennae: tapered blades, swept back.
		loft(m, hd, [S(-0.95, 0.07, 0.17), S(0.95, 0.03, 0.06, 0, 0.14)], 0.02, lt,
			Transform3D(Basis.from_euler(Vector3(deg_to_rad(18.0), 0, deg_to_rad(-side * 30.0))), Vector3(side * 0.42, 1.65, -0.45)))
	cyl(m, hd, 0.09, 0.08, Vector3(0, 0.88, -0.71), visor, AX_FWD)  # forehead camera
	loft(m, hd, [S(0, 0.04, 0.04), S(1.3, 0.02, 0.02)], 0.0, fr, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-20.0)), Vector3(-0.3, 0.95, 0.4)), 0)  # whip antenna

	# --- Arms --------------------------------------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var arm: Node3D = m.arms[i]
		cyl(m, arm, 0.62, 1.2, Vector3.ZERO, fr, AX_X)  # shoulder joint
		# Shoulder block: a wedge, swept back on top, a panel line under the cap.
		var ox := side * 0.6
		loft(m, arm, [S(-0.85, 0.9, 1.1, ox, 0.22), S(-0.5, 1.05, 1.52, ox, 0.06), S(1.1, 1.05, 1.55, ox, -0.06), S(1.17, 1.04, 1.54, ox, -0.06),
			S(1.3, 1.0, 1.5, side * 0.58, -0.04), S(1.85, 0.62, 1.05, side * 0.36, 0.18)], 0.35, [lt, lt, line(lt), lt, lt], Transform3D.IDENTITY)
		m._decal(arm, "l_shoulder" if side < 0.0 else "r_shoulder", Vector3(side * 1.67, 0.4, 0), side * PI * 0.5, 1.7)
		for k in 3:
			cbox(m, arm, Vector3(1.0, 0.07, 0.16), Vector3(side * 0.36, 1.86, -0.3 + k * 0.4), line(lt), Vector3.ZERO, 0.0)  # top vents
		loft(m, arm, [S(-1.3, 0.85, 1.15, ox), S(-0.8, 1.06, 1.38, ox)], 0.2, dk)  # block underside
		loft(m, arm, [S(-3.15, 0.42, 0.46), S(-0.65, 0.5, 0.55)], 0.16, fr)  # upper arm
		cbox(m, arm, Vector3(0.16, 1.5, 0.8), Vector3(side * 0.55, -2.05, 0), lo, Vector3.ZERO, 0.08)  # arm plate
		var fore: Node3D = m.forearms[i]
		cyl(m, fore, 0.48, 1.0, Vector3.ZERO, fr, AX_X)  # elbow
		loft(m, fore, [S(-0.55, 0.38, 0.18, 0, 0.6), S(0.25, 0.45, 0.3, 0, 0.52), S(0.6, 0.28, 0.12, 0, 0.5)], 0.1, lo)  # elbow guard
		loft(m, fore, [S(-2.8, 0.62, 0.7), S(-2.35, 0.75, 0.85), S(-1.3, 0.8, 0.9), S(-1.22, 0.8, 0.9), S(-0.2, 0.68, 0.76)],
			0.28, [lo, lo, line(lo), lo])
		loft(m, fore, [S(-2.4, 0.13, 0.48, side * 0.87, 0.06), S(-0.4, 0.15, 0.66, side * 0.87, -0.05)], 0.06, dk)  # outer plate
		cbox(m, fore, Vector3(0.1, 0.5, 0.12), Vector3(side * 1.0, -1.4, -0.35), red, Vector3.ZERO, 0.0)  # accent tab
		if not WeaponMeshes.has_hand(Livery.gun_of(m.livery, i) if m.livery.has("rifle") else rtype):  # (this hand's own gun: list item 40)
			cbox(m, fore, Vector3(0.9, 0.9, 0.9), Vector3(0, -3.2, 0), fr, Vector3.ZERO, 0.12, true)  # fist

	# --- Legs --------------------------------------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var leg: Node3D = m.legs[i]
		cyl(m, leg, 0.58, 1.1, Vector3.ZERO, fr, AX_X)  # hip joint
		loft(m, leg, [S(-4.2, 0.52, 0.55), S(-0.2, 0.6, 0.65)], 0.18, fr)  # thigh frame
		loft(m, leg, [S(-3.3, 0.8, 0.82, 0, -0.05), S(-2.9, 0.95, 1.0, 0, -0.1), S(-2.05, 0.97, 1.01, 0, -0.1), S(-1.98, 0.97, 1.01, 0, -0.1),
			S(-1.0, 0.98, 1.02, 0, -0.1), S(-0.5, 0.86, 0.9, 0, -0.06)], 0.32, [lo, lo, line(lo), lo, lo])
		cbox(m, leg, Vector3(0.22, 0.9, 0.6), Vector3(side * 1.02, -2.4, 0.15), fr, Vector3.ZERO, 0.06)  # thigh hardpoint
		var shin: Node3D = m.shins[i]
		cyl(m, shin, 0.55, 1.2, Vector3.ZERO, fr, AX_X)  # knee joint
		loft(m, shin, [S(-0.75, 0.5, 0.16, 0, -0.86), S(-0.3, 0.78, 0.36, 0, -1.08), S(0.1, 0.9, 0.42, 0, -1.15), S(0.72, 0.74, 0.38, 0, -1.1), S(1.08, 0.32, 0.22, 0, -0.95)], 0.15, lo)  # knee armour
		tri(m, shin, 0.48, Vector3(0, 0.15, -1.63), red)
		# Greave: a wedge with a front ridge (the big chamfer), a panel line low down.
		loft(m, shin, [S(-4.0, 0.98, 1.02, 0, 0.15), S(-3.6, 1.12, 1.18, 0, 0.1), S(-3.22, 1.15, 1.2, 0, 0.1), S(-3.15, 1.15, 1.2, 0, 0.1),
			S(-1.1, 1.17, 1.22, 0, 0.1), S(-0.5, 1.02, 1.02, 0, 0.12)], 0.42, [lo, lo, line(lo), lo, lo])
		m._decal(shin, "l_leg" if side < 0.0 else "r_leg", Vector3(side * 1.18, -2.1, 0.1), side * PI * 0.5, 1.6)
		loft(m, shin, [S(-3.0, 0.42, 0.12, 0, -1.18), S(-0.9, 0.62, 0.14, 0, -1.18)], 0.05, dk)  # shin insert
		for k in 3:
			cbox(m, shin, Vector3(0.62, 0.08, 0.06), Vector3(0, -1.35 - k * 0.3, -1.34), line(dk), Vector3.ZERO, 0.0)
		loft(m, shin, [S(-3.1, 0.68, 0.24, 0, 1.38), S(-2.0, 0.9, 0.45, 0, 1.62), S(-0.7, 0.84, 0.38, 0, 1.52)], 0.15, lo)  # calf
		cbox(m, shin, Vector3(0.7, 0.25, 0.1), Vector3(0, -3.6, -1.14), red, Vector3.ZERO, 0.0)
		# Ankle: a yoke (an open-topped cuff, under the greave down to the pivot) and the joint
		# drum on the pivot's axis, so the foot turns inside it at any pitch (v1's note).
		loft(m, shin, [S(-4.62, 0.6, 0.64, 0, 0.05), S(-4.3, 0.64, 0.7, 0, 0.05), S(-3.88, 0.62, 0.68, 0, 0.08)], 0.2, fr, Transform3D.IDENTITY, 1)  # ankle yoke
		var foot: Node3D = m.feet[i]
		cyl(m, foot, 0.62, 1.36, Vector3.ZERO, fr, AX_X)  # ankle drum (centred on the pivot)
		var fx := Transform3D(AX_FWD, Vector3.ZERO)  # lofts along the foot (oz up)
		loft(m, foot, [S(-1.4, 1.0, 0.3, 0, -0.9), S(-1.05, 1.15, 0.4, 0, -0.8), S(1.5, 1.15, 0.4, 0, -0.8), S(1.57, 1.14, 0.39, 0, -0.81),
			S(2.1, 1.08, 0.32, 0, -0.88), S(2.65, 0.72, 0.12, 0, -1.08)], 0.1, [dk, dk, line(dk), dk, dk], fx)
		loft(m, foot, [S(-0.05, 0.85, 0.28, 0, -0.3), S(1.5, 0.9, 0.22, 0, -0.42), S(2.25, 0.68, 0.08, 0, -0.55)], 0.06, lo, fx)  # instep
		loft(m, foot, [S(-2.15, 0.75, 0.2, 0, -1.0), S(-1.3, 0.9, 0.36, 0, -0.84)], 0.06, fr, fx)  # heel skid

	build_units(m, P)


## Drop v1's boxes and decals from every part a shaped build reshapes (parts it doesn't know,
## e.g. ones added later, keep their v1 boxes), and move the pintle mounts into the torso's mesh.
static func strip(m: MechModel, keep_mounts := true) -> void:
	# The parts v2 reshapes: v1's recorded boxes and its decals on them go (v2 places its own).
	# (The rifle nodes keep theirs: the hands round the grip are the rifle type's.)
	var parts: Array[Node3D] = [m.hips, m.torso, m.head]
	if m.hatch_pivot:
		parts.append(m.hatch_pivot)  # the chest hatch (the V prow); the cockpit block and lift keep v1's
	for arr: Array in [m.back_fins, m.arms, m.forearms, m.legs, m.shins, m.feet, m.units, m.unit_fins, m._unit_stub]:
		for n: Node3D in arr:
			parts.append(n)
	var quad := Livery.quad()
	for part in parts:
		(m._items[part] as Array).clear()
		for c in part.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh == quad:
				part.remove_child(c)
				c.free()

	# The pintle mounts (fixed on the back) go into the torso's mesh: one draw less per gun.
	# (A lost torso still hides the guns; the bare mounts stay.) keep_mounts false: a build with
	# mounts of its own (the Kagerou's pylons) drops the stock ones.
	for pp: Dictionary in m.pintle_parts:
		var root: Node3D = pp["root"]
		for c in root.get_children():
			if c is MeshInstance3D:
				if keep_mounts:
					m._items[m.torso].append(["g", (c as MeshInstance3D).mesh, Transform3D(Basis(), root.position), Color.WHITE])
				root.remove_child(c)
				c.free()
				break


## The hip jump units, their fins and the blown-off stubs (v2's; the Kagerou flies the same units).
static func build_units(m: MechModel, P: Dictionary) -> void:
	var lt: Color = P["lt"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var glow: Color = P["glow"]
	# --- Jump units (exhaust along local +Z) --------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var u: Node3D = m.units[i]
		var bx := Transform3D(AX_BACK, Vector3.ZERO)  # lofts along the unit (oz down)
		loft(m, u, [S(-1.3, 0.5, 0.5), S(-0.75, 0.82, 0.82), S(1.82, 0.85, 0.85), S(1.9, 0.8, 0.8), S(2.1, 0.8, 0.8)], 0.3, [dk, dk, line(dk), dk], bx)
		loft(m, u, [S(-1.2, 0.15, 0.42, side * 0.98), S(-0.6, 0.17, 0.72, side * 0.98), S(1.7, 0.17, 0.66, side * 0.98, 0.05)], 0.06, lt, bx)  # outer armour
		m._decal(u, "jump", Vector3(side * 1.16, 0, 0.3), side * PI * 0.5, 1.3)
		cbox(m, u, Vector3(0.35, 0.15, 1.8), Vector3(0, 0.9, 0.2), fr, Vector3.ZERO, 0.05)  # top rail
		cbox(m, u, Vector3(0.6, 0.1, 0.5), Vector3(0, -0.86, -0.6), line(dk), Vector3.ZERO, 0.0)  # intake
		# Nozzle: a flared bell, its dark inner wall and the glowing throat.
		loft(m, u, [S(2.05, 0.82, 0.82), S(2.4, 0.92, 0.92), S(2.75, 1.0, 1.0)], 0.5, fr, bx, 1)
		loft(m, u, [S(2.28, 0.64, 0.64), S(2.75, 0.92, 0.92)], 0.4, line(fr), bx, 0, true)
		loft(m, u, [S(2.2, 0.64, 0.64), S(2.29, 0.64, 0.64)], 0.38, glow, bx, 2)
		var fin: Node3D = m.unit_fins[i]
		loft(m, fin, [S(-0.05, 0.11, 1.0, 0, 0.2), S(1.75, 0.06, 0.55, 0, 0.75)], 0.04, lt)
		# What's left when it's blown off: a torn, blackened mount.
		var stub: Node3D = m._unit_stub[i]
		cbox(m, stub, Vector3(1.1, 1.0, 1.0), Vector3.ZERO, Color(0.08, 0.07, 0.07, 1.0), Vector3.ZERO, 0.15)
		cbox(m, stub, Vector3(0.5, 0.4, 0.9), Vector3(side * 0.3, -0.4, 0.5), Color(0.2, 0.08, 0.04, 1.0), Vector3(0.3, 0.2, 0.1), 0.08)


## A small flat accent triangle (point down) facing -Z, as v1's.
static func tri(m: MechModel, part: Node3D, size: float, pos: Vector3, col: Color) -> void:
	m._items[part].append(["p", Vector3(size, size * 0.85, 0.08), Transform3D(Basis(Vector3.BACK, PI), pos), col])


# --- Hip magazine racks: both as one mesh -----------------------------------------------------

static var _rack_cache := {}


## Both hip racks as one mesh, for every (left, right) count of spare magazines (index
## l * (slots + 1) + r; the rearmost stay longest, as v1), vertex-coloured for the armour
## shader. body / band: paint colours; sz the magazine size. Cached per paint.
static func rack_meshes(body: Color, band: Color, sz: Vector3, slots: int, sz_l := Vector3.ZERO) -> Array:
	var key := "%s|%s|%s|%s" % [body, band, sz, sz_l]
	if _rack_cache.has(key):
		return _rack_cache[key]
	var out := []
	for nl in slots + 1:
		for nr in slots + 1:
			var items := []
			for si in 2:
				var side := -1.0 if si == 0 else 1.0
				var n := nl if si == 0 else nr
				var z := sz_l if si == 0 and sz_l != Vector3.ZERO else sz  # (the left hip's own gun's magazines: A GUN EACH HAND, list item 40)
				for k in range(slots - n, slots):
					var p := Vector3(side * 3.0, -0.52, -0.9 + k * 0.65)
					items.append(["b", z, Transform3D(Basis(), p), body])
					items.append(["b", Vector3(z.x + 0.02, 0.13, z.z + 0.02), Transform3D(Basis(), p + Vector3(0, z.y * 0.5 - 0.17, 0)), band])
			out.append(MechModel._merge(items) if not items.is_empty() else null)
	_rack_cache[key] = out
	return out
