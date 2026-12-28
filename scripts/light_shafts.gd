class_name LightShafts
extends MultiMeshInstance3D
## LIGHT SHAFTS (Game.GFX "shafts"; the Developer 2026-11-11: "what about lighting like godrays or something"):
## a handful of faint beams of light falling through breaks in a grey deck (Weather's overcast / storm skies only),
## slanted along the sun's direction (BETA CLARITY's low side sun when it's on). Fake: no volumetric fog, no
## screen-space rays (the sun is hidden under the deck); one MultiMesh of soft open cylinders, one draw,
## shaders/light_shaft.gdshader. No shadows, no per-frame allocation.
##
## Where: procedural, from the cloud deck itself. The deck's frame (world xz + the wind's drift: the same frame as
## the cloud shadows on the ground) is cut into CELL m cells; a seeded few hold a break, the beam's foot where the
## break's light lands (the ground there lit by Weather.cloud_shade_at scores higher). Every PICK_S s the best
## SLOTS within RANGE m of the viewer (nearer and ahead of the camera better, the beams already up kept) are shown;
## a beam joining or leaving fades over FADE_S s. They drift with the deck. Data: the weather spec's "shafts"
## (a strength, 0 none; default 1) and "shafts_at" ([[x, z], ...]: beams' feet at the mission's start, always
## kept while in range: a map's art-directed ones).
## --gfx=shafts:off|on for an A/B (not saved). Weather owns it (Weather._shafts / follow).

const SLOTS := 8
const CELL := 2000.0
const DENSITY := 0.35  # (a cell's chance of a break)
const RANGE := 7500.0
const DECK := 1600.0  # m above sea level: the grey deck's base (weather.gdshaderinc's cloud shadow puts it there too)
const PICK_S := 0.5
const FADE_S := 4.0
const STRENGTH := 0.5
const MAX_AHEAD := 4  # (at most this many of the picked beams ahead of the camera: never a sheet of overlapping streaks)
const NONE := Vector2i(-2147483648, 0)

var weather: Weather
var _fixed: Array = []  # [Vector2 in the cloud frame (the foot at the start + the drift then)]
var _key: Array[Vector2i] = []
var _a := PackedFloat32Array()
var _target := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _k := PackedFloat32Array()
var _pick_t := 0.0
var _snap_now := false
var _snap := true  # (the first pick: the beams already there, no fade-in at the start)
var _mat: ShaderMaterial
var _fwd2 := Vector2(0, -1)
# (_pick's scratch, kept: no allocation per pick)
var _best_key: Array[Vector2i] = []
var _best_s := PackedFloat32Array()
var _best_a := PackedFloat32Array()
var _log := "--shaftlog" in OS.get_cmdline_user_args()  # (tests: SHAFTS lines, each pick's beams)
## tests (with --prof): --shafts-ab draws the beams and none in turns of 20 frames, the world view's GPU time averaged
## for each (the first frames after a flip left out), so the cost is read off the same moment. SHAFTSAB lines.
var _ab := "--shafts-ab" in OS.get_cmdline_user_args()
var _ab_f := 0
var _ab_sum := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])  # off ms, frames, on ms, frames
var _ab_t := 0.0


static func on() -> bool:
	return String(Game.gfx_sel.get("shafts", "off")) == "on"


func setup(w: Weather, spec: Dictionary) -> void:
	weather = w
	name = "LightShafts"
	var d0: Vector2 = w._drift
	for p in spec.get("shafts_at", []):
		_fixed.append(Vector2(float(p[0]), float(p[1])) + d0)
	for arg in OS.get_cmdline_user_args():  # (tests: --shafts-at=x,z[;x,z]: beams' feet, as the spec's shafts_at)
		if arg.begins_with("--shafts-at="):
			for pt in arg.substr(12).split(";"):
				_fixed.append(Vector2(float(pt.get_slice(",", 0)), float(pt.get_slice(",", 1))) + d0)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/light_shaft.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _cylinder()
	mm.instance_count = SLOTS
	multimesh = mm
	material_override = _mat
	layers = Weather.RAIN_LAYER  # (the main sensor and the chase view; the small sensors don't draw it)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))  # (the beams drift in the shader)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_key.resize(SLOTS)
	_a.resize(SLOTS)
	_target.resize(SLOTS)
	_seed.resize(SLOTS)
	_k.resize(SLOTS)
	_best_key.resize(SLOTS)
	_best_s.resize(SLOTS)
	_best_a.resize(SLOTS)
	for i in SLOTS:
		_key[i] = NONE
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_pick_t = 0.25  # (the first pick once the camera's in place)
	_snap = true


## The sky's light on the beams, and how strong (Weather._shafts, after any change of sky, tier or setting).
func refresh(k: float) -> void:
	var sc: Color = weather._sun.light_color
	var fogc: Color = weather._env.fog_light_color
	_mat.set_shader_parameter("tint", sc.lerp(fogc, 0.35).lerp(Color(1.0, 0.97, 0.9), 0.25))
	_mat.set_shader_parameter("strength", STRENGTH * k)
	for i in SLOTS:  # (a new sun direction: the beams placed afresh)
		_key[i] = NONE
		_a[i] = 0.0
		_target[i] = 0.0
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))
	_pick_t = 0.25  # (the first pick once the camera's in place)
	_snap = true


## Each frame (Weather.follow): `pos` the viewer (world).
func follow(pos: Vector3, dt: float) -> void:
	position = -Game.origin  # (world -> render space: the beams are placed in world terms)
	if _ab:
		_ab_tick(dt)
	_pick_t -= dt
	if _pick_t <= 0.0:
		_pick_t = PICK_S
		_pick(pos)
		_snap_now = _snap
		_snap = false
	var step := 1.0 if _snap_now else dt / FADE_S
	_snap_now = false
	for i in SLOTS:
		if _a[i] == _target[i]:
			continue
		_a[i] = move_toward(_a[i], _target[i], step)
		var a := _a[i]
		multimesh.set_instance_custom_data(i, Color(a * a * (3.0 - 2.0 * a), _seed[i], _k[i], 0))
		if a <= 0.0 and _target[i] <= 0.0:
			_key[i] = NONE
			multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))


func _pick(pos: Vector3) -> void:
	var sd: Vector3 = weather._sun.global_transform.basis.z.normalized()
	if sd.y < 0.08:
		for i in SLOTS:
			_target[i] = 0.0
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		var f := -cam.global_transform.basis.z
		if Vector2(f.x, f.z).length() > 0.05:
			_fwd2 = Vector2(f.x, f.z).normalized()
	var drift: Vector2 = weather._drift
	var p2 := Vector2(pos.x, pos.z)
	var qc := p2 + drift
	for j in SLOTS:
		_best_key[j] = NONE
		_best_s[j] = 0.0
	var n := int(ceil(RANGE / CELL))
	var cx := int(floor(qc.x / CELL))
	var cz := int(floor(qc.y / CELL))
	for iz in range(cz - n, cz + n + 1):
		for ix in range(cx - n, cx + n + 1):
			var key := Vector2i(ix, iz)
			if _h(key, 0) > DENSITY:
				continue
			_consider(key, _cell_q(key), p2, drift, sd)
	for j in _fixed.size():
		_consider(Vector2i(-1000000 - j, 0), _fixed[j], p2, drift, sd)
	var n_ahead := 0
	for j in SLOTS:
		if _best_key[j] != NONE and _best_a[j] > 0.4:
			n_ahead += 1
			if n_ahead > MAX_AHEAD:
				_best_key[j] = NONE
	# keep the slots still chosen; fade out the rest; the new ones into free slots
	for i in SLOTS:
		if _key[i] != NONE:
			_target[i] = 1.0 if _best_key.has(_key[i]) else 0.0
	for j in SLOTS:
		var k: Vector2i = _best_key[j]
		if k == NONE or _key.has(k):
			continue
		for i in SLOTS:
			if _key[i] == NONE:
				_place(i, k, sd, drift)
				break
	if _log:
		var t := ""
		for i in SLOTS:
			if _key[i] != NONE:
				var q: Vector2 = _fixed[-1000000 - _key[i].x] if _key[i].x <= -1000000 else _cell_q(_key[i])
				t += " [%.0f,%.0f a%.2f>%.0f]" % [q.x - drift.x, q.y - drift.y, _a[i], _target[i]]
		LogBatch.out("SHAFTS at %.0f,%.0f sun %.2f,%.2f,%.2f:%s" % [pos.x, pos.z, sd.x, sd.y, sd.z, t])


func _ab_tick(dt: float) -> void:
	_ab_t += dt
	_ab_f += 1
	var on := (_ab_f / 20) % 2 == 1
	if _ab_f % 20 == 0:
		multimesh.visible_instance_count = -1 if on else 0
	elif _ab_f % 20 >= 4 and _ab_t > 3.0:
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		var i := 2 if on else 0
		_ab_sum[i] += ms
		_ab_sum[i + 1] += 1.0
	if _ab_f % 300 == 0 and _ab_sum[1] > 0.0 and _ab_sum[3] > 0.0:
		LogBatch.out("SHAFTSAB world GPU: off %.3f ms (%d)  on %.3f ms (%d)  cost %+.3f ms" % [_ab_sum[0] / _ab_sum[1], int(_ab_sum[1]),
			_ab_sum[2] / _ab_sum[3], int(_ab_sum[3]), _ab_sum[2] / _ab_sum[3] - _ab_sum[0] / _ab_sum[1]])


## A cell's break (the beam's foot) in the cloud frame.
func _cell_q(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.1 + 0.8 * _h(key, 1), 0.1 + 0.8 * _h(key, 2))) * CELL


func _consider(key: Vector2i, q: Vector2, p2: Vector2, drift: Vector2, sd: Vector3) -> void:
	var g := q - drift
	var d := g - p2
	var dist := d.length()
	if dist > RANGE:
		return
	# (lit ground under a break scores higher: the beam lands where the cloud shadow has a gap)
	var lit := 1.0
	var cz: float = weather._cs.z
	if cz > 0.0:
		lit = clampf((weather.cloud_shade_at(Vector3(g.x, 0.0, g.y)) - (1.0 - cz)) / cz, 0.0, 1.0)
	# (seen: the beam's bulk a quarter of the way up, toward the sun from its foot; ahead of the camera better, too near
	# or too far worse)
	var mid := g + Vector2(sd.x, sd.z) / sd.y * (DECK * 0.25) - p2
	var ahead := _fwd2.dot(mid.normalized())
	var s := (0.3 + 0.7 * lit) * (1.0 + 2.5 * maxf(ahead, -0.3)) * smoothstep(900.0, 2200.0, mid.length()) / (1.0 + dist / 5000.0)
	# (one seen near end-on, along the sun's line, is faded out by the shader: a slot better spent on one seen side-on)
	var m3 := Vector3(mid.x, DECK * 0.25, mid.y).normalized()
	s *= 1.0 - 0.85 * smoothstep(0.6, 0.88, absf(m3.dot(sd)))
	if key.x <= -1000000:
		s += 10.0  # (a map's own beams: always, while in range)
	if _key.has(key):
		s *= 1.35  # (one already up stays rather than swap for a near equal)
	for j in SLOTS:
		if s > _best_s[j]:
			for m in range(SLOTS - 1, j, -1):
				_best_s[m] = _best_s[m - 1]
				_best_a[m] = _best_a[m - 1]
				_best_key[m] = _best_key[m - 1]
			_best_s[j] = s
			_best_a[j] = ahead
			_best_key[j] = key
			return


func _place(i: int, key: Vector2i, sd: Vector3, drift: Vector2) -> void:
	var q: Vector2 = _fixed[-1000000 - key.x] if key.x <= -1000000 else _cell_q(key)
	var g := q - drift
	var foot := Terrain.surface(g.x, g.y) - 30.0
	var r := lerpf(300.0, 680.0, _h(key, 3))
	var axis := sd * ((DECK - foot) / sd.y)
	_key[i] = key
	_seed[i] = _h(key, 4)
	_k[i] = lerpf(0.45, 1.0, _h(key, 6))  # (each beam its own strength: never an even row of searchlights)
	_target[i] = 1.0
	multimesh.set_instance_transform(i, Transform3D(Basis(Vector3(r, 0, 0), axis, Vector3(0, 0, r * lerpf(0.7, 1.3, _h(key, 5)))), Vector3(q.x, foot, q.y)))
	multimesh.set_instance_custom_data(i, Color(0, _seed[i], _k[i], 0))


## 0..1, the same on every machine for a cell and a salt.
static func _h(key: Vector2i, salt: int) -> float:
	var x := (key.x * 73856093) ^ (key.y * 19349663) ^ (salt * 83492791)
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x = (x >> 16) ^ x
	return float(x & 0xFFFF) / 65535.0


## A unit open cylinder along +y (0..1), 16 sides, the top a little wider than the foot (the light spreading from the break); uv x round it, y up it.
static func _cylinder() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	const SIDES := 16
	for s in SIDES + 1:
		var a := TAU * float(s) / SIDES
		var c := Vector3(cos(a), 0.0, sin(a))
		for y in [0.0, 1.0]:
			verts.append(c * (1.0 if y == 0.0 else 1.45) + Vector3(0, y, 0))
			norms.append(c)
			uvs.append(Vector2(float(s) / SIDES, y))
	for s in SIDES:
		var b := s * 2
		idx.append_array([b, b + 2, b + 1, b + 1, b + 2, b + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
