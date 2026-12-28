// FARM FIELDS (part of GROUND PAINTERLY): the field patchwork, on only part of the farmland.
// scripts/farm_land.gd is the same layout on the CPU (FarmLand.plot / landuse_at): keep fl_h, fl_vn,
// fl_cell, fl_plot identical to it. Included by terrain_pl.gdshader after its swatch helpers (swg, swr,
// gp_step, gp_sky, SW_*); gp_ground_tex calls gp_farm on the zone's farmland (its map's G).
//
// - Districts: FarmLand's baked district score (farm_lu R, fetched per plot: the CPU agrees exactly)
//   against farm_k.x: only FARM_SHARE of the farmland is farmed, a fringe of fallow plots round it,
//   the rest stays the painted meadow it was.
// - Plots: 430 m blocks (the farm tracks of Terrain.micro run along their edges), each turned a
//   little and cut in a brick layout (columns of uneven width, each its own rows); a share warped or
//   split into a trapezoid and a wedge. Estates (a few adjacent columns) farm alike; paddies where the
//   paddy fit (farm_lu G) is high, in blocks.
// - Boundaries: earthen dikes, hedgerows (lumpy, broken), irrigation ditches (the sky in them), grass
//   strips; grass tongues eating into the corners. All anti-aliased from the pixel's own footprint and
//   gone before they're sub-pixel; the crop rows and furrows fade to their average before they moire.

uniform sampler2D farm_lu : filter_nearest, repeat_disable;  // FarmLand.texture (257 x 257)
uniform sampler2D farm_lu_lin : filter_linear, repeat_disable;  // (the same: the tracks' on / off)
uniform vec4 farm_k = vec4(2.0, 0.6, 0.38, 0.06);  // threshold, paddy threshold, irregular share, fallow band
uniform vec4 farm_use = vec4(0.42, 0.58, 0.66, 0.74);  // the dry crops' cumulative shares (FarmLand.params)
uniform float farm_on = 0.0;

const float FL_BLOCK = 430.0;

float fl_h(ivec2 c, int s) {
	uint v = uint(c.x) * 0x8da6b343u ^ uint(c.y) * 0xd8163841u ^ uint(s) * 0xcb1ab31fu;
	v ^= v >> 16u;
	v *= 0x7feb352du;
	v ^= v >> 15u;
	v *= 0x846ca68bu;
	v ^= v >> 16u;
	return float(v >> 8u) * (1.0 / 16777216.0);
}

float fl_vn(vec2 p, int s) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	float a = mix(fl_h(c, s), fl_h(c + ivec2(1, 0), s), f.x);
	float b = mix(fl_h(c + ivec2(0, 1), s), fl_h(c + ivec2(1, 1), s), f.x);
	return mix(a, b, f.y);
}

struct FlPlot {
	vec2 q;  // the point in the block's frame
	vec2 lo;
	vec2 hi;
	int i;
	int j;  // (row * 2 + the split's half)
	int row;
	int s0;  // the block's salt
	float ca;
	float sa;
	float split_m;  // m to the split line (1e3: none)
	vec2 split_n;  // toward it (block frame)
	int state;  // 0 open, 1 fallow, 2 farmed
	int use;  // 0 paddy, 1 green, 2 plough, 3 gold, 4 hay, 5 pasture
	float S;
};

float fl_x(int i, float sx, int s0) {
	return (float(i) + 0.4 * (fl_h(ivec2(i, 0), s0 + 7) - 0.5)) * sx;
}

float fl_y(int i, int j, float oy, float sy, int s0) {
	return oy + (float(j) + 0.4 * (fl_h(ivec2(i, j), s0 + 10) - 0.5)) * sy;
}

FlPlot fl_plot(vec2 p) {
	FlPlot P;
	ivec2 bc = ivec2(floor(p / FL_BLOCK));
	int bk = bc.x * 7919 + bc.y * 104729;
	int s0 = bk * 16;
	float hb1 = fl_h(bc, 1);
	float hb2 = fl_h(bc, 2);
	float a = (hb1 - 0.5) * 0.5;
	float ca = cos(a);
	float sa = sin(a);
	vec2 q = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y);
	float irr = farm_k.z;
	float wk = smoothstep(0.62 - 0.5 * irr, 0.78 - 0.5 * irr, fl_vn(p / 700.0 + 2.3, 3));
	if (wk > 0.0) {
		vec2 w = vec2((fl_vn(q / 95.0, 4) - 0.5) * 18.0, (fl_vn(q / 95.0 + 5.7, 5) - 0.5) * 26.0) * wk;
		q += w;
	}
	// The brick layout: columns of uneven width, each column its own rows.
	float sx = 32.0 + 34.0 * hb2;
	float sy = 60.0 + 70.0 * fl_h(bc, 6);
	int i = int(floor(q.x / sx));
	if (q.x < fl_x(i, sx, s0)) {
		i -= 1;
	} else if (q.x >= fl_x(i + 1, sx, s0)) {
		i += 1;
	}
	float x0 = fl_x(i, sx, s0);
	float x1 = fl_x(i + 1, sx, s0);
	float syi = sy * (0.75 + 0.5 * fl_h(ivec2(i, 0), s0 + 8));
	float oy = fl_h(ivec2(i, 0), s0 + 9) * syi;
	int j = int(floor((q.y - oy) / syi));
	if (q.y < fl_y(i, j, oy, syi, s0)) {
		j -= 1;
	} else if (q.y >= fl_y(i, j + 1, oy, syi, s0)) {
		j += 1;
	}
	P.lo = vec2(x0, fl_y(i, j, oy, syi, s0));
	P.hi = vec2(x1, fl_y(i, j + 1, oy, syi, s0));
	vec2 size = P.hi - P.lo;
	vec2 f = (q - P.lo) / size;
	P.split_m = 1.0e3;
	P.split_n = vec2(0.0);
	int half_k = 0;
	if (fl_h(ivec2(i, j), s0 + 11) < irr * 0.5) {
		float ang = (fl_h(ivec2(i, j), s0 + 12) - 0.5) * 2.2;
		vec2 nl = vec2(cos(ang), sin(ang));
		vec2 off = (vec2(fl_h(ivec2(i, j), s0 + 13), fl_h(ivec2(i, j), s0 + 14)) - 0.5) * 0.4;
		float s = dot((f - 0.5 - off) * size, nl);
		P.split_m = abs(s);
		P.split_n = s > 0.0 ? -nl : nl;
		half_k = s > 0.0 ? 1 : 0;
	}
	int jh = j * 2 + half_k;
	vec2 cq = (P.lo + P.hi) * 0.5;
	vec2 c = vec2(ca * cq.x + sa * cq.y, -sa * cq.x + ca * cq.y);
	// The plot's state and use, from its centre (texel fetches: FarmLand._state gets the same).
	ivec2 zt = clamp(ivec2(round((c + T_HALF) / T_CELL)), ivec2(0), ivec2(int(T_N) - 1));
	float g = texelFetch(zone_lin, zt, 0).g;
	ivec2 lt = clamp(ivec2(round((c + T_HALF) / (T_CELL * 4.0))), ivec2(0), ivec2(256));
	vec4 lu = texelFetch(farm_lu, lt, 0);
	P.S = lu.r;
	P.state = 0;
	P.use = 1;
	if (g > 0.5) {
		float score = lu.r + 0.07 * (fl_h(ivec2(i, jh), s0 + 3) - 0.5);
		P.state = score >= farm_k.x ? 2 : (score >= farm_k.x - farm_k.w ? 1 : 0);
		int ei = int(floor((float(i) + floor(fl_h(ivec2(0, 0), s0 + 1) * 3.0)) / 3.0));
		int ej = int(floor(c.y / 230.0));
		float he = fl_h(ivec2(ei, ej), s0 + 4);
		if (lu.g + 0.3 * (he - 0.5) >= farm_k.y && fl_h(ivec2(i, jh), s0 + 15) >= 0.12) {
			P.use = 0;
		} else {
			float u = fl_h(ivec2(i, jh), s0 + 16) >= 0.3 ? fl_h(ivec2(ei, ej), s0 + 5) : fl_h(ivec2(i, jh), s0 + 17);
			P.use = u < farm_use.x ? 1 : (u < farm_use.y ? 2 : (u < farm_use.z ? 3 : (u < farm_use.w ? 4 : 5)));
		}
	}
	P.q = q;
	P.i = i;
	P.j = jh;
	P.row = j;
	P.s0 = s0;
	P.ca = ca;
	P.sa = sa;
	return P;
}

// The district score at p, bilinear (the farm tracks: drawn in the districts and their fringe).
float fl_district(vec2 p) {
	return textureLod(farm_lu_lin, ((p + T_HALF) / (T_CELL * 4.0) + 0.5) / 257.0, 0.0).r;
}

// The farmland's colour at p (display terms). base: the painted meadow here (what the open and wild
// farmland stays); grass, straw, dirt: the ground's own; wash, n: the painted masses (0..1); far_k: 1
// once the swatches are past drawing; zg: the zone's farmland (bilinear). field: how much of a farmed
// plot is here (no meadow bushes on it); water: what mirrors the sky.
vec3 gp_farm(vec2 p, vec2 dpx, vec2 dpy, float fw, vec3 vw, vec3 sun, vec3 base, vec3 grass, vec3 straw, vec3 dirt, float wash, float n, float far_k, float zg, inout float water, out float field) {
	field = 0.0;
	FlPlot P = fl_plot(p);
	vec3 col = base;
	// (the plots end where the zone's farmland really does: a wobbly line, under the forest's edge)
	float gm = smoothstep(0.2, 0.34, zg + 0.14 * (n - 0.5));
	mat2 r = mat2(vec2(P.ca, P.sa), vec2(-P.sa, P.ca));  // (world -> block frame, as fl_plot's q)
	vec2 size = P.hi - P.lo;
	vec2 f = (P.q - P.lo) / size;
	vec2 e = min(f, 1.0 - f) * size;
	if (P.state > 0 && gm > 0.0) {
		int s0 = P.s0;
		ivec2 pk = ivec2(P.i, P.j);
		float hv = fl_h(pk, s0 + 3);
		// Each plot's rows its own way (along or across it), and its own hue.
		bool turn = fl_h(pk, s0 + 18) >= 0.55;
		vec2 uv = turn ? vec2(P.q.y, -P.q.x) : P.q;
		uv += vec2(fl_h(pk, s0 + 19), fl_h(pk, s0 + 20)) * 50.0;
		vec2 gx = r * dpx;
		vec2 gy = r * dpy;
		if (turn) {
			gx = vec2(gx.y, -gx.x);
			gy = vec2(gy.y, -gy.x);
		}
		float wsh = (f.y - 0.5) * (fl_h(pk, s0 + 21) - 0.5) + (f.x - 0.5) * (fl_h(pk, s0 + 22) - 0.5) + (wash - 0.5) * 0.4;
		vec3 tint = vec3(1.0) + (vec3(fl_h(pk, s0 + 23), fl_h(pk, s0 + 24), fl_h(pk, s0 + 25)) - 0.5) * vec3(0.12, 0.1, 0.12);
		vec3 pc;
		float pw = 0.0;
		bool paddy = P.state == 2 && P.use == 0;
		if (P.state == 1) {
			// Fallow: the meadow taking it back, a little drier and rougher than round it.
			pc = mix(base, straw, 0.06 + 0.1 * hv) * mix(0.94, 1.02, fl_vn(p / 7.0 + float(P.i), 30));
		} else if (P.use == 0) {
			// Flooded paddy, young seedlings in rows, the sky in the water; once the rows are too fine
			// to draw: seedlings and water in their share.
			vec4 s = far_k < 0.999 ? swg(uv, gx, gy, 11.0, SW_PADDY) : vec4(0.5);
			float kf = smoothstep(0.12, 0.4, max(length(gx), length(gy)) / 0.9);
			float wa = mix(smoothstep(0.3, 0.7, s.a) * 0.95, 0.42 - 0.16 * hv, kf);
			vec3 seed = mix(s.rgb * vec3(0.85, 0.95, 0.75), vec3(0.3, 0.42, 0.17), kf) * tint;
			float fres = mix(0.3, 0.85, pow(1.0 - clamp(-vw.y, 0.0, 1.0), 2.0)) * mix(0.82, 1.08, fl_h(pk, s0 + 26));
			vec3 wcol = mix(vec3(0.15, 0.19, 0.17), gp_sky(vw) * (1.0 + 0.12 * (s.b - 0.5) * (1.0 - kf)), fres);
			pc = mix(seed, wcol, wa);
			pw = wa;
		} else if (P.use == 1) {
			// Green crop (vegetables, young grain): the crop swatch's rows, painted green.
			vec4 s = swr(uv, gx, gy, 15.0, SW_CROP, 0.95);
			float l = dot(s.rgb, vec3(0.3, 0.59, 0.11)) / 0.45;
			vec3 g1 = mix(vec3(0.25, 0.33, 0.13), vec3(0.33, 0.37, 0.16), hv);
			pc = g1 * mix(1.0, l, 0.8) * tint;
		} else if (P.use == 2) {
			// Ploughed earth: soft painted furrows, the sunlit ridges warm, the troughs cool.
			// (the swatch's salmon brought to the reference's earth: its light and dark only)
			vec4 s = swr(uv, gx, gy, 12.0, SW_PLOUGH, 1.1);
			float l = dot(s.rgb, vec3(0.3, 0.59, 0.11));
			vec3 er = mix(vec3(0.17, 0.14, 0.11), vec3(0.44, 0.37, 0.29), smoothstep(0.08, 0.55, l));
			er = mix(er, vec3(0.34, 0.28, 0.22), far_k);
			pc = er * mix(vec3(0.84, 0.86, 0.96), vec3(1.07, 1.01, 0.94), smoothstep(0.22, 0.78, s.a)) * tint;
		} else if (P.use == 3) {
			pc = swr(uv, gx, gy, 15.0, SW_CROP, 0.95).rgb * tint * (hv < 0.5 ? vec3(0.9, 0.95, 0.82) : vec3(0.96, 0.93, 0.84));  // ripe gold
		} else if (P.use == 4) {
			pc = straw * vec3(1.06, 1.02, 0.9) * tint;  // stubble, hay
		} else {
			// Pasture: short bright grass, flowering in patches.
			pc = mix(mix(grass, base, 0.4) * vec3(1.04, 1.07, 0.92), swg(p, dpx, dpy, 6.0, SW_FLOWERS).rgb, 0.3 * smoothstep(0.4, 0.7, fl_vn(p / 23.0, 31)));
		}
		pc *= 1.0 + 0.18 * wsh;
		// The boundary nearest: its kind is shared by the plots either side (hashed from the line):
		// earthen dike, hedgerow, irrigation ditch, grass strip, a plain edge. Intermittent along it.
		bool ax = e.x < e.y;
		float along = ax ? P.q.y : P.q.x;
		float et = ax ? fl_h(ivec2(P.i + (f.x < 0.5 ? 0 : 1), int(floor(along / 45.0))), s0 + 27)
			: fl_h(ivec2(P.i, P.row + (f.y < 0.5 ? 0 : 1)), s0 + 28);
		float em = min(e.x, e.y);
		vec2 n2 = ax ? vec2(f.x < 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, f.y < 0.5 ? -1.0 : 1.0);
		if (P.split_m < em) {
			et = fl_h(ivec2(P.i, P.row), s0 + 29);
			em = P.split_m;
			along = dot(P.q, vec2(-P.split_n.y, P.split_n.x));
			n2 = P.split_n;
		}
		if (paddy && et >= 0.3 && et < 0.85) {
			et = et < 0.55 ? 0.15 : et;  // (the paddies are banked: dikes, a hedge here and there, ditches)
		}
		if (P.state == 1) {
			et = et < 0.2 ? 0.4 : 0.95;  // (fallow: only a few of the hedges are left)
		}
		em += 1.4 * (fl_vn(vec2(along / 31.0, et * 40.0), 32) - 0.5);
		float wob = 0.7 + 0.6 * fl_vn(vec2(along / 9.0, et * 40.0 + 7.0), 33);
		bool hedge = et >= 0.3 && et < 0.55;
		float ew = (et < 0.3 ? 1.0 : (hedge ? 2.6 : (et < 0.7 ? 0.8 : (et < 0.85 ? 1.3 : 0.3)))) * wob;
		if (hedge) {
			// (lumpy, broken: bushes, gaps where the hedge died back)
			ew *= smoothstep(0.28, 0.45, fl_vn(vec2(along / 23.0, et * 50.0), 34)) * (0.55 + 0.7 * fl_vn(vec2(along / 3.2, et * 30.0), 36));
		}
		n2 = n2 * r;  // (back to world)
		// (the boundary's footprint across it: sharp at a glancing angle; gone before it's sub-pixel)
		float few = min(abs(dot(dpx, n2)) + abs(dot(dpy, n2)), fw);
		// Grass tongues into the plot (not the paddies: their dikes are their edge); more in the corners.
		float corner = 1.0 - smoothstep(4.0, 16.0, max(e.x, e.y));
		float eat = gp_step(0.62, (1.0 - smoothstep(0.0, 7.0, em)) * 0.55 + corner * 0.3 + (fl_vn(p / 13.0 + vec2(float(P.i)), 35) - 0.5) * 0.9, 0.04 + few / 13.0);
		eat *= (paddy ? 0.0 : 1.0) * step(0.3, fl_h(pk, s0 + 30));
		vec3 verge = mix(grass, straw, 0.2 + 0.25 * n);
		pc = mix(pc, verge, eat);
		pw *= 1.0 - eat;
		float dk = (1.0 - gp_step(ew, em, few)) * (1.0 - smoothstep(0.6 * ew + 0.2, 1.6 * ew + 0.4, few));
		float face = smoothstep(-0.6, 0.6, dot(n2, sun.xz));
		vec3 edge;
		float ewat = 0.0;
		if (et < 0.3) {
			edge = mix(vec3(0.5, 0.42, 0.3), grass, smoothstep(0.35, 0.9, em / ew)) * mix(0.82, 1.08, face);  // earthen dike, grass on top
		} else if (hedge) {
			// hedgerow: painted bushes (the canopy swatch small), lit on the sun's side
			edge = swg(p, dpx, dpy, 7.0, SW_CANOPY).rgb * vec3(1.05, 1.1, 0.9) * mix(0.8, 1.2, face);
		} else if (et < 0.7) {
			ewat = 1.0 - smoothstep(0.3, 0.6, em / ew);
			edge = mix(grass * mix(0.82, 1.05, face), mix(vec3(0.2, 0.26, 0.25), gp_sky(vw), 0.55), ewat);  // ditch
		} else if (et < 0.85) {
			edge = verge * 0.9;  // grass strip
		} else {
			edge = pc * 0.86;
		}
		pc = mix(pc, edge, dk);
		pw = mix(pw, ewat, dk);
		col = mix(base, pc, gm);
		water = mix(water, pw, gm);
		field = P.state == 2 ? gm * (1.0 - max(eat, dk)) : 0.0;
	}
	// Farm tracks along the blocks' edges (on Terrain.micro's raised tracks), in the districts and their
	// fringe: two dusty ruts, grass down the middle, damp ditches either side.
	vec2 be = min(fract(p / FL_BLOCK), 1.0 - fract(p / FL_BLOCK)) * FL_BLOCK;
	float bd = min(be.x, be.y) + 1.0 * (fl_vn(p / 43.0, 37) - 0.5);
	float dS = fl_district(p);
	float tk = smoothstep(farm_k.x - 0.16, farm_k.x - 0.06, dS) * smoothstep(0.35, 0.6, zg);
	// (the districts read as open farmland bands from the air: the meadow's bush shade kept off them)
	field = max(field, smoothstep(farm_k.x - 0.2, farm_k.x - 0.02, dS) * gm * 0.85);
	if (tk > 0.0 && bd < 7.5) {
		float rut = (1.0 - gp_step(1.9, bd, fw)) * (1.0 - 0.75 * (1.0 - gp_step(0.45, bd, fw)) * (1.0 - smoothstep(0.1, 0.4, fw)));
		float ditch = gp_step(3.4, bd, fw) * (1.0 - gp_step(6.5, bd, fw)) * (1.0 - smoothstep(1.2, 4.0, fw));
		vec3 tcol = mix(mix(dirt, straw, 0.3) * vec3(0.95, 0.93, 0.9), grass * 0.95, 1.0 - rut);
		vec3 dcol = grass * vec3(0.72, 0.8, 0.74);
		col = mix(col, dcol, ditch * tk);
		col = mix(col, tcol, (1.0 - gp_step(1.9, bd, fw)) * tk);
		water *= 1.0 - tk * (1.0 - gp_step(1.9, bd, fw));
		field *= 1.0 - tk * (1.0 - gp_step(6.5, bd, fw));
	}
	return col;
}
