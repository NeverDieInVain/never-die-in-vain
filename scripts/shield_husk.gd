class_name ShieldHusk
extends MeshInstance3D
## A melted Type-92 coming off the arm (the Developer 2026-10-28: "is melted shields dropped" ... "yes"): the shield's
## own mesh, charred, glowing where the beam struck, thrown off the forearm; it tumbles down, lands, lies there
## cooling (the glow out in COOL s), and is gone after LIFE s. ShieldBlock.melt makes one, for the player and the AI
## alike. Cosmetic only: no collision, nothing hit by it, never sent over the net (each machine melts its own).

const G := 30.0
const COOL := 9.0
const LIFE := 90.0
const SINK := 0.35  # m into the ground it settles (its edge dug in)

var vel := Vector3.ZERO
var spin := Vector3.ZERO
var t := 0.0
var landed := false
var held := false  # (on a Fort-class stinger's barb: it places the husk itself until it lets go, FortClass._rip)
var _mat: StandardMaterial3D


## Scorched black, glowing. (One kept alive: its shader goes with the last material of its kind, and compiling it again for
## the next husk stalls the main thread: docs/perf_audit.md 2026-12-11.)
static var _kept: StandardMaterial3D


static func _charred() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.13, 0.11, 0.1)  # (scorched black)
	m.roughness = 0.85
	m.metallic = 0.4
	m.emission_enabled = true
	m.emission = Color(1.0, 0.42, 0.1)
	m.emission_energy_multiplier = 3.0
	if _kept == null:
		_kept = m
	return m


## For main._warmup (scripts/warmup.gd).
static func warm_items() -> Array:
	if _kept == null:
		_charred()
	return [[BoxMesh.new(), _kept]]


## charred false: torn off whole (a Fort-class stinger), its own paint, no glow.
static func drop(src: MeshInstance3D, parent: Node, push: Vector3, charred := true) -> ShieldHusk:
	if src == null or src.mesh == null or parent == null:
		return null
	var h := ShieldHusk.new()
	h.mesh = src.mesh
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not charred:
		h.material_override = src.material_override
		for i in src.mesh.get_surface_count():
			h.set_surface_override_material(i, src.get_surface_override_material(i))
		parent.add_child(h)
		h.global_transform = src.global_transform
		h.vel = push
		h.spin = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
		LogBatch.out("SHIELD torn off the arm at %s" % (h.global_position + Game.origin).round())
		return h
	var m := _charred()
	h._mat = m
	h.material_override = m
	parent.add_child(h)
	h.global_transform = src.global_transform
	h.vel = push + Vector3(randf_range(-3, 3), randf_range(4, 8), randf_range(-3, 3))
	h.spin = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	LogBatch.out("SHIELD HUSK off the arm at %s, thrown at %s" % [(h.global_position + Game.origin).round(), h.vel.round()])
	return h


## Off the barb: thrown at `v`.
func release(v: Vector3) -> void:
	held = false
	vel = v


func _physics_process(dt: float) -> void:
	if held:
		return
	t += dt
	if not landed:
		vel.y -= G * dt
		var p := global_position + vel * dt
		var gp := p + Game.origin  # (the node's place is the render frame's: the terrain's is the game's, Game.to_render)
		var gh := Terrain.height(gp.x, gp.z) - Game.origin.y
		if p.y <= gh + SINK:
			p.y = gh + SINK * 0.5
			landed = true
			# (down flat on its face or back: whichever its broad face is nearer, then a small tilt off the ground)
			var b := global_transform.basis.orthonormalized()
			# (its thinnest axis by the mesh's own box, not a guess at z / x: a slab with its thin side along y stood on its edge)
			var ext := mesh.get_aabb().size
			var ax := Vector3.BACK if ext.z <= ext.x and ext.z <= ext.y else (Vector3.RIGHT if ext.x <= ext.y else Vector3.UP)
			var n := b * ax
			var up := n if n.y >= 0.0 else -n
			var q := Quaternion(up.normalized(), Vector3.UP)
			b = Basis(q) * b
			b = b.rotated(b.x.normalized(), randf_range(-0.03, 0.03))
			# (and its lowest corner sits SINK * 0.5 in the ground, whatever the mesh's own origin is: the origin isn't its middle)
			var bb := mesh.get_aabb()
			var low := INF
			for cx in 2:
				for cy in 2:
					for cz in 2:
						low = minf(low, (b * (bb.position + bb.size * Vector3(cx, cy, cz))).y)
			p.y = gh - SINK * 0.5 - low
			global_transform = Transform3D(b, p)
			LogBatch.out("SHIELD HUSK down at %s after %.1f s" % [(p + Game.origin).round(), t])
		else:
			var b := global_transform.basis.rotated(Vector3(1, 0, 0), spin.x * dt).rotated(Vector3(0, 1, 0), spin.y * dt).rotated(Vector3(0, 0, 1), spin.z * dt)
			global_transform = Transform3D(b, p)
	# (it cools: the white-orange glow down to a dull red, then out)
	if _mat == null:
		if t >= LIFE:
			queue_free()
		return
	var k := clampf(t / COOL, 0.0, 1.0)
	_mat.emission_energy_multiplier = lerpf(3.0, 0.0, k * k * (3.0 - 2.0 * k))
	_mat.emission = Color(1.0, 0.42, 0.1).lerp(Color(0.6, 0.06, 0.02), k)
	if t >= LIFE:
		queue_free()
