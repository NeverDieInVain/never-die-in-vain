shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// The TUNNELER (scripts/big_tunneler.gd; tools/blender/big_tunneler.py): vertex colours (alpha 1 dry hide, 0 wet flesh) with the
// other BETA's organic tile over them, laid on each part's own space, as fort.gdshader.

uniform vec4 tint : source_color = vec4(1.0);  // (a mod's "tint")
uniform float hurt = 0.0;  // a hit's flash
#include "res://shaders/material_detail.gdshaderinc"
varying vec3 rp;
varying vec3 rn;

void vertex() {
	rp = VERTEX;
	rn = NORMAL;
}

void fragment() {
	vec3 c = COLOR.rgb * tint.rgb;
	float wet = 1.0 - COLOR.a;
	float rough = mix(0.8, 0.32, wet);
	if (mat_detail > 0.0) {
		float md_k = mat_detail * (1.0 - smoothstep(200.0, 420.0, length(VERTEX)));
		vec3 an = abs(rn);
		vec2 q = an.x > an.y && an.x > an.z ? rp.zy : (an.y > an.z ? rp.xz : rp.xy);
		vec4 tf = texture(mat_detail_organic, q * (1.0 / 3.5));
		vec4 tb = texture(mat_detail_organic, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * q * (1.0 / 13.0));
		vec3 n1 = normalize(mix(NORMAL, md_bump(NORMAL, VERTEX, 0.04 * tf.a + 0.4 * tb.a), md_k));
		c *= mix(1.0, 0.55 + 0.75 * mix(tf.a, tb.a, 0.6), md_k * 0.8) * md_hemi(INV_VIEW_MATRIX, n1, NORMAL, 1.0);
		NORMAL = n1;
	}
	ALBEDO = c + hurt * vec3(0.4, 0.07, 0.02);
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.55, wet);
}
