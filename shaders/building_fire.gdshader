shader_type spatial;
// A BUILDING ON FIRE (EvacPressure's wreck fires, THE SEAWALL's city; the Developer 2026-11-28: "you can have a building on fire but it needs a
// proper fire graphic (low performance cost)"): flame tongues on three crossed upright quads each (no billboarding: right from any side, added on), every fire in one MultiMesh (one draw).
// Procedural, no texture: a teardrop of flame licked up by two octaves of scrolling value noise, white-yellow at its root to dull red at
// its tips, added on. INSTANCE_CUSTOM: r a seed, g how fiercely it burns (0 out .. 1), b its flicker rate.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

varying float seed;
varying float burn;
varying float rate;

void vertex() {
	seed = INSTANCE_CUSTOM.r * 61.0;
	burn = INSTANCE_CUSTOM.g;
	rate = 0.8 + INSTANCE_CUSTOM.b;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float y = 1.0 - UV.y;  // 0 at the root, 1 at the tip
	float t = TIME * rate;
	float n = vnoise(vec2(UV.x * 4.0 + seed, y * 3.0 - t * 2.2)) * 0.65 + vnoise(vec2(UV.x * 9.0 - seed, y * 7.0 - t * 4.1)) * 0.35;
	float x = UV.x - 0.5 + (n - 0.5) * 0.35 * y;  // licked sideways, more the higher
	float w = mix(0.42, 0.04, pow(y, 0.8));
	float body = 1.0 - smoothstep(0.55, 1.0, abs(x) / w + (n - 0.5) * 0.6);
	float top = 1.0 - smoothstep(0.45 + 0.35 * n, 0.95, y);
	float root = smoothstep(0.0, 0.07, y);
	float mask = body * top * root;
	float heat = mask * (1.0 - y * 0.9) * (0.6 + 0.5 * n);
	vec3 col = mix(vec3(0.55, 0.06, 0.01), vec3(1.0, 0.42, 0.05), smoothstep(0.15, 0.55, heat));
	col = mix(col, vec3(1.0, 0.78, 0.38), smoothstep(0.72, 1.0, heat));
	float k = mask * burn * 0.8;
	ALBEDO = col * 0.7;  // (added on, and the flames overlap: kept under the glow's threshold, or it blooms to a white blob)
	ALPHA = k;
}
