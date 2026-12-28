shader_type spatial;
render_mode cull_disabled;
// THE SPITTER's hide and sac (scripts/big_spitter.gd; tools/blender/big_spitter.py). The hide: the mesh's own colours made
// leathery, matt and rough under the big BETA's shared organic tile (material_detail.gdshaderinc, as fort.gdshader), in dark
// blotches, its feet caked in mud. The sac (sac 1): wet, a web of veins, and a sick light from inside as it fills.

uniform vec3 tint = vec3(1.0);  // a mod's "tint"
uniform float sac = 0.0;
uniform float foot = 0.0;  // the shins: how long one is (m, down its -Z), for the mud at its end; 0 the rest
uniform float fill = 0.0;  // 0..1: the sac filling for a spit
uniform float hurt = 0.0;  // a hit's flash
#include "res://shaders/material_detail.gdshaderinc"

varying vec3 lp;
varying vec3 ln;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float n3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.92;
	float spec = 0.12;
	float glow = 0.0;
	float tooth = (1.0 - step(0.5, sac)) * smoothstep(0.35, 0.5, dot(c, vec3(0.3, 0.59, 0.11)));
	float big = n3(lp * 0.42 + 7.0) * 0.7 + n3(lp * 1.5) * 0.3;
	if (sac > 0.5) {
		float v = 1.0 - smoothstep(0.0, 0.07, abs(n3(lp * 0.9 + 3.0) - 0.5));
		c = mix(c, vec3(0.2, 0.02, 0.06), v * 0.75);
		glow = fill * (1.0 - v * 0.8);
		rough = 0.45;
		spec = 0.4;
	} else {
		c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.6) * vec3(1.05, 0.9, 0.78);  // (dried out, browner)
		c = mix(c, c * vec3(0.2, 0.24, 0.27), smoothstep(0.47, 0.53, big) * (1.0 - tooth));  // (the blotches)
	}
	if (mat_detail > 0.0) {
		float md_k = mat_detail * (1.0 - smoothstep(200.0, 420.0, length(VERTEX)));
		vec3 w = pow(abs(ln), vec3(4.0));
		w /= w.x + w.y + w.z + 1e-4;
		// (read a mip or two up: md_bump facets on sharp heights)
		mat2 tw = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
		float tf = texture(mat_detail_organic, lp.zy / 2.6, 0.7).a * w.x + texture(mat_detail_organic, lp.xz / 2.6, 0.7).a * w.y + texture(mat_detail_organic, lp.xy / 2.6, 0.7).a * w.z;
		float tb = texture(mat_detail_organic, tw * lp.zy / 9.0, 0.8).a * w.x + texture(mat_detail_organic, tw * lp.xz / 9.0, 0.8).a * w.y + texture(mat_detail_organic, tw * lp.xy / 9.0, 0.8).a * w.z;
		md_k *= mix(1.0, 0.35, max(step(0.5, sac), tooth));
		vec3 n1 = normalize(mix(NORMAL, md_bump(NORMAL, VERTEX, 0.05 * tf + 0.5 * tb), md_k));
		c *= mix(1.0, 0.3 + 1.2 * mix(tf, tb, 0.5), md_k * 0.85) * md_hemi(INV_VIEW_MATRIX, n1, NORMAL, 1.0);
		NORMAL = n1;
	}
	c *= tint;
	if (foot > 0.0) {
		c = mix(c, vec3(0.073, 0.051, 0.027) * (0.7 + 0.6 * big), smoothstep(0.45, 0.95, -lp.z / foot + (big - 0.5) * 0.35) * 0.85);  // (mud, the swarm's own)
	}
	ALBEDO = c + vec3(0.35, 0.1, 0.08) * hurt;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = vec3(0.6, 0.75, 0.12) * glow * 0.8;
}
