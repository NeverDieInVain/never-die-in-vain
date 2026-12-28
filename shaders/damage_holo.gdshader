shader_type spatial;
// The damage hologram's solid parts (damage_holo.gdshaderinc).
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;
#include "res://shaders/damage_holo.gdshaderinc"

void fragment() {
	ALBEDO = holo(NORMAL, VIEW, VERTEX, INV_VIEW_MATRIX, FRAGCOORD, TIME).rgb;
}
