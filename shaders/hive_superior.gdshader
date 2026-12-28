shader_type spatial;

// THE HIVE SUPERIOR's skin (tools/blender/hive_superior.py; the Developer's frame, art-inbox/tunnels/superior_reference.webp): a diamond lattice
// over the whole egg, pale and lit from within at its foot, going to near black at its crown. UV: x round it, y up it.
uniform float cells_round = 58.0;
uniform float cells_up = 40.0;
uniform vec3 pale : source_color = vec3(0.72, 0.88, 0.88);
uniform vec3 dark : source_color = vec3(0.035, 0.05, 0.055);
uniform vec3 glow : source_color = vec3(0.3, 0.85, 0.82);
uniform float pulse = 0.0;  // (hive_stinger.gd: as it strikes)

float lattice(vec2 uv) {
	// two sets of diagonal lines round the egg: distance from the nearest line, 0 on it, 1 at a scale's middle
	vec2 d = vec2(uv.x * cells_round + uv.y * cells_up, uv.x * cells_round - uv.y * cells_up);
	vec2 f = abs(fract(d) - 0.5) * 2.0;
	return min(1.0 - f.x, 1.0 - f.y) * 2.0;
}

void fragment() {
	float l = lattice(UV);
	float line = 1.0 - smoothstep(0.0, 0.16, l);
	float up = clamp(1.0 - UV.y, 0.0, 1.0);  // (the glTF's v runs down)
	float lit = 1.0 - smoothstep(0.18, 0.86, up);
	// (a patchy dark, as in the frame: it comes down unevenly over the scales)
	lit *= 0.8 + 0.2 * sin(UV.x * 37.0 + sin(UV.y * 19.0) * 3.0);
	// (each scale its own: a shade apart from its neighbours, its middle domed and paler, so it's not a tiled wall)
	vec2 cell = floor(vec2(UV.x * cells_round + UV.y * cells_up, UV.x * cells_round - UV.y * cells_up));
	float rnd = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float dome = smoothstep(0.1, 1.0, l);
	vec3 scale_col = mix(dark, pale, lit) * (0.68 + 0.5 * rnd) * (0.72 + 0.4 * dome);
	ALBEDO = mix(scale_col, scale_col * 0.22, line);
	ROUGHNESS = 0.5 - 0.15 * dome;
	SPECULAR = 0.35;
	EMISSION = glow * (lit * lit * 2.4 + 0.05) * (0.3 + 0.7 * dome) * (0.6 + 0.5 * rnd) * (0.6 + pulse);
}
