// THE FRONT (part of GROUND PAINTERLY; scripts/front_band.gd is the same layout on the CPU: keep
// fb_line and fb_war identical to FrontBand.line_at / war_from). Included by terrain_pl.gdshader after
// its swatch helpers; gp_ground_tex calls fb_paint where the band is (fb_war > 0), gp_fragment lights
// its relief (fb_light) and lets it through the main road (the asphalt cratered).
//
// - The band: no man's land shell-cratered and churned to mud, worst from the line to ~1 km out,
//   thinning over a few km toward the enemy; our side war-worn (trampled, yellowed, shell holes, ruts),
//   back to green country a few hundred metres behind the line; ragged edges (two noises), the
//   intensity patchy (where the guns fell), a little lighter past the line's ends.
// - Craters: three sizes (R ~4-9 m, 1.5-3.5 m, 0.6-1.4 m), overlapping (each pixel looks at the 2 x 2
//   cells round it per size), warped off round; a bowl and a thrown-up rim of fresh earth, clods
//   sprayed round it, some scorched, some holding muddy water with the sky in it. Their slopes are lit
//   by the sun as the ground is (fb_light: the far wall lit, the near one in shade), each size gone into
//   the painted average before it's a couple of pixels (no shimmer, no pop).
// - Churned mud and dead grass between them, scorch and ash, tyre and track ruts (supply runs up to
//   the line, an old attack's tracks out into no man's land, the lateral track behind the trench).
// - Trenches: a zig-zag fire trench just behind the line (duckboards, revetments, a sandbag parapet,
//   the parados behind, communication trenches back) when the mission doesn't build its own
//   (fb_k.w); an old overrun trench out in no man's land, collapsed and flooded in stretches.

// (the uniforms, fb_line, fb_war: shaders/front_line.gdshaderinc, which terrain_pl.gdshader includes before its vertex stage)

// The craters' result, summed over the sizes: H height (m), G its slope (world xz), and the masks.
struct FbCr {
	float H;
	vec2 G;
	float rim;  // the thrown-up lip (fresh earth)
	float pit;  // inside the bowl (0..1, 1 deepest)
	float spray;  // clods round it
	float wat;  // water in it
	float scorch;  // a scorched halo
	float any;  // inside any crater's reach (0..1)
};

// One size of crater: cells of cs m, a crater in a cell at chance pr, radius r0..r1 (fade: this size's
// share, gone with distance). p: where (warped off round), foot: the pixel's footprint (m).
// The grid is turned (rot) per size and the centres wander over most of the cell, so no lattice shows;
// a crater reaches 1.65 R (its sprayed clods), at most 0.4 of a cell: the 2 x 2 cells nearest hold
// every crater that can touch the pixel.
void fb_layer(inout FbCr o, vec2 p, mat2 rot, float cs, float pr, float r0, float r1, float salt, float wet_p, float fade, float foot) {
	vec2 g = rot * p / cs;
	vec2 ci = floor(g);
	vec2 f = g - ci;
	vec2 off = vec2(f.x < 0.5 ? -1.0 : 0.0, f.y < 0.5 ? -1.0 : 0.0);
	// (far off, where a crater is a few pixels, only the pixel's own cell: its edge cut is lost in them)
	int n = foot * 3.0 > cs * 0.12 ? 1 : 4;
	for (int k = 0; k < n; k++) {
		vec2 c = n == 1 ? ci : ci + off + vec2(float(k & 1), float(k >> 1));
		float h0 = style_hash(c + salt);
		if (h0 >= pr) continue;
		float h1 = fract(h0 * 97.31 + 0.13);
		float h2 = fract(h0 * 57.17 + 0.71);
		float h3 = fract(h0 * 31.73 + 0.37);
		float h4 = fract(h0 * 13.91 + 0.53);
		float R = mix(r0, r1, h1 * h1);
		vec2 d = (g - c - 0.15 - 0.7 * vec2(h2, h3)) * cs;  // (in the turned frame: lengths the same)
		float dl = length(d);
		// (off round: three angular harmonics, ~+-30%)
		float th = atan(d.y, d.x);
		float r = dl / R * (1.0 + 0.16 * sin(3.0 * th + 6.28 * h1) + 0.1 * sin(5.0 * th + 6.28 * h3) + 0.06 * sin(8.0 * th + 6.28 * h4));
		if (r > 1.65) continue;
		float D = R * mix(0.26, 0.42, h4);  // (shell craters: deep for their width)
		// (the bowl a little off the lip's centre, toward where the shell came from)
		float rb = length(d / R - 0.22 * vec2(cos(6.28 * h1), sin(6.28 * h1))) * (r / max(dl / R, 1.0e-3));
		float b = rb < 1.0 ? rb * rb - 1.0 : 0.0;
		float db = rb < 1.0 ? 2.0 * rb : 0.0;
		float x = (r - 0.97) / 0.27;
		// the lip: a spoil fan thrown one way on a third of them, half buried on a quarter
		float fan = h2 > 0.65 ? 1.0 + 1.1 * pow(max(cos(th - 6.28 * h3), 0.0), 2.0) : 1.0;
		float bury = h4 > 0.75 ? smoothstep(-0.3, 0.5, sin(th + 6.28 * h2)) : 1.0;
		float e = exp(-x * x / fan) * (1.0 - smoothstep(1.45, 1.65, r)) * bury;
		float de = e * (-2.0 * x / (0.27 * fan));
		float hr = 0.34 * D;
		float dh = (D * db + hr * de) * fade;
		o.H += (D * b + hr * e) * fade;
		o.G += (dh / R) * (d * rot) / max(dl, 1.0e-3);  // (back to world xz)
		float aa = foot / R + 0.03;
		o.rim = max(o.rim, e * smoothstep(0.72, 0.92, r) * fade);
		o.pit = max(o.pit, -b * fade);
		o.spray = max(o.spray, (1.0 - smoothstep(1.35, 1.65, r)) * smoothstep(0.95, 1.15, r) * fade);
		o.any = max(o.any, (1.0 - smoothstep(1.3, 1.65, r)) * fade);
		if (h4 < wet_p) {
			float wl = mix(0.45, 0.8, h3);
			o.wat = max(o.wat, (1.0 - smoothstep(wl - aa, wl + aa, r)) * fade);
		}
		if (h2 < 0.3) {
			o.scorch = max(o.scorch, (1.0 - smoothstep(1.0, 1.6, r)) * smoothstep(0.6, 0.9, r) * fade);
		}
	}
}

// A trench's profile across it (v: m from its centre line, > 0 toward the enemy): its height (m);
// mask: x the cut (floor and walls), y the parapet (sandbags), z the spoil (parapet's bank + parados).
float fb_trench_h(float v, float wdt, out vec3 mask) {
	float av = abs(v);
	float cut = 1.0 - smoothstep(wdt - 0.2, wdt + 0.2, av);
	float par = v > 0.0 ? smoothstep(wdt - 0.1, wdt + 0.3, v) * (1.0 - smoothstep(wdt + 1.6, wdt + 2.2, v)) : 0.0;
	float x = (v - (wdt + 2.6)) / 2.8;
	float spoil = exp(-x * x);  // (the earth thrown up in front, under the sandbags and past them: ~3 m berms)
	float xb = (v + wdt + 2.2) / 2.4;
	float parados = exp(-xb * xb);
	mask = vec3(cut, par, max(spoil * (1.0 - par), parados));
	return -2.1 * cut + 0.8 * spoil + 0.55 * parados + 0.35 * par;
}

// Its slope across (m / m), from two taps.
float fb_trench_dh(float v, float wdt) {
	vec3 m;
	return (fb_trench_h(v + 0.2, wdt, m) - fb_trench_h(v - 0.2, wdt, m)) / 0.4;
}

// The band painted over col at p (w: how torn up, l: fb_line). Writes the relief's slope for fb_light
// (fbg.xy, fbg.z its weight), and the water. Returns the colour.
// The palette (GPT's critique of the reference, display terms): churned mud 72/59/45, dry lit soil
// 126/100/67, damp hollows 49/43/37, scorch 35/32/29 (never black), dead grass 105/101/55, spared
// green 83/103/48; the band a quarter less saturated than the country round it.
const vec3 FB_MUD = vec3(0.282, 0.231, 0.176);
const vec3 FB_DRY = vec3(0.5, 0.385, 0.235);  // (pass 4: the dry crowns ochre, warmer and brighter than the bowls)
const vec3 FB_DAMP = vec3(0.239, 0.212, 0.165);  // (pass 3: 61/54/42)
const vec3 FB_SCORCH = vec3(0.157, 0.153, 0.133);  // (pass 3: 40/39/34)
const vec3 FB_DEAD = vec3(0.412, 0.396, 0.216);
const vec3 FB_GREEN = vec3(0.325, 0.404, 0.188);

vec3 fb_paint(vec2 p, vec3 l, float w, vec3 col, vec3 grass, vec3 straw, vec3 dirt, vec2 dpx, vec2 dpy, float foot, float far_k,
		float forest, vec3 vw, float wet_k, inout float water, inout vec4 rel, out vec3 fbg, out float cmask) {
	fbg = vec3(0.0);
	cmask = 0.0;
	vec2 fwd = fb_k.yz;
	vec2 rgt = vec2(-fwd.y, fwd.x);
	float wf = w * (1.0 - 0.3 * forest);  // (under the trees a little less: they stand dead there, TREES PAINTERLY)
	// (noise reads, isotropic: no anisotropic taps for what's only a blotch; lod by the footprint)
	float lt = log2(max(foot * 1024.0, 1.0));
	vec4 N1 = textureLod(paint_tex, p / 61.0 + 0.47, max(lt - log2(61.0), 0.0));
	vec4 N2 = textureLod(paint_tex, p / 19.0 + 0.83, max(lt - log2(19.0), 0.0));
	float big_n = l.z;  // (lobes you see from the air, where the barrages fell: a 170 m noise, per vertex)
	float churn_n = style_vnoise(p / 37.0 + 5.9);  // (broad churned patches, 20-60 m)
	// ---- the cover: trampled, yellowed grass (spared olive-green in patches), then churned mud
	float dead = smoothstep(0.25, 0.65, wf + 0.3 * (N1.a - 0.5)) * 0.85;
	vec3 dgrass = mix(FB_DEAD, FB_DEAD * vec3(1.12, 1.06, 0.9), N2.r);
	dgrass = mix(dgrass, FB_GREEN, smoothstep(0.55, 0.75, N1.b * 0.6 + churn_n * 0.4) * 0.75);
	col = mix(col, mix(col, dgrass * mix(0.85, 1.12, N2.a), 0.8), dead);
	// the forest floor where the trees burnt (Props.tree_fate): charred litter and ash, not canopy
	float burnt_floor = forest * smoothstep(0.28, 0.5, w);
	col = mix(col, mix(FB_SCORCH * 1.3, vec3(0.3, 0.27, 0.22), smoothstep(0.4, 0.7, N2.r)) * mix(0.85, 1.15, N1.a), burnt_floor * 0.85);
	float mud_m = smoothstep(0.45, 0.6, wf + 0.3 * (churn_n - 0.5) + 0.25 * (N2.a - 0.5) + 0.35 * (big_n - 0.5));
	// (the clods: the ground's own dirt swatch, already read, as a ratio to its average: ~1)
	vec3 dav = textureLod(swatch, vec3(0.5, 0.5, SW_DIRT), 12.0).rgb;
	float pll = dot(dirt, vec3(0.3, 0.59, 0.11)) / max(dot(dav, vec3(0.3, 0.59, 0.11)), 0.05);
	float tone = clamp(0.5 + 0.55 * (pll - 1.0) + 0.3 * (N2.a - 0.5) + 0.25 * (churn_n - 0.5), 0.0, 1.0);
	vec3 mud = mix(FB_DAMP, FB_MUD, smoothstep(0.1, 0.5, tone));
	mud = mix(mud, FB_DRY * 0.95, smoothstep(0.58, 0.9, tone) * 0.75);
	// dead grass islands left in the mud
	float isl = smoothstep(0.52, 0.64, N2.r * 0.6 + N1.a * 0.4) * (1.0 - 0.5 * smoothstep(0.7, 1.0, wf));
	mud = mix(mud, dgrass * 0.9, isl * 0.8);
	// the dark churned run down the middle of no man's land (drainage, the worst of it), 8-14 m
	float dr = abs(l.x - 380.0 - 70.0 * sin(l.y / 410.0) - 25.0 * sin(l.y / 97.0 + 1.3));
	float drain = (1.0 - smoothstep(4.0, 7.0 + 3.0 * churn_n, dr)) * smoothstep(0.5, 0.8, wf);
	mud = mix(mud, FB_DAMP * 0.85, drain * 0.8);
	col = mix(col, mud, max(mud_m, drain));
	if (relief_on > 0.5 && far_k < 0.999) {
		rel = mix(rel, rlg(p, dpx, dpy, 9.0, SW_DIRT), mud_m * (1.0 - isl));
	}
	// ---- scorch and ash (blobs, more in the band's heart)
	float scn = N2.g * 0.45 + N1.g * 0.55;
	float sc = smoothstep(0.72, 0.82, scn + 0.15 * (wf - 0.7));
	// ---- ruts: supply runs up to the line (and an old attack's tracks out into no man's land), the
	// lateral track behind the trench: 0.5 m ruts, quiet
	float rut = 0.0;
	if (foot < 0.6 && (fb_dbg & 4) == 0) {
		float rfade = 1.0 - smoothstep(0.15, 0.6, foot);
		float k = floor(l.y / 75.0);
		float hk = style_hash(vec2(k, 3.3));
		float smax = mix(-60.0, 900.0, step(0.75, hk) * style_hash(vec2(k, 8.1)));
		if (hk < 0.32 && l.x > -700.0 * (0.5 + style_hash(vec2(k, 5.5))) && l.x < smax) {
			float tc = (k + 0.2 + 0.6 * style_hash(vec2(k, 4.4))) * 75.0 + 9.0 * sin(l.x / 57.0 + hk * 6.0) + 4.0 * sin(l.x / 23.0 + hk * 11.0);
			float rr = abs(abs(l.y - tc) - 1.45);
			rut = max(rut, 1.0 - smoothstep(0.16, 0.28 + foot, rr));
		}
		float lv = l.x + 125.0 + 14.0 * sin(l.y / 90.0) + 5.0 * sin(l.y / 31.0);
		if (abs(lv) < 3.0 && style_vnoise(vec2(l.y / 140.0, 2.0)) > 0.3) {
			float rr = abs(abs(lv) - 1.45);
			rut = max(rut, 1.0 - smoothstep(0.16, 0.28 + foot, rr));
		}
		rut *= rfade * smoothstep(0.05, 0.25, w);
	}
	// ---- trenches (painted relief: a deep dark cut with sharp zig-zag bays and traverses, revetments
	// and duckboards, a sandbag parapet, spoil both sides; cave-ins)
	vec2 tg = vec2(0.0);
	float t_cut = 0.0;
	float t_bag = 0.0;
	float t_spoil = 0.0;
	float t_wat = 0.0;
	for (int ti = 0; ti < ((fb_dbg & 2) == 0 ? 2 : 0); ti++) {
		bool old = ti == 1;
		if (!old && fb_k.w < 0.5) continue;
		float s0 = old ? 520.0 + 40.0 * (style_vnoise(vec2(l.y / 400.0, 7.0)) - 0.5) : -28.0;
		float per = old ? 44.0 : 40.0;  // (bays and traverses ~20 m each)
		float amp = old ? 5.0 : 6.0;
		float ph = l.y / per;
		float tri = abs(fract(ph) - 0.5) * 4.0 - 1.0;  // -1..1
		float zig = amp * clamp(5.0 * tri, -1.0, 1.0);  // (near-square corners)
		float dz = amp * 5.0 * 4.0 / per * (abs(tri) < 0.2 ? 1.0 : 0.0) * sign(fract(ph) - 0.5);
		float v = l.x - s0 - zig;
		if (abs(v) < 10.0) {
			float wdt = old ? 1.2 : 1.55;
			float brk = old ? smoothstep(0.38, 0.48, style_vnoise(vec2(l.y / 60.0, 3.0))) : 1.0 - 0.8 * smoothstep(0.72, 0.78, style_vnoise(vec2(l.y / 23.0, 4.0)));  // (the old one gone in stretches; cave-ins)
			vec3 msk;
			fb_trench_h(v, wdt, msk);
			float thd = fb_trench_dh(v, wdt);
			msk.xy *= brk;
			if (old) {
				msk.y *= 0.25;  // (the bags burst and gone)
				msk.x *= 0.75;  // (half filled in)
			}
			vec2 gv = fwd - dz * rgt;
			tg += thd * brk * (old ? 0.6 : 1.0) * gv;
			t_cut = max(t_cut, msk.x);
			t_bag = max(t_bag, msk.y);
			t_spoil = max(t_spoil, msk.z);
			if (old) t_wat = max(t_wat, msk.x * smoothstep(0.55, 0.65, style_vnoise(vec2(l.y / 35.0, 9.0))));
		}
		// communication trenches back from the fire trench
		if (!old && l.x < s0 && l.x > s0 - 260.0) {
			float k = floor(l.y / 240.0);
			float tc = (k + 0.5) * 240.0 + 20.0 * (style_hash(vec2(k, 1.7)) - 0.5) + 6.0 * sin(l.x / 17.0 + k);
			float u = l.y - tc;
			if (abs(u) < 5.0 && style_hash(vec2(k, 2.9)) < 0.8) {
				vec3 m2;
				fb_trench_h(u, 1.0, m2);
				tg += fb_trench_dh(u, 1.0) * rgt * 0.8;
				t_cut = max(t_cut, m2.x);
				t_spoil = max(t_spoil, m2.z * 0.7);
			}
		}
	}
	// ---- craters (after the trenches: the shells fall on them too). Three uneven populations,
	// clustered by low-frequency noise: small 2-4 m across (~40 a hectare in the heart), medium 6-11 m
	// (~10), large 14-24 m (~1.5); each warped off round.
	FbCr cr = FbCr(0.0, vec2(0.0), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
	vec4 wp = N2.bgra;
	vec2 wq = foot < 2.95 ? vec2(style_vnoise(p / 13.0), style_vnoise(p / 13.0 + 5.3)) - 0.5 : vec2(N1.r, N2.g) - 0.5;  // (only where craters are drawn)
	vec2 pw = p + wq * 4.5;
	vec2 jit = foot < 0.5 ? textureLod(paint_tex, p / 3.3 + 0.2, max(lt - log2(3.3), 0.0)).rg - 0.5 : vec2(0.0);
	float clus = smoothstep(0.25, 0.7, big_n * 0.6 + N1.a * 0.4);  // (where the barrages fell)
	float wet_p = 0.12 + 0.3 * wet_k;  // (12-18% of them hold water)
	// (each size gone into the mottle below before it's ~2 px across)
	float d1 = smoothstep(3.0, 5.0, 6.5 / foot);  // (gone into the mottle by ~1.3 m a pixel)
	if ((fb_dbg & 1) != 0) { d1 = 0.0; }
	if (d1 > 0.0) fb_layer(cr, pw + jit * 1.6, mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96)), 24.0, 0.35 * smoothstep(0.45, 1.0, wf) * (0.3 + clus), 5.5, 9.0, 1.3, wet_p * 1.3, d1, foot);
	float d2 = smoothstep(2.6, 4.6, 3.5 / foot);
	if ((fb_dbg & 1) != 0) { d2 = 0.0; }
	if (d2 > 0.0) fb_layer(cr, pw + wq.yx * 1.6 + jit * 0.9, mat2(vec2(0.6, -0.8), vec2(0.8, 0.6)), 12.0, 0.45 * smoothstep(0.3, 0.95, wf) * (0.3 + clus), 2.2, 4.6, 21.7, wet_p, d2, foot);
	float d3 = smoothstep(5.0, 9.0, 1.5 / foot);  // (the small ones near only: under ~0.25 m a pixel)
	if ((fb_dbg & 1) != 0) { d3 = 0.0; }
	if (d3 > 0.0) fb_layer(cr, pw - wq * 1.2 + jit * 0.35, mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28)), 6.5, 0.3 * smoothstep(0.2, 0.9, wf) * (0.3 + clus), 1.0, 2.5, 41.9, wet_p * 0.5, d3, foot);
	// (far: the craters as a pocked mottle, their average: damp pits and lit rims in irregular blobs)
	float pock = (1.0 - d2) * smoothstep(0.35, 0.85, wf) * (0.4 + 0.6 * clus);
	float pk = N2.r * 0.6 + (wq.x + 0.5) * 0.4;
	// ---- paint it all
	vec3 fresh = FB_DRY * mix(0.88, 1.1, N2.r) * mix(0.9, 1.08, clamp(pll, 0.0, 2.0) * 0.5 + 0.25);  // thrown-up earth
	vec3 pitc = FB_MUD * vec3(0.8, 0.82, 0.84);  // (crater bottoms: damp, only a little darker than the churn)
	col = mix(col, FB_SCORCH * mix(0.85, 1.2, N2.r), sc * 0.6 * smoothstep(0.3, 0.7, wf));
	col = mix(col, vec3(0.36, 0.35, 0.33), sc * smoothstep(0.0, 0.3, 0.8 - scn) * 0.25 * wf);  // (ash at its edge)
	col = mix(col, mix(FB_DAMP, FB_DRY * 0.85, smoothstep(0.35, 0.75, pk)), pock * 0.4 * abs(pk - 0.5) * 2.0);
	// the ruts: damp mud; water standing in stretches
	col = mix(col, FB_DAMP * 1.05, rut * 0.6);
	float rwat = rut * smoothstep(0.72, 0.76, N2.a) * 0.6;
	// the trenches: spoil, sandbags (rows of rounded bags: lit tops, dark seams), the cut
	col = mix(col, vec3(0.41, 0.34, 0.22) * mix(0.85, 1.12, N2.r), t_spoil * 0.85);
	if (t_bag > 0.01) {
		vec2 bq = vec2(l.y / 0.62, (l.x - (fb_k.w > 0.5 ? -28.0 : 520.0)) / 0.34);
		float row = floor(bq.y);
		vec2 bf = fract(vec2(bq.x + 0.5 * mod(row, 2.0), bq.y)) - 0.5;
		float bag = 1.0 - smoothstep(0.32, 0.5, length(bf * vec2(1.0, 1.15)));
		float bfade = 1.0 - smoothstep(0.05, 0.16, foot);
		vec3 burlap = vec3(0.44, 0.39, 0.28) * mix(0.82, 1.1, style_hash(floor(vec2(bq.x + 0.5 * mod(row, 2.0), row))));
		vec3 bc = mix(burlap * 0.5, burlap * (0.85 + 0.3 * bf.y), mix(0.75, bag, bfade));
		col = mix(col, bc, t_bag);
	}
	if (t_cut > 0.01) {
		vec3 cutc = vec3(0.137, 0.137, 0.12);
		// duckboards along the floor, revetment planks on the walls (near only)
		float df = 1.0 - smoothstep(0.04, 0.12, foot);
		float plank = smoothstep(0.35, 0.5, abs(fract(l.y / 0.32) - 0.5) * 2.0);
		cutc = mix(cutc, vec3(0.26, 0.215, 0.157) * mix(0.75, 1.0, plank), 0.6 * df);  // (timber 66/55/40)
		col = mix(col, cutc, t_cut);
	}
	// the craters
	col = mix(col, fresh * mix(0.82, 1.08, wp.a), cr.spray * 0.3 * mix(0.6, 1.0, step(0.5, fract(dot(floor(p / 0.7), vec2(0.37, 0.71))))));
	// (the lip: fresh earth in crumbly clods, broken in places)
	col = mix(col, fresh * mix(0.8, 1.1, smoothstep(0.6, 1.4, pll)), cr.rim * mix(0.4, 0.68, wp.a));
	col = mix(col, mix(FB_MUD, pitc, smoothstep(0.15, 0.9, cr.pit)), smoothstep(0.0, 0.25, cr.pit));
	col = mix(col, FB_SCORCH * 1.2, cr.scorch * 0.5 * (1.0 - cr.rim * 0.5));
	// water: crater pools, the old trench's flooded stretches, the ruts' puddles: muddy, the sky in it
	float wt = max(cr.wat, max(t_wat, rwat));
	if (wt > 0.0) {
		float fres = mix(0.5, 0.92, pow(1.0 - clamp(-vw.y, 0.0, 1.0), 3.0));
		vec3 pool = mix(vec3(0.2, 0.18, 0.14), gp_sky(vw) * 1.08, fres);
		pool *= mix(0.94, 1.06, wp.a);
		col = mix(col, FB_DAMP * 0.85, smoothstep(0.0, 0.3, wt) * 0.6);  // (the wet mud round it)
		col = mix(col, pool, smoothstep(0.35, 0.65, wt));
		water = max(water, smoothstep(0.35, 0.65, wt));
	}
	// (the band a quarter less saturated than the land round it)
	col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))), 0.25 * smoothstep(0.3, 0.8, wf) * (1.0 - water));
	cmask = max(max(cr.pit * 1.5, cr.rim), max(cr.spray * 0.5, cr.wat));
	// the relief, lit in gp_fragment (fb_light): the craters, the trenches; churned lumps between the
	// craters (near only: ~1-4 m clods and heaps)
	vec2 lg = vec2(0.0);
	if (foot < 0.7 && mud_m > 0.01) {
		// churned heaps and hollows, 3-14 m, +-0.4-0.9 m (no groove runs on: all of it noise)
		// (two octaves, the small one turned and warped: short jagged heaps, no ridge runs on)
		mat2 rt = mat2(vec2(0.5, 0.87), vec2(-0.87, 0.5));
		vec2 pq = p + wq * 2.5;
		float h0 = style_vnoise(pq / 6.5) * 0.5 + style_vnoise(rt * pq / 2.6 + 3.3) * 0.5;
		// (its slope from the screen derivatives, as the turf's hummocks: no extra noise)
		vec2 dh = vec2(dFdx(h0), dFdy(h0));
		float det = dpx.x * dpy.y - dpx.y * dpy.x;
		vec2 gh = abs(det) > 1.0e-8 ? vec2(dh.x * dpy.y - dh.y * dpx.y, dh.y * dpx.x - dh.x * dpy.x) / det : vec2(0.0);
		lg = clamp(gh, vec2(-1.5), vec2(1.5)) * 0.8 * mud_m * (1.0 - smoothstep(0.35, 0.7, foot)) * (1.0 - cr.wat);
		// (granular: the clods' own light and dark at 0.4-1.2 m, a few percent)
		col *= 1.0 + 0.09 * (jit.x + jit.y) * mud_m;
		col *= mix(vec3(1.0), mix(vec3(0.9, 0.9, 0.92), vec3(1.14, 1.1, 1.0), h0), mud_m);  // (the heaps' tops drier, warmer and lighter, the hollows damper)  // (the heaps' tops drier and lighter, the hollows damper)
	}
	// debris: splintered planks, sticks and bits of timber lying in the mud (painted, near only; a few
	// per 10 m, each 0.6-2 m)
	if (foot < 0.15) {
		vec2 dc = floor(p / 2.6);
		float hd = style_hash(dc + 77.0);
		if (hd < 0.4 * wf) {
			float an = hd * 41.0;
			vec2 ax = vec2(cos(an), sin(an));
			vec2 q = p - (dc + 0.3 + 0.4 * vec2(fract(hd * 13.1), fract(hd * 7.7))) * 2.6;
			float along = dot(q, ax);
			float across = dot(q, vec2(-ax.y, ax.x));
			float ln = mix(0.3, 1.0, fract(hd * 29.3));
			float wd = mix(0.04, 0.1, fract(hd * 3.7));
			float aa = foot * 0.7;
			float stick = (1.0 - smoothstep(ln - aa, ln + aa, abs(along))) * (1.0 - smoothstep(wd - aa, wd + aa, abs(across)));
			float shade = (1.0 - smoothstep(ln, ln + aa + 0.05, abs(along))) * (1.0 - smoothstep(wd, wd + 0.12, abs(across + 0.08)));
			float df = 1.0 - smoothstep(0.06, 0.15, foot);
			col = mix(col, col * 0.55, shade * 0.6 * df);
			col = mix(col, mix(vec3(0.26, 0.215, 0.157), vec3(0.5, 0.42, 0.3), step(0.0, across)) * (fract(hd * 5.3) < 0.4 ? 0.45 : 1.0), stick * df);
		}
	}
	// (the craters' slopes calmer far off, into the painted ground: ~300 m on)
	fbg = vec3(cr.G * mix(1.0, 0.45, smoothstep(0.3, 0.9, foot)) + tg + lg, 1.0);
	return col;
}

// The band's relief lit by the sun (gp_fragment): the slope g (world xz, dh/dx dh/dz) tilts the ground's
// normal; the light changes by what that does to the sun term (as RELIEF's bumps), a little stronger.
float fb_light(vec3 gn, vec3 sd, vec2 g) {
	vec3 nb = normalize(vec3(gn.x - g.x * gn.y, gn.y, gn.z - g.y * gn.y));
	// (painted: the sun's side of a slope lit, the far side in shade, even with the sun high)
	vec2 sxz = normalize(sd.xz + vec2(1.0e-4));
	float face = dot(nb.xz - gn.xz, sxz);
	return clamp(0.8 * (dot(nb, sd) - dot(gn, sd)) + 0.6 * face, -0.36, 0.32);
}
