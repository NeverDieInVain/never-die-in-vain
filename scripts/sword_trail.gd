class_name SwordTrail
extends MeshInstance3D
## The Type-79's cut made visible (the Developer 2026-10-15: improve the melee animations): a ribbon from
## the forte to the tip trailing the blade through the last TRAIL_T seconds of a cut, bright at the edge
## and fading out behind. Fed by MechModel each frame it poses the sword while a cut is going through
## (MechModel.sword_cutting); lives in the world (not under the model: the player's own machine is
## hidden from the cockpit, the trail isn't), positions kept absolute across the render origin's moves.

const TRAIL_T := 0.2  # s of the blade's path shown
const MAX_SAMPLES := 40
const COL := Color(0.95, 0.97, 1.0)
## NOE's sweep (SwordCqb "sweep", the Developer 2026-11-07): longer, wider and brighter, and kept in the MACHINE's frame
## (not the world's: at 120 m/s a world trail is a smear along the flight path), so the arc reads round the machine.
const SWEEP_T := 0.4
const SWEEP_IN := 0.12  # (of the blade from the forte: where the ribbon starts)
const SWEEP_A := 1.0
var _ref := Transform3D.IDENTITY  # (the machine's, render space: the sweep's points are kept in it)

var _pts: Array = []  # [time, forte (absolute), tip (absolute)]
var _im := ImmediateMesh.new()
var _am := ArrayMesh.new()
## The ribbon's points worked out in C++ (native/swarm/src/sword_ribbon.h), the same ones: in script (--sword-trail=gd, or
## without the native library) they were ~1.8 ms a frame for each machine with a cut going through, 2.1 ms a frame in
## BEACHHEAD's hold (perf 2026-12-13: charged to "model", taken for the TSFs' posing till then).
static var _rib = ClassDB.instantiate("SwordRibbon") if ClassDB.class_exists("SwordRibbon") and not "--sword-trail=gd" in OS.get_cmdline_user_args() else null
static var _rows := PackedVector2Array()
var _t := 0.0
var _return_cut := false
static var _mat: StandardMaterial3D


func _init() -> void:
	mesh = _am if _rib != null else _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = material()
	top_level = true


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.vertex_color_use_as_albedo = true
		_mat.no_depth_test = false
	return _mat


## The trail's look for the warm-up (main._warmup: its pipeline compiled at the load, not on the first cut).
static func warm_items() -> Array:
	var q := QuadMesh.new()
	return [[q, material()]]


## One frame's blade (render space): cutting adds it to the path; not cutting lets the path fade out.
func feed(dt: float, blade: PackedVector3Array, cutting: bool, sweep := false, ref := Transform3D.IDENTITY, return_cut := false) -> void:
	_t += dt
	_ref = ref
	var o: Vector3 = Game.origin
	if cutting and blade.size() >= 3:
		if return_cut != _return_cut:
			# Never draw a ribbon across the pause between the two cuts.
			_pts.clear()
			_return_cut = return_cut
		if sweep:
			var inv := ref.affine_inverse()
			_pts.append([_t, inv * blade[0], inv * blade[2], true])
		else:
			_pts.append([_t, blade[0] + o, blade[2] + o, false])
		if _pts.size() > MAX_SAMPLES:
			_pts.pop_front()
	while not _pts.is_empty() and _t - float(_pts[0][0]) > (SWEEP_T if bool(_pts[0][3]) else TRAIL_T):
		_pts.pop_front()
	_draw(o)


## THE LOOK (the Developer 2026-11-07: "pretty up the sword swipe graphic effect"): a smooth arc (the samples joined by a
## Catmull-Rom curve, SUB steps between each), across the ribbon (ROWS): clear by the guard, a faint cool blue body, a
## thin bright white-hot core line at the tip, a soft glow tapering out past it (not a milky flat sheet: GPT's check);
## the newest part brightest, the tail fading out.
const SUB := 6
const COL_BODY := Color(0.42, 0.68, 1.0)
const COL_EDGE := Color(1.0, 0.97, 0.9)
const ROWS := [[0.0, 0.0], [0.6, 0.22], [0.9, 0.45], [0.975, 1.0], [0.995, 1.0], [1.03, 0.3], [1.1, 0.0]]  # [along the blade from the ribbon's inner edge (0) to the tip (1), brightness]


func _draw(o: Vector3) -> void:
	if _pts.size() < 2 and not visible:
		return  # (nothing of it left, and put away already)
	if _rib != null:
		_am.clear_surfaces()
	else:
		_im.clear_surfaces()
	global_transform = Transform3D.IDENTITY
	if _pts.size() < 2:
		visible = false
		return
	visible = true
	# the samples where they are now (render space), their inner edge, tip and strength
	var inn := PackedVector3Array()
	var tips := PackedVector3Array()
	var k := PackedFloat32Array()
	for p: Array in _pts:
		var sw := bool(p[3])
		var age := clampf((_t - float(p[0])) / (SWEEP_T if sw else TRAIL_T), 0.0, 1.0)
		var f: Vector3 = _ref * (p[1] as Vector3) if sw else (p[1] as Vector3) - o
		var tip: Vector3 = _ref * (p[2] as Vector3) if sw else (p[2] as Vector3) - o
		# Give the short return the sweep's full width and brightness, in world space.
		var full := sw or _return_cut
		inn.append(f.lerp(tip, SWEEP_IN if full else 0.35))
		tips.append(tip)
		k.append(pow(1.0 - age, 1.3) * (SWEEP_A if full else 0.6))
	if _rib != null:
		if _rows.is_empty():
			for r: Array in ROWS:
				_rows.append(Vector2(r[0], r[1]))
		_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _rib.build(inn, tips, k, _rows, SUB, COL_BODY, COL_EDGE))
		return
	# joined smooth: SUB steps between each pair of samples
	var a_in := PackedVector3Array()
	var a_tip := PackedVector3Array()
	var a_k := PackedFloat32Array()
	var n := tips.size()
	for i in n - 1:
		var i0 := maxi(i - 1, 0)
		var i3 := mini(i + 2, n - 1)
		for s in SUB:
			var t := float(s) / SUB
			a_in.append(_cr(inn[i0], inn[i], inn[i + 1], inn[i3], t))
			a_tip.append(_cr(tips[i0], tips[i], tips[i + 1], tips[i3], t))
			a_k.append(lerpf(k[i], k[i + 1], t))
	a_in.append(inn[n - 1])
	a_tip.append(tips[n - 1])
	a_k.append(k[n - 1])
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in a_tip.size() - 1:
		for r in ROWS.size() - 1:
			var r0: Array = ROWS[r]
			var r1: Array = ROWS[r + 1]
			var p00 := a_in[j].lerp(a_tip[j], float(r0[0]))
			var p01 := a_in[j].lerp(a_tip[j], float(r1[0]))
			var p10 := a_in[j + 1].lerp(a_tip[j + 1], float(r0[0]))
			var p11 := a_in[j + 1].lerp(a_tip[j + 1], float(r1[0]))
			var c00 := _row_col(r0, a_k[j])
			var c01 := _row_col(r1, a_k[j])
			var c10 := _row_col(r0, a_k[j + 1])
			var c11 := _row_col(r1, a_k[j + 1])
			_vert(p00, c00)
			_vert(p10, c10)
			_vert(p11, c11)
			_vert(p00, c00)
			_vert(p11, c11)
			_vert(p01, c01)
	_im.surface_end()


func _vert(p: Vector3, c: Color) -> void:
	_im.surface_set_color(c)
	_im.surface_add_vertex(p)


## A row's colour at strength k: the body's blue toward the edge's white-hot by the row's brightness.
func _row_col(row: Array, k: float) -> Color:
	var b := float(row[1])
	return Color(COL_BODY.lerp(COL_EDGE, b * b), b * k)


static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t2 * t)
