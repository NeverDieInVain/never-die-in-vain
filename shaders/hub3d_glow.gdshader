// A prop's glow decal in a 3D lobby room (scripts/hub3d_room.gd, tools/hub3d/shadows.py "glows"): a quad 3 mm over
// the floor under the light a prop throws there in the painting (a candle's reflection, a lantern's pool), ADDING that
// light to what is drawn under it. Its texture is the painting less the bare floor, in linear light, stored
// sRGB-encoded (source_color: the sampler decodes it). The shell under it is the bare floor, so with the prop in place
// floor + glow = the painting; the glow is parented to the prop and moves with it.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D g_tex : source_color, filter_nearest, repeat_disable;

void fragment() {
	ALBEDO = texture(g_tex, UV).rgb;
}
