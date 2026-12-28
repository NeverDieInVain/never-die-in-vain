shader_type spatial;
// The carpet bombers' contrails (scripts/bombing.gd _trail_for): a thin open cylinder along the
// bomber's track, local y -0.5 at the bomber, +0.5 at the tail. It widens toward the tail and fades
// out there; its edges seen side on are softened (fresnel, never below 55%), so it reads as vapour.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)

uniform vec4 colour : source_color = vec4(0.95, 0.96, 0.98, 1.0);
uniform float alpha = 0.85;

varying float v_along;

void vertex() {
	v_along = VERTEX.y + 0.5;  // 0 at the bomber, 1 at the tail
	float w = 1.0 + v_along * 2.2;
	VERTEX.xz *= w;
}

void fragment() {
	float head = smoothstep(0.0, 0.015, v_along);  // (a short clear gap behind the engines)
	float tail = 1.0 - smoothstep(0.35, 1.0, v_along);
	float rim = 0.55 + 0.45 * clamp(abs(dot(NORMAL, VIEW)) * 1.6, 0.0, 1.0);  // (never 0: seen end on, as the stream comes at you, it still reads)
	ALBEDO = colour.rgb * (1.0 - wx_ground.z);
	ALPHA = alpha * head * tail * rim;
}
