class_name ChibiCosmetics
extends RefCounted
## The WARDROBE on a Chibi (scripts/cosmetics.gd): kept out of chibi.gd, which only calls in at three points.
##   head(ch)          building the pixel head: a cosmetic hairstyle swaps the head's atlas row (and its hair
##                     fx), the overlay layers (hats, eyewear, face, headphones, the halo) get ONE extra quad in
##                     front of the head (shaders/pixel_cosmetic.gdshader), a hat's clip goes to the head shader
##   cells(ch, dir, f) the direction changed (the head's cells did): the overlay's cells and the hat's clip cell
##   place(ch, ...)    every frame, with the head: the overlay quad on the same pixel grid as the head
##   meshes(ch)        building the body: the 3D items (dog tags, scarves, medals, the mantle, wings) and the
##                     moving auras (orbital bits, fireflies, petals, the raincloud, the PEEPMASTER familiar);
##                     every motion is a vertex shader (shaders/cosmetic_fx.gdshader): no CPU per frame.

const COS_SHADER := preload("res://shaders/pixel_cosmetic.gdshader")
const FX_SHADER := preload("res://shaders/cosmetic_fx.gdshader")
const OFFSET := 16.0  # texels: the overlay cell's centre above the head cell's (50 - 28) - (38 - 32)


static func head(ch: Chibi) -> void:
	ch._cos_quad = null
	ch._cos_layers = []
	ch._cos_clip = -1
	var seed := float(hash(String(ch.look.get("name", "")) + str(ch.get_instance_id())) % 1000) * 0.01
	var hi := Cosmetics.hair_info(ch.look)
	if not hi.is_empty() and Cosmetics.hair_texture() != null:
		ch._ph_row = int(hi["row"])
		for q in [ch._ph_front, ch._ph_back]:
			var m: ShaderMaterial = q.material_override
			m.set_shader_parameter("atlas", Cosmetics.hair_texture())
			m.set_shader_parameter("hair_fx", int(hi["fx"]))
			m.set_shader_parameter("fx_seed", seed)
	var ls := Cosmetics.layers(ch.look)
	if ls.is_empty() or Cosmetics.overlay_texture() == null:
		return
	ch._cos_layers = ls
	var mi := MeshInstance3D.new()
	mi.name = "pixel_cosmetics"
	mi.mesh = Chibi._ph_quad
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = COS_SHADER
	mat.render_priority = 1  # drawn after the head quad: both are transparent, and the sort by distance put it behind
	mat.set_shader_parameter("atlas", Cosmetics.overlay_texture())
	mat.set_shader_parameter("cell_size", Cosmetics.overlay_cell_size())
	var a := PackedColorArray()
	var b := PackedColorArray()
	var g := PackedColorArray()
	var fx := PackedInt32Array()
	for i in 5:
		var l: Dictionary = ls[i] if i < ls.size() else {}
		a.append(l.get("a", Color.WHITE))
		b.append(l.get("b", Color.WHITE))
		g.append(l.get("glow", Color.WHITE))
		fx.append(int(l.get("fx", 0)))
		if bool(l.get("clip", false)):
			ch._cos_clip = int(l["entry"])
	mat.set_shader_parameter("col_a", a)
	mat.set_shader_parameter("col_b", b)
	mat.set_shader_parameter("col_glow", g)
	mat.set_shader_parameter("fx", fx)
	var pal := ch.head_palette()
	mat.set_shader_parameter("skin", pal[Chibi.P_SKIN])
	mat.set_shader_parameter("hair", pal[Chibi.P_HAIR])
	mat.set_shader_parameter("seed", seed)
	mi.material_override = mat
	ch.body.add_child(mi)
	ch._cos_quad = mi
	ch.tri_count += 2
	if ch._cos_clip >= 0:
		for q in [ch._ph_front, ch._ph_back]:
			var m: ShaderMaterial = q.material_override
			m.set_shader_parameter("clip_atlas", Cosmetics.overlay_texture())
			m.set_shader_parameter("clip_size", Cosmetics.overlay_cell_size())


## The head's direction / mirror changed: the overlay layers' cells and the hat's clip cell for it.
static func cells(ch: Chibi, dir: int, flip: bool) -> void:
	if ch._cos_quad != null:
		var cs := PackedVector2Array()
		for i in 5:
			cs.append(Vector2(Cosmetics.entry_cell(int(ch._cos_layers[i]["entry"]), dir)) if i < ch._cos_layers.size() else Vector2(-1, -1))
		var mat: ShaderMaterial = ch._cos_quad.material_override
		mat.set_shader_parameter("cells", cs)
		mat.set_shader_parameter("flip", flip)
	if ch._cos_clip >= 0:
		var cc := Cosmetics.entry_cell(ch._cos_clip, dir)
		for q in [ch._ph_front, ch._ph_back]:
			(q.material_override as ShaderMaterial).set_shader_parameter("clip_cell", cc)


## The overlay quad: centred OFFSET head texels above the head quad's centre (the head quad is always
## HEAD_PPM texels per metre, whatever the viewport's zoom), just in front of it.
static func place(ch: Chibi, ct: Transform3D, p: Vector3, _tx: float) -> void:
	if ch._cos_quad == null:
		return
	var cs := Cosmetics.overlay_cell_size()
	var sz := Basis.from_scale(Vector3(cs.x / Chibi.HEAD_PPM, cs.y / Chibi.HEAD_PPM, 1.0))
	ch._cos_quad.global_transform = ct * Transform3D(sz, p + Vector3(0, OFFSET / Chibi.HEAD_PPM, 0.41))


# ---------------------------------------------------------------- the 3D items
static func meshes(ch: Chibi) -> void:
	for it in Cosmetics.mesh_items(ch.look):
		var a := Cosmetics._col(it.get("a"), Color("#8a8e96"))
		var glow := Cosmetics._col(it.get("glow"), Color("#5ad8ff"))
		match String(it.get("shape", "")):
			"dogtags":
				_dogtags(ch, a)
			"scarf":
				_scarf(ch, a, false)
			"redscarf":
				_scarf(ch, a, true)
			"medals":
				_medals(ch)
			"cadetwings":
				_cadet_wings(ch)
			"mantle":
				_mantle(ch, a)
			"wings":
				_wings(ch, a, glow)
			"orbitals":
				_orbitals(ch, glow)
			"fireflies":
				_fireflies(ch, glow)
			"petals":
				_petals(ch, a)
			"raincloud":
				_raincloud(ch, a)
			"peepdrone":
				_peepdrone(ch, a)


static func _tor(ch: Chibi) -> Array:
	return ch._B["torso"]


static func _g(ch: Chibi) -> float:
	return float(ch._B["k"]) / 0.8


static func _dogtags(ch: Chibi, col: Color) -> void:
	var m := Chibi.MB.new()
	var tor := _tor(ch)
	var top: float = tor[tor.size() - 1][0]
	# (sprite-sized: a real tag would be 2 px; these read as two bright tags on the chest)
	for sx in [-1.0, 1.0]:
		Chibi._strap(m, tor, sx * 0.034 * _g(ch), top, sx * 0.006, 0.15, 0.009, col.lightened(0.1))
	Chibi._buckle(m, tor, -0.011, 0.13, 0.032, 0.046, col.lightened(0.35))
	Chibi._buckle(m, tor, 0.013, 0.122, 0.032, 0.046, col.lightened(0.55))
	m.commit(ch.torso, ch, "cos_dogtags")


static func _scarf(ch: Chibi, col: Color, tails: bool) -> void:
	var m := Chibi.MB.new()
	var tor := _tor(ch)
	var top: float = tor[tor.size() - 1][0]
	var g := _g(ch)
	var I := Transform3D.IDENTITY
	m.frustum(I, Chibi.oct(0.142 * g, 0.13 * g, 0.034, 0, 0.004), top - 0.03, Chibi.oct(0.124 * g, 0.114 * g, 0.03, 0, 0.004), top + 0.03,
		col, 2, col.lightened(0.1))
	if not tails:  # a knitted end hanging down the front
		var zf := Chibi._front_z(tor, top - 0.04) - 0.012
		m.box(Vector3(0.012, top - 0.12, zf - 0.012), Vector3(0.05, top - 0.02, zf + 0.004), col.darkened(0.08))
		m.box(Vector3(0.012, top - 0.125, zf - 0.013), Vector3(0.05, top - 0.11, zf + 0.004), col.lightened(0.2))
	m.commit(ch.torso, ch, "cos_scarf")
	if tails:  # two long tails off the back of the knot, swaying (cosmetic_fx mode 6)
		var piv := Node3D.new()
		piv.position = Vector3(0.02, top, Chibi._front_z(tor, top, 1.0) + 0.01)
		ch.torso.add_child(piv)
		var f := FxB.new()
		f.box(Vector3(0.0, 0.0, 0.0), Vector3(0.022, 0.022, 0.018), col.darkened(0.1), 0.0, 0.0)
		f.slab_tail(Vector3(0.0, -0.01, 0.01), Vector3(0.07, -0.3, 0.06), 0.034, col, 0.0)
		f.slab_tail(Vector3(-0.01, -0.01, 0.01), Vector3(-0.03, -0.26, 0.07), 0.03, col.darkened(0.12), 0.3)
		f.commit(piv, ch, "cos_scarf_tails", 6, 1.0)


static func _medals(ch: Chibi) -> void:
	var m := Chibi.MB.new()
	var tor := _tor(ch)
	var ribbons := [Color("#c0392b"), Color("#2c5aa0"), Color("#3a9a5a")]
	for i in 3:  # (sprite-sized: three ribbons and medals over the left breast, ~3 px each)
		var x := (-0.045 + (i - 1) * 0.032) * _g(ch)
		Chibi._buckle(m, tor, x, 0.205, 0.03, 0.026, ribbons[i])
		Chibi._buckle(m, tor, x, 0.172, 0.026, 0.03, Chibi.GOLD if i != 2 else Color("#c8ccd4"))
	m.commit(ch.torso, ch, "cos_medals")


static func _cadet_wings(ch: Chibi) -> void:
	var m := Chibi.MB.new()
	var tor := _tor(ch)
	var y := 0.2
	var z := Chibi._front_z(tor, y) - 0.008
	var silver := Color("#e4e8f0")
	var x0 := 0.042 * _g(ch)  # (over the right breast; sprite-sized: ~8 px across)
	m.face(Vector3(x0 - 0.01, y - 0.012, z - 0.002), Vector3(x0 + 0.01, y - 0.012, z - 0.002), Vector3(x0 + 0.01, y + 0.012, z - 0.002), Vector3(x0 - 0.01, y + 0.012, z - 0.002), Chibi.GOLD, Vector3(0, 0.3, -1))
	for sx in [-1.0, 1.0]:
		m.face(Vector3(x0 + sx * 0.006, y - 0.008, z - 0.001), Vector3(x0 + sx * 0.046, y + 0.004, z - 0.001), Vector3(x0 + sx * 0.04, y + 0.018, z - 0.001),
			Vector3(x0 + sx * 0.006, y + 0.008, z - 0.001), silver, Vector3(0, 0.3, -1))
	m.commit(ch.torso, ch, "cos_cadet_wings")


static func _mantle(ch: Chibi, col: Color) -> void:
	var m := Chibi.MB.new()
	var I := Transform3D.IDENTITY
	var B: Dictionary = ch._B
	var hw: float = float(B["sh_x"]) + 0.075
	var sy: float = B["sh_y"]
	var yb := sy - 0.06
	var bot := -0.3
	var gold := Chibi.GOLD
	var lining := col.darkened(0.45)
	# the yoke over the shoulders, the long body open at the front, a gold hem, a white fur collar
	m.frustum(I, Chibi.oct(hw * 2.0, 0.2, 0.06, 0, 0.02), yb, Chibi.oct(hw * 1.3, 0.14, 0.045, 0, 0.016), sy + 0.03, col, 2, col.lightened(0.08), [0])
	m.frustum(I, Chibi.oct(hw * 2.3, 0.26, 0.08, 0, 0.04), bot, Chibi.oct(hw * 2.0, 0.2, 0.06, 0, 0.02), yb, col, 0, Color(0, 0, 0, 0), [0, 1, 7], lining)
	m.frustum(I, Chibi.oct(hw * 2.32, 0.265, 0.08, 0, 0.04), bot - 0.004, Chibi.oct(hw * 2.31, 0.262, 0.08, 0, 0.04), bot + 0.024, gold, 0,
		Color(0, 0, 0, 0), [0, 1, 7])
	m.frustum(I, Chibi.oct(hw * 1.5, 0.17, 0.05, 0, 0.018), sy + 0.0, Chibi.oct(hw * 1.15, 0.13, 0.04, 0, 0.016), sy + 0.06, Color("#f2efe8"), 2)
	m.commit(ch.torso, ch, "cos_mantle")


static func _wings(ch: Chibi, col: Color, glow: Color) -> void:
	# One solid wing shape a side off the shoulder blades (a filled outline with a scalloped trailing edge, a
	# glowing rim round it), rising to the head's height and swept back, inside the sprite's 80 px. The first
	# cut, a fan of thin feathers at the waist, read as spikes at sprite size.
	var tor := _tor(ch)
	var y: float = float(ch._B["sh_y"]) - 0.035
	var zb := Chibi._front_z(tor, y, 1.0) + 0.012
	for sx in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(sx * 0.03, y, zb)
		ch.torso.add_child(piv)
		var f := FxB.new()
		var w := func(u: float, v: float, back: float) -> Vector3: return Vector3(sx * u, v, 0.02 + u * 0.32 + back)
		var c := Vector2(0.1, 0.07)
		var edge: Array = WING.map(func(q: Vector2) -> Vector3: return w.call(q.x, q.y, 0.0))
		f.fan(w.call(c.x, c.y, 0.0), edge, col, sx)
		# the glowing rim: a band round the outline in the wing's own plane (a bigger copy behind it covered the
		# whole wing when seen from the back)
		f.ring(edge, WING.map(func(q: Vector2) -> Vector3: return w.call(c.x + (q.x - c.x) * 1.12, c.y + (q.y - c.y) * 1.12, 0.0)), Color(glow, 0.5), sx)
		f.fan(w.call(0.07, 0.07, -0.003), WING_COVERT.map(func(q: Vector2) -> Vector3: return w.call(q.x, q.y, -0.003)), col.darkened(0.12), sx)
		f.commit(piv, ch, "cos_wing", 5, 1.0)


## The wing's outline (u out from the spine, v up; metres), leading edge up to the tip, then the feathers' scallops
## back in along the trailing edge; and the coverts' patch over the root.
const WING := [Vector2(0.0, 0.0), Vector2(0.03, 0.07), Vector2(0.08, 0.13), Vector2(0.15, 0.18), Vector2(0.22, 0.21), Vector2(0.255, 0.19),
	Vector2(0.21, 0.13), Vector2(0.235, 0.09), Vector2(0.18, 0.06), Vector2(0.2, 0.0), Vector2(0.14, 0.0), Vector2(0.15, -0.07),
	Vector2(0.09, -0.04), Vector2(0.08, -0.11), Vector2(0.03, -0.05), Vector2(0.0, 0.0)]
const WING_COVERT := [Vector2(0.0, 0.0), Vector2(0.03, 0.07), Vector2(0.08, 0.125), Vector2(0.14, 0.15), Vector2(0.15, 0.1),
	Vector2(0.12, 0.05), Vector2(0.13, 0.01), Vector2(0.07, 0.0), Vector2(0.06, -0.04), Vector2(0.0, 0.0)]


static func _orbitals(ch: Chibi, glow: Color) -> void:
	var f := FxB.new()
	for k in 3:
		var a := TAU * k / 3.0
		var p := Vector3(sin(a) * 0.36, 0.62, cos(a) * 0.36)
		f.box(p, Vector3(0.026, 0.026, 0.026), Color(glow, 0.5), k / 3.0, 0.0)
		f.box(p, Vector3(0.04, 0.012, 0.012), Color(glow.darkened(0.3), 0.5), k / 3.0, 0.0)
	f.commit(ch.body, ch, "cos_orbitals", 1, 1.4)


static func _fireflies(ch: Chibi, glow: Color) -> void:
	var f := FxB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.22, 0.42)
		var p := Vector3(sin(a) * r, rng.randf_range(0.25, 1.05), cos(a) * r)
		f.box(p, Vector3(0.011, 0.011, 0.011), Color(glow, 0.5), rng.randf(), 0.0)
	f.commit(ch.body, ch, "cos_fireflies", 2, 0.8, {"pulse": 0.6})


static func _petals(ch: Chibi, col: Color) -> void:
	var f := FxB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 12:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.14, 0.34)  # (inside the sprite: wider ones were cut at its edges)
		var p := Vector3(sin(a) * r, rng.randf_range(0.0, 1.2), cos(a) * r)
		f.box(p, Vector3(0.016, 0.006, 0.012), col if k % 3 else col.lightened(0.25), rng.randf(), p.y)
	f.commit(ch.body, ch, "cos_petals", 3, 1.0, {"span": 1.2, "base": 0.0})


static func _raincloud(ch: Chibi, col: Color) -> void:
	var f := FxB.new()
	var y := 1.3  # (just over the head and its hat: at 1.42 it was out of the sprite's frame)
	# a lumpy cluster (round from every side: puffs spread in x AND z), lit top, dark belly
	for b in [[Vector3(0, y, 0), 0.075], [Vector3(-0.085, y - 0.01, 0.015), 0.055], [Vector3(0.085, y - 0.006, -0.012), 0.058],
			[Vector3(0.01, y - 0.004, 0.07), 0.055], [Vector3(-0.01, y + 0.002, -0.07), 0.055],
			[Vector3(-0.03, y + 0.05, 0.01), 0.05], [Vector3(0.04, y + 0.04, -0.01), 0.045], [Vector3(0.0, y - 0.04, 0.0), 0.085]]:
		var c: Vector3 = b[0]
		var h: float = b[1]
		var shade := col.darkened(0.3) if c.y < y - 0.02 else (col.lightened(0.2) if c.y > y + 0.02 else col)
		f.box(c, Vector3(h, h * 0.6, h), shade, 0.0, 0.0)
	f.commit(ch.body, ch, "cos_cloud", 4, 0.6)
	# the rain: round the head (the pixel head is drawn over anything behind it), down past the shoulders
	var r := FxB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in 9:
		var sx := -1.0 if k % 2 else 1.0
		var p := Vector3(sx * rng.randf_range(0.06, 0.15), rng.randf_range(0.9, 1.24), rng.randf_range(-0.07, 0.07))
		r.box(p, Vector3(0.005, 0.02, 0.005), Color("#8ab8f0"), rng.randf(), p.y)
	r.commit(ch.body, ch, "cos_rain", 3, 2.4, {"span": 0.34, "base": 0.9})


static func _peepdrone(ch: Chibi, col: Color) -> void:
	var f := FxB.new()
	var c := Vector3(0.26, 0.92, -0.04)
	f.box(c, Vector3(0.05, 0.04, 0.045), col, 0.0, 0.0)
	for sx in [-1.0, 1.0]:
		f.box(c + Vector3(sx * 0.022, 0.03, -0.022), Vector3(0.018, 0.016, 0.012), Color.WHITE, 0.0, 0.0)
		f.box(c + Vector3(sx * 0.022, 0.03, -0.035), Vector3(0.008, 0.008, 0.004), Color("#141416"), 0.0, 0.0)
	f.box(c + Vector3(0, -0.012, -0.046), Vector3(0.022, 0.004, 0.004), Color("#a8483a"), 0.0, 0.0)
	f.box(c + Vector3(0, -0.05, 0), Vector3(0.03, 0.008, 0.03), Color(Color("#ffb040"), 0.5), 0.0, 0.0)  # the hover glow underneath
	f.commit(ch.body, ch, "cos_drone", 4, 1.0)


## A little mesh builder for the moving bits: boxes and tapered tails carrying the shader's per-primitive UV.
class FxB:
	var st := SurfaceTool.new()
	var tris := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, uv: Vector2) -> void:
		for v in [a, b, c, a, c, d]:
			st.set_color(col)
			st.set_normal(n)
			st.set_uv(uv)
			st.add_vertex(v)
		tris += 2

	## An axis-aligned box: centre, half size.
	func box(c: Vector3, h: Vector3, col: Color, phase: float, uvy: float) -> void:
		var uv := Vector2(phase, uvy)
		var x := Vector3(h.x, 0, 0)
		var y := Vector3(0, h.y, 0)
		var z := Vector3(0, 0, h.z)
		_quad(c + y - x - z, c + y + x - z, c + y + x + z, c + y - x + z, Vector3.UP, col, uv)
		_quad(c - y - x - z, c - y - x + z, c - y + x + z, c - y + x - z, Vector3.DOWN, col, uv)
		_quad(c - z - x - y, c - z + x - y, c - z + x + y, c - z - x + y, Vector3.FORWARD, col, uv)
		_quad(c + z - x - y, c + z - x + y, c + z + x + y, c + z + x - y, Vector3.BACK, col, uv)
		_quad(c - x - z - y, c - x - z + y, c - x + z + y, c - x + z - y, Vector3.LEFT, col, uv)
		_quad(c + x - z - y, c + x + z - y, c + x + z + y, c + x - z + y, Vector3.RIGHT, col, uv)

	## A flat filled shape: a triangle fan from a centre point round a closed outline (pts), facing +-Z.
	func fan(c: Vector3, pts: Array, col: Color, uvy := 0.0) -> void:
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var n := (a - c).cross(b - c).normalized()
			for v in [c, a, b]:
				st.set_color(col)
				st.set_normal(n)
				st.set_uv(Vector2(0.0, uvy))
				st.add_vertex(v)
			tris += 1

	## A band between two closed outlines with matching points (inner, outer).
	func ring(inner: Array, outer: Array, col: Color, uvy := 0.0) -> void:
		for k in inner.size() - 1:
			var a: Vector3 = inner[k]
			var b: Vector3 = inner[k + 1]
			_quad(a, b, outer[k + 1], outer[k], (b - a).cross(outer[k] - a).normalized(), col, Vector2(0.0, uvy))

	## A flat tapered strip from a to b (width w at a, a point at b), facing out of the plane it spans with Y.
	func slab_tail(a: Vector3, b: Vector3, w: float, col: Color, phase: float, uvy := 0.0) -> void:
		var d := b - a
		var side := d.cross(Vector3.FORWARD if absf(d.normalized().dot(Vector3.FORWARD)) < 0.9 else Vector3.UP).normalized() * w * 0.5
		var n := d.cross(side).normalized()
		_quad(a - side, a + side, b + side * 0.3, b - side * 0.3, n, col, Vector2(phase, uvy))

	func commit(parent: Node3D, ch: Chibi, name: String, mode: int, speed: float, extra := {}) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = name
		mi.mesh = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = FX_SHADER
		mat.set_shader_parameter("mode", mode)
		mat.set_shader_parameter("speed", speed)
		for k in extra:
			mat.set_shader_parameter(k, extra[k])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		ch.tri_count += tris
		return mi
