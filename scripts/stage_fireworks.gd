extends Node3D
## A SHOW'S FIREWORKS for a cutscene (the Developer 2026-12-15: "then add some fireworks going off , etc"): shells bursting in
## the sky, fountains of sparks at a stage's edge and confetti, every spark placed from the scene's clock (tick), so a frame
## is the same whether it's played or sought to. Read from the cutscene's file by CutsceneStage:
##   "fireworks": [{"t" (the burst), "at": [x, h, z], "r": m, "col", "col2", "kind": "peony" / "ring" / "willow"}]
##   "fountains": [{"t", "dur", "at": [x, h, z], "h": m, "col"}]
##   "confetti": [{"t", "dur", "at": [x, h, z] (its floor's middle), "size": [w, height, d], "n"}]

const RISE := 0.9  # s a shell climbs before it bursts
const LIFE := {"peony": 2.0, "ring": 1.8, "willow": 3.2}
const STARS := {"peony": 130, "ring": 56, "willow": 90}
const TRAIL := {"peony": 5, "ring": 5, "willow": 11}
const TRAIL_DT := {"peony": 0.035, "ring": 0.035, "willow": 0.06}
const CONFETTI := ["#ff4d5e", "#ffd23c", "#4fd1ff", "#7dff8a", "#ff8af0", "#ffffff"]

var cs: Cutscene
var _shells: Array = []
var _fountains: Array = []
var _confetti: Array = []


func setup(p_cs: Cutscene) -> void:
	cs = p_cs
	var dot := GradientTexture2D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 1.0])
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_texture = dot
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.billboard_keep_scale = true
	glow.vertex_color_use_as_albedo = true
	glow.disable_fog = true
	var paper := StandardMaterial3D.new()
	paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.vertex_color_use_as_albedo = true
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	var i := 0
	for f: Dictionary in cs.data.get("fireworks", []):
		var kind := String(f.get("kind", "peony"))
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * (i + 1)
		var dirs := PackedVector3Array()
		var tilt := Basis.from_euler(Vector3(rng.randf_range(0.9, 1.9), rng.randf_range(-0.6, 0.6), 0.0))
		for k in int(STARS[kind]):
			var d := Vector3.ZERO
			if kind == "ring":
				var an := TAU * float(k) / float(STARS[kind])
				d = tilt * Vector3(cos(an), 0.0, sin(an))
			else:
				var z := 1.0 - 2.0 * (float(k) + 0.5) / float(STARS[kind])
				var an := float(k) * 2.39996
				d = Vector3(sqrt(1.0 - z * z) * cos(an), z, sqrt(1.0 - z * z) * sin(an)) * rng.randf_range(0.86, 1.06)
			dirs.append(d)
		_shells.append({"f": f, "kind": kind, "dirs": dirs, "at": cs.world(Cutscene._v3(f["at"])), "mm": _mm(glow, dirs.size() * int(TRAIL[kind]), 1.0),
			"light": _light(Color.html(String(f.get("col", "#ffd27a"))), 170.0)})
		i += 1
	for f: Dictionary in cs.data.get("fountains", []):
		_fountains.append({"f": f, "at": cs.world(Cutscene._v3(f["at"])), "mm": _mm(glow, 170 * 3, 1.0), "light": _light(Color(1.0, 0.75, 0.4), 7.0)})
	for f: Dictionary in cs.data.get("confetti", []):
		_confetti.append({"f": f, "at": cs.world(Cutscene._v3(f["at"])), "mm": _mm(paper, int(f.get("n", 300)), 0.075)})


func _mm(mat: Material, n: int, size: float) -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (1.0 if mat is StandardMaterial3D and (mat as StandardMaterial3D).billboard_mode != 0 else 1.6))
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -400, -400), Vector3(800, 800, 800))
	mi.visible = false
	add_child(mi)
	return mi


func _light(col: Color, reach: float) -> OmniLight3D:
	var ol := OmniLight3D.new()
	ol.light_color = col
	ol.omni_range = reach
	ol.visible = false
	add_child(ol)
	return ol


static func _put(b: PackedFloat32Array, i: int, p: Vector3, s: float, c: Color) -> void:
	var o := i * 16
	b[o] = s
	b[o + 3] = p.x
	b[o + 5] = s
	b[o + 7] = p.y
	b[o + 10] = s
	b[o + 11] = p.z
	b[o + 12] = c.r
	b[o + 13] = c.g
	b[o + 14] = c.b
	b[o + 15] = c.a


func tick(t: float) -> void:
	for sh: Dictionary in _shells:
		_shell(sh, t - float(sh["f"]["t"]))
	for fo: Dictionary in _fountains:
		_fountain(fo, t)
	for co: Dictionary in _confetti:
		_paper(co, t)


func _shell(sh: Dictionary, age: float) -> void:
	var kind: String = sh["kind"]
	var life := float(LIFE[kind])
	var mi: MultiMeshInstance3D = sh["mm"]
	var li: OmniLight3D = sh["light"]
	mi.visible = age > -RISE and age < life
	li.visible = age >= 0.0 and age < 0.9
	if not mi.visible:
		return
	var f: Dictionary = sh["f"]
	var at: Vector3 = sh["at"]
	mi.global_position = at
	var n := mi.multimesh.instance_count
	var b := PackedFloat32Array()
	b.resize(n * 16)
	var col := Color.html(String(f.get("col", "#ffd27a")))
	if age < 0.0:  # (the climb: a bright head and the sparks falling off it)
		var up := float(f["at"][1])
		for k in mini(n, 16):
			var u := clampf((age + RISE) / RISE - float(k) * 0.02, 0.0, 1.0)
			_put(b, k, Vector3(sin(u * 9.0) * 0.4, -up * (1.0 - u) * (1.0 - u), 0.0), 1.5 - float(k) * 0.07, Color(1.0, 0.8, 0.5, 0.75 * (1.0 - float(k) / 16.0)))
		mi.multimesh.buffer = b
		return
	li.global_position = at
	li.light_energy = 14.0 * exp(-4.5 * age)
	var col2 := Color.html(String(f.get("col2", f.get("col", "#ffd27a"))))
	var r := float(f.get("r", 15.0))
	var drag := 1.7 if kind == "willow" else 3.0
	var grav := 5.5 if kind == "willow" else 3.2
	var tr := int(TRAIL[kind])
	var dt := float(TRAIL_DT[kind])
	var dirs: PackedVector3Array = sh["dirs"]
	var fade := clampf((life - age) / (life * 0.55), 0.0, 1.0)
	for k in dirs.size():
		var c := col if k % 3 != 0 else col2
		var tw := 1.0 if age < life * 0.5 else 0.55 + 0.45 * sin(age * 31.0 + float(k) * 2.1)  # (crackling as it dies)
		for j in tr:
			var a := age - float(j) * dt
			if a < 0.0:
				continue
			var p := dirs[k] * r * (1.0 - exp(-drag * a)) + Vector3(0.0, -0.5 * grav * a * a, 0.0)
			var w := 1.0 - float(j) / float(tr)
			var hot := c.lerp(Color.WHITE, clampf(0.75 - age * 1.8, 0.0, 0.75) if j == 0 else 0.0)
			_put(b, k * tr + j, p, (1.35 if j == 0 else 0.95) * (0.5 + 0.5 * w), Color(hot.r, hot.g, hot.b, fade * w * tw))
	mi.multimesh.buffer = b


func _fountain(fo: Dictionary, t: float) -> void:
	var f: Dictionary = fo["f"]
	var t0 := float(f["t"])
	var dur := float(f.get("dur", 3.0))
	var mi: MultiMeshInstance3D = fo["mm"]
	var li: OmniLight3D = fo["light"]
	mi.visible = t >= t0 and t < t0 + dur + 1.0
	li.visible = t >= t0 and t < t0 + dur
	if not mi.visible:
		return
	mi.global_position = fo["at"]
	li.global_position = (fo["at"] as Vector3) + Vector3(0, 0.9, 0.2)
	li.light_energy = 1.6 + 0.5 * sin(t * 37.0) + 0.3 * sin(t * 23.0)
	var col := Color.html(String(f.get("col", "#ffc35a")))
	var v0 := sqrt(2.0 * 9.8 * float(f.get("h", 2.2)))
	var n := mi.multimesh.instance_count / 3
	var life := 2.0 * v0 / 9.8 * 0.72
	var b := PackedFloat32Array()
	b.resize(mi.multimesh.instance_count * 16)
	for k in n:
		var born := floorf((t - t0) / life - float(k) / n) * life + float(k) / n * life  # (each spark again and again, a life apart)
		if born < 0.0 or born > dur:
			continue
		var cyc := born * 13.7 + float(k)
		var an := fposmod(sin(cyc * 12.9898) * 43758.5453, 1.0) * TAU
		var sp := fposmod(sin(cyc * 78.233) * 12543.123, 1.0)
		var v := Vector3(cos(an) * sp * 0.9, v0 * (0.72 + 0.28 * fposmod(sp * 7.3, 1.0)), sin(an) * sp * 0.9)
		for j in 3:
			var a := t - t0 - born - float(j) * 0.022
			if a < 0.0:
				continue
			var fd := clampf(1.0 - a / life, 0.0, 1.0)
			_put(b, k * 3 + j, v * a + Vector3(0, -4.9 * a * a, 0), 0.085 * (1.0 - 0.25 * j), Color(1.0, lerpf(col.g, 1.0, fd * 0.5), lerpf(col.b, 0.9, fd * 0.5), fd * (1.0 - 0.3 * j)))
	mi.multimesh.buffer = b


func _paper(co: Dictionary, t: float) -> void:
	var f: Dictionary = co["f"]
	var t0 := float(f["t"])
	var dur := float(f.get("dur", 5.0))
	var mi: MultiMeshInstance3D = co["mm"]
	var sz: Array = f.get("size", [8, 7, 6])
	var fall := float(sz[1]) / 1.25  # (s from the top to the floor)
	mi.visible = t >= t0 and t < t0 + dur + fall
	if not mi.visible:
		return
	mi.global_position = co["at"]
	var mm := mi.multimesh
	for k in mm.instance_count:
		var r1 := fposmod(sin(float(k) * 12.9898) * 43758.5453, 1.0)
		var r2 := fposmod(sin(float(k) * 78.233) * 12543.123, 1.0)
		var r3 := fposmod(sin(float(k) * 39.425) * 24634.635, 1.0)
		var cyc := floorf((t - t0) / fall - r3)
		var born := (cyc + r3) * fall
		if cyc < 0.0 or born > dur:
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
			continue
		var a := t - t0 - born
		var p := Vector3((r1 - 0.5) * float(sz[0]) + sin(a * 1.9 + r2 * TAU) * 0.35, float(sz[1]) - 1.25 * a, (r2 - 0.5) * float(sz[2]) + cos(a * 1.5 + r1 * TAU) * 0.3)
		mm.set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(a * (2.0 + 3.0 * r1), r2 * TAU + a * 1.4, a * (1.0 + 3.0 * r3))), p))
		mm.set_instance_color(k, Color.html(CONFETTI[k % CONFETTI.size()]))
