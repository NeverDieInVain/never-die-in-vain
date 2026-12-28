shader_type sky;

// THE SIMULATOR DECK's sky (scripts/sim_deck.gd): a black dome with the same amber grid as the ground,
// lines of bearing every 10 degrees and of elevation every 10 degrees, dimmer than the floor's, and a
// faint glow along the horizon. The bearing lines fade toward the zenith, where they'd bunch up.

uniform vec3 line_col : source_color = vec3(1.0, 0.68, 0.14);
uniform vec3 base_col : source_color = vec3(0.012, 0.013, 0.018);
uniform float grid_k = 0.07;  // (the grid's strength)
uniform float glow_k = 0.14;  // (the horizon glow's)
uniform float plain = 0.0;  // 1: the terrain model's sky: a smooth pale gradient, no grid, no sun, no clouds
uniform vec3 top_col : source_color = vec3(0.16, 0.24, 0.38);
uniform vec3 hor_col : source_color = vec3(0.5, 0.55, 0.6);
uniform float plain_grid = 0.0;  // (the terrain model's sky: how strong its own grid is, 0 none; the Developer 2026-12-11,
// the sky "more visibly sim")

float lines(float v, float w) {
	float fw = clamp(fwidth(v), 1.0e-4, 0.08);
	float g = abs(fract(v + 0.5) - 0.5);
	float we = max(w, fw);
	return (1.0 - smoothstep(we * 0.5, we * 0.5 + fw, g)) * (w / we);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float el = asin(clamp(d.y, -1.0, 1.0)) * 57.2958;  // degrees
	float az = atan(d.x, d.z) * 57.2958;
	float up = clamp(d.y, 0.0, 1.0);
	float e_l = lines(el / 10.0, 0.018);
	float a_l = lines(az / 10.0, 0.018) * (1.0 - smoothstep(0.55, 0.9, up));
	float k = max(e_l, a_l) * grid_k * step(0.0, d.y);
	vec3 col = base_col + line_col * glow_k * exp(-abs(el) * 0.6);  // (the horizon glow)
	COLOR = mix(col, line_col * 0.7, k);
	if (plain > 0.5) {
		COLOR = mix(hor_col, top_col, pow(up, 0.55));
		if (plain_grid > 0.0) {
			// the dome's grid: elevation every 10 degrees, bearing every 15, pale lines strongest low down and fading
			// toward the top (the bearings would bunch up there), and a bright band along the horizon
			float pe = lines(el / 10.0, 0.012);
			float pa = lines(az / 15.0, 0.012) * (1.0 - smoothstep(0.45, 0.85, up));
			float pk = max(pe, pa) * plain_grid * (1.0 - 0.6 * up) * step(0.0, d.y);
			COLOR = mix(COLOR, vec3(0.9, 0.97, 1.0), pk);
			COLOR += vec3(0.5, 0.7, 0.8) * plain_grid * 0.5 * exp(-abs(el) * 1.2);
		}
	}
}
