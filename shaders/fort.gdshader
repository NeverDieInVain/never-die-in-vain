shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;  // (the VAT mesh comes out wound the other way: Blender -> Godot is a reflection. Both sides, as swarm.gdshader)
// The Fort-class BETA (scripts/fort_class.gd; tools/blender/fort_v1.py): one 66 m creature, drawn on its own
// (not the swarm's MultiMesh). Its mesh is the VAT pack's (assets/beta/vat/fort_mesh.res: UV2 = (VAT column, 1),
// CUSTOM0 = its texture's uv); its motion two baked cycles blended (cyc_ab, phases u_ab, b's weight k_ab), as
// swarm.gdshader's generic VAT block.

uniform sampler2D vat_pos : filter_nearest, repeat_disable;
uniform sampler2D vat_nrm : filter_nearest, repeat_disable;
uniform int vat_w = 1;
uniform int vat_rpf = 1;
uniform vec4 vat_cyc[20];
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform ivec2 cyc_ab = ivec2(0, 1);
uniform vec2 u_ab = vec2(0.0);
uniform float k_ab = 0.0;
uniform float hurt = 0.0;  // a hit's flash
uniform vec3 tint = vec3(1.0);  // (a big BETA for mods: BigFortLaser)
global uniform vec4 clarity;  // BETA CLARITY (scripts/clarity.gd): x 1 on, w the Fort-class's albedo (its hide is paler than the swarm's)
// The legs (FortClass: the knees its weak spots): leg_tex the leg (0-7, /255) of each vertex below its knee
// (1: none), at its VAT texel; a severed leg's (bit in severed) drawn shrunk onto its knee (knees[]: the stump
// closed); only_leg >= 0 draws that leg's shin alone (the piece that fell off).
uniform sampler2D leg_tex : filter_nearest, repeat_disable;
uniform int severed = 0;
uniform int only_leg = -1;
uniform vec3 knees[8];
// The abdomen's red spike (leg_tex 9): hidden, shrunk onto its base, while it's out on the cord (its barb).
uniform float hide_spike = 0.0;
uniform vec3 spike_base = vec3(0.0);

// BigFortLaser's eyes (leg_tex 20-28): each one's light, and how far it's burnt out (w).
uniform vec4 eyes_lit[9];

varying vec2 tuv;
varying vec4 eye_c;
#include "res://shaders/material_detail.gdshaderinc"
varying vec3 rp;  // (MATERIAL DETAIL: the vertex at the first frame of the first cycle, and its normal: a frame that sticks to the hide)
varying vec3 rn;

ivec2 vat_texel(int vi, int f) {
	return ivec2(vi % vat_w, f * vat_rpf + vi / vat_w);
}

void vat_add(int cyc, float u, int vi, float w, inout vec3 p, inout vec3 n) {
	vec4 c = vat_cyc[cyc];
	int fr = max(int(c.y + 0.5), 1);
	float x;
	int f0;
	int f1;
	if (c.z > 0.5) {
		x = fract(u) * c.y;
		f0 = min(int(x), fr - 1);
		f1 = (f0 + 1) % fr;
	} else {
		x = clamp(u, 0.0, 1.0) * (c.y - 1.0);
		f0 = min(int(x), fr - 1);
		f1 = min(f0 + 1, fr - 1);
	}
	float k = x - float(f0);
	int s = int(c.x + 0.5);
	p += w * mix(texelFetch(vat_pos, vat_texel(vi, s + f0), 0).xyz, texelFetch(vat_pos, vat_texel(vi, s + f1), 0).xyz, k);
	n += w * (mix(texelFetch(vat_nrm, vat_texel(vi, s + f0), 0).xyz, texelFetch(vat_nrm, vat_texel(vi, s + f1), 0).xyz, k) * 2.0 - 1.0);
}

void vertex() {
	int vi = int(UV2.x + 0.5);
	vec3 p = vec3(0.0);
	vec3 n = vec3(0.0);
	vat_add(cyc_ab.x, u_ab.x, vi, 1.0 - k_ab, p, n);
	if (k_ab > 0.001) {
		vat_add(cyc_ab.y, u_ab.y, vi, k_ab, p, n);
	}
	int leg = int(texelFetch(leg_tex, ivec2(vi % vat_w, vi / vat_w), 0).r * 255.0 + 0.5);
	if (only_leg >= 0) {
		if (leg != only_leg) {
			p = knees[only_leg];  // (onto its own knee: the cut end closes up; at the origin, the triangles across the cut stretched back under the body, the Developer 2026-11-18)
		}
	} else if (leg < 8 && ((severed >> leg) & 1) == 1) {
		p = knees[leg];
	} else if (leg == 9 && hide_spike > 0.5) {
		p = spike_base;
	}
	eye_c = leg >= 20 && leg < 29 ? eyes_lit[leg - 20] : vec4(0.0);
	VERTEX = p;
	NORMAL = normalize(n);
	tuv = CUSTOM0.xy;
	if (mat_detail > 0.0) {
		int r0 = int(vat_cyc[0].x + 0.5);
		rp = texelFetch(vat_pos, vat_texel(vi, r0), 0).xyz;
		rn = texelFetch(vat_nrm, vat_texel(vi, r0), 0).xyz * 2.0 - 1.0;
	}
}

void fragment() {
	vec3 c = texture(albedo_tex, tuv).rgb * tint * mix(1.0, clarity.w, clarity.x);  // (BETA CLARITY: darker against the sand and the haze)
	// MATERIAL DETAIL (shaders/material_detail.gdshaderinc; the Developer 2026-11-11): the swarm's organic tile on the rest
	// pose's object space (the axis the rest normal faces most), a 1.6 m and a rotated 6 m sample: the hide's relief bends
	// the normal (this shader is lit per pixel: the real light slides over it), the creases a little darker and wetter
	// (less rough), the tops drier; a warm subsurface glow round the silhouette. Within 260 m (whole to 120).
	float rough = 0.55;
	float sss_k = 0.0;
	vec3 n_geo = NORMAL;  // (the rims stay on the silhouette: the bent normal's would light every bump face-on)
	if (mat_detail > 0.0) {
		float md_k = mat_detail * (1.0 - smoothstep(120.0, 260.0, length(VERTEX)));
		vec3 an = abs(rn);
		vec2 q = an.x > an.y && an.x > an.z ? rp.zy : (an.y > an.z ? rp.xz : rp.xy);
		vec4 tf = texture(mat_detail_organic, q * (1.0 / 1.6));
		vec4 tb = texture(mat_detail_organic, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * q * (1.0 / 6.0));
		// (its relief as a height in metres, bumped straight off the screen: the VAT's rest frame and the mesh's own winding
		// gave a cotangent frame that tipped whole limbs toward the sky)
		vec3 n1 = normalize(mix(NORMAL, md_bump(NORMAL, VERTEX, 0.014 * tf.a + 0.16 * tb.a), md_k));
		c *= mix(1.0, 0.8 + 0.4 * mix(tf.a, tb.a, 0.65), md_k * 0.6) * md_hemi(INV_VIEW_MATRIX, n1, NORMAL, 1.0);
		NORMAL = n1;
		rough = mix(rough, 0.62 - 0.16 * tf.b, md_k);  // (wet in the creases, never a sky-glazed plastic)
		sss_k = md_k;
	}
	c *= 1.0 - eye_c.w;
	ALBEDO = c + hurt * vec3(0.5, 0.08, 0.02);
	ROUGHNESS = rough;
	SPECULAR = 0.35 * (1.0 - 0.6 * clarity.x);  // (BETA CLARITY: less of the pale sky in the hide: a darker silhouette)
	// (a faint back-lit rim: the hide's thin edges glow in the low sun, as the swarm's flesh)
	float rim = pow(1.0 - clamp(dot(n_geo, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * rim * 0.12 * (1.0 - 0.6 * clarity.x);  // (BETA CLARITY: a fainter pale rim, the silhouette darker)
	float rim_a = pow(1.0 - abs(dot(n_geo, VIEW)), 3.0);  // (abs: the VAT mesh is wound inside out, its normals face away, and the clamped rim above is 1 all over)
	EMISSION += vec3(0.32, 0.07, 0.03) * rim_a * 0.25 * sss_k * (1.0 - 0.5 * clarity.x);  // (MATERIAL DETAIL: the hide's own red through its thin edges)
	EMISSION += eye_c.rgb;
}
