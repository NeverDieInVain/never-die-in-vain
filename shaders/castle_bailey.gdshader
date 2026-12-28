// THE SEAWALL's castle bailey, the island round the keep (scripts/zone_props.gd _castle_detail; the Developer 2026-11-16: "lots of poorly
// or unpainted texture sections ... do another sweep upgrading"): it was one flat pale gravel square. Now a kept castle ground: a lawn
// mottled with moss and worn patches, a raked gravel apron round the foot of the ishigaki, a gravel walk round the island's edge and one
// out from the steps to the bridge's end, a dressed-stone coping along the water; its sides the same stone, wet toward the water.
// Local frame (tools/blender/seawall_castle.py): x / z metres from the castle's middle; the bailey +-48 x +-42, the ishigaki's foot
// +-31 x +-27, its steps on +z (the town's side), the bridge landing there.
shader_type spatial;
render_mode cull_back, diffuse_burley;

varying vec3 v_l;
varying vec3 v_n;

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

vec3 gravel(vec2 p, float fw) {
	vec3 g = vec3(0.5, 0.48, 0.43) * (0.86 + 0.22 * vn(p * 7.0)) * (0.92 + 0.12 * vn(p * 1.3));
	g *= 1.0 - 0.1 * (1.0 - smoothstep(0.02, 0.15, fw)) * step(0.7, h12(floor(p * 9.0)));  // (the odd darker stone)
	return g;
}

void vertex() {
	v_l = VERTEX;
	v_n = NORMAL;
}

void fragment() {
	vec2 p = v_l.xz;
	vec2 a = abs(p);
	float fw = fwidth(p.x) + fwidth(p.y);
	vec3 col;
	float rough = 0.95;
	if (v_n.y < 0.5) {
		// the island's sides: dressed stone courses, darker and greener toward the water
		float course = abs(fract(v_l.y / 0.6) - 0.5);
		col = vec3(0.42, 0.41, 0.38) * (0.85 + 0.25 * vn(vec2(p.x + p.y, v_l.y) * 2.0));
		col *= 1.0 - 0.25 * (1.0 - smoothstep(0.03, 0.08, 0.5 - course));
		col = mix(col, col * vec3(0.7, 0.78, 0.66), 1.0 - smoothstep(-0.6, 0.3, v_l.y));
	} else {
		float d_edge = min(48.0 - a.x, 42.0 - a.y);  // (to the island's edge)
		float d_ish = max(a.x - 31.0, a.y - 27.0);  // (out from the ishigaki's foot)
		// the lawn: greens mottled with moss, a few worn patches
		float m = fbm(p / 9.0);
		vec3 lawn = mix(vec3(0.24, 0.31, 0.14), vec3(0.32, 0.37, 0.17), m) * (0.88 + 0.2 * vn(p * 1.7));
		lawn = mix(lawn, vec3(0.2, 0.25, 0.13), smoothstep(0.6, 0.8, fbm(p / 4.0 + 11.0)) * 0.6);  // (moss)
		lawn = mix(lawn, vec3(0.4, 0.36, 0.28), smoothstep(0.72, 0.85, fbm(p / 6.0 + 23.0)) * 0.5);  // (worn earth)
		col = lawn;
		// gravel: the apron round the ishigaki, the walk round the edge, the walk from the steps to the bridge
		float apron = 1.0 - smoothstep(4.5, 5.0 + 0.5 * vn(p * 0.7), d_ish);
		float rim = smoothstep(1.2, 1.4, d_edge) * (1.0 - smoothstep(4.2, 4.6 + 0.4 * vn(p * 0.6), d_edge));
		float walk = (1.0 - smoothstep(3.2, 3.6, a.x)) * step(0.0, p.y);
		float gv = max(max(apron, rim), walk);
		vec3 gr = gravel(p, fw);
		// (raked: fine lines round the ishigaki's apron)
		float rake = abs(fract(d_ish / 0.35) - 0.5);
		gr *= 1.0 - 0.08 * apron * (1.0 - smoothstep(0.1, 0.25, rake)) * (1.0 - smoothstep(0.04, 0.12, fw));
		col = mix(col, gr, gv);
		rough = mix(rough, 1.0, gv);
		// the coping: dressed stones along the water's edge, 1.2 m
		float cope = 1.0 - smoothstep(1.1, 1.2, d_edge);
		float joint = abs(fract((a.x > 47.0 ? p.y : p.x) / 1.6) - 0.5);
		vec3 cs = vec3(0.47, 0.46, 0.43) * (0.86 + 0.2 * vn(p * 3.0)) * (1.0 - 0.3 * (1.0 - smoothstep(0.02, 0.05, 0.5 - joint)));
		col = mix(col, cs, cope);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
