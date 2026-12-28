extends Node3D
## The defences' fire, cheaply (scripts/defences.gd): tracers, shells and rockets in flight,
## muzzle flashes, smoke, dust and explosions. Everything is a fire-and-forget instance in one
## of three ring-buffer MultiMeshes that the GPU animates from its spawn data (start, velocity,
## gravity, birth time and life): the CPU writes an effect once, when it's made, and never again.
## An effect can be born in the future (a rocket's smoke trail along its whole arc, the burst
## where a shell will land), so nothing needs stepping per frame. Times are on this node's own
## clock (now), pushed to the three materials once a frame.
## (No class_name: preloaded.)

const STREAKS := 768
const SMOKE := 1536
const FLASHES := 768
## (set before it enters the tree) This one's own pool sizes: streaks, smoke, flashes (SlugFx: a small one).
var cap := Vector3i(STREAKS, SMOKE, FLASHES)

var now := 0.0
## PARTICLES FULL (Gore.fx_k, main.gd _apply_quality): every puff pool's billowing, lit, tearing smoke and ragged fireballs
## (PUFF_SHADER rich); below FULL the old soft dot (POTATO / LOW unchanged). Each DefenceFx follows a change within a frame.
## --fxrich=off: the old look at FULL too (the battle effects' before / after).
static var rich_off := "--fxrich=off" in OS.get_cmdline_user_args()
static var _puff_tex: Texture2D
var _rich_now := -1
var _puff_mats: Array[ShaderMaterial] = []
var _puff_shaders: Array = []  # per puff material: [its plain shader, its rich one (soft contact)]
## (set before it enters the tree) The flashes ignore the fog and the haze: the carpet's blasts read through
## an overcast valley at 2-8 km (Bombing). Off for everyone else (a distant battle stays in its haze).
var flash_fog_free := false
## (the carpet) The smoke is lit from below by the latest blasts: set_glow(at, radius, energy) each frame;
## a puff near it takes an orange light on its underside. 0 energy: the plain smoke.
var smoke_glow := false
## (set before it enters the tree) The puffs and flashes drawn on an octagon fitted round the soft dot (the
## dot's alpha is 0 beyond its inscribed circle: a square quad shaded ~17% of its pixels for nothing) and the
## invisible fragments (alpha under 0.003: under a step of the 8-bit picture) discarded before blending: the
## same pixels, less fill. false: the old square quads, every fragment blended (Bombing's --carpet-ab bench).
var fitted := true
## The fragments faint enough to drop (fitted): smoke under CUT alpha changes the picture by under a step of
## 8 bits; the additive (HDR, x2.5) flashes keep fainter fragments (CUT_ADD) so a soft edge never shows a rim.
const CUT := 0.003
const CUT_ADD := 0.0008
var _smoke_mat: ShaderMaterial
var _streak_mm: MultiMesh
var _smoke_mm: MultiMesh
var _flash_mm: MultiMesh
var _mats: Array[ShaderMaterial] = []
var _si := 0
var _ki := 0
var _fi := 0

const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A tracer / shell / rocket flame in flight: instance origin = where it started, basis x = its
// velocity; custom = (birth, life, streak length, gravity); colour = tint (alpha: brightness).
// Width: its true width (m), or px_floor pixels across if that's thinner on screen: a far round is a
// pixel-thin line in any view. (It used to grow in METRES with distance, 0.5 x (1 + 0.004 d): 6.5 m
// wide at 3 km; a round fired toward or away from the camera, foreshortened to its width, was a flat
// glowing square: the army's 'giant cubes', worst through a zoomed view, the zoom inset, and at the
// RETRO world resolution, where each is a block of pixels.) The floor is in pixels of the view it is
// drawn in, so a narrow field of view sees the round's real size, not a magnified slab.
uniform float t_now;
uniform float width = 0.5;
uniform float px_floor = 1.1;
// (pixels of a nominal ref_h-high view: the RETRO world resolution's 480. Measured by projecting a
// metre at the round, not from VIEWPORT_SIZE or PROJECTION_MATRIX[1][1]: read here they gave a
// metres-per-pixel hundreds of times too big, every far tracer a slab hundreds of metres wide. The
// projection already carries the field of view: a narrow zoom sees the true width.)
uniform float ref_h = 480.0;
varying float va;
varying float vx;
void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	va = 0.0;
	vx = 0.0;
	if (age < 0.0 || age > INSTANCE_CUSTOM.y) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 o = MODEL_MATRIX[3].xyz;
		vec3 vel = MODEL_MATRIX[0].xyz;
		float g = INSTANCE_CUSTOM.w;
		vec3 head = o + vel * age - vec3(0.0, 0.5 * g * age * age, 0.0);
		vec3 dir = normalize(vel - vec3(0.0, g * age, 0.0));
		float L = min(INSTANCE_CUSTOM.z, length(vel) * age);
		vec3 p = head - dir * L * (1.0 - UV.x);
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 to_p = p - cam;
		float d = max(length(to_p), 0.01);
		vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
		vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p + INV_VIEW_MATRIX[1].xyz, 1.0));
		float px_per_m = length(c1.xy / max(c1.w, 0.01) - c0.xy / max(c0.w, 0.01)) * ref_h * 0.5;
		float m_px = 1.0 / max(px_per_m, 0.001);  // metres per pixel there
		float w = max(width, px_floor * m_px);
		vec3 sd = cross(dir, to_p);
		// (seen exactly end-on the cross product vanishes: any side across the view will do)
		vec3 side = length(sd) > 1e-4 * d ? normalize(sd) : normalize(cross(INV_VIEW_MATRIX[1].xyz, to_p));
		p += side * (UV.y - 0.5) * w;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		// Thinner than the floor: dimmer rather than wider (a far tracer is a faint thread).
		va = COLOR.a * mix(0.25, 1.0, UV.x) * clamp(width / w + 0.35, 0.35, 1.0);
		vx = UV.y * 2.0 - 1.0;
	}
}
void fragment() {
	float edge = 1.0 - vx * vx;  // soft across its width: a thread of light, not a hard-edged slab
	ALBEDO = COLOR.rgb * va * 2.0 * edge;
}
"""

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, %s, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// A billboard puff: instance origin = where; custom = (birth, life, size at birth, size at
// death); colour = tint and opacity. Smoke rises and drifts; flashes don't.
// rich (PARTICLES FULL, the Developer 2026-11-11 "battle effects"): the soft dot becomes one of the four
// billowing puffs of assets/fx/smoke_atlas.png (tools/bake_smoke_atlas.py; picked and mirrored per instance),
// lit from above (its R), the smoke tearing into wisps as it ages (eaten from its thin edges in: B's noise), the
// flashes a ragged fireball, white-hot in its thick core (G), cooling to orange and red at its rim and as it dies.
uniform float t_now;
uniform float rise = 0.0;
uniform sampler2D dot_tex : source_color, filter_linear;
uniform sampler2D puff_tex : filter_linear_mipmap;
uniform float rich = 0.0;
uniform float fire = 0.0;  // (the additive pool: the flame's look)
varying float va;
varying float vk;
varying vec3 vcell;  // (atlas cell offset x, y; mirror 0 / 1)
varying float vhot;
varying float vsz;
#ifdef SOFT
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
#endif
void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	float k = age / max(INSTANCE_CUSTOM.y, 0.001);
	va = 0.0;
	vhot = 0.0;
	vk = clamp(k, 0.0, 1.0);
	float h = fract(sin(float(INSTANCE_ID) * 12.9898 + INSTANCE_CUSTOM.x * 78.233) * 43758.5453);
	vcell = vec3(floor(h * 2.0) * 0.5, floor(fract(h * 7.0) * 2.0) * 0.5, step(0.5, fract(h * 31.0)));
	if (k < 0.0 || k > 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 c = MODEL_MATRIX[3].xyz + vec3(0.4, rise, 0.25) * age * (1.0 - 0.35 * k);
		// (a negative size at death: a fireball's billow, fireball(); the colours are clamped to 0..1, so the flag rides here)
		vhot = INSTANCE_CUSTOM.w < 0.0 ? 1.0 : 0.0;
		float sz = mix(INSTANCE_CUSTOM.z, abs(INSTANCE_CUSTOM.w), sqrt(k)) * (1.0 + 0.18 * rich);  // (the puff fills less of its quad)
		vsz = sz;
		// (rich: each puff turned a little and stretched its own way, so a column of them never reads as a stack of the same ball)
		float ang = (fract(h * 53.0) - 0.5) * 0.8 * rich;
		vec2 vx = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * (VERTEX.xy * vec2(1.0 + (fract(h * 17.0) - 0.5) * 0.35 * rich, 1.0));
		vec3 p = c + (INV_VIEW_MATRIX[0].xyz * vx.x + INV_VIEW_MATRIX[1].xyz * vx.y) * sz;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		// (rich smoke holds its body longer and goes by tearing apart, not by fading evenly)
		float fade = rich > 0.5 && fire < 0.5 ? (1.0 - k * k) : (1.0 - k) * (1.0 - k);
		va = COLOR.a * fade * min(age * 12.0, 1.0);
	}
}
void fragment() {
	if (rich > 0.5) {
		vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, vcell.z), UV.y) * 0.5 + vcell.xy;
		vec4 t = texture(puff_tex, uv);
		if (fire > 0.5) {
			float e = vk * 0.55;
			float a = smoothstep(e, e + 0.35, t.a - (t.b - 0.5) * 0.25 * vk);
			float hot = clamp(t.g * 1.4 - vk * 0.8, 0.0, 1.0);
			vec3 flame = mix(COLOR.rgb * vec3(1.0, 0.7, 0.55), mix(COLOR.rgb, vec3(1.0, 0.93, 0.78), 0.6), hot);
			ALBEDO = flame * (0.75 + 0.5 * t.r);
			ALPHA = a * va * (0.6 + 0.6 * hot);
		} else {
			float e = vk * 0.6;
			float a = smoothstep(e, e + 0.45, t.a - (t.b - 0.5) * 0.45 * vk);
			vec3 col = COLOR.rgb * (0.35 + 1.0 * t.r) * (1.0 - wx_ground.z);
			// (a fireball's billow, fireball(): white-hot in its thick core, the rim already sooty, and the whole of it
			// cooling to black smoke as it dies; COLOR.r how hot)
			if (vhot > 0.5) {
				// (ragged: the noise breaks the hot core into tongues, and the soot creeps in from the rim)
				float hot = clamp(t.g * 1.9 + (t.b - 0.5) * 1.8 + (t.r - 0.5) * 0.6 - vk * 1.5 - 0.35, 0.0, 1.0) * COLOR.r;
				vec3 flame = mix(vec3(0.9, 0.22, 0.04), vec3(2.0, 1.05, 0.38), hot) * (0.6 + 0.8 * t.r);  // (orange to yellow: never cream)
				col = mix(vec3(0.07, 0.06, 0.055) * (0.6 + 0.8 * t.r), flame, smoothstep(0.05, 0.35, hot));
			}
			ALBEDO = col;
			ALPHA = a * va * 0.85;
		}
	} else {
		ALBEDO = COLOR.rgb * (fire > 0.5 ? 1.0 : 1.0 - wx_ground.z);
		ALPHA = texture(dot_tex, UV).a * va;
	}
#ifdef SOFT
	ALPHA *= soft_fade(texture(depth_tex, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z, vsz);
#endif
	//CUT
}
"""

## PARTICLES FULL, pass 2 (the Developer 2026-11-11, "sure then do the rest"): soft contact. A puff fades out where it
## meets the ground, a wall or a body (the opaque depth behind it, within a share of its size), so a billboard sunk into
## the sand no longer cuts a hard line across it up close. One depth read a fragment; only in the rich shaders (#define
## SOFT): below FULL nothing reads the depth. The depth is read in fragment() and handed in as a number: with the project's
## XR shaders on (VR, 2026-12-06) a depth texture can't be passed to a function, and every soft shader failed to compile.
const SOFT_FN := """
float soft_fade(float d, vec2 suv, mat4 inv_proj, float vz, float size) {
	vec4 v = inv_proj * vec4(suv * 2.0 - 1.0, d, 1.0);
	float scene = -v.z / v.w;
	return clamp((scene + vz) / max(size * 0.3, 0.6), 0.0, 1.0);
}
"""


## The rich shader variant of a puff shader: SOFT defined and soft_fade() put in (after its render_mode line).
static func soft_code(code: String) -> String:
	var i := code.find("\n", code.find("render_mode")) + 1
	return code.substr(0, i) + "#define SOFT\n" + SOFT_FN + code.substr(i)


## (PARTICLES FULL) A billboard of the smoke atlas for a CPU-stepped FxPool (scripts/fx_pool.gd: the instance scale its size,
## the instance colour's alpha its fade: the puff tears apart as it falls): Weapons' impact dust and hit flashes, RifleFx's
## muzzle smoke and blast dust. fire 1: a ragged flash, white-hot in the core (additive); 0: lit smoke. Soft against the ground.
const RICH_BILLBOARD := """
shader_type spatial;
render_mode unshaded, %s, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
uniform sampler2D puff_tex : filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(1.0);
uniform float fire = 0.0;
varying vec3 vcell;
varying float vsz;
void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz) * 1.15;
	vsz = sc;
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float ang = (fract(h * 53.0) - 0.5) * 0.8;
	mat3 r = mat3(vec3(cos(ang), sin(ang), 0.0), vec3(-sin(ang), cos(ang), 0.0), vec3(0.0, 0.0, 1.0));
	mat3 bb = mat3(INV_VIEW_MATRIX[0].xyz, INV_VIEW_MATRIX[1].xyz, INV_VIEW_MATRIX[2].xyz) * r * sc;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(bb[0], 0.0), vec4(bb[1], 0.0), vec4(bb[2], 0.0), MODEL_MATRIX[3]);
	vcell = vec3(floor(h * 2.0) * 0.5, floor(fract(h * 7.0) * 2.0) * 0.5, step(0.5, fract(h * 31.0)));
}
""" + SOFT_FN + """
void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, vcell.z), UV.y) * 0.5 + vcell.xy;
	vec4 t = texture(puff_tex, uv);
	float k = 1.0 - COLOR.a;  // (how far through its life: the pools fade the instance colour's alpha)
	float e = k * 0.6;
	float a = smoothstep(e, e + 0.45, t.a - (t.b - 0.5) * 0.45 * k);
	if (fire > 0.5) {
		float hot = clamp(t.g * 1.6 + (t.b - 0.5) * 0.8 - k * 1.1, 0.0, 1.0);
		ALBEDO = mix(tint.rgb * vec3(1.0, 0.55, 0.3), vec3(1.0, 0.86, 0.6), hot) * (0.6 + 0.7 * t.r);
		ALPHA = a * tint.a * (0.5 + 0.6 * hot) * COLOR.a;
	} else {
		ALBEDO = tint.rgb * (0.35 + 1.0 * t.r) * (1.0 - wx_ground.z);
		ALPHA = a * tint.a * COLOR.a;
	}
	ALPHA *= soft_fade(texture(depth_tex, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z, vsz);
	if (ALPHA < 0.003) { discard; }
}
"""
static var _rb_shaders := {}


static func rich_billboard(blend: String, fire: float, tint: Color) -> ShaderMaterial:
	if not _rb_shaders.has(blend):
		var sh := Shader.new()
		sh.code = RICH_BILLBOARD % blend
		_rb_shaders[blend] = sh
	var m := ShaderMaterial.new()
	m.shader = _rb_shaders[blend]
	if _puff_tex == null:
		_puff_tex = load("res://assets/fx/smoke_atlas.png")
	m.set_shader_parameter("puff_tex", _puff_tex)
	m.set_shader_parameter("fire", fire)
	m.set_shader_parameter("tint", tint)
	return m


## The carpet's fog-free flashes: HDR (x2.5), and a flame's shape and life: taller than wide (upright, world-up),
## flickering per instance (a fire on the ground burns ragged, it isn't a lamp). The blasts' flashes are short:
## the flicker hardly shows on them.
const FLASH_FF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float t_now;
uniform sampler2D dot_tex : source_color, filter_linear;
varying float va;
void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	float k = age / max(INSTANCE_CUSTOM.y, 0.001);
	va = 0.0;
	if (k < 0.0 || k > 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 c = MODEL_MATRIX[3].xyz;
		float ph = c.x * 0.37 + c.z * 0.21;
		float fl = 0.9 + 0.07 * sin(t_now * 3.1 + ph) + 0.03 * sin(t_now * 7.7 + ph * 2.3);  // (a slow waver: at 13 / 31 Hz, x2.5 HDR and hundreds at once it strobed, the Developer 2026-12-01 "explosinos still seem to flicker")
		float sz = mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, sqrt(k)) * (0.9 + 0.1 * fl);
		vec3 p = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x * 0.85 + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.35) * 1.35) * sz;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		va = COLOR.a * (1.0 - k) * (1.0 - k) * min(age * 12.0, 1.0) * fl;
	}
}
void fragment() {
	vec4 t = texture(dot_tex, UV);
	ALBEDO = COLOR.rgb * 2.5 * mix(1.0, 0.55, UV.y);  // (hotter at the base)
	ALPHA = t.a * va;
	//CUT
}
"""

## The carpet's smoke: the puff shader plus an orange underlight from the latest blasts (glow_at: xyz, radius;
## glow_e: energy), stronger low in the puff and on its underside. One uniform write a frame.
const GLOW_SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// (fog-free: the scene's haze would grey a smoke wall 4-9 km off into nothing; its own distance haze instead,
// a share of haze_col by distance, so it still sits in the valley's air)
uniform float t_now;
uniform float rise = 0.0;
uniform sampler2D dot_tex : source_color, filter_linear;
uniform vec4 haze_col = vec4(0.55, 0.57, 0.6, 1.0);
uniform vec4 glow_at = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_e = 0.0;
varying float va;
varying float vg;
varying float vh;
void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	float k = age / max(INSTANCE_CUSTOM.y, 0.001);
	va = 0.0;
	vg = 0.0;
	if (k < 0.0 || k > 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 c = MODEL_MATRIX[3].xyz + vec3(0.4, rise, 0.25) * age * (1.0 - 0.35 * k);
		float sz = mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, sqrt(k));
		// (stretched up: each puff a slab of a rolling pillar, not a ball; a world-up axis, so it stands upright)
		vec3 p = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x * 0.8 + vec3(0.0, 1.0, 0.0) * VERTEX.y * 1.7) * sz;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		va = COLOR.a * (1.0 - k * k) * min(age * 3.0, 1.0);
		vh = clamp(length(p - INV_VIEW_MATRIX[3].xyz) / 40000.0, 0.0, 0.15);  // (little self-haze: the wall stays dark)
		float d = length(p.xz - glow_at.xz) / max(glow_at.w, 1.0);
		float low = clamp(1.0 - (p.y - glow_at.y) / 450.0, 0.0, 1.0);
		vg = glow_e * clamp(1.0 - d, 0.0, 1.0) * low * low * (0.5 + (0.5 - VERTEX.y)) * 0.55;  // (the base, lit from below)
	}
}
void fragment() {
	ALBEDO = mix(COLOR.rgb, haze_col.rgb, vh) * (1.0 - wx_ground.z) + vec3(1.0, 0.32, 0.06) * vg;
	ALPHA = texture(dot_tex, UV).a * va;
	//CUT
}
"""


static func rich() -> bool:
	return Gore.fx_k >= 0.99 and not rich_off


## A unit billboard disc: the octagon round the soft dot's circle (radius 0.5), VERTEX and UV laid out as
## QuadMesh's (x, y in -0.5..0.5, UV (x + 0.5, 0.5 - y)), so any billboard shader and material draws it the
## same; 83% of the quad's area. (An octagon, not more sides: every inner edge shades a seam of pixels twice,
## and a 12-gon's longer seams would cost a far puff a few dozen pixels across more than its extra 2% saves.) Shared.
static var _disc: ArrayMesh


static func disc_mesh() -> ArrayMesh:
	if _disc != null:
		return _disc
	var n := 8
	var r := 0.5 / cos(PI / n)  # (circumscribed: its edges touch the circle)
	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in n:
		var a := PI / n + TAU * i / n  # (a vertex at 22.5 deg: all inside the unit square)
		var v := Vector3(cos(a) * r, sin(a) * r, 0.0)
		pts.append(v)
		uvs.append(Vector2(v.x + 0.5, 0.5 - v.y))
	var verts := PackedVector3Array()
	var tuv := PackedVector2Array()
	var nrm := PackedVector3Array()
	# Four ears round a square on the even corners (shorter seams than a fan from one corner)
	for tri in [[0, 1, 2], [2, 3, 4], [4, 5, 6], [6, 7, 0], [0, 2, 4], [0, 4, 6]]:
		for k in [tri[0], tri[2], tri[1]]:  # (QuadMesh's winding: front face toward +z)
			verts.append(pts[k])
			tuv.append(uvs[k])
			nrm.append(Vector3(0, 0, 1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = tuv
	arr[Mesh.ARRAY_NORMAL] = nrm
	_disc = ArrayMesh.new()
	_disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _disc


func _ready() -> void:
	var quad: Mesh
	if fitted:
		quad = disc_mesh()
	else:
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		quad = qm
	# The streak: a strip with UV.x along (0 tail, 1 head) and UV.y across.
	var strip := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var dot := BetaMeshes.soft_dot()
	var sm := _material(STREAK_SHADER)
	_streak_mm = _pool(strip, sm, cap.x)
	var km := _material(GLOW_SMOKE_SHADER if smoke_glow else PUFF_SHADER % "blend_mix")
	_smoke_mat = km
	if not smoke_glow:
		_puff_mats.append(km)
	km.set_shader_parameter("rise", 1.6)
	km.set_shader_parameter("dot_tex", dot)
	_smoke_mm = _pool(quad, km, cap.y)
	# (fog-free flashes are HDR-bright too: x2.5, through the tonemapper and the haze at 2-8 km)
	var fm := _material(FLASH_FF_SHADER if flash_fog_free else PUFF_SHADER % "blend_add", CUT_ADD)
	fm.set_shader_parameter("dot_tex", dot)
	if not flash_fog_free:
		fm.set_shader_parameter("fire", 1.0)
		_puff_mats.append(fm)
	if _puff_tex == null:
		_puff_tex = load("res://assets/fx/smoke_atlas.png")
	for m in _puff_mats:
		m.set_shader_parameter("puff_tex", _puff_tex)
		_puff_shaders.append([m.shader, _shader_of(soft_code(m.shader.code))])
	if flash_fog_free:
		# (the carpet) The fires and fireballs always drawn after the smoke, so the far rows' fires glow through the
		# near rows' smoke as the Developer passed in v5. The three pools share one box (the same depth), so their
		# order was the renderer's unstable sort's: with more such boxes in the scene (the --carpet-ab bench) the
		# smoke came last and buried the far fires.
		fm.render_priority = 1
		sm.render_priority = 1
	_flash_mm = _pool(quad, fm, cap.z)


## (smoke_glow) the blasts' light on the smoke now: where (xyz), how far (m), how bright (0..~2).
func set_glow(at: Vector3, radius: float, energy: float) -> void:
	if _smoke_mat != null:
		_smoke_mat.set_shader_parameter("glow_at", Vector4(at.x, at.y, at.z, radius))
		_smoke_mat.set_shader_parameter("glow_e", energy)


## The pools' shaders, shared by every DefenceFx (by their code; nothing changes one): one of its own compiled the same five
## again, 45 ms on the main thread as it was made and 31 more on its first frame (docs/perf_audit.md 2026-12-11).
static var _shaders := {}


static func _shader_of(code: String) -> Shader:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	return _shaders[code]


func _material(code: String, cut := CUT) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader_of(code.replace("//CUT", ("if (ALPHA < %.4f) { discard; }" % cut) if fitted else ""))
	_mats.append(m)
	return m


static var _sort_seq := 0


func _pool(mesh: Mesh, mat: Material, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_custom_data(i, Color(-1000.0, 0.0, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 8000, 80000))
	# (every DefenceFx shares this box, so to the renderer every pool in the scene is at the same depth and their order was its
	# unstable sort's: overlapping effects from two of them swapped over frame to frame, smoke flickering in front of and behind
	# (the Developer 2026-12-01 "and smoke flickers too"). A fixed order: each pool its own small offset, in the order made.)
	_sort_seq += 1
	mi.sorting_offset = float(_sort_seq) * 0.01
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm


func _process(dt: float) -> void:
	now += dt
	for m in _mats:
		m.set_shader_parameter("t_now", now)
	if int(rich()) != _rich_now:
		_rich_now = int(rich())
		for j in _puff_mats.size():
			_puff_mats[j].set_shader_parameter("rich", float(_rich_now))
			_puff_mats[j].shader = _puff_shaders[j][_rich_now]


## A round from `from` toward `to` at `speed` m/s (a streak `len` long), starting `delay` s
## from now. Returns its flight time.
func tracer(from: Vector3, to: Vector3, speed: float, len: float, col: Color, delay := 0.0) -> float:
	var d := to - from
	var life := d.length() / speed
	_streak(from, d / maxf(life, 0.001), 0.0, life, len, col, delay)
	return life


## A body in ballistic flight (velocity vel, gravity g down), drawn as a streak for `life` s.
func arc(from: Vector3, vel: Vector3, g: float, life: float, len: float, col: Color, delay := 0.0) -> void:
	_streak(from, vel, g, life, len, col, delay)


func _streak(from: Vector3, vel: Vector3, g: float, life: float, len: float, col: Color, delay: float) -> void:
	var i := _si
	_si = (_si + 1) % cap.x
	_streak_mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3.UP, Vector3.BACK), from))
	_streak_mm.set_instance_custom_data(i, Color(now + delay, life, len, g))
	_streak_mm.set_instance_color(i, col)


## Smoke / dust: grows from s0 to s1 over `life` s, rising (the smoke material's rise).
func smoke(at: Vector3, s0: float, s1: float, life: float, col: Color, delay := 0.0) -> void:
	var i := _ki
	_ki = (_ki + 1) % cap.y
	_smoke_mm.set_instance_transform(i, Transform3D(Basis(), at))
	_smoke_mm.set_instance_custom_data(i, Color(now + delay, life, s0, s1))
	_smoke_mm.set_instance_color(i, col)


## (PARTICLES FULL) A fireball's billow: an opaque puff in the smoke pool, white-hot in its core and cooling to black smoke
## over its life (PUFF_SHADER's rich smoke, flagged by a negative size at death); heat 0..1. Below FULL, or on the carpet's
## glowing smoke, an orange flash instead.
func fireball(at: Vector3, s0: float, s1: float, life: float, heat: float, delay := 0.0) -> void:
	if smoke_glow or not rich():
		flash(at, s0, s1, life * 0.5, Color(1.0, 0.45, 0.15, 0.6), delay)
		return
	var i := _ki
	_ki = (_ki + 1) % cap.y
	_smoke_mm.set_instance_transform(i, Transform3D(Basis(), at))
	_smoke_mm.set_instance_custom_data(i, Color(now + delay, life, s0, -maxf(s1, 0.01)))
	_smoke_mm.set_instance_color(i, Color(clampf(heat, 0.0, 1.0), 0.0, 0.0, 0.95))


## A bright additive flash (muzzle blast, fire, the heart of an explosion).
func flash(at: Vector3, s0: float, s1: float, life: float, col: Color, delay := 0.0) -> void:
	var i := _fi
	_fi = (_fi + 1) % cap.z
	_flash_mm.set_instance_transform(i, Transform3D(Basis(), at))
	_flash_mm.set_instance_custom_data(i, Color(now + delay, life, s0, s1))
	_flash_mm.set_instance_color(i, col)


## An explosion of `size` (m, roughly the blast radius) at `at`, `delay` s from now.
func explosion(at: Vector3, size: float, delay := 0.0) -> void:
	flash(at + Vector3(0, size * 0.25, 0), size * 0.8, size * 1.6, 0.22, Color(1.0, 0.75, 0.4, 1.0), delay)
	flash(at + Vector3(0, size * 0.15, 0), size * 0.5, size * 1.0, 0.45, Color(1.0, 0.45, 0.15, 0.8), delay)
	for k in 3:
		var o := Vector3(randf_range(-0.4, 0.4), randf_range(0.2, 0.7), randf_range(-0.4, 0.4)) * size
		smoke(at + o, size * 0.6, size * randf_range(1.6, 2.4), randf_range(2.5, 4.0), Color(0.22, 0.2, 0.18, 0.7), delay + 0.05)
	smoke(at + Vector3(0, size * 0.1, 0), size * 0.9, size * 2.2, 1.6, Color(0.5, 0.43, 0.33, 0.6), delay)  # thrown dust
	if rich():
		# (PARTICLES FULL) a body to the fireball (opaque HDR billows, not only additive light that washes out by day) and
		# the black smoke of the burnt charge boiling up out of it
		smoke(at + Vector3(0, size * 0.9, 0), size * 0.7, size * 1.9, randf_range(4.0, 6.0), Color(0.08, 0.075, 0.07, 0.85), delay + 0.2)
		for k in 2:  # (after the smoke: one pool draws in the order written)
			fireball(at + Vector3(randf_range(-0.2, 0.2) * size, size * (0.3 + 0.35 * k), randf_range(-0.2, 0.2) * size), size * 0.7, size * 1.2,
				1.0 + 0.2 * k, 1.0 - 0.25 * k, delay + 0.02 + 0.05 * k)
