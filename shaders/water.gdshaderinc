// WATER v2 (the Developer 2026-10-25, watching the trailer: "still very flat and repeat texture"): the parts the
// zone's sea (sea.gdshader), the naval cinematics' ocean (carrier_ocean.gdshader) and the rivers (terrain_pl.gdshader)
// share, so they move and shine alike.
//   SWELL: a fixed set of long Gerstner waves (world-fixed headings, deep-water speeds), their height and slope; the
//     vertex shader displaces the surface near the camera with them (each wave faded out before the grid gets too
//     coarse for it), the fragment shader lights every pixel with their slope (each faded out once a pixel spans
//     too much of it: no aliasing, the swell's light bands reach the horizon).
//   RIPPLES: assets/terrain/water_v2.png (tools/style/make_water_textures.py: RG a wind-sea's normal, B foam lace,
//     A its height) read at three scales and headings that never line up (61 / 23 / 9.3 m, turned 0 / 117 / 241
//     degrees, drifting their own ways), the finer two domain-warped by a coarse read, all weighted by two very
//     coarse reads (1.9 / 4.7 km, the wind's gust patches and glassy slicks): no repeat to see, near or far.
//   LIGHT: Fresnel (Schlick, water's 2%) of the sky's gradient (the weather's horizon colour to a deeper blue
//     above), the sun's glint (a hard PS2 core, a sheen, sparkle off the finest ripples near the camera; the lobe
//     widening with distance so the sun's path on the sea survives the mipmaps).
//   water_q: 0 the POTATO / LOW path (MODEL DETAIL POTATO or LOW: Sea.water_quality): no displacement, one ripple
//     read, two swell waves; 1 everything.
// Gameplay never reads any of this: the sea's height for every rule is Terrain.sea_level, flat (the swell is a
// few tens of centimetres to a metre or so either way of it, visual only).

uniform sampler2D water_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_q = 1.0;

const int W_N = 5;
// [wavelength m, amplitude share, heading (radians from +z, the travel direction), steepness]
const vec4 W_DEF[5] = vec4[5](
	vec4(142.0, 1.0, 0.0, 0.32),
	vec4(89.0, 0.62, 0.47, 0.34),
	vec4(61.0, 0.42, -0.58, 0.36),
	vec4(41.0, 0.26, 0.21, 0.36),
	vec4(27.0, 0.15, -0.87, 0.34));

// The swell at p (world x, z) at time t, amplitude scale amp; fade_d: the camera's distance (vertex: each wave
// faded out as the grid coarsens); px: a pixel's footprint in metres (fragment: each wave faded out as it
// shrinks under ~4 pixels). Returns (height, d height / dx, d height / dz, the crest factor 0..1); disp gets the
// horizontal (Gerstner) push.
vec4 water_swell(vec2 p, float t, float amp, float fade_d, float px, int n, out vec2 disp) {
	vec4 r = vec4(0.0);
	disp = vec2(0.0);
	float wsum = 0.0;
	for (int i = 0; i < n; i++) {
		vec4 w = W_DEF[i];
		float lam = w.x;
		float k = 6.2831853 / lam;
		float om = sqrt(9.81 * k);
		vec2 d = vec2(sin(w.z), cos(w.z));
		float f = (1.0 - smoothstep(lam * 3.2, lam * 5.2, fade_d)) * (1.0 - smoothstep(lam * 0.07, lam * 0.25, px));
		float a = amp * w.y * f;
		float th = k * dot(d, p) - om * t;
		float s = sin(th);
		float c = cos(th);
		r.x += a * s;
		r.yz += a * k * c * d;
		disp += d * (w.w * 0.5 / k * f * c * min(amp * 1.25, 1.0));  // (toward the crests: sharper crests, broader troughs; the pinches sum under 1: no loops)
		r.w += w.y * f * (s * 0.5 + 0.5);
		wsum += w.y;
	}
	r.w /= max(wsum, 1e-3);
	return r;
}

mat2 water_rot(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

// The ripples' slope (x, z: add to the swell's) at p (world), with time t, near_k (1 close .. 0 far: the finest
// layer), macro (gust 0..1, slick 0..1: water_macro; a slick flattens them), strength (the shallows: less). Returns
// (normal x, normal z: add to the swell's tilt, foam lace 0..1, crest height 0..1). (The rivers flow-map the same tile
// themselves: terrain_pl.gdshader.)
vec4 water_ripples(vec2 p, float t, float near_k, vec2 macro, float strength) {
	if (water_q < 0.5) {
		vec4 a = texture(water_tex, water_rot(0.4) * p / 23.0 + vec2(0.011, 0.017) * t);
		return vec4((a.rg - 0.5) * 0.7 * strength, a.b, a.a);
	}
	// A coarse read warps the finer two (domain warping): the tile's lattice never shows.
	vec4 c0 = texture(water_tex, p / 71.0 + vec2(0.004, 0.009) * t);
	vec2 warp = (c0.ba - 0.5) * vec2(0.9, 0.7);
	vec4 c1 = texture(water_tex, water_rot(2.04) * p / 29.0 + warp * 0.2 + vec2(-0.010, 0.016) * t);
	vec4 c2 = texture(water_tex, water_rot(4.21) * p / 12.7 + warp * 0.3 + vec2(0.021, -0.013) * t);
	float gust = macro.x;
	vec2 n = (c0.rg - 0.5) * 0.55 + (c1.rg - 0.5) * (0.3 + 0.35 * gust) + (c2.rg - 0.5) * (0.12 + 0.3 * gust) * near_k;
	n *= strength * (1.0 - 0.7 * macro.y);
	float foam = c1.b * 0.6 + c2.b * 0.4;
	return vec4(n, foam, c0.a * 0.5 + c1.a * 0.5);
}

// The wind's big patches: (gust: choppier, darker; slick: glassy, more sky). Two very coarse, turned reads.
vec2 water_macro(vec2 p) {
	if (water_q < 0.5) {
		return vec2(0.5, 0.0);
	}
	float m1 = texture(water_tex, water_rot(0.9) * p / 1900.0).a;
	float m2 = texture(water_tex, water_rot(2.7) * p / 4700.0 + 0.37).a;
	float gust = smoothstep(0.3, 0.75, m1 * 0.6 + m2 * 0.4);
	float slick = smoothstep(0.62, 0.8, m2 * 0.7 + (1.0 - m1) * 0.3);
	return vec2(gust, slick);
}

// What the water mirrors along the reflected ray r (world, normalised): the weather's horizon colour (sky) at a
// grazing angle, a deeper blue above (overcast and rain: sky is grey, and so is this).
vec3 water_sky(vec3 r, vec3 sky) {
	float g = clamp(r.y, 0.0, 1.0);
	return mix(sky * 1.04 + vec3(0.02), sky * vec3(0.62, 0.78, 1.02), sqrt(g));
}

// The sun on it: n the surface normal, v toward the camera, l toward the sun (all world); far 0..1 (distance:
// the lobe widens, the sun's path stays); sparkle_k 0..1 (near, rough water: single bright pixels).
vec3 water_sun(vec3 n, vec3 v, vec3 l, float far, float sparkle_k, vec3 tint) {
	vec3 h = normalize(l + v);
	float nh = max(dot(n, h), 0.0);
	float e = mix(420.0, 70.0, far);
	float core = step(0.5, pow(nh, e));
	float sheen = pow(nh, mix(48.0, 14.0, far)) * mix(0.16, 0.22, far);
	float sp = step(0.9975, nh) * sparkle_k;
	return (core * mix(1.15, 0.8, far) + sheen + sp * 0.7) * tint * vec3(1.0, 0.96, 0.88);
}
