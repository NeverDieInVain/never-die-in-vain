shader_type spatial;
render_mode unshaded, cull_disabled;

// The open sea of the naval cinematics (scripts/carrier_ocean.gd: one continuous grid, no rings): the game's sea look
// (shaders/sea.gdshader: a slow swell, sky at grazing angles, a quantised sun glint), plus
//   ship_on: the TSF carrier under way at the origin, bow toward -Z (CarrierShip's frame): the water streams aft at
//     ship_speed, a bow wave and foam along the hull at the waterline, the Kelvin wake's arms spreading from the
//     bow, the churned wake astern, and no sea inside her waterline (the Blender hull's half width,
//     tools/blender/tsf_carrier.py hull_pt at y 0);
//   terrain_on: a zone's coast under it (the game's heightmap, shaders/height.gdshaderinc, as the zone's own Sea):
//     the water paling over the shallows, the swell dying in them, the foam line at the beach and the surf
//     rolling in (the battleships' bombardment off the coast zone: scripts/bombard_scene.gd).
// Opaque, one material, no screen reads. WATER v2 (shaders/water.gdshaderinc, shared with the zone's sea and the
// rivers): the Gerstner swell, the crossed and warped ripples under gust patches and slicks, the sky's gradient by
// Fresnel, the glint and sparkle; water_q 0 (MODEL DETAIL POTATO / LOW) flat, one ripple read.

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/water.gdshaderinc"

uniform float waves = 0.9; // swell amplitude (m)
uniform float ship_speed = 9.0; // m/s through the water
uniform float ship_on = 1.0;
uniform float terrain_on = 0.0;
uniform float sea_level = 0.0;
uniform vec3 deep_col = vec3(0.07, 0.14, 0.18);
uniform vec3 crest_col = vec3(0.12, 0.22, 0.25);
uniform vec3 shallow_col = vec3(0.16, 0.3, 0.3);
uniform vec3 sky_col = vec3(0.6, 0.64, 0.68);
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform vec3 foam_col = vec3(0.84, 0.86, 0.84);
uniform sampler2D ripple_tex : filter_linear_mipmap, repeat_enable; // (unused since WATER v2: water_tex)

const float SWELL_LIGHT = 2.8; // (as sea.gdshader: the swell lights the surface more than it moves it)

varying vec3 wp;
varying vec3 wpd; // displaced by the swell
varying float vsw;
varying float vamp;
varying float wk; // the swell's share here: fading out with distance from the camera (smooth: no steps)
varying float vdep; // terrain_on: the water's depth here (from the coarse heightmap)


// The carrier's half width at the waterline at z (0 off her ends).
float hull_hw(float z) {
	float t = (z + 145.0) / 289.0;
	if (t < 0.0 || t > 1.0) return 0.0;
	float s = min(t / 0.276, 1.0);
	float f = 1.0 - pow(1.0 - s, 1.98);
	float st = 1.0 - 0.168 * smoothstep(0.82, 1.0, t);
	return max(0.35, 29.0 * f * st);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 q = wp.xz - vec2(0.0, ship_speed * TIME * ship_on);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float cd = length(wp.xz - cam.xz);
	wk = 1.0 - smoothstep(700.0, 2200.0, cd);
	float calm = 1.0;
	if (ship_on > 0.5) {
		// (calmer right against the hull: the swell would show through the waterline)
		calm = mix(0.35, 1.0, smoothstep(4.0, 30.0, abs(wp.x) - hull_hw(clamp(wp.z, -145.0, 144.0))));
	}
	vdep = 100.0;
	if (terrain_on > 0.5) {
		vdep = sea_level - terrain_base(wp.xz + origin_xz);
		calm *= smoothstep(0.3, 5.0, vdep);
	}
	vamp = waves * 1.25 * calm;
	vsw = 0.0;
	VERTEX.y = sea_level;
	if (water_q > 0.5) {
		vec2 disp;
		vec4 s = water_swell(q, TIME, vamp, cd, 0.0, W_N, disp);
		vsw = s.w * 2.0 - 1.0;
		VERTEX.y += s.x;
		VERTEX.xz += disp;
	}
	wpd = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;  // (wp stays where the grid point is: the hull's cut and her wake keep still)
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	// No sea inside the carrier's hull: cut away within her waterline (her own plating hides the cut).
	if (ship_on > 0.5 && wp.z > -144.5 && wp.z < 143.5 && abs(wp.x) < hull_hw(wp.z) - 0.25) {
		discard;
	}
	vec2 q = wp.xz - vec2(0.0, ship_speed * TIME * ship_on);
	float cd = length(wpd - CAMERA_POSITION_WORLD);
	float near_k = 1.0 - smoothstep(25.0, 420.0, cd);
	float far = smoothstep(400.0, 6000.0, cd);
	float px = max(length(fwidth(q)), 1e-3);
	vec2 macro = water_macro(q);
	vec2 dsp;
	vec4 sw = water_swell(q, TIME, vamp, 0.0, px, water_q > 0.5 ? W_N : 2, dsp);
	vec4 rp = water_ripples(q, TIME, near_k, macro, 1.0);
	float rip = rp.w;
	// (the old taps' names, for the wake's and the surf's breakup below)
	vec4 r1 = vec4(rp.w, rp.z, rp.z, rp.w);
	vec4 r2 = vec4(rp.z, rp.w, rp.w, rp.z);
	vec3 col = mix(deep_col, crest_col, clamp(sw.w * 1.6 - 0.3, 0.0, 1.0) * wk);
	col *= 1.0 - 0.1 * macro.x + 0.05 * macro.y;
	float dep = 100.0;
	if (terrain_on > 0.5) {
		dep = vdep > 30.0 ? vdep : mix(sea_level - terrain_height(wp.xz + origin_xz), vdep, smoothstep(18.0, 30.0, vdep));
		col = mix(shallow_col, col, smoothstep(0.0, 22.0, dep));
		col = mix(col, vec3(0.40, 0.42, 0.34), (1.0 - smoothstep(0.0, 2.5, dep)) * 0.45); // sand through the shallows
	}
		// (the swell's light in wave groups, under the gusts, and gentler far off: no corduroy stripes to the horizon)
	float swl = SWELL_LIGHT * mix(0.4, 1.3, macro.x) * (1.0 - 0.6 * far);
	vec3 nw = normalize(vec3(-sw.y * swl + rp.x, 1.0, -sw.z * swl + rp.y));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpd);
	// Fresnel (Schlick, water's 2%), capped: at a grazing angle the sea takes the sky's colour only part way and
	// stays dark and deep under it, not a pale sheet; the sky it shows is the darker sky above the horizon.
	float cv = clamp(dot(nw, v), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - cv, 5.0);
	col = mix(col, water_sky(reflect(-v, nw), sky_col) * 0.72, clamp(0.04 + 0.5 * fres + 0.1 * macro.y, 0.0, 0.6));
	// The sun on it: a hard quantised glint (the PS2 look) on a soft sheen, sparkle near, in HDR so the glow catches it.
	col += water_sun(nw, v, normalize(sun_dir), far, near_k * (0.35 + 0.65 * macro.x) * water_q * (1.0 - macro.y), light_tint);

	float fo = 0.0;
	if (ship_on > 0.5) {
		// The ship under way. Foam along the hull (heaviest at the bow wave), the Kelvin arms, the wake.
		float x = abs(wp.x);
		float z = wp.z;
		float hw = hull_hw(clamp(z, -145.0, 144.0));
		if (z > -150.0 && z < 150.0) {
			float d = x - hw;
			float bow = 1.0 - smoothstep(-145.0, -80.0, z);
			fo = max(fo, (1.0 - smoothstep(0.0, 2.5 + 5.0 * bow, d)) * step(-1.0, d));
		}
		float zb = z + 146.0; // metres aft of the stem
		if (zb > 0.0) {
			float arm = zb * 0.36; // the Kelvin angle (19.5 degrees)
			float w = 2.0 + zb * 0.012;
			float fade = 1.0 - smoothstep(80.0, 700.0, zb);
			fo = max(fo, (1.0 - smoothstep(0.0, w, abs(x - arm))) * fade * 0.7 * step(hw, x) * (0.5 + r2.g));
		}
		float za = z - 140.0; // astern
		if (za > -10.0) {
			float w = 18.0 + za * 0.045;
			float fade = 1.0 - smoothstep(60.0, 1300.0, za);
			float churn = (1.0 - smoothstep(w * 0.45, w, x + (r1.r - 0.5) * w * 0.5)) * fade;
			fo = max(fo, churn * (0.6 + 0.4 * r2.b));
		}
	}
	if (terrain_on > 0.5) {
		// The surf: a line at the water's edge and bands rolling in over the shallows.
		float edge = 1.0 - smoothstep(0.0, 0.3 + 0.4 * rip, dep);
		float band = step(0.9, sin(dep * 2.2 - TIME * 1.4 + rip * 1.5)) * (1.0 - smoothstep(0.5, 4.0, dep));
		fo = max(fo, max(edge, band * 0.8));
	}
	float foam = step(0.55, fo * (0.55 + 0.75 * rip) + (r1.g - 0.5) * 0.25);
	col = mix(col, foam_col, foam * 0.9);
	col = mix(col, foam_col * 0.8, fo * 0.18); // a pale sheen where it's broken up
	if (!FRONT_FACING) {
		col = deep_col * (1.1 + 0.4 * rip);
	}
	ALBEDO = pow(clamp(col * light_tint, vec3(0.0), vec3(4.0)), vec3(2.2));
}
