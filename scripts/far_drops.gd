class_name FarDrops
extends Node3D
## DISTANT ORBITAL DROPS (BLACK MARROW, the Developer 2026-12-25: "add in some distant orbital drop squads in the distance to keep
## performance cheap"): other flights' pods coming down out of the sky a few km off, each a burning streak that brakes, lands in its
## dust and then fights on as a few tracers. A picture only, this machine's own: no TSF, no BETA, no collision, nothing sent. Two
## MultiMeshes (the streaks and the dust), so two draws whatever is up. The owner frees it once nobody can see the sky
## (scripts/op_tunnels.gd: everyone underground).
##   FarDrops.new().setup(squads): [{"t": s in, "at": [x, z], "n": pods}, ...]

const FALL := 11.0  # s from the first sight of a pod to its feet down
const FALL_V := 300.0  # m/s
const BRAKE := 1.5  # s of it on the jets
const SLANT := Vector3(0.42, 0.0, 0.16)  # (m across for each m down)
const GAP := 0.7  # s between one squad's pods
const FIGHT := 70.0  # s of tracers after they're down
const TRACERS := 10
const DUST_S := 24.0
const DUST := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
varying float v_a;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	v_a = INSTANCE_CUSTOM.x;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q * vec2(1.0, 1.25)) + 0.12 * sin(q.x * 9.0 + v_a * 5.0) * sin(q.y * 7.0);
	ALBEDO = vec3(0.50, 0.44, 0.37);
	ALPHA = v_a * (1.0 - smoothstep(0.25, 1.0, r));
}"

var _squads: Array = []
var _pods: Array = []  # [t down, Vector3 landing, squad index, heard]
var _t := 0.0
var _line := MultiMesh.new()
var _dust := MultiMesh.new()
var _shots: Array = []  # [t it goes, from, to] per tracer
var _rng := RandomNumberGenerator.new()
var _end := 0.0


func setup(squads: Array) -> FarDrops:
	name = "FarDrops"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved each frame: smoothed, a MultiMesh never shows its new places)
	_rng.seed = 1998
	_squads = squads
	for i in squads.size():
		var sq: Dictionary = squads[i]
		for j in int(sq.get("n", 4)):
			var at := Vector3(float(sq["at"][0]) + _rng.randf_range(-130.0, 130.0), float(sq.get("y", 0.0)), float(sq["at"][1]) + _rng.randf_range(-130.0, 130.0))
			_pods.append([float(sq["t"]) + FALL + j * GAP, at, i, false])
			_end = maxf(_end, float(sq["t"]) + FALL + j * GAP + FIGHT)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/shell_streak.gdshader")
	for p in [["tint", Color(1.0, 0.55, 0.22, 2.6)], ["width", 24.0], ["px_floor", 2.6], ["fade0", 6500.0], ["fade1", 9500.0]]:
		glow.set_shader_parameter(p[0], p[1])
	glow.render_priority = 4  # (over the map's sky, which is drawn as a see-through quad of its own)
	plane.material = glow
	_batch(_line, plane, _pods.size() + TRACERS)
	var quad := QuadMesh.new()
	var puff := ShaderMaterial.new()
	puff.shader = Shader.new()
	puff.shader.code = DUST
	puff.render_priority = 3
	quad.material = puff
	_dust.use_custom_data = true
	_batch(_dust, quad, _pods.size())
	for i in TRACERS:
		_shots.append([_rng.randf_range(0.0, 1.0), Vector3.ZERO, Vector3.ZERO])
	return self


func _batch(mm: MultiMesh, mesh: Mesh, count: int) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, NONE)
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-7000, -200, -7000), Vector3(14000, 5000, 14000))
	add_child(inst)


const NONE := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0, -9000, 0))


static func _height(left: float) -> float:
	return FALL_V * left if left > BRAKE else FALL_V * BRAKE * pow(maxf(left, 0.0) / BRAKE, 1.5)


func _process(dt: float) -> void:
	var q := Hitch.ts()
	_fly(dt)
	Hitch.lap2("far_drops", q)


func _fly(dt: float) -> void:
	_t += dt
	if _t > _end:
		queue_free()
		return
	for i in _pods.size():
		var pod: Array = _pods[i]
		var left: float = float(pod[0]) - _t
		if left > FALL or left < -DUST_S - 1.0:
			continue
		if left > 0.0:
			var h := _height(left)
			var long := lerpf(110.0, 900.0, clampf(left / 3.0, 0.0, 1.0))
			var dir := (SLANT + Vector3.DOWN).normalized()
			_streak(i, (pod[1] as Vector3) + Vector3(-SLANT.x, 1.0, -SLANT.z) * h, dir, long)
			continue
		if not pod[3]:
			pod[3] = true
			_line.set_instance_transform(i, NONE)
			if Game.sfx != null and Game.player != null:
				Game.sfx.play("expl_distant", -7.0, 0.2, Game.player.pos.distance_to(pod[1]), 0.8)
		var k := clampf(-left / DUST_S, 0.0, 1.0)
		var s := lerpf(70.0, 460.0, sqrt(k))
		_dust.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), (pod[1] as Vector3) + Vector3.UP * s * 0.32) if k < 1.0 else NONE)
		_dust.set_instance_custom_data(i, Color(0.6 * (1.0 - k) * smoothstep(0.0, 0.04, k), 0, 0, 0))
	for j in TRACERS:
		var sh: Array = _shots[j]
		var age := _t - float(sh[0])
		if age < 0.0:
			continue
		if age > 0.5:
			_line.set_instance_transform(_pods.size() + j, NONE)
			var down := _pods.filter(func(p): return _t > float(p[0]) + 2.0 and _t < float(p[0]) + FIGHT)
			sh[0] = _t + _rng.randf_range(0.1, 1.6)
			if down.is_empty():
				sh[1] = Vector3.ZERO
				continue
			var a := _rng.randf() * TAU
			sh[1] = (down[_rng.randi() % down.size()][1] as Vector3) + Vector3.UP * _rng.randf_range(12.0, 60.0)
			sh[2] = Vector3(cos(a), _rng.randf_range(-0.05, 0.12), sin(a)).normalized()
			continue
		if sh[1] != Vector3.ZERO:
			_streak(_pods.size() + j, (sh[1] as Vector3) + (sh[2] as Vector3) * 900.0 * age, sh[2], 70.0)


## A streak whose head is at `head`, going along `dir`.
func _streak(i: int, head: Vector3, dir: Vector3, long: float) -> void:
	_line.set_instance_transform(i, Transform3D(Basis(Vector3(1.0, 0.0, 0.01), Vector3(0.0, 1.0, 0.0), -dir * long), head - dir * long * 0.5))
