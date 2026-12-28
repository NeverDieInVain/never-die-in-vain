// The hub 3D test's pilot card (tools/hub3d_test.gd): the 2D lounge's chibi sprite (a 2D viewport's texture) on an
// upright quad in the 3D room, blended exactly as the 2D lounge blends it. The 2D canvas mixes a semi-transparent
// pixel (the soft shadow, the outline's edge) with what's under it in sRGB values; the 3D buffer is linear, so a
// plain alpha blend would come out lighter. Here the room behind (the screen texture: the opaque pass, linear) is
// brought back to sRGB, mixed with the sprite there, and written opaque; fully transparent texels are discarded.
// Depth is written, so the room's solids in front of the card hide it and it hides what is behind.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D card_tex : filter_nearest, repeat_disable;  // raw (sRGB-encoded) 2D viewport colours
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;

vec3 to_srgb(vec3 c) {
	return mix(12.92 * c, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec4 t = texture(card_tex, UV);
	if (t.a < 0.5 / 255.0) {
		discard;
	}
	vec3 bg = to_srgb(texture(screen_tex, SCREEN_UV).rgb);
	ALBEDO = to_linear(t.rgb * t.a + bg * (1.0 - t.a));
	ALPHA = 1.0;
}
