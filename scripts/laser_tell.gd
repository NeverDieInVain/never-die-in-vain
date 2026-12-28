class_name LaserTell
extends Node3D
## The Laser-class's "about to fire" tell (the Developer 2026-10-22: the old red glow "washes them out";
## "a better 'about to fire' foot print"). Replaces LaserNet's one big additive billboard. Three layers,
## all of them shader / instance data (no node per Laser-class):
##   - its eyes (swarm.gdshader, laser_fire / lglow): they light in three steps over the charge, red,
##     orange, white-hot; on every mesh of it, the far stand-in's pale discs too;
##   - a ground ring under it (laser_tell.gdshader mode 0): a targeting ring closing in on it as the
##     charge builds, its footprint lighting a third at a time, a white flash at full charge;
##   - an eye glint (mode 1): a tight hot point and a four-point star stepping up with the charge, a few
##     pixels on screen at any range (the horizon, the optics' x20) and never bigger than that far off.
## On you (LaserNet's charge on the player): red, timed from that charge exactly; dashed and dim while
## it's masked by BETA. Any other Laser-class irradiating (Swarm.laser_firing: a wingman's, a shell's, the
## host's beam): amber, timed from its own firing animation. Sized from Swarm.KINDS["laser"] (SIZE_K).
##   - its lock (the Developer 2026-11-04: "a barely perceptible blue beam that is their lock on, they fix it on
##     you as the meter is building"): a hairline of faint blue from its eye to you while it charges on you (half
##     as faint masked by BETA), shimmering, a little stronger as the charge builds (shaders/laser_beam.gdshader).
##     The Heavy Laser-class's charge draws one too, at whatever it's after (lock_line, HeavyLaser).
## Timing, damage and accuracy are LaserNet's, untouched: this is only what it looks like.

const MAX := 24  # instances drawn at most (a few are ever charging at once)
const SCAN_EVERY := 0.1  # s between scans of the swarm's Laser-class for the ones irradiating
const RING_K := 6.5  # the ring's widest radius, in the Laser-class's own radius (KINDS r)
const EYE_UP := 0.86  # its eyes' height, of its height (KINDS h)

const LOCK_COL := Color(0.4, 0.66, 1.0, 0.22)
const LOCK_R := 0.07  # m: the lock line's thickness close up (a hairline: at least LOCK_PX)
const LOCK_PX := 1.0
const LOCK_UP := 9.0  # m over a TSF's feet: where it's fixed on (its chest, below the cockpit's eye)
const LOCKS := 8
var _locks: MultiMeshInstance3D
var _lock_q: Array = []  # this frame's lock lines from elsewhere: [from, to, strength 0..1] (lock_line)
var _rings: MultiMeshInstance3D
var _glints: MultiMeshInstance3D
var _scan_t := 0.0
var _others: Array = []  # the Laser-class irradiating (not the one on you), from the last scan
var count := 0  # (tests) instances drawn this frame
var on_me := 0.0  # (tests) the charge shown on you this frame (-1: none)


func _init() -> void:
	name = "LaserTell"
	var sh := load("res://shaders/laser_tell.gdshader") as Shader
	_rings = _layer(sh, 0, _plane())
	_glints = _layer(sh, 1, _quad())
	_locks = _lock_layer()


## The lock lines: one MultiMesh of unit cylinders, each stretched from an eye to its target.
func _lock_layer() -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/laser_beam.gdshader") as Shader
	mat.set_shader_parameter("colour", LOCK_COL)
	mat.set_shader_parameter("radius_m", LOCK_R)
	mat.set_shader_parameter("min_px", LOCK_PX)
	mat.set_shader_parameter("use_custom", true)
	mat.set_shader_parameter("flicker", 0.35)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = cyl
	mm.instance_count = LOCKS
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	return mi


## A lock line this frame (the Heavy Laser-class's charge): from its eye to `to`, `k` 0..1 how strong.
func lock_line(from: Vector3, to: Vector3, k: float) -> void:
	_lock_q.append([from, to, k])


## Draws the queued lock lines and, charging on you, the Laser-class's own; clears the queue.
func _draw_locks(mine: Dictionary, charge: float, masked: bool) -> void:
	var n := 0
	var mm := _locks.multimesh
	var me = Game.player
	if not mine.is_empty() and Swarm.balive_or(mine, false) and charge > 0.0 and charge < 1.0 and me != null:
		var eye := eye_of(mine)
		_lock_put(mm, n, eye, me.pos + Vector3(0, LOCK_UP, 0), (0.35 + 0.65 * charge) * (0.5 if masked else 1.0))
		n += 1
	for q in _lock_q:
		if n >= LOCKS:
			break
		_lock_put(mm, n, q[0], q[1], q[2])
		n += 1
	_lock_q.clear()
	if mm.visible_instance_count != n:
		mm.visible_instance_count = n
	_locks.visible = n > 0


static func _lock_put(mm: MultiMesh, i: int, a: Vector3, b: Vector3, k: float) -> void:
	var len := a.distance_to(b)
	if len < 0.5:
		len = 0.5
	var y := (b - a) / len
	var x := y.cross(Vector3.UP)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	mm.set_instance_transform(i, Transform3D(Basis(x, y * len, x.cross(y)), (a + b) * 0.5))
	mm.set_instance_custom_data(i, Color(0, 0, 0, clampf(k, 0.0, 1.0)))


func _layer(sh: Shader, mode: int, mesh: Mesh) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("eye_r", float(Swarm.KINDS["laser"]["r"]) * 0.14)  # (an eye's radius: the glint's smallest close up)
	mat.render_priority = 2  # (over the ground and the BETA's transparent bits)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 16384.0  # (instances anywhere: one big box, never culled by its own bounds)
	add_child(mi)
	return mi


static func _plane() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func _quad() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## Where a Laser-class stands (world, on the ground): as LaserNet's sites.
static func ground_at(c: Dictionary) -> Vector3:
	if c.has("tl"):
		return c["pos"]  # (a Laser-class in the Hive's tunnels: TunnelSwarm.laser_rec)
	var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (Game.swarm.blobs[Swarm.bblob(c)]["pos"] as Vector3) + Swarm.boff(c)
	return Vector3(w.x, Terrain.height(w.x, w.z), w.z)


static func eye_height() -> float:
	return EYE_AT.y * float(Swarm.SIZE_K["laser"])


## Where its eyes are on the model (the v2 mesh's eye surface, model metres before its SIZE_K: up, and a little
## forward of its middle): what the beam, the lock line and the glint come from (the Developer 2026-11-04: "the beam
## doesnt come from its eye"; LaserNet.EYE, the firing rule's eye, sits higher for the ceiling trial).
const EYE_AT := Vector3(0.0, 3.06, -0.42)
static func eye_of(c: Dictionary) -> Vector3:
	var k := float(Swarm.SIZE_K["laser"])
	return ground_at(c) + Basis(Vector3.UP, float(Swarm.byaw_or(c, 0.0))) * (EYE_AT * k)


## Per frame (LaserNet.update_player, every path through it). `mine`: the Laser-class charging on you
## (or {}), `charge` its charge (0..1; >= 1 the beam), `masked` holding fire behind BETA.
func tick(dt: float, mine: Dictionary, charge: float, masked: bool) -> void:
	var sw: Swarm = Game.swarm
	count = 0
	on_me = -1.0
	_draw_locks(mine, charge, masked)
	if sw == null:
		_show(0)
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN_EVERY
		_others.clear()
		for c in sw.lasers:
			if Swarm.balive(c) and c.has("lfs"):
				_others.append(c)
		if TunnelSwarm.live != null:
			for i in TunnelSwarm.live.lasers:
				if TunnelSwarm.live.laser_up(i) and TunnelSwarm.live.laser_rec(i).has("lfs"):
					_others.append(TunnelSwarm.live.laser_rec(i))
	var r := float(Swarm.KINDS["laser"]["r"])
	var up := eye_height()
	var n := 0
	if not mine.is_empty() and Swarm.balive_or(mine, false) and charge > 0.0:
		_put(n, mine, charge, 1.0, 1.0 if masked else 0.0, r, up)
		on_me = charge
		n += 1
	for c in _others:
		if n >= MAX:
			break
		if is_same(c, mine) or not Swarm.balive(c) or not c.has("lfs"):
			continue
		var ft := fposmod(sw._bt - float(c["lfs"]), Swarm.BT_WRAP)
		_put(n, c, clampf(ft / LaserNet.FIRE_LEAD, 0.0, 1.0), 0.0, 0.0, r, up)
		n += 1
	count = n
	_show(n)


func _put(i: int, c: Dictionary, charge: float, mine: float, masked: float, r: float, up: float) -> void:
	var g := ground_at(c)
	var rk := r * RING_K
	# The ring laid on the ground's slope round it.
	var deep := c.has("tl")  # (underground: laid flat)
	var dx := Terrain.height(g.x + rk, g.z) - Terrain.height(g.x - rk, g.z) if not deep else 0.0
	var dz := Terrain.height(g.x, g.z + rk) - Terrain.height(g.x, g.z - rk) if not deep else 0.0
	var nrm := Vector3(-dx, 2.0 * rk, -dz).normalized()
	var xa := Vector3.RIGHT - nrm * nrm.x
	xa = xa.normalized()
	var za := xa.cross(nrm).normalized()
	var b := Basis(xa * rk, nrm, za * rk)
	var cd := Color(charge, mine, masked, 1.0)
	_rings.multimesh.set_instance_transform(i, Transform3D(b, g + nrm * 0.3))
	_rings.multimesh.set_instance_custom_data(i, cd)
	_glints.multimesh.set_instance_transform(i, Transform3D(Basis(), eye_of(c)))
	_glints.multimesh.set_instance_custom_data(i, cd)


func _show(n: int) -> void:
	if _rings.multimesh.visible_instance_count != n:
		_rings.multimesh.visible_instance_count = n
		_glints.multimesh.visible_instance_count = n
	_rings.visible = n > 0
	_glints.visible = n > 0
