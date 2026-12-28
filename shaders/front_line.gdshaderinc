// THE FRONT's line and band strength (scripts/front_band.gd is the same on the CPU: keep fb_line and
// fb_war identical to FrontBand.line_at / war_from). Included by terrain_pl.gdshader before its vertex
// stage, which works them out per vertex (they're smooth: the line's distances are linear across a
// triangle, the band's edge noise is 140 m and up) for its fragment stage (front_band.gdshaderinc).

uniform vec2 fb_pts[8];
uniform float fb_cum[8];
uniform vec4 fb_k = vec4(0.0, 0.0, -1.0, 1.0);  // x points (0: no front), yz toward the enemy, w painted trench
uniform float fb_deep = 0.0;  // (THE WRECKED COUNTRY: FrontBand.deep, the band's floor on the enemy's side)
uniform float fb_on = 1.0;  // (the A/B grabs and benches: TerrainView.set_front)
uniform int fb_dbg = 0;  // (timing: parts off; --front-dbg= / front_iter.gd --fbdbg=)

// Signed distance to the line (> 0 toward the enemy), the along-line distance, and how far past an end.
vec3 fb_line(vec2 q) {
	int n = int(fb_k.x + 0.5);
	vec2 fwd = fb_k.yz;
	float best = 1.0e12;
	vec3 o = vec3(-1.0e6, 0.0, 0.0);
	for (int i = 0; i < 7; i++) {
		if (i + 1 >= n) break;
		vec2 a = fb_pts[i];
		vec2 ab = fb_pts[i + 1] - a;
		float L = max(length(ab), 1.0);
		float u = dot(q - a, ab) / (L * L);
		float lo = i == 0 ? -1.0e6 : 0.0;
		float hi = i + 2 >= n ? 1.0e6 : 1.0;
		u = clamp(u, lo, hi);
		vec2 c = a + ab * u;
		vec2 dq = q - c;
		float d = dot(dq, dq);
		if (d < best) {
			best = d;
			float dd = sqrt(d);
			o.x = dot(dq, fwd) >= 0.0 ? dd : -dd;
			o.y = fb_cum[i] + u * L;
			o.z = max(max(-u * L, 0.0), i + 2 >= n ? (u - 1.0) * L : 0.0);
		}
	}
	return o;
}

float fb_war(vec2 q, vec3 l) {
	float s = l.x;
	if (s < -1100.0 || (s > 4300.0 && fb_deep <= 0.0)) return 0.0;
	float se = s + 300.0 * (style_vnoise(q / 520.0) - 0.5) + 110.0 * (style_vnoise(q / 140.0 + 17.0) - 0.5);
	float w = smoothstep(-700.0, -80.0, se) * 0.45 + smoothstep(-220.0, 160.0, se) * 0.55;
	w *= max((1.0 - 0.6 * smoothstep(1100.0, 2200.0, se)) * (1.0 - smoothstep(2400.0, 3800.0, se)), fb_deep);
	w *= 1.0 - 0.35 * smoothstep(500.0, 4000.0, l.z);
	return clamp(w * (0.8 + 0.4 * style_vnoise(q / 420.0 + 3.1)), 0.0, 1.0);
}

