shader_type spatial;
render_mode unshaded, cull_disabled;

// The sea (scripts/sea.gd): a clipmap of rings at the zone's sea level, opaque, PS2-era, painterly. WATER v2
// (shaders/water.gdshaderinc, the Developer 2026-10-25: "still very flat and repeat texture"):
//   a swell of long Gerstner waves moving the surface near the camera (dying out in the shallows and against a
//   ship's side), its slope lighting every pixel out to the horizon; ripples from three crossed, warped reads
//   of the water tile under the wind's big gust patches and glassy slicks (no repeat to see);
//   colour by the depth of water over the seabed (the heightmap: no depth texture, no screen reads), the sea
//   paler and greener on the crests; the sky's gradient reflected by Fresnel; the sun's glint and sparkle;
//   the surf: a lace of foam at the water's edge and bands of it rolling in; whitecaps in the gusts;
//   the ships (Sea.hull: up to 4): foam round the hull, a bow wave, the Kelvin wake's arms and the churned
//   wake astern, scaled by their speed.
// water_q 0 (POTATO / LOW): flat (no displacement), one ripple read, two swell waves' light, no whitecaps.
// SEA SKY (sea_sky.gdshaderinc, the Developer 2026-11-14 "better sea water"; sky_refl 1 and water_q 1: MODEL DETAIL above
// LOW with the shader sky, SKY / WEATHER FX MEDIUM up): the real sky mirrored (its gradient, a dusk's glow, the cloud
// deck carried along the reflected ray), the reflection not dimmed by the land's light tint, the glint only where the
// sun shows through the deck, the ground's cloud shadows drifting over the water, a fourth finer ripple read close up,
// the rain's stipple close up, and the surf zone's milkier water near the beach (the shore's foam: as before). Otherwise
// the sea exactly as before (POTATO / LOW: water_q 0, untouched).
// Gameplay: the sea is Terrain.sea_level, flat: this only draws it. Fog: the scene's.

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/water.gdshaderinc"
#include "res://shaders/sea_sky.gdshaderinc"  // (SEA SKY: the mirrored sky, cloud deck and glint off the mission sky's numbers)

global uniform vec4 wx_ground;  // (weather.gdshaderinc's: x the rain; SEA SKY stipples the water close up with it)
global uniform vec4 cloud_shade;  // (weather.gdshaderinc's: the ground's cloud shadows; SEA SKY lays them on the water too)

uniform float sea_level = 0.0;
uniform float wave_k = 1.0; // this surface's share of the swell (the dam's reservoir: a little)
uniform float waves = 0.5; // the zone's swell (m: the biggest wave's amplitude is ~1.6x this)
uniform vec3 deep_col = vec3(0.07, 0.14, 0.18);
uniform vec3 shallow_col = vec3(0.16, 0.33, 0.32);
uniform vec3 sky_col = vec3(0.6, 0.64, 0.68);
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform vec3 foam_col = vec3(0.86, 0.88, 0.86);
uniform sampler2D ripple_tex : filter_nearest_mipmap, repeat_enable; // (unused since WATER v2: kept for old callers)
// The ships (Sea.hull): xy world x / z, zw the way she's heading (unit); speed m/s, half beam, half length.
uniform int hull_n = 0;
uniform vec4 hull_a[4];
uniform vec4 hull_b[4];

// The swell's slope lights the surface this much more than it moves it (painterly: the long waves read as bands of
// light and dark to the horizon, the geometry stays gentle).
const float SWELL_LIGHT = 2.8;

varying vec2 wxz;
varying float vdepth;
varying float vamp; // the swell's amplitude here (the shallows and a ship's side calm it)
varying float vslope; // the seabed's slope here (near the shore: how far the waterline is)
varying vec3 wpos;

// How calm a hull keeps the sea right against her side (1 clear of her).
float hull_calm(vec2 p) {
	float c = 1.0;
	for (int i = 0; i < hull_n; i++) {
		vec2 rel = p - hull_a[i].xy;
		vec2 q = vec2(dot(rel, vec2(-hull_a[i].w, hull_a[i].z)) / hull_b[i].y, dot(rel, hull_a[i].zw) / hull_b[i].z);
		c = min(c, mix(0.25, 1.0, smoothstep(1.0, 2.2, length(q))));
	}
	return c;
}

// The ships at p: x foam (round the hull, the bow wave, the Kelvin arms, the churn's broken white), y the churned,
// aerated water astern (paler, greener: not foam).
vec2 hull_foam(vec2 p, float lace) {
	float fo = 0.0;
	float aer = 0.0;
	for (int i = 0; i < hull_n; i++) {
		vec2 dir = hull_a[i].zw;
		vec2 rel = p - hull_a[i].xy;
		float sp = clamp(hull_b[i].x / 6.0, 0.0, 1.0);
		float hw = hull_b[i].y;
		float hl = hull_b[i].z;
		if (dot(rel, rel) > (hl * 12.0 + 120.0) * (hl * 12.0 + 120.0)) continue;
		float along = dot(rel, dir);
		float across = abs(dot(rel, vec2(-dir.y, dir.x)));
		float t = clamp(along / hl, -1.0, 1.0);
		// (a ship's plan, not an oval: straight sides, the bow drawing in to a point; the Developer 2026-11-09: the ring "looks weird")
		float hwa = hw * (t > 0.4 ? pow(max(1.0 - (t - 0.4) / 0.6, 0.0), 0.75) : 1.0) + 0.1;
		float d = across - hwa + (lace - 0.5) * 1.4;  // (a ragged edge)
		float bow = smoothstep(0.2, 1.0, t);
		// lapping round the hull: at rest thin and broken, a real wash only under way, heavier at the bow
		float still = mix(smoothstep(0.4, 0.8, lace) * 0.62, 0.75 + 0.25 * sp, sp);
		fo = max(fo, (1.0 - smoothstep(0.0, 0.8 + (3.0 + 5.0 * bow) * sp, d)) * step(-0.5, d) * step(abs(along), hl + 0.5) * still);
		// the Kelvin arms from the bow (19.5 degrees)
		float zb = hl - along;
		if (zb > 0.0 && sp > 0.0) {
			float arm = hw * 0.6 + zb * 0.36;
			float w = 1.2 + zb * 0.018;
			fo = max(fo, (1.0 - smoothstep(0.0, w, abs(across - arm))) * (1.0 - smoothstep(30.0, 9.0 * hl, zb)) * 0.85 * sp * (0.4 + 0.9 * lace));
		}
		// astern: a fan of churned water, broken white close behind her, fraying out and fading
		float za = -along - hl * 0.8;
		if (za > -4.0 && sp > 0.0) {
			float w = hw * 1.1 + za * 0.07;
			float ch = (1.0 - smoothstep(w * 0.35, w, across + (lace - 0.5) * w * 0.5)) * (1.0 - smoothstep(20.0, 12.0 * hl, za)) * sp;
			aer = max(aer, ch);
			fo = max(fo, ch * smoothstep(0.6, 0.15, za / (6.0 * hl)) * smoothstep(0.25, 0.7, lace + 0.3 * (1.0 - smoothstep(0.0, 1.5 * hl, za))));
		}
	}
	return vec2(fo, aer);
}

// THE LAP (the Developer 2026-11-13: "waves that gently lap the shore"): in the shallows the water rises and falls by up to
// LAP_H m, quick up and slow back (a run-up and its backwash, LAP_T s), its phase drifting along the shore so it never laps
// all at once; over a beach's gentle slope the waterline runs metres up the sand and back. 0 in deep water. Looks only: the
// sea for gameplay is still Terrain.sea_level, flat.
const float LAP_H = 0.3;
const float LAP_T = 7.0;
float lap(vec2 p, float depth) {
	float k = 1.0 - smoothstep(1.5, 9.0, depth);
	if (k <= 0.0) {
		return 0.0;
	}
	float ph = fract(TIME / LAP_T + 0.6 * sin(p.x * 0.0071 + p.y * 0.0023) + 0.0011 * p.x);
	float up = smoothstep(0.0, 0.22, ph) * (1.0 - smoothstep(0.22, 1.0, ph));
	return LAP_H * up * k;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wxz = wp.xz + origin_xz;
	vdepth = sea_level - terrain_base(wxz);
	vamp = waves * 1.9 * wave_k * smoothstep(0.3, 5.0, vdepth);
	vslope = 1.0;
	if (vdepth < 40.0) {
		vec2 g = vec2(terrain_base(wxz + vec2(20.0, 0.0)) - terrain_base(wxz - vec2(20.0, 0.0)), terrain_base(wxz + vec2(0.0, 20.0)) - terrain_base(wxz - vec2(0.0, 20.0)));
		vslope = length(g) / 40.0;
	}
	if (hull_n > 0) {
		vamp *= hull_calm(wxz);
	}
	VERTEX.y = sea_level + lap(wxz, vdepth);
	if (water_q > 0.5 && vamp > 0.0) {
		vec2 disp;
		vec4 s = water_swell(wxz, TIME, vamp, length(wp.xz - CAMERA_POSITION_WORLD.xz), 0.0, W_N, disp);
		VERTEX.y += s.x;
		VERTEX.xz += disp;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 p = wxz;
	vec3 tocam = CAMERA_POSITION_WORLD - wpos;
	float dist = length(tocam);
	vec3 v = tocam / max(dist, 1e-3);
	float px = max(length(fwidth(p)), 1e-3); // a pixel's footprint (m)
	float near_k = 1.0 - smoothstep(60.0, 520.0, dist);
	float far = smoothstep(400.0, 6000.0, dist);
	// Per pixel near the shore (with the ground's small bumps) so the foam line is crisp.
	float dep = vdepth > 30.0 ? vdepth : mix(sea_level - terrain_height(p), vdepth, smoothstep(18.0, 30.0, vdepth)); // (continuous: no seam where it switches)
	dep += lap(p, max(dep, 0.0));  // (THE LAP: the depth over the risen water: the foam edge rides the moving waterline)
	vec2 macro = water_macro(p);
	vec2 dsp;
	vec4 sw = water_swell(p, TIME, vamp, 0.0, px, water_q > 0.5 ? W_N : 2, dsp);
	vec4 rip = water_ripples(p, TIME, near_k, macro, 1.0 - 0.6 * (1.0 - smoothstep(0.0, 3.0, dep)));
	bool rich = sky_refl > 0.5 && water_q > 0.5;
	if (rich && dist < 160.0) {
		// SEA SKY: a fourth, finer read close up (5.1 m, turned again, drifting its own way): the chop under the camera
		vec4 c3 = texture(water_tex, water_rot(5.3) * p / 5.1 + rip.xy * 0.4 + vec2(0.031, 0.024) * TIME);
		rip.xy += (c3.rg - 0.5) * (0.05 + 0.05 * macro.x) * (1.0 - smoothstep(40.0, 160.0, dist)) * (1.0 - 0.7 * macro.y) * (1.0 - 0.6 * (1.0 - smoothstep(0.0, 3.0, dep)));
	}
		// (the swell's light in wave groups, under the gusts, and gentler far off: no corduroy stripes to the horizon)
	float swl = SWELL_LIGHT * mix(0.4, 1.3, macro.x) * (1.0 - 0.6 * far);
	if (rich && wx_ground.x > 0.0 && dist < 140.0) {
		// SEA SKY in the rain: the drops' stipple, a fine read jumping to a new place ~8 times a second
		float st = floor(TIME * 8.0);
		vec4 c4 = texture(water_tex, p / 1.7 + vec2(fract(st * 0.618), fract(st * 0.382)) * 7.0);
		rip.xy += (c4.rg - 0.5) * 0.3 * wx_ground.x * (1.0 - smoothstep(30.0, 140.0, dist));
	}
	vec3 n = normalize(vec3(-sw.y * swl + rip.x, 1.0, -sw.z * swl + rip.y));
	// The water itself: deep to shallow over the seabed, darker in the gusts, paler and greener on the crests.
	vec3 body = mix(shallow_col, deep_col, smoothstep(0.0, 24.0, dep));
	body *= 1.0 - 0.1 * macro.x + 0.05 * macro.y;
	float crest = clamp(sw.w * 1.6 - 0.55, 0.0, 1.0) * (0.6 + 0.4 * rip.w);
	body = mix(body, shallow_col * vec3(1.05, 1.25, 1.1), crest * 0.35 * smoothstep(3.0, 12.0, dep));
	body = mix(body, vec3(0.40, 0.42, 0.34), (1.0 - smoothstep(0.0, 2.5, dep)) * 0.45); // sand through the shallows
	if (rich) {
		// SEA SKY: the surf zone's stirred-up water, a paler, milkier turquoise over the first ~40 m out from the beach
		// (the smooth per-vertex depth: the per-pixel one's seabed bumps drew contour lines in it)
		float hd0 = max(vdepth, 0.0) / max(vslope, 0.004);
		body = mix(body, shallow_col * vec3(1.15, 1.3, 1.18) + vec3(0.04, 0.04, 0.01), (1.0 - smoothstep(0.0, 45.0, hd0)) * (1.0 - smoothstep(0.5, 3.5, vdepth)) * 0.4);
	}
	// The sky by Fresnel (capped: at a grazing angle the sea takes the sky's colour most of the way, not a pale sheet).
	float cv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - cv, 5.0);
	vec3 r = reflect(-v, n);
	vec3 sky = water_sky(r, sky_col) * 0.9;
	vec3 col;
	vec3 ld = normalize(sun_dir);
	if (rich) {
		// SEA SKY: the mission's own sky mirrored (in final terms: the land's light tint is put on the water's body
		// here, not on what it mirrors), the ground's cloud shadows over the body, the glint only through the deck's gaps.
		float shd = 1.0;
		if (cloud_shade.z > 0.0) {  // (= weather.gdshaderinc wx_cloud_shade)
			vec4 ca = texture(cloud_tex, (p + ld.xz / max(ld.y, 0.2) * 1600.0 + cloud_drift.xy) * cloud_shade.w);
			shd = 1.0 - cloud_shade.z * smoothstep(cloud_shade.x, cloud_shade.y, ca.r * 0.62 + ca.b * 0.38);
		}
		vec3 rc = reflect(-v, normalize(vec3(-sw.y * swl + rip.x * 0.2, 1.0, -sw.z * swl + rip.y * 0.2)));
		vec3 rsk = rs_sky(r, rc, p, ld, 1.5 + 2.0 * far) / max(light_tint, vec3(0.05));
		col = mix(body * shd, rsk * 0.94, clamp(0.04 + 0.86 * fres + 0.1 * macro.y, 0.0, 0.93));
		col += water_sun(n, v, ld, far, near_k * (0.35 + 0.65 * macro.x) * (1.0 - macro.y), light_tint) * rs_sun_vis(p, ld) * mix(shd, 1.0, 0.5);
	} else {
		col = mix(body, sky, clamp(0.05 + 0.78 * fres + 0.12 * macro.y, 0.0, 0.88));
		// The sun.
		col += water_sun(n, v, ld, far, near_k * (0.35 + 0.65 * macro.x) * water_q * (1.0 - macro.y), light_tint);
	}
	// Foam: the lace at the land's edge, bands of it rolling in over the shallows; whitecaps in the gusts; the ships.
	float lace = rip.z;
	float aa = clamp(fwidth(dep), 0.02, 0.6);
	// (metres from the waterline: the depth over the seabed's slope; a flat shoal is far from any shore, so no
	// foam sheet over it, only a line where it breaks the surface)
	float hd = dep / max(vslope, 0.004);
	float ew = max(0.06 + 0.22 * mix(lace, 0.5, far), aa * 1.5); // (never under a pixel or two wide: no broken dashes far off)
	float shore = 1.0 - smoothstep(18.0 + 20.0 * lace, 45.0, hd);
	float edge = (1.0 - smoothstep(ew, ew + aa * 1.5, dep)) * shore;
	// the wash behind it: foam lace thinning out over the first half metre of water
	float wash = (1.0 - smoothstep(0.1, 0.7, dep)) * smoothstep(0.45, 0.75, lace + 0.25 * (1.0 - smoothstep(0.0, 0.5, dep))) * shore;
	// the surf rolling in: bands parallel to the shore, ~22 m apart, breaking up as they come
	float band = smoothstep(0.5, 0.9, sin(hd * 0.26 + TIME * 1.15 + lace * 1.4 + macro.x * 3.0)) * (1.0 - smoothstep(30.0, 90.0, hd)) * (1.0 - smoothstep(0.8, 2.6, dep));
	float fo = max(max(edge, wash * 0.8), band * smoothstep(0.15, 0.6, lace) * (1.0 - far));
	if (water_q > 0.5) {
		fo = max(fo, smoothstep(0.9, 1.0, crest * 0.75 + macro.x * 0.3) * smoothstep(0.45, 0.8, lace) * near_k * 0.8 * (1.0 - macro.y));  // whitecaps
	}
	if (hull_n > 0) {
		vec2 hf = hull_foam(p, lace);
		fo = max(fo, hf.x);
		col = mix(col, mix(shallow_col * 1.3 + vec3(0.04, 0.07, 0.06), foam_col, 0.2), hf.y * 0.42); // the churned water astern
	}
	float foam = smoothstep(0.42, 0.58, fo * (0.55 + 0.75 * lace) + fo * 0.3);
	col = mix(col, foam_col, foam * 0.92);
	if (!FRONT_FACING) {
		col = mix(deep_col, shallow_col, 0.5) * (1.1 + 0.4 * rip.w); // seen from under it (a TSF going down): murky
	}
	ALBEDO = pow(clamp(col * light_tint, vec3(0.0), vec3(4.0)), vec3(2.2)); // palette picked in display (sRGB) terms, as the terrain (clamped: an MSAA edge pixel's extrapolated varyings must not make a NaN for the glow to bloom, as terrain.gdshader)
}
