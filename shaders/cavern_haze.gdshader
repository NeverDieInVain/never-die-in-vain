shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// THE DRIFT'S CAVERN's ground haze (scripts/drift_cavern.gd): broad sheets a few metres over the floor, the dust the BETA's
// digging left hanging in the still air. Patchy (noise in the sheet's own space: no swimming with the floating origin),
// faded at the sheet's edges, where it meets rock or a body (soft depth), and right round the camera (no sheet edge seen
// flying through it). Unshaded and dark: the cavern's dim, not a glow.
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec3 col : source_color = vec3(0.26, 0.27, 0.29);
uniform float alpha = 0.3;
uniform float soft = 8.0;

varying vec3 lv;

void vertex() {
	lv = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 q = lv.xz / 55.0 + vec2(TIME * 0.004, TIME * 0.0025);
	float n = vnoise(q) * 0.6 + vnoise(q * 2.7 + 9.1) * 0.4;
	n = smoothstep(0.3, 0.8, n);
	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x) * smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene = -v.z / v.w;
	float fade = clamp((scene + VERTEX.z) / soft, 0.0, 1.0);
	float cam = smoothstep(6.0, 45.0, length(VERTEX));
	ALBEDO = col;
	ALPHA = alpha * n * edge * fade * cam;
}
