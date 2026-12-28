// THE SEAWALL's castle moat (scripts/zone_props.gd _castle_detail; the Developer 2026-11-16: "water in the castle looks bad"): it was a
// flat dark-blue mirror of the sky. Now an old castle moat: still, murky olive-brown water, darker and deeper down the middle of the
// channel, shallower and greener toward its stone edges; a scum of algae drifting in the corners and along the walls; rafts of lotus
// pads with a flower here and there; a damp dark line where the water meets the stone; slow wind ripples, a dull reflection.
// Local frame (tools/blender/seawall_castle.py, its water sheet): x / z metres from the castle's middle; the channel runs between the
// bailey (+-48 x +-42) and the rampart's inner face (+-80 x +-72).
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec2 v_l;

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), f.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.55 * vn(p) + 0.3 * vn(p * 2.1 + 7.3) + 0.15 * vn(p * 4.3 + 1.9);
}

void vertex() {
	v_l = VERTEX.xz;
}

void fragment() {
	vec2 a = abs(v_l);
	float d_ram = min(80.0 - a.x, 72.0 - a.y);  // (to the rampart's face)
	float d_isl = max(a.x - 48.0, a.y - 42.0);  // (to the bailey's stone)
	float d = max(min(d_ram, d_isl), 0.0);  // (to the nearer edge, m)
	float mid = smoothstep(1.0, 12.0, d);
	// the water: murky olive-brown, deep in the middle of the channel, greener by the stone
	vec3 deep = vec3(0.055, 0.075, 0.06);
	vec3 shal = vec3(0.13, 0.15, 0.09);
	vec3 col = mix(shal, deep, mid) * (0.9 + 0.2 * fbm(v_l / 23.0));
	float rough = 0.14;
	float spec = 0.35;
	// algae scum: drifted into the corners and along the walls, in soft rafts
	float corner = (1.0 - smoothstep(0.0, 18.0, length(vec2(max(80.0 - a.x, 0.0), max(72.0 - a.y, 0.0)))));
	float drift = 1.0 - smoothstep(0.0, 5.0, d);
	float scum = smoothstep(0.55, 0.75, fbm(v_l / 7.0 + vec2(TIME * 0.004, 0.0)) * (0.55 + 0.7 * max(drift, corner)));
	col = mix(col, vec3(0.2, 0.25, 0.11) * (0.85 + 0.3 * vn(v_l * 1.3)), scum * 0.85);
	rough = mix(rough, 0.75, scum);
	spec = mix(spec, 0.15, scum);
	// lotus pads: rafts of round leaves in some stretches of the channel, a pink flower now and then
	float raft = smoothstep(0.5, 0.68, fbm(v_l / 19.0 + 31.0)) * smoothstep(0.5, 3.0, d);
	if (raft > 0.01) {
		vec2 g = v_l / 1.6;
		vec2 ci = floor(g);
		float best = 9.0;
		float rad = 0.0;
		vec2 bc = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = ci + vec2(float(x), float(y));
				vec2 o = vec2(h12(c), h12(c + 17.0));
				float r = 0.32 + 0.22 * h12(c + 5.0);
				float dd = length(g - c - o) - r;
				if (dd < best) {
					best = dd;
					rad = r;
					bc = c;
				}
			}
		}
		float present = step(h12(bc + 41.0), raft * 1.2);
		float aa = fwidth(g.x) * 1.5 + 0.01;
		float pad = (1.0 - smoothstep(-aa, aa, best)) * present;
		vec2 to = g - bc - vec2(h12(bc), h12(bc + 17.0));
		float notch = step(0.0, to.x) * (1.0 - smoothstep(0.0, 0.06, abs(to.y))) ;  // (the leaf's slit)
		pad *= 1.0 - notch;
		vec3 pc = mix(vec3(0.16, 0.27, 0.1), vec3(0.24, 0.33, 0.13), h12(bc + 3.0)) * (0.85 + 0.25 * smoothstep(-rad, 0.0, best));
		col = mix(col, pc, pad);
		rough = mix(rough, 0.55, pad);
		spec = mix(spec, 0.25, pad);
		float flower = (1.0 - smoothstep(0.06, 0.06 + aa, length(to))) * step(h12(bc + 77.0), 0.08) * present;
		col = mix(col, vec3(0.86, 0.55, 0.62), flower);
	}
	// the damp line where the water meets the stone
	col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.8, d));
	// slow wind ripples: two drifting normal layers, calm in the scum and under the pads
	vec3 n1 = texture(ripples, v_l / 9.0 + vec2(TIME * 0.012, TIME * 0.007)).rgb;
	vec3 n2 = texture(ripples, v_l / 4.3 - vec2(TIME * 0.009, -TIME * 0.013)).rgb;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), normalize(n1 + n2 - 1.0) * 0.5 + 0.5, 0.6 * (1.0 - scum) * (rough < 0.3 ? 1.0 : 0.3));
	NORMAL_MAP_DEPTH = 0.6;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
