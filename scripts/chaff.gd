class_name Chaff
extends Node3D
## Anti-laser chaff (Y): one load per sortie. Six canisters arc up and ahead, burst, and spread a
## huge cloud of metallic, ion-laden mist that diffuses Laser-class beams: no sight line through
## it. The cloud swells for a while, then thins; after about a minute it's too dispersed to stop
## anything.

signal deployed

const CANISTERS := 6
const FUSE := 0.25  # (was 1.6: the Developer 2026-10-22, "Y chaff needs to happen basically instantly, as an oh shit button")
const GROW_TIME := 18.0
const CLOUD_R0 := 110.0  # its radius at the burst (was 70: wide enough to cover you at once, then it swells)
const MAX_RADIUS := 380.0
const LIFE := 75.0
const EFFECTIVE := 0.25  # (old: the linear density below which it stopped blocking; now SAFE_K / GONE_K)
## THE TAIL-OFF (the Developer 2026-11-17: "the % chance deflection decreases based on how long its out, and reflect that
## with a gradually less dense cloud"; "the tail off should be fairly rapid so the player knows the risk level"; "its
## mostly good to about 15 [of 20] but then starts tailing off"). As shares of the cloud's life (75 s, an AL round's
## broken cloud less): a sure deflection until SAFE_K (42 s), then falling straight to none at GONE_K (56 s, where it
## always stopped blocking); the look thins with it, fast, to a sparse REMNANT of flakes that does nothing, gone at the end.
const SAFE_K := 0.56
const GONE_K := 0.75
const REMNANT := 0.12

var loads := 1
var clouds: Array = []  # {centre, age, mist: the MultiMeshInstance3D drawing it, or null}
var _cans: Array = []  # {mi, pos, vel, t}
var _can_mat: StandardMaterial3D
## The look (the Developer, 2026-10-10: "it's fine metal mist, it's not smoke"): a sparse glittering
## mist of tiny flakes (shaders/chaff_mist.gdshader), all moved on the GPU. One MultiMesh of SPECKS
## shared by every cloud; each cloud is one MultiMeshInstance3D (a draw call) from a small pool,
## turned at random so the pattern never repeats, its radius / density / age as instance uniforms.
## The gameplay (radius(), density(), blocks(), LIFE) is unchanged.
const SPECKS := 3500
const POOL_MAX := 10  # clouds drawn at once (more still block beams; the oldest just isn't drawn): an AL salvo's ragged field
## THE AL SHELLS' clouds (Allies.fire_al; the Developer 2026-10-26): "aloft" (they burst high: a cloud blocks only the sight
## lines that pass through it, its height counted, not every line under it), sinking slowly as chaff does. A shot-down
## round's (whole = false) is a smaller, thinner, shorter-lived scatter where it was hit; one over its aim, a whole cloud.
## Capped: AL_CLOUDS alive at once (a salvo's extra fragments add nothing).
const AL_CLOUDS := 16
const AL_SINK := 1.5  # m/s
const AL_BROKEN_K := 0.55  # a shot-down round's cloud: this share of the size
const AL_BROKEN_LIFE := 0.6  # and of the life
const AL_VSPAN := 0.75  # the cloud's half height, a share of its radius
const AL_DRAPE := 150.0  # m: a cloud whose bottom is lower than this over the ground reaches down to it
static var _mist_mm: MultiMesh
static var _mist_mat: ShaderMaterial
var _pool: Array[MultiMeshInstance3D] = []
static var _specks_k := 1.0  # the graphics page's PARTICLES: the share of SPECKS drawn (set_density)


## The graphics page's PARTICLES (main.gd): fewer flakes drawn per cloud (never under half: the
## cloud must still read). Only the look: blocks() is the same.
static func set_density(k: float) -> void:
	_specks_k = clampf(k, 0.5, 1.0)
	if _mist_mm != null:
		_mist_mm.visible_instance_count = -1 if _specks_k >= 1.0 else int(SPECKS * _specks_k)


func _ready() -> void:
	if _mist_mm == null:
		_mist_mm = _build_specks()
		_mist_mat = ShaderMaterial.new()
		_mist_mat.shader = load("res://shaders/chaff_mist.gdshader")
		set_density(_specks_k)
	_can_mat = StandardMaterial3D.new()
	_can_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_can_mat.albedo_color = Color(1.0, 0.85, 0.5)
	# The whole pool now, with the mission's load (perf, 2026-10-20): the specks' buffer is set whole, and
	# a physics-interpolated MultiMeshInstance3D first put on it reads it back off the GPU, a stall for
	# every frame in flight: LASERJAGD's AL rounds (six clouds at once) cost 28 ms mid-sortie.
	var made: Array[MultiMeshInstance3D] = []
	for k in POOL_MAX:
		made.append(_mist_node())
	for mi in made:
		mi.visible = false
		_pool.append(mi)


## For Warmup: the canisters and the cloud, made only when chaff is fired.
func warm_items() -> Array:
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 0.8, 0.8)
	return [[box, _can_mat, false], [_mist_mm.mesh, _mist_mat, true, true, true]]


## The flakes, built once: a point in the unit ball each (packed 0..1 in the instance colour), and
## per flake its glint phase, rate, fall speed and tint (custom data). One buffer write, no loop of
## set_instance_* calls.
static func _build_specks() -> MultiMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = SPECKS
	var rng := RandomNumberGenerator.new()
	rng.seed = 7341
	var buf := PackedFloat32Array()
	buf.resize(SPECKS * 20)
	for i in SPECKS:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * pow(rng.randf(), 0.6)  # (denser to the middle)
		var o := i * 20
		buf[o] = 1.0
		buf[o + 5] = 1.0
		buf[o + 10] = 1.0  # (identity transform: the shader places it)
		buf[o + 12] = d.x * 0.5 + 0.5
		buf[o + 13] = d.y * 0.5 + 0.5
		buf[o + 14] = d.z * 0.5 + 0.5
		buf[o + 15] = 1.0
		buf[o + 16] = rng.randf()
		buf[o + 17] = rng.randf()
		buf[o + 18] = rng.randf()
		buf[o + 19] = rng.randf()
	mm.buffer = buf
	return mm


func _mist_node() -> MultiMeshInstance3D:
	var mi: MultiMeshInstance3D = _pool.pop_back() if not _pool.is_empty() else null
	if mi == null:
		mi = MultiMeshInstance3D.new()
		mi.multimesh = _mist_mm
		mi.material_override = _mist_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-650, -700, -650), Vector3(1300, 1100, 1300))  # (the shader moves the flakes: never culled while in view)
		add_child(mi)
	mi.visible = true
	mi.basis = Basis(Vector3.UP, randf() * TAU)
	return mi


func _release(cl: Dictionary) -> void:
	var mi = cl.get("mist")
	if mi != null and is_instance_valid(mi):
		mi.visible = false
		mi.set_instance_shader_parameter("flash", 0.0)
		_pool.append(mi)
	cl["mist"] = null


## Fire the canisters from the mech, up and ahead. Returns false if the load is spent.
func deploy(p: PilotMech) -> bool:
	if loads <= 0 or not p.alive:
		return false
	loads -= 1
	launch(p.pos, p.vel, p.yaw)
	deployed.emit()
	return true


## Fire the canisters from a position/heading (also used for wingmates' chaff over the network).
func launch(pos: Vector3, vel: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in CANISTERS:
		var spread := (float(i) / (CANISTERS - 1) - 0.5) * 1.4
		var dir := (b * Vector3(spread, 0.0, -1.0)).normalized()
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.8, 0.8, 0.8)
		mi.mesh = box
		mi.material_override = _can_mat
		mi.position = pos + Vector3(0, 14, 0)
		add_child(mi)
		mi.reset_physics_interpolation()
		# Fired short: the cloud bursts round you within a quarter of a second (the oh-shit button), a
		# little ahead in your path (your own speed carries the canisters on), not 300 m out in front.
		_cans.append({"mi": mi, "pos": pos + Vector3(0, 14, 0), "vel": vel + dir * 45.0 + Vector3(0, 10.0 + randf() * 4.0, 0), "t": FUSE + randf() * 0.1})


func _physics_process(dt: float) -> void:
	var burst := []
	for i in range(_cans.size() - 1, -1, -1):
		var c: Dictionary = _cans[i]
		c["vel"] += Vector3(0, -9.8, 0) * dt
		c["pos"] += c["vel"] * dt
		c["t"] = float(c["t"]) - dt
		(c["mi"] as MeshInstance3D).position = c["pos"]
		if float(c["t"]) <= 0.0:
			burst.append(c["pos"])
			(c["mi"] as MeshInstance3D).queue_free()
			_cans.remove_at(i)
	if not burst.is_empty():
		var centre := Vector3.ZERO
		for q in burst:
			centre += q
		centre /= burst.size()
		_cloud(centre)
		if Game.sfx:
			Game.sfx.play("shell_blast", -8.0, 0.1, centre.distance_to(Game.player.pos))
	for i in range(clouds.size() - 1, -1, -1):
		var cl: Dictionary = clouds[i]
		cl["age"] = float(cl["age"]) + dt
		if cl.has("aloft"):
			var c0: Vector3 = cl["centre"]
			c0.y = maxf(c0.y - AL_SINK * dt, Terrain.height(c0.x, c0.z) + 60.0)
			cl["centre"] = c0
		var mi = cl.get("mist")
		if mi != null:
			mi.position = cl["centre"]
			mi.set_instance_shader_parameter("radius", radius(cl))
			mi.set_instance_shader_parameter("density", density(cl))
			mi.set_instance_shader_parameter("age", float(cl["age"]))
			if cl.has("flash"):
				var f := maxf(float(cl["flash"]) - dt * 1.4, 0.0)  # (~0.7 s)
				mi.set_instance_shader_parameter("flash", f * f)
				if f <= 0.0:
					cl.erase("flash")
				else:
					cl["flash"] = f
		if float(cl["age"]) > float(cl.get("life", LIFE)):
			_release(cl)
			clouds.remove_at(i)


func _cloud(centre: Vector3) -> void:
	var cl := {"centre": centre, "age": 0.0, "mist": null}
	# Drawn: up to POOL_MAX at once (the oldest gives its mist up; it still blocks beams).
	var drawn := clouds.filter(func(c): return c.get("mist") != null)
	if drawn.size() >= POOL_MAX:
		_release(drawn[0])
	var mi := _mist_node()
	mi.position = centre
	mi.set_instance_shader_parameter("radius", radius(cl))
	mi.set_instance_shader_parameter("density", 1.0)
	mi.set_instance_shader_parameter("age", 0.0)
	cl["mist"] = mi
	clouds.append(cl)


func radius(cl: Dictionary) -> float:
	var k := clampf(float(cl["age"]) / GROW_TIME, 0.0, 1.0)
	return (lerpf(CLOUD_R0, MAX_RADIUS, 1.0 - (1.0 - k) * (1.0 - k)) + float(cl["age"]) * 1.5) * float(cl.get("k", 1.0))


## The look (the mist's flakes and their glow): 1 while it holds, thinning fast through the tail-off to the remnant,
## then to 0 at the end of its life.
func density(cl: Dictionary) -> float:
	var k := float(cl["age"]) / float(cl.get("life", LIFE))
	if k <= SAFE_K:
		return 1.0
	if k <= GONE_K:
		return lerpf(1.0, REMNANT, (k - SAFE_K) / (GONE_K - SAFE_K))
	return clampf(lerpf(REMNANT, 0.0, (k - GONE_K) / (1.0 - GONE_K)), 0.0, 1.0)


## The chance it turns a Laser-class beam (LaserNet: the shot refracts; not: it goes through): 1 until SAFE_K of its
## life, falling straight to 0 at GONE_K. A cloud at 0 no longer blocks anything (blocks / entry).
func deflect(cl: Dictionary) -> float:
	var k := float(cl["age"]) / float(cl.get("life", LIFE))
	return clampf((GONE_K - k) / (GONE_K - SAFE_K), 0.0, 1.0)


## An AL round's chaff (Allies._al_burst): a whole cloud over its aim, or a shot-down one's scatter. False at the cap.
func al_cloud(centre: Vector3, whole: bool) -> bool:
	var n := 0
	for c in clouds:
		if c.has("aloft"):
			n += 1
	if n >= AL_CLOUDS:
		return false
	_cloud(centre)
	var cl: Dictionary = clouds[clouds.size() - 1]
	cl["aloft"] = true
	if not whole:
		cl["k"] = AL_BROKEN_K
		cl["life"] = LIFE * AL_BROKEN_LIFE
	cl["flash"] = 1.0  # (the bloom: its flakes flare as it bursts)
	cl["flash_at"] = centre
	var mi = cl.get("mist")
	if mi != null:
		mi.set_instance_shader_parameter("radius", radius(cl))
		mi.set_instance_shader_parameter("flash_at", centre)
	return true


## An aloft cloud (the AL rounds') lets by a line that passes over or under it: the line's height where it comes
## closest (share t of a -> b) against the cloud's own span.
static func _beside(cl: Dictionary, a: Vector3, b: Vector3, t: float, r: float) -> bool:
	if not cl.has("aloft"):
		return false
	var h := lerpf(a.y, b.y, clampf(t, 0.0, 1.0))
	var c: Vector3 = cl["centre"]
	if h > c.y + r * AL_VSPAN:
		return true  # (over its top)
	var bottom := c.y - r * AL_VSPAN
	# (a cloud low enough drapes to the ground, its flakes falling: nothing gets under it; one burst high, out of
	# the lines that matter, a line passes under it)
	return bottom - Terrain.height(c.x, c.z) > AL_DRAPE and h < bottom


func seconds_left() -> float:
	var best := 0.0
	for cl in clouds:
		best = maxf(best, GONE_K * float(cl.get("life", LIFE)) - float(cl["age"]))
	return best


## Where a beam from a to b first meets a cloud still dense enough (the same footprint blocks()
## uses: radius * 0.9 across, any height), on the line a -> b, and the cloud: {"at", "cl"}; {} if none.
## (LaserNet's REFRACTED shot ends there: the Developer 2026-10-22, "it still fires but the shot gets
## refracted away".)
func entry(a: Vector3, b: Vector3) -> Dictionary:
	var best := INF
	var got: Dictionary = {}
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var l2 := ab.length_squared()
	if l2 < 1.0:
		return got
	for cl in clouds:
		if deflect(cl) <= 0.0:
			continue
		var c: Vector3 = cl["centre"]
		var r := radius(cl) * 0.9
		var ac := Vector2(c.x - a.x, c.z - a.z)
		var tm := ac.dot(ab) / l2  # (the closest approach, as a share of the line)
		var d2 := (ac - ab * tm).length_squared()
		if d2 >= r * r:
			continue
		var t := maxf(tm - sqrt(r * r - d2) / sqrt(l2), 0.0)  # (where the line enters the circle; 0: it starts inside)
		if _beside(cl, a, b, tm, r):
			continue
		if t <= 1.0 and t < best:
			best = t
			got = {"at": a.lerp(b, t), "cl": cl}
	return got


## The cloud lit where a beam struck it (the mist's flakes round `at` flare: shaders/chaff_mist.gdshader):
## the cloud whose edge is nearest `at` (on a client the beam's end comes from the host: no cloud handed over).
func flash(at: Vector3) -> void:
	var cl = null
	var bd := INF
	for c in clouds:
		var d := absf(Vector2(at.x - c["centre"].x, at.z - c["centre"].z).length() - radius(c) * 0.9)
		if d < bd:
			bd = d
			cl = c
	if cl == null or bd > 80.0:
		return
	cl["flash"] = 1.0
	cl["flash_at"] = at
	var mi = cl.get("mist")
	if mi != null:
		mi.set_instance_shader_parameter("flash_at", at)


## True if a straight sight line from a to b passes through a cloud still dense enough.
func blocks(a: Vector3, b: Vector3) -> bool:
	for cl in clouds:
		if deflect(cl) <= 0.0:
			continue
		var c: Vector3 = cl["centre"]
		var r := radius(cl) * 0.9
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(c.x - a.x, c.z - a.z).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
		if Vector2(a.x + ab.x * t - c.x, a.z + ab.y * t - c.z).length() < r and not _beside(cl, a, b, t, r):
			return true
	return false
