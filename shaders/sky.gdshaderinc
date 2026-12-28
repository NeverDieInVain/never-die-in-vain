// The mission sky's body (shaders/sky.gdshader: as it was; shaders/sky_vol.gdshader: SKY QUALITY HIGH, the
// volumetric cumulus, VOL_CLOUDS). Every parameter is the same in both, so scripts/weather.gd swaps the shader
// on its one material.

global uniform vec4 cloud_drift;  // xy: the wind's travel (m, world xz); zw: the camera's world xz
global uniform vec4 wx_flash;  // xyz: toward the strike; w: its brightness now (0: none)
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;  // assets/sky/clouds.png

uniform vec3 top_col : source_color = vec3(0.22, 0.38, 0.64);
uniform vec3 horizon_col : source_color = vec3(0.64, 0.67, 0.7);
uniform vec3 ground_col : source_color = vec3(0.3, 0.3, 0.3);
uniform float sky_curve = 0.18;  // how fast the horizon colour gives way to the top
uniform float haze = 0.12;  // the horizon haze's height (EYEDIR.y)

uniform float cover = 0.35;  // 0 clear .. 1 a solid deck
uniform float cover_mid = 0.2;
uniform float cover_high = 0.3;
uniform vec3 cloud_lit : source_color = vec3(0.95, 0.95, 0.96);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.58, 0.63);
uniform float belly = 0.5;  // how dark the thick parts go (storm: 1)
uniform int layers = 2;
uniform float warp = 0.0;

uniform float sun_disc = 4.0;  // the disc's brightness (x the light colour)
uniform float sun_halo = 0.35;

uniform vec4 smoke[4];  // x: azimuth (rad), y: half width at the foot (rad), z: top (EYEDIR.y), w: darkness (0: none)
uniform vec2 smoke_lean = vec2(0.0);  // the wind across the view (rad per unit of height)
uniform vec3 smoke_col : source_color = vec3(0.24, 0.22, 0.21);
uniform vec3 fire_col : source_color = vec3(1.0, 0.45, 0.15);

// SKY STYLE PAINTERLY (scripts/sky_style.gd: SkyStyle.sky): the low deck as big fair-weather
// cumulus with crisp, billowing edges, lit on the sun's side and in cool blue shade on the other (a
// second tap toward the sun: where the cloud is thicker that way, this side is in its shadow), the
// shading stepped like an anime background at paint_shade 1. 0: the sky as it was.
uniform float paint = 0.0;
uniform float paint_shade = 1.0;
uniform float bank = 1.0;
uniform float sunset = 0.0;  // SKY STYLE dusk: the glow by direction (1 a sunset)
uniform vec3 glow_col : source_color = vec3(1.0, 0.55, 0.28);  // the sunset's horizon glow  // the horizon cumulus bank (0: SKY STYLE's painted cards stand in for it)
uniform vec3 shade_col : source_color = vec3(0.64, 0.71, 0.84);
uniform float stars = 0.0;  // TIME OF DAY: a clear night's (Weather.FX)

// The horizon's cumulus bank (PAINTERLY): sampled by angle round the horizon (magnified: level 0, no
// derivatives across the angle's wrap).
float cumulus0(vec2 p) {
	vec4 a = textureLod(clouds, p, 0.0);
	vec4 b = textureLod(clouds, p * 3.1 + vec2(0.37, 0.71), 0.0);
	return a.r * 0.6 + a.b * 0.4 - (b.g - 0.5) * 0.3;
}

float cumulus(vec2 p) {
	vec4 a = texture(clouds, p);
	vec4 b = texture(clouds, p * 3.1 + vec2(0.37, 0.71));
	float c = texture(clouds, p * 7.3 + vec2(0.11, 0.53)).r;
	return a.r * 0.6 + a.b * 0.4 - (b.g - 0.5) * 0.3 - (c - 0.5) * 0.08;
}

float layer(vec2 p, float cov, float soft, out float thick) {
	vec4 a = texture(clouds, p);
	vec4 b = texture(clouds, p * 3.1 + vec2(0.37, 0.71));
	float n = a.r * 0.62 + a.b * 0.38 - (b.g - 0.5) * 0.3;
	float lo = 1.0 - cov;
	thick = smoothstep(lo, lo + 0.45, n);
	return smoothstep(lo, lo + soft, n);
}

#ifdef VOL_CLOUDS
// SKY QUALITY HIGH (Game.GFX "sky", shaders/sky_vol.gdshader): the low deck as volumetric cumulus, ray-marched through
// a slab above the camera (36 steps, staggered per pixel; only where the sky shows: the land hides the rest), lit toward the sun
// (three taps along it: dark bases, bright tops, a silver lining round the sun), drifting with cloud_drift, the far ones
// fading into the horizon haze. The field is the ground's cloud shadow's own noise (weather.gdshaderinc
// wx_cloud_shade: the same tile, mapping and drift), so each cloud sits over its shadow. Fair: separate domed cumulus
// with billowing tops; vol_gloom 1: one heavy deck with a lumpy, darker base. GPU only (no nodes, no script per frame).
uniform float vol_cover = 0.4;  // cumulus cover 0..1 (the ground's cloud shadows use the same threshold)
uniform float vol_base = 1500.0;  // the slab's floor, m above the camera
uniform float vol_depth = 1400.0;  // its thickness, m
uniform float vol_gloom = 0.0;  // 0 fair cumulus .. 1 an overcast deck
uniform float vol_sigma = 0.009;  // extinction per m in full cloud
uniform float vol_far = 0.00005;  // the haze over far clouds, per m
uniform float vol_cirrus = 0.0;  // the high cirrus' cover (0: none)
uniform sampler3D billows : filter_linear_mipmap, repeat_enable;  // assets/sky/billows3d.png (tools/bake_billow_noise3d.py): round 3D lobes, 3 sizes
uniform float vol_billow = 0.0;  // fair cumulus' cauliflower billows (0: the soft lobes, dusk and grey skies)
uniform float vol_jit = 1.0;  // the steps staggered per pixel (0: none)

// The cloud field: xz world m (the drift in), h 0..1 up through the slab, detail 0..1 (the billows; out with distance:
// the noise has no mipmaps). Density 0..1.
float vol_den(vec2 xz, float h, float detail, float lod) {
	if (h < 0.0 || h > 1.0) return 0.0;
	vec2 uv = xz / 9000.0;
	vec4 a = textureLod(clouds, uv, 0.0);
	float n = a.r * 0.62 + a.b * 0.38;  // (= wx_cloud_shade's)
	float lo = 1.0 - vol_cover;
	float c = (n - lo) / max(1.0 - lo, 0.2);  // 0 at a cloud's edge .. 1 its heart
	if (c <= 0.0) return 0.0;
	// domes: the top rises toward the heart, some towers taller than others; a flat base (fair) or a lumpy one (gloom)
	float top = sqrt(clamp(c * 1.5, 0.0, 1.0)) * (0.5 + 0.5 * a.g);
	top = mix(top, 0.72 + 0.28 * clamp(c, 0.0, 1.0), vol_gloom);
	float bot = vol_gloom * clamp(1.0 - c * 1.6, 0.0, 1.0) * 0.45;  // (a deck's base: hanging lumps under its thick parts)
	float shape = clamp((top - h) * 3.5, 0.0, 1.0) * clamp((h - bot) * 10.0, 0.0, 1.0);
	shape *= mix(1.0, smoothstep(0.0, 0.45, c), vol_billow);  // (fair: a wider soft rim round each cloud for the billows to bite into)
	if (shape <= 0.0 || detail <= 0.0) return shape;
	// billows: a finer tap whose pattern shifts with height (towers, not extruded blobs), eating the tops more than
	// the bases
	vec4 b = textureLod(clouds, uv * 5.3 + vec2(0.37, 0.71) + vec2(h * 0.23, h * 0.15), 0.0);
	float f = textureLod(clouds, uv * 17.0 + vec2(0.61, 0.17) + vec2(h * 0.41, -h * 0.29), 0.0).b;  // (the small cauliflower billows)
	float e = b.g * 0.4 + b.r * 0.25 + f * 0.35 * detail * (1.0 - vol_billow);
	float er = detail * (0.4 + 0.5 * h) * (1.0 - 0.5 * vol_gloom);
	float dd = clamp((shape - e * er) / max(1.0 - e * er, 0.05), 0.0, 1.0);
	if (vol_billow > 0.0) {
		// cauliflower (fair cumulus): round 3D lobes (three sizes, ~320 m / 160 m / 80 m) eating the
		// cloud's edge into stacked billows with creases between them; most on the upper sides and the tops
		vec4 w = textureLod(billows, vec3(xz.x, h * vol_depth, xz.y) / 1600.0, lod);
		float wb = w.r * 0.5 + w.g * 0.32 + w.b * 0.18 * detail;
		float ke = vol_billow * detail * (0.7 + 0.9 * smoothstep(0.0, 0.6, h));
		float cr = (1.0 - wb) * ke;
		dd = clamp((dd - cr) / max(1.0 - cr, 0.05), 0.0, 1.0);
	}
	return smoothstep(0.0, mix(0.45, 0.3, vol_billow * detail), dd);  // (firmer billow edges; firmer still on fair cumulus)
}

// The march: rgb the clouds' light (premultiplied, the far haze in), a the sky's transmittance through them.
vec4 vol_march(vec3 d, vec3 sund, float sd, vec2 cam, vec2 dr, vec3 lit, vec3 shade, vec3 dark, vec3 hz, float jit) {
	float y = max(d.y, 0.03);
	float t0 = vol_base / y;
	float tmax = 42000.0;
	if (t0 > tmax) return vec4(0.0, 0.0, 0.0, 1.0);
	float t1 = min(min((vol_base + vol_depth) / y, tmax), t0 + 5000.0);  // (low rays: the first 5 km through the slab, finer steps; the rest is haze)
	const int N = 36;
	float dt = (t1 - t0) / float(N);
	jit = mix(0.5, jit, 1.0 - 0.7 * smoothstep(5000.0, 20000.0, t0));  // (less grain on the far ones: the haze hides their steps)
	float T = 1.0;
	vec3 acc = vec3(0.0);
	vec3 ls = vec3(sund.x, sund.y / vol_depth, sund.z);  // (the sun's way in slab units: xz m, h per m)
	float ph = 0.6 + 0.9 * pow(sd, 16.0) + 1.2 * pow(sd, 90.0) + vol_billow * 1.2 * pow(sd, 4.0);  // forward scattering: the silver lining toward the sun (fair: a wider glow)
	for (int i = 0; i < N; i++) {
		float t = t0 + (float(i) + jit) * dt;
		float h = (y * t - vol_base) / vol_depth;
		vec2 xz = cam + d.xz * t + dr;
		float detail = 1.0 - smoothstep(9000.0, 26000.0, t);
		float lod = max(log2(t / 6000.0), 0.0);  // (the billows' mip for a pixel this far off: no shimmer)
		float den = vol_den(xz, h, detail, lod);
		if (den > 0.004) {
			// the sun's light reaching this point: two taps along it
			float o = vol_den(xz + ls.xz * 90.0, h + ls.y * 90.0, detail, lod) * 90.0
				+ vol_den(xz + ls.xz * 300.0, h + ls.y * 300.0, detail * 0.5, lod + 1.0) * 210.0
				+ vol_den(xz + ls.xz * 700.0, h + ls.y * 700.0, 0.0, 0.0) * 400.0;
			float od = o * vol_sigma * (3.0 + 0.8 * vol_gloom);
			float sunl = exp(-od) * ph + exp(-od * 0.12) * (0.1 + 0.3 * vol_billow);  // direct + a little multiple scattering in the cores
			// the sky's light: dark under the base, the painted cool shade higher up
			vec3 amb = mix(dark, shade, smoothstep(0.0, mix(0.7, 0.45, vol_gloom), h)) * (1.0 + vol_billow * 0.4 * pow(sd, 3.0));  // (fair: the shade lit up toward the sun, the glow through thin cloud)
			vec3 s = mix(amb, lit * 1.06, clamp(sunl, 0.0, 1.0)) + lit * max(sunl - 1.0, 0.0) * 0.45;
			if (vol_billow > 0.0) {
				// cauliflower shading: each lobe's heart catches more light, the creases between lobes darker
				vec4 w = textureLod(billows, vec3(xz.x, h * vol_depth, xz.y) / 1600.0, lod);
				float wb = w.r * 0.45 + w.g * 0.35 + w.b * 0.2;
				s *= mix(1.0, 0.5 + 0.62 * smoothstep(0.15, 0.8, wb), vol_billow * detail * (0.4 + 0.6 * smoothstep(0.0, 0.5, h)));
			}
			s = mix(s, hz, 1.0 - exp(-t * vol_far));  // aerial perspective: far clouds into the haze
			float a = 1.0 - exp(-den * vol_sigma * dt);
			acc += T * a * s;
			T *= 1.0 - a;
			if (T < 0.015) break;
		}
	}
	float fade = smoothstep(-0.02, 0.05, d.y);
	return vec4(acc * fade, mix(1.0, T, fade));
}
#endif

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	float c = clamp(1.0 - acos(clamp(y, -1.0, 1.0)) / (PI * 0.5), 0.0, 1.0);
	vec3 col = mix(horizon_col, top_col, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	if (y < 0.0) {
		col = mix(horizon_col, ground_col, smoothstep(0.0, -0.35, y));
	}
	if (stars > 0.0 && y > 0.02 && !AT_CUBEMAP_PASS) {
		vec3 q = d * 85.0;
		vec3 id = floor(q);
		vec3 h3 = fract(id * vec3(0.1031, 0.1030, 0.0973));
		h3 += dot(h3, h3.yxz + 33.33);
		h3 = fract((h3.xxy + h3.yxx) * h3.zyx);
		float st = step(0.955, h3.x) * (1.0 - smoothstep(0.05, 0.14, length(fract(q) - 0.25 - 0.5 * h3.yzx)));
		col += vec3(0.75, 0.85, 1.0) * st * (0.12 + 0.7 * h3.z * h3.z) * stars * smoothstep(0.02, 0.3, y);
	}
	float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
	if (sunset > 0.0 && y > -0.05) {
		// warm round the sun and low toward it; the horizon away from it a dusky mauve; overhead stays
		// the deep top colour
		vec2 hd = normalize(d.xz + vec2(1.0e-5, 0.0));
		vec2 hs = normalize(LIGHT0_DIRECTION.xz + vec2(1.0e-5, 0.0));
		float toward = dot(hd, hs) * 0.5 + 0.5;
		float low = 1.0 - smoothstep(0.0, 0.35, y);
		vec3 far_h = vec3(0.46, 0.38, 0.52);
		vec3 hz = mix(far_h, glow_col, pow(max(toward, 0.0), 2.2));  // (max: dot() a hair under -1 straight away from the sun made pow() a NaN, and the glow bloomed it into a column of white balls)
		col = mix(col, hz, low * low * sunset);
		col += glow_col * pow(sd, 6.0) * 0.45 * sunset;
	}
	vec3 sunc = LIGHT0_COLOR * LIGHT0_ENERGY;
	// The halo round the sun (more of it through haze, less through a solid deck).
	col += sunc * (pow(sd, 10.0) * 0.12 + pow(sd, 120.0) * 0.35) * sun_halo * (1.0 - 0.7 * cover);
	float cl = 0.0;
	if (AT_CUBEMAP_PASS) {
		// The radiance: the clouds' average tint only (no drift: rebuilt only when the weather changes).
		cl = clamp(cover * 0.85, 0.0, 1.0) * smoothstep(-0.02, 0.15, y);
		col = mix(col, mix(cloud_lit, cloud_dark, belly * cover), cl);
	} else if (y > -0.02) {
		float h = max(y, 0.035);
		vec2 dir = d.xz / h;
		vec2 cam = cloud_drift.zw;
		vec2 dr = cloud_drift.xy;
		float fade = smoothstep(0.0, 0.16, y);  // dissolving into the haze toward the horizon
#ifndef VOL_CLOUDS
		// Low deck: 1.6 km up, one tile 9 km.
		vec2 p1 = (cam + dir * 1600.0 + dr) / 9000.0;
		if (warp > 0.0) {
			vec4 w = texture(clouds, p1 * 0.35 + vec2(0.13, 0.29));
			p1 += (w.ag - 0.5) * warp;
		}
		float t1;
		float d1 = layer(p1, cover, 0.22, t1);
		float lit1 = 1.0;
		if (paint > 0.0) {
			// Cumulus: one density, a crisp billowing edge, the sun's side lit.
			float lo = 1.0 - cover;
			vec2 pc = p1 * 0.62 + vec2(0.21, 0.13);  // (bigger clouds than the classic deck)
			float n0 = cumulus(pc);
			vec2 so = normalize(LIGHT0_DIRECTION.xz + vec2(1.0e-4, 0.0)) * 0.018;
			float ns = cumulus(pc + so);
			float e = 0.008 + 0.03 * (1.0 - fade);  // (softer toward the haze)
			d1 = mix(d1, smoothstep(lo - e, lo + e + 0.02, n0), paint);
			t1 = mix(t1, smoothstep(lo, lo + 0.4, n0), paint);
			float l = n0 - ns + 0.006 - 0.11 * smoothstep(lo + 0.06, lo + 0.36, n0);
			lit1 = mix(smoothstep(-0.06, 0.05, l), smoothstep(-0.004, 0.004, l), paint_shade);
		}
#endif
		// Mid layer: thinner and higher, faster.
		float t2;
		float d2 = layer((cam + dir * 4200.0 + dr * 1.6) / 16000.0 + vec2(0.5, 0.2), cover_mid, 0.35, t2) * 0.75;
		vec3 c2 = mix(cloud_lit, cloud_dark, 0.35 * belly * t2);
		col = mix(col, c2 * (1.0 + 0.25 * pow(sd, 6.0)), d2 * fade);
#ifdef VOL_CLOUDS
		// Fair weather: the sky warmer low toward the sun (the haze lit from behind).
		col += sunc * vec3(1.0, 0.86, 0.66) * pow(sd, 5.0) * (1.0 - smoothstep(0.0, 0.25, y)) * 0.16 * (1.0 - vol_gloom);
		// Cirrus: fine ice streaks high up, along the wind, bright toward the sun.
		if (vol_cirrus > 0.0) {
			vec2 q = (cam + dir * 9000.0 + dr * 2.4) / vec2(26000.0, 6500.0);
			float s1 = texture(clouds, q + vec2(0.7, 0.1)).g;
			float s2 = texture(clouds, q * vec2(3.0, 5.0) + vec2(s1 * 0.15, 0.3)).r;
			float wsp = smoothstep(1.0 - vol_cirrus, 1.4 - vol_cirrus, s1 * 0.75 + s2 * 0.25) * s2 * s2;
			col = mix(col, cloud_lit * (1.0 + 0.9 * pow(sd, 5.0)), wsp * 0.4 * fade);
		}
		// The sun's disc (behind the cumulus below), a little darker at its rim.
		col += sunc * sun_disc * smoothstep(0.99984, 0.99992, sd) * (0.75 + 0.25 * smoothstep(0.99988, 0.99998, sd)) * step(0.0, y);
		// The cumulus over it all.
		vec3 vlit = cloud_lit * mix(vec3(1.0), LIGHT0_COLOR / max(max(LIGHT0_COLOR.r, LIGHT0_COLOR.g), max(LIGHT0_COLOR.b, 0.01)), 0.6);  // (the sun's own tint: an afternoon's gold)
		vec3 vshade = mix(mix(mix(cloud_lit, cloud_dark, 0.5), shade_col * 0.72, paint), cloud_lit * 1.05, vol_gloom);
		vec3 vdark = mix(mix(cloud_dark, shade_col * 0.36, paint), cloud_dark * 0.78, vol_gloom);
		if (sunset > 0.0) {
			// a sunset's clouds: gold only toward the sun, dusky violet-grey away from it
			vec2 hd1 = normalize(d.xz + vec2(1.0e-5, 0.0));
			vec2 hs1 = normalize(LIGHT0_DIRECTION.xz + vec2(1.0e-5, 0.0));
			float tw = smoothstep(0.2, 0.95, dot(hd1, hs1) * 0.5 + 0.5);
			vlit = mix(vlit * vec3(0.62, 0.6, 0.78), vlit, tw * sunset);
			vshade = mix(vshade * vec3(0.8, 0.78, 0.92), vshade, tw * sunset);
		}
		float jit = mix(0.5, fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))), vol_jit);  // (the steps staggered per pixel: no slicing)
		vec4 v = vol_march(d, LIGHT0_DIRECTION, sd, cam, dr, vlit, vshade, vdark, horizon_col, jit);
		col = col * v.a + v.rgb;
		cl = 1.0 - v.a;
		if (wx_flash.w > 0.0) {
			float fl = pow(max(dot(d, normalize(wx_flash.xyz)), 0.0), 3.0);
			col += vec3(0.75, 0.8, 1.0) * wx_flash.w * (0.25 + 1.4 * fl * (0.3 + cl)) * (0.4 + 0.6 * cl);
		}
#else
		if (layers > 2) {
			// High wisps: streaked along the wind.
			vec2 q = (cam + dir * 9000.0 + dr * 2.4) / vec2(30000.0, 7000.0);
			float wsp = smoothstep(1.0 - cover_high, 1.25 - cover_high, texture(clouds, q + vec2(0.7, 0.1)).g * 0.7 + texture(clouds, q * 4.0).r * 0.3);
			col = mix(col, cloud_lit * 1.05, wsp * 0.45 * fade * (1.0 - d1));
		}
		// The low deck in front: dark bellies where it's thick, the rim lit toward the sun.
		vec3 c1 = mix(cloud_lit, cloud_dark, clamp(t1 * belly * 1.3, 0.0, 1.0));
		if (paint > 0.0) {
			// Three tones: cool blue-grey in the shade, a white body, warm ivory on the thin sunlit edges.
			vec3 cs = shade_col * mix(vec3(1.0), cloud_dark / max(cloud_lit, vec3(0.05)), clamp(belly * 1.2 - 0.3, 0.0, 1.0));
			vec3 cl = mix(cloud_lit, cloud_lit * vec3(1.03, 1.0, 0.92), (1.0 - t1) * lit1);
			c1 = mix(c1, mix(cs, cl, lit1), paint);
		}
		c1 += sunc * pow(sd, 8.0) * (1.0 - t1) * 0.5 * (1.0 - cover * 0.6) * (1.0 - 0.6 * paint);
		if (sunset > 0.0) {
			// a sunset's deck: gold only toward the sun, dusky violet-grey away from it
			vec2 hd1 = normalize(d.xz + vec2(1.0e-5, 0.0));
			vec2 hs1 = normalize(LIGHT0_DIRECTION.xz + vec2(1.0e-5, 0.0));
			float tw = smoothstep(0.2, 0.95, dot(hd1, hs1) * 0.5 + 0.5);
			c1 = mix(c1 * vec3(0.62, 0.6, 0.78), c1, tw * sunset);
		}
		cl = d1 * fade;
		col = mix(col, c1, cl);
		// Lightning: the bellies lit from inside round the strike.
		if (wx_flash.w > 0.0) {
			float fl = pow(max(dot(d, normalize(wx_flash.xyz)), 0.0), 3.0);
			col += vec3(0.75, 0.8, 1.0) * wx_flash.w * (0.25 + 1.4 * fl * (0.3 + t1));
		}
#endif
	}
	// PAINTERLY: a bank of cumulus along the horizon, over the mountains (lit tops, cool shaded bases).
	if (paint > 0.0 && bank > 0.0 && !AT_CUBEMAP_PASS && y > -0.01 && y < 0.22) {
		float az = atan(d.x, -d.z);
		vec2 bp = vec2(az / 6.2832 * 7.0, y * 3.2 + 0.13);  // (7 whole tiles round: no seam)
		float nb = cumulus0(bp);
		float hb = smoothstep(0.0, 0.16, y);  // fewer and smaller as they rise
		float lo2 = 0.56 + 0.32 * hb + 0.25 * (1.0 - cover);
		float db = smoothstep(lo2, lo2 + 0.04, nb) * smoothstep(-0.01, 0.015, y);
		float lb = smoothstep(-0.02, 0.03, cumulus0(bp + vec2(0.0, -0.012)) - nb + 0.01);
		vec3 cb = mix(shade_col, cloud_lit * vec3(1.03, 1.0, 0.94), lb);
		col = mix(col, mix(cb, horizon_col, 0.3), db * paint * (1.0 - cl));
	}
	// The sun's disc, behind the clouds.
#ifdef VOL_CLOUDS
	if (AT_CUBEMAP_PASS)  // (the full pass drew it under the cumulus)
#endif
	col += sunc * sun_disc * smoothstep(0.99984, 0.99992, sd) * (1.0 - cl * 0.97) * step(0.0, y);
	// The horizon haze: the far land and the sky meet in the fog's colour.
	col = mix(col, horizon_col, (1.0 - smoothstep(-0.01, haze, y)) * 0.85);
	// War smoke on the horizon: columns from fires beyond the hills, leaning on the wind.
	if (!AT_CUBEMAP_PASS && y > -0.02 && y < 0.5) {
		float az = atan(d.x, -d.z);
		for (int i = 0; i < 4; i++) {
			vec4 s = smoke[i];
			if (s.w <= 0.0) continue;
			float k = clamp(y / s.z, 0.0, 1.2);
			float da = az - s.x - smoke_lean.x * k * s.z * 6.0;
			da = mod(da + PI, 2.0 * PI) - PI;
			float w = s.y * (1.0 + 4.0 * k * k);
			if (abs(da) > w * 1.3) continue;
			vec2 sp = vec2(da / w * 0.18 + float(i) * 0.31, y * 7.0 - cloud_drift.x * 0.0004 - float(i) * 0.17);
			float n = texture(clouds, sp).b * 0.65 + texture(clouds, sp * 2.3).g * 0.35;
			float prof = 1.0 - smoothstep(0.35, 1.0, abs(da) / w + (n - 0.5) * 0.7);
			float top = 1.0 - smoothstep(0.55, 1.0, k + (n - 0.5) * 0.3);
			float a = prof * top * s.w * smoothstep(-0.02, 0.0, y);
			vec3 sc = mix(smoke_col, horizon_col, 0.15 + 0.3 * k) * (0.75 + 0.5 * n);
			sc += fire_col * (1.0 - smoothstep(0.0, 0.08, k)) * 0.8 * s.w;  // the fire's glow at the foot
			col = mix(col, sc, a);
		}
	}
	COLOR = col;
}
