extends RefCounted
## Little soldiers for the front-line defences (scripts/defences.gd), the depot (depot.gd) and the
## home base (hangar_base.gd): cheap instanced figures that sell the scale next to an 18 m TSF.
## All posing and movement (idle, leaning, aiming, firing with a muzzle flash, kneeling, loading,
## walking and running up and down a trench, saluting, panicking, lying dead) is done by
## shaders/soldier.gdshader from the instance's custom data, so the CPU writes a soldier only
## when its state changes (set_pose / set_yaw / kill). They are cosmetic: a section's strength
## (defences.gd) decides how many are alive, the same on every machine. (No class_name: preloaded.)
##
## The figure, v2 (2026-10-24, the Developer: "cheap but like the civvies"): modelled in Blender
## (tools/blender/infantry_v2.py -> assets/allies/infantry_v2.glb + infantry_tex.png, the civilians'
## pipeline) on the old figure's exact skeleton (the shader's pivots), so every pose works as it
## did: the Type 88 helmet with its cover and flared brim, a painted face and chin strap, the Type 2
## camouflage (about a third of the line still in the old plain olive drab: the shader picks per
## soldier), webbing, two ammo pouches, a pack and bedroll, black boots, the Type 89 (stock,
## receiver, handguard, curved magazine, grip). 218 triangles as a rifleman draws, 60 mid, 6 far
## (the same crossed cards). Its UV2 packs part + 8 * material and kits + 16 * lod; UV is the
## texture (a multiplier on the per-soldier colour). --soldier=v1: the old GDScript figure below.
## The v1 figure (soldier_mesh): a 1998 infantryman in olive drab, ~205 triangles as drawn (helmet
## with a brim, face, chin strap, webbing and pouches, pack and bedroll, boots, a Type 89 rifle
## held in both hands); kit variants (KIT_*) swap the headgear and the pack (a radioman's set and
## aerial, an officer's field cap, a gun crew's padded helmet) by collapsing what isn't worn, and
## the shader jitters each soldier's uniform, gear and skin a little so a line isn't one clone.
## Three LODs over one vertex buffer, each its own mesh: near (every piece), mid (~55: the big
## faces of the near pieces, the very same vertices, so it poses identically) and far (6: two
## crossed cards and the muzzle flash).
## Draw calls: a caller's group (a stretch of front) far off is one node drawing its cards; within
## FAR_R it's drawn per CELL instead, each cell's near or mid node by its distance (_lod_tick, a few
## times a second; the zoom inset counts its magnification). Its MultiMeshes' bounds are tight
## (the ground under the soldiers), so the renderer culls them by the view too.

const POSE_IDLE := 0
const POSE_LEAN := 1
const POSE_AIM := 2
const POSE_FIRE := 3
const POSE_RUN := 4
const POSE_DEAD := 5
const POSE_KNEEL_AIM := 6
const POSE_KNEEL_FIRE := 7
const POSE_LOAD := 8
const POSE_POINT := 9
const POSE_WALK := 10
const POSE_SALUTE := 11
const POSE_PANIC := 12  # cowering under his arms, or blazing away wildly (by soldier)
const KIT_RIFLE := 0
const KIT_RADIO := 1
const KIT_OFFICER := 2
const KIT_CREW := 3
const NEAR_END := 1100.0  # past this a 1.75 m figure is under a pixel or two
const CELL := 150.0  # m: a group close to the camera draws per cell of this size
const NEAR_R := 80.0  # m from the camera to a cell's bounds: nearer, the full figure (near_r(): less on the low settings)
const FAR_R := 250.0  # m from the camera to a group's bounds: further, the far cards, one draw a group
const LOD_EVERY := 0.15  # s between LOD choices
# Each LOD is its own mesh (the same vertices, its own index list) in its own MultiMesh and node,
# and _lod_tick shows one by the camera's distance: a cell's near or mid node, or the group's far
# node. (Not the renderer's mesh LODs and visibility ranges: for these MultiMeshes its choices
# didn't follow the camera.) A soldier is in three MultiMeshes: a pose change writes three.

var count := 0
var _group := PackedInt32Array()  # soldier -> group
var _gi := PackedInt32Array()  # soldier -> instance in its group's MultiMesh
var _cell := PackedInt32Array()  # soldier -> cell
var _ci := PackedInt32Array()  # soldier -> instance in its cell's MultiMesh
var _pose := PackedByteArray()
var _kit := PackedByteArray()
var _phase := PackedFloat32Array()
var _run := PackedFloat32Array()
var _lift := PackedFloat32Array()
var _xf: Array[Transform3D] = []  # soldier -> world transform (y 0): kept after commit, so nothing reads a MultiMesh back
var _gcount := {}  # group -> soldiers so far (build)
var _gmm: Array[MultiMesh] = []  # by group
# By group / cell: its nodes' position, flattened: an instance sits at the node's own height (the
# ground under its soldiers), so the MultiMesh's own bounds are about where it's drawn.
var _gpos: Array[Vector3] = []
var _cmm: Array[MultiMesh] = []  # by cell: the near figures
var _cmid: Array[MultiMesh] = []  # by cell: the mid
var _cpos: Array[Vector3] = []
var _mat: ShaderMaterial
var _prof := OS.get_cmdline_user_args().has("--prof")
var _prof_acc := PackedInt32Array([0, 0, 0, 0, 0, 0])
var _prof_n := 0
var _lods: Array = []  # by group: {"far": node, "box": world AABB, "cells": [{"near", "mid", "box", "at"}], "at"}
static var _mesh: ArrayMesh  # near
static var _mid_mesh: ArrayMesh
static var _far_mesh: ArrayMesh  # the cards
static var _lod_idx := []  # [mid, far] index lists (build)
static var mesh_tris := PackedInt32Array([0, 0, 0, 0])  # near / mid / far triangles (all kits); near as a rifleman draws it
const MESH_GLB := "res://assets/allies/infantry_v2.glb"
const TEX_PATH := "res://assets/allies/infantry_tex.png"
static var v1 := "--soldier=v1" in OS.get_cmdline_user_args()  # A/B: the old GDScript figure
static var _tex: Texture2D
static var _from := ""  # the file v2's meshes came from (Game.army_model: ARMY & CIVILIAN MODELS)


## A soldier at `pos` (world; y ignored: the shader stands it on the ground), facing yaw (radians,
## 0 = -z), `lift` m above the ground (a firing step), running up and down `run` m along its
## facing if it's a runner. kit: KIT_*; -1 picks one (an officer for POSE_POINT, a gun crewman
## for POSE_LOAD, otherwise one in ten a radioman). Returns its index. Build time only (before commit).
func add(group: int, pos: Vector3, yaw: float, pose: int, phase: float, run := 0.0, lift := 0.0, kit := -1) -> int:
	var i := count
	count += 1
	_group.append(group)
	_gi.append(int(_gcount.get(group, 0)))
	_gcount[group] = int(_gcount.get(group, 0)) + 1
	_pose.append(pose)
	if kit < 0:
		kit = KIT_OFFICER if pose == POSE_POINT else (KIT_CREW if pose == POSE_LOAD else (KIT_RADIO if fposmod(sin(phase * 91.7 + 3.1) * 43758.5453, 1.0) < 0.1 else KIT_RIFLE))
	_kit.append(kit)
	_phase.append(phase)
	_run.append(run)
	_lift.append(lift)
	_xf.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.0, pos.z)))
	return i


func commit(parent: Node3D) -> void:
	if not ready_v2() and _mesh == null:
		_mesh = soldier_mesh()
		_mid_mesh = _lod_mesh(_mesh, _lod_idx[0])
		_far_mesh = _lod_mesh(_mesh, _lod_idx[1])
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/soldier.gdshader")
	if not v1:
		_mat.set_shader_parameter("v2", true)
		_mat.set_shader_parameter("tex", _tex)
	if OS.get_cmdline_user_args().has("--soldierlod"):
		_mat.set_shader_parameter("lod_tint", true)  # tests: near-only faces blue, far cards red
	var hide := OS.get_cmdline_user_args().has("--no-infantry")  # tests: what the figures cost (--prof both ways)
	var groups := _gcount.keys()
	groups.sort()
	var ng := 0
	for g in groups:
		ng = maxi(ng, int(g) + 1)
	_gmm.resize(ng)
	_gpos.resize(ng)
	# Each soldier's footprint (its spot, and the far end of a runner's run) and the ground under it.
	var lo := {}  # group or cell key -> Vector3(min x, min ground y, min z)
	var hi := {}
	var ckey := {}  # Vector3i(group, cx, cz) -> cell
	var cells_of := {}  # group -> [cells]
	var cn := PackedInt32Array()
	_cell.resize(count)
	_ci.resize(count)
	for i in count:
		var g := _group[i]
		var p := _xf[i].origin
		var e := p + _xf[i].basis * Vector3(0, 0, -_run[i])
		var k := Vector3i(g, floori(p.x / CELL), floori(p.z / CELL))
		if not ckey.has(k):
			ckey[k] = cn.size()
			cn.append(0)
			if not cells_of.has(g):
				cells_of[g] = []
			cells_of[g].append(ckey[k])
		var c: int = ckey[k]
		_cell[i] = c
		_ci[i] = cn[c]
		cn[c] += 1
		for q: Vector3 in [p, e]:
			var h := Terrain.height(q.x, q.z)
			var a := Vector3(q.x, h, q.z)
			var b := Vector3(q.x, h + _lift[i], q.z)
			for key in [g, "c%d" % c]:
				lo[key] = a if not lo.has(key) else (lo[key] as Vector3).min(a)
				hi[key] = b if not hi.has(key) else (hi[key] as Vector3).max(b)
	_cmm.resize(cn.size())
	_cmid.resize(cn.size())
	_cpos.resize(cn.size())
	var pending: Array[MultiMeshInstance3D] = []
	var made := 0
	for g in groups:
		var cells: Array = cells_of[g]
		var mm := _new_mm(int(_gcount[g]), _far_mesh)
		_gmm[g] = mm
		# The whole group, far off: the cards (their own mesh).
		var far := _node(pending, mm, lo[g], hi[g])
		_gpos[g] = Vector3(far.position.x, 0.0, far.position.z)
		var lg := {"far": far, "box": _box_of(lo[g], hi[g]), "cells": [], "at": -1}
		_lods.append(lg)
		made += 1
		for c in cells:
			var k := "c%d" % c
			var cm := _new_mm(cn[c], _mesh)
			var cmid := _new_mm(cn[c], _mid_mesh)
			var lc := _near_mid(pending, cm, cmid, lo[k], hi[k])
			lg["cells"].append(lc)
			_cmm[c] = cm
			_cmid[c] = cmid
			_cpos[c] = Vector3(lc["near"].position.x, 0.0, lc["near"].position.z)
			made += 2
	# Initialise while the batches are outside the scene tree. Their first
	# interpolation samples should already contain the placed transforms.
	for i in count:
		_write(i, true)
	for mi in pending:
		parent.add_child(mi)
		mi.multimesh.reset_instances_physics_interpolation()
	if not hide:
		var tk := Ticker.new()
		tk.inf = self
		parent.add_child(tk)
	if OS.get_cmdline_user_args().has("--prof"):
		LogBatch.out("INFANTRY %d soldiers: %d groups, %d nodes; triangles near %d / mid %d / far %d (all kits; a rifleman draws %d near)" % [count, groups.size(), made,
			mesh_tris[0], mesh_tris[1], mesh_tris[2], mesh_tris[3]])


func _new_mm(n: int, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	return mm


## The near and mid nodes of a cell (_lod_tick shows one at a time).
func _near_mid(pending: Array[MultiMeshInstance3D], mm: MultiMesh, mid: MultiMesh, a: Vector3, b: Vector3) -> Dictionary:
	return {"near": _node(pending, mm, a, b), "mid": _node(pending, mid, a, b), "box": _box_of(a, b), "at": -1}


static func _box_of(a: Vector3, b: Vector3) -> AABB:
	return AABB(a - Vector3(2.0, 0.5, 2.0), b - a + Vector3(4.0, 3.2, 4.0))


## Distance from p to the box (0 inside).
static func _dist(p: Vector3, box: AABB) -> float:
	return (p.clamp(box.position, box.end) - p).length()


## How near a soldier draws in full: NEAR_R, or MODEL DETAIL's own "inf_near" (30 m at SHORTEST and SHORT, so on POTATO
## and LOW; the Developer 2026-12-15).
static func near_r() -> float:
	return float((Game.gfx("models") as Dictionary).get("inf_near", NEAR_R))


## Pick each group's and cell's LOD node by the camera's distance (world): a group past FAR_R
## draws its cards (one node), nearer its cells draw near or mid; past NEAR_END nothing. In the
## zoom inset's view the distances shrink by its magnification (more detail where it looks).
func _lod_tick(cam: Vector3, zcam: Camera3D, mag: float) -> void:
	var full: bool = not Game.mid_lod  # --lod=off: the full figure out to NEAR_END
	var nr := near_r()
	var tally := PackedInt32Array([0, 0, 0, 0, 0, 0])  # (--prof) nodes and soldiers shown: near, mid, far
	for lg in _lods:
		var box: AABB = lg["box"]
		var d := _dist(cam, box)
		if zcam != null and zcam.is_position_in_frustum(Game.to_render(box.get_center())):
			d /= mag
		var st := 0 if d <= FAR_R or full else (1 if d <= NEAR_END else 2)  # 0 cells, 1 far, 2 none
		if st != int(lg["at"]):
			lg["at"] = st
			(lg["far"] as Node3D).visible = st == 1
		if st == 1:
			tally[4] += 1
			tally[5] += (lg["far"] as MultiMeshInstance3D).multimesh.instance_count
		for lc in lg["cells"]:
			var cs := -1
			if st == 0:
				var dc := _dist(cam, lc["box"])
				if zcam != null and zcam.is_position_in_frustum(Game.to_render((lc["box"] as AABB).get_center())):
					dc /= mag
				cs = 0 if dc <= nr or full else 1
			if cs != int(lc["at"]):
				lc["at"] = cs
				(lc["near"] as Node3D).visible = cs == 0
				(lc["mid"] as Node3D).visible = cs == 1
			if cs >= 0:
				tally[cs * 2] += 1
				tally[cs * 2 + 1] += (lc["near"] as MultiMeshInstance3D).multimesh.instance_count
	if _prof:
		for k in 6:
			_prof_acc[k] += tally[k]
		_prof_n += 1
		if _prof_n >= 14:
			var f := 1.0 / _prof_n
			var tris := (_prof_acc[1] * mesh_tris[3] + _prof_acc[3] * mesh_tris[1] + _prof_acc[5] * mesh_tris[2]) * f
			LogBatch.out("INFANTRY lod (mean, before view culling): near %.1f nodes %.0f soldiers | mid %.1f / %.0f | far %.1f / %.0f | %.1f nodes, ~%.0f tris (all at near: %.0f)" % [
				_prof_acc[0] * f, _prof_acc[1] * f, _prof_acc[2] * f, _prof_acc[3] * f, _prof_acc[4] * f, _prof_acc[5] * f,
				(_prof_acc[0] + _prof_acc[2] + _prof_acc[4]) * f, tris, (_prof_acc[1] + _prof_acc[3] + _prof_acc[5]) * f * mesh_tris[3]])
			_prof_acc = PackedInt32Array([0, 0, 0, 0, 0, 0])
			_prof_n = 0


class Ticker extends Node:
	var inf  # Infantry
	var _t := 0.0

	func _ready() -> void:
		process_priority = 2000  # after every camera has been placed this frame

	func _process(dt: float) -> void:
		_t -= dt
		if _t > 0.0:
			return
		_t = LOD_EVERY
		var cam := get_viewport().get_camera_3d()
		var m = get_tree().current_scene
		if m != null and "chase" in m and m.chase and m.chase_cam != null:
			cam = m.chase_cam  # the outside view (its own viewport onto this world)
		if cam == null:
			return
		var zcam: Camera3D = null
		var mag := 1.0
		var z = Game.zoom
		if z != null and z.shown:
			zcam = z.cam
			mag = maxf(float(z.magnification()), 1.0)
		inf._lod_tick(cam.global_position + Game.origin, zcam, mag)


## A node drawing a group's or a cell's MultiMesh, at the middle of its soldiers on the ground,
## its bounds (culling) the soldiers' spots and the ground under them. Hidden till _lod_tick.
func _node(pending: Array[MultiMeshInstance3D], mm: MultiMesh, a: Vector3, b: Vector3) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := (a + b) * 0.5
	mi.position = c
	# A figure stands up to ~1.8 m tall (+ the aerial) and lies up to ~1.8 m from its spot.
	mi.custom_aabb = AABB(Vector3(a.x - c.x - 2.0, a.y - c.y - 0.5, a.z - c.z - 2.0), Vector3(b.x - a.x + 4.0, b.y - a.y + 3.2, b.z - a.z + 4.0))
	if "custom_aabb" in mm:
		mm.custom_aabb = mi.custom_aabb
	mi.visible = false  # until _lod_tick picks it
	pending.append(mi)
	return mi


## Write soldier i's instance (transform too when xf) into its group's and its cell's MultiMesh.
func _write(i: int, xf: bool) -> void:
	var cd := Color(_pose[i] + 16 * _kit[i], _phase[i], _run[i], _lift[i])
	var g := _group[i]
	var c := _cell[i]
	if xf:
		var t := _xf[i]
		_gmm[g].set_instance_transform(_gi[i], Transform3D(t.basis, t.origin - _gpos[g]))
		if c >= 0:
			_cmm[c].set_instance_transform(_ci[i], Transform3D(t.basis, t.origin - _cpos[c]))
			_cmid[c].set_instance_transform(_ci[i], Transform3D(t.basis, t.origin - _cpos[c]))
	_gmm[g].set_instance_custom_data(_gi[i], cd)
	if c >= 0:
		_cmm[c].set_instance_custom_data(_ci[i], cd)
		_cmid[c].set_instance_custom_data(_ci[i], cd)


## Soldier i's transform in the world (y 0). (The CPU's own copy: reading it back from the
## MultiMesh was a RenderingServer round trip per call, and the depot turns every soldier once a
## second.)
func _get_xf(i: int) -> Transform3D:
	return _xf[i]


func _set_xf(i: int, t: Transform3D) -> void:
	_xf[i] = t
	var g := _group[i]
	_gmm[g].set_instance_transform(_gi[i], Transform3D(t.basis, t.origin - _gpos[g]))
	var c := _cell[i]
	if c >= 0:
		_cmm[c].set_instance_transform(_ci[i], Transform3D(t.basis, t.origin - _cpos[c]))
		_cmid[c].set_instance_transform(_ci[i], Transform3D(t.basis, t.origin - _cpos[c]))


func pose(i: int) -> int:
	return _pose[i]


func set_pose(i: int, p: int) -> void:
	if _pose[i] == p or _pose[i] == POSE_DEAD:
		return
	_pose[i] = p
	_write(i, false)


## Turn a (standing) soldier to face yaw. (Under half a degree off already: left as he is, no
## MultiMesh writes.)
func set_yaw(i: int, yaw: float) -> void:
	var t := _get_xf(i)
	var f := -t.basis.z
	if absf(angle_difference(atan2(-f.x, -f.z), yaw)) < 0.008:
		return
	t.basis = Basis(Vector3.UP, yaw)
	_set_xf(i, t)


## Where a soldier is (world x/z, y 0; a runner: the start of its run).
func spot(i: int) -> Vector3:
	return _get_xf(i).origin


func alive(i: int) -> bool:
	return _pose[i] != POSE_DEAD


## Dead where they stand (a runner stops where it is now, roughly). No extra gore.
func kill(i: int) -> void:
	if _pose[i] == POSE_DEAD:
		return
	if _pose[i] == POSE_RUN or _pose[i] == POSE_WALK:
		var t := _get_xf(i)
		var L := maxf(_run[i], 1.0)
		var u := fposmod(Time.get_ticks_msec() / 1000.0 * (3.6 if _pose[i] == POSE_RUN else 1.4) / (2.0 * L) + _phase[i], 1.0)
		var s := L * (2.0 - 2.0 * u if u > 0.5 else 2.0 * u)
		t.origin += t.basis * Vector3(0, 0, -s)
		_set_xf(i, t)
	_pose[i] = POSE_DEAD
	_run[i] = 0.0
	_lift[i] = 0.0
	_write(i, false)


# --- the figure, v2 (Blender) -------------------------------------------------------------------

## The v2 figure loaded, for ARMY & CIVILIAN MODELS as it stands now; false: the v1 figure is drawn.
static func ready_v2() -> bool:
	return not v1 and ((_mesh != null and _from == Game.army_model(MESH_GLB)) or _load_v2())


## The v2 figure's LODs from the .glb (inf_near, inf_mid, inf_far) and its texture; false (and the v1
## figure from then on) with --soldier=v1 or the files missing.
static func _load_v2() -> bool:
	if v1 or not ResourceLoader.exists(MESH_GLB):
		v1 = true
		return false
	_from = Game.army_model(MESH_GLB)
	var root: Node = (load(_from) as PackedScene).instantiate()
	var got := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		for k in ["inf_near", "inf_mid", "inf_far"]:
			if String(n.name).begins_with(k):
				got[k] = (n as MeshInstance3D).mesh
	root.free()
	_tex = load(Game.army_model(TEX_PATH)) if ResourceLoader.exists(TEX_PATH) else null
	if got.size() < 3 or _tex == null:
		push_warning("Infantry: %s has no inf_near / inf_mid / inf_far (or no texture): the v1 figure is drawn" % MESH_GLB)
		v1 = true
		return false
	_mesh = got["inf_near"]
	_mid_mesh = got["inf_mid"]
	_far_mesh = got["inf_far"]
	mesh_tris = PackedInt32Array([_count_tris(_mesh), _count_tris(_mid_mesh), _count_tris(_far_mesh), _count_tris(_mesh, 1)])
	return true


## A mesh's triangles (kit: only those that kit wears: UV2.y's kit bits).
static func _count_tris(m: Mesh, kit := 0) -> int:
	var arr := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if kit == 0:
		return idx.size() / 3
	var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var n := 0
	for t in idx.size() / 3:
		if (int(uv2[idx[t * 3]].y + 0.5) % 16) & kit:
			n += 1
	return n


# --- the figure (v1, --soldier=v1) ---------------------------------------------------------------
# Every vertex carries: UV.x its body part (0 torso, 1 head, 2 left leg, 3 right leg, 4 left arm,
# 5 right arm, 6 muzzle flash, 7 rifle: soldier.gdshader poses each), UV2.x the kits that wear it
# (a bit per KIT_*; the shader collapses it for the rest) and UV2.y its material for the
# per-soldier colour jitter (0 cloth, 1 webbing and gear, 2 skin, 3 none, 4 helmet, 5 the flash).
# The rifle is modelled hanging muzzle-down from the right shoulder (the shader swings it up).

const M_ALL := 15
const M_HELMET := 3  # rifleman, radioman
const M_PACK := 1
const M_RADIO := 2
const M_CAP := 4
const M_CREW := 8
const MAT_CLOTH := 0
const MAT_GEAR := 1
const MAT_SKIN := 2
const MAT_PLAIN := 3
const MAT_HELMET := 4
const MAT_FLASH := 5

const FACES := {
	"X": [Vector3.RIGHT, Vector3.UP, Vector3.BACK], "x": [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
	"Y": [Vector3.UP, Vector3.BACK, Vector3.RIGHT], "y": [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
	"Z": [Vector3.BACK, Vector3.RIGHT, Vector3.UP], "z": [Vector3.FORWARD, Vector3.LEFT, Vector3.UP]}


static func soldier_mesh() -> ArrayMesh:
	mesh_tris = PackedInt32Array([0, 0, 0, 0])
	var uniform := Color(0.34, 0.37, 0.24)
	var trousers := Color(0.31, 0.34, 0.22)
	var gear := Color(0.24, 0.25, 0.17)
	var pouch := Color(0.27, 0.28, 0.18)
	var helmet := Color(0.30, 0.33, 0.21)
	var brim := Color(0.25, 0.28, 0.18)
	var skin := Color(0.80, 0.62, 0.48)
	var eyes := Color(0.36, 0.26, 0.20)
	var strap := Color(0.14, 0.13, 0.10)
	var boot := Color(0.12, 0.10, 0.08)
	var rifle := Color(0.09, 0.09, 0.09)
	var radio := Color(0.20, 0.23, 0.16)
	var cap := Color(0.40, 0.38, 0.25)
	var crew := Color(0.17, 0.16, 0.13)
	# [centre, size, colour, part, kits, material, near faces, mid faces]  (faces: X +x, x -x, Y up,
	# y down, Z back, z front; the soldier faces -z)
	var boxes := [
		# legs and boots
		[Vector3(-0.11, 0.52, 0), Vector3(0.15, 0.84, 0.17), trousers, 2, M_ALL, MAT_CLOTH, "XxZz", "zx"],
		[Vector3(0.11, 0.52, 0), Vector3(0.15, 0.84, 0.17), trousers, 3, M_ALL, MAT_CLOTH, "XxZz", "zX"],
		[Vector3(-0.11, 0.06, -0.04), Vector3(0.15, 0.12, 0.27), boot, 2, M_ALL, MAT_PLAIN, "XxYZz", "z"],
		[Vector3(0.11, 0.06, -0.04), Vector3(0.15, 0.12, 0.27), boot, 3, M_ALL, MAT_PLAIN, "XxYZz", "z"],
		# torso, webbing, pouches, braces
		[Vector3(0, 1.17, 0), Vector3(0.40, 0.54, 0.24), uniform, 0, M_ALL, MAT_CLOTH, "XxYZz", "XxYZz"],
		[Vector3(0, 1.04, 0), Vector3(0.42, 0.17, 0.26), gear, 0, M_ALL, MAT_GEAR, "XxZz", ""],
		[Vector3(-0.11, 1.04, -0.155), Vector3(0.11, 0.11, 0.06), pouch, 0, M_ALL, MAT_GEAR, "XxYz", ""],
		[Vector3(0.11, 1.04, -0.155), Vector3(0.11, 0.11, 0.06), pouch, 0, M_ALL, MAT_GEAR, "XxYz", ""],
		[Vector3(-0.11, 1.28, -0.122), Vector3(0.05, 0.30, 0.004), gear, 0, M_ALL, MAT_GEAR, "z", ""],
		[Vector3(0.11, 1.28, -0.122), Vector3(0.05, 0.30, 0.004), gear, 0, M_ALL, MAT_GEAR, "z", ""],
		# pack and bedroll (rifleman), radio set and aerial (radioman)
		[Vector3(0, 1.20, 0.185), Vector3(0.30, 0.32, 0.13), gear, 0, M_PACK, MAT_GEAR, "XxYyZ", "Z"],
		[Vector3(0, 1.405, 0.17), Vector3(0.34, 0.08, 0.09), uniform.darkened(0.15), 0, M_PACK, MAT_CLOTH, "XxYZz", ""],
		[Vector3(0, 1.21, 0.205), Vector3(0.30, 0.44, 0.17), radio, 0, M_RADIO, MAT_GEAR, "XxYyZ", "Z"],
		[Vector3(0.10, 1.90, 0.24), Vector3(0.015, 0.95, 0.015), strap, 0, M_RADIO, MAT_PLAIN, "XZ", ""],
		# head: face, eyes in the helmet's shadow, chin strap
		[Vector3(0, 1.555, -0.005), Vector3(0.17, 0.18, 0.18), skin, 1, M_ALL, MAT_SKIN, "XxZz", "Xxz"],
		[Vector3(0, 1.585, -0.096), Vector3(0.13, 0.03, 0.002), eyes, 1, M_ALL, MAT_SKIN, "z", ""],
		[Vector3(0, 1.53, -0.005), Vector3(0.174, 0.10, 0.02), strap, 1, M_HELMET | M_CREW, MAT_PLAIN, "Xx", ""],
		# Type 88 helmet (dome and brim); officer's field cap (crown and peak); crew's padded helmet
		[Vector3(0, 1.67, -0.005), Vector3(0.25, 0.11, 0.27), helmet, 1, M_HELMET, MAT_HELMET, "XxYZz", "XxYZz"],
		[Vector3(0, 1.743, -0.005), Vector3(0.19, 0.036, 0.21), helmet, 1, M_HELMET, MAT_HELMET, "XxYZz", ""],
		[Vector3(0, 1.618, -0.005), Vector3(0.29, 0.03, 0.31), brim, 1, M_HELMET, MAT_HELMET, "XxYyZz", ""],
		[Vector3(0, 1.675, -0.005), Vector3(0.21, 0.09, 0.22), cap, 1, M_CAP, MAT_HELMET, "XxYZz", "Yz"],
		[Vector3(0, 1.632, -0.135), Vector3(0.18, 0.012, 0.08), strap, 1, M_CAP, MAT_PLAIN, "Y", ""],
		[Vector3(0, 1.66, -0.005), Vector3(0.24, 0.13, 0.26), crew, 1, M_CREW, MAT_HELMET, "XxYZz", "Yz"],
		[Vector3(0, 1.57, 0.0), Vector3(0.27, 0.08, 0.09), crew, 1, M_CREW, MAT_PLAIN, "XxZz", ""],
		# arms (sleeve and hand)
		[Vector3(-0.27, 1.18, 0), Vector3(0.11, 0.50, 0.12), uniform, 4, M_ALL, MAT_CLOTH, "XxYZz", "zx"],
		[Vector3(-0.27, 0.885, 0), Vector3(0.09, 0.09, 0.09), skin, 4, M_ALL, MAT_SKIN, "XxZz", ""],
		[Vector3(0.27, 1.18, 0), Vector3(0.11, 0.50, 0.12), uniform, 5, M_ALL, MAT_CLOTH, "XxYZz", "zX"],
		[Vector3(0.27, 0.885, 0), Vector3(0.09, 0.09, 0.09), skin, 5, M_ALL, MAT_SKIN, "XxZz", ""],
		# the rifle, hanging muzzle-down (its top is the butt): stock and receiver, handguard and
		# barrel, magazine (on the +z side: underneath once it's levelled)
		[Vector3(0.14, 1.22, -0.17), Vector3(0.05, 0.56, 0.08), rifle, 7, M_ALL, MAT_PLAIN, "XxYZz", "Xx"],
		[Vector3(0.14, 0.76, -0.17), Vector3(0.03, 0.36, 0.035), rifle, 7, M_ALL, MAT_PLAIN, "XxZz", ""],
		[Vector3(0.14, 1.08, -0.09), Vector3(0.035, 0.13, 0.08), rifle, 7, M_ALL, MAT_PLAIN, "XxyZ", ""],
	]
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var near := PackedInt32Array()
	var mid := PackedInt32Array()
	var far := PackedInt32Array()
	for bx in boxes:
		_box(v, nn, cc, uv, uv2, near, mid, bx)
	# The muzzle flash: two crossed quads at the muzzle (collapsed unless firing); the mid and far
	# LODs keep one (a firing line's flashes read from a long way off).
	var m := Vector3(0.14, 0.47, -0.17)
	var fl := Color(1.0, 0.85, 0.4)
	for q in 2:
		var a: Vector3 = Vector3(0.14, 0, 0) if q == 0 else Vector3(0, 0, 0.14)
		var b := Vector3(0, 0.22, 0)
		var base := _quad(v, nn, cc, uv, uv2, [m - a - b * 0.5, m + a - b * 0.5, m + a + b * 0.5, m - a + b * 0.5], Vector3.UP, [fl, fl, fl, fl], 6.0, M_ALL, MAT_FLASH)
		for idx in [near, mid, far] if q == 0 else [near]:
			_tris(idx, base)
		mesh_tris[3] += 2
	# The far LOD: two crossed cards, olive drab over dark legs and boots.
	var top := uniform.darkened(0.05)
	var foot := Color(0.18, 0.18, 0.13)
	for q in 2:
		var w: Vector3 = Vector3(0.22, 0, 0) if q == 0 else Vector3(0, 0, 0.16)
		var base := _quad(v, nn, cc, uv, uv2, [-w, w, w + Vector3(0, 1.72, 0), -w + Vector3(0, 1.72, 0)], Vector3.BACK if q == 0 else Vector3.RIGHT,
			[foot, foot, top, top], 0.0, M_ALL, MAT_CLOTH, 2.0)
		_tris(far, base)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = near
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_lod_idx = [mid, far]
	mesh_tris[0] = near.size() / 3
	mesh_tris[1] = mid.size() / 3
	mesh_tris[2] = far.size() / 3
	return mesh


## A LOD as a mesh of its own: the near mesh's vertices, the LOD's index list.
static func _lod_mesh(near: ArrayMesh, idx: PackedInt32Array) -> ArrayMesh:
	var arr := near.surface_get_arrays(0)
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _box(v: PackedVector3Array, nn: PackedVector3Array, cc: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array,
		near: PackedInt32Array, mid: PackedInt32Array, bx: Array) -> void:
	var c: Vector3 = bx[0]
	var h: Vector3 = bx[1] * 0.5
	var col: Color = bx[2]
	var mid_faces: String = bx[7]
	var faces: String = bx[6]
	for fi in faces.length():
		var f := faces[fi]
		var fd: Array = FACES[f]
		var n: Vector3 = fd[0]
		var a: Vector3 = fd[1] * (h * fd[1].abs()).length()
		var b: Vector3 = fd[2] * (h * fd[2].abs()).length()
		var o: Vector3 = c + n * (h * n.abs()).length()
		var shade := col.darkened(0.1) if n.y < -0.5 else col
		var base := _quad(v, nn, cc, uv, uv2, [o - a - b, o + a - b, o + a + b, o - a + b], n, [shade, shade, shade, shade], float(bx[3]), int(bx[4]), int(bx[5]), 0.0 if mid_faces.contains(f) else 1.0)
		_tris(near, base)
		if int(bx[4]) & 1:
			mesh_tris[3] += 2
		if mid_faces.contains(f):
			_tris(mid, base)


static func _quad(v: PackedVector3Array, nn: PackedVector3Array, cc: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array,
		p: Array, n: Vector3, cols: Array, part: float, kits: int, mat: int, lod := 0.0) -> int:
	var base := v.size()
	for k in 4:
		v.append(p[k])
		nn.append(n)
		cc.append(cols[k])
		uv.append(Vector2(part, lod))  # y: 0 in the mid LOD, 1 near only, 2 the far cards (--soldierlod tints them)
		uv2.append(Vector2(kits, mat))
	return base


static func _tris(idx: PackedInt32Array, base: int) -> void:
	idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
