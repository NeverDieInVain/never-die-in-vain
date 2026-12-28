shader_type canvas_item;
// The briefing screen's tactical map (scripts/briefing.gd): the zone's real heightmap as a
// top-down 1998 plotter display. Hillshade in dark teal, contour lines (major every 5th),
// water from the zone map, forest as a dither, the road, and a km grid. One quad, a handful of
// texture reads per pixel: the heights are the zone's baked texture, nothing is computed per
// frame on the CPU. Pixels are drawn in 2x2 blocks for the PS1 look.

uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D zone_map : filter_linear, repeat_disable;
uniform bool has_zone = false;
uniform vec2 centre = vec2(0.0);   // world x, z at the map's centre
uniform float span = 10000.0;      // metres across the map's width
uniform vec2 px_size = vec2(840.0, 500.0);  // the map rect in pixels (for the 2x2 blocks)
uniform vec2 h_range = vec2(0.0, 400.0);
uniform vec4 road_k = vec4(900.0, 5200.0, 400.0, 2100.0);
uniform vec2 road_k2 = vec2(1.3, 0.0);
uniform float world_size = 32000.0;
uniform float grid_m = 1000.0;
uniform float contour_m = 20.0;
uniform float boot = 1.0;          // 0..1: the display powering up (rows sweep in)

float h_at(vec2 w) {
	return texture(heights, (w + world_size * 0.5) / world_size).r;
}

void fragment() {
	vec2 pix = floor(UV * px_size / 2.0) * 2.0 + 1.0;
	vec2 uv = pix / px_size;
	vec2 w = centre + (uv - 0.5) * vec2(span, span * px_size.y / px_size.x);
	float m_per_px = span / px_size.x;
	float e = max(m_per_px * 2.0, 20.0);
	float h = h_at(w);
	float hx = h_at(w + vec2(e, 0.0)) - h_at(w - vec2(e, 0.0));
	float hz = h_at(w + vec2(0.0, e)) - h_at(w - vec2(0.0, e));
	vec3 n = normalize(vec3(-hx, 2.0 * e, -hz));
	float shade = clamp(dot(n, normalize(vec3(-0.6, 0.9, -0.5))), 0.0, 1.0);
	float t = clamp((h - h_range.x) / max(h_range.y - h_range.x, 1.0), 0.0, 1.0);
	vec3 col = mix(vec3(0.025, 0.08, 0.1), vec3(0.11, 0.3, 0.32), sqrt(t));
	col *= 0.4 + 1.1 * shade;
	if (has_zone) {
		vec4 z = texture(zone_map, (w + world_size * 0.5) / world_size);
		// forest: a sparse dither of darker cells; farmland: faint amber rows
		float dith = mod(pix.x + pix.y, 8.0) < 2.0 ? 1.0 : 0.0;
		col = mix(col, col * 0.78, z.a * dith);
		col += vec3(0.05, 0.035, 0.0) * z.g * (mod(pix.y, 6.0) < 2.0 ? 1.0 : 0.3);
		col = mix(col, vec3(0.05, 0.3, 0.42), smoothstep(0.3, 0.6, z.b));
	}
	// contours: lines where h crosses a multiple of contour_m
	float c = h / contour_m;
	float fw = max(abs(hz) / e * m_per_px / contour_m, 0.0001);  // (the change a block down; it was fwidth(), which is 0 inside a block once the board is drawn finer than 1:1)
	float line = 1.0 - smoothstep(0.0, fw * 1.2, abs(fract(c + 0.5) - 0.5));
	bool major = mod(floor(c + 0.5), 5.0) < 0.5;
	col += vec3(0.15, 0.5, 0.58) * line * (major ? 0.7 : 0.3);
	// the road
	float rx = road_k.x * sin(w.y / road_k.y) + road_k.z * sin(w.y / road_k.w + road_k2.x) + road_k2.y;
	float rd = abs(w.x - rx) / m_per_px;
	col = mix(col, vec3(0.75, 0.6, 0.35), (1.0 - smoothstep(0.6, 1.6, rd)) * 0.55);
	// km grid
	vec2 g = abs(fract(w / grid_m + 0.5) - 0.5) * grid_m / m_per_px;
	float gl = 1.0 - smoothstep(0.4, 1.2, min(g.x, g.y));
	col += vec3(0.1, 0.25, 0.32) * gl * 0.35;
	// boot sweep
	float on = step(uv.y, boot * 1.1 - 0.05);
	col *= on;
	col += vec3(0.3, 0.8, 1.0) * (1.0 - smoothstep(0.0, 0.015, abs(uv.y - (boot * 1.1 - 0.05)))) * step(boot, 0.99) * 0.6;
	COLOR = vec4(col, 1.0);
}
