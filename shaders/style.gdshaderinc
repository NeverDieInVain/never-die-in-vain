// MISSION STYLE (scripts/mission_style.gd sets these globals; all zero at CLASSIC, and then the
// ground shader takes its old path exactly and the clutter / horizon aren't built at all).
//   style_k        x: the PAINTED ground (0/1), y: clutter density (0..1), z: clutter reach (x),
//                  w: the painted grade's strength (0..1, the ground's own palette nudge)
//   style_front_*  the zone's front line (up to four points, world xz) and the way to the enemy:
//                  the war-torn band of no man's land (none on the corridor)
//   style_mask     R: keep-out for the clutter (buildings, hard props, landmarks, lanes, the rail)
global uniform vec4 style_k;
global uniform vec4 style_front_a;  // p0.xz, p1.xz
global uniform vec4 style_front_b;  // p2.xz, p3.xz
global uniform vec4 style_front_c;  // xy: toward the enemy (unit), z: how many points (0: no front), w: spare
global uniform sampler2D style_mask : filter_linear, repeat_disable;
global uniform vec4 style_tune;  // the F10 tuning: x sun (light contrast), y fog, z grade, w stylisation

float style_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Smooth value noise, 0..1 (a few ALU, no texture).
float style_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = style_hash(i);
	float b = style_hash(i + vec2(1.0, 0.0));
	float c = style_hash(i + vec2(0.0, 1.0));
	float d = style_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Signed distance to the front line (m; > 0 toward the enemy). The end segments run on as lines.
float style_front_s(vec2 p) {
	int n = int(style_front_c.z + 0.5);
	vec2 fwd = style_front_c.xy;
	if (n <= 1) {
		return dot(p - style_front_a.xy, fwd);
	}
	vec2 pts[4] = vec2[4](style_front_a.xy, style_front_a.zw, style_front_b.xy, style_front_b.zw);
	float best = 1.0e9;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		if (i + 1 >= n) break;
		vec2 a = pts[i];
		vec2 b = pts[i + 1];
		vec2 ab = b - a;
		float t = dot(p - a, ab) / max(dot(ab, ab), 1.0);
		float lo = i == 0 ? -1.0e6 : 0.0;
		float hi = i + 2 >= n ? 1.0e6 : 1.0;
		t = clamp(t, lo, hi);
		vec2 q = a + ab * t;
		float d = length(p - q);
		if (d < best) {
			best = d;
			s = dot(p - q, fwd) >= 0.0 ? d : -d;
		}
	}
	return s;
}

// 0..1 how torn up the ground is here: no man's land, from a little behind the trench line to
// ~1.4 km in front of it, its edges ragged.
float style_war(vec2 p) {
	if (style_front_c.z < 0.5) return 0.0;
	float s = style_front_s(p) + 160.0 * (style_vnoise(p / 260.0) - 0.5);
	return smoothstep(-320.0, -60.0, s) * (1.0 - smoothstep(1100.0, 1650.0, s));
}

// The clutter keep-out (buildings, hard props, landmarks, lanes): > 0.5 keep clear.
float style_keepout(vec2 p) {
	return texture(style_mask, (p + 16000.0) / 32000.0).r;
}

// A pixel-art ramp: a colour pushed to one of four hue-shifted shades (cool shadow, shade, base,
// warm highlight) by v (0..1).
vec3 style_ramp(vec3 c, float v) {
	float i = clamp(floor(v * 4.0), 0.0, 3.0);
	if (i < 0.5) return c * vec3(0.66, 0.70, 0.78);
	if (i < 1.5) return c * vec3(0.85, 0.87, 0.90);
	if (i < 2.5) return c;
	return c * vec3(1.13, 1.11, 1.0) + vec3(0.025, 0.02, 0.0);
}
