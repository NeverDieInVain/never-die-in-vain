shader_type spatial;
// The damage hologram's lost parts (damage_holo.gdshaderinc): where it was, its edges alone, faint.
render_mode unshaded, cull_back, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/damage_holo.gdshaderinc"

void fragment() {
	vec4 h = holo(NORMAL, VIEW, VERTEX, INV_VIEW_MATRIX, FRAGCOORD, TIME);
	ALBEDO = h.rgb;
	ALPHA = clamp(0.03 + h.a * 0.85, 0.0, 1.0) * (0.5 + 0.45 * flash) * holo_stutter(TIME);
}
