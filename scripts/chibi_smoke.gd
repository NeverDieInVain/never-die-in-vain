class_name ChibiSmoke
extends Node3D
## SMOKING (the Developer 2026-10-31: "a simple smoking animation along with a very basic cigarette / cigar sprite that
## matches head orientation, has a little glow"). On a ChibiRig chibi (ChibiRig.set_smoke("cig" | "cigar")), over
## whatever clip plays: the right hand holds it in front of the hip, every CYCLE s it comes up to the mouth for a drag
## (the ember flares), goes back down, and a puff is breathed out a beat later; a thin wisp rises off the tip meanwhile.
##   - the arm: two-bone IK on the chibi's own upper arm / forearm (the clip's right arm replaced, the rest kept)
##   - the cigarette: a pixel sprite on the head's texel grid (its texels the head's size), laid along the hand's
##     forward as the camera sees it: side on it's full length, from the front a short stub (it points at the
##     camera); near the mouth and the face towards the camera it's drawn in front of the head sprite, from behind
##     the head hides it
##   - the glow and the smoke: unshaded camera-facing quads (shaders/chibi_smoke.gdshader), pixel discs on the same grid
## THE STAGES (the Developer 2026-10-31: "click cigarette pack puts cigarette in mouth, clicking lighter lights
## cigarette", the INVENTORY): "mouth" an unlit one between the lips, the hands free; "light" the right hand up with
## the lighter's flame at its end, the ember catching; "lit" the drags above, LIFE of them, then it's dropped and gone
## (finished). setup(k) starts lit (the review sheet), setup(k, "mouth") unlit.
## A DRINK OR A SNACK (the Developer 2026-10-31: "do the same for snacks and drinks ... the pilot snacks or sips for a
## little while"): kind "can" / "packet" (setup's col: its colour): the same arm, the can or the packet held at the hip
## as a little pixel sprite, up to the mouth for a sip (tipped towards her face) or a bite, FOOD_LIFE of them, quicker.

const SHADER := preload("res://shaders/chibi_smoke.gdshader")
const CYCLE := 7.5       # s per drag
const T_UP := 3.2        # the hand starts up
const T_AT := 3.9        # at the mouth: the drag
const T_DOWN := 5.0      # it comes back down
const T_REST := 5.7      # back at the hip
const T_EXHALE := 6.0    # the puff out
const PUFFS := 10
const LIFE := 6          # drags to a cigarette
const T_LIGHT := 2.4     # s: the lighter up, the flame, the first draw
const FOOD := [4.2, 0.6, 1.1, 2.3, 2.9]  # a sip / a bite: cycle, up, at the mouth, down, rest (s)
const FOOD_LIFE := 5
signal finished
## kind -> [length (texels), thickness (texels), body colour, its shade, the filter / band colour, ember width]
const KINDS := {
	"cig": [11, 2, Color("#eeeae2"), Color("#c8c2b6"), Color("#c98a4a"), 1],
	"cigar": [9, 3, Color("#6b4226"), Color("#4e2f1a"), Color("#c9a23c"), 1],
}

var kind := "cig"
var stage := "lit"
var food := false        # a can or a packet, not a cigarette
var _tm := [CYCLE, T_UP, T_AT, T_DOWN, T_REST]  # (the cycle's times: FOOD's for a drink or a snack)
var _t := 0.0
var _drags := 0
var _lt := 0.0           # the lighting's clock
var _lighter: MeshInstance3D
var _flame: MeshInstance3D
var _cig: MeshInstance3D
var _glow: MeshInstance3D
var _puffs: Array = []   # [mesh, pos, vel, age, life, r0, r1, a0]
var _grip := -1.0        # the forearm's length to the grip (elbow space, measured once)
var _wisp_t := 0.0
var _exhaled := false
var _w := 0.0            # 0 the hand at the hip, 1 at the mouth
var mouth_world := Vector3.ZERO
var tip_world := Vector3.ZERO
var _mouth_px := {}      # head direction (0..2) -> the mouth's centre in the head cell (texels), scanned from the atlas


func setup(k: String, st := "lit", col := Color.WHITE) -> void:
	food = k == "can" or k == "packet"
	kind = k if KINDS.has(k) or food else "cig"
	stage = "lit" if food else st
	_tm = FOOD.duplicate() if food else [CYCLE, T_UP, T_AT, T_DOWN, T_REST]
	_t = (randf() * CYCLE * 0.5) if not food else _tm[1] - 0.2
	_drags = 0
	_lt = 0.0
	for n in [_cig, _glow, _lighter, _flame]:
		if n:
			n.queue_free()
	for p in _puffs:
		(p[0] as Node).queue_free()
	_puffs.clear()
	_cig = _quad(_food_mat(col) if food else _cig_mat(KINDS[kind]))
	_glow = _quad(_disc_mat(1, Color(1.0, 0.55, 0.2), 6.0))
	_lighter = _quad(_lighter_mat())
	_flame = _quad(_disc_mat(1, Color(1.0, 0.8, 0.3), 4.0))
	_lighter.visible = false
	_flame.visible = false
	for i in PUFFS:
		var m := _quad(_disc_mat(2, Color(0.86, 0.86, 0.88), 8.0))
		m.visible = false
		_puffs.append([m, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0])


func _quad(mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	mi.mesh = q
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = mat
	add_child(mi)
	return mi


## The cigarette's texture: ember at x 0, a texel of ash, the body (shaded on its lower row), the filter / band.
func _cig_mat(d: Array) -> ShaderMaterial:
	var w: int = d[0]
	var h: int = d[1]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in w:
		for y in h:
			var c: Color = d[2] if y < h - 1 or h == 1 else d[3]
			if x == 1:
				c = Color("#8d8a86") if kind == "cig" else Color("#7d7468")  # the ash
			elif kind == "cig" and x >= w - 3:
				c = (d[4] as Color).darkened(0.18 if y == h - 1 else 0.0)  # the filter
			elif kind == "cigar" and x == w - 3:
				c = (d[4] as Color).darkened(0.2 if y == h - 1 else 0.0)  # the band
			img.set_pixel(x, y, c)
		img.set_pixel(0, 0, Color(1, 0, 0, 0.5))  # (the ember: the shader colours alpha-0.5 texels by the glow)
		if h > 1:
			for y in range(1, h):
				img.set_pixel(0, y, Color(1, 0, 0, 0.5))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 2
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	return mat


## The lighter (the PEEPMASTER's CROAK LIGHTER): 3 x 5 texels, a green body, its steel cap and wheel on top.
func _lighter_mat() -> ShaderMaterial:
	var img := Image.create(3, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color("#3aa04a"))
	for x in 3:
		img.set_pixel(x, 0, Color("#c8ccd2"))
		img.set_pixel(x, 4, Color("#26702e"))
	img.set_pixel(2, 0, Color("#5a5e66"))  # (the wheel)
	img.set_pixel(0, 2, Color("#7cd04a"))  # (a highlight)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 2
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	return mat


## Lights the one in her mouth (the lighter, from the INVENTORY); false if there's none unlit.
func light() -> bool:
	if stage != "mouth":
		return false
	stage = "light"
	_lt = 0.0
	return true


## A can (5 x 7 texels: its rim, the body with a stripe and a highlight) or a crisp packet (6 x 7: crimped ends, a
## pale label) in its colour.
func _food_mat(col: Color) -> ShaderMaterial:
	var can := kind == "can"
	var w := 5 if can else 6
	var img := Image.create(w, 7, false, Image.FORMAT_RGBA8)
	img.fill(col)
	for x in w:
		if can:
			img.set_pixel(x, 0, Color("#c8ccd2"))
			img.set_pixel(x, 6, Color("#8e949c"))
			img.set_pixel(x, 3, col.lightened(0.55))
		else:
			img.set_pixel(x, 0, col.darkened(0.3) if x % 2 == 0 else Color(0, 0, 0, 0))
			img.set_pixel(x, 6, col.darkened(0.3) if x % 2 == 0 else Color(0, 0, 0, 0))
	for y in range(1, 6):
		img.set_pixel(0, y, col.lightened(0.3))
		img.set_pixel(w - 1, y, col.darkened(0.3))
	if not can:
		img.set_pixel(2, 3, Color("#f4ecd8"))
		img.set_pixel(3, 3, Color("#f4ecd8"))
		img.set_pixel(2, 4, Color("#f4ecd8"))
		img.set_pixel(3, 4, Color("#f4ecd8"))
	for x in w:  # (alpha 0.5 is the shader's ember: keep every texel whole)
		for y in 7:
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				c.a = 1.0
				img.set_pixel(x, y, c)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 2
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	return mat


func _disc_mat(mode: int, col: Color, texels: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 3 if mode == 1 else 1
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("col", col)
	mat.set_shader_parameter("texels", texels)
	return mat


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## The ember's brightness: a slow smoulder, flaring on the drag.
func _glow_k() -> float:
	if stage == "mouth":
		return 0.0
	if stage == "light":
		return _ease((_lt - 1.0) / 0.5) * 0.9
	var drag := _ease((_t - _tm[2] + 0.15) / 0.3) * (1.0 - _ease((_t - _tm[3]) / 0.5))
	return 0.35 + 0.08 * sin(_t * 9.0) * sin(_t * 3.1) + 0.65 * drag


## Called by ChibiRig after it has posed the arms: the right arm reaching between the hip and the mouth.
func drive(c: Chibi, g_torso: Basis) -> void:
	var dt := get_process_delta_time()
	if stage == "mouth":
		_w = 0.0
	elif stage == "light":  # (the lighter up to it, the flame, the draw; then she takes it in her hand: the drag's end)
		_lt += dt
		_w = _ease(_lt / 0.7)
		if _lt >= T_LIGHT:
			stage = "lit"
			_t = T_AT + 0.3
	elif _t + dt >= _tm[0] and _drags + 1 >= (FOOD_LIFE if food else LIFE):  # (smoked down / finished: gone)
		finished.emit()
		return
	else:
		if _t + dt >= _tm[0]:
			_drags += 1
		_t = fmod(_t + dt, _tm[0])
	if stage != "lit":
		pass
	elif _t < _tm[1]:
		_w = 0.0
	elif _t < _tm[2]:
		_w = _ease((_t - _tm[1]) / (_tm[2] - _tm[1]))
	elif _t < _tm[3]:
		_w = 1.0
	elif _t < _tm[4]:
		_w = 1.0 - _ease((_t - _tm[3]) / (_tm[4] - _tm[3]))
	else:
		_w = 0.0
	if _grip < 0.0:
		_grip = _measure_grip(c.elbow_r)
	var sh := c.to_local(c.arm_r.global_position)
	var up_len := c.elbow_r.position.length()
	var side := signf(c.arm_r.position.x)
	# the targets in the chibi's own frame (front -Z): the hand in front of the hip, its forearm forward; at the mouth
	var hold := sh + Vector3(side * 0.012, -up_len * 0.92, -_grip * 0.8)
	var head_l := c.to_local(c.head.global_position)
	var mouth := head_l + Vector3(side * 0.012, 0.035, -0.085)
	# (the drawn mouth, where the cigarette's filter goes, is not where the 3D head's mouth would be: the hand goes to the
	# sprite's mouth as the camera sees it, at the 3D mouth's depth; side on it held it at her chin otherwise)
	var cam := get_viewport().get_camera_3d()
	if cam and c._ph_dir <= 2:
		var ct := cam.global_transform
		var ict := ct.affine_inverse()
		var mp := _mouth_cam(c, ict, c._head_ppm)
		if mp.x < INF:
			var mz := (ict * c.to_global(mouth)).z
			mouth = c.to_local(ct * Vector3(mp.x, mp.y - 1.0 / c._head_ppm, mz))
	if stage == "mouth":
		mouth_world = c.to_global(mouth)
		return  # (the hands free: the clip's own right arm)
	var reach := mouth
	if stage == "light":  # (the lighter's hand: cupped just in front of and under the mouth, at the cigarette's end)
		reach = mouth + Vector3(side * 0.01, -0.04, -0.07)
	var tgt := hold.lerp(reach, _w) + Vector3(0, 0, -0.03 * sin(PI * _w))
	var ik := _two_bone(sh, tgt, up_len, _grip, Vector3(side * 0.9, -1.0, 0.15))
	var g_up := ChibiRig._aim(ik[0])
	c.arm_r.basis = ChibiRig._local(g_torso, g_up)
	c.elbow_r.basis = ChibiRig._local(g_up, ChibiRig._aim(ik[1]))
	mouth_world = c.to_global(mouth)


## Two-bone IK: the upper arm's and the forearm's directions from the shoulder s to the target t, the elbow bending
## towards pole.
static func _two_bone(s: Vector3, t: Vector3, a: float, b: float, pole: Vector3) -> Array:
	var v := t - s
	var d := clampf(v.length(), absf(a - b) + 0.001, a + b - 0.001)
	var n := v.normalized()
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var p := (pole - n * pole.dot(n)).normalized()
	var e := s + n * a * ca + p * a * sqrt(1.0 - ca * ca)
	return [(e - s).normalized(), (s + n * d - e).normalized()]


## The forearm's length to between the fingers: the elbow's mesh (forearm + hand) lowest point, 80 % of the way.
static func _measure_grip(elbow: Node3D) -> float:
	var low := 0.0
	for mi in elbow.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = elbow.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		var m: Mesh = (mi as MeshInstance3D).mesh
		for sfc in m.get_surface_count():
			for v in m.surface_get_arrays(sfc)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (xf * v).y)
	return maxf(0.06, -low * 0.8)


## The drawn mouth's centre, in camera space (x, y), from the head quad's placement and the mouth's texel in the cell
## (INF when the head has no mouth pixels found, or isn't placed).
func _mouth_cam(c: Chibi, ict: Transform3D, tx: float) -> Vector2:
	if c._ph_front == null:
		return Vector2(INF, INF)
	var d: int = c._ph_dir
	if not _mouth_px.has(d):
		_mouth_px[d] = _scan_mouth(c, d)
	var px: Vector2 = _mouth_px[d]
	if px.x < 0.0:
		return Vector2(INF, INF)
	var cell := Vector2(c._head_cell)
	if c._ph_flip:
		px.x = cell.x - 1.0 - px.x
	var q := ict * c._ph_front.global_position
	return Vector2(q.x + (px.x + 0.5 - cell.x * 0.5) / tx, q.y + (cell.y * 0.5 - px.y - 0.5) / tx)


## The mouth in the head's cell for direction d (frame 0): the P_SKIN_DEEP pixels (the c48 heads' 1-2 pixel mouth)
## in the lower face, between the neck point and 6 texels above it, nearest the face's middle line for the direction.
static func _scan_mouth(c: Chibi, d: int) -> Vector2:
	var tex := c._head_atlas as Texture2D
	if tex == null:
		return Vector2(-1, -1)
	var img := tex.get_image()
	if img == null:
		return Vector2(-1, -1)
	if img.is_compressed():
		img.decompress()
	var cw := c._head_cell.x
	var ch := c._head_cell.y
	var x0 := d * 4 * cw
	var y0 := c._gpt_row * ch
	var ay := c._head_anchor.y
	var ax: float = float(c._head_anchor.x) + [-1.5, 5.5, 12.0][mini(d, 2)]  # (roughly where the mouth is, for the search; turned away, 3 / 4, as side-on)
	var best := Vector2(-1, -1)
	var sum := Vector2.ZERO
	var n := 0
	for y in range(ay - 6, ay):
		for x in cw:
			var s := img.get_pixel(x0 + x, y0 + y)
			if s.a > 0.5 and roundi(s.r * 255.0 / 8.0) == Chibi.P_SKIN_DEEP and absf(x - ax) <= 4.0:
				sum += Vector2(x, y)
				n += 1
	if n > 0:
		best = sum / n
	return best


## Every frame after the head is placed: the sprite, the glow, the smoke.
func place(c: Chibi) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _cig == null:
		return
	var ct := cam.global_transform
	var ict := ct.affine_inverse()
	var tx: float = c._head_ppm  # head texels per metre
	if food:
		_place_food(c, ct, ict, tx)
		return
	var d: Array = KINDS[kind]
	# the grip, the cigarette pointing out of the hand: forward, a little out and down (in the mouth: out from the lips)
	var grip := c.elbow_r.global_transform * Vector3(0, -_grip, 0)
	var fwd := -c.global_basis.z.normalized()
	var side := c.global_basis.x.normalized() * signf(c.arm_r.position.x)
	var dir := (fwd * 0.85 + side * 0.35 + Vector3.DOWN * 0.25 * (1.0 - _w) + Vector3.DOWN * 0.15 * _w).normalized()
	var len_m: float = float(d[0]) / tx
	var a := ict * grip
	var b := ict * (grip + dir * len_m)
	tip_world = grip + dir * len_m
	# AT THE MOUTH (the Developer 2026-10-31: "line it up with the mouth pixels"; side on "it looks like the cigar gets
	# deepthroated": the hand's grip is inside the head sprite there): the filter end on the drawn mouth's pixels, the
	# rest pointing away from the face, towards the side she faces on screen
	var m := _ease((_w - 0.55) / 0.4)
	var in_lips := stage != "lit"  # (unlit / being lit: between the lips, whatever the hand does)
	if in_lips:
		m = 1.0
	var mp := _mouth_cam(c, ict, tx)
	if m > 0.0 and mp.x < INF and c._ph_dir <= 2:
		var face_x := -1.0 if c._ph_flip else 1.0  # (the screen side she faces: the sprite's own side unless mirrored)
		var vv := Vector2(b.x - a.x, b.y - a.y)
		if in_lips:  # (out from the lips, drooping a little: end on from the front, full length side on)
			var sd := c._ph_dir / 2.0
			vv = Vector2(face_x * len_m * (0.15 + 0.8 * sd), -len_m * (0.45 - 0.2 * sd))
		if c._ph_dir > 0 and vv.x * face_x < absf(vv.y) * 0.5:  # (never back across her face)
			vv = Vector2(face_x * maxf(vv.length(), len_m * 0.8), -absf(vv.y) * 0.4)
		var a2 := Vector3(mp.x, mp.y, a.z)
		a = a.lerp(a2, m)
		var b2 := a2 + Vector3(vv.x, vv.y, 0.0)
		b = b.lerp(b2, m)
		tip_world = tip_world.lerp(ct * b2, m)
	var v := Vector2(b.x - a.x, b.y - a.y)
	var l := maxf(v.length(), 3.0 / tx)  # (end on: a 3-texel stub)
	var ang := atan2(v.y, v.x) if v.length() > 0.5 / tx else -PI * 0.5
	var thick: float = float(d[1]) / tx
	var mid := (a + b) * 0.5
	mid.x = roundf(mid.x * tx) / tx
	mid.y = roundf(mid.y * tx) / tx
	# in front of the head sprite (it sits 0.4 m towards the camera) when at the mouth and the face is towards the camera
	var near_mouth := in_lips or grip.distance_to(c.head.global_position) < 0.16 * c.global_basis.get_scale().y
	if near_mouth and c._ph_dir <= 2:
		mid.z += 0.405
	# (from behind, at the mouth: the head hides it; the sprites are sorted by priority, not depth, so it's hidden)
	_cig.visible = not (near_mouth and c._ph_dir >= 3)
	_glow.visible = _cig.visible and stage != "mouth"
	(_cig.material_override as ShaderMaterial).set_shader_parameter("lit", 0.0 if stage == "mouth" else 1.0)
	# the lighter: at the hand, its flame licking the cigarette's end while it's lit
	_lighter.visible = stage == "light" and _cig.visible
	_flame.visible = _lighter.visible and _lt > 0.6 and _lt < 1.9
	if _lighter.visible:
		var fp := ict * tip_world
		var lp := fp + Vector3(0, -5.0 / tx, 0.002)  # (the lighter under the end, the flame between)
		lp.z = mid.z + 0.002
		_lighter.global_transform = ct * Transform3D(Basis.from_scale(Vector3(3.0 / tx, 5.0 / tx, 1.0)), Vector3(roundf(lp.x * tx) / tx, roundf(lp.y * tx) / tx, lp.z))
		var fr := (3.0 + 1.5 * sin(_lt * 37.0) * sin(_lt * 11.0)) / tx
		_flame.global_transform = ct * Transform3D(Basis.from_scale(Vector3(fr, fr * 1.4, 1.0)), Vector3(roundf(fp.x * tx) / tx, roundf((fp.y - 1.0 / tx) * tx) / tx, mid.z + 0.003))
		(_flame.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.95)
	var bas := Basis(Vector3(0, 0, 1), ang) * Basis.from_scale(Vector3(-l, thick, 1.0))  # (-x: the ember at the far end)
	_cig.global_transform = ct * Transform3D(bas, mid)
	var gk := _glow_k()
	(_cig.material_override as ShaderMaterial).set_shader_parameter("glow", gk)
	# the glow: a soft disc round the ember
	var e := ict * tip_world
	if near_mouth and c._ph_dir <= 2:
		e.z += 0.406
	var gr := (3.0 + 3.0 * gk) / tx
	_glow.global_transform = ct * Transform3D(Basis.from_scale(Vector3(gr, gr, 1.0)), Vector3(roundf(e.x * tx) / tx, roundf(e.y * tx) / tx, e.z + 0.001))
	(_glow.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.25 + 0.45 * gk)
	_smoke(c, ct, ict, tx)


## The can / the packet: upright in the hand at the hip; at the mouth on the drawn mouth's pixels, just out in front of
## them, a can tipped towards her face (side on) for the sip.
func _place_food(c: Chibi, ct: Transform3D, ict: Transform3D, tx: float) -> void:
	var grip := c.elbow_r.global_transform * Vector3(0, -_grip, 0)
	var p := ict * grip
	var m := _ease((_w - 0.55) / 0.4)
	var mp := _mouth_cam(c, ict, tx)
	var face_x := -1.0 if c._ph_flip else 1.0
	var sd := c._ph_dir / 2.0
	var near_mouth := grip.distance_to(c.head.global_position) < 0.16 * c.global_basis.get_scale().y
	if m > 0.0 and mp.x < INF and c._ph_dir <= 2:
		var at := Vector3(mp.x + face_x * sd * 2.5 / tx, mp.y - 2.0 / tx, p.z)
		p = p.lerp(at, m)
	var ang := 0.0
	if kind == "can":
		ang = face_x * (0.35 + 0.85 * sd) * m  # (tipped up to drink: its top to her lips, the bottom raised away)
	p.z += 0.405 if near_mouth and c._ph_dir <= 2 else 0.03  # (over the head sprite at the mouth; out of the hand)
	_cig.visible = not (near_mouth and c._ph_dir >= 3)
	var w := 5.0 if kind == "can" else 6.0
	var bas := Basis(Vector3(0, 0, 1), ang) * Basis.from_scale(Vector3(w / tx, 7.0 / tx, 1.0))
	_cig.global_transform = ct * Transform3D(bas, Vector3(roundf(p.x * tx) / tx, roundf(p.y * tx) / tx, p.z))
	mouth_world = ct * Vector3(mp.x, mp.y, p.z) if mp.x < INF else c.head.global_position


func _smoke(c: Chibi, ct: Transform3D, ict: Transform3D, tx: float) -> void:
	var dt := get_process_delta_time()
	var s := c.global_basis.get_scale().y
	_wisp_t -= dt
	if _wisp_t <= 0.0 and stage != "mouth":  # the thin wisp off the tip
		_wisp_t = 0.32
		_emit(tip_world, Vector3(randf_range(-0.01, 0.01), 0.09, randf_range(-0.01, 0.01)) * s, 1.6, 1.5, 3.5, 0.32)
	if stage == "lit" and _t >= T_EXHALE and not _exhaled:  # the puff out of the mouth, forward and up
		_exhaled = true
		var f := -c.global_basis.z.normalized()
		for i in 4:
			_emit(mouth_world, (f * randf_range(0.12, 0.2) + Vector3(randf_range(-0.03, 0.03), 0.05, 0)) * s, 1.8 + i * 0.2, 4.0, 11.0 + i * 1.5, 0.7)
	if _t < T_EXHALE:
		_exhaled = false
	for p in _puffs:
		var m: MeshInstance3D = p[0]
		if not m.visible:
			continue
		p[3] += dt
		if p[3] >= p[4]:
			m.visible = false
			continue
		p[2] *= 1.0 - 0.9 * dt
		p[2].y += 0.03 * s * dt
		p[1] += p[2] * dt
		var k: float = p[3] / p[4]
		var r: float = lerpf(p[5], p[6], sqrt(k)) / tx
		var q := ict * (p[1] as Vector3)
		if c._ph_dir <= 2 and (p[1] as Vector3).distance_to(mouth_world) < 0.2 * s:
			q.z += 0.404  # (just out of the mouth, over the head sprite)
		m.global_transform = ct * Transform3D(Basis.from_scale(Vector3(r, r, 1.0)), Vector3(roundf(q.x * tx) / tx, roundf(q.y * tx) / tx, q.z))
		var mat := m.material_override as ShaderMaterial
		mat.render_priority = 1 if c._ph_dir <= 2 else -1  # (from behind, under the head sprite: the exhale is in front of her face)
		mat.set_shader_parameter("alpha", p[7] * (1.0 - k) * minf(1.0, k * 8.0))
		mat.set_shader_parameter("texels", maxf(2.0, lerpf(p[5], p[6], sqrt(k))))


func _emit(pos: Vector3, vel: Vector3, life: float, r0: float, r1: float, a0: float) -> void:
	for p in _puffs:
		if not (p[0] as MeshInstance3D).visible:
			(p[0] as MeshInstance3D).visible = true
			p[1] = pos
			p[2] = vel
			p[3] = 0.0
			p[4] = life
			p[5] = r0
			p[6] = r1
			p[7] = a0
			return
