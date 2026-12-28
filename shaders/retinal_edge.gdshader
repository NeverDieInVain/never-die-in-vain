shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// THE RETINAL PROJECTION COMING UP / GOING AWAY, its light (scripts/cockpit_lore.gd; the Developer 2026-12-15: "a better fade in /
// fade out for the retinal heads up display ... something sci fi"): a line of light that runs out across the eye-line, then
// parts into two bright edges that sweep up and down as the picture opens behind them (shaders/retinal_world's reveal: the same
// numbers), over the cockpit as it fades. Going away, the same backwards. Drawn only while reveal is between 0 and 1.

uniform float reveal = 1.0;
uniform vec3 edge_col : source_color = vec3(0.45, 0.85, 1.0);

uniform vec2 vr_tan = vec2(0.0); // VR (VrRig): the half angles' tangents the effects are laid out over, the same place for both eyes; 0: the screen's own

void fragment() {
	vec2 suv = SCREEN_UV;
	if (vr_tan.x > 0.0) {
		vec4 vw = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
		vec3 look = vw.xyz / vw.w - EYE_OFFSET;
		suv = 0.5 + vec2(0.5, -0.5) * look.xy / (-look.z * vr_tan);
	}
	vec2 p = suv * 2.0 - 1.0;
	float w = smoothstep(0.0, 0.28, reveal) * 1.05; // the line's half length
	float h = mix(0.003, 1.12, pow(smoothstep(0.16, 1.0, reveal), 1.7)); // the opening's half height
	float across = 1.0 - smoothstep(w - 0.04, w, abs(p.x));
	float settle = 1.0 - smoothstep(0.45, 1.0, reveal);
	float d = (abs(p.y) - h) / (0.005 + 0.022 * settle);
	float life = (1.0 - smoothstep(0.8, 1.0, reveal)) * smoothstep(0.0, 0.06, reveal);
	float edge = across * exp(-d * d) * life;
	float glow = across * exp(-abs(abs(p.y) - h) * 14.0) * 0.22 * life; // the edge's light either side of it
	float tip = exp(-pow((abs(p.x) - w) / 0.03, 2.0)) * exp(-pow(p.y / 0.02, 2.0)) * (1.0 - smoothstep(0.2, 0.34, reveal)) * smoothstep(0.0, 0.04, reveal); // the line's running ends
	ALBEDO = edge_col * (edge * 0.85 + glow) + vec3(1.0) * tip * 0.8;
}
