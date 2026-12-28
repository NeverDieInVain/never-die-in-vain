shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The simulator's laser ceiling (SimBout): a red grid just over the tallest roof, faint from the streets, bright as you near it.
uniform float near = 0.0;  // 0 far below .. 1 at it
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = abs(fract(w.xz / 75.0 + 0.5) - 0.5) * 75.0;
	float l = smoothstep(1.4, 0.3, min(g.x, g.y));
	float sweep = pow(0.5 + 0.5 * sin(w.x * 0.02 + w.z * 0.013 - TIME * 1.6), 6.0);
	ALBEDO = vec3(1.0, 0.16, 0.08) * (0.6 + 1.2 * near);
	ALPHA = clamp((l * (0.14 + 0.8 * near) + 0.018 + 0.12 * near) * (1.0 + sweep), 0.0, 1.0);
}
