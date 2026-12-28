// SEA SKY (the Developer 2026-11-14: better sea water, "proper sky reflections (matching the sky and weather)"): what the
// sea mirrors, drawn from the mission sky's own numbers (scripts/sea.gd Sea.sky_from copies them off the sky's material
// when the weather is set: no script per frame). The sky's gradient (its top and horizon colours, its curve), a dusk's
// glow toward the sun, and the low cloud deck: the reflected ray carried up to the deck from the water and the sky's own
// cloud tile read there (the same tile, scale and wind drift as the sky's deck and the ground's cloud shadows), lit to
// dark by thickness as the sky lights it; the horizon haze. Also the sun's glint hidden where the deck covers the sun.
// sky_refl 0: never set (SKY / WEATHER FX LOW, or the naval scenes): the sea keeps water_sky's old two-colour gradient.

global uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;  // assets/sky/clouds.png (weather.gdshaderinc's)
global uniform vec4 cloud_drift;  // xy: the wind's travel (m, world xz); zw: the camera's world xz

uniform float sky_refl = 0.0;
uniform vec3 rs_top = vec3(0.22, 0.38, 0.64);
uniform vec3 rs_hor = vec3(0.64, 0.67, 0.7);
uniform float rs_curve = 0.18;
uniform float rs_haze = 0.12;
uniform float rs_sunset = 0.0;
uniform vec3 rs_glow = vec3(1.0, 0.55, 0.28);
uniform vec3 rs_lit = vec3(0.95, 0.95, 0.96);
uniform vec3 rs_dark = vec3(0.55, 0.58, 0.63);
uniform float rs_belly = 0.5;
// the deck: x its height over the water (m), y 1 / its tile (m), z, w the tile's offset
uniform vec4 rs_deck = vec4(1600.0, 0.000111, 0.0, 0.0);
uniform vec2 rs_w = vec2(0.62, 0.38);  // the tile's channels' weights (the sky's deck: r, b)
uniform float rs_cover = 0.4;  // the deck's cover (the sky's threshold: 1 - cover)

// The deck's density (0..1) and thickness along a ray up from world point p (xz) in direction d (d.y > 0). bias: a mip
// bias (the ripples blur the mirror).
vec2 rs_cloud(vec2 p, vec3 d, float bias) {
	float h = max(d.y, 0.035);
	vec2 uv = (p + d.xz / h * rs_deck.x + cloud_drift.xy) * rs_deck.y + rs_deck.zw;
	vec4 a = texture(cloud_tex, uv, bias);
	float n = a.r * rs_w.x + a.b * rs_w.y;
	float lo = 1.0 - rs_cover;
	return vec2(smoothstep(lo - 0.06, lo + 0.34, n), smoothstep(lo, lo + 0.5, n));  // (softer edges than the sky's: the ripples smear a mirrored cloud)
}

// The sky the sea mirrors along r (normalised, world) from the water at p; l toward the sun. rc: the ray the clouds are
// read along (off a calmer normal: through the fine ripples a mirrored cloud's edges broke into rings of contour lines).
vec3 rs_sky(vec3 r, vec3 rc, vec2 p, vec3 l, float bias) {
	float y = max(r.y, 0.0);
	float c = clamp(1.0 - acos(clamp(y, -1.0, 1.0)) / 1.5707963, 0.0, 1.0);
	vec3 col = mix(rs_hor, rs_top, clamp(1.0 - pow(1.0 - c, 1.0 / rs_curve), 0.0, 1.0));
	float sd = max(dot(r, l), 0.0);
	if (rs_sunset > 0.0) {
		vec2 hd = normalize(r.xz + vec2(1.0e-5, 0.0));
		vec2 hs = normalize(l.xz + vec2(1.0e-5, 0.0));
		float toward = max(dot(hd, hs) * 0.5 + 0.5, 0.0);
		float low = 1.0 - smoothstep(0.0, 0.35, y);
		vec3 hz = mix(vec3(0.46, 0.38, 0.52), rs_glow, pow(toward, 2.2));
		col = mix(col, hz, low * low * rs_sunset);
		col += rs_glow * pow(sd, 6.0) * 0.45 * rs_sunset;
	}
	vec2 cl = rs_cloud(p, vec3(rc.x, max(rc.y, 0.0), rc.z), bias);
	vec3 cc = mix(rs_lit, rs_dark, clamp(cl.y * rs_belly * 1.3, 0.0, 1.0));
	if (rs_sunset > 0.0) {
		vec2 hd1 = normalize(r.xz + vec2(1.0e-5, 0.0));
		vec2 hs1 = normalize(l.xz + vec2(1.0e-5, 0.0));
		float tw = smoothstep(0.2, 0.95, dot(hd1, hs1) * 0.5 + 0.5);
		cc = mix(cc * vec3(0.62, 0.6, 0.78), cc, tw * rs_sunset);
	}
	col = mix(col, cc, cl.x * smoothstep(0.0, 0.16, min(y, max(rc.y, 0.0))));
	return mix(col, rs_hor, (1.0 - smoothstep(-0.01, rs_haze, y)) * 0.85);
}

// How much of the sun the deck lets through to this point of the sea (1 clear .. ~0.1 behind a thick cloud).
float rs_sun_vis(vec2 p, vec3 l) {
	vec2 cl = rs_cloud(p, l, 2.0);
	return 1.0 - 0.9 * max(cl.x, cl.y);
}
