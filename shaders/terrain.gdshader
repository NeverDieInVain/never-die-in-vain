shader_type spatial;
render_mode unshaded, cull_back;
stencil_mode write, compare_always, 0;  // (a hill in front of a trench keeps its marks: trench.gdshader, Gore.TRENCH_REF)

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"
#include "res://shaders/hive_ground.gdshaderinc"
#include "res://shaders/dust_ground.gdshaderinc"  // (THE DUSTBOWL: zone_barren.x 2)
#include "res://shaders/beach_ground.gdshaderinc"

// Smooth macro noise (same 64px tile as ground_tex, but bilinear): drives where materials go.
uniform float city_green = 0.0;  // (a zone's "city_ground": "grass": as terrain_pl.gdshader's)
uniform sampler2D ground_lin : filter_linear_mipmap, repeat_enable;
// 64px pixel-art detail tile, nearest-filtered: R grass blades, G dirt speckle, B rock cracks, A dither.
uniform sampler2D detail_tex : filter_nearest_mipmap, repeat_enable;
// Geomorphing (CDLOD): over the outer part of each ring its odd vertices slide onto the coarser ring's
// grid, so at its edge it is exactly the next ring (no seam, no step) and as the camera moves the
// detail fades in and out smoothly instead of popping when a ring snaps along (TerrainView).
uniform float ring_s = 4.0;  // this ring's vertex spacing (m)
uniform float ring_half = 192.0;  // its half extent (m)
uniform float morph_on = 0.0;  // 0 for the outermost ring (nothing coarser to meet)
uniform float level_drop = 0.0; // coarser rings sit fractionally lower so finer rings win overlaps
uniform float normal_step = 4.0;
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
// Weather (Weather.apply): the light's colour and strength, and how rain-dark the ground is.
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform vec3 sky_col = vec3(0.6, 0.64, 0.68); // what still water reflects
// A zone's map (Terrain.map_texture), bilinear: R flat, G farmland, B water, A forest.
uniform sampler2D zone_lin : filter_linear, repeat_disable;
uniform vec4 runway = vec4(0.0, 0.0, 0.0, -1.0); // x, z0, z1, half width (< 0: none)
uniform vec4 apron = vec4(0.0, 0.0, 0.0, 0.0); // x0, z0, x1, z1
// THE CUT (THE SEAWALL's launch tubes, 2026-11-08): a box of the hill hidden behind the portal's face, where the bores' mouths
// run through it (the ground's 31 m cells can't step there): x, z its mouth line's middle; zw the way in (unit). cut_b: x the
// half width across, y how far in (< 0: none), z / w the heights it spans. Set by TerrainView from the zone's "gallery".
uniform vec4 cut_a = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 cut_b = vec4(0.0, -1.0, 0.0, 0.0);
// A zone with a sea (Terrain.sea_level): sand on the beaches and dunes, wet sand at the water's edge.
uniform float sea_level = -1000000.0;
// The main road is drawn only between these z (a zone's "road_z"; the corridor: all of it).
uniform vec2 road_z = vec2(-1.0e9, 1.0e9);

const float DETAIL_M = 14.0; // world metres per detail tile (64 px -> ~22 cm texels)

varying vec2 v_wxz;
varying float v_light;
varying float v_slope;
varying float v_wy;
varying float v_cavity;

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
	v_wy = h;
	// Normal from four taps (as terrain_normal), reusing them for a curvature term.
	float e = normal_step;
	float hxp = terrain_height(v_wxz + vec2(e, 0.0));
	float hxm = terrain_height(v_wxz - vec2(e, 0.0));
	float hzp = terrain_height(v_wxz + vec2(0.0, e));
	float hzm = terrain_height(v_wxz - vec2(0.0, e));
	vec3 n = normalize(vec3(hxm - hxp, 2.0 * e, hzm - hzp));
	v_slope = 1.0 - n.y;
	// > 0 in hollows and gullies, < 0 on crests (height change over the tap distance).
	v_cavity = clamp((hxp + hxm + hzp + hzm - 4.0 * h) / max(e, 6.0) * 0.6, -1.0, 1.0);
	float sun = max(dot(n, normalize(sun_dir)), 0.0);
	v_light = 0.35 + 0.75 * sun;
	v_light *= 1.0 - 0.22 * max(v_cavity, 0.0) + 0.08 * max(-v_cavity, 0.0); // dark hollows, lit crests
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// The farmland patchwork: blocks of paddies and fields (each block its own slight angle and
// plot size), earth levees between plots, farm tracks between blocks.
vec3 fields(vec2 p, vec4 d, float m2, out float track) {
	const float BLOCK = 430.0;
	vec2 bc = floor(p / BLOCK);
	float h1 = hash2(bc);
	float h2 = hash2(bc + 17.3);
	float a = (h1 - 0.5) * 0.5;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = r * p;
	vec2 size = vec2(34.0 + 26.0 * h2, 70.0 + 50.0 * h1);
	vec2 cid = floor(q / size);
	vec2 f = fract(q / size);
	float t = hash2(cid + bc * 7.13);
	vec3 col;
	float rows = step(0.5, fract(q.x / 1.6)); // planted rows across the plot
	if (t < 0.3) {
		// Flooded paddy with young rice: water and sky between green rows.
		col = mix(mix(vec3(0.33, 0.40, 0.38), sky_col, 0.35), vec3(0.36, 0.50, 0.22), rows * 0.65);
	} else if (t < 0.55) {
		col = vec3(0.40, 0.52, 0.22) * (0.88 + 0.22 * d.r) * (0.92 + 0.12 * rows); // rice in leaf
	} else if (t < 0.68) {
		col = vec3(0.64, 0.57, 0.30) * (0.86 + 0.25 * d.r); // ripe / stubble
	} else if (t < 0.84) {
		col = vec3(0.45, 0.35, 0.25) * (0.8 + 0.3 * d.g) * (0.86 + 0.2 * step(0.5, fract(q.y / 2.2))); // ploughed
	} else {
		col = mix(vec3(0.30, 0.42, 0.20), vec3(0.44, 0.38, 0.27), step(0.5, fract(q.x / 3.0))) * (0.9 + 0.2 * d.r); // vegetables
	}
	col *= 0.92 + 0.16 * hash2(cid + 3.1);
	// Levees: a strip of grass round every plot.
	vec2 edge = min(f, 1.0 - f) * size;
	float lev = 1.0 - step(1.1 + 0.5 * (d.a - 0.5), min(edge.x, edge.y));
	col = mix(col, vec3(0.42, 0.47, 0.27) * (0.85 + 0.3 * d.r), lev);
	// Farm tracks along the block edges.
	vec2 be = min(fract(p / BLOCK), 1.0 - fract(p / BLOCK)) * BLOCK;
	track = 1.0 - step(2.2 + 0.8 * (d.a - 0.5), min(be.x, be.y));
	return col;
}

// MISSION STYLE PAINTED (style_k.x; scripts/mission_style.gd): the ground nudged toward the
// Developer's paint-over and the lounge's pixel art. A warmer, richer palette; every natural
// surface pushed through a four-shade hue-shifted ramp in 1-2 m clusters (cool shadows, warm
// lights); patches of worn earth in the open grass; wildflower specks up close; and no man's
// land along the zone's front: churned mud, shell craters (lit rims, dark pits, some flooded),
// scorch. CLASSIC never comes here.
vec3 painted(vec3 col, vec2 p, vec4 d, float m1, float m2, float dith, float nat, float open_g, float sl, float cav, vec3 sky) {
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 warm = mix(vec3(lum), col, 1.06) * vec3(1.05, 1.0, 0.86);
	warm.r += max(warm.g - warm.r, 0.0) * 0.28;  // (lime toward olive: the paint-over's sun-dried greens)
	float c1 = texture(ground_lin, p / 7.0 + 0.21).r;
	if (nat > 0.5) {
		// Worn earth in the open grass: paths and bare patches, their own ramp.
		float e = texture(ground_lin, p / 41.0 + 0.53).r;
		float worn = step(0.5, smoothstep(0.72, 0.86, e * 0.7 + m2 * 0.3) + dith * 0.3) * open_g;
		vec3 earth = vec3(0.58, 0.46, 0.31) * (0.86 + 0.28 * d.g);
		warm = mix(warm, earth, worn * 0.85);
		float v = 0.42 * c1 + 0.38 * d.r + 0.2 * m2 + 0.22 * dith - 0.1 * max(cav, 0.0);
		v = 0.52 + (v - 0.52) * mix(0.55, 1.0, open_g);  // (the crops, the forest floor: calmer)
		warm = style_ramp(warm, v);
		// Wildflowers up close (only where a texel is small on screen: no shimmer far off).
		float fw = length(fwidth(p));
		if (fw < 0.1 && open_g > 0.5) {
			vec2 fc = floor(p / 0.2);
			float fh = style_hash(fc);
			if (fh > 0.9935 - 0.004 * c1) {
				float k = style_hash(fc + 3.7);
				warm = k < 0.45 ? vec3(0.93, 0.92, 0.84) : (k < 0.75 ? vec3(0.95, 0.8, 0.28) : (k < 0.9 ? vec3(0.86, 0.5, 0.66) : vec3(0.6, 0.56, 0.9)));
			}
		}
		// No man's land.
		float war = style_war(p);
		if (war > 0.0) {
			vec3 mud = vec3(0.37, 0.30, 0.23) * (0.8 + 0.4 * d.g);
			mud = style_ramp(mud, 0.35 * c1 + 0.4 * d.g + 0.25 * dith + 0.1);
			float churn = step(0.5, war * 1.15 + 0.35 * (m2 - 0.5) + 0.25 * dith);
			warm = mix(warm, mix(warm * vec3(0.95, 0.85, 0.7), mud, 0.8), churn);
			// Scorch.
			float sc = texture(ground_lin, p / 73.0 + 0.11).r;
			warm = mix(warm, vec3(0.16, 0.14, 0.13) * (0.85 + 0.3 * d.g), step(0.5, smoothstep(0.62, 0.75, sc) * war + 0.2 * dith) * 0.9);
			// Shell craters: one per 24 m cell at most, denser in the band's heart.
			vec2 cc = floor(p / 24.0);
			float hc = style_hash(cc + 0.7);
			if (hc < war * 0.5) {
				float rad = 2.5 + 5.0 * style_hash(cc + 8.8) * style_hash(cc + 1.9);
				vec2 ctr = (cc + 0.5 + (1.0 - 2.4 * rad / 24.0) * (vec2(style_hash(cc + 2.1), style_hash(cc + 5.3)) - 0.5)) * 24.0;
				float r = distance(p, ctr) / rad + 0.08 * (dith - 0.5);
				vec2 toward = normalize(p - ctr + 0.001);
				float sunside = dot(toward, normalize(vec2(0.4, 0.3)));
				if (r < 0.8) {
					vec3 pit = vec3(0.27, 0.22, 0.18) * (0.85 + 0.3 * d.g) * (0.8 + 0.3 * r - 0.2 * sunside);
					if (style_hash(cc + 11.0) < 0.3 && r < 0.5) pit = mix(vec3(0.20, 0.24, 0.24), sky * 0.8, 0.5);  // rain in the hole
					warm = pit;
				} else if (r < 1.0) {
					warm = vec3(0.46, 0.37, 0.27) * (0.9 + 0.25 * d.g) * (1.0 + 0.2 * sunside);  // the thrown-up rim, lit on the sun's side
				} else if (r < 1.6 && style_hash(floor(p / 0.6)) < 0.3 * (1.6 - r)) {
					warm *= 0.72;  // spray of clods
				}
			}
		}
	}
	return mix(col, warm, 0.85 + 0.15 * nat);
}

void fragment() {
	// (With MSAA a pixel on the ground's silhouette against the sky is shaded at its centre even
	// when that lies outside the triangle: the varyings are extrapolated, and on the long thin
	// triangles near the horizon that can run off to inf / NaN. A NaN or inf pixel, bloomed by the
	// glow, was a white orb with a black speck at its heart on the far hills. Clamped here, and the
	// colour clamped at the end.)
	vec2 wxz = clamp(v_wxz, vec2(-1.0e5), vec2(1.0e5));
	float light = clamp(v_light, 0.0, 2.0);
	float slope = clamp(v_slope, 0.0, 1.0);
	float wy = clamp(v_wy, -5000.0, 10000.0);
	if (cut_b.y > 0.0) {
		vec2 cr = wxz - cut_a.xy;
		float cd = dot(cr, cut_a.zw);
		float cl = abs(cr.y * cut_a.z - cr.x * cut_a.w);
		if (cd > -3.0 && cd < cut_b.y && cl < cut_b.x && wy > cut_b.z && wy < cut_b.w) {
			discard;
		}
	}
	float cavity = clamp(v_cavity, -1.0, 1.0);
	vec4 d = texture(detail_tex, wxz / DETAIL_M);
	// Two macro noises at unrelated scales/angles so nothing tiles at a glance.
	float m1 = texture(ground_lin, wxz / 1100.0).r;
	vec2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wxz;
	float m2 = texture(ground_lin, r / 260.0 + 0.37).r;
	float dith = d.a - 0.5; // per-texel threshold jitter: pixel-ragged edges, not squares or smooth blends

	vec3 grass = vec3(0.38, 0.45, 0.25) * (0.86 + 0.32 * d.r);
	vec3 dry = vec3(0.53, 0.5, 0.32) * (0.84 + 0.32 * d.r);
	vec3 dirt = vec3(0.5, 0.42, 0.31) * (0.8 + 0.4 * d.g);
	vec3 rock = vec3(0.49, 0.48, 0.44) * (0.7 + 0.45 * d.b);
	vec3 high_c = vec3(0.6, 0.56, 0.48) * (0.8 + 0.3 * d.g);

	vec3 col = grass;
	float lit = light;
	float nat = 1.0;  // (MISSION STYLE PAINTED: 1 on natural ground, 0 on water, the airfield)
	float open_g = 1.0;  // (PAINTED: open grass, not field, forest or yard)
	if (zone_on > 0.5) {
		// A zone: the map says what's where.
		vec2 muv = ((wxz + T_HALF) / T_CELL + 0.5) / T_N;
		vec4 zm = texture(zone_lin, muv);
		col = mix(col, dry, step(0.5, smoothstep(0.45, 0.7, m2 * 0.6 + m1 * 0.4) + dith * 0.55));
		col = mix(col, high_c, step(0.5, smoothstep(700.0, 860.0, wy + 60.0 * (m2 - 0.5)) + dith * 0.5));
		// Settled ground (villages, the airfield, river gravel): packed earth and gravel, garden patches.
		float settled = zm.r * (1.0 - zm.g) * (1.0 - zm.a);
		vec3 yard = mix(vec3(0.52, 0.48, 0.40) * (0.8 + 0.35 * d.g), grass * 0.95, step(0.55, m2 + 0.15 * dith));
		// (TOWN GROUND: a "gardens" town's lots: lawn and grey car parks, as the painterly ground's)
		vec2 trg = town_rg(wxz);  // (R: TOWN GROUND's gardens, G: PAVED; one tap)
		float tgd = trg.r;
		if (tgd > 0.01) {
			yard = mix(yard, city_green > 0.5 ? col : mix(grass * 0.9, vec3(0.40, 0.40, 0.385) * (0.9 + 0.2 * d.g), step(0.55, m1)), tgd);
		}
		col = mix(col, yard, step(0.5, smoothstep(0.55, 0.8, settled) + dith * 0.4));
		// (PAVED, Minato's "ground": "paved" (the Developer 2026-11-02): concrete slabs on a 2.5 m joint grid, asphalt car
		// parks, lawn patches, over the whole built-up area; as terrain_pl.gdshader's, from the noise already here)
		if (trg.g > 0.01) {
			vec2 jg = 0.5 - abs(fract(wxz / 2.5) - 0.5);
			float jw = fwidth(wxz.x / 2.5) + fwidth(wxz.y / 2.5);
			float joint = (1.0 - smoothstep(0.0, jw * 1.5 + 0.01, min(jg.x, jg.y))) * (1.0 - smoothstep(0.06, 0.2, jw));
			vec3 pv = vec3(0.56, 0.55, 0.51) * (0.88 + 0.18 * d.g) * (1.0 - 0.2 * joint);
			if (trg.r > 0.05) {  // (an industrial zone, G alone: one concrete apron, no car-park or lawn blobs)
				pv = mix(pv, vec3(0.30, 0.30, 0.295) * (0.9 + 0.2 * d.g), step(0.62, m1));
				pv = mix(pv, grass * 0.92, step(m1, 0.22));
			}
			col = mix(col, pv, step(0.5, smoothstep(0.35, 0.7, trg.g) + dith * 0.3));
		}
		if (sea_level > -1000.0) {
			// Beach and dunes: pale sand, darker and wet down by the water, grass creeping over
			// the dune tops; the seabed under the water.
			float above = wy - sea_level;
			vec3 sand = vec3(0.70, 0.64, 0.48) * (0.88 + 0.2 * d.g) * (0.95 + 0.1 * m2);
			sand = mix(sand, vec3(0.50, 0.45, 0.34) * (0.9 + 0.15 * d.g), step(0.5, 1.0 - smoothstep(0.4, 1.6, above) + dith * 0.3));
			sand = mix(sand, grass * 0.92, step(0.5, smoothstep(4.0, 7.5, above) * 0.8 + 0.3 * (m2 - 0.5) + dith * 0.4));
			col = mix(col, sand, step(0.5, 1.0 - smoothstep(5.0, 8.0, above + 3.0 * (m1 - 0.5)) + dith * 0.3) * (1.0 - step(0.5, zm.g)) * (1.0 - step(0.6, settled)));
			col = beach_paint_col(wxz, col, m1, m2);  // (THE BEACH PAINT: a zone's baked sand and rock, beach_ground.gdshaderinc)
		}
		float track = 0.0;
		vec3 fc = fields(wxz, d, m2, track);
		float farm = step(0.5, zm.g + dith * 0.35);
		col = mix(col, fc, farm);
		col = mix(col, vec3(0.5, 0.45, 0.35) * (0.8 + 0.35 * d.g), farm * track);
		// Forest: a canopy seen from above, dark under the trees up close. The floor carries the
		// same 14 m detail tile as the open grass (blades in the sunlit gaps, brown leaf litter in
		// the shade), so it never reads as a flat fill next to the textured fields. No extra taps.
		float fo = step(0.5, zm.a + dith * 0.4);
		vec4 d2 = texture(detail_tex, wxz / 61.0 + 0.31);
		float canopy = texture(ground_lin, wxz / 48.0).r * 0.6 + d2.r * 0.4;
		float stand = step(0.62, m1); // stands of different trees: an olive cast, same dappling
		vec3 shade_c = mix(vec3(0.13, 0.20, 0.11), vec3(0.17, 0.21, 0.11), stand);
		vec3 gap_c = mix(vec3(0.24, 0.33, 0.16), vec3(0.27, 0.31, 0.15), stand);
		vec3 shade = shade_c * (0.82 + 0.36 * d.r);
		shade = mix(shade, vec3(0.22, 0.20, 0.12) * (0.82 + 0.3 * d.g), step(0.72, d.g + 0.3 * (d2.g - 0.5))); // leaf litter
		vec3 gap = gap_c * (0.84 + 0.34 * d.r);
		gap = mix(gap, vec3(0.30, 0.28, 0.16) * (0.85 + 0.3 * d.g), step(0.85, d.g + 0.3 * (d2.g - 0.5))); // dry leaves
		vec3 forest = mix(shade, gap, step(0.5, canopy + 0.2 * dith));
		col = mix(col, forest * (0.88 + 0.24 * m2), fo);
		col = mix(col, rock, step(0.5, smoothstep(0.2, 0.42, slope + 0.06 * (m2 - 0.5)) + dith * 0.5));
		col *= 0.88 + 0.24 * m2;
		// Water: rivers and streams, reflecting the sky, a slow glint.
		float wv = step(0.5, zm.b + dith * 0.25);
		nat = 1.0 - wv;
		open_g = (1.0 - farm) * (1.0 - fo) * (1.0 - step(0.6, settled)) * (1.0 - wv);
		vec4 rip = texture(detail_tex, wxz / 23.0 + vec2(TIME * 0.013, TIME * 0.021));
		vec3 water = mix(vec3(0.20, 0.27, 0.27), sky_col * 0.85, 0.45 + 0.25 * rip.b);
		col = mix(col, water, wv);
		lit = mix(lit, 0.95, wv); // water isn't shaded by the slope it lies on
		// The airfield: concrete apron (joints every 10 m) and the asphalt runway with its markings.
		if (wxz.x > apron.x && wxz.x < apron.z && wxz.y > apron.y && wxz.y < apron.w) {
			col = vec3(0.56, 0.55, 0.52) * (0.9 + 0.14 * d.g) * (0.95 + 0.08 * m2);
			nat = 0.0;
			vec2 jt = min(fract(wxz / 10.0), 1.0 - fract(wxz / 10.0)) * 10.0;
			if (min(jt.x, jt.y) < 0.18) col *= 0.82;
		}
		if (runway.w > 0.0) {
			float rdx = abs(wxz.x - runway.x);
			if (rdx < runway.w + 3.0 && wxz.y > runway.y - 3.0 && wxz.y < runway.z + 3.0) {
				col = vec3(0.30, 0.30, 0.31) * (0.9 + 0.16 * d.g) * (0.94 + 0.12 * m2);
				nat = 0.0;
				float zin = min(wxz.y - runway.y, runway.z - wxz.y);
				if (rdx > runway.w - 1.2 && rdx < runway.w) col = vec3(0.74, 0.74, 0.70); // edge lines
				if (rdx < 0.5 && fract(wxz.y / 50.0) < 0.6 && zin > 60.0) col = vec3(0.76, 0.76, 0.72); // centre line
				if (zin > 6.0 && zin < 36.0 && rdx < runway.w - 3.0 && fract(rdx / 3.6) < 0.5) col = vec3(0.78, 0.78, 0.74); // piano keys
				if (zin < 3.0) col = vec3(0.8, 0.8, 0.76) * step(rdx, runway.w); // threshold bar
				if (rdx > runway.w) col = vec3(0.45, 0.43, 0.38); // shoulders
			}
		}
	} else {
		col = mix(col, dry, step(0.5, smoothstep(0.42, 0.66, m2 * 0.6 + m1 * 0.4) + dith * 0.55));
		col = mix(col, dirt, step(0.5, smoothstep(0.5, 0.74, m1 + 0.12 * cavity) + dith * 0.6));
		col = mix(col, high_c, step(0.5, smoothstep(215.0, 300.0, wy + 40.0 * (m2 - 0.5)) + dith * 0.5));
		col = mix(col, rock, step(0.5, smoothstep(0.12, 0.3, slope + 0.06 * (m2 - 0.5)) + dith * 0.5));
		col *= 0.86 + 0.28 * m2; // broad light/dark mottling
	}

	if (zone_barren.x > 1.5) {
		col = dust_haze(dust_ground(wxz, wy, slope, cavity, m1, m2), length(VERTEX), wy, INV_VIEW_MATRIX[3].y);  // (THE DUSTBOWL: yellow dust, no painted path)
	} else if (zone_barren.x > 0.5) {
		col = hive_dust(hive_ground(wxz, wy, slope, cavity, m1, m2), length(VERTEX), wy, INV_VIEW_MATRIX[3].y);  // (THE HIVE: bare rock, no painted path)
	} else if (style_k.x > 0.5) {
		col = painted(col, wxz, d, m1, m2, dith, nat, open_g, slope, cavity, sky_col);
		lit = 0.62 + (lit - 0.62) * style_tune.x;  // (the SUNLIGHT tuning: the light's contrast)
	}

	// Highway: asphalt, edge lines, dashed centre line.
	float dx = wxz.x - road_x(wxz.y);
	float adx = abs(dx);
	if (wxz.y < road_z.x || wxz.y > road_z.y) {
		adx = 1.0e6; // (past the road's ends: no road)
	}
	vec2 psc = paved_sc(wxz);
	adx = min(adx, abs(psc.x) * mix(PAVED_ART_K, 1.0, step(0.5, psc.y)));  // (a paved road: the expressway, drawn as the main road; an arterial scaled down to it)
	if (adx < 13.0) {
		col = vec3(0.3, 0.3, 0.31) * (0.92 + 0.16 * d.g) * (0.94 + 0.12 * m2);
		if (adx > 11.2 && adx < 12.0) col = vec3(0.68, 0.68, 0.64);
		if (adx < 0.35 && fract(wxz.y / 24.0) < 0.5) col = vec3(0.74, 0.62, 0.22);
	} else if (adx < 18.0 + 2.0 * dith) {
		col = mix(col, vec3(0.38, 0.36, 0.32) * (0.85 + 0.3 * d.g), 0.7); // gravel shoulder, ragged edge
	}
	col *= 1.0 - 0.28 * wet; // rain-dark
	if (zone_barren.x < 0.5) {  // (THE HIVE: no puddles in its hollows)
		col = wx_ground_col(col, wxz, slope, cavity, sky_col, VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); // puddles, sheen (weather.gdshaderinc)
	}
	ALBEDO = pow(clamp(col * lit * light_tint * (wx_cloud_shade(wxz, normalize(sun_dir)) + wx_flash.w + wx_torch(vec3(wxz.x, wy, wxz.y))), vec3(0.0), vec3(4.0)), vec3(2.2)); // palette is picked in display (sRGB) terms
}
