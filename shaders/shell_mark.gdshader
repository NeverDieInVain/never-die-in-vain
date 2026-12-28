shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
// Where a shell of the ARTILLERY's will land (scripts/big_artillery.gd): a wall of light round the spot and a post in the middle of
// it, so it's seen from a cockpit as from above. UV.y 0 at the ground, 1 at the top. It beats faster as the shell comes down.

instance uniform float left : instance_index(0) = 5.0;  // s till it lands
instance uniform vec4 tint : source_color, instance_index(1) = vec4(1.0, 0.16, 0.08, 1.0);

void fragment() {
	float beat = 0.5 + 0.5 * cos(6.283 * 5.0 * log(1.0 + left));
	float base = smoothstep(0.0, 0.02, UV.y) * (1.0 - smoothstep(0.06, 0.2, UV.y));  // (a hard line at the foot)
	ALBEDO = tint.rgb * (1.0 + 0.5 * beat);
	ALPHA = clamp((1.0 - UV.y) * (1.0 - UV.y) * (0.35 + 0.3 * beat) + base * 0.55, 0.0, 1.0) * tint.a;
}
