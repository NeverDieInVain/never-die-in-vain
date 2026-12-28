class_name EvacCrowd
extends Node3D
## REFUGEE EXTRACTION's civilians on foot (scripts/evac.gd): every figure in one MultiMesh (one draw
## call), its legs and arms swung in the vertex shader, its clothes picked from a palette there. A
## CLUMP is a group of people moving together (a street's worth walking to the square, the crowd
## waiting at the bus station, a family running); each figure stands for Evac.k people. When people
## die their figures fall where they stood and stay (dark, face down: grim, not gratuitous); boarding
## figures just go (they're on the bus).
##
## Cost: FIG_MAX figures; the transforms of the living are written into one packed buffer and handed
## to the MultiMeshes once a frame (corpses are written once). The ground under a clump is read at its
## centre (towns are levelled), not per figure.
##
## The figure (v2, 2026-10-23, the Developer: "the civilians' heads clip / see through"): modelled in
## Blender (tools/blender/civilian_v2.py -> assets/civilians/civilian_v2.glb + civilian_tex.png): ~150
## triangles near (a shaped head with a painted face and hair, a torso, limbs, shoes; long hair and a
## rucksack the shader folds away per figure), ~50 far. The old boxes were wound inside out, so cull_back
## showed the far inside walls through the head. Per figure the shader picks a top / trousers / hair /
## skin / bag colour and a clothing style (shirt, jacket, sweater, anorak; trousers, skirt, long coat,
## turn-ups; long or short sleeves) from its custom data.
## LOD: two MultiMeshes over the SAME buffer: the near mesh draws only the figures flagged near (their
## palette value + 2: a clump within NEAR_D of the camera, the zoom inset's magnification counted; a
## corpse checked round-robin), the far mesh everyone else; each shader folds the others' vertices to a
## point (no triangles raster). Flags are written a few times a second, only when they change.
## --civ=v1 (A/B benches): the old box figure, one MultiMesh.

const FIG_MAX := 1400
const NEAR_D := 55.0  # m from the camera to a clump's edge: nearer, the full figure (+ LOD_HYST to drop back)
const LOD_HYST := 10.0
const LOD_EVERY := 0.2  # s between LOD choices
const CORPSE_CHECKS := 240  # corpses looked at per LOD choice (round-robin)
const MESH_GLB := "res://assets/civilians/civilian_v2.glb"
const TEX_PATH := "res://assets/civilians/civilian_tex.png"
static var v1 := "--civ=v1" in OS.get_cmdline_user_args()
## The graphics page's CROWD DENSITY (Game.gfx("crowd"), read once per mission): the share of the
## figures drawn. Evac's civilians, their numbers and their fates are the same; each figure just
## stands for more of them (fewer drawn, a smaller pool). clump_new / clump_figs take the full count.
var density := clampf(float(Game.gfx("crowd")), 0.1, 1.0)
var _cap := maxi(int(FIG_MAX * density), 64)
const STRIDE := 16  # floats per instance: 12 transform + 4 custom
const HIDE_Y := -10000.0
const COLUMN_W := 3.2  # m either side of a walking crowd's line (the streets: scripts/evac_paths.gd keeps it 2.5 m off the walls)

var mm: MultiMesh  # the far figures (v1: everyone)
var mmi: MultiMeshInstance3D
var mm_near: MultiMesh  # the near figures: the same buffer
var mmi_near: MultiMeshInstance3D
var _nearf := PackedByteArray()  # figure -> 1 while drawn near
var _lod_t := 0.0
var _corpse_rr := 0
var buf := PackedFloat32Array()
var _free: Array[int] = []
## THE CROWD TRIM (Codex's, the Developer 2026-12-14: "Yes, both"): the crowd's two MultiMeshes drew every slot, in use or not
## (about a million triangles a pass with the rebuilt civilian, a few dozen people on screen). Each now draws only up to its
## last slot in use (visible_instance_count), worked out again when a figure joins, leaves or changes level, never on
## movement alone. Slots keep their own numbers and shader data: the same picture. --crowd-trim=off: every slot, as before.
# 0 free, 1 far, 2 near.
var _draw_slots := PackedByteArray()
var _ends_dirty := true
static var _trim_draws := not "--crowd-trim=off" in OS.get_cmdline_user_args()
var _corpses: Array[int] = []  # oldest first (recycled when the pool runs dry)
var clumps: Array = []  # handle -> {figs: Array[int], pos, yaw, gait, spread, seed, alive}
var _dirty := true
var _t := 0.0
## THE HANDLES STILL IN PLAY (stage 3 of docs/multicore_plan.md, 2026-12-08): clumps keeps every handle ever given (the freed
## ones stay), and the frame's write and the LOD choice walked them all. _dirty_h: the handles marked for a write since the
## last one (written in handle order, as before); _alive_h: the handles not yet seen freed, in order (the LOD choice drops
## the freed as it meets them). Evac's --crowd-list=off: the whole walks. --crowd-parity: each walk checks that what its
## list leaves out the whole walk would have passed over.
static var _lists := not ("--crowd-list=off" in OS.get_cmdline_user_args())
static var _par := "--crowd-parity" in OS.get_cmdline_user_args()
var _dirty_h := PackedInt32Array()
var _alive_h := PackedInt32Array()
var _par_n := PackedInt64Array([0, 0, 0])  # (--crowd-parity) writes checked, LOD choices checked, different


func _mark(c: Dictionary, h: int) -> void:
	if not c["dirty"]:
		c["dirty"] = true
		_dirty_h.append(h)
	_dirty = true


func par_ok() -> bool:
	return _par_n[2] == 0 and _par_n[0] > 0


func par_line() -> String:
	return "the figures' lists: %d writes and %d LOD choices checked, %d different" % [_par_n[0], _par_n[1], _par_n[2]]


func _par_bad(what: String) -> void:
	_par_n[2] += 1
	if _par_n[2] <= 12:
		LogBatch.out("CROWD PARITY DIFF frame %d: %s" % [Engine.get_process_frames(), what])


func _ready() -> void:
	name = "EvacCrowd"
	_nearf.resize(_cap)
	buf.resize(_cap * STRIDE)
	for i in _cap:
		_write_hidden(i)
		_free.append(_cap - 1 - i)
	var lods := figure_lods()
	mmi = _new_mmi(lods[1] if lods.size() > 1 else lods[0], true)
	mm = mmi.multimesh
	if lods.size() > 1:
		mmi_near = _new_mmi(lods[0], false)
		mm_near = mmi_near.multimesh
		if _trim_draws:
			_draw_slots.resize(_cap)
			mm.visible_instance_count = 0
			mm_near.visible_instance_count = 0


func _new_mmi(mesh: Mesh, far: bool) -> MultiMeshInstance3D:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = _cap
	m.buffer = buf
	m.custom_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 2000, 40000))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _shader(far)
	if not v1:
		mat.set_shader_parameter("tex", figure_tex())
	mi.material_override = mat
	add_child(mi)
	return mi


## A new clump (returns its handle).
func clump_new(pos: Vector3, figs: int, seed: int, gait := 1.0, spread := 1.1) -> int:
	var c := {"figs": [], "pos": pos, "yaw": 0.0, "gait": gait, "spread": spread, "seed": seed, "alive": true, "y": ground_y(pos.x, pos.z), "y_at": pos, "dirty": true}
	clumps.append(c)
	var h := clumps.size() - 1
	_dirty_h.append(h)
	_alive_h.append(h)
	_grow(c, _drawn(figs))
	_dirty = true
	return h


## Move a clump / change how it walks. figs < what it has: the excess fall dead where they are.
func clump_set(h: int, pos: Vector3, yaw: float, gait: float, spread: float) -> void:
	var c: Dictionary = clumps[h]
	if not c["alive"]:
		return
	# (the ground re-read every 2 m it has gone since the last read: THE SEAWALL 2026-12-05 #16 "this civ group looks buggy as hell":
	# it was measured from the last frame's position, never 2 m off at a walk, so a crowd kept its spawn point's height the whole
	# way and walked half sunk into the streets or over them)
	var ya: Vector3 = c.get("y_at", c["pos"])
	if Vector2(pos.x - ya.x, pos.z - ya.z).length_squared() > 4.0:
		c["y"] = ground_y(pos.x, pos.z)
		c["y_at"] = pos
	c["pos"] = pos
	c["yaw"] = yaw
	c["gait"] = gait
	c["spread"] = spread
	_mark(c, h)


## Its head count in figures: fewer = the rest killed (corpses); more = joined.
## (flat: THE PANCAKES, REFUGEE (NEW) 2026-11-03, the Developer: "grapplers just crush and smash leaving pancaked bodies":
## the figures that fall are crushed flat and splayed on the ground, not lying face down)
func clump_figs(h: int, n: int, dead := true, flat := false) -> void:
	var c: Dictionary = clumps[h]
	if not c["alive"]:
		return
	n = _drawn(n)
	var figs: Array = c["figs"]
	while figs.size() > maxi(n, 0):
		var f: int = figs.pop_back()
		if dead:
			_kill_fig(f, c, figs.size(), flat)
		else:
			_release(f)
	if n > figs.size():
		_grow(c, n - figs.size())
	_mark(c, h)


## Gone: boarded (no corpses) or wiped out (dead = true: every figure falls).
func clump_free(h: int, dead := false) -> void:
	var c: Dictionary = clumps[h]
	if not c["alive"]:
		return
	clump_figs(h, 0, dead)
	c["alive"] = false


## THE FEEDING (BetaFeed): a figure taken out to be held, the nearest standing one of a clump within r of p (it leaves
## the clump), else the nearest corpse within r; -1 none. hold() then places it, release() puts it away (eaten: gone).
var last_take_dead := false  # (the last take(): a corpse)


func take(p: Vector3, r: float) -> int:
	var best := -1
	var bd := r
	for h in clumps.size():
		var c: Dictionary = clumps[h]
		if c["alive"] and not (c["figs"] as Array).is_empty():
			var d := Vector2(p.x - c["pos"].x, p.z - c["pos"].z).length() - float(c.get("rad", 1.0))
			if d < bd:
				bd = d
				best = h
	last_take_dead = false
	if best >= 0:
		var c: Dictionary = clumps[best]
		var f: int = (c["figs"] as Array).pop_back()
		_mark(c, best)
		return f
	var bc := -1
	bd = r
	for j in _corpses.size():
		var f: int = _corpses[j]
		var o := f * STRIDE
		var d := Vector2(buf[o + 3] - p.x, buf[o + 11] - p.z).length()
		if d < bd:
			bd = d
			bc = j
	if bc < 0:
		return -1
	last_take_dead = true
	var fc: int = _corpses[bc]
	_corpses.remove_at(bc)
	return fc


## Where a taken figure is (its feet).
func fig_pos(f: int) -> Vector3:
	var o := f * STRIDE
	return Vector3(buf[o + 3], buf[o + 7], buf[o + 11])


## A taken figure placed (t: its feet at the origin, up its height), drawn near; struggle (0 limp .. 1 fighting) its
## limbs held (the shader's HELD: they hang and kick), -1 standing still. dead: drawn as the dead (a body taken up).
## cut: the height (m) it's bitten down to (the shader drops what's above, the cut a stump; >= 1.9 whole).
func hold(f: int, t: Transform3D, struggle := -1.0, dead := false, cut := 9.0) -> void:
	var z := (1.0 if dead else 0.0) if cut >= 1.9 else (4.0 if dead else 2.0) + maxf(cut, 0.0)
	_write(f, t, Color(_hash(f + 3) * TAU, -1.0 - clampf(struggle, 0.0, 1.0) if struggle >= 0.0 else 0.0, z, _palette(f)))
	_flag(f, true)
	_dirty = true


## A taken figure gone (eaten).
func release(f: int) -> void:
	_release(f)
	_dirty = true


func fig_count(h: int) -> int:
	return (clumps[h]["figs"] as Array).size() if clumps[h]["alive"] else 0


## How many of n figures are drawn at this CROWD DENSITY (anyone left: at least one).
func _drawn(n: int) -> int:
	return n if density >= 1.0 or n <= 0 else ceili(n * density)


func _grow(c: Dictionary, n: int) -> void:
	for i in n:
		if _free.is_empty():
			if _corpses.is_empty():
				return
			var old: int = _corpses.pop_front()  # (the oldest corpse makes way)
			_write_hidden(old)
			_free.append(old)
		var f: int = _free.pop_back()
		_nearf[f] = 1 if c.get("near", false) else 0
		if not _draw_slots.is_empty():
			_draw_slots[f] = 1 + _nearf[f]
			_ends_dirty = true
		(c["figs"] as Array).append(f)


func _release(f: int) -> void:
	_nearf[f] = 0
	if not _draw_slots.is_empty():
		_draw_slots[f] = 0
		_ends_dirty = true
	_write_hidden(f)
	_free.append(f)


## A figure falls: written once where it was, lying down, darkened.
func _kill_fig(f: int, c: Dictionary, j: int, flat := false) -> void:
	var off := _offset(c, j)
	var p: Vector3 = c["pos"] + off
	var yaw := float(c["yaw"]) + _hash(f) * TAU
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	b = b.scaled(Vector3.ONE * (0.9 + 0.2 * _hash(f + 7)))
	var y := 0.18
	if flat:
		b = b * Basis.from_scale(Vector3(1.55, 1.08, 0.13))  # (crushed into the ground: splayed, a hand's thickness)
		y = 0.04
	# (on the ground where it falls, not the clump's middle's: a running column is tens of metres long)
	_write(f, Transform3D(b, Vector3(p.x, ground_y(p.x, p.z) + y, p.z)), Color(_hash(f + 3) * TAU, 0.0, 1.0, _palette(f)))
	_corpses.append(f)


## The ground people stand on: the land, or THE CITY PLANNER's street over it (its roads, junctions and pavements are filled
## up level over the land, CityGrade: a figure on the heightmap's height stood sunk in the road; Terrain.ground's own pair).
static func ground_y(x: float, z: float) -> float:
	return maxf(Terrain.height(x, z), CityGrade.top(x, z))


func _offset(c: Dictionary, j: int) -> Vector3:
	# A loose sunflower spiral, jittered per figure: dense where they wait, wider when they run.
	var a := j * 2.39996 + float(c["seed"])
	var r := float(c["spread"]) * sqrt(float(j) + 0.5)
	var jk := 1.0 + 0.6 * clampf(float(c["gait"]) - 1.0, 0.0, 1.0)  # (running: a looser crowd, stragglers)
	var jx := (_hash(j * 13 + int(c["seed"])) - 0.5) * float(c["spread"]) * jk
	var jz := (_hash(j * 17 + int(c["seed"]) + 5) - 0.5) * float(c["spread"]) * jk * 1.6
	var ox := cos(a) * r + jx
	var oz := sin(a) * r + jz
	var big := float(c["spread"]) * sqrt(float((c["figs"] as Array).size()) + 0.5)
	if float(c["gait"]) > 0.2 and big > COLUMN_W:
		# On the move: a column down the street (COLUMN_W either side of the way they're going), as
		# long as it needs to be, not a disc through the houses either side.
		var w := COLUMN_W / big
		var lx := ox * w
		var lz := oz / maxf(w, 0.22)
		var yaw := float(c["yaw"])
		return Vector3(cos(yaw) * lx + sin(yaw) * lz, 0.0, -sin(yaw) * lx + cos(yaw) * lz)
	return Vector3(ox, 0.0, oz)


var _pf_us := 0
var _pf_n := 0


## (--prof) ms a frame spent writing the figures, since the last ask.
func prof_ms() -> float:
	var r := _pf_us / 1000.0 / maxi(_pf_n, 1)
	_pf_us = 0
	_pf_n = 0
	return r


func corpse_count() -> int:
	return _corpses.size()


func _process(dt: float) -> void:
	_t += dt
	_pf_n += 1
	if mm_near:
		_lod_t -= dt
		if _lod_t <= 0.0:
			_lod_t = LOD_EVERY
			var t1 := Time.get_ticks_usec()
			_lod_tick()
			_pf_us += Time.get_ticks_usec() - t1
			Hitch.lap_s("evac.lod", t1)  # (--cpuprof: the figures' LOD choice and their buffer writes, outside the mission's sections)
	if not _dirty:
		return
	var t0 := Time.get_ticks_usec()
	_dirty = false
	# (the walk: every handle as it was, or the marked ones in handle order)
	if _lists:
		_dirty_h.sort()
		if _par:
			_par_n[0] += 1
			var kk := 0
			for h in clumps.size():
				while kk < _dirty_h.size() and _dirty_h[kk] < h:
					kk += 1
				if clumps[h]["alive"] and clumps[h]["dirty"] and not (kk < _dirty_h.size() and _dirty_h[kk] == h):
					_par_bad("handle %d is to be written and not on the list" % h)
			for j in range(1, _dirty_h.size()):
				if _dirty_h[j] == _dirty_h[j - 1]:
					_par_bad("handle %d is on the list twice" % _dirty_h[j])
	var n_w := _dirty_h.size() if _lists else clumps.size()
	for wi in n_w:
		var c: Dictionary = clumps[_dirty_h[wi] if _lists else wi]
		if not c["alive"] or not c["dirty"]:
			continue
		c["dirty"] = false
		var figs: Array = c["figs"]
		var gait := float(c["gait"])
		var y := float(c["y"])
		var pos: Vector3 = c["pos"]
		# The cheap path: the same figures in the same shape, only moved: shift their origins.
		var sig := [figs.size(), float(c["spread"]), gait, snappedf(float(c["yaw"]), 0.15)]
		if c.get("sig") == sig:
			var dp: Vector3 = pos - (c["drawn"] as Vector3)
			for f in figs:
				var o: int = f * STRIDE
				buf[o + 3] += dp.x
				buf[o + 7] = y
				buf[o + 11] += dp.z
			c["drawn"] = pos
			continue
		c["sig"] = sig
		c["drawn"] = pos
		var rad := 0.0
		for j in figs.size():
			var f: int = figs[j]
			var off := _offset(c, j)
			rad = maxf(rad, maxf(absf(off.x), absf(off.z)))
			var fy := float(c["yaw"]) + (0.0 if gait > 0.2 else (_hash(f + 11) - 0.5) * 2.4)  # (standing about: facing every which way)
			var b := Basis(Vector3.UP, fy).scaled(Vector3.ONE * (0.88 + 0.24 * _hash(f + 7)))
			_write(f, Transform3D(b, Vector3(pos.x + off.x, y, pos.z + off.z)), Color(_hash(f + 3) * TAU, gait * (0.85 + 0.3 * _hash(f + 1)), 0.0, _palette(f)))
		c["rad"] = rad * 1.42
	_dirty_h.clear()
	mm.buffer = buf
	if mm_near:
		mm_near.buffer = buf
		if _ends_dirty and not _draw_slots.is_empty():
			_ends_dirty = false
			var far_count := _draw_slots.rfind(1) + 1
			var near_count := _draw_slots.rfind(2) + 1
			if mm.visible_instance_count != far_count:
				mm.visible_instance_count = far_count
			if mm_near.visible_instance_count != near_count:
				mm_near.visible_instance_count = near_count
	_pf_us += Time.get_ticks_usec() - t0
	Hitch.lap_s("evac.figs", t0)


func mark_dirty() -> void:
	_dirty = true


## Which figures are drawn near: whole clumps by their edge's distance from the camera (and the zoom
## inset's, its magnification counted), corpses a batch at a time. Only changed flags are written.
func _lod_tick() -> void:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	var m = get_tree().current_scene
	if m != null and "chase" in m and m.chase and m.chase_cam != null:
		cam = m.chase_cam  # (the outside view)
	if cam == null:
		return
	var cp := mmi.to_local(cam.global_position)
	var zcam: Camera3D = null
	var mag := 1.0
	var z = Game.zoom
	if z != null and z.shown:
		zcam = z.cam
		mag = maxf(float(z.magnification()), 1.0)
	var zp := mmi.to_local(zcam.global_position) if zcam else Vector3.ZERO
	# (the walk: every handle as it was, or the ones not yet seen freed, the freed dropped as they're met)
	if _lists and _par:
		_par_n[1] += 1
		var kk := 0
		for h in clumps.size():
			if kk < _alive_h.size() and _alive_h[kk] == h:
				kk += 1
			elif clumps[h]["alive"]:
				_par_bad("handle %d is alive and not on the LOD list" % h)
		if kk != _alive_h.size():
			_par_bad("the LOD list is out of order (%d of %d matched)" % [kk, _alive_h.size()])
	var n_l := _alive_h.size() if _lists else clumps.size()
	var keep := 0
	for li in n_l:
		var c: Dictionary = clumps[_alive_h[li] if _lists else li]
		if not c["alive"]:
			continue
		if _lists:
			_alive_h[keep] = _alive_h[li]
			keep += 1
		var p: Vector3 = c["pos"]
		var was: bool = c.get("near", false)
		var lim := NEAR_D + (LOD_HYST if was else 0.0)
		var r := float(c.get("rad", 3.0)) + 1.5
		var want := Vector2(p.x - cp.x, p.z - cp.z).length() - r < lim
		if not want and zcam != null and zcam.is_position_in_frustum(mmi.to_global(p + Vector3(0, 1, 0))):
			want = (Vector2(p.x - zp.x, p.z - zp.z).length() - r) / mag < lim
		if want == was:
			continue
		c["near"] = want
		for f in c["figs"]:
			_flag(f, want)
	if _lists:
		_alive_h.resize(keep)
	var n := _corpses.size()
	for k in mini(CORPSE_CHECKS, n):
		_corpse_rr = (_corpse_rr + 1) % n
		var f: int = _corpses[_corpse_rr]
		var o := f * STRIDE
		var d := Vector2(buf[o + 3] - cp.x, buf[o + 11] - cp.z).length()
		var was := _nearf[f] == 1
		var want := d < NEAR_D + (LOD_HYST if was else 0.0)
		if not want and zcam != null:
			want = Vector2(buf[o + 3] - zp.x, buf[o + 11] - zp.z).length() / mag < NEAR_D
		if want != was:
			_flag(f, want)


func _flag(f: int, near: bool) -> void:
	if (_nearf[f] == 1) == near:
		return
	_nearf[f] = 1 if near else 0
	if not _draw_slots.is_empty():
		_draw_slots[f] = 1 + _nearf[f]
		_ends_dirty = true
	buf[f * STRIDE + 15] += 2.0 if near else -2.0
	_dirty = true


## A figure's colours and styles (v2: the shader decodes 64 of them; its walk phase seeds the rest).
func _palette(f: int) -> float:
	if v1:
		return floorf(_hash(f + 29) * 8.0) / 8.0 + 0.01
	return floorf(_hash(f + 29) * 64.0) / 64.0 + 0.004


func _hash(i: int) -> float:
	var x := (i * 374761393 + 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return float(x % 10000) / 10000.0


func _write(i: int, t: Transform3D, cd: Color) -> void:
	var o := i * STRIDE
	var b := t.basis
	buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = t.origin.x
	buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = t.origin.y
	buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = t.origin.z
	buf[o + 12] = cd.r; buf[o + 13] = cd.g; buf[o + 14] = cd.b; buf[o + 15] = cd.a + (2.0 if _nearf[i] == 1 else 0.0)
	_dirty = true


func _write_hidden(i: int) -> void:
	_write(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, HIDE_Y, 0)), Color(0, 0, 0, 0))


# --- the figure ---

static var _lods: Array = []
static var _tex: Texture2D
static var _from := ""  # the file they came from (Game.army_model: ARMY & CIVILIAN MODELS)


## [near, far] (v2, from the .glb), or [the v1 box figure] (--civ=v1, or the .glb missing).
static func figure_lods() -> Array:
	if not _lods.is_empty() and (v1 or _from == Game.army_model(MESH_GLB)):
		return _lods
	_from = Game.army_model(MESH_GLB)
	_tex = null
	if not v1 and ResourceLoader.exists(MESH_GLB):
		var root: Node = (load(_from) as PackedScene).instantiate()
		var near: Mesh = null
		var far: Mesh = null
		for n in root.find_children("*", "MeshInstance3D", true, false):
			if String(n.name).begins_with("civ_near"):
				near = (n as MeshInstance3D).mesh
			elif String(n.name).begins_with("civ_far"):
				far = (n as MeshInstance3D).mesh
		root.free()
		if near != null and far != null:
			_lods = [near, far]
			return _lods
		push_warning("EvacCrowd: %s has no civ_near / civ_far: the v1 figure is drawn" % MESH_GLB)
	v1 = true
	_lods = [_figure_mesh_v1()]
	return _lods


static func figure_tex() -> Texture2D:
	if _tex == null:
		_tex = load(Game.army_model(TEX_PATH))
	return _tex


## The figure drawn close (the capture tools: tools/vehicle_civ_sheet.gd).
static func _figure_mesh() -> ArrayMesh:
	return figure_lods()[0]


## v1 (--civ=v1): a civilian, 1.65 m: legs (UV.x 1 / 2), torso, arms (3 / 4), head, hair; UV.y = the limb's pivot
## height. COLOR.a = 1 on the clothes (the shader's palette tints them), 0 on skin and hair. (Wound inside out:
## the see-through heads v2 fixed. Kept only for A/B benches.)
static func _figure_mesh_v1() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth := Color(1, 1, 1, 1)
	var trousers := Color(0.55, 0.55, 0.6, 1)
	var skin := Color(0.8, 0.62, 0.48, 0)
	var hair := Color(0.08, 0.07, 0.06, 0)
	var shoes := Color(0.12, 0.1, 0.09, 0)
	for s in [-1.0, 1.0]:
		var part := 1.0 if s < 0.0 else 2.0
		_box(st, Vector3(s * 0.1, 0.42, 0.0), Vector3(0.13, 0.8, 0.15), trousers, part, 0.84)
		_box(st, Vector3(s * 0.1, 0.04, -0.04), Vector3(0.12, 0.08, 0.24), shoes, part, 0.84)
	_box(st, Vector3(0, 1.1, 0), Vector3(0.38, 0.56, 0.22), cloth, 0.0, 0.0)
	for s in [-1.0, 1.0]:
		var part := 3.0 if s < 0.0 else 4.0
		_box(st, Vector3(s * 0.25, 1.08, 0.0), Vector3(0.1, 0.52, 0.11), cloth, part, 1.34)
		_box(st, Vector3(s * 0.25, 0.8, 0.0), Vector3(0.08, 0.08, 0.08), skin, part, 1.34)
	_box(st, Vector3(0, 1.5, 0), Vector3(0.17, 0.2, 0.18), skin, 0.0, 0.0)
	_box(st, Vector3(0, 1.6, 0.01), Vector3(0.19, 0.07, 0.2), hair, 0.0, 0.0)
	st.generate_normals()
	return st.commit()


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, part: float, pivot: float) -> void:
	var h := s * 0.5
	var v := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	for fc in faces:
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(Vector2(part, pivot))
			st.add_vertex(c + (v[fc[k]] as Vector3))


static func _shader(far := true) -> Shader:
	if v1:
		return _shader_v1()
	var sh := Shader.new()
	sh.code = ("#define FAR\n" if far else "") + SHADER_V2
	return sh


## v2: UV2.x = part + 8 * region (part 0 body, 1 / 2 legs, 3 / 4 arms, 5 long hair, 6 rucksack, 7 skirt; region 0 skin,
## 1 hair, 2 top, 3 bottom, 4 shoes, 5 bag), UV2.y the limb's pivot; the atlas: R shading (0.5 none), G the
## region's second colour, B skin. INSTANCE_CUSTOM: x walk phase (it seeds the styles too), y gait (0 standing,
## 1 walking, 2 running), z dead, w = the palette index / 64, + 2 while drawn near.
const SHADER_V2 := """
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
varying vec3 v_base;
varying vec3 v_alt;
varying vec3 v_skin;
varying float v_gore;
// (sRGB-ish design colours; squared to linear where they're used)
const vec3 TOPS[16] = vec3[16](vec3(0.86, 0.86, 0.83), vec3(0.16, 0.19, 0.33), vec3(0.45, 0.45, 0.47), vec3(0.66, 0.58, 0.45),
	vec3(0.23, 0.31, 0.23), vec3(0.46, 0.13, 0.14), vec3(0.55, 0.65, 0.78), vec3(0.72, 0.56, 0.2),
	vec3(0.38, 0.27, 0.18), vec3(0.11, 0.11, 0.12), vec3(0.8, 0.56, 0.6), vec3(0.68, 0.16, 0.13),
	vec3(0.3, 0.36, 0.46), vec3(0.58, 0.55, 0.36), vec3(0.75, 0.73, 0.66), vec3(0.24, 0.24, 0.27));
const vec3 BOTS[8] = vec3[8](vec3(0.15, 0.17, 0.27), vec3(0.22, 0.22, 0.24), vec3(0.09, 0.09, 0.1), vec3(0.52, 0.46, 0.33),
	vec3(0.27, 0.35, 0.5), vec3(0.4, 0.4, 0.41), vec3(0.3, 0.22, 0.15), vec3(0.2, 0.25, 0.18));
const vec3 BAGS[6] = vec3[6](vec3(0.2, 0.24, 0.17), vec3(0.15, 0.18, 0.3), vec3(0.5, 0.16, 0.13), vec3(0.3, 0.3, 0.31),
	vec3(0.45, 0.36, 0.22), vec3(0.12, 0.12, 0.12));
const vec3 HAIRS[4] = vec3[4](vec3(0.06, 0.05, 0.05), vec3(0.17, 0.11, 0.07), vec3(0.52, 0.51, 0.5), vec3(0.32, 0.19, 0.1));
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	bool near = cd.w >= 1.5;
#ifdef FAR
	bool drop = near;
#else
	bool drop = !near;
#endif
	v_base = vec3(0.0);
	v_alt = vec3(0.0);
	v_skin = vec3(0.0);
	v_gore = 0.0;
	if (drop) {
		VERTEX = vec3(0.0, 1.2, 0.0);  // (the other LOD draws this figure: folded to a point, no triangles)
	} else {
		float pw = cd.w - (near ? 2.0 : 0.0);
		int idx = int(pw * 64.0);
		float h2 = fract(cd.x * 7.31 + 0.13);
		float h3 = fract(cd.x * 13.71 + 0.37);
		float h4 = fract(cd.x * 3.17 + 0.71);
		float h5 = fract(cd.x * 5.77 + 0.29);
		float part = mod(UV2.x, 8.0);
		float region = floor(UV2.x / 8.0 + 0.01);
		int ts = idx & 3;  // the top: 0 shirt, 1 jacket, 2 sweater, 3 anorak
		int ls = 0;  // the legs: 0 trousers, 1 skirt (a dress), 2 a long coat, 3 turn-ups
		if (ts == 1 && h3 < 0.45) { ls = 2; }
		else if (ts != 3 && h3 < 0.3) { ls = 1; }
		else if (h3 > 0.72) { ls = 3; }
		int sl = (ts == 0 && h4 < 0.3) ? 1 : 0;  // short sleeves
		bool long_hair = ls == 1 ? h4 > 0.25 : h4 > 0.86;
		bool bag = h5 < 0.42;
		if ((part > 4.5 && part < 5.5 && !long_hair) || (part > 5.5 && part < 6.5 && !bag) || (part > 6.5 && ls != 1)) {
			VERTEX = vec3(0.0, 1.2, 0.0);  // (a piece this figure doesn't have)
		} else {
			// HELD (BetaFeed, the Developer 2026-11-12: "can the humans being eaten have a simple skeleton so they arent
			// completely rigid"): y = -1 - struggle (0 limp .. 1 fighting): the legs hang to the real down (the figure's
			// tipped in the hands) and kick, the arms flail or hang.
			bool held = cd.y < -0.5;
			float strug = held ? clamp(-cd.y - 1.0, 0.0, 1.0) : 0.0;
			// (and bitten away from the head down (the Developer 2026-11-12: "no head, half torso etc"): z = 2 + the cut's
			// height (m), + 2 more for a body taken up dead; above the cut nothing, the cut a red stump)
			bool hc = cd.z > 1.99;
			float deadv = hc ? (cd.z > 3.99 ? 1.0 : 0.0) : cd.z;
			float cutv = hc ? cd.z - (cd.z > 3.99 ? 4.0 : 2.0) : 9.0;
			float gait = held ? 0.0 : cd.y * (1.0 - deadv);
			// OUT OF STEP (the Developer 2026-11-12: "so they dont all walk in unison, have them randomised and a bit chaotic"):
			// each their own pace (0.8-1.25 x the stride), a heading that wanders off the crowd's, a drift about their place in
			// it (stragglers, people pushing past), and running, a third of them with their arms up over their heads. All here
			// in the vertex shader, nothing on the CPU.
			float mv = min(gait, 2.0);
			float pace = 0.8 + 0.45 * h2;
			float sw = sin(TIME * (4.5 + 3.5 * gait) * pace + cd.x) * min(gait, 1.6) * 0.5;
			bool flail = gait > 1.4 && h5 > 0.66;
			if (VERTEX.y > cutv) {
				if (part > 4.5 || (part > 2.5 && part < 4.5 && UV2.y > cutv)) {
					VERTEX = vec3(0.0, cutv * 0.98, 0.0);  // (gone with what's above: hair, the bag, an arm off a bitten chest)
				} else {
					VERTEX.y = cutv;  // (the bitten end: a stump)
					v_gore = 1.0;
				}
			}
			if (part > 0.5 && part < 4.5) {
				float side = (part < 1.5 || part > 3.5) ? 1.0 : -1.0;
				float a = sw * side * (part > 2.5 ? 0.8 : 1.0);
				if (flail && part > 2.5) {
					a = 2.3 + 0.55 * sin(TIME * 9.0 * pace + cd.x + side * 1.7);  // (arms up, waving)
				}
				if (held) {
					vec3 dn = normalize((inverse(MODEL_MATRIX) * vec4(0.0, -1.0, 0.0, 0.0)).xyz);
					float hang = atan(-dn.z, -dn.y);  // (the limb's rest, straight down its body, swung to the world's down)
					if (part < 2.5) {
						a = hang + strug * 0.55 * sin(TIME * 11.0 * pace + cd.x + side * 1.6);  // (kicking)
					} else {
						a = mix(hang + 0.15 * side, 1.3 + 0.9 * sin(TIME * 8.5 * pace + cd.x + side * 2.1), strug);  // (clawing at it)
					}
				}
				float py = UV2.y;
				float ca = cos(a);
				float sa = sin(a);
				vec3 q = VERTEX;
				q.y -= py;
				VERTEX = vec3(q.x, q.y * ca - q.z * sa + py, q.y * sa + q.z * ca);
				NORMAL = vec3(NORMAL.x, NORMAL.y * ca - NORMAL.z * sa, NORMAL.y * sa + NORMAL.z * ca);
			}
			VERTEX.y += abs(sw) * 0.06;
			if (mv > 0.05) {
				float hd = (sin(TIME * 0.37 * (0.6 + h3) + cd.x * 3.0) * 0.28 + (h4 - 0.5) * 0.35) * min(mv, 1.0);
				float ch = cos(hd);
				float sh = sin(hd);
				VERTEX.xz = vec2(VERTEX.x * ch - VERTEX.z * sh, VERTEX.x * sh + VERTEX.z * ch);
				NORMAL.xz = vec2(NORMAL.x * ch - NORMAL.z * sh, NORMAL.x * sh + NORMAL.z * ch);
				VERTEX.x += sin(TIME * (0.5 + 0.4 * h5) + cd.x * 2.0) * 0.8 * mv;
				VERTEX.z += sin(TIME * (0.31 + 0.3 * h2) + cd.x * 5.0) * 1.3 * mv;
			}
			// The styles' cells in the atlas: the torso 48 px a style, the legs 32, the sleeves 16 (of 256).
			if (region > 1.5 && region < 2.5) {
				UV.x += part < 0.5 ? float(ts) * 0.1875 : float(sl) * 0.0625;
			} else if (region > 2.5 && region < 3.5) {
				UV.x += float(ls) * 0.125;
			}
			vec3 hair = HAIRS[h4 < 0.6 ? 0 : (h4 < 0.78 ? 1 : (h4 < 0.9 ? 2 : 3))];
			vec3 skin = mix(vec3(0.92, 0.76, 0.64), vec3(0.8, 0.62, 0.49), h3);
			vec3 top = TOPS[(idx >> 2) & 15];
			vec3 base = region < 0.5 ? skin : (region < 1.5 ? hair : (region < 2.5 ? top : (region < 3.5 ? BOTS[int(h2 * 7.99)] : (region < 4.5 ? vec3(0.1, 0.085, 0.075) : BAGS[int(h5 * 14.2) % 6]))));
			vec3 alt = region < 1.5 ? hair : (region < 2.5 ? vec3(0.85, 0.84, 0.8) : (region < 3.5 ? top : base));
			vec3 k = mix(vec3(1.0), vec3(0.32, 0.16, 0.13), deadv * 0.75);  // (the dead: darkened)
			v_base = base * base * k;
			v_alt = alt * alt * k;
			v_skin = skin * skin * k;
		}
	}
}
void fragment() {
	vec3 t = texture(tex, UV).rgb;
	ALBEDO = mix(mix(mix(v_base, v_alt, t.g), v_skin, t.b) * (t.r * 2.0), vec3(0.2, 0.008, 0.006), clamp(v_gore, 0.0, 1.0));
	ROUGHNESS = 1.0;
}
"""


static func _shader_v1() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// INSTANCE_CUSTOM: x walk phase, y gait (0 standing, 1 walking, 2 running), z dead, w palette index / 8.
varying vec3 v_col;
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float part = UV.x;
	float gait = cd.y * (1.0 - cd.z);
	float sw = sin(TIME * (4.5 + 3.5 * gait) + cd.x) * min(gait, 1.6) * 0.5;
	if (part > 0.5) {
		float side = (part < 1.5 || part > 3.5) ? 1.0 : -1.0;
		float a = sw * side * (part > 2.5 ? 0.8 : 1.0);
		float py = UV.y;
		vec3 q = VERTEX;
		q.y -= py;
		VERTEX = vec3(q.x, q.y * cos(a) - q.z * sin(a) + py, q.y * sin(a) + q.z * cos(a));
	}
	VERTEX.y += abs(sw) * 0.06;
	vec3 pal[8] = vec3[8](vec3(0.55, 0.12, 0.1), vec3(0.15, 0.22, 0.42), vec3(0.75, 0.72, 0.62), vec3(0.22, 0.3, 0.2),
		vec3(0.52, 0.42, 0.25), vec3(0.35, 0.35, 0.38), vec3(0.62, 0.5, 0.58), vec3(0.85, 0.82, 0.78));
	vec3 tint = pal[int(clamp(cd.w * 8.0, 0.0, 7.0))];
	v_col = mix(COLOR.rgb, COLOR.rgb * tint, COLOR.a);
	v_col = mix(v_col, v_col * vec3(0.32, 0.16, 0.13), cd.z * 0.75);
}
void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
}
"""
	return sh
