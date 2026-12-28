class_name ClutterMeshes
## The PAINTED style's clutter meshes (scripts/mission_style.gd, shaders/clutter.gdshader): small,
## low-poly, mapped onto assets/props/clutter_atlas.png (tools/make_clutter_atlas.py). Local metres,
## base at the origin. Per vertex: COLOR the shade (ambient occlusion toward the foot), UV the atlas,
## NORMAL for the light, CUSTOM0.x the variant (-1: every variant; else the shader folds away the
## verts of the variants it didn't pick), CUSTOM0.y the sway (0 at the root .. 1 at the tip).
## Built for the vertex shader's sake: every instance of the grid runs it, drawn or not, so the
## meshes share their corners (smooth normals, faces' textures mirrored in turn) and stay at
## 12-70 verts; the count is printed with "MSTYLE built".

static var _cache := {}


static func mesh(kind: int) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + kind
	match kind:
		0: _grass(st)
		1: _bush(st, rng)
		2: _conifer(st)
		3: _rocks(st, rng)
		4: _bamboo(st, rng)
		5: _straw(st, rng)
		6: _post(st)
		7: _war(st, rng)
		8: _shrine(st)
	st.index()
	var m := st.commit()
	_cache[kind] = m
	return m


## UV of (u, v) inside atlas tile (col, row) of the 4 x 4, kept half a texel in.
static func _tile(t: Vector2i, u: float, v: float) -> Vector2:
	return Vector2((t.x + 0.008 + clampf(u, 0.0, 1.0) * 0.984) * 0.25, (t.y + 0.008 + clampf(v, 0.0, 1.0) * 0.984) * 0.25)


static func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, c: float, variant: float, sway: float) -> void:
	st.set_color(Color(c, c, c))
	st.set_normal(n)
	st.set_uv(uv)
	st.set_custom(0, Color(variant, sway, 0.0, 0.0))
	st.add_vertex(p)


## A quad a b c d (bottom left, bottom right, top right, top left) over the whole tile.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: Vector2i, n: Vector3, lo: float, hi: float, variant := -1.0, s_lo := 0.0, s_hi := 0.0) -> void:
	var ua := _tile(t, 0.0, 1.0)
	var ub := _tile(t, 1.0, 1.0)
	var uc := _tile(t, 1.0, 0.0)
	var ud := _tile(t, 0.0, 0.0)
	_v(st, a, n, ua, lo, variant, s_lo)
	_v(st, b, n, ub, lo, variant, s_lo)
	_v(st, c, n, uc, hi, variant, s_hi)
	_v(st, a, n, ua, lo, variant, s_lo)
	_v(st, c, n, uc, hi, variant, s_hi)
	_v(st, d, n, ud, hi, variant, s_hi)


## An n-sided frustum from a to b (radii r0, r1), smooth, corners shared (the tile mirrored face to
## face); `cap`: a lid on top (its centre shared too). jag: the top ring ragged (snapped wood).
static func _prism(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, t: Vector2i, lo: float, hi: float, variant := -1.0, s0 := 0.0, s1 := 0.0, cap := false, jag := 0.0, rng: RandomNumberGenerator = null) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := axis.cross(side)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	for i in sides:
		var ang := TAU * i / sides
		var d := side * cos(ang) + fwd * sin(ang)
		nrm.append(d)
		bot.append(a + d * r0)
		top.append(b + d * r1 - axis * (jag * (rng.randf() if rng else 0.5)))
	for i in sides:
		var j := (i + 1) % sides
		var ui := float(i % 2)
		var uj := float(j % 2) if sides % 2 == 0 or j != 0 else 1.0 - ui
		_v(st, bot[i], nrm[i], _tile(t, ui, 1.0), lo, variant, s0)
		_v(st, bot[j], nrm[j], _tile(t, uj, 1.0), lo, variant, s0)
		_v(st, top[j], nrm[j], _tile(t, uj, 0.0), hi, variant, s1)
		_v(st, bot[i], nrm[i], _tile(t, ui, 1.0), lo, variant, s0)
		_v(st, top[j], nrm[j], _tile(t, uj, 0.0), hi, variant, s1)
		_v(st, top[i], nrm[i], _tile(t, ui, 0.0), hi, variant, s1)
		if cap:
			_v(st, top[i], nrm[i], _tile(t, ui, 0.0), hi, variant, s1)
			_v(st, top[j], nrm[j], _tile(t, uj, 0.0), hi, variant, s1)
			_v(st, b, axis, _tile(t, 0.5, 0.5), hi, variant, s1)


## A block: a 4-sided prism with a lid (centre c, half extents h, turned yaw, tilted).
static func _block(st: SurfaceTool, c: Vector3, h: Vector3, yaw: float, t: Vector2i, lo: float, hi: float, variant := -1.0, tilt := Basis()) -> void:
	var b := Basis(Vector3.UP, yaw) * tilt
	var up := b * Vector3(0, h.y, 0)
	var pts: Array[Vector3] = []
	for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		pts.append(c + b * Vector3(h.x * s.x, -h.y, h.z * s.y))
	for i in 4:
		var j := (i + 1) % 4
		var ni := (pts[i] - c - (b * Vector3(0, -h.y, 0))).normalized()
		var nj := (pts[j] - c - (b * Vector3(0, -h.y, 0))).normalized()
		var ui := float(i % 2)
		var uj := float(j % 2)
		_v(st, pts[i], ni, _tile(t, ui, 1.0), lo, variant, 0.0)
		_v(st, pts[j], nj, _tile(t, uj, 1.0), lo, variant, 0.0)
		_v(st, pts[j] + up * 2.0, nj, _tile(t, uj, 0.0), hi, variant, 0.0)
		_v(st, pts[i], ni, _tile(t, ui, 1.0), lo, variant, 0.0)
		_v(st, pts[j] + up * 2.0, nj, _tile(t, uj, 0.0), hi, variant, 0.0)
		_v(st, pts[i] + up * 2.0, ni, _tile(t, ui, 0.0), hi, variant, 0.0)
	# the lid (its own corners: lit from above)
	var n := b * Vector3.UP
	var lid: Array[Vector3] = []
	for p in pts:
		lid.append(p + up * 2.0)
	_quad(st, lid[0], lid[1], lid[2], lid[3], t, n, hi, hi, variant)


## A tier of foliage: an n-sided cone (ring radius r at c, apex h above), shared corners (the
## tile's ragged lower edge mirrored face to face), the underside closed on the same ring.
static func _tier(st: SurfaceTool, c: Vector3, r: float, h: float, sides: int, t: Vector2i, top: float, rim: float, phase: float, variant := -1.0, s0 := 0.0, s1 := 0.0) -> void:
	var apex := c + Vector3(0, h, 0)
	var under := c + Vector3(0, h * 0.25, 0)
	var ring: Array[Vector3] = []
	var nr: Array[Vector3] = []
	for i in sides:
		var ang := phase + TAU * i / sides
		ring.append(c + Vector3(cos(ang) * r, 0.0, sin(ang) * r))
		nr.append(Vector3(cos(ang) * h, r, sin(ang) * h).normalized())
	for i in sides:
		var j := (i + 1) % sides
		var ui := float(i % 2)
		var uj := float(j % 2) if sides % 2 == 0 or j != 0 else 1.0 - ui
		_v(st, ring[i], nr[i], _tile(t, ui, 1.0), rim, variant, s0)
		_v(st, ring[j], nr[j], _tile(t, uj, 1.0), rim, variant, s0)
		_v(st, apex, Vector3.UP, _tile(t, 0.5, 0.0), top, variant, s1)
		_v(st, ring[i], nr[i], _tile(t, ui, 1.0), rim, variant, s0)
		_v(st, under, Vector3.DOWN, _tile(t, 0.5, 0.35), rim * 0.55, variant, s0)
		_v(st, ring[j], nr[j], _tile(t, uj, 1.0), rim, variant, s0)


## A clump of foliage: a squat n-sided double cone (ring radius r at c, up and down), the tile
## mapped radially (its centre on the top, its ragged rim round the ring); smooth normals.
static func _clump(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: float, up: float, down: float, sides: int, t: Vector2i, top: float, bot: float, variant := -1.0) -> void:
	var ring: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var ph := rng.randf() * TAU
	for i in sides:
		var a := ph + TAU * i / sides
		var k := rng.randf_range(0.85, 1.12)
		ring.append(c + Vector3(cos(a) * r * k, rng.randf_range(-0.2, 0.2) * up, sin(a) * r * k))
		uvs.append(_tile(t, 0.5 + 0.49 * cos(a), 0.5 + 0.49 * sin(a)))
	var tp := c + Vector3(rng.randf_range(-0.15, 0.15) * r, up, rng.randf_range(-0.15, 0.15) * r)
	var bt := c - Vector3(0, down, 0)
	var mid := _tile(t, 0.5, 0.5)
	var side := (top + bot) * 0.5
	var hgt := maxf(c.y + up, 0.01)
	for i in sides:
		var j := (i + 1) % sides
		var ni := (ring[i] - c).normalized()
		var nj := (ring[j] - c).normalized()
		_v(st, ring[i], ni, uvs[i], side, variant, ring[i].y / hgt)
		_v(st, ring[j], nj, uvs[j], side, variant, ring[j].y / hgt)
		_v(st, tp, Vector3.UP, mid, top, variant, 1.0)
		_v(st, ring[i], ni, uvs[i], side, variant, ring[i].y / hgt)
		_v(st, bt, Vector3.DOWN, mid, bot, variant, 0.0)
		_v(st, ring[j], nj, uvs[j], side, variant, ring[j].y / hgt)


## A boulder: a jittered ring, a smaller shoulder ring and a crown, smooth, corners shared; its
## texture mapped from its own shape (planar, so shared corners agree).
static func _boulder(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, s: Vector3, sides: int, variant := -1.0, t := Vector2i(3, 0)) -> void:
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in sides:
		var a := TAU * i / sides + rng.randf_range(-0.2, 0.2)
		var k := rng.randf_range(0.8, 1.15)
		ring0.append(c + Vector3(cos(a) * s.x * k, -0.1, sin(a) * s.z * k))
		ring1.append(c + Vector3(cos(a + 0.4) * s.x * k * 0.72, s.y * rng.randf_range(0.55, 0.8), sin(a + 0.4) * s.z * k * 0.72))
	var top := c + Vector3(rng.randf_range(-0.15, 0.15) * s.x, s.y, rng.randf_range(-0.15, 0.15) * s.z)
	var ctr := c + Vector3(0, s.y * 0.3, 0)
	var uv := func(p: Vector3) -> Vector2:
		return _tile(t, fposmod((p.x - c.x) * 0.45 + (p.z - c.z) * 0.2 + 0.5, 1.0), fposmod(-(p.y - c.y) * 0.6 + (p.z - c.z) * 0.35 + 0.5, 1.0))
	var vx := func(p: Vector3, shade: float) -> void:
		_v(st, p, (p - ctr).normalized(), uv.call(p), shade, variant, 0.0)
	for i in sides:
		var j := (i + 1) % sides
		vx.call(ring0[i], 0.6)
		vx.call(ring1[j], 0.85)
		vx.call(ring0[j], 0.6)
		vx.call(ring0[i], 0.6)
		vx.call(ring1[i], 0.85)
		vx.call(ring1[j], 0.85)
		vx.call(ring1[i], 0.85)
		vx.call(top, 1.0)
		vx.call(ring1[j], 0.85)


## A contact shadow on the ground (the dithered dark disc), r across.
static func _shadow(st: SurfaceTool, r: float, at := Vector3.ZERO, variant := -1.0) -> void:
	var y := 0.1
	_quad(st, at + Vector3(-r, y, r), at + Vector3(r, y, r), at + Vector3(r, y, -r), at + Vector3(-r, y, -r), Vector2i(0, 3), Vector3.UP, 1.0, 1.0, variant)


# --- the kinds -----------------------------------------------------------------------------

## Three crossed cards, ~1.1 m across and 0.75 m tall (the shader picks the tile: grass, susuki,
## reeds, wildflowers, and stretches the tall ones).
static func _grass(st: SurfaceTool) -> void:
	for k in 3:
		var a := k * PI / 3.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a)) * 0.55
		var h := 0.75
		_quad(st, -d, d, d + Vector3(0, h, 0), -d + Vector3(0, h, 0), Vector2i(0, 0), Vector3.UP, 0.72, 1.0, -1.0, 0.0, 1.0)


## A shrub: a big clump and a smaller one beside it, on a contact shadow (~2 m across, 1.6 m tall).
static func _bush(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	_shadow(st, 1.4)
	_clump(st, rng, Vector3(0, 0.75, 0), 1.0, 0.85, 0.7, 7, Vector2i(1, 0), 1.0, 0.5)
	_clump(st, rng, Vector3(0.75, 0.5, 0.35), 0.62, 0.55, 0.45, 6, Vector2i(1, 0), 1.0, 0.55)


## A young cedar (~4.7 m): a short trunk and three tiers.
static func _conifer(st: SurfaceTool) -> void:
	_shadow(st, 1.5)
	_prism(st, Vector3.ZERO, Vector3(0, 1.3, 0), 0.13, 0.09, 4, Vector2i(3, 1), 0.5, 0.75)
	_tier(st, Vector3(0, 0.75, 0), 1.35, 1.9, 6, Vector2i(2, 0), 1.0, 0.82, 0.0, -1.0, 0.0, 0.4)
	_tier(st, Vector3(0, 1.9, 0), 1.0, 1.75, 6, Vector2i(2, 0), 1.0, 0.85, 0.5, -1.0, 0.4, 0.7)
	_tier(st, Vector3(0, 3.0, 0), 0.62, 1.7, 6, Vector2i(2, 0), 1.0, 0.88, 1.0, -1.0, 0.7, 1.0)


## A boulder and a stone beside it (the shader stretches each instance its own way).
static func _rocks(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	_boulder(st, rng, Vector3.ZERO, Vector3(1.0, 0.8, 0.85), 6)
	_boulder(st, rng, Vector3(1.1, 0, 0.6), Vector3(0.4, 0.3, 0.35), 4)


## A bamboo clump: four leaning culms 6-9 m, a crossed pair of leaf cards up each one's top.
static func _bamboo(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	_shadow(st, 2.0)
	for i in 4:
		var a := TAU * i / 4.0 + rng.randf_range(-0.3, 0.3)
		var foot := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.2, 0.9)
		var h := rng.randf_range(6.0, 9.0)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.6, 1.6)
		var tip := foot + lean + Vector3(0, h, 0)
		_prism(st, foot, tip, 0.07, 0.05, 3, Vector2i(1, 1), 0.65, 1.0, -1.0, 0.0, 1.0)
		var mid := foot.lerp(tip, 0.7)
		var y0 := mid.y - 2.4
		var y1 := tip.y + 0.4
		for k in 2:
			var ya := a + k * PI * 0.5 + 0.4
			var d := Vector3(cos(ya), 0, sin(ya)) * 1.7
			var cx := Vector3(mid.x, 0, mid.z)
			_quad(st, cx - d + Vector3(0, y0, 0), cx + d + Vector3(0, y0, 0), cx + d + Vector3(0, y1, 0), cx - d + Vector3(0, y1, 0), Vector2i(0, 1), Vector3.UP, 0.8, 1.0, -1.0, 0.6, 1.0)


## Variant 0: a rice-straw stack (warazuka) with its cap. Variant 1: a hasa rack, straw hung to
## dry on a rail between poles (~5 m long).
static func _straw(st: SurfaceTool, _rng: RandomNumberGenerator) -> void:
	var t := Vector2i(2, 1)
	_prism(st, Vector3.ZERO, Vector3(0, 1.2, 0), 0.75, 0.68, 6, t, 0.7, 1.0, 0.0)
	_tier(st, Vector3(0, 1.1, 0), 0.9, 0.95, 6, t, 1.0, 0.85, 0.0, 0.0)
	var w := Vector2i(3, 1)
	for x in [-2.6, 2.6]:
		_prism(st, Vector3(x, 0, 0), Vector3(x, 2.2, 0), 0.07, 0.06, 3, w, 0.6, 0.8, 1.0)
	_prism(st, Vector3(-2.75, 2.05, 0), Vector3(2.75, 2.05, 0), 0.05, 0.05, 3, w, 0.7, 0.8, 1.0)
	# the hung straw: a thick curtain, both faces
	var y0 := 0.85
	var y1 := 2.02
	for z in [-0.15, 0.15]:
		var n := Vector3(0, 0, signf(z))
		_quad(st, Vector3(-2.55, y0, z), Vector3(2.55, y0, z), Vector3(2.55, y1, z * 0.3), Vector3(-2.55, y1, z * 0.3), t, n, 0.75, 1.0, 1.0)


## A reflector post: white, an orange reflector near the top facing the traffic.
static func _post(st: SurfaceTool) -> void:
	_block(st, Vector3(0, 0.5, 0), Vector3(0.05, 0.5, 0.05), 0.0, Vector2i(2, 3), 0.8, 1.0)
	var n := Vector3(-1, 0, 0)
	var x := -0.056
	st.set_color(Color(1.0, 0.45, 0.08))  # (the reflector: the white tile through an orange shade)
	for p in [Vector3(x, 0.78, -0.04), Vector3(x, 0.78, 0.04), Vector3(x, 0.92, 0.04), Vector3(x, 0.78, -0.04), Vector3(x, 0.92, 0.04), Vector3(x, 0.92, -0.04)]:
		st.set_normal(n)
		st.set_uv(_tile(Vector2i(2, 3), 0.5, 0.5))
		st.set_custom(0, Color(-1.0, 0.0, 0.0, 0.0))
		st.add_vertex(p)


## No man's land (variants): 0 a burnt stump, 1 a steel tank trap (three crossed beams),
## 2 a shell-snapped trunk lying by its stump, 3 a heap of rubble.
static func _war(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var ch := Vector2i(1, 2)
	_prism(st, Vector3.ZERO, Vector3(0, 1.6, 0), 0.45, 0.32, 5, ch, 0.55, 0.9, 0.0, 0.0, 0.0, false, 0.7, rng)
	var stl := Vector2i(0, 2)
	var o := Vector3(0, 0.75, 0)
	for d in [Vector3(0, 0.8, 0.8), Vector3(0, 0.8, -0.8), Vector3(0.8, 0.8, 0)]:
		var e := (d as Vector3).normalized() * 1.2
		_prism(st, o - e, o + e, 0.09, 0.09, 3, stl, 0.6, 0.9, 1.0)
	_prism(st, Vector3.ZERO, Vector3(0, 2.4, 0.2), 0.42, 0.3, 5, ch, 0.55, 0.85, 2.0, 0.0, 0.0, false, 0.9, rng)
	_prism(st, Vector3(0.4, 0.3, 0.6), Vector3(4.6, 0.25, 3.4), 0.3, 0.2, 4, ch, 0.6, 0.8, 2.0)
	_boulder(st, rng, Vector3.ZERO, Vector3(1.3, 0.55, 1.0), 6, 3.0)
	_block(st, Vector3(0.9, 0.2, 0.8), Vector3(0.6, 0.12, 0.3), 1.1, Vector2i(3, 1), 0.5, 0.75, 3.0, Basis(Vector3.FORWARD, -0.25))


## A wayside shrine (hokora): a stone plinth, a little timber house under a gabled roof, and a
## small red torii in front of it.
static func _shrine(st: SurfaceTool) -> void:
	var rk := Vector2i(3, 0)
	var wd := Vector2i(3, 1)
	var rd := Vector2i(1, 3)
	_shadow(st, 1.4)
	_block(st, Vector3(0, 0.25, 0), Vector3(0.6, 0.25, 0.55), 0.0, rk, 0.65, 0.95)
	_block(st, Vector3(0, 0.82, 0), Vector3(0.36, 0.32, 0.3), 0.0, wd, 0.6, 0.85)
	for s in [-1.0, 1.0]:  # the roof: two sloped slabs
		var n := Vector3(0.6 * s, 1.0, 0).normalized()
		_quad(st, Vector3(0.52 * s, 1.05, -0.48), Vector3(0.52 * s, 1.05, 0.48), Vector3(0, 1.42, 0.48), Vector3(0, 1.42, -0.48), wd, n, 0.6, 0.8)
	for x in [-0.42, 0.42]:  # the torii, 1.4 m in front
		_prism(st, Vector3(x, 0, -1.4), Vector3(x, 1.42, -1.4), 0.05, 0.045, 4, rd, 0.7, 0.95)
	_block(st, Vector3(0, 1.42, -1.4), Vector3(0.62, 0.05, 0.07), 0.0, rd, 0.8, 1.0)
	_prism(st, Vector3(-0.5, 1.18, -1.4), Vector3(0.5, 1.18, -1.4), 0.035, 0.035, 3, rd, 0.75, 0.9)
