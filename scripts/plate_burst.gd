class_name PlateBurst
extends Node3D
## A Type-92 reactive plate going off (the Developer 2026-11-20: "give the reactive plates a bit more distinct plate effect";
## "check the graphics and improve"; "still solid orange, improve the explosion graphics"). An explosive plate blown off the
## shield's face, drawn from the face outward along `fwd`:
##   the flash      a white-hot core, soft-edged, at the plate, gone in FLASH_T, with a hard orange light
##   the fire       FIRE ragged fireball puffs (the battle effects' own: DefenceFxS.rich_billboard on assets/fx/smoke_atlas.png,
##                  hot white-yellow cores cooling to orange and red, torn edges) driven out of the face into what struck,
##                  staggered so the blast rolls forward, each swelling and burning out in its own time
##   the smoke      SMOKE billowing grey-brown puffs (the same shader, mixed) left where it went off, swelling, rising, tearing
##                  apart as they thin (SMOKE_T)
##   the wave       a soft round shockwave, a pale ripple of heat and dust racing out from the plate (RING_T)
##   the fragments  FRAGS thin jagged shards of the plate's dark armour flung out radially, red-hot only for a moment
##                  (FRAG_HOT), each with a short spark trail that fades with the glow
## (GPT check 2026-11-20: the first pass read as an energy-shield hit: the ring too big and clean, the flash washing the
## machine out, the fragments floating dots. The second's flat-coloured cone and blob read as "solid orange"; then "what
## about the hexagon and solid orange chunks ... can you improve those": the hex line and the glowing boxes gone too.)
## Cosmetic only, each machine its own (ShieldBlock.plate_fire); freed after LIFE s. No shadows; the puffs are two
## MultiMesh draws: nothing on the frame.

const FLASH_T := 0.1
const RING_T := 0.28
const FRAG_HOT := 0.35  # s the shards glow before they're just dark metal
const SMOKE_T := 2.6
const LIFE := 2.9
const FIRE := 12
const SMOKE := 7
const FRAGS := 7
const G := 30.0
const DefenceFxS := preload("res://scripts/defence_fx.gd")  # (the battle effects' rich puffs: rich_billboard)

static var _soft: GradientTexture2D  # (a round soft dot: the flash)
static var _wave_tex: GradientTexture2D  # (a soft ring: the shockwave)
static var _fire_mat: ShaderMaterial
static var _smoke_mat: ShaderMaterial

var t := 0.0
var _flash: MeshInstance3D
var _flash_m: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_m: StandardMaterial3D
var _light: OmniLight3D
var _fire_mm: MultiMesh
var _smoke_mm: MultiMesh
var _fire: Array = []  # [start, life, at, drift, size0, size1]
var _smoke: Array = []  # [start, life, at, drift, size0, size1]
var _frags: Array = []  # [MeshInstance3D, vel, spin, streak]
var _frag_m: StandardMaterial3D
var _fleck_m: StandardMaterial3D


## At `at` (the render frame: the shield face), blowing out along `fwd` (unit).
static func spawn(parent: Node, at: Vector3, fwd: Vector3) -> PlateBurst:
	if parent == null:
		return null
	var b := PlateBurst.new()
	parent.add_child(b)
	var up := Vector3.UP if absf(fwd.y) < 0.95 else Vector3.FORWARD
	b.global_transform = Transform3D(Basis.looking_at(fwd, up), at)  # (-z out of the face)
	b._build()
	return b


static func _soft_tex() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.7))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


static func _wave_texture() -> GradientTexture2D:
	if _wave_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 0.8, 0.92, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
		_wave_tex = GradientTexture2D.new()
		_wave_tex.gradient = g
		_wave_tex.fill = GradientTexture2D.FILL_RADIAL
		_wave_tex.fill_from = Vector2(0.5, 0.5)
		_wave_tex.fill_to = Vector2(1.0, 0.5)
		_wave_tex.width = 128
		_wave_tex.height = 128
	return _wave_tex


## The puffs' draw: n camera-facing quads, each's life in its colour's alpha (the shader reads it: 1 fresh .. 0 spent).
func _puffs(mat: ShaderMaterial, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-40, -40, -60), Vector3(80, 80, 100))
	add_child(mmi)
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
		mm.set_instance_color(i, Color(1, 1, 1, 0))
	return mm


## One set of the burst's materials kept alive: a StandardMaterial3D's shader goes with the last material of its kind, so
## each burst compiled its four again, 44-53 ms on the main thread (docs/perf_audit.md 2026-12-11).
static var _kept: Array = []


## For main._warmup (scripts/warmup.gd): the set made at the mission's load.
static func warm_items() -> Array:
	if _kept.is_empty():
		var b := PlateBurst.new()
		b._make_mats()
		b.free()
	var q := QuadMesh.new()
	return [[q, _kept[0]], [q, _kept[1]], [PrismMesh.new(), _kept[2]], [BoxMesh.new(), _kept[3]],
		[q, _fire_mat, true, false, true], [q, _smoke_mat, true, false, true]]


func _make_mats() -> void:
	if _fire_mat == null:
		_fire_mat = DefenceFxS.rich_billboard("blend_add", 1.0, Color(1.0, 0.72, 0.38, 0.95))
		_smoke_mat = DefenceFxS.rich_billboard("blend_mix", 0.0, Color(0.36, 0.32, 0.28, 0.7))
	_flash_m = StandardMaterial3D.new()
	_flash_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_m.albedo_texture = _soft_tex()
	_flash_m.albedo_color = Color(1.0, 0.97, 0.9, 1.0)
	_flash_m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flash_m.no_depth_test = true  # (a tenth of a second: it blooms over the machine's own body, which hides the face from the chase camera)
	_flash_m.render_priority = 1
	_ring_m = StandardMaterial3D.new()
	_ring_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ring_m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_m.albedo_texture = _wave_texture()
	_ring_m.albedo_color = Color(1.0, 0.92, 0.8, 0.45)
	_frag_m = StandardMaterial3D.new()
	_frag_m.albedo_color = Color(0.2, 0.21, 0.23)  # (the plate's armour: dark steel, lit)
	_frag_m.metallic = 0.7
	_frag_m.roughness = 0.45
	_frag_m.emission_enabled = true
	_frag_m.emission = Color(1.0, 0.32, 0.08)
	_frag_m.emission_energy_multiplier = 1.6
	_fleck_m = StandardMaterial3D.new()
	_fleck_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fleck_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fleck_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fleck_m.albedo_color = Color(1.0, 0.7, 0.35, 0.7)
	if _kept.is_empty():
		_kept = [_flash_m, _ring_m, _frag_m, _fleck_m]


func _build() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_make_mats()
	# The flash: a white-hot core at the plate.
	_flash = MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(1, 1)
	_flash.mesh = fq
	_flash.material_override = _flash_m
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.position = Vector3(0, 0, -1.0)
	_flash.scale = Vector3.ONE * 5.0
	add_child(_flash)
	# The ring: the plate's outline.
	_ring = MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(1, 1)
	_ring.mesh = rq
	_ring.material_override = _ring_m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0, 0, -0.8)
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.3)
	_light.light_energy = 14.0
	_light.omni_range = 40.0
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0, -3.0)
	add_child(_light)
	# The fire: puffs driven out of the face along -z, the first ones hottest and nearest, the blast rolling on.
	_fire_mm = _puffs(_fire_mat, FIRE)
	for i in FIRE:
		var k := float(i) / float(FIRE - 1)
		var at := Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 1.2), -1.5 - k * 3.0)
		var drift := Vector3(randf_range(-3.0, 3.0), randf_range(0.0, 4.0), -randf_range(10.0, 22.0) * (0.6 + k))
		_fire.append([k * 0.07, randf_range(0.35, 0.6), at, drift, randf_range(2.6, 3.6), randf_range(7.0, 11.0) * (0.8 + 0.5 * k)])
	# The smoke: billowing where it went off and along the blast, a moment after.
	_smoke_mm = _puffs(_smoke_mat, SMOKE)
	for i in SMOKE:
		var at := Vector3(randf_range(-1.5, 1.5), randf_range(-0.5, 1.5), -randf_range(1.0, 7.0))
		var drift := Vector3(randf_range(-1.0, 1.0), randf_range(1.5, 3.5), -randf_range(0.5, 2.5))
		_smoke.append([0.08 + i * 0.05, SMOKE_T * randf_range(0.75, 1.0), at, drift, randf_range(3.0, 4.0), randf_range(9.0, 13.0)])
	# The fragments: bits of the plate, dark metal edged hot, each trailing a streak.
	var sm := BoxMesh.new()
	sm.size = Vector3(0.05, 0.05, 1.0)
	for i in FRAGS:
		var bm := PrismMesh.new()  # (a jagged triangular shard of the plate)
		bm.left_to_right = randf()
		bm.size = Vector3(randf_range(0.35, 0.8), randf_range(0.4, 0.9), 0.06)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = _frag_m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		add_child(mi)
		var fl := MeshInstance3D.new()
		fl.mesh = sm
		fl.material_override = _fleck_m
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.top_level = true
		add_child(fl)
		mi.global_transform = Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, 0)), global_position)
		var a := TAU * (float(i) + randf_range(-0.3, 0.3)) / float(FRAGS)  # (radially round the plate, and out)
		var out := global_transform.basis * Vector3(cos(a) * 0.9, sin(a) * 0.9 + 0.2, -0.8)
		_frags.append([mi, out.normalized() * randf_range(28.0, 46.0) + Vector3.UP * 4.0,
			Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14)), fl])


## A puff's state now: placed and sized along its drift (easing out), its life left in the alpha.
func _puff_tick(mm: MultiMesh, list: Array, up_local: Vector3) -> void:
	for i in list.size():
		var p: Array = list[i]
		var k := (t - float(p[0])) / float(p[1])
		if k < 0.0 or k >= 1.0:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
			mm.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var e := 1.0 - pow(1.0 - k, 2.5)
		var life := float(p[1])
		var pos: Vector3 = (p[2] as Vector3) + (p[3] as Vector3) * life * e * 0.5 + up_local * k * k * 2.0
		var sz := lerpf(float(p[4]), float(p[5]), e)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), pos))
		mm.set_instance_color(i, Color(1, 1, 1, 1.0 - k))


func _process(dt: float) -> void:
	t += dt
	var up_local := global_transform.basis.inverse() * Vector3.UP
	# The flash: full, then gone fast.
	var kf := clampf(t / FLASH_T, 0.0, 1.0)
	_flash_m.albedo_color.a = 1.0 - kf * kf
	_flash.scale = Vector3.ONE * (5.0 + 2.5 * kf)
	_flash.visible = kf < 1.0
	_light.light_energy = 14.0 * pow(1.0 - clampf(t / 0.3, 0.0, 1.0), 2.0)
	_light.visible = t < 0.3
	# The ring: thin, just past the plate, gone.
	var kr := clampf(t / RING_T, 0.0, 1.0)
	_ring.scale = Vector3.ONE * (3.0 + 22.0 * (1.0 - pow(1.0 - kr, 2.0)))
	_ring_m.albedo_color.a = 0.45 * (1.0 - kr) * (1.0 - kr)
	_ring.visible = kr < 1.0
	# The fire and the smoke.
	_puff_tick(_fire_mm, _fire, up_local)
	_puff_tick(_smoke_mm, _smoke, up_local)
	# The fragments: flying, tumbling, cooling, each with its streak.
	var cool := clampf(t / FRAG_HOT, 0.0, 1.0)
	_frag_m.emission_energy_multiplier = 1.6 * (1.0 - cool) * (1.0 - cool)
	_fleck_m.albedo_color.a = 0.7 * (1.0 - cool)
	for f in _frags:
		var mi: MeshInstance3D = f[0]
		var v: Vector3 = f[1]
		v.y -= G * dt
		v *= 1.0 - 0.6 * dt  # (the air slows the small bits)
		f[1] = v
		var sp: Vector3 = f[2]
		mi.global_transform = Transform3D(mi.global_transform.basis.rotated(Vector3(1, 0, 0), sp.x * dt).rotated(Vector3(0, 1, 0), sp.y * dt).rotated(Vector3(0, 0, 1), sp.z * dt).orthonormalized(),
			mi.global_position + v * dt)
		var fl: MeshInstance3D = f[3]
		var spd := v.length()
		fl.visible = cool < 1.0 and spd > 1.0
		if fl.visible:
			var up2 := Vector3.UP if absf(v.normalized().y) < 0.95 else Vector3.RIGHT
			var ln := clampf(spd * 0.05, 0.3, 2.0)  # (a short spark trail, as long as its speed)
			fl.global_transform = Transform3D(Basis.looking_at(v, up2).scaled(Vector3(1, 1, ln)), mi.global_position - v.normalized() * ln * 0.5)
	if t >= LIFE:
		queue_free()
