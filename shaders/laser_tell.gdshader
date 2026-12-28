shader_type spatial;
// The Laser-class's "about to fire" tell (scripts/laser_tell.gd; the Developer 2026-10-22: the old red glow
// "washes them out"). Two MultiMeshes share this shader, every charging Laser-class one instance each:
//   mode 0  the ground ring: a flat quad (-1..1 = the ring's widest) laid on the ground under it. A
//           crisp targeting ring closes in on it as the charge builds, four ticks on it pointing in; inside,
//           its footprint ring in three arcs that light one by one (a third of the charge each); full: a
//           white flash. On you: red; on someone else: amber. Masked by BETA (holding fire): dashed, dim.
//   mode 1  the eye glint: a billboard at its eyes, a tight hot point with a four-point star that steps
//           up with the charge (the same three steps as the eyes in swarm.gdshader). A few pixels on screen
//           however far (readable to the horizon, never a wash over the model: through the optics it stays
//           this small), never smaller than the eyes themselves close up.
// INSTANCE_CUSTOM: r the charge (0..1), g 1 on you, b 1 masked.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform float eye_r = 0.4;  // m: an eye's radius (LaserTell: from Swarm.KINDS, its size)
uniform float glint_px = 9.0;  // the glint's half-size at full charge, in pixels of a 720-line view (the same share of any view's height)

varying vec4 ic;
varying vec2 q;

void vertex() {
	ic = INSTANCE_CUSTOM;
	q = VERTEX.xz;
	if (mode == 1) {
		q = VERTEX.xy;
		vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
		float dist0 = max(length(c.xyz), 0.1);
		// (toward the camera, clear of its own body, straight down the line of sight: it stays on the eye on screen;
		// was pushed along the view axis, which slid it off the eye when seen from below or aside)
		float f = 1.0 - min(eye_r * 12.0, dist0 * 0.5) / dist0;  // (how much nearer: sizes in metres shrink with it)
		c.xyz *= f;
		float dist = max(-c.z, 0.1);
		float mpp = 2.0 * dist / (720.0 * abs(PROJECTION_MATRIX[1][1]));  // metres a pixel there (of a 720-line view: any view's the same share of its height)
		float stepn = min(floor(ic.r * 3.0) + 1.0, 3.0);
		float px = glint_px * (0.45 + 0.55 * stepn / 3.0) * (ic.r >= 1.0 ? 1.35 : 1.0);
		float half_m = max(px * mpp, eye_r * 1.6 * f);  // (close up: the eyes' own size, not smaller)
		c.xyz += vec3(VERTEX.xy * half_m, 0.0);
		POSITION = PROJECTION_MATRIX * c;
	} else {
		// (pulled a little toward the camera: lies on the ground's bumps rather than sinking into them)
		vec4 c = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		c.xyz *= 1.0 - min(0.004 + 1.5 / max(-c.z, 1.0), 0.3);
		POSITION = PROJECTION_MATRIX * c;
	}
}

float line(float d, float at, float w) {
	float aa = max(fwidth(d), 1e-4);
	float ww = max(w, aa * 1.2);  // (never thinner than a pixel and a bit: crisp at any range)
	return 1.0 - smoothstep(ww * 0.5, ww * 0.5 + aa, abs(d - at));
}

void fragment() {
	float p = clamp(ic.r, 0.0, 1.0);
	float stepn = min(floor(p * 3.0) + 1.0, 3.0);  // 1, 2, 3: the third of the charge it's in
	float fresh = exp(-fract(p * 3.0) * 9.0) * step(p, 0.999);  // (a pop as each step comes on)
	bool fired = ic.r >= 1.0;
	vec3 hot = ic.g > 0.5 ? vec3(1.0, 0.1, 0.04) : vec3(1.0, 0.5, 0.08);
	float masked = ic.b;
	float pulse = 0.78 + 0.22 * sin(TIME * mix(7.0, 26.0, p));
	vec3 col;
	float a;
	if (mode == 1) {
		float d = length(q);
		float core = exp(-d * d * mix(60.0, 26.0, stepn / 3.0));
		float halo = exp(-d * d * 7.0) * 0.35;
		float sp = mix(0.35, 1.0, stepn / 3.0);  // the star's spikes grow with each step
		float spike = exp(-abs(q.y) * 40.0) * max(1.0 - abs(q.x) / sp, 0.0) + exp(-abs(q.x) * 40.0) * max(1.0 - abs(q.y) / sp, 0.0);
		spike *= step(1.5, stepn);  // (none in the first third: a point)
		float i = core * 2.2 + spike * 0.9 + halo;
		i *= mix(0.55, 1.0, stepn / 3.0) * pulse + fresh * 0.8;
		col = mix(hot, vec3(1.0, 0.92, 0.85), clamp(core * stepn / 3.0, 0.0, 1.0));
		if (fired) {
			col = vec3(1.0, 0.9, 0.85);
			i = core * 3.0 + spike * 1.4 + halo * 1.5;
		}
		a = clamp(i, 0.0, 3.0) * (masked > 0.5 ? 0.45 : 1.0);
	} else {
		float d = length(q);
		float th = atan(q.y, q.x);
		float e = 1.0 - (1.0 - p) * (1.0 - p);
		float inner = 0.26;
		float rr = mix(0.96, inner + 0.06, e);  // the closing ring
		float w = 0.022;
		float ring = line(d, rr, w);
		// four ticks on it at the diagonals, pointing in
		float dang = abs(mod(th + TAU, PI * 0.5) - PI * 0.25);
		float tick = (1.0 - smoothstep(0.012, 0.022, dang * d)) * step(rr - 0.1, d) * step(d, rr);
		// the footprint: three arcs, lit one by one
		float u = fract((th + PI) / TAU + 0.25) * 3.0;
		float seg = floor(u);  // 0, 1, 2
		float gap = smoothstep(0.04, 0.08, min(fract(u), 1.0 - fract(u)));
		float lit = step(seg + 0.5, stepn);
		float newest = 1.0 - step(0.5, abs(seg - (stepn - 1.0)));
		float foot = line(d, inner, w * 1.4) * gap;
		float fi = foot * mix(0.18, 1.0 + fresh * 0.8 * newest, lit);
		float i = (ring + tick) * (0.55 + 0.45 * e) * pulse + fi;
		if (masked > 0.5) {
			i *= 0.45 * step(0.5, fract(th * 16.0 / TAU));  // dashed: it's holding fire
		}
		col = hot;
		if (fired) {
			col = vec3(1.0, 0.85, 0.75);
			i = line(d, inner, w * 3.0) * 2.0 + line(d, inner + 0.08, w) * 1.2;
		}
		// (far off the ring is a sliver on the ground: the glint carries it there)
		a = clamp(i * 1.2, 0.0, 1.0) * (1.0 - step(1.0, d));
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
	// (the glint over 1: through the additive blend its brightest steps reach the bloom; the ring stays
	// under it, a saturated red / amber line rather than a white smear)
	ALBEDO *= mode == 1 ? max(a, 1.0) : 0.8;
}
