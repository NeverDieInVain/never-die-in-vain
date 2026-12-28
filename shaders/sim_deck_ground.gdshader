shader_type spatial;
render_mode unshaded, cull_back;

// THE SIMULATOR DECK's ground (scripts/sim_deck.gd): Kurenai's simulator runs drawn as a holodeck, so
// nobody mistakes them for a real sortie. The same ground (the same heights, the same clipmap rings:
// this replaces terrain.gdshader's paint on each ring, its vertex stage copied), painted near-black
// with an amber grid fixed in the world: major lines every 100 m, minor every 20 m, fading out where
// they'd shimmer. The slopes keep a little of the sun so the hills still read. The scene's fog (near
// black on the sim) takes the far grid away.

#include "res://shaders/height.gdshaderinc"

uniform float ring_s = 4.0;
uniform float ring_half = 192.0;
uniform float morph_on = 0.0;
uniform float level_drop = 0.0;
uniform float normal_step = 4.0;
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 line_col : source_color = vec3(1.0, 0.68, 0.14);
uniform vec3 base_col : source_color = vec3(0.028, 0.03, 0.036);
// THE LOOK (SimDeck.look; --simlook=N previews): 0 holodeck, 1 wireframe, 2 white room, 4 threat colours,
// 5 glitch edge (3, the CRT, is this look 0 under a screen filter)
uniform int look = 0;
uniform vec3 spot = vec3(0.0, 0.0, 600.0);  // (4: the threat's centre x, z and radius; 5: the boundary's)
// (6: the land past edge_r.x metres from the camera gives way to the simulator's grid by edge_r.y, so the far
// hills read as the sim drawing them and not as a cheap game: the Developer 2026-12-11)
uniform vec2 edge_r = vec2(1300.0, 3200.0);

varying vec2 v_wxz;
varying float v_light;
varying float v_h;
varying float v_slope;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (morph_on > 0.5) {
		vec2 dd = abs(wp.xz - INV_VIEW_MATRIX[3].xz);
		float mk = smoothstep(0.6, 0.86, max(dd.x, dd.y) / ring_half);
		VERTEX.xz -= fract(VERTEX.xz / (2.0 * ring_s)) * 2.0 * ring_s * mk;
		wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	v_wxz = wp.xz + origin_xz;
	float h = terrain_height(v_wxz);
	VERTEX.y = h - level_drop;
	v_h = h;
	float e = normal_step;
	vec3 n = normalize(vec3(terrain_height(v_wxz - vec2(e, 0.0)) - terrain_height(v_wxz + vec2(e, 0.0)), 2.0 * e,
		terrain_height(v_wxz - vec2(0.0, e)) - terrain_height(v_wxz + vec2(0.0, e))));
	v_light = 0.55 + 0.6 * max(dot(n, normalize(sun_dir)), 0.0);
	v_slope = 1.0 - n.y;
}

// How much of a grid line (spacing s, width w metres) covers this pixel: anti-aliased, kept at least a
// pixel wide (thinner lines dimmed instead), and faded out once a cell is only a few pixels across.
float grid(vec2 p, float s, float w) {
	vec2 fw = max(fwidth(p), vec2(1.0e-4));
	vec2 g = abs(fract(p / s + 0.5) - 0.5) * s;
	vec2 we = max(vec2(w), fw);
	vec2 l = (1.0 - smoothstep(we * 0.5, we * 0.5 + fw, g)) * (vec2(w) / we);
	float px = max(fw.x, fw.y) / s;
	return max(l.x, l.y) * (1.0 - smoothstep(0.1, 0.4, px));
}

float line1(float v, float s, float w) {
	float fw = max(fwidth(v), 1.0e-4);
	float g = abs(fract(v / s + 0.5) - 0.5) * s;
	float we = max(w, fw);
	return (1.0 - smoothstep(we * 0.5, we * 0.5 + fw, g)) * (w / we) * (1.0 - smoothstep(0.1, 0.4, fw / s));
}

// A grid whose lines stay wpx pixels wide at any distance (the sim's edge: a wireframe's look), each set of lines
// fading out on its own once its cells are only a few pixels apart, so the lines running away from the eye outlast
// the ones across it.
float gridpx(vec2 p, float s, float wpx) {
	vec2 fw = max(fwidth(p), vec2(1.0e-4));
	vec2 g = abs(fract(p / s + 0.5) - 0.5) * s;
	vec2 l = 1.0 - smoothstep(fw * wpx * 0.5, fw * (wpx * 0.5 + 1.0), g);
	l *= 1.0 - smoothstep(vec2(0.08), vec2(0.2), fw / s);
	return max(l.x, l.y);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 col;
	if (look == 7) {
		// the 4 v 4's crude computer-generated world: a dark flat floor and a bright grid
		col = vec3(0.012, 0.03, 0.06);
		col = mix(col, vec3(0.05, 0.3, 0.45), grid(v_wxz, 25.0, 0.5) * 0.7);
		col = mix(col, vec3(0.1, 0.75, 0.95), grid(v_wxz, 150.0, 1.4));
		// the boot: the grid spreads out from the machine (spot: x, z, radius)
		float r = length(v_wxz - spot.xy);
		col *= 1.0 - smoothstep(spot.z - 30.0, spot.z, r);
		col += vec3(0.2, 0.9, 1.0) * (1.0 - smoothstep(0.0, 26.0, abs(r - spot.z))) * step(spot.z, 3900.0);
	} else if (look == 6) {
		// the terrain model: plain matte land (lowland sage, upland tan, steep grey), soft shading, broad fields of
		// slightly different tone and a fine grain (so the ground reads, and runs past, flying low: the Developer
		// 2026-12-11, "whats this terrain"), faint contour lines every 10 m (darker every 50 m), a faint 500 m survey grid
		// (v_light and v_slope held to their range: carried past it across the clipmap's sliver triangles, they made the
		// colour negative, pow of that a NaN, and the bloom blew the one pixel up into a white flash the size of a moon:
		// "flashing white lights")
		float light = clamp(v_light, 0.4, 1.2);
		float steep = clamp(v_slope, 0.0, 0.8);
		vec3 low = vec3(0.36, 0.43, 0.31);
		vec3 high = vec3(0.52, 0.49, 0.4);
		col = mix(low, high, smoothstep(40.0, 220.0, v_h));
		float field = vnoise(v_wxz / 210.0) * 0.65 + vnoise(v_wxz / 70.0 + 31.0) * 0.35;
		col = mix(col, col * vec3(1.16, 1.1, 0.94), smoothstep(0.42, 0.62, field));
		col *= 0.93 + 0.14 * vnoise(v_wxz / 420.0 + 9.0);
		float px = max(fwidth(v_wxz.x), fwidth(v_wxz.y));
		col *= 1.0 + 0.16 * (vnoise(v_wxz / 7.0) - 0.5) * (1.0 - smoothstep(0.6, 3.0, px)) + 0.12 * (vnoise(v_wxz / 1.7) - 0.5) * (1.0 - smoothstep(0.15, 0.8, px));
		col = mix(col, vec3(0.4, 0.4, 0.41), smoothstep(0.12, 0.3, steep));
		col *= 0.4 + 0.6 * light;
		// (a contour's width is along the ground, 1 m, so on the level it's a line and not the whole flat at that height;
		// gone where the ground's as good as level)
		float ny = 1.0 - steep;
		float rise = sqrt(max(1.0 - ny * ny, 0.0)) / ny;
		float on_slope = smoothstep(0.015, 0.06, rise);
		float c10 = line1(v_h, 10.0, rise) * on_slope;
		float c50 = line1(v_h, 50.0, 2.0 * rise) * on_slope;
		col *= 1.0 - 0.22 * c10 - 0.3 * c50;
		col = mix(col, vec3(0.92, 0.94, 0.96), grid(v_wxz, 500.0, 1.6) * 0.2);
		col = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));  // (picked in display terms, as terrain.gdshader's palette)
		// THE EDGE: further off the land goes dark slate and a grid glows on it (100 m and 500 m lines a pixel or two wide
		// whatever the distance, brighter than the haze), so the horizon is plainly the
		// simulator's
		vec2 cam = INV_VIEW_MATRIX[3].xz + origin_xz;
		float edge = smoothstep(edge_r.x, edge_r.y, length(v_wxz - cam));
		if (edge > 0.0) {
			vec3 ec = vec3(0.022, 0.03, 0.045) * (0.6 + 0.5 * light);
			float gl = max(gridpx(v_wxz, 100.0, 1.0) * 0.45, gridpx(v_wxz, 500.0, 1.8));
			col = mix(col, ec, edge) + vec3(0.3, 0.72, 1.0) * gl * edge * 1.4;
		}
	} else if (look == 1) {
		// wireframe: a triangle mesh's edges (x, z and one diagonal), green phosphor
		float tri = max(grid(v_wxz, 40.0, 0.7), line1((v_wxz.x + v_wxz.y) * 0.7071, 40.0 * 0.7071, 0.7));
		col = vec3(0.01, 0.02, 0.015) * v_light;
		col = mix(col, vec3(0.25, 1.0, 0.45), tri);
	} else if (look == 2) {
		float major = grid(v_wxz, 100.0, 0.9);
		float minor = grid(v_wxz, 20.0, 0.5);
		col = vec3(0.74, 0.76, 0.8) * (0.55 + 0.45 * v_light);
		col = mix(col, vec3(0.45, 0.58, 0.85), minor * 0.6);
		col = mix(col, vec3(0.15, 0.32, 0.75), major);
	} else {
		float major = grid(v_wxz, 100.0, 1.1);
		float minor = grid(v_wxz, 20.0, 0.6);
		vec3 lc = line_col;
		if (look == 4) {
			float danger = 1.0 - smoothstep(spot.z * 0.4, spot.z, length(v_wxz - spot.xy));
			lc = mix(line_col, vec3(1.0, 0.08, 0.05), danger);
		}
		col = base_col * v_light;
		col = mix(col, lc * 0.3, minor);
		col = mix(col, lc * 1.15, major);
		if (look == 5) {
			// past the boundary the floor breaks up into flickering pixel blocks
			float out_k = smoothstep(spot.z, spot.z + 500.0, length(v_wxz - spot.xy));
			vec2 cell = floor(v_wxz / 9.0);
			float h = hash(cell + floor(TIME * 6.0));
			float block = step(1.0 - out_k * 0.45, h);
			vec3 bc = h > 0.97 ? vec3(0.2, 0.9, 1.0) : (h > 0.94 ? vec3(1.0, 0.2, 0.8) : line_col * (0.15 + 0.6 * hash(cell)));
			col = mix(col * (1.0 - out_k * 0.8), bc, block);
			// the boundary itself: a bright band
			float edge = 1.0 - smoothstep(0.0, 6.0 + fwidth(length(v_wxz - spot.xy)), abs(length(v_wxz - spot.xy) - spot.z));
			col = mix(col, vec3(1.0, 0.85, 0.4) * 1.6, edge);
		}
	}
	ALBEDO = any(isnan(col)) ? vec3(0.1) : col;
}
