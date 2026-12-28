class_name TrainingDummy
extends Node3D
## THE CQB TRAINING DUMMY (the Developer 2026-10-15: a tall, TSF-sized dummy to hit, showing where it was
## hit). A pell as tall as an 18 m TSF (tools/blender/training_dummy.py): footing, leg posts, hip beam,
## torso pad with a target plate, shoulder crossbar and arm pads, a head. It never breaks. The Type-79
## (SwordCqb._cut_world, the "sword_target" group) tests its sweep against the dummy's parts (PARTS:
## capsules matching the model) and each cut it lands:
##   - leaves a mark on it along the cut, glowing hot and cooling to a dark score (MARKS kept);
##   - pops up the part's name and the damage over the spot;
##   - counts on the board over its head (hits per part, the last cut and which way it went, as seen
##     from the seat: "down-right" and so on);
##   - rocks it a little.
## Sides are as you see them facing it: LEFT ARM is the one on your left.
## A debug scene places it ("dummies": [{"at": [x, ahead], "yaw": deg}], facing you: DebugScenes).

const GLB := "res://assets/props/training_dummy.glb"
const COLS := {"wd": Color(0.42, 0.31, 0.2), "st": Color(0.7, 0.6, 0.36), "fe": Color(0.2, 0.2, 0.22), "cn": Color(0.55, 0.54, 0.5),
	"rd": Color(0.62, 0.14, 0.1), "wh": Color(0.86, 0.84, 0.78)}
## [name, axis start, axis end, radius] in its own frame (front +z, m).
const PARTS := [
	["HEAD", Vector3(0, 15.7, 0), Vector3(0, 17.7, 0), 1.15],
	["CHEST", Vector3(0, 11.8, 0), Vector3(0, 14.1, 0), 1.75],
	["WAIST", Vector3(0, 9.3, 0), Vector3(0, 11.3, 0), 1.45],
	["HIPS", Vector3(-2.4, 8.6, 0), Vector3(2.4, 8.6, 0), 0.75],
	["SHOULDERS", Vector3(-4.5, 14.9, 0), Vector3(4.5, 14.9, 0), 0.6],
	["LEFT ARM", Vector3(-4.0, 9.7, 0), Vector3(-4.0, 14.3, 0), 0.75],
	["RIGHT ARM", Vector3(4.0, 9.7, 0), Vector3(4.0, 14.3, 0), 0.75],
	["LEFT LEG", Vector3(-1.6, 1.0, 0), Vector3(-1.6, 8.3, 0), 0.62],
	["RIGHT LEG", Vector3(1.6, 1.0, 0), Vector3(1.6, 8.3, 0), 0.62],
]
const SLACK := 0.45  # m: the blade's own thickness, counted on every part
const MARKS := 60
const MARK_COOL := 3.5  # s: the hot glow to a dark score
const HOT := Color(1.0, 0.55, 0.15)
const SCORE := Color(0.08, 0.06, 0.05)

static var _mesh: ArrayMesh
var abs_pos := Vector3.ZERO
var tally := {}
var total := 0
var last := ""
var _marks: Array = []  # [MeshInstance3D, StandardMaterial3D, born]
var _pops: Array = []  # [Label3D, born]
var _board: Label3D
var _body: Node3D
var _rock := Vector2.ZERO  # its sway from a hit (rad: x pitch, z roll), easing back
var _rock_v := Vector2.ZERO
var _t := 0.0


## At abs (absolute world, on the ground), turned yaw (rad: its front, +z, toward that way's back).
func setup(at: Vector3, yaw: float, size := 1.0) -> void:
	top_level = true  # (placed in render space itself, whatever its parent's transform)
	abs_pos = at
	rotation.y = yaw
	scale = Vector3.ONE * size  # (its parts scale with it: sword_test works in its own frame)
	position = abs_pos - Game.origin


func _ready() -> void:
	add_to_group("sword_target")
	if _mesh == null:
		_mesh = WeaponMeshes.glb_mesh(GLB, COLS)
	_body = Node3D.new()
	add_child(_body)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mi.material_override = mat
	_body.add_child(mi)
	_board = Label3D.new()
	_board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_board.no_depth_test = true
	_board.font_size = 48
	_board.pixel_size = 0.011  # (letters ~0.5 m: readable from the seat at the blade's reach)
	_board.outline_size = 10
	_board.modulate = Color(1.0, 0.9, 0.6)
	_board.position = Vector3(0, 19.6, 0)
	_board.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_board)
	_board_text()


func _process(dt: float) -> void:
	_t += dt
	position = abs_pos - Game.origin
	# (rocked by a hit: a stiff spring back to upright, about the footing)
	_rock_v += (-_rock * 60.0 - _rock_v * 6.0) * dt
	_rock += _rock_v * dt
	_body.rotation = Vector3(_rock.x, 0.0, _rock.y)
	for m in _marks:
		var k := clampf((_t - float(m[2])) / MARK_COOL, 0.0, 1.0)
		var mat: StandardMaterial3D = m[1]
		if k < 1.0 or mat.emission_enabled:
			mat.albedo_color = HOT.lerp(SCORE, k)
			mat.emission = HOT
			mat.emission_energy_multiplier = 3.0 * (1.0 - k) * (1.0 - k)
			mat.emission_enabled = k < 1.0
	var keep: Array = []
	for p in _pops:
		var age := _t - float(p[1])
		var l: Label3D = p[0]
		if age > 1.8:
			l.queue_free()
			continue
		l.position.y += dt * 2.0
		l.modulate.a = 1.0 - smoothstep(1.0, 1.8, age)
		keep.append(p)
	_pops = keep


## The blade's sweep (b now, a last tick: forte, middle, tip, absolute) against the parts: the deepest
## one it passes through, {"part", "at" (its own frame, on the surface), "n" (the surface's normal)}, or {}.
func sword_test(b: PackedVector3Array, a: PackedVector3Array) -> Dictionary:
	var inv := (_body.global_transform).affine_inverse()
	var o: Vector3 = Game.origin
	var lb: Array[Vector3] = []
	var la: Array[Vector3] = []
	for i in 3:
		lb.append(inv * (b[i] - o))
		la.append(inv * (a[i] - o))
	var lm: Array[Vector3] = []
	for i in 3:
		lm.append(la[i].lerp(lb[i], 0.5))
	var segs := [[lb[0], lb[1]], [lb[1], lb[2]], [la[0], la[1]], [la[1], la[2]], [lm[0], lm[1]], [lm[1], lm[2]],
		[la[2], lb[2]], [la[1], lb[1]], [la[0], lb[0]]]
	var best := {}
	var bp := 0.0
	for part in PARTS:
		var pa: Vector3 = part[1]
		var pb: Vector3 = part[2]
		var r: float = part[3]
		for s in segs:
			var cp := Geometry3D.get_closest_points_between_segments(s[0], s[1], pa, pb)
			var on_blade: Vector3 = cp[0]
			var on_axis: Vector3 = cp[1]
			var d := on_blade.distance_to(on_axis)
			var pen := r + SLACK - d
			if pen > bp:
				bp = pen
				var n := (on_blade - on_axis)
				if n.length_squared() < 0.0001:
					n = Vector3(0, 0, 1)
				n = n.normalized()
				best = {"part": part[0], "at": on_axis + n * r, "n": n}
	return best


## A cut landed (SwordCqb): the mark, the pop-up, the board, the rock. way: the blade tip's travel
## (world); returns the line for the HUD's toast.
func sword_hit(hit: Dictionary, way: Vector3, dmg: float, by, what := "cut") -> String:
	var part: String = hit["part"]
	tally[part] = int(tally.get(part, 0)) + 1
	total += 1
	var lw := (_body.global_transform.basis.inverse() * way).normalized()
	var n: Vector3 = hit["n"]
	var tan := lw - n * lw.dot(n)
	if tan.length_squared() < 0.0001:
		tan = Vector3.UP.cross(n)
	tan = tan.normalized()
	# The mark: a thin bar along the cut, on the surface.
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.12, 3.4)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = HOT
	mat.emission_enabled = true
	mat.emission = HOT
	mat.emission_energy_multiplier = 3.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)
	var up := n if absf(n.dot(tan)) < 0.98 else Vector3.UP
	mi.transform = Transform3D(Basis.looking_at(tan, up), (hit["at"] as Vector3) + n * 0.06)
	_marks.append([mi, mat, _t])
	while _marks.size() > MARKS:
		(_marks.pop_front()[0] as Node).queue_free()
	# Which way the cut went, as seen from the seat.
	var dir_txt := ""
	if by != null:
		var rel: Vector3 = by.basis().inverse() * way
		var v := "down" if rel.y < -0.35 * rel.length() else ("up" if rel.y > 0.35 * rel.length() else "")
		var h := "right" if rel.x > 0.35 * rel.length() else ("left" if rel.x < -0.35 * rel.length() else "")
		dir_txt = v + ("-" if v != "" and h != "" else "") + h
		if dir_txt == "":
			dir_txt = "straight in"
	last = "%s, %s %s" % [part, what, dir_txt]
	# The pop-up over the spot.
	var l := Label3D.new()
	l.text = "%s  %.0f" % [part, dmg]
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 48
	l.pixel_size = 0.013
	l.outline_size = 10
	l.modulate = Color(1.0, 0.7, 0.3)
	l.position = _body.transform * ((hit["at"] as Vector3) + n * 1.2)
	add_child(l)
	_pops.append([l, _t])
	# Rocked: away from the cut's push, more for a heavy one.
	var push := lw * minf(dmg, 8.0) * 0.012
	_rock_v += Vector2(-push.z, push.x)
	_board_text()
	return "DUMMY: %s   (%s %s)   hit %d" % [part, what, dir_txt, total]


func _board_text() -> void:
	var lines := ["TRAINING DUMMY   hits %d" % total]
	var row := []
	for part in PARTS:
		var nm: String = part[0]
		if tally.has(nm):
			row.append("%s %d" % [nm, int(tally[nm])])
	if not row.is_empty():
		lines.append(", ".join(row))
	if last != "":
		lines.append("last: " + last)
	_board.text = "\n".join(lines)
