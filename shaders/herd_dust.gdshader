// A BETA herd's dust (Swarm: one MultiMesh a formation, the instance scale x its width, y its height, both metres).
// The Developer 2026-11-15: the old cloud was a big opaque brown blob over every herd; now a thin, pale, ground-hugging
// haze and kicked-up trails, mostly see-through, the herd always readable through it.
//   - turned about the vertical only (cylindrical billboard): from altitude the low bands foreshorten flat onto the
//     ground instead of standing up as a disc over the herd, and thin further by the look-down angle
//   - densest at the ground (soft where it meets it: the depth buffer), gone by its top; ragged by the smoke atlas's
//     noise (its b channel), drifting slowly
//   - fades away in among it (no screen-filling haze in a fight) and thins with distance (far herds never build a block)
//   - unshaded, but dimmed by the BETA's sun (the global beta_sun's strength): no glowing beige at night
// All on the GPU: the CPU only moves the instances when the formation moves (Swarm._dust_follow), as before.
shader_type spatial;
render_mode unshaded, skip_vertex_transform, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)

global uniform vec4 beta_sun;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.74, 0.67, 0.54, 0.4);
uniform vec3 light = vec3(1.0);  // (BombardScene: the naval light's spray tint)
uniform float near_m = 80.0;  // fully gone this close
uniform float near_full_m = 320.0;
uniform float far_m = 1800.0;  // thinning from here...
uniform float far_full_m = 6500.0;  // ...to far_k by here
uniform float far_k = 0.3;

varying float v_h;
varying float v_fade;
varying vec3 v_seed;
varying float v_asp;

void vertex() {
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to = cam - o;
	vec2 d2 = to.xz;
	float dl = max(length(d2), 0.01);
	vec3 right = vec3(d2.y, 0.0, -d2.x) / dl;
	vec3 wv = o + right * (VERTEX.x * w) + vec3(0.0, VERTEX.y * h, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(wv, 1.0)).xyz;  // (skip_vertex_transform: view space)
	NORMAL = vec3(0.0, 0.0, 1.0);
	float dist = length(to);
	float pitch = clamp(to.y / max(dist, 0.01), 0.0, 1.0);  // (sin of the look-down angle)
	v_fade = smoothstep(near_m, near_full_m, dist)
		* mix(1.0, far_k, smoothstep(far_m, far_full_m, dist))
		* (1.0 - 0.5 * smoothstep(0.2, 0.8, pitch));
	v_h = h;
	v_asp = w / max(h, 1.0);
	float s = float(INSTANCE_ID);
	v_seed = fract(vec3(s * 0.6180339, s * 0.3247179, s * 0.7548776) + 0.13);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;  // 0 the bottom edge, 1 the top
	// The shape: soft sides, densest low, nothing by the top
	float shape = (1.0 - smoothstep(0.35, 1.0, abs(x))) * (1.0 - smoothstep(0.2, 1.0, y));
	// Ragged and drifting: the atlas's noise, stretched along the band (a wide band shows more of it)
	vec2 nuv = vec2(UV.x * clamp(v_asp * 0.3, 0.8, 3.0) + TIME * 0.006 * (v_seed.z - 0.5), UV.y * 0.45) + v_seed.xy;
	float n = texture(noise_tex, nuv).b;
	float a = clamp(shape * (0.1 + 1.6 * n) - 0.15, 0.0, 1.0);
	// Soft where it meets the ground (and any BETA standing in it)
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((-v.z / v.w + VERTEX.z) / max(v_h * 0.8, 4.0), 0.0, 1.0);
	ALBEDO = tint.rgb * light * clamp(0.3 + 0.75 * beta_sun.w, 0.25, 1.05) * (0.94 + 0.12 * n) * (1.0 - wx_ground.z);
	ALPHA = a * tint.a * v_fade * soft;
}
