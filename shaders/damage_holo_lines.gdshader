shader_type spatial;
// A depth-tested silhouette keeps the front and back of the airframe distinct.
// Transparency is applied once when the finished diagram is drawn onto the HUD.
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
#include "res://shaders/damage_holo.gdshaderinc"

void fragment() {
	vec3 n = normalize(NORMAL);
	float rim = 1.0 - smoothstep(0.12, 0.47, abs(n.z));
	float edge = smoothstep(0.08, 0.55, length(fwidth(n)));
	float face = 0.095 + 0.22 * max(dot(n, normalize(vec3(-0.45, 0.75, 0.48))), 0.0);
	float level = mix(face, 1.12, max(edge, rim));
	ALBEDO = tint * (level + flash * 0.7) * holo_stutter(TIME);
}
