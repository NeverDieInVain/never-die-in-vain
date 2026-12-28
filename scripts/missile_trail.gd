extends Node3D
## A missile's smoke trail, cheaply (ProjectilePass._trail): one ribbon a missile, a strip of segments laid behind it
## as it flies. Each segment is one fire-and-forget instance in a ring-buffer MultiMesh (one draw call for every trail
## in flight), written once when it's laid, then widened, faded and turned to face the camera by the GPU from the
## birth times of its two ends. One thin layer of smoke where the soft puffs it replaced (list item 32) stacked three
## deep and several metres wide: overdraw, and a salvo is eight trails, on a POTATO card too. --trailab=20 (below), the
## rack close-up, 2026-12-21, a 4090 at 1280x720: two trails 0.023 ms as puffs, 0.006 ms as ribbons; a salvo of eight
## 0.032 ms, 0.0065 ms. PARTICLES sets its width and life: FULL and REDUCED a ribbon, MINIMAL and LOWEST a thin line.
## (No class_name: preloaded.)

## Segments in the ring: a trail at 320 m/s lays one each SEG m, ~200 over a FULL life; ten missiles' at once.
const POOL := 2048
## (ProjectilePass) The way a missile goes on before its trail takes the next point, and a jump past which it starts
## again (a remote copy put right, 8 a second: a short hop is drawn, a long one would be a line across the sky).
const SEG := 2.5
const BREAK := 60.0
## Grey, not white: the painted cumulus behind it is white, and a white trail read as a row of little clouds.
const COL := Color(0.47, 0.46, 0.44, 0.85)
## Per PARTICLES level (Gore.fx_k): [at or over, width at birth m, width at the end m, life s, opacity]
const LEVELS := [
	[0.99, 1.6, 5.0, 1.6, 1.0],  # FULL
	[0.5, 1.1, 3.0, 1.1, 0.9],  # REDUCED
	[0.0, 0.25, 0.4, 0.6, 0.8],  # MINIMAL, LOWEST: a thin line
]

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// One segment of a trail: instance origin = its older end, basis x = from there to its newer end; custom =
// (newer end's birth, older end's birth, its missile's own seed: two side by side don't billow alike). UV.x along
// (0 older, 1 newer), UV.y across. Both segments that share a point read the same birth there, so the width, the
// lumps and the fade run on unbroken from one to the next.
uniform float t_now;
uniform float life = 1.6;
uniform float w0 = 1.6;
uniform float w1 = 5.0;
uniform float op = 1.0;
uniform vec4 col : source_color = vec4(0.47, 0.46, 0.44, 0.85);
// (a far trail: at least px_floor pixels of a nominal ref_h-high view, fainter rather than wider; as DefenceFx's streaks)
uniform float px_floor = 1.2;
uniform float ref_h = 480.0;
varying float va;
varying float vx;
varying float vb;  // (the birth time along it: a coordinate that runs on unbroken from one segment to the next)
varying float vk;
float h1(float x) {
	return fract(sin(x * 12.9898) * 43758.5453);
}
void vertex() {
	float age_new = t_now - INSTANCE_CUSTOM.x;
	va = 0.0;
	vx = 0.0;
	vb = 0.0;
	vk = 0.0;
	if (age_new < 0.0 || age_new > life) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float born = mix(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.x, UV.x);
		float k = clamp((t_now - born) / life, 0.0, 1.0);
		float bs = born + INSTANCE_CUSTOM.z;
		vec3 ax = MODEL_MATRIX[0].xyz;
		vec3 p = MODEL_MATRIX[3].xyz + ax * UV.x;
		vec3 to_p = p - INV_VIEW_MATRIX[3].xyz;
		float d = max(length(to_p), 0.01);
		// (each point its own lump: a little wider or narrower, thicker or thinner, so it reads as smoke, not a tape)
		float w = mix(w0, w1, sqrt(k)) * (0.75 + 0.5 * h1(fract(bs * 7.31) * 100.0));
		vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
		vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p + INV_VIEW_MATRIX[1].xyz, 1.0));
		float px_per_m = length(c1.xy / max(c1.w, 0.01) - c0.xy / max(c0.w, 0.01)) * ref_h * 0.5;
		float wd = max(w, px_floor / max(px_per_m, 0.001));
		vec3 sd = cross(ax, to_p);
		vec3 side = length(sd) > 1e-4 * d * length(ax) ? normalize(sd) : normalize(cross(INV_VIEW_MATRIX[1].xyz, to_p));
		p += side * (UV.y - 0.5) * wd;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		// (it thins out as it spreads, and comes out of the flame rather than starting hard)
		va = col.a * op * (1.0 - k * k) * (0.8 + 0.4 * h1(fract(bs * 5.17) * 100.0 + 7.0)) * min((t_now - born) * 20.0, 1.0) * w / wd;
		vx = UV.y * 2.0 - 1.0;
		vb = bs;
		vk = k;
	}
}
void fragment() {
	// (billows: two waves along it and across, eating into its edges more as it ages; nothing at the quad's own edge)
	float ax = abs(vx);
	float n = sin(vb * 41.0 + vx * 2.3) * sin(vb * 17.0 - vx * 3.7);
	float r = ax + (0.2 + 0.35 * vk) * n * (1.0 - ax);
	ALBEDO = col.rgb * (0.9 + 0.3 * (1.0 - ax) + 0.08 * n) * (1.0 - wx_ground.z);
	ALPHA = va * (1.0 - smoothstep(0.3, 1.0, r));
}
"""

static var _shader: Shader
var now := 0.0
var _mm: MultiMesh
var _mat: ShaderMaterial
var _mi: MultiMeshInstance3D
var _i := 0
var _k := -1.0
var _laid := -1000.0  # (when it last took a point)
## --trailab[=N] (tests: the before / after of a change to the trails): the trails shown and hidden by turns, AB_N frames each,
## the world view's GPU time logged for each while any is in the air; N: each drawn N times over (a cost too small to see
## on a fast card, multiplied: the log divides it back).
var _ab := 0
var _ab_hide: Array = []
var _ab_f := 0
var _ab_acc := [0.0, 0, 0.0, 0]  # shown ms, frames, hidden ms, frames
const AB_N := 8


func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("col", COL)
	var strip := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = strip
	_mm.instance_count = POOL
	for i in POOL:
		_mm.set_instance_custom_data(i, Color(-1000.0, -1000.0, 0.0, 0.0))
	_mi = MultiMeshInstance3D.new()
	_mi.multimesh = _mm
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 8000, 80000))
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mi)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trailab"):
			_ab = maxi(int(a.get_slice("=", 1)), 1) if "=" in a else 1


func _process(dt: float) -> void:
	now += dt
	_mat.set_shader_parameter("t_now", now)
	if Gore.fx_k != _k:
		_k = Gore.fx_k
		for lv in LEVELS:
			if _k >= float(lv[0]):
				_mat.set_shader_parameter("w0", lv[1])
				_mat.set_shader_parameter("w1", lv[2])
				_mat.set_shader_parameter("life", lv[3])
				_mat.set_shader_parameter("op", lv[4])
				break
	if _ab > 0:
		_ab_tick()


func _ab_tick() -> void:
	var rid := get_viewport().get_viewport_rid()
	if _ab_f == 0:
		RenderingServer.viewport_set_measure_render_time(rid, true)
		_ab_hide = [_mi]
		for _c in _ab - 1:
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = _mm
			mi.material_override = _mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = _mi.custom_aabb
			add_child(mi)
			_ab_hide.append(mi)
	_ab_f += 1
	var on := (_ab_f / AB_N) % 2 == 0
	if _ab_f % AB_N == 0:
		for n in _ab_hide:
			(n as Node3D).visible = on
	elif _ab_f % AB_N >= 4:
		if now - _laid < float(_mat.get_shader_parameter("life")):
			var j := 0 if on else 2
			_ab_acc[j] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			_ab_acc[j + 1] += 1
		elif _ab_acc[1] > 0 and _ab_acc[3] > 0:
			# (the trails gone: this flight's figures)
			var d: float = _ab_acc[0] / _ab_acc[1] - _ab_acc[2] / _ab_acc[3]
			LogBatch.out("TRAILAB x%d shown %.3f ms (%d frames)  hidden %.3f ms (%d)  trails +%.3f ms, one set +%.4f ms" % [_ab, _ab_acc[0] / _ab_acc[1],
				_ab_acc[1], _ab_acc[2] / _ab_acc[3], _ab_acc[3], d, d / _ab])
			_ab_acc = [0.0, 0, 0.0, 0]


## The trail on from `a` (laid at `ta`, on this node's clock) to `b`, now. Returns now: b's time, the next one's `ta`.
## `seed`: the missile's own (0-100), the same for all of its trail.
func seg(a: Vector3, ta: float, b: Vector3, seed: float) -> float:
	var i := _i
	_i = (_i + 1) % POOL
	_mm.set_instance_transform(i, Transform3D(Basis(b - a, Vector3.UP, Vector3.BACK), a))
	_mm.set_instance_custom_data(i, Color(now, ta, seed, 0.0))
	_laid = now
	return now
