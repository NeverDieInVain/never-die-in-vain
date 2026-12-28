// THE DUSTBOWL'S GROUND (a zone with a "dustbowl" block: data/zones/dustbowl.json; the Developer 2026-11-14: "BETA
// territory ... areas partially stripped down but not totally reduced to bedrock yet ... a dustbowl yellowy
// wasteland"). Terrain.set_zone sets zone_barren.x 2 on such a zone (hive_ground.gdshaderinc's barren switches, the
// grass and the trees off, apply as on THE HIVE); both terrain shaders (CLASSIC and PAINTERLY) paint this instead of
// their own ground:
//   the dust      yellow-ochre topsoil gone to dust, a broad drift between warmer and paler
//   the scraped   patches where the BETA have taken the topsoil: pale, flat subsoil, raked in parallel strokes
//   dead grass    khaki-olive patches that haven't been taken yet, dying
//   the cuts      banded strata on real cliffs (rust, ochre, buff courses), darker; bare rock on the mountains' steep
//                 slopes from ~500 m up, grey on the high peaks
//   the floor     wind streaks, gravel pavement, dead scrub, dried mud cracked into polygons in the low flats
//   the hollows   paler: the blown dust settles in them; the crests a little darker
//   up close      wind ripples and a grain, faded with the pixel's footprint (fwidth): no moire at range
//   GPT's tiles   (the Developer 2026-11-15: "have you added gpt textures where relevant"; tools/make_dustbowl_tiles.py,
//                 bound by TerrainView._dust_tiles when db_tex_on): dust and grit on the floor (4 m), dried mud plates in
//                 the flats (6 m), bedded sandstone on the cut faces (20 m, side-on), fractured rock on the mountains
//                 (12 m, three-way); each divided by its mean, so it adds detail and keeps the ground's own colour
// Display (sRGB) terms, as the callers.

uniform sampler2D db_floor_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D db_mud_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D db_cliff_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D db_rock_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float db_tex_on = 0.0;
const vec3 DB_FLOOR_MEAN = vec3(0.647, 0.588, 0.451);
const vec3 DB_MUD_MEAN = vec3(0.731, 0.669, 0.563);
const vec3 DB_CLIFF_MEAN = vec3(0.576, 0.483, 0.373);
const vec3 DB_ROCK_MEAN = vec3(0.548, 0.532, 0.502);

// A tile at scale s (m a tile), mean-normalised; explicit gradients (safe inside the callers' branches).
vec3 db_tile(sampler2D t, vec2 uv, vec2 gx, vec2 gy, float s, vec3 mean) {
	return textureGrad(t, uv / s, gx / s, gy / s).rgb / mean;
}

// Cells' edges (F2 - F1 of a jittered 1-per-cell point set): 0 on a crack, rising into each cell (dried mud's polygons).
float dust_vor(vec2 q) {
	vec2 c = floor(q);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = c + vec2(float(i), float(j));
			vec2 o = fract(sin(vec2(dot(g, vec2(127.1, 311.7)), dot(g, vec2(269.5, 183.3)))) * 43758.5453);
			float d = length(g + o - q);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return f2 - f1;
}

vec3 dust_ground(vec2 p, float wy, float slope, float cavity, float m1, float m2) {
	float fw = length(fwidth(p));
	// GPT's tiles: the gradients and the face's normal (from the screen derivatives: flat per triangle, enough to pick
	// the projection), all here before any branch
	vec2 dpx = dFdx(p);
	vec2 dpy = dFdy(p);
	float dyx = dFdx(wy);
	float dyy = dFdy(wy);
	vec3 fn = normalize(cross(vec3(dpy.x, dyy, dpy.y), vec3(dpx.x, dyx, dpx.y)));
	vec3 tw = pow(abs(fn), vec3(4.0));
	tw /= tw.x + tw.y + tw.z + 1e-4;
	mat2 rt = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	// the pixel's footprint counting height too (on a steep face p hardly moves, wy does): the faces' tiles and courses
	// fade by it, so nothing shimmers on the far mountains (the Developer 2026-11-16: "some flickering distant effects on
	// far mountains")
	float fwy = abs(dyx) + abs(dyy);
	float fwa = length(vec2(fw, fwy));
	vec3 t_floor = vec3(1.0);
	vec3 t_mud = vec3(1.0);
	vec3 t_cliff = vec3(1.0);
	vec3 t_rock = vec3(1.0);
	if (db_tex_on > 0.0) {
		// the floor: 4 m, a second sample turned at 9.7 m so it never reads as a repeat
		float f_floor = 1.0 - smoothstep(0.6, 2.0, fw);
		float f_mud = 1.0 - smoothstep(1.0, 3.0, fw);
		float f_cliff = 1.0 - smoothstep(2.5, 7.0, fwa);
		float f_rock = 1.0 - smoothstep(1.5, 4.5, fwa);
		t_floor = db_tile(db_floor_tex, p, dpx, dpy, 4.0, DB_FLOOR_MEAN) * mix(vec3(1.0), db_tile(db_floor_tex, rt * p + 0.37, rt * dpx, rt * dpy, 9.7, DB_FLOOR_MEAN), 0.35);
		t_floor = mix(vec3(1.0), t_floor, f_floor);
		t_mud = mix(vec3(1.0), db_tile(db_mud_tex, rt * p, rt * dpx, rt * dpy, 6.0, DB_MUD_MEAN), f_mud);
		// the faces side-on (x/z planes: the bedding level), 55 m a tile (was 20: the Developer 2026-11-16, "striations
		// still very thin and visible on the mesas": the bedding read as fine dashes; now beds of a few metres)
		vec2 ux = vec2(p.y, -wy);
		vec2 uz = vec2(p.x, -wy);
		// (the tile pre-blurred: tools/make_dustbowl_tiles.py SOFT; sharp, its thin ledges read as fine dashes on every face)
		vec3 cx = db_tile(db_cliff_tex, ux, vec2(dpx.y, -dyx), vec2(dpy.y, -dyy), 55.0, DB_CLIFF_MEAN);
		vec3 cz = db_tile(db_cliff_tex, uz + 0.43, vec2(dpx.x, -dyx), vec2(dpy.x, -dyy), 55.0, DB_CLIFF_MEAN);
		float wx = tw.x / max(tw.x + tw.z, 1e-4);
		t_cliff = mix(vec3(1.0), mix(cz, cx, wx), f_cliff);
		// the mountain rock three-way, 12 m
		vec3 rx = db_tile(db_rock_tex, ux, vec2(dpx.y, -dyx), vec2(dpy.y, -dyy), 12.0, DB_ROCK_MEAN);
		vec3 ry = db_tile(db_rock_tex, p + 0.21, dpx, dpy, 12.0, DB_ROCK_MEAN);
		vec3 rz = db_tile(db_rock_tex, uz + 0.67, vec2(dpx.x, -dyx), vec2(dpy.x, -dyy), 12.0, DB_ROCK_MEAN);
		t_rock = mix(vec3(1.0), rx * tw.x + ry * tw.y + rz * tw.z, f_rock);
	}
	float near = 1.0 - smoothstep(1.0, 4.0, fw);
	float h1 = mix(0.5, style_vnoise(p / 3.0), 1.0 - smoothstep(0.6, 1.5, fw));
	vec3 dust = vec3(0.74, 0.61, 0.38);
	vec3 pale = vec3(0.80, 0.71, 0.52);
	vec3 col = mix(dust, pale, smoothstep(0.35, 0.8, m1 * 0.6 + m2 * 0.4));
	float reg = 0.5 + 0.5 * sin(p.x / 4700.0 + 0.8) * cos(p.y / 3900.0 - 1.2);
	col *= mix(vec3(1.05, 0.98, 0.88), vec3(0.97, 0.97, 0.95), reg);
	// Dead grass, not yet taken: khaki-olive mottled patches on the gentler ground.
	float gp = 0.5 + 0.5 * sin(p.x / 530.0 + 1.9 * sin(p.y / 760.0)) * sin(p.y / 610.0 + 1.4 * sin(p.x / 820.0));
	float grass = smoothstep(0.58, 0.72, gp * 0.65 + m2 * 0.35) * (1.0 - smoothstep(0.12, 0.28, slope));
	vec3 dry = mix(vec3(0.56, 0.50, 0.32), vec3(0.64, 0.55, 0.34), h1);
	col = mix(col, dry * (0.86 + 0.14 * m2), grass * 0.85);
	// Rust-red soil in broad drifts (iron in it), and darker scoured streaks down the gentle slopes.
	float rust = smoothstep(0.55, 0.8, 0.5 + 0.5 * sin(p.x / 1900.0 + 2.0 * m1) * sin(p.y / 2300.0 - 1.4 * m2));
	col = mix(col, vec3(0.66, 0.44, 0.27), rust * 0.45 * (1.0 - grass));
	// The scraped: the topsoil taken, pale flat subsoil raked in strokes (~9 m), each patch its own direction.
	float bp = 0.5 + 0.5 * sin(p.x / 690.0 + 2.1 * sin(p.y / 910.0) + 4.0) * sin(p.y / 570.0 + 1.6 * sin(p.x / 700.0) + 1.0);
	float scr = smoothstep(0.62, 0.74, bp * 0.7 + m1 * 0.3) * (1.0 - grass) * (1.0 - smoothstep(0.15, 0.3, slope));
	float ang = floor(bp * 7.0) * 0.9 + 0.4;
	float u = dot(p, vec2(cos(ang), sin(ang))) / 9.0;
	float rake = (0.5 + 0.5 * sin(u * 6.2832)) * (1.0 - smoothstep(1.5, 5.0, fw));
	col = mix(col, vec3(0.78, 0.72, 0.58) * (0.985 + 0.02 * rake), scr * 0.85);  // (the rake halved: the Developer 2026-11-15, "why are the stripes everywhere")
	// Rock on the high peaks, greyer with height.
	float hi = smoothstep(800.0, 1150.0, wy + 120.0 * (m2 - 0.5));
	col = mix(col, vec3(0.58, 0.54, 0.48) * (0.9 + 0.2 * h1), hi * 0.7);
	// Cut faces: strata, banded by height, only on real cliffs (~40 degrees up; slope is 1 - cos: the Developer 2026-11-15,
	// "why are the stripes everywhere": from ~26 degrees they ringed every hill and dune), darker than the flats.
	float band = fract(wy / 4.2 + 0.3 * m2);
	float course = fract(wy / 37.0 + 0.2 * m1);
	float fine = 1.0 - smoothstep(0.2, 0.6, fwa);  // (the 4 m bands only right up close)
	vec3 strata = mix(vec3(0.63, 0.48, 0.32), mix(vec3(0.52, 0.36, 0.24), vec3(0.74, 0.60, 0.40), step(0.5, band)), fine);
	float brk = smoothstep(0.45, 0.65, style_vnoise(p / 90.0 + 3.1)) * (1.0 - smoothstep(1.5, 5.0, fwy));  // (and gone where a pixel spans metres of height: hard-edged, they shimmered)  // (the courses broken into runs, not rings round every hill)
	strata = mix(strata, vec3(0.50, 0.32, 0.20), step(0.62, fract(wy / 23.0 + 0.4 * m2)) * 0.25 * brk);  // (rust courses, every ~23 m, faint)
	strata = mix(strata, vec3(0.82, 0.74, 0.58), step(0.82, course) * 0.5 * brk);  // (a pale buff course now and then, faint)
	strata *= 0.9 + 0.18 * h1;
	strata *= mix(vec3(1.0), t_cliff, db_tex_on * 0.9);
	col = mix(col, mix(strata, vec3(0.55, 0.52, 0.48), hi * 0.6), smoothstep(0.24, 0.4, slope));
	// Rock, not sand, on the mountains' steeper slopes (the Developer 2026-11-15: "the sandy look looks all spiky as it
	// goes up the mountains"): from ~500 m up, slopes past ~25 degrees bare grey-brown rock, blotched, fractured up close;
	// the sand kept in the hollows and on the gentle ground (blown up against the rock).
	// (the Developer 2026-11-15: "some mountains still got streaky yellow": the gullies kept sand in full and the slopes near
	// the threshold flickered; now a wide slope ramp, only a light dusting in the gullies, and from ~300 m up)
	float upr = smoothstep(300.0, 480.0, wy + 90.0 * (m2 - 0.5));
	float rk = upr * smoothstep(0.03, 0.16, slope) * (1.0 - clamp(cavity * 1.2, 0.0, 0.35));
	if (rk > 0.0) {
		vec3 rockc = mix(vec3(0.47, 0.41, 0.35), vec3(0.62, 0.57, 0.50), smoothstep(0.3, 0.7, m1)) * (0.86 + 0.28 * h1);
		rockc *= 0.85 + 0.25 * style_vnoise((p + vec2(0.7, -0.7) * wy) / 23.0 + 4.7);  // (blotches: weathered and fresh faces; height in it too, or on a steep face they ran in long vertical streaks)
		float frac_e = dust_vor(p / 6.0);
		rockc *= 1.0 - 0.35 * (1.0 - 0.8 * db_tex_on) * (1.0 - smoothstep(0.0, 0.12 + fw / 6.0, frac_e)) * (1.0 - smoothstep(0.8, 2.5, fwa));  // (fractures up close: the rock tile's own when it's bound)
		// the tile: bedded sandstone on the cut faces below the high country (the mesas, the canyon, the rims), the
		// fractured rock on the massif; a little stronger than the tile, which GPT kept mild
		float sand_face = smoothstep(0.2, 0.36, slope) * (1.0 - smoothstep(650.0, 850.0, wy + 80.0 * (m1 - 0.5)));
		rockc *= mix(vec3(1.0), mix(t_rock, t_cliff, sand_face), db_tex_on * mix(1.2, 0.9, sand_face));
		col = mix(col, rockc, rk * 0.92);
	}
	col *= 1.0 - 0.3 * smoothstep(0.06, 0.24, slope) - 0.15 * smoothstep(0.24, 0.5, slope);  // (slopes still shade darker, without the bands)
	// THE SAND FLOOR'S DETAIL (the Developer 2026-11-15: "add some kind of texture or detail to the sand floor"), on the
	// gentle ground only, each faded by the pixel's footprint:
	float flat_g = (1.0 - smoothstep(0.04, 0.12, slope)) * (1.0 - rk);
	float mid = 1.0 - smoothstep(4.0, 14.0, fw);
	float near2 = 1.0 - smoothstep(0.6, 2.0, fw);
	// wind streaks: long pale and dark drifts (~150 m by ~20 m) along the wind
	vec2 wd = vec2(0.6, 0.8);
	float streak = style_vnoise(vec2(dot(p, wd) / 150.0, dot(p, vec2(-wd.y, wd.x)) / 20.0) + 2.3);
	col *= 1.0 + 0.11 * (streak - 0.5) * flat_g * mid;
	// gravel pavement: patches of darker stones lying on the dust, speckled up close
	float pave = smoothstep(0.55, 0.72, style_vnoise(p / 60.0 + 9.1)) * (1.0 - scr) * (1.0 - grass);
	float speck = smoothstep(0.62, 0.8, style_vnoise(p / 0.9 + 1.7));
	col *= 1.0 - pave * flat_g * (0.07 + 0.16 * speck * near2);
	// dead scrub: a dark dry bush in some of the 7 m cells (jittered, its size varying), on the dust, not the scraped
	vec2 sc7 = floor(p / 7.0);
	float shh = fract(sin(dot(sc7, vec2(41.3, 289.1))) * 43758.5453);
	vec2 sl = fract(p / 7.0) - 0.5 - (vec2(fract(shh * 17.3), fract(shh * 53.9)) - 0.5) * 0.6;
	float sr = 0.06 + 0.1 * fract(shh * 7.7);
	float bush = (1.0 - smoothstep(sr * 0.55, sr, length(sl))) * step(0.86, fract(shh * 3.1)) * (1.0 - scr) * flat_g;
	col = mix(col, vec3(0.36, 0.30, 0.20) * (0.9 + 0.2 * h1), bush * (1.0 - smoothstep(1.0, 3.0, fw)) * 0.85);
	// dried mud: the low flats and the hollows a paler crust cracked into polygons (~3.5 m) up close
	float mud = flat_g * max(smoothstep(0.08, 0.3, cavity), 0.8 * (1.0 - smoothstep(236.0, 262.0, wy))) * (1.0 - grass);
	if (mud > 0.0) {
		col = mix(col, vec3(0.82, 0.73, 0.56) * (0.95 + 0.1 * h1), mud * 0.55);
		float ce = dust_vor(p / 3.5);
		col *= 1.0 - mud * 0.32 * (1.0 - 0.75 * db_tex_on) * (1.0 - smoothstep(0.0, 0.04 + fw / 3.5, ce)) * (1.0 - smoothstep(0.4, 1.5, fw));
		col *= mix(vec3(1.0), t_mud, mud * db_tex_on);
	}
	// The hollows hold the blown dust (paler), the crests a little darker.
	col = mix(col, pale * 1.03, clamp(cavity * 1.8, 0.0, 0.45) * (1.0 - 0.85 * rk));  // (not on the mountains' rock)
	col *= 1.0 - 0.08 * clamp(-cavity * 2.0, 0.0, 1.0);
	// the floor tile on the dust (not on the rock or the faces)
	float on_floor = (1.0 - rk) * (1.0 - smoothstep(0.24, 0.4, slope)) * (1.0 - mud * 0.7);
	col *= mix(vec3(1.0), t_floor, on_floor * db_tex_on * 0.9);
	// Up close: wind ripples (~2.5 m) in the dust (not on the scraped ground or the faces), and a grain.
	float g07 = style_vnoise(p / 0.7);
	float pnear = 1.0 - smoothstep(0.15, 0.45, fw);  // (the ripples only in the last few metres)
	// (the Developer 2026-11-15: "its a bit too regular and precise looks artificial": one clean sine everywhere drew
	// even parallel lines; now the ripples only in some drifts, their heading wandering ~+-30 degrees over ~200 m,
	// the crests warped and their spacing breathing with noise, fainter)
	float ra = 0.927 + 1.1 * (style_vnoise(p / 210.0 + 6.1) - 0.5);
	vec2 rd = vec2(cos(ra), sin(ra));
	float rph = dot(p, rd) / (2.2 + 0.9 * style_vnoise(p / 31.0 + 2.9)) + 2.4 * style_vnoise(p / 9.0 + 7.3) + 0.8 * style_vnoise(p / 3.1 + 1.1);
	float prip = sin(rph * 6.2832);
	float rpatch = smoothstep(0.5, 0.8, style_vnoise(p / 45.0 + 8.2));
	col *= 1.0 + pnear * (0.035 * prip * rpatch * (1.0 - scr) * (1.0 - grass) * (1.0 - smoothstep(0.1, 0.3, slope)) + 0.1 * g07 - 0.05);
	col *= 1.0 + (0.07 * h1 - 0.035) * near;
	return col;
}

// The dust layer: the low air thick with yellow dust, the ground fading into it with distance (dist: m from the
// camera), thinning with height above the floor (wy): the peaks stand up out of it. Looked down through from high up
// (cam_y) there is less of it in the way. Mixed into the ground's colour before its light, on top of the scene's fog.
vec3 dust_haze(vec3 col, float dist, float wy, float cam_y) {
	float k = (1.0 - exp(-dist / 16000.0)) * (1.0 - smoothstep(400.0, 900.0, wy));
	k *= 1.0 - 0.7 * smoothstep(100.0, 1100.0, cam_y - wy);
	return mix(col, vec3(0.80, 0.68, 0.46), clamp(k, 0.0, 1.0) * 0.3);
}
