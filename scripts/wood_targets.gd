class_name WoodTargets
extends Node3D
## The simulator range's targets (Tutorial 1, scripts/training.gd): no real BETA in a training
## event, just crude plywood cut-outs of them, hand-painted, on posts braced to a skid. They lie
## flat until the range crew "wakes" them: they swing up on their hinges with a clack and are
## winched slowly toward the pilot on their skids. Rounds splinter them; enough and the board
## snaps off its posts and falls over backwards, leaving the posts standing.
##
## Kinds: "tank" and "warrior" (Tank-class and Soldier-class, small: the 36 mm rifles) and
## "grappler" (12 m tall: the 120 mm cannons). Weapons ask WoodTargets.live for hits (trace,
## splash) the way they ask the swarm. Cheap: a few dozen triangles per board, vertex colours,
## per-vertex light (the props' PS1 look); built once per kind and shared.

signal killed(t: Dictionary)

## w / h: the board (m); hp: rifle rounds do 1.5, the cannons' AP slugs 20 (Weapons LOADOUTS);
## speed: how fast the winch drags it in (m/s); stop: it stops this far from the pilot.
const KINDS := {
	"tank": {"w": 5.0, "h": 2.9, "hp": 3.0, "speed": 3.0, "stop": 70.0},
	"warrior": {"w": 2.6, "h": 3.3, "hp": 2.0, "speed": 3.6, "stop": 70.0},
	"grappler": {"w": 9.5, "h": 12.0, "hp": 26.0, "speed": 2.0, "stop": 110.0},
	# THE SIMULATOR'S STATIC DUMMIES (the Developer 2026-11-05: no BETA shapes in the sims, "kept new/surprising"):
	# plain painted range boards in three sizes, nothing like a creature (_shape: "dummy*"). They never move.
	"dummy": {"w": 5.0, "h": 11.0, "hp": 4.0, "speed": 0.0, "stop": 0.0},
	"dummy_wide": {"w": 9.0, "h": 7.0, "hp": 6.0, "speed": 0.0, "stop": 0.0},
	"dummy_big": {"w": 13.0, "h": 19.0, "hp": 26.0, "speed": 0.0, "stop": 0.0},
	"dummy_back": {"w": 13.0, "h": 19.0, "hp": 26.0, "speed": 0.0, "stop": 0.0},  # THE BACK SHOT's: the bull on its face, steel plate on its back (Training stands it bull away)
}
const VIEW_R := 6000.0  # m: drawn out to this (the paint range's ground dressing too)
const THICK := 0.22  # plywood, a few sheets glued up
const RISE_T := 0.7  # s to swing up when woken
const FALL_T := 0.8
const PLY := Color(0.74, 0.6, 0.4)  # raw plywood edges and back
const PLY_DARK := Color(0.45, 0.34, 0.22)
const POST := Color(0.38, 0.29, 0.19)
const STEEL := Color(0.33, 0.35, 0.38)

static var live: WoodTargets = null

var targets: Array = []  # {kind, pos, yaw, hp, alive, node, board, rise, fall, shake, w, h, speed, stop, moving}
var pilot: Node = null  # what they're winched toward (anything with pos)
## Every board this range puts up is this many times its kind's size (the shared mesh scaled on its
## node; the hit box, the aim point and the splinters follow). 1: the simulator's. The prologue's
## range and paint lanes: bigger and closer (the Developer: "way bigger, and closer").
var size_k := 1.0
var _mat: Material
var _chip_mat: StandardMaterial3D
static var _meshes := {}  # kind -> [board ArrayMesh, frame ArrayMesh]
var _chips: Array = []  # [MeshInstance3D, vel, spin, life]
var _chip_mesh: BoxMesh


func _ready() -> void:
	live = self
	_mat = PropDetail.vc("wood", 2.0, false)  # (boards, grain, knots: scripts/prop_detail.gd)
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.albedo_color = PLY
	_chip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	PropDetail.std(_chip_mat, "wood", 0.6)
	_chip_mesh = BoxMesh.new()
	_chip_mesh.size = Vector3(0.5, 0.12, 0.9)


func _exit_tree() -> void:
	if live == self:
		live = null


## A target of `kind` standing at `at` (on the ground), facing `face` (a point); lying flat until woken.
func add(kind: String, at: Vector3, face: Vector3, wake := true) -> Dictionary:
	var k: Dictionary = KINDS[kind]
	if not _meshes.has(kind):
		_meshes[kind] = _build(kind)
	var node := Node3D.new()
	add_child(node)
	var board := MeshInstance3D.new()
	board.mesh = _meshes[kind][0]
	board.material_override = _mat
	node.add_child(board)
	var frame := MeshInstance3D.new()
	frame.mesh = _meshes[kind][1]
	frame.material_override = _mat
	node.add_child(frame)
	# (out past the range's own dressing they're a pixel: dropped, not drawn)
	board.visibility_range_end = VIEW_R
	frame.visibility_range_end = VIEW_R
	var to := face - at
	var t := {"kind": kind, "pos": Vector3(at.x, Terrain.height(at.x, at.z), at.z), "yaw": atan2(-to.x, -to.z), "hp": float(k["hp"]),
		"alive": true, "node": node, "board": board, "frame": frame, "rise": 0.0 if wake else 1.0, "fall": -1.0, "shake": 0.0,
		"w": float(k["w"]) * size_k, "h": float(k["h"]) * size_k, "speed": float(k["speed"]), "stop": float(k["stop"]), "moving": wake, "fall_dir": 1.0, "k": size_k}
	targets.append(t)
	_place(t)
	if wake and Game.sfx:
		Game.sfx.play("wood_snap", -10.0, 0.2, _dist(t), 0.7)  # the hinge clacks over
	return t


## A pop-up rig (Prologue II's paint range): the board lies flat on its hinged frame, the frame and
## skid always in sight; pop() swings it up (a servo whine, a clank on the stop) or back down.
## rail: [direction (unit, flat), half-length m, m/s]: it runs back and forth along a rail as well.
func add_popup(kind: String, at: Vector3, face: Vector3, rail: Array = []) -> Dictionary:
	var t := add(kind, at, face, false)
	t["rise"] = 0.0
	t["goal"] = 0.0
	t["alive"] = false
	t["moving"] = false
	t["popup"] = true
	t["base"] = t["pos"]
	if not rail.is_empty():
		t["rail"] = rail
		t["rail_ph"] = randf() * TAU
	(t["frame"] as MeshInstance3D).visible = true
	_place(t)
	return t


## Up (a fresh board to shoot: hp back, alive) or down (struck: it swings back flat).
func pop(t: Dictionary, up: bool) -> void:
	t["goal"] = 1.0 if up else 0.0
	if up:
		t["alive"] = true
		t["hp"] = float(KINDS[t["kind"]]["hp"])
	else:
		t["alive"] = false
	if Game.sfx:
		Game.sfx.play("popup_clank" if up else "wood_snap", -6.0 if up else -10.0, 0.12, _dist(t), 1.0 if up else 0.8, 200.0)


func up_count() -> int:
	var n := 0
	for t in targets:
		if t.get("popup", false) and float(t.get("goal", 0.0)) > 0.5:
			n += 1
	return n


func alive_count(list: Array = targets) -> int:
	var n := 0
	for t in list:
		if t["alive"]:
			n += 1
	return n


## One board gone at once (the simulator drops a BACK SHOT board whose clock ran out): no fall, no splinters.
func remove(t: Dictionary) -> void:
	t["alive"] = false
	if is_instance_valid(t["node"]):
		(t["node"] as Node).queue_free()
	targets.erase(t)


func clear() -> void:
	for t in targets:
		(t["node"] as Node3D).queue_free()
	targets.clear()


func _dist(t: Dictionary) -> float:
	return (t["pos"] as Vector3).distance_to(pilot.pos) if pilot != null else 0.0


## Where to aim at it: the middle of the painted board.
static func aim_point(t: Dictionary) -> Vector3:
	return (t["pos"] as Vector3) + Vector3(0, float(t["h"]) * 0.5, 0)


func update(dt: float) -> void:
	for t in targets:
		var moved := false
		if t.get("popup", false):
			# The rig: swing to where it's told (0.6 s), and run along its rail if it has one.
			var g := float(t["goal"])
			if absf(float(t["rise"]) - g) > 0.001:
				t["rise"] = move_toward(float(t["rise"]), g, dt / 0.6)
				moved = true
			if t.has("rail"):
				var r: Array = t["rail"]
				t["rail_ph"] = float(t["rail_ph"]) + dt * float(r[2]) / maxf(float(r[1]), 1.0)
				var q: Vector3 = (t["base"] as Vector3) + (r[0] as Vector3) * sin(float(t["rail_ph"])) * float(r[1])
				q.y = Terrain.height(q.x, q.z)
				t["pos"] = q
				moved = true
		elif float(t["rise"]) < 1.0:
			t["rise"] = minf(float(t["rise"]) + dt / RISE_T, 1.0)
			moved = true
			if float(t["rise"]) >= 1.0 and Game.sfx:
				Game.sfx.play("wood_snap", -12.0, 0.25, _dist(t), 1.3)  # up: it slaps against its stops
		elif t["alive"] and t["moving"] and pilot != null:
			# The winch: in toward the pilot on the skids, rocking as it goes.
			var to: Vector3 = pilot.pos - t["pos"]
			to.y = 0.0
			if to.length() > float(t["stop"]):
				var p: Vector3 = t["pos"] + to.normalized() * float(t["speed"]) * dt
				p.y = Terrain.height(p.x, p.z)
				t["pos"] = p
				moved = true
		if t["fall"] >= 0.0 and float(t["fall"]) < 1.0:
			t["fall"] = minf(float(t["fall"]) + dt / FALL_T, 1.0)
			moved = true
			if float(t["fall"]) >= 1.0 and Game.sfx:
				Game.sfx.play("tree_crash", -6.0 if t["kind"] == "grappler" else -12.0, 0.15, _dist(t), 1.4 if t["kind"] != "grappler" else 1.0)
		if float(t["shake"]) > 0.0:
			t["shake"] = maxf(float(t["shake"]) - dt * 3.0, 0.0)
			moved = true
		if moved:
			_place(t)
	_tick_chips(dt)


## The board's pose: lying back flat (rise 0), standing (1), a hit's shudder, falling over
## backwards once it's dead (fall 0..1, with a bounce at the end). The frame never moves.
func _place(t: Dictionary) -> void:
	var node: Node3D = t["node"]
	node.position = t["pos"]
	node.scale = Vector3.ONE * float(t.get("k", 1.0))
	node.rotation = Vector3(0, float(t["yaw"]), 0)
	var tilt := 0.0
	var r := float(t["rise"])
	tilt = (1.0 - _ease_out(r)) * deg_to_rad(-88.0)
	var f := float(t["fall"])
	if f >= 0.0:
		var e := f * f  # gravity: slow off the vertical, fast at the end...
		var bounce := sin(clampf((f - 0.82) / 0.18, 0.0, 1.0) * PI) * 0.12 if f > 0.82 else 0.0  # ...and a bounce
		tilt = deg_to_rad(-86.0) * minf(e / 0.67, 1.0) + bounce
	var sh := float(t["shake"])
	var wob := sin(Time.get_ticks_msec() * 0.045) * sh * deg_to_rad(5.0)
	var b: MeshInstance3D = t["board"]
	b.rotation = Vector3(tilt + wob, 0, wob * 0.4)
	(t["frame"] as MeshInstance3D).visible = r > 0.05 or t.get("popup", false)  # the posts go up with it (a pop-up rig's are always there)


static func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)


# --- hits ---

## The first live board the segment a -> b passes through: [target, point], or [].
func trace(a: Vector3, b: Vector3) -> Array:
	var best_t := 2.0
	var best: Dictionary = {}
	for t in targets:
		if not t["alive"] or float(t["rise"]) < 0.8:
			continue
		var p: Vector3 = t["pos"]
		var hw := float(t["w"]) * 0.46
		var hh := float(t["h"]) * 0.5
		# In the board's frame (x across, y up, z through it).
		var yaw := float(t["yaw"])
		var co := cos(yaw)
		var si := sin(yaw)
		var la := _local(a - p, co, si)
		var lb := _local(b - p, co, si)
		var ht := _seg_box(la, lb, Vector3(-hw, 0.0, -0.8), Vector3(hw, hh * 2.0, 0.8))
		if ht < best_t:
			best_t = ht
			best = t
	if best.is_empty():
		return []
	return [best, a.lerp(b, best_t)]


static func _local(v: Vector3, co: float, si: float) -> Vector3:
	return Vector3(v.x * co - v.z * si, v.y, v.x * si + v.z * co)


## Slab test: where (0..1) the segment enters the box, 2.0 if it misses.
static func _seg_box(a: Vector3, b: Vector3, lo: Vector3, hi: Vector3) -> float:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for i in 3:
		if absf(d[i]) < 0.000001:
			if a[i] < lo[i] or a[i] > hi[i]:
				return 2.0
			continue
		var ta := (lo[i] - a[i]) / d[i]
		var tb := (hi[i] - a[i]) / d[i]
		if ta > tb:
			var s := ta
			ta = tb
			tb = s
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return 2.0
	return t0


## A round (or a shell's blast) hits it: chips fly; past its hp it snaps off and falls.
func hit(t: Dictionary, dmg: float, at: Vector3, dir: Vector3) -> void:
	if not t["alive"]:
		return
	if bool(t.get("armour", false)) and dir.dot(Vector3(-sin(float(t["yaw"])), 0.0, -cos(float(t["yaw"])))) * float(t.get("armour_side", 1.0)) < 0.0:
		# (an armour-faced board, the simulator's BACK SHOT: a round into the painted face rings off the steel, sparks,
		# no harm; only the bare back takes it, as a Destroyer-class's shell; "armour_side" -1: the other way round)
		if Game.gore != null:
			for i in 3:
				Game.gore.spark(at, (-dir + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.8), randf_range(-0.6, 0.6))) * 40.0)
		if Game.sfx and randf() < 0.35:
			Game.sfx.play("sword_clang", -10.0, 0.2, _dist(t), 1.6)
		t["shake"] = minf(float(t["shake"]) + 0.15, 1.0)
		t["armour_hits"] = int(t.get("armour_hits", 0)) + 1
		return
	t["hp"] = float(t["hp"]) - dmg
	t["shake"] = minf(float(t["shake"]) + 0.5 + dmg * 0.05, 1.0)
	_splinter(at, dir, 2 if dmg < 5.0 else 6, 0.6 if t["kind"] != "grappler" else 1.0)
	if Game.sfx and randf() < 0.5:
		Game.sfx.play("wood_snap", -14.0, 0.25, _dist(t), 1.5)
	if float(t["hp"]) <= 0.0:
		t["alive"] = false
		t["moving"] = false
		t["fall"] = 0.0
		_splinter(at, dir, 10 if t["kind"] != "grappler" else 22, 1.2 if t["kind"] != "grappler" else 2.2)
		if Game.sfx:
			Game.sfx.play("wood_snap", -4.0 if t["kind"] == "grappler" else -8.0, 0.15, _dist(t), 0.9)
		killed.emit(t)


func splash(at: Vector3, r: float, dmg: float) -> void:
	for t in targets:
		if not t["alive"] or float(t["rise"]) < 0.8:
			continue
		var c := aim_point(t)
		var d := c.distance_to(at)
		var reach := r + float(t["w"]) * 0.5
		if d < reach:
			hit(t, dmg * clampf(1.0 - d / reach, 0.2, 1.0), at, (c - at).normalized())


## Splinters off the face: chunks of ply tumbling away from the hit, falling.
func _splinter(at: Vector3, dir: Vector3, n: int, size: float) -> void:
	for i in n:
		if _chips.size() > 120:
			break
		var mi := MeshInstance3D.new()
		mi.mesh = _chip_mesh
		mi.material_override = _chip_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3.ONE * size * randf_range(0.5, 1.4)
		add_child(mi)
		mi.position = at  # (world coordinates: this node sits at the world root's origin)
		var v := dir * randf_range(4.0, 12.0) + Vector3(randf_range(-6, 6), randf_range(3, 11), randf_range(-6, 6))
		_chips.append([mi, v, Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), randf_range(1.6, 2.6)])


func _tick_chips(dt: float) -> void:
	for i in range(_chips.size() - 1, -1, -1):
		var c: Array = _chips[i]
		var mi: MeshInstance3D = c[0]
		c[3] = float(c[3]) - dt
		if float(c[3]) <= 0.0:
			mi.queue_free()
			_chips.remove_at(i)
			continue
		var v: Vector3 = c[1]
		v.y -= 11.0 * dt
		var p := mi.position + v * dt
		var g := Terrain.height(p.x, p.z)
		if p.y < g + 0.05:
			p.y = g + 0.05
			v = Vector3(v.x * 0.3, absf(v.y) * 0.25, v.z * 0.3)
			c[2] = (c[2] as Vector3) * 0.4
		c[1] = v
		mi.position = p
		mi.rotation += (c[2] as Vector3) * dt


# --- the meshes: a painted plywood silhouette, and its posts and skid ---------------------------

## Side-on silhouettes (x across, y up, metres; the board's size) and the paint on them:
## [colour, polygon] patches drawn on the face, crude and a little off the outline.
static func _shape(kind: String) -> Dictionary:
	match kind:
		"dummy", "dummy_wide", "dummy_big", "dummy_back":
			var dk: Dictionary = KINDS[kind]
			var bw := float(dk["w"])
			var bh := float(dk["h"])
			var cx := bw * 0.5
			var cy := bh * 0.58
			var rr := minf(bw, bh) * 0.36
			var c := minf(bw, bh) * 0.1  # (the board's cut corners)
			var bout := PackedVector2Array([Vector2(c, 0.0), Vector2(bw - c, 0.0), Vector2(bw, c), Vector2(bw, bh - c), Vector2(bw - c, bh), Vector2(c, bh), Vector2(0.0, bh - c), Vector2(0.0, c)])
			var bpaint := [[Color(0.44, 0.47, 0.46), bout]]
			# A black-and-yellow hazard band across the foot, a ring and a bull on the chest.
			var band := bh * 0.14
			var n := 8
			for i in n:
				bpaint.append([Color(0.86, 0.66, 0.08) if i % 2 == 0 else Color(0.07, 0.07, 0.07), _rect(c * 0.3 + (bw - c * 0.6) * float(i) / n, 0.04, (bw - c * 0.6) / n, band)])
			bpaint.append([Color(0.93, 0.92, 0.86), _ring(Vector2(cx, cy), rr, rr * 0.72, 16), "ring"])
			bpaint.append([Color(0.85, 0.15, 0.1), _ring(Vector2(cx, cy), rr * 0.3, 0.0, 12)])
			var sn: Array = _stencil("SIM", Vector2(bw * 0.12, bh * 0.2), minf(bw, bh) * 0.11)
			return {"out": bout, "paint": bpaint + sn, "posts": [bw * 0.28, bw * 0.72], "post_h": bh * 0.7}
		"tank":
			# Tank-class: a squat dome on six stubby legs, a jaw of teeth at the front (+x).
			var out := PackedVector2Array([Vector2(-2.3, 1.1), Vector2(-2.0, 0.0), Vector2(-1.65, 0.0), Vector2(-1.5, 0.85),
				Vector2(-0.8, 0.85), Vector2(-0.7, 0.0), Vector2(-0.35, 0.0), Vector2(-0.25, 0.85), Vector2(0.45, 0.85),
				Vector2(0.55, 0.0), Vector2(0.9, 0.0), Vector2(1.0, 0.85), Vector2(1.55, 0.85), Vector2(1.75, 0.0),
				Vector2(2.1, 0.0), Vector2(2.15, 0.9), Vector2(2.5, 0.95), Vector2(2.45, 1.35), Vector2(2.55, 1.75),
				Vector2(2.2, 2.2), Vector2(1.5, 2.65), Vector2(0.5, 2.9), Vector2(-0.6, 2.85), Vector2(-1.6, 2.5),
				Vector2(-2.2, 1.9)])
			var paint := [
				[Color(0.66, 0.15, 0.1), out],
				# The mouth: a black band with a row of white teeth.
				[Color(0.08, 0.05, 0.05), PackedVector2Array([Vector2(1.3, 1.05), Vector2(2.45, 1.0), Vector2(2.5, 1.7), Vector2(1.5, 1.6)])],
				[Color(0.92, 0.9, 0.82), PackedVector2Array([Vector2(1.55, 1.58), Vector2(1.7, 1.25), Vector2(1.85, 1.6)])],
				[Color(0.92, 0.9, 0.82), PackedVector2Array([Vector2(1.85, 1.62), Vector2(2.0, 1.28), Vector2(2.15, 1.65)])],
				[Color(0.92, 0.9, 0.82), PackedVector2Array([Vector2(2.15, 1.66), Vector2(2.28, 1.3), Vector2(2.42, 1.68)])],
				[Color(0.92, 0.9, 0.82), PackedVector2Array([Vector2(1.6, 1.07), Vector2(1.75, 1.35), Vector2(1.9, 1.06)])],
				[Color(0.92, 0.9, 0.82), PackedVector2Array([Vector2(1.95, 1.05), Vector2(2.1, 1.33), Vector2(2.25, 1.03)])],
				# A darker red back, brushed on unevenly, and a pale aim ring someone added.
				[Color(0.45, 0.08, 0.06), PackedVector2Array([Vector2(-1.9, 1.9), Vector2(-0.5, 2.7), Vector2(0.6, 2.75), Vector2(-0.2, 2.3), Vector2(-1.6, 1.5)])],
				[Color(0.95, 0.93, 0.85), _ring(Vector2(-0.3, 1.75), 0.55, 0.42, 10), "ring"],
				[Color(0.95, 0.93, 0.85), _rect(-0.33, 1.02, 0.04, 0.2)],
				[Color(0.95, 0.93, 0.85), _rect(-0.05, 1.08, 0.035, 0.14)],
				[Color(0.08, 0.05, 0.05), _rect(1.62, 0.86, 0.04, 0.2)],
			] + _stencil("07", Vector2(0.55, 1.9), 0.42)
			return {"out": out, "paint": paint, "posts": [-1.2, 1.0], "post_h": 2.2}
		"warrior":
			# Soldier-class: a big bulbous head on a thin body, long arms hanging, two legs.
			var out := PackedVector2Array([Vector2(-0.55, 0.0), Vector2(-0.3, 0.0), Vector2(-0.25, 1.1), Vector2(0.05, 1.1),
				Vector2(0.15, 0.0), Vector2(0.45, 0.0), Vector2(0.35, 1.25), Vector2(0.7, 1.5), Vector2(1.05, 0.7),
				Vector2(1.25, 0.75), Vector2(1.0, 1.75), Vector2(1.2, 2.2), Vector2(1.25, 2.75), Vector2(0.95, 3.2),
				Vector2(0.3, 3.3), Vector2(-0.35, 3.05), Vector2(-0.6, 2.5), Vector2(-0.5, 1.95), Vector2(-0.95, 1.4),
				Vector2(-1.25, 0.6), Vector2(-1.05, 0.55), Vector2(-0.7, 1.2), Vector2(-0.45, 1.25)])
			var paint := [
				[Color(0.86, 0.79, 0.72), out],
				[Color(0.75, 0.55, 0.52), PackedVector2Array([Vector2(-0.4, 2.0), Vector2(0.9, 1.95), Vector2(1.1, 2.3), Vector2(-0.45, 2.35)])],
				[Color(0.07, 0.05, 0.05), PackedVector2Array([Vector2(0.1, 2.12), Vector2(1.15, 2.22), Vector2(1.1, 2.48), Vector2(0.15, 2.38)])],
				[Color(0.95, 0.93, 0.86), PackedVector2Array([Vector2(0.3, 2.36), Vector2(0.45, 2.16), Vector2(0.6, 2.38)])],
				[Color(0.95, 0.93, 0.86), PackedVector2Array([Vector2(0.65, 2.4), Vector2(0.8, 2.18), Vector2(0.95, 2.42)])],
				[Color(0.95, 0.93, 0.86), _ring(Vector2(0.05, 1.5), 0.32, 0.22, 8), "ring"],
				[Color(0.07, 0.05, 0.05), _rect(0.5, 1.95, 0.03, 0.18)],
			] + _stencil("12", Vector2(-0.42, 2.55), 0.3)
			return {"out": out, "paint": paint, "posts": [-0.15], "post_h": 2.4}
		_:
			# Grappler-class: a hunched mass on two thick legs, a small head, and the huge claw arm
			# held out in front like a mantis, the blade hanging down to a hooked tip.
			var out := PackedVector2Array([Vector2(-3.8, 0.0), Vector2(-2.4, 0.0), Vector2(-2.0, 3.0), Vector2(0.0, 3.0),
				Vector2(0.4, 0.0), Vector2(1.8, 0.0), Vector2(1.8, 3.4), Vector2(2.6, 4.6), Vector2(4.6, 5.2),
				Vector2(6.3, 3.4), Vector2(6.7, 1.2), Vector2(7.3, 3.4), Vector2(6.8, 6.0), Vector2(4.9, 7.7),
				Vector2(3.4, 8.2), Vector2(3.1, 8.9), Vector2(4.1, 9.4), Vector2(3.6, 10.3), Vector2(2.5, 10.4),
				Vector2(1.8, 10.0), Vector2(0.8, 11.2), Vector2(-0.8, 12.3), Vector2(-2.6, 11.9), Vector2(-3.9, 10.4),
				Vector2(-4.6, 7.0), Vector2(-4.6, 3.6)])
			var paint := [
				[Color(0.8, 0.73, 0.64), out],
				# The arm and claw darker, the hide streaked, a crude grin, the aim ring.
				[Color(0.5, 0.44, 0.4), PackedVector2Array([Vector2(2.7, 4.8), Vector2(4.6, 5.3), Vector2(6.3, 3.5), Vector2(6.7, 1.3),
					Vector2(7.2, 3.4), Vector2(6.7, 5.9), Vector2(4.9, 7.6), Vector2(3.3, 8.0)])],
				[Color(0.62, 0.42, 0.37), PackedVector2Array([Vector2(-3.7, 9.4), Vector2(-1.2, 11.6), Vector2(0.3, 11.3), Vector2(-2.8, 8.4)])],
				[Color(0.62, 0.42, 0.37), PackedVector2Array([Vector2(-4.4, 5.4), Vector2(-3.2, 6.6), Vector2(-2.9, 6.0), Vector2(-4.3, 4.4)])],
				[Color(0.07, 0.05, 0.05), PackedVector2Array([Vector2(3.0, 9.15), Vector2(4.0, 9.45), Vector2(3.85, 9.85), Vector2(3.05, 9.65)])],
				[Color(0.95, 0.93, 0.86), PackedVector2Array([Vector2(3.2, 9.62), Vector2(3.35, 9.25), Vector2(3.5, 9.66)])],
				[Color(0.95, 0.93, 0.86), PackedVector2Array([Vector2(3.55, 9.72), Vector2(3.7, 9.35), Vector2(3.85, 9.76)])],
				# Where the sheets of ply butt together: dark seams down the board.
				[Color(0.3, 0.24, 0.18), _rect(-1.65, 3.15, 0.07, 8.9)],
				[Color(0.3, 0.24, 0.18), _rect(1.15, 0.2, 0.07, 9.6)],
				[Color(0.95, 0.93, 0.86), _ring(Vector2(-0.3, 7.2), 1.6, 1.2, 12), "ring"],
				[Color(0.85, 0.15, 0.1), _ring(Vector2(-0.3, 7.2), 0.55, 0.0, 8)],
				[Color(0.85, 0.15, 0.1), _rect(-0.4, 5.9, 0.08, 0.75)],
				[Color(0.95, 0.93, 0.86), _rect(0.6, 5.3, 0.07, 0.6)],
			] + _stencil("02", Vector2(-4.0, 4.1), 1.0)
			return {"out": out, "paint": paint, "posts": [-2.8, -0.2, 2.2], "post_h": 8.0}


## A painted strip: x, y of its bottom-left corner, width, height.
static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


## A crude stencilled number (seven-segment strokes, sprayed black): paint entries.
const SEGS := {"0": "abcdef", "1": "bc", "2": "abged", "7": "abc"}
static func _stencil(text: String, at: Vector2, h: float) -> Array:
	var out := []
	var w := h * 0.55
	var t := h * 0.15
	var x := at.x
	for ch in text:
		for sg in String(SEGS.get(ch, "")):
			var r: PackedVector2Array
			match sg:
				"a": r = _rect(x, at.y + h - t, w, t)
				"b": r = _rect(x + w - t, at.y + h * 0.5, t, h * 0.5)
				"c": r = _rect(x + w - t, at.y, t, h * 0.5)
				"d": r = _rect(x, at.y, w, t)
				"e": r = _rect(x, at.y, t, h * 0.5)
				"f": r = _rect(x, at.y + h * 0.5, t, h * 0.5)
				"g": r = _rect(x, at.y + h * 0.5 - t * 0.5, w, t)
			out.append([Color(0.06, 0.05, 0.05), r])
		x += w + h * 0.22
	return out


## The polygon pulled in by about d (each corner along its inward bisector, a little uneven).
static func _inset(poly: PackedVector2Array, d: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	var sgn := 1.0 if area > 0.0 else -1.0
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[(i - 1 + poly.size()) % poly.size()]
		var b := poly[i]
		var c := poly[(i + 1) % poly.size()]
		var n1 := Vector2(-(b - a).y, (b - a).x).normalized() * sgn
		var n2 := Vector2(-(c - b).y, (c - b).x).normalized() * sgn
		var n := (n1 + n2).normalized() if (n1 + n2).length() > 0.01 else n1
		out.append(b + n * d * rng.randf_range(0.4, 1.6))
	return out


## A ring's triangles: its points are the outer loop then the inner loop (n + 1 each).
static func _ring_tris(count: int) -> PackedInt32Array:
	var n := count / 2
	var idx := PackedInt32Array()
	for i in n - 1:
		idx.append_array([i, i + 1, n + i])
		idx.append_array([i + 1, n + i + 1, n + i])
	return idx


## A ring (paint entries with a third field, "ring": see _ring_tris) or a disc (inner 0: a
## plain polygon).
static func _ring(c: Vector2, ro: float, ri: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := TAU * i / n
		p.append(c + Vector2(cos(a), sin(a)) * ro * Vector2(1.0, 1.08))
	if ri <= 0.0:
		p.remove_at(p.size() - 1)
		return p
	for i in n + 1:
		var a := TAU * i / n
		p.append(c + Vector2(cos(a), sin(a)) * ri)
	return p


## [board, frame]: the node's -z faces the pilot, so the painted face is the -z side; the back
## (+z) is bare ply with battens, the posts and skid behind it.
static func _build(kind: String) -> Array:
	var sh := _shape(kind)
	var out: PackedVector2Array = sh["out"]
	var k: Dictionary = KINDS[kind]
	# The silhouettes are drawn at a nominal size: scale them to the board.
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in out:
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	var sc := Vector2(float(k["w"]) / (hi.x - lo.x), float(k["h"]) / (hi.y - lo.y))
	var off := Vector2(-(lo.x + hi.x) * 0.5, -lo.y)
	# (x mirrored: the painted face is the node's -z side, so seen from the front the drawing reads as drawn)
	var to3 := func(v: Vector2, z: float) -> Vector3: return Vector3(-(v.x + off.x) * sc.x, (v.y + off.y) * sc.y, z)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zf := -THICK * 0.5
	var zb := THICK * 0.5
	# The face: bare ply, then paint patch over patch (each a hair further out so they don't
	# fight). The body coat is brushed on short of the sawn edge, unevenly: raw wood shows round it.
	var paint: Array = [[PLY, out]] + sh["paint"]
	var edge := 0.1 if kind != "grappler" else 0.22
	for i in paint.size():
		var col: Color = paint[i][0]
		var poly: PackedVector2Array = paint[i][1]
		if i == 1:
			poly = _inset(poly, edge / sc.x, rng)
		var idx := _ring_tris(poly.size()) if paint[i].size() > 2 else Geometry2D.triangulate_polygon(poly)
		var z := zf - 0.004 * i
		for j in range(0, idx.size(), 3):
			# Brushwork: every triangle a slightly different shade.
			var c := col.darkened(rng.randf_range(-0.06, 0.1))
			for q in [idx[j], idx[j + 2], idx[j + 1]]:
				st.set_color(c)
				st.set_normal(Vector3(0, 0, -1))
				st.add_vertex(to3.call(poly[q], z))
	# The back: bare ply (THE BACK SHOT's: steel plate).
	var steel := kind == "dummy_back"
	var bi := Geometry2D.triangulate_polygon(out)
	for j in range(0, bi.size(), 3):
		var c := (STEEL if steel else PLY).darkened(rng.randf_range(0.0, 0.12))
		for q in [bi[j], bi[j + 1], bi[j + 2]]:
			st.set_color(c)
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(to3.call(out[q], zb))
	# The sawn edge all round: raw, lighter ply.
	for i in out.size():
		var a: Vector2 = out[i]
		var b: Vector2 = out[(i + 1) % out.size()]
		var n2 := Vector2(b.y - a.y, -(b.x - a.x)).normalized()
		var n := Vector3(n2.x, n2.y, 0)
		var c := PLY.lightened(0.08)
		for v in [to3.call(a, zf), to3.call(b, zf), to3.call(b, zb), to3.call(a, zf), to3.call(b, zb), to3.call(a, zb)]:
			st.set_color(c)
			st.set_normal(n)
			st.add_vertex(v)
	# Battens across the back, holding the sheets together.
	var w := float(k["w"])
	var h := float(k["h"])
	for y in [h * 0.3, h * 0.65]:
		_box(st, Vector3(0, y, zb + 0.08), Vector3(w * 0.7, 0.18, 0.14), PLY_DARK if not steel else STEEL.darkened(0.3))
	if steel:
		_box(st, Vector3(0, h * 0.5, zb + 0.75), Vector3(w * 0.94, h * 0.94, 0.25), STEEL)  # (over the posts)
		for y in 3:
			_box(st, Vector3(0, h * (0.2 + 0.3 * y), zb + 0.9), Vector3(w * 0.9, 0.5, 0.12), STEEL.darkened(0.35))
	var board := st.commit()
	# The frame: posts behind the board (it's hinged at their foot), braces down to a skid.
	var fs := SurfaceTool.new()
	fs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ph := minf(float(sh["post_h"]), h * 0.8)
	var pw := 0.28 if kind != "grappler" else 0.55
	for px in sh["posts"]:
		var x := -(float(px) + off.x) * sc.x
		_box(fs, Vector3(x, ph * 0.5, zb + 0.35), Vector3(pw, ph, pw), POST)
		# A brace from high on the post down and back to the skid.
		var top := Vector3(x, ph * 0.75, zb + 0.35)
		var foot := Vector3(x, 0.15, zb + 0.35 + ph * 0.6)
		_beam(fs, top, foot, pw * 0.8, POST.darkened(0.1))
	# The skid: a heavy timber along the ground under it all, and the tow eye at the front.
	_box(fs, Vector3(0, 0.15, zb + 0.35), Vector3(w * 0.95, 0.3, pw * 1.4), POST.darkened(0.2))
	# The ground it's been dragged over: a dark scuffed patch under it all.
	_box(fs, Vector3(0, 0.02, zb + ph * 0.3), Vector3(w * 1.05, 0.04, ph * 0.6 + 1.6), Color(0.22, 0.2, 0.14))
	_box(fs, Vector3(0, 0.15, zb + 0.35 + ph * 0.3), Vector3(pw * 1.2, 0.3, ph * 0.75), POST.darkened(0.2))
	var frame := fs.commit()
	return [board, frame]


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := c + n * h
		var uu := u * h
		var vv := v * h
		var shade := col.darkened(0.15 if n.y < 0.5 else 0.0)
		for p in [o - uu - vv, o + uu - vv, o + uu + vv, o - uu - vv, o + uu + vv, o - uu + vv]:
			st.set_color(shade)
			st.set_normal(n)
			st.add_vertex(p)


## A square timber from a to b.
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var len := d.length()
	var basis := Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT)
	var c := (a + b) * 0.5
	var tmp := SurfaceTool.new()
	tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(tmp, Vector3.ZERO, Vector3(t, t, len), col)
	var arrays := tmp.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in verts.size():
		st.set_color(cols[i])
		st.set_normal(basis * norms[i])
		st.add_vertex(c + basis * verts[i])
