// THE SEAWALL's BOX HANGAR: the steam and exhaust left along a lane after a launch (scripts/seawall_hangar.gd: a few GPU
// particles a lane). A soft billboard puff, ragged at its rim, thinning as it ages, lit by the hall (pale, cool).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/seawall_hangar.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.78, 0.82, 0.88);
uniform float alpha = 0.46;

varying float age;
varying float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;  // (0..1 of its life)
	seed = INSTANCE_CUSTOM.z * 37.0 + float(INSTANCE_ID) * 0.37;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(centre + vec3(VERTEX.xy * sc, 0.0), 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float rag = hg_fbm(q * 2.3 + seed) * 0.55;
	float body = smoothstep(1.0, 0.25, r + rag);
	float life = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.45, 1.0, age));
	ALBEDO = tint * (0.8 + 0.2 * hg_noise(q * 3.0 + seed));
	ALPHA = alpha * body * life;
}
