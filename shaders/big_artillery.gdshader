shader_type spatial;
render_mode cull_disabled;
// THE ARTILLERY's hide and flesh (scripts/big_artillery.gd; tools/blender/big_artillery.py): the mesh's own colours, broken up by the
// BETA's organic grain laid on from three sides, matt; where UV.x says so, a hot light from inside as it winds up.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);  // a mod's "tint"
uniform float hurt = 0.0;  // a hit's flash
instance uniform float glow : instance_index(0) = 0.0;  // 0..1: winding up

varying vec3 lp;
varying vec3 ln;

float tri(vec3 p, vec3 w) {
	return (dot(vec3(texture(grain, p.zy).g, texture(grain, p.xz).g, texture(grain, p.xy).g), w) - 0.477) * 9.0;  // (about -1..1)
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 w = abs(ln);
	w = w * w;
	w /= w.x + w.y + w.z + 1e-4;
	float a = tri(lp * 0.055, w);  // (slabs)
	float b = tri(lp * 0.17 + 0.37, w);  // (warts and pits)
	float h = a * 0.7 + b * 0.5;
	float crack = 1.0 - smoothstep(0.0, 0.16, abs(tri(lp * 0.04 + 0.71, w)));
	vec3 c = COLOR.rgb * clamp(1.0 + h * 0.5, 0.25, 1.9);
	c = mix(c, c * vec3(0.34, 0.27, 0.26), crack * 0.7) * tint;
	// the slabs' relief: the height's slope across the screen, leant into the normal
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	float rel = h * 0.12 - crack * 0.05;
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(rel) * r1 + dFdy(rel) * r2) + NORMAL * 1e-6);
	ALBEDO = c + vec3(0.3, 0.09, 0.07) * hurt;
	ROUGHNESS = 0.93;
	SPECULAR = 0.12;
	// (the glow comes through the thin places, the flesh between them stays flesh)
	float thin = smoothstep(-0.1, 1.1, h);
	EMISSION = vec3(1.0, 0.3, 0.05) * glow * UV.x * (0.16 + 1.1 * thin);
}
