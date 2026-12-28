class_name PaintSplats
extends Node3D
## Paint splats for Prologue II's marker-round exercise (scripts/prologue.gd): bright blobs where
## the paint rounds burst. Cheap: the ground's are one pooled MultiMesh (a ring of GROUND_N flat
## quads, recycled oldest first: 1 draw call); the ones on the plywood targets and on the TSFs are
## small quads parented to the board / the machine (so they ride along as it moves, rises, falls),
## a few per thing, recycled oldest first. One generated texture (a crunchy, nearest-filtered blob
## with droplets), unshaded, alpha-scissored: the PS1 look; one material per colour.

const GROUND_N := 360
const PER_BOARD := 14
const PER_TSF := 10
const TEX := 64

static var _tex: ImageTexture = null

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _next := 0
var _mats := {}  # Color (html) -> StandardMaterial3D
var _quad: QuadMesh
var _on := {}  # Node (board / TSF) -> [MeshInstance3D...]
var count := 0  # splats made (tests)


func _ready() -> void:
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = plane
	_mm.instance_count = GROUND_N
	for i in GROUND_N:
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0)))
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	var gm := _material(Color.WHITE).duplicate()
	gm.vertex_color_use_as_albedo = true
	_mmi.material_override = gm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e4, -1.0e5), Vector3(2.0e5, 2.0e4, 2.0e5))
	add_child(_mmi)


## For Warmup (main.gd): the stuck splats' quad and material (the ground's MultiMesh is in the tree, swept).
func warm_items() -> Array:
	return [[_quad, _material(Color.WHITE)]]


static func texture() -> ImageTexture:
	if _tex != null:
		return _tex
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var c := Vector2(TEX, TEX) * 0.5
	# The blob: a lumpy disc (its radius wobbling round the circle), droplets flung out round it.
	var lumps: Array = []
	for k in 7:
		lumps.append([rng.randf_range(0.0, TAU), rng.randf_range(0.08, 0.2), rng.randi_range(2, 5)])
	var blobs: Array = [[c, TEX * 0.27, true]]
	for k in 9:
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(TEX * 0.3, TEX * 0.46)
		blobs.append([c + Vector2(cos(a), sin(a)) * d, rng.randf_range(1.2, 3.6), false])
	for k in 4:  # streaks: a run of droplets outward
		var a := rng.randf_range(0.0, TAU)
		for j in 5:
			var d := TEX * (0.24 + j * 0.045)
			blobs.append([c + Vector2(cos(a), sin(a)) * d, maxf(3.2 - j * 0.55, 1.0), false])
	for y in TEX:
		for x in TEX:
			var q := Vector2(x + 0.5, y + 0.5)
			var on := false
			for b in blobs:
				var r: float = b[1]
				if b[2]:
					var ang := (q - c).angle()
					for l in lumps:
						r *= 1.0 + float(l[1]) * 0.5 * cos(float(l[2]) * (ang - float(l[0])))
				if q.distance_to(b[0]) < r:
					on = true
					break
			if on:
				# A wet sheen: lighter towards the middle, a darker rim (still flat: 3 tones).
				var k := q.distance_to(c) / (TEX * 0.3)
				var v := 1.0 if k < 0.45 else (0.86 if k < 0.85 else 0.72)
				img.set_pixel(x, y, Color(v, v, v, 1.0))
	_tex = ImageTexture.create_from_image(img)
	return _tex


func _material(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = texture()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = mat
	return mat


## A splat on the ground at `at` (on the terrain), `size` m across.
func ground(at: Vector3, col: Color, size := 3.0) -> void:
	var y := Terrain.height(at.x, at.z) + 0.12 + randf() * 0.04
	var b := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(size * randf_range(0.8, 1.3), 1.0, size * randf_range(0.8, 1.3)))
	_mm.set_instance_transform(_next, Transform3D(b, Vector3(at.x, y, at.z)))
	_mm.set_instance_color(_next, col)
	_next = (_next + 1) % GROUND_N
	count += 1


## A splat stuck on `host` (a node: a board, a TSF) at its local point `local`, facing along its
## local `normal`, `size` m across. At most `cap` on one host (the oldest goes).
func stick(host: Node3D, local: Vector3, normal: Vector3, col: Color, size: float, cap := PER_BOARD) -> void:
	if host == null or not is_instance_valid(host):
		return
	var list: Array = _on.get(host, [])
	list = list.filter(func(n): return is_instance_valid(n))
	var mi: MeshInstance3D
	if list.size() >= cap:
		mi = list.pop_front()
	else:
		mi = MeshInstance3D.new()
		mi.mesh = _quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(mi)
	mi.material_override = _material(col)
	var n := normal.normalized() if normal.length() > 0.01 else Vector3(0, 0, -1)
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	# (the quad's face is +z: look along -n so +z points out of the surface)
	var b := Basis.looking_at(-n, up).rotated(n, randf() * TAU)
	mi.transform = Transform3D(b.scaled(Vector3.ONE * size * randf_range(0.8, 1.25)), local + n * 0.06)
	list.append(mi)
	_on[host] = list
	count += 1


## Everything stuck on `host` (its splats are its children: freed with it anyway).
func clear_on(host: Node3D) -> void:
	for mi in _on.get(host, []):
		if is_instance_valid(mi):
			mi.queue_free()
	_on.erase(host)
