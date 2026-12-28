shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;  // (the VAT mesh comes out wound the other way: Blender -> Godot is a reflection. Both sides, as swarm.gdshader)
// The Heavy Laser-class BETA (scripts/heavy_laser.gd; tools/blender/heavy_laser_v1.py): a 21 m creature drawn on
// its own, as the Fort-class (shaders/fort.gdshader). Its mesh is the VAT pack's (UV = (part, surface): the eye
// SURF_PLAIN 4; UV2 = (VAT column, 1); CUSTOM0 = its texture's uv); two baked cycles blended. charge 0..1: the eye
// flaring red to violet-white, the sacs' green glowing and pulsing as it builds.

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
uniform float charge = 0.0;
varying float surf;

varying vec2 tuv;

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
	surf = UV.y;
	VERTEX = p;
	NORMAL = normalize(n);
	tuv = CUSTOM0.xy;
}

void fragment() {
	vec3 c = texture(albedo_tex, tuv).rgb;
	float eye = 1.0 - smoothstep(0.3, 0.6, abs(surf - 4.0));
	float sac = smoothstep(0.05, 0.25, c.g - max(c.r, c.b));  // (the sacs' green)
	ALBEDO = c + hurt * vec3(0.5, 0.08, 0.02);
	ROUGHNESS = mix(0.5, 0.08, eye);
	SPECULAR = mix(0.35, 0.9, eye);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float pulse = 0.65 + 0.35 * sin(TIME * mix(2.0, 16.0, charge));
	vec3 e = c * rim * 0.12;
	e += c * sac * (0.15 + 1.4 * charge * pulse);  // (the sacs lighting up from inside)
	e += mix(vec3(1.0, 0.12, 0.05), vec3(1.0, 0.75, 1.0), charge * charge) * eye * charge * (1.5 + 3.0 * charge);  // (the eye flaring)
	EMISSION = e;
}
