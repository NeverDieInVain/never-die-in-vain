// WIND GUSTS (the Developer 2026-11-14): one shared world-space gust field, GPU only. Broad bands of wind,
// long across the wind and short along it, roll downwind over the land a little faster than the wind
// itself: where one passes, grass bends flat and brightens (the blades' pale sides) and the trees' crowns
// lean, then spring back. Nothing per frame on the CPU: weather.gd sets wx_wind once (and on a quality
// change); TIME scrolls the field. The same on every machine (cosmetic anyway).
//   wx_wind.xy  the wind (m/s, world xz: the way it blows)
//   wx_wind.z   its speed (m/s)
//   wx_wind.w   the gusts' strength 0..1 (0: off -- SKY / WEATHER FX LOW, or still air: the old sway only)
// Include it instead of declaring wx_wind.

global uniform vec4 wx_wind;

float wg_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wg_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wg_hash(i), wg_hash(i + vec2(1.0, 0.0)), f.x), mix(wg_hash(i + vec2(0.0, 1.0)), wg_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The way the wind blows (unit, world xz).
vec2 wx_wind_dir() {
	return wx_wind.z > 0.01 ? wx_wind.xy / wx_wind.z : vec2(0.0, 1.0);
}

// How hard a gust is blowing at this world point now: 0 (the lull) .. 1 (a gust's heart), times the
// weather's gust strength. Two octaves of value noise in the wind's frame, scrolled downwind.
float wx_gust(vec2 wxz) {
	if (wx_wind.w <= 0.0) {
		return 0.0;
	}
	vec2 dir = wx_wind_dir();
	vec2 side = vec2(-dir.y, dir.x);
	float run = TIME * (wx_wind.z * 1.15 + 3.0);  // (the gust fronts' travel, m)
	vec2 q = vec2((dot(wxz, dir) - run) / 34.0, dot(wxz, side) / 95.0);
	float n = wg_noise(q) * 0.68 + wg_noise(q * vec2(2.3, 1.7) + vec2(5.2, TIME * 0.07)) * 0.32;
	return smoothstep(0.36, 0.76, n) * wx_wind.w;
}
