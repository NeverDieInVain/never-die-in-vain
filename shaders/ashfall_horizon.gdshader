shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform, depth_draw_opaque;

// ASHFALL beyond the playable city. One opaque mesh, no textures or alpha sorting.
// COLOR = belt, concrete value, depth variation. UV = corner distance, elevation.
uniform float radius = 20000.0;
uniform vec3 haze_col : source_color = vec3(0.6, 0.61, 0.63);
uniform vec3 light_tint = vec3(1.0);
uniform float fog_density = 0.00007;
uniform float haze_k = 1.0;

varying flat vec3 concrete;
varying flat vec3 dust;

void vertex() {
	float belt = COLOR.r;
	float dist = radius * mix(0.62, 0.95, belt);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// The sky's distant fire columns are anchored at the optical horizon.
	// Keep the outer belt under them in high flight. The nearer belt drops
	// farther with altitude to reveal more of the second row.
	float base_y = max(72.0, cam.y - dist * mix(0.020, 0.003, belt));
	vec3 world = vec3(cam.x, base_y, cam.z) + VERTEX * dist;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	// Reversed Z. The real blocks, ground and hive always win, even on long views.
	POSITION.z = POSITION.w * (1.15e-7 - belt * 4.0e-8 + COLOR.b * 2.0e-8);
	float air = clamp((fog_density - 0.000075) * 1650.0, 0.0, 0.8);
	float visibility = (1.0 - air) / max(haze_k, 1.0);
	dust = haze_col * vec3(0.94, 0.96, 1.0);
	vec3 stone = vec3(0.070, 0.076, 0.085) * light_tint * mix(0.66, 1.4, COLOR.g);
	concrete = mix(dust, stone, mix(0.91, 0.55, belt) * visibility);
}

void fragment() {
	float side = smoothstep(-0.045, 0.045, UV.x);
	vec3 block = concrete * (1.0 - side * 0.16 * (1.0 - COLOR.r * 0.48));
	float veil = 1.0 - smoothstep(-0.009, 0.032, UV.y);
	ALBEDO = mix(block, dust * 0.87, veil * 0.82);
}
