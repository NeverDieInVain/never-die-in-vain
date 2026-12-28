shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// THE TSF'S OWN BODY (scripts/cockpit_lore.gd _silhouette): the pilot in the seat, a faint flat shape with a slightly
// lighter edge, over the machine and the world.

uniform float k = 1.0; // 0 the feed off (the pilot's drawn solid then), 1 on
uniform vec3 fill_col : source_color = vec3(0.05, 0.08, 0.12);
uniform vec3 edge_col : source_color = vec3(0.55, 0.78, 0.9);
uniform float fill_a = 0.16;
uniform float edge_a = 0.30;

varying vec3 at; // where on the pilot: x across, z back

void vertex() {
	at = VERTEX;
}

void fragment() {
	float e = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = mix(fill_col, edge_col, e);
	// The hips fade out towards the seat: the model's lap is open there (its belly was cut away for the LORE view).
	float lap = max(smoothstep(-0.02, 0.15, -at.z), smoothstep(0.2, 0.26, abs(at.x)));
	ALPHA = mix(fill_a, edge_a, e) * k * lap * smoothstep(0.42, 0.52, length(VERTEX)); // (the cut neck and the chest right under the eye: gone)
}
