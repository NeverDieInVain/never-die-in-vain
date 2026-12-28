shader_type spatial;
render_mode unshaded, depth_draw_always, shadows_disabled, fog_disabled;
// THE TSF'S OWN BODY (scripts/cockpit_lore.gd _silhouette): the pilot's depth alone, drawn first, so shaders/pilot_ghost
// then draws only the nearest skin.

void fragment() {
	if (length(VERTEX) < 0.47) discard; // (what pilot_ghost fades out right under the eye mustn't hide the lap behind it)
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
