// THE ROOMS' INK LINES (2026-10-26, the Developer: the 3D rooms looked "fuzzier and less readable" than the paintings):
// a full-screen pass over the 3D room that darkens where the depth jumps (an object's outline against what's behind it)
// or the surface turns (a crease: a wall meeting the floor, a box's edge), like the paintings' drawn lines. On a quad
// in front of the camera (LoungeBase3D, room3d.gd), drawn over everything after the opaque pass.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D nr_tex : hint_normal_roughness_texture, filter_nearest;
uniform float strength = 0.6;
uniform float depth_k = 150.0;  // depth units to ink: the camera's far distance x ~0.6 (orthographic depth is linear)
uniform float crease_k = 1.6;
uniform vec3 ink = vec3(0.035, 0.035, 0.06);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

vec3 nrm(vec2 uv) {
	return normalize(texture(nr_tex, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float d = texture(depth_tex, uv).r;
	vec3 n = nrm(uv);
	float e = 0.0;
	vec2 offs[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
	for (int i = 0; i < 4; i++) {
		vec2 q = uv + offs[i] * px;
		e += abs(texture(depth_tex, q).r - d) * depth_k;
		e += (1.0 - clamp(dot(n, nrm(q)), 0.0, 1.0)) * crease_k;
	}
	e = clamp(e - 0.18, 0.0, 1.0);
	ALBEDO = ink;
	ALPHA = e * strength;
}
