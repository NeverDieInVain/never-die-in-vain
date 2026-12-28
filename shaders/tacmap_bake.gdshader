shader_type canvas_item;
// THE TACTICAL MAP's relief (scripts/tac_map.gd), baked ONCE per zone into a 2048 px texture (a
// SubViewport rendered once, read back, mipmapped): the zone's real heightmap as a hologram's
// shaded relief (hillshade in teal over a height tint), the water, forest and farmland from the
// zone map. The roads, rivers and towns are drawn over it in the same bake (tac_map.gd _bake_vectors);
// the contours, the grid and the hologram's treatment are the display shader's (tacmap.gdshader).

uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D zone_map : filter_linear, repeat_disable;
uniform bool has_zone = false;
uniform vec2 h_range = vec2(0.0, 400.0);
uniform float world_size = 32000.0;
uniform float sea_level = -1000000.0;

float h_at(vec2 uv) {
	return texture(heights, uv).r;
}

void fragment() {
	vec2 uv = UV;
	float e = 1.0 / 1024.0;
	float h = h_at(uv);
	float hx = h_at(uv + vec2(e, 0.0)) - h_at(uv - vec2(e, 0.0));
	float hz = h_at(uv + vec2(0.0, e)) - h_at(uv - vec2(0.0, e));
	float em = e * world_size;  // m between the samples
	vec3 n = normalize(vec3(-hx, 2.0 * em * 0.55, -hz));
	float shade = clamp(dot(n, normalize(vec3(-0.6, 0.85, -0.55))), 0.0, 1.0);
	float t = clamp((h - h_range.x) / max(h_range.y - h_range.x, 1.0), 0.0, 1.0);
	// low ground a deep blue-teal, high ground a paler cyan: a monochrome hologram's relief
	vec3 col = mix(vec3(0.02, 0.07, 0.1), vec3(0.12, 0.33, 0.38), sqrt(t));
	col *= 0.35 + 1.15 * shade;
	if (has_zone) {
		vec4 z = texture(zone_map, uv);
		vec2 pix = floor(FRAGCOORD.xy);
		// forest: darker, a fine stipple; farmland: faint warm rows; water: a clear blue
		float dith = mod(pix.x + pix.y, 4.0) < 1.0 ? 1.0 : 0.0;
		col = mix(col, col * (0.62 + 0.25 * dith), z.a * 0.85);
		col += vec3(0.05, 0.04, 0.0) * z.g * (mod(pix.y, 4.0) < 1.5 ? 1.0 : 0.35);
		col = mix(col, vec3(0.05, 0.28, 0.48), smoothstep(0.3, 0.6, z.b));
	}
	if (h < sea_level) {
		col = mix(vec3(0.02, 0.12, 0.24), vec3(0.04, 0.2, 0.34), clamp((h - sea_level + 60.0) / 60.0, 0.0, 1.0));
	}
	COLOR = vec4(col, 1.0);
}
