shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// A BETA cloud lying on the ground, gas or smoke (scripts/big_artillery.gd): one MultiMesh of a couple of dozen big soft puffs shared
// by every cloud, all of it moved here. COLOR.rgb: a puff's place in the unit ball (0..1 packed); INSTANCE_CUSTOM: its size, turn,
// picture and phase. No depth read: each puff thins towards the ground and towards your eye instead (cheap on a weak PC).

instance uniform float radius : instance_index(0) = 20.0;
instance uniform float density : instance_index(1) = 1.0;
instance uniform vec4 tint : source_color, instance_index(2) = vec4(0.5, 0.5, 0.5, 1.0);  // a: how thick a puff is
uniform sampler2D puff_tex : filter_linear_mipmap;

varying vec2 cell;
varying float up_y;
varying float near_k;

void vertex() {
	vec3 p = COLOR.rgb * 2.0 - 1.0;
	float an = TIME * (0.05 + 0.05 * INSTANCE_CUSTOM.w) + INSTANCE_CUSTOM.y * 0.5;
	p.xz = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * p.xz;
	vec3 at = vec3(p.x * 0.72, (p.y * 0.5 + 0.5) * 0.42 + 0.16 + 0.03 * sin(TIME * 0.5 + INSTANCE_CUSTOM.w * 6.283), p.z * 0.72) * radius;
	float sz = radius * mix(0.75, 1.05, INSTANCE_CUSTOM.x);
	float a = (INSTANCE_CUSTOM.y - 0.5) * 1.2;
	vec2 v = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * sz;
	vec3 w = (MODEL_MATRIX * vec4(at, 1.0)).xyz + INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y;
	up_y = w.y - MODEL_MATRIX[3].y;
	vec4 e = VIEW_MATRIX * vec4(w, 1.0);
	near_k = smoothstep(2.0, 16.0, -e.z);
	POSITION = PROJECTION_MATRIX * e;
	VERTEX = e.xyz;
	cell = vec2(floor(INSTANCE_CUSTOM.z * 2.0) * 0.5, floor(fract(INSTANCE_CUSTOM.z * 7.0) * 2.0) * 0.5);
	COLOR.a = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec4 t = texture(puff_tex, UV * 0.5 + cell);
	float e = (1.0 - density) * 0.6;  // (it tears apart as it goes)
	float a = smoothstep(e, e + 0.45, t.a - (t.b - 0.5) * 0.45 * (1.0 - density));
	ALBEDO = tint.rgb * (0.45 + 0.75 * t.r) * mix(0.9, 1.08, COLOR.a) * (1.0 - wx_ground.z);
	ALPHA = a * tint.a * min(density * 2.0, 1.0) * near_k * smoothstep(-1.0, radius * 0.16, up_y);
	if (ALPHA < 0.004) {
		discard;
	}
}
