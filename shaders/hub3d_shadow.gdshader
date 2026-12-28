// A prop's shadow in the hub 3D test (tools/hub3d_test.gd): a quad 3 mm over the floor / wall under the prop,
// multiplying what's drawn there by k, the painting's own light ratio there (0..2: stored as k * 127 / 255 in its
// texture, raw values; 127 = 1, no effect; above 1 for the few painted highlights a prop casts round itself).
// The shell under it was baked with k divided out (tools/hub3d/shadows.py), so with the prop in place shell x k =
// the painting; moved, the shadow goes with the prop and leaves bare floor behind. (The 3D buffer is HDR: a
// multiplier above 1 survives the blend.)
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D k_tex : filter_nearest, repeat_disable;

void fragment() {
	ALBEDO = texture(k_tex, UV).rgb * (255.0 / 127.0);
}
