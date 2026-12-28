extends RefCounted
## Low-poly meshes for the front-line defences (scripts/defences.gd): emplacements (a static
## base and a turning gun each), wrecks are the same meshes darkened and knocked askew, clutter
## (wire, hedgehogs, signs, crates, masts) and the draped trench strips. Flat-shaded vertex
## colours (the PS1 look), written straight into packed arrays (fast to build, no SurfaceTool).
## Local frame for every emplacement: origin on the ground at its centre, facing -z (the enemy).
## (No class_name: preloaded.)

## A mesh under construction: flat triangles with their own normal and colour.
class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var t := PackedVector2Array()  # (the trench meshes only: UV, UV2 for shaders/trench.gdshader; tq())
	var t2 := PackedVector2Array()

	## A trench quad (shaders/trench.gdshader): its own UV per corner (the profile's u / height, or a bag's 0..1),
	## UV2 the across direction, the colour carrying the shade and the packed material (trench_col).
	func tq(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, nrm: Vector3, ua: Vector2, ub: Vector2, ud: Vector2, ue: Vector2, ax: Vector2) -> void:
		v.append(a)
		v.append(b)
		v.append(d)
		v.append(a)
		v.append(d)
		v.append(e)
		t.append(ua)
		t.append(ub)
		t.append(ud)
		t.append(ua)
		t.append(ud)
		t.append(ue)
		for k in 6:
			n.append(nrm)
			c.append(col)
			t2.append(ax)

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, nrm: Vector3) -> void:
		v.append(a)
		v.append(b)
		v.append(d)
		for k in 3:
			n.append(nrm)
			c.append(col)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, nrm: Vector3) -> void:
		tri(a, b, d, col, nrm)
		tri(a, d, e, col, nrm)

	## A quad with its normal worked out from its corners (any winding), flipped toward `hint`.
	func quad_auto(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, hint: Vector3) -> void:
		var nrm := (b - a).cross(e - a)
		if nrm.length_squared() < 1e-10:
			nrm = (d - a).cross(e - b)
		nrm = nrm.normalized()
		if nrm.dot(hint) < 0.0:
			nrm = -nrm
		quad(a, b, d, e, col, nrm)

	## A box: transform xf (its centre and axes), full size s. `skip_bottom` leaves the base off.
	func box(xf: Transform3D, s: Vector3, col: Color, skip_bottom := true) -> void:
		var h := s * 0.5
		var bx := xf.basis.x
		var by := xf.basis.y
		var bz := xf.basis.z
		var o := xf.origin
		var faces := [[bx, by, bz, h.x, h.y, h.z], [-bx, by, -bz, h.x, h.y, h.z], [bz, by, -bx, h.z, h.y, h.x],
			[-bz, by, bx, h.z, h.y, h.x], [by, bz, bx, h.y, h.z, h.x], [-by, bz, -bx, h.y, h.z, h.x]]
		for i in 6:
			if skip_bottom and i == 5:
				continue
			var f: Array = faces[i]
			var nn: Vector3 = f[0]
			var u: Vector3 = f[1] * float(f[4])
			var w: Vector3 = f[2] * float(f[5])
			var cc: Vector3 = o + nn * float(f[3])
			var shade := col.darkened(0.12) if i < 4 and (i & 1) == 1 else col
			quad(cc - u - w, cc - u + w, cc + u + w, cc + u - w, shade, nn.normalized())

	## An upright box: centre of its base at p, yaw, size.
	func block(p: Vector3, yaw: float, s: Vector3, col: Color) -> void:
		box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, s.y * 0.5, 0)), s, col)

	## A thin beam from a to b, t x t thick.
	func beam(a: Vector3, b: Vector3, t: float, col: Color) -> void:
		var d := b - a
		if d.length() < 0.001:
			return
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
		box(Transform3D(Basis.looking_at(d, up), (a + b) * 0.5), Vector3(t, t, d.length()), col, false)

	## A prism (n-sided "cylinder") from base centre a to top centre b, radii ra and rb.
	func prism(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color, cap := true) -> void:
		var ax := (b - a).normalized()
		var r0 := ax.cross(Vector3.UP if absf(ax.y) < 0.95 else Vector3.RIGHT).normalized()
		var r1 := ax.cross(r0)
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := r0 * cos(a0) + r1 * sin(a0)
			var d1 := r0 * cos(a1) + r1 * sin(a1)
			var nn := (d0 + d1).normalized()
			quad(a + d0 * ra, a + d1 * ra, b + d1 * rb, b + d0 * rb, col if i % 2 == 0 else col.darkened(0.08), nn)
			if cap:
				tri(b, b + d0 * rb, b + d1 * rb, col.lightened(0.05), ax)

	## A ring wall of sandbags: centre p, radius r (to the wall's middle), height h, from angle
	## a0 to a1 (radians, 0 = -z, clockwise from above), courses of bags with their own shades.
	func bag_ring(p: Vector3, r: float, h: float, a0: float, a1: float, rng: RandomNumberGenerator, thick := 0.6) -> void:
		var courses := maxi(1, int(round(h / 0.22)))
		var ch := h / courses
		for k in courses:
			var rr := r + (courses - 1 - k) * 0.04
			var circ := (a1 - a0) * rr
			var nb := maxi(2, int(circ / 0.55))
			var stagger := 0.5 if k % 2 == 1 else 0.0
			for i in nb:
				var t0 := a0 + (a1 - a0) * (i + stagger * 0.0) / nb
				var t1 := a0 + (a1 - a0) * (i + 1) / nb
				var d0 := Vector3(sin(t0), 0, -cos(t0))
				var d1 := Vector3(sin(t1), 0, -cos(t1))
				var col := bagc(rng)
				var y0 := p.y + k * ch
				var y1 := y0 + ch * 0.96
				var o0 := p + d0 * (rr + thick * 0.5)
				var o1 := p + d1 * (rr + thick * 0.5)
				var i0 := p + d0 * (rr - thick * 0.5)
				var i1 := p + d1 * (rr - thick * 0.5)
				var out := (d0 + d1).normalized()
				quad(o0 + Vector3(0, y0 - p.y, 0), o1 + Vector3(0, y0 - p.y, 0), o1 + Vector3(0, y1 - p.y, 0), o0 + Vector3(0, y1 - p.y, 0), col, out)
				quad(i1 + Vector3(0, y0 - p.y, 0), i0 + Vector3(0, y0 - p.y, 0), i0 + Vector3(0, y1 - p.y, 0), i1 + Vector3(0, y1 - p.y, 0), col.darkened(0.15), -out)
				quad(o0 + Vector3(0, y1 - p.y, 0), o1 + Vector3(0, y1 - p.y, 0), i1 + Vector3(0, y1 - p.y, 0), i0 + Vector3(0, y1 - p.y, 0), col.lightened(0.06), Vector3.UP)

	## A straight wall of sandbags from a to b (ground points), h high, thick deep.
	func bag_wall(a: Vector3, b: Vector3, h: float, rng: RandomNumberGenerator, thick := 0.6) -> void:
		var d := b - a
		d.y = 0.0
		var len := d.length()
		if len < 0.05:
			return
		var f := d / len
		var s := Vector3(-f.z, 0, f.x)
		var courses := maxi(1, int(round(h / 0.22)))
		var ch := h / courses
		for k in courses:
			var nb := maxi(1, int(len / 0.55))
			for i in nb:
				var col := bagc(rng)
				var p0 := a + f * (len * i / nb)
				var p1 := a + f * (len * (i + 1) / nb)
				var y0 := Vector3(0, k * ch, 0)
				var y1 := Vector3(0, k * ch + ch * 0.96, 0)
				var t := s * (thick * 0.5 - k * 0.03)
				quad(p0 + t + y0, p1 + t + y0, p1 + t + y1, p0 + t + y1, col, s)
				quad(p1 - t + y0, p0 - t + y0, p0 - t + y1, p1 - t + y1, col.darkened(0.12), -s)
				quad(p0 + t + y1, p1 + t + y1, p1 - t + y1, p0 - t + y1, col.lightened(0.06), Vector3.UP)
			# The ends.
		var e := s * thick * 0.5
		quad(a - e, a + e, a + e + Vector3(0, h, 0), a - e + Vector3(0, h, 0), bagc(rng), -f)
		quad(b + e, b - e, b - e + Vector3(0, h, 0), b + e + Vector3(0, h, 0), bagc(rng), f)

	## A sandbag's colour: khaki, each one a little different.
	static func bagc(rng: RandomNumberGenerator) -> Color:
		var k := rng.randf_range(-0.06, 0.05)
		return Color(0.62 + k, 0.56 + k * 0.9, 0.41 + k * 0.7 + rng.randf_range(-0.02, 0.02))

	## Another mesh moved by xf (a rotation and a translation: the normals turn with it).
	func add_xf(other: MB, xf: Transform3D) -> void:
		v.append_array(xf * other.v)
		n.append_array(Transform3D(xf.basis, Vector3.ZERO) * other.n)
		c.append_array(other.c)

	func add(other: MB) -> void:
		v.append_array(other.v)
		n.append_array(other.n)
		c.append_array(other.c)

	func commit() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty():
			return m
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		if t.size() == v.size():
			arr[Mesh.ARRAY_TEX_UV] = t
			arr[Mesh.ARRAY_TEX_UV2] = t2
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


# --- palette (sRGB) ---
const EARTH := Color(0.37, 0.31, 0.23)
const EARTH_DARK := Color(0.27, 0.22, 0.16)
const MUD := Color(0.22, 0.18, 0.13)
const BAG := Color(0.62, 0.56, 0.41)
const TIMBER := Color(0.43, 0.33, 0.22)
const TIMBER_DARK := Color(0.30, 0.22, 0.15)
const SLAT := Color(0.52, 0.42, 0.29)
const CONCRETE := Color(0.60, 0.60, 0.56)
const CONCRETE_DARK := Color(0.45, 0.45, 0.42)
const OLIVE := Color(0.31, 0.34, 0.24)
const STEEL := Color(0.21, 0.22, 0.21)
const RUST := Color(0.36, 0.26, 0.18)
const WIRE := Color(0.20, 0.19, 0.17)
const SIGN_RED := Color(0.78, 0.12, 0.10)
const SIGN_WHITE := Color(0.88, 0.87, 0.80)
const NET := Color(0.29, 0.34, 0.21)
const CRATE := Color(0.39, 0.41, 0.27)
const SLIT := Color(0.05, 0.05, 0.05)


static func bagc(rng: RandomNumberGenerator) -> Color:
	return MB.bagc(rng)


## The vertex-colour material every MB mesh draws with (emplacements, depots, the rear base):
## sRGB vertex colours, per-vertex light, the shared surface detail on top (scripts/prop_detail.gd;
## kind "rough" sandbags / concrete / earth, "metal" the hangar's steel). Cached: one per kind.
static func material(kind := "rough") -> Material:
	return PropDetail.vc(kind, 2.0, true, 450.0, 0.0, 1.0, "rough")


# --- emplacements: [base, gun] meshes (the gun turns about the base's y axis at its origin) ---

## Heavy machine gun nest: a sandbag ring open at the back; a 12.7 mm on a tripod.
static func hmg() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var b := MB.new()
	b.bag_ring(Vector3.ZERO, 2.3, 1.05, -2.2, 2.2, rng)
	b.block(Vector3(1.2, 0, 1.0), 0.3, Vector3(0.6, 0.35, 0.4), CRATE)  # ammo boxes
	b.block(Vector3(1.4, 0.35, 1.0), 0.1, Vector3(0.6, 0.3, 0.4), CRATE.darkened(0.1))
	var g := MB.new()
	# Tripod and gun (pivot at the cradle, 0.95 m up: the gun's origin).
	for a in [0.0, 2.1, 4.2]:
		g.beam(Vector3(0, 0, 0), Vector3(sin(a) * 0.7, -0.95, cos(a) * 0.7 + 0.2), 0.06, STEEL)
	g.box(Transform3D(Basis(), Vector3(0, 0.08, 0.15)), Vector3(0.22, 0.24, 0.9), STEEL)
	g.box(Transform3D(Basis(), Vector3(0, 0.1, -0.75)), Vector3(0.07, 0.07, 1.1), STEEL.darkened(0.2))
	g.box(Transform3D(Basis(), Vector3(-0.2, 0.05, 0.1)), Vector3(0.18, 0.2, 0.3), OLIVE)
	g.box(Transform3D(Basis(), Vector3(0, 0.3, 0.05)), Vector3(0.6, 0.35, 0.04), OLIVE.darkened(0.1))  # shield
	return [b.commit(), g.commit()]


## Twin 35 mm anti-BETA autocannon on a sandbagged concrete pad.
static func autocannon() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var b := MB.new()
	b.prism(Vector3(0, -0.2, 0), Vector3(0, 0.3, 0), 3.2, 3.0, 8, CONCRETE_DARK)
	b.bag_ring(Vector3(0, 0, 0), 4.3, 1.3, -2.5, 2.5, rng, 0.8)
	for k in 3:
		b.block(Vector3(-2.2 + k * 0.7, 0.3, 2.3), 0.0, Vector3(0.6, 0.4, 0.45), CRATE)
	var g := MB.new()
	g.prism(Vector3(0, -0.7, 0), Vector3(0, -0.3, 0), 1.0, 1.0, 8, OLIVE.darkened(0.1))
	g.box(Transform3D(Basis(), Vector3(0, 0.2, 0.2)), Vector3(2.0, 1.2, 2.2), OLIVE)
	g.box(Transform3D(Basis(), Vector3(0, 0.95, 0.5)), Vector3(1.1, 0.35, 1.0), OLIVE.lightened(0.05))
	for sx in [-0.65, 0.65]:
		g.box(Transform3D(Basis(), Vector3(sx, 0.35, -1.4)), Vector3(0.36, 0.36, 1.3), OLIVE.darkened(0.15))
		g.box(Transform3D(Basis(), Vector3(sx, 0.35, -3.2)), Vector3(0.13, 0.13, 2.6), STEEL)
		g.box(Transform3D(Basis(), Vector3(sx, 0.35, -4.45)), Vector3(0.2, 0.2, 0.3), STEEL.darkened(0.2))  # muzzle brake
	return [b.commit(), g.commit()]


## Anti-BETA heavy gun: a concrete casemate dug into an earth bank, an armoured turret with a
## long 155 mm barrel on top.
static func heavy() -> Array:
	var b := MB.new()
	# Earth bank (a low truncated pyramid) and the casemate.
	var e0 := 9.5
	var e1 := 6.0
	var eh := 2.2
	for i in 4:
		var a0 := PI * 0.5 * i + PI * 0.25
		var a1 := a0 + PI * 0.5
		var p0 := Vector3(sin(a0), 0, -cos(a0)) * e0 * 1.414
		var p1 := Vector3(sin(a1), 0, -cos(a1)) * e0 * 1.414
		var q0 := Vector3(sin(a0), 0, -cos(a0)) * e1 * 1.414 + Vector3(0, eh, 0)
		var q1 := Vector3(sin(a1), 0, -cos(a1)) * e1 * 1.414 + Vector3(0, eh, 0)
		b.quad_auto(p0, p1, q1, q0, EARTH if i % 2 == 0 else EARTH.darkened(0.08), Vector3(sin(a0 + PI * 0.25), 0.6, -cos(a0 + PI * 0.25)))
	b.block(Vector3(0, 0, 0), 0.0, Vector3(9.0, 3.1, 9.0), CONCRETE)
	b.box(Transform3D(Basis(), Vector3(0, 3.2, 0)), Vector3(8.0, 0.2, 8.0), CONCRETE_DARK)
	b.block(Vector3(0, 0.3, 4.6), 0.0, Vector3(1.6, 2.0, 0.3), SLIT)  # the rear door
	var g := MB.new()
	g.prism(Vector3(0, -0.15, 0), Vector3(0, 0.3, 0), 2.6, 2.6, 10, CONCRETE_DARK.darkened(0.1))
	# The turret: a sloped armoured box.
	var t := 0.3
	g.box(Transform3D(Basis(), Vector3(0, 1.2, 0.6)), Vector3(4.2, 1.8, 4.6), OLIVE)
	g.box(Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3(0, 1.45, -2.0)), Vector3(4.0, 0.4, 1.8), OLIVE.lightened(0.04))
	g.box(Transform3D(Basis(), Vector3(0, 2.2, 1.2)), Vector3(1.0, 0.4, 1.2), OLIVE.darkened(0.1))  # cupola
	g.box(Transform3D(Basis(), Vector3(0, 1.2, -3.0)), Vector3(1.1, 1.1, 1.4 + t), OLIVE.darkened(0.08))  # mantlet
	g.box(Transform3D(Basis(), Vector3(0, 1.2, -7.6)), Vector3(0.42, 0.42, 8.8), STEEL)
	g.box(Transform3D(Basis(), Vector3(0, 1.2, -12.1)), Vector3(0.62, 0.62, 0.7), STEEL.darkened(0.2))
	return [b.commit(), g.commit()]


## 81 mm mortar pit: a low sandbag ring, ammunition, the tube on its baseplate.
static func mortar() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var b := MB.new()
	b.bag_ring(Vector3.ZERO, 2.4, 0.8, -2.6, 2.6, rng)
	for k in 4:
		b.block(Vector3(-1.0 + k * 0.45, 0, 1.6), 0.0, Vector3(0.4, 0.25 + (k % 2) * 0.25, 0.3), CRATE)
	var g := MB.new()
	g.box(Transform3D(Basis(), Vector3(0, 0.05, 0.3)), Vector3(0.6, 0.1, 0.6), STEEL)
	g.beam(Vector3(0, 0.1, 0.3), Vector3(0, 1.2, -0.5), 0.11, STEEL.lightened(0.05))
	g.beam(Vector3(-0.3, 0.0, -0.4), Vector3(0, 0.75, -0.25), 0.04, STEEL)
	g.beam(Vector3(0.3, 0.0, -0.4), Vector3(0, 0.75, -0.25), 0.04, STEEL)
	return [b.commit(), g.commit()]


## Rocket battery position: a U of sandbag walls open to the front, a 16-tube launcher on a
## turntable, ready rounds stacked at the back.
static func rockets() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var b := MB.new()
	b.bag_wall(Vector3(-4.4, 0, -3.6), Vector3(-4.4, 0, 4.0), 1.5, rng, 0.9)
	b.bag_wall(Vector3(4.4, 0, -3.6), Vector3(4.4, 0, 4.0), 1.5, rng, 0.9)
	b.bag_wall(Vector3(-4.4, 0, 4.4), Vector3(4.4, 0, 4.4), 1.5, rng, 0.9)
	b.box(Transform3D(Basis(), Vector3(0, 0.15, 0)), Vector3(5.0, 0.3, 6.0), CONCRETE_DARK)
	for k in 3:
		b.block(Vector3(-2.6 + k * 1.1, 0, 3.4), 0.0, Vector3(0.9, 0.5 + (k % 2) * 0.3, 0.6), CRATE)
	var g := MB.new()
	g.prism(Vector3(0, -0.9, 0), Vector3(0, -0.2, 0), 0.6, 0.5, 8, OLIVE.darkened(0.1))
	var tilt := Basis(Vector3.RIGHT, 0.7)
	g.box(Transform3D(tilt, Vector3(0, 0.4, 0.2)), Vector3(2.6, 1.6, 3.4), OLIVE)
	for i in 4:
		for j in 4:
			var o := tilt * Vector3(-0.96 + i * 0.64, -0.55 + j * 0.37, -1.71)
			g.box(Transform3D(tilt, Vector3(0, 0.4, 0.2) + o), Vector3(0.42, 0.28, 0.06), SLIT)
	return [b.commit(), g.commit()]


## Concrete machine-gun bunker: a squat box half buried in earth, a dark embrasure slit across
## the front; the "gun" is just the barrel poking out of the slit.
static func bunker() -> Array:
	var b := MB.new()
	for i in 4:
		var hw := 5.5
		var a0 := PI * 0.5 * i + PI * 0.25
		var a1 := a0 + PI * 0.5
		var p0 := Vector3(sin(a0), 0, -cos(a0)) * hw * 1.414
		var p1 := Vector3(sin(a1), 0, -cos(a1)) * hw * 1.414
		var q0 := Vector3(sin(a0), 0, -cos(a0)) * 3.6 * 1.414 + Vector3(0, 1.6, 0)
		var q1 := Vector3(sin(a1), 0, -cos(a1)) * 3.6 * 1.414 + Vector3(0, 1.6, 0)
		b.quad_auto(p0, p1, q1, q0, EARTH.darkened(0.05 * i), Vector3(sin(a0 + PI * 0.25), 0.6, -cos(a0 + PI * 0.25)))
	b.block(Vector3(0, 0, 0), 0.0, Vector3(7.0, 2.5, 5.2), CONCRETE)
	b.box(Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 2.6, 0)), Vector3(7.4, 0.35, 5.6), CONCRETE_DARK)
	b.box(Transform3D(Basis(), Vector3(0, 1.55, -2.62)), Vector3(5.2, 0.32, 0.06), SLIT)
	var g := MB.new()
	g.box(Transform3D(Basis(), Vector3(0, 0.0, -0.4)), Vector3(0.09, 0.09, 1.0), STEEL)
	return [b.commit(), g.commit()]


## Hexagonal concrete pillbox with three embrasures across its front.
static func pillbox() -> Array:
	var b := MB.new()
	b.prism(Vector3(0, -0.1, 0), Vector3(0, 2.1, 0), 2.9, 2.7, 6, CONCRETE, true)
	b.prism(Vector3(0, 2.1, 0), Vector3(0, 2.4, 0), 2.9, 2.5, 6, CONCRETE_DARK, true)
	for k in 3:
		var a := -PI / 3.0 + k * PI / 3.0
		var d := Vector3(sin(a), 0, -cos(a))
		b.box(Transform3D(Basis(Vector3.UP, -a), d * 2.62 + Vector3(0, 1.45, 0)), Vector3(1.3, 0.25, 0.08), SLIT)
	var g := MB.new()
	g.box(Transform3D(Basis(), Vector3(0, 0.0, -3.0)), Vector3(0.08, 0.08, 0.9), STEEL)
	return [b.commit(), g.commit()]


## Command post: a timber-and-sandbag dugout with a log roof (its radio mast is separate).
static func command_post() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var b := MB.new()
	b.bag_wall(Vector3(-4, 0, -3), Vector3(4, 0, -3), 1.8, rng, 0.8)
	b.bag_wall(Vector3(-4, 0, 3), Vector3(-1, 0, 3), 1.8, rng, 0.8)
	b.bag_wall(Vector3(1, 0, 3), Vector3(4, 0, 3), 1.8, rng, 0.8)
	b.bag_wall(Vector3(-4, 0, -3), Vector3(-4, 0, 3), 1.8, rng, 0.8)
	b.bag_wall(Vector3(4, 0, -3), Vector3(4, 0, 3), 1.8, rng, 0.8)
	for i in 11:
		b.beam(Vector3(-4.4, 1.95, -3.4 + i * 0.68), Vector3(4.4, 1.95, -3.4 + i * 0.68), 0.32, TIMBER if i % 2 == 0 else TIMBER_DARK)
	b.box(Transform3D(Basis(), Vector3(0, 2.35, 0)), Vector3(8.6, 0.5, 7.4), EARTH)
	b.box(Transform3D(Basis(), Vector3(0, 1.0, 3.01)), Vector3(1.6, 1.8, 0.05), SLIT)
	# Map table and radio sets outside under a canopy.
	b.block(Vector3(-2.5, 0, 4.6), 0.0, Vector3(1.8, 0.8, 0.9), TIMBER)
	b.block(Vector3(-2.9, 0.8, 4.6), 0.0, Vector3(0.5, 0.35, 0.4), OLIVE)
	for p in [Vector3(-3.6, 0, 3.8), Vector3(-1.2, 0, 3.8), Vector3(-3.6, 0, 5.6), Vector3(-1.2, 0, 5.6)]:
		b.beam(p, p + Vector3(0, 2.2, 0), 0.08, TIMBER_DARK)
	b.quad(Vector3(-3.9, 2.2, 3.6), Vector3(-0.9, 2.2, 3.6), Vector3(-0.9, 2.0, 5.9), Vector3(-3.9, 2.0, 5.9), NET, Vector3.UP)
	return [b.commit(), MB.new().commit()]


## Ammunition dump: crate stacks under a camouflage net.
static func ammo_dump() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	var b := MB.new()
	for i in 5:
		for j in 3:
			var hgt := 1 + (i + j) % 3
			for k in hgt:
				var col := CRATE.darkened(rng.randf_range(0.0, 0.15))
				b.block(Vector3(-3.0 + i * 1.5, k * 0.55, -1.6 + j * 1.6), rng.randf_range(-0.1, 0.1), Vector3(1.2, 0.5, 0.8), col)
	# The net: a low tent of four sloping panels over the stacks.
	var top := Vector3(0, 3.0, 0)
	var cs := [Vector3(-5, 0.4, -3.5), Vector3(5, 0.4, -3.5), Vector3(5, 0.4, 3.5), Vector3(-5, 0.4, 3.5)]
	for i in 4:
		var a: Vector3 = cs[i]
		var bb: Vector3 = cs[(i + 1) % 4]
		var mid := (a + bb) * 0.5
		b.tri(a, bb, top + (mid - top) * 0.15, NET.darkened(0.06 * (i % 2)), (mid - Vector3(0, -3, 0)).normalized())
	for p in [Vector3(-5, 0, -3.5), Vector3(5, 0, -3.5), Vector3(5, 0, 3.5), Vector3(-5, 0, 3.5)]:
		b.beam(p, p + Vector3(0, 0.5, 0), 0.08, TIMBER_DARK)
	return [b.commit(), MB.new().commit()]


# --- clutter, merged into the static sector meshes (each placed rigid at its ground point) ---

## Concertina wire: `len` m along +x from the origin, two low coils on pickets.
static func wire(b: MB, xf: Transform3D, len: float) -> void:
	# (perf: the coils' beams made once in the run's own frame for a length, to the mm, then moved into
	# place whole: a front line's two wire belts were ~1 s of its load as beam after beam. Same beams; xf
	# turns about the vertical only, so each beam's box sits as it did)
	var key := roundi(len * 1000.0)
	var t: MB = _wire_t.get(key)
	if t == null:
		t = MB.new()
		var n := maxi(2, int(len / 0.7))
		for side in [-0.5, 0.5]:
			for i in n:
				var x0 := len * i / n
				var x1 := len * (i + 1) / n
				var zz: float = side
				t.beam(Vector3(x0, 0.05, zz - 0.45), Vector3(x1, 0.95, zz + 0.45), 0.035, WIRE)
				t.beam(Vector3(x0, 0.95, zz + 0.45), Vector3(x1, 0.05, zz - 0.45), 0.035, WIRE)
		if _wire_t.size() < 256:
			_wire_t[key] = t
	b.add_xf(t, xf)
	var posts := maxi(2, int(len / 3.0) + 1)
	for i in posts:
		var p := xf * Vector3(len * i / (posts - 1), 0, 0)
		b.beam(p, p + xf.basis.y * 1.25, 0.07, TIMBER_DARK)


## A Czech hedgehog: three steel girders crossing at the middle.
static func hedgehog(b: MB, xf: Transform3D) -> void:
	if _hedge_t == null:  # (perf: made once in its own frame, then moved into place: xf turns about the vertical)
		_hedge_t = MB.new()
		var c := Vector3(0, 0.75, 0)
		for d in [Vector3(1, 0.55, 0.3), Vector3(-0.3, 0.55, 1), Vector3(-0.6, -0.65, -0.6)]:
			var w: Vector3 = (d as Vector3).normalized() * 1.1
			_hedge_t.beam(c - w, c + w, 0.16, RUST)
	b.add_xf(_hedge_t, xf)


## Concertina wire as one mesh for instancing (Defences._wire_draw: a front line's belts): a run WIRE_L0 m long
## with `coils` coils a side and `posts` posts, as wire() makes them; an instance stretched along x to its run's
## length lays every coil and post where wire() would (wire_parts: those counts for a length, as wire() has them).
const WIRE_L0 := 6.0
static var _wire_meshes := {}


static func wire_parts(len: float) -> Vector2i:
	return Vector2i(maxi(2, int(len / 0.7)), maxi(2, int(len / 3.0) + 1))


static func wire_mesh(k: Vector2i) -> ArrayMesh:
	if _wire_meshes.has(k):
		return _wire_meshes[k]
	var t := MB.new()
	var len := WIRE_L0
	var n := k.x
	for side in [-0.5, 0.5]:
		for i in n:
			var x0 := len * i / n
			var x1 := len * (i + 1) / n
			var zz: float = side
			t.beam(Vector3(x0, 0.05, zz - 0.45), Vector3(x1, 0.95, zz + 0.45), 0.035, WIRE)
			t.beam(Vector3(x0, 0.95, zz + 0.45), Vector3(x1, 0.05, zz - 0.45), 0.035, WIRE)
	for i in k.y:
		var p := Vector3(len * i / (k.y - 1), 0, 0)
		t.beam(p, p + Vector3.UP * 1.25, 0.07, TIMBER_DARK)
	var m := t.commit()
	_wire_meshes[k] = m
	return m


static var _wire_t := {}  # (wire: a length in mm -> its beams in the run's frame)
static var _hedge_t: MB = null


## A minefield sign: a post with a red triangle (and its white back).
static func mine_sign(b: MB, xf: Transform3D) -> void:
	var p := xf * Vector3.ZERO
	b.beam(p, p + xf.basis.y * 1.1, 0.06, TIMBER_DARK)
	var c := xf * Vector3(0, 1.05, -0.04)
	var s := xf.basis.x * 0.32
	var u := xf.basis.y * 0.42
	var f := -xf.basis.z
	b.tri(c - s, c + s, c + u, SIGN_RED, f)
	b.tri(c - s * 0.55 + u * 0.15, c + s * 0.55 + u * 0.15, c + u * 0.72, SIGN_WHITE, f + Vector3(0, 0.01, 0))


## A stack of supply crates.
static func crates(b: MB, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	for k in rng.randi_range(2, 5):
		var o := Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-0.8, 0.8))
		var s := Vector3(rng.randf_range(0.6, 1.2), rng.randf_range(0.35, 0.6), rng.randf_range(0.5, 0.8))
		b.box(Transform3D(xf.basis * Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), xf * (o + Vector3(0, s.y * 0.5, 0))), s, CRATE.darkened(rng.randf_range(0.0, 0.18)))


## A lattice radio mast with a whip aerial and guy wires.
static func radio_mast(b: MB, xf: Transform3D, h: float) -> void:
	var r := 0.6
	var legs := []
	for k in 3:
		var a := TAU * k / 3.0
		legs.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for k in 3:
		var p0: Vector3 = legs[k]
		var p1: Vector3 = legs[(k + 1) % 3]
		b.beam(xf * p0, xf * (p0 * 0.4 + Vector3(0, h, 0)), 0.07, STEEL)
		var steps := int(h / 2.5)
		for s in steps:
			var y0 := h * s / steps
			var y1 := h * (s + 1) / steps
			var k0 := 1.0 - 0.6 * y0 / h
			var k1 := 1.0 - 0.6 * y1 / h
			b.beam(xf * (p0 * k0 + Vector3(0, y0, 0)), xf * (p1 * k1 + Vector3(0, y1, 0)), 0.035, STEEL.lightened(0.1))
	var top := xf * Vector3(0, h, 0)
	b.beam(top, top + xf.basis.y * 4.0, 0.04, STEEL)
	for k in 3:
		var a := TAU * k / 3.0 + 0.5
		b.beam(xf * Vector3(0, h * 0.8, 0), xf * Vector3(cos(a) * h * 0.55, 0, sin(a) * h * 0.55), 0.025, WIRE)


## A searchlight on a timber tower (the lamp faces -z).
static func searchlight(b: MB, xf: Transform3D) -> void:
	var h := 4.2
	for p in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		b.beam(xf * p, xf * (p * 0.7 + Vector3(0, h, 0)), 0.14, TIMBER_DARK)
	b.box(Transform3D(xf.basis, xf * Vector3(0, h + 0.1, 0)), Vector3(2.0, 0.2, 2.0), TIMBER)
	b.box(Transform3D(xf.basis * Basis(Vector3.RIGHT, 0.15), xf * Vector3(0, h + 0.9, 0)), Vector3(1.0, 1.0, 0.9), STEEL)
	b.box(Transform3D(xf.basis * Basis(Vector3.RIGHT, 0.15), xf * Vector3(0, h + 0.95, -0.47)), Vector3(0.8, 0.8, 0.04), Color(1.0, 0.95, 0.75))


## A smoking, burnt-out patch where a position died: scorch is the gore crater; this is the
## scattered debris (charred timbers and sandbags) added to a sector mesh at build time is not
## possible (it's dynamic), so wrecks reuse the emplacement meshes, darkened and knocked askew.


# --- trench strips (draped on the ground, baked into the sector meshes) ----------------------

## Cross-sections, rear (-u) to front (+u, toward the enemy): [u, height above ground, colour
## tag]. The tag colours the segment from this point to the next.
const T_EARTH := 0
const T_TIMBER := 1
const T_MUD := 2
const T_STEP := 3
const T_DARK := 4
const FIRE_PROFILE := [[-4.4, -0.08, T_EARTH], [-2.1, 1.15, T_EARTH], [-1.25, 1.15, T_TIMBER], [-1.1, 0.04, T_MUD],
	[0.55, 0.04, T_TIMBER], [0.6, 0.5, T_STEP], [1.05, 0.5, T_TIMBER], [1.1, 1.35, T_EARTH], [2.2, 1.35, T_EARTH], [5.4, -0.08, T_EARTH]]
const SUPPORT_PROFILE := [[-3.8, -0.08, T_EARTH], [-1.9, 1.1, T_EARTH], [-1.05, 1.1, T_TIMBER], [-0.95, 0.04, T_MUD],
	[0.95, 0.04, T_TIMBER], [1.05, 1.25, T_EARTH], [2.0, 1.25, T_EARTH], [4.8, -0.08, T_EARTH]]
const COMM_PROFILE := [[-3.0, -0.08, T_EARTH], [-1.45, 0.95, T_EARTH], [-0.8, 0.95, T_TIMBER], [-0.7, 0.04, T_MUD],
	[0.7, 0.04, T_TIMBER], [0.8, 0.95, T_EARTH], [1.45, 0.95, T_EARTH], [3.0, -0.08, T_EARTH]]
## Sandbag parapet on the fire trench: [front u, back u, courses] on top of the front berm.
const FIRE_BAGS := [1.15, 2.15, 3]
const SUPPORT_BAGS := [1.1, 1.95, 1]

## THE TRENCHES' LOOK (shaders/trench.gdshader; the Developer 2026-11-16: "they really stick out vs our better
## graphics now"): the materials the shader paints (packed into each vertex colour's alpha with the style: trench_col).
const M_SPOIL := 0
const M_WALL := 1
const M_MUD := 2
const M_SLAT := 3
const M_BAG := 4
const M_STEP := 5
const M_POST := 6


static func _tag_mat(tag: int) -> int:
	match tag:
		T_TIMBER:
			return M_WALL
		T_MUD:
			return M_MUD
		T_STEP:
			return M_STEP
	return M_SPOIL


## A trench vertex colour: rgb the shade (display terms, ~1), alpha the material and the style.
static func trench_col(shade: float, mat: int, style: int) -> Color:
	return Color(shade, shade, shade, float(mat * 32 + style * 8) / 255.0)


static var _tmat: ShaderMaterial
static var _tsh: Shader
static var _tsh_lit: Shader
static var _tv: WeakRef


## The trenches' material (one, cached): their own tiles (tools/trench_tex.py), the ground's swatches and maps,
## kept in step with the ground by trench_sync.
static func trench_material() -> Material:
	if _tmat == null:
		_tsh = load("res://shaders/trench.gdshader")
		_tmat = ShaderMaterial.new()
		_tmat.shader = _tsh
		_tmat.set_shader_parameter("tr_alb", load("res://assets/props/trench/trench_albedo.png"))
		_tmat.set_shader_parameter("tr_nrm", load("res://assets/props/trench/trench_normal.png"))
		_tmat.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
		var tv = _tv.get_ref() if _tv else null
		if tv:
			trench_sync(tv)
	return _tmat


## The trenches drawn as the ground is (TerrainView calls this when its look changes: the weather (set_look), GROUND
## CLASSIC / PAINTERLY (set_ground), LIT GROUND and its ambient (set_lit, _sync_amb), THE FRONT (_front_params)). A
## handful of uniforms each time, never a frame's work.
static func trench_sync(tv: Node) -> void:
	_tv = weakref(tv)
	if _tmat == null:
		return
	var lk: Array = tv._look
	if not lk.is_empty():
		_tmat.set_shader_parameter("sun_dir", lk[0])
		_tmat.set_shader_parameter("light_tint", Vector3(lk[1].r, lk[1].g, lk[1].b))
		_tmat.set_shader_parameter("wet", lk[2])
		_tmat.set_shader_parameter("sky_col", Vector3(lk[3].r, lk[3].g, lk[3].b))
	var painted: bool = int(tv.ground) > 0
	_tmat.set_shader_parameter("classic", not painted)
	var src: Array = tv._mats_pl if painted and not tv._mats_pl.is_empty() else tv._mats_classic
	if not src.is_empty():
		# (the ground's own textures, the very ones it has loaded: nothing loaded twice, nothing early at the
		# defences' build: the swatches and the painted wash were ~0.15 s of it loaded there)
		var gm := src[0] as ShaderMaterial
		for k in (["ground_lin", "swatch", "paint_tex"] if painted else ["ground_lin"]):
			_tmat.set_shader_parameter(k, gm.get_shader_parameter(k))
	_tmat.set_shader_parameter("zone_lin", Terrain.map_texture)
	var fp := FrontBand.params()
	_tmat.set_shader_parameter("fb_pts", fp[0])
	_tmat.set_shader_parameter("fb_cum", fp[1])
	_tmat.set_shader_parameter("fb_k", fp[2])
	_tmat.set_shader_parameter("fb_deep", FrontBand.deep)
	_tmat.set_shader_parameter("fb_on", 1.0 if painted and tv.front_on else 0.0)
	_tmat.set_shader_parameter("detail", String(Game.gfx_sel.get("models", "")) != "potato")
	# LIT GROUND: the same variant of this shader as the ground's (its colour through the engine's light: the sun's
	# shadows, contact shading and the world's lights on the trenches too), with the ground's ambient and share.
	var lit: bool = painted and bool(tv.lit)
	if lit and _tsh_lit == null:
		_tsh_lit = Shader.new()
		_tsh_lit.code = "#define LIT_GROUND
" + _tsh.code
	var sh: Shader = _tsh_lit if lit else _tsh
	if _tmat.shader != sh:
		_tmat.shader = sh
	if lit:
		var c: Color = tv._lit_amb
		if c.r >= 0.0:
			_tmat.set_shader_parameter("lit_amb", Vector3(c.r, c.g, c.b))
		_tmat.set_shader_parameter("lit_share", EnvFx.lit_share())


## One trench run along `pts` (world x/z, PackedVector2Array, at most a few metres apart),
## `front` the unit direction toward the enemy (x/z), into b (near detail) and far (berms only,
## every other point). style: 0 fire, 1 support, 2 communication. Both drawn with trench_material(): each
## vertex its profile position (UV), the across direction (UV2) and its material (the colour's alpha).
## THE TRENCHES' BUILD CACHE (perf: a front line's load; the captain's wing's three lines ~1.1 s of drawing the
## ground under every profile point): Defences hands a BuildCache entry in (trench_begin) and takes the new one
## out (trench_end). Each run is looked up by a hash of its points, its front, its style and the defences' RNG
## state as it starts; a hit appends the very vertices it would have made and leaves the RNG in the very state it
## would have left it (RandomNumberGenerator.state), so every draw after it (the units, the soldiers) is the same.
static var _tc := {}  # call key -> [near v, n, c, t, t2, far v, n, c, t, t2, rng state after]
static var _tc_new := {}
static var _tc_on := false
static var _tc_hits := 0
static var _tc_verify := false
static var _tc_bad := 0


static func trench_begin(entry: Dictionary) -> void:
	_tc = entry
	_tc_new = {}
	_tc_on = true
	_tc_hits = 0
	_tc_bad = 0
	_tc_verify = "--build-cache-verify" in OS.get_cmdline_user_args()


## The runs used this load (hits and new): what to store. [entry, hits, misses]
static func trench_end() -> Array:
	_tc_on = false
	var out := [_tc_new, _tc_hits, _tc_new.size() - _tc_hits]
	if _tc_verify and _tc_hits > 0:
		LogBatch.out("BUILDCACHE defence_trench verify %s: %d cached runs checked against fresh ones" % ["PASS" if _tc_bad == 0 else "MISMATCHED", _tc_hits])
	_tc = {}
	_tc_new = {}
	return out


static func trench(b: MB, far: MB, pts: PackedVector2Array, front: Vector2, style: int, rng: RandomNumberGenerator) -> void:
	if not _tc_on:
		_trench(b, far, pts, front, style, rng)
		return
	var key := BuildCache.digest([pts, front, style, rng.seed, rng.state])
	var hit = _tc.get(key)
	if hit is Array and (hit as Array).size() == 11:
		if _tc_verify:
			var r2 := RandomNumberGenerator.new()
			r2.seed = rng.seed
			r2.state = rng.state
			var nb := MB.new()
			var nf := MB.new()
			_trench(nb, nf, pts, front, style, r2)
			var same: bool = nb.v == hit[0] and nb.n == hit[1] and nb.c == hit[2] and nb.t == hit[3] and nb.t2 == hit[4] \
				and nf.v == hit[5] and nf.n == hit[6] and nf.c == hit[7] and nf.t == hit[8] and nf.t2 == hit[9] and r2.state == int(hit[10])
			if not same:
				_tc_bad += 1
				LogBatch.out("BUILDCACHE defence_trench verify FAIL: a cached run differs from a fresh one")
		b.v.append_array(hit[0])
		b.n.append_array(hit[1])
		b.c.append_array(hit[2])
		b.t.append_array(hit[3])
		b.t2.append_array(hit[4])
		far.v.append_array(hit[5])
		far.n.append_array(hit[6])
		far.c.append_array(hit[7])
		far.t.append_array(hit[8])
		far.t2.append_array(hit[9])
		rng.state = int(hit[10])
		_tc_new[key] = hit
		_tc_hits += 1
		return
	var b0 := b.v.size()
	var f0 := far.v.size()
	_trench(b, far, pts, front, style, rng)
	_tc_new[key] = [b.v.slice(b0), b.n.slice(b0), b.c.slice(b0), b.t.slice(b0), b.t2.slice(b0),
		far.v.slice(f0), far.n.slice(f0), far.c.slice(f0), far.t.slice(f0), far.t2.slice(f0), rng.state]


static func _trench(b: MB, far: MB, pts: PackedVector2Array, front: Vector2, style: int, rng: RandomNumberGenerator) -> void:
	var prof: Array = FIRE_PROFILE if style == 0 else (SUPPORT_PROFILE if style == 1 else COMM_PROFILE)
	var np := pts.size()
	if np < 2:
		return
	var nprof := prof.size()
	# Per point: the across direction (mitred) and the ground under every profile point.
	var across: Array[Vector2] = []
	var ground := PackedFloat32Array()
	ground.resize(np * nprof)
	for i in np:
		var t0 := (pts[i] - pts[maxi(i - 1, 0)]).normalized() if i > 0 else (pts[1] - pts[0]).normalized()
		var t1 := (pts[mini(i + 1, np - 1)] - pts[i]).normalized() if i < np - 1 else t0
		var tg := (t0 + t1).normalized() if (t0 + t1).length() > 0.01 else t1
		var a := Vector2(-tg.y, tg.x)
		if style != 2 and a.dot(front) < 0.0:
			a = -a
		elif style == 2 and a.dot(Vector2(-t1.y, t1.x)) < 0.0:
			a = -a
		var miter := 1.0 / maxf(absf(a.dot(Vector2(-t1.y, t1.x))), 0.5)
		a *= miter
		across.append(a)
		for j in nprof:
			var p := pts[i] + a * float(prof[j][0])
			ground[i * nprof + j] = Terrain.height(p.x, p.y)
	var kvar := PackedFloat32Array()
	for i in np:
		kvar.append(rng.randf_range(0.0, 0.08))
	# The berms, walls and floor.
	for i in np - 1:
		var a0 := across[i]
		var a1 := across[i + 1]
		var an0 := a0.normalized()
		var along := (pts[i + 1] - pts[i]).normalized()
		for j in nprof - 1:
			var u0 := float(prof[j][0])
			var u1 := float(prof[j + 1][0])
			var h0 := float(prof[j][1])
			var h1 := float(prof[j + 1][1])
			var p00 := _pt(pts[i], a0, u0, ground[i * nprof + j] + h0)
			var p01 := _pt(pts[i], a0, u1, ground[i * nprof + j + 1] + h1)
			var p10 := _pt(pts[i + 1], a1, u0, ground[(i + 1) * nprof + j] + h0)
			var p11 := _pt(pts[i + 1], a1, u1, ground[(i + 1) * nprof + j + 1] + h1)
			var n2 := Vector2(-(h1 - h0), u1 - u0).normalized()
			var nrm := Vector3(an0.x * n2.x, n2.y, an0.y * n2.x).normalized()
			var tag := int(prof[j][2])
			var mat := _tag_mat(tag)
			var k := kvar[i]
			var shade := 1.0 - (k * 0.5 if tag == T_TIMBER else (0.0 if tag == T_MUD else (-0.04 if tag == T_STEP else k)))
			var q0 := Vector2(u0, h0)
			var q1 := Vector2(u1, h1)
			b.tq(p00, p10, p11, p01, trench_col(shade, mat, style), nrm, q0, q0, q1, q1, an0)
			if i % 2 == 0:
				# Far: two segments at once (one at the run's end), earth, walls and floor only.
				var fcol := trench_col(1.0, mat if mat != M_STEP else M_WALL, style)
				if i + 2 < np:
					var q10 := _pt(pts[i + 2], across[i + 2], u0, ground[(i + 2) * nprof + j] + h0)
					var q11 := _pt(pts[i + 2], across[i + 2], u1, ground[(i + 2) * nprof + j + 1] + h1)
					far.tq(p00, q10, q11, p01, fcol, nrm, q0, q0, q1, q1, an0)
				else:
					far.tq(p00, p10, p11, p01, fcol, nrm, q0, q0, q1, q1, an0)
		# Duckboards: slats across the floor.
		var fl := 0
		for j in nprof:
			if int(prof[j][2]) == T_MUD:
				fl = j
				break
		var seg := pts[i + 1] - pts[i]
		var len := seg.length()
		var ns := maxi(1, int(len / 0.45))
		var uf0 := float(prof[fl][0]) + 0.12
		var uf1 := float(prof[fl + 1][0]) - 0.12
		var qa := Vector2(uf0, 0.15)
		var qb := Vector2(uf1, 0.15)
		for k in ns:
			var s0 := float(k) / ns
			var s1 := (float(k) + 0.6) / ns
			var c0 := pts[i].lerp(pts[i + 1], s0)
			var c1 := pts[i].lerp(pts[i + 1], s1)
			var ac0 := a0.lerp(a1, s0)
			var ac1 := a0.lerp(a1, s1)
			var g0 := lerpf(ground[i * nprof + fl], ground[(i + 1) * nprof + fl], s0) + 0.11
			var g1 := lerpf(ground[i * nprof + fl], ground[(i + 1) * nprof + fl], s1) + 0.11
			b.tq(_pt(c0, ac0, uf0, g0), _pt(c1, ac1, uf0, g1), _pt(c1, ac1, uf1, g1), _pt(c0, ac0, uf1, g0),
				trench_col(1.0 - rng.randf_range(0.0, 0.15), M_SLAT, style), Vector3.UP, qa, qa, qb, qb, an0)
		# Revetment posts on the timber walls.
		if i % 2 == 0:
			for j in nprof - 1:
				if int(prof[j][2]) != T_TIMBER:
					continue
				var u0 := float(prof[j][0])
				var u1 := float(prof[j + 1][0])
				var h0 := float(prof[j][1])
				var h1 := float(prof[j + 1][1])
				var off := 0.06 * signf(u0 if absf(u0) > 0.01 else u1)
				var pa := _pt(pts[i], a0, u0 - off, ground[i * nprof + j] + h0)
				var pb := _pt(pts[i], a0, u1 - off, ground[i * nprof + j + 1] + h1)
				var w := Vector3(along.x, 0, along.y) * 0.09
				var qpa := Vector2(u0 - off, h0)
				var qpb := Vector2(u1 - off, h1)
				b.tq(pa - w, pa + w, pb + w, pb - w, trench_col(1.0, M_POST, style), Vector3(-an0.x * signf(off), 0, -an0.y * signf(off)), qpa, qpa, qpb, qpb, an0)
		# Sandbag parapet.
		var bags: Array = FIRE_BAGS if style == 0 else (SUPPORT_BAGS if style == 1 else [])
		if not bags.is_empty():
			_bag_strip(b, pts[i], pts[i + 1], a0, a1, prof, ground, i, nprof, bags, rng, k_of(prof, float(bags[0])), style)


static func k_of(prof: Array, u: float) -> int:
	for j in prof.size() - 1:
		if float(prof[j][0]) <= u and float(prof[j + 1][0]) >= u:
			return j
	return 0


static func _pt(c: Vector2, a: Vector2, u: float, y: float) -> Vector3:
	return Vector3(c.x + a.x * u, y, c.y + a.y * u)


## Courses of sandbags along one trench segment, sitting on the front berm's crest (each face's UV the bag's own
## 0..1: trench.gdshader's pillow).
static func _bag_strip(b: MB, c0: Vector2, c1: Vector2, a0: Vector2, a1: Vector2, prof: Array, ground: PackedFloat32Array, i: int, nprof: int,
		bags: Array, rng: RandomNumberGenerator, j: int, style := 0) -> void:
	var uf := float(bags[0])
	var ub := float(bags[1])
	var courses := int(bags[2])
	var base_h := float(prof[j][1])
	var len := (c1 - c0).length()
	var nb := maxi(1, int(len / 0.55))
	var an := a0.normalized()
	var fwd := Vector3(an.x, 0, an.y)
	var z00 := Vector2(0, 0)
	var z10 := Vector2(1, 0)
	var z11 := Vector2(1, 1)
	var z01 := Vector2(0, 1)
	for k in courses:
		var inset := k * 0.12
		var y0 := base_h + k * 0.2
		var y1 := y0 + 0.19
		var stag := 0.5 if k % 2 == 1 else 0.0
		for m in nb:
			var s0 := clampf((m - stag) / nb, 0.0, 1.0)
			var s1 := clampf((m + 1 - stag) / nb, 0.0, 1.0)
			if s1 <= s0:
				continue
			var p0 := c0.lerp(c1, s0)
			var p1 := c0.lerp(c1, s1)
			var aa0 := a0.lerp(a1, s0)
			var aa1 := a0.lerp(a1, s1)
			var g0 := lerpf(ground[i * nprof + j], ground[(i + 1) * nprof + j], s0)
			var g1 := lerpf(ground[i * nprof + j], ground[(i + 1) * nprof + j], s1)
			var sh := bagc(rng).r / BAG.r  # (each bag its own shade, as its old colour)
			var bcol := trench_col(sh, M_BAG, style)
			var f0b := _pt(p0, aa0, ub - inset, g0 + y0)
			var f1b := _pt(p1, aa1, ub - inset, g1 + y0)
			var f0t := _pt(p0, aa0, ub - inset - 0.04, g0 + y1)
			var f1t := _pt(p1, aa1, ub - inset - 0.04, g1 + y1)
			var r0t := _pt(p0, aa0, uf + inset * 0.3, g0 + y1)
			var r1t := _pt(p1, aa1, uf + inset * 0.3, g1 + y1)
			var r0b := _pt(p0, aa0, uf + inset * 0.3 - 0.03, g0 + y0)
			var r1b := _pt(p1, aa1, uf + inset * 0.3 - 0.03, g1 + y0)
			b.tq(f0b, f1b, f1t, f0t, bcol, fwd, z00, z10, z11, z01, an)  # face toward the enemy
			b.tq(f0t, f1t, r1t, r0t, bcol, Vector3.UP, z00, z10, z11, z01, an)
			b.tq(r1b, r0b, r0t, r1t, trench_col(sh * 0.92, M_BAG, style), -fwd, z10, z00, z01, z11, an)  # inside the trench
