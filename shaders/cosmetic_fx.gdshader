shader_type spatial;
// The WARDROBE's 3D bits that move (scripts/chibi_cosmetics.gd): orbiting bits, drifting fireflies, falling
// petals and rain, a bobbing drone, flapping wings, a scarf's swaying tails. All the motion is here, on the
// GPU (vertex), so a lounge full of pilots costs no CPU per frame. Each primitive carries its own parameters
// in UV (x: its phase 0..1, y: its rest height for the fall, or its side -1/1 for the flap).
// Vertex colours are sRGB like the chibi's (Chibi._material): lit with a fixed fake light in view space (the
// sprite camera never turns), except vertices with alpha < 0.75: those GLOW (unlit, pulsing).
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform int mode = 0;         // 0 still, 1 orbit (round the Y axis), 2 drift, 3 fall, 4 bob, 5 flap, 6 sway
uniform float speed = 1.0;
uniform float span = 1.4;     // fall: the height it falls through (and wraps)
uniform float base = 0.0;     // fall: the bottom of it
uniform float pulse = 0.35;   // glow: how much it breathes

varying float v_phase;

void vertex() {
	float ph = UV.x;
	v_phase = ph;
	float t = TIME * speed;
	if (mode == 1) {
		float a = t + ph * 0.0;
		float c = cos(a);
		float s = sin(a);
		VERTEX.xz = vec2(c * VERTEX.x - s * VERTEX.z, s * VERTEX.x + c * VERTEX.z);
		VERTEX.y += sin(TIME * 2.0 + ph * 6.2831) * 0.025;
	} else if (mode == 2) {
		VERTEX += vec3(sin(t * 0.9 + ph * 19.0), 0.7 * sin(t * 1.3 + ph * 31.0), cos(t * 0.7 + ph * 13.0)) * 0.08;
	} else if (mode == 3) {
		float yc = UV.y;
		float y = base + span - mod(base + span - yc + t * 0.25 + ph * span, span);
		VERTEX.y += y - yc;
		VERTEX.x += sin(TIME * 1.5 + ph * 25.0) * 0.035;
		VERTEX.z += cos(TIME * 1.1 + ph * 17.0) * 0.03;
	} else if (mode == 4) {
		VERTEX.y += sin(TIME * 2.0 * speed) * 0.025;
	} else if (mode == 5) {
		float a = (0.15 + 0.25 * sin(TIME * 2.2 * speed)) * UV.y;
		float c = cos(a);
		float s = sin(a);
		VERTEX.xz = vec2(c * VERTEX.x - s * VERTEX.z, s * VERTEX.x + c * VERTEX.z);
	} else if (mode == 6) {
		float a = 0.25 + 0.18 * sin(TIME * 3.0 * speed + VERTEX.y * 6.0);
		float c = cos(a);
		float s = sin(a);
		VERTEX.yz = vec2(c * VERTEX.y - s * VERTEX.z, s * VERTEX.y + c * VERTEX.z);
	}
}

vec3 lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	vec3 c = lin(COLOR.rgb);
	if (COLOR.a < 0.75) {
		ALBEDO = c * (1.0 + pulse * sin(TIME * 3.0 + v_phase * 6.2831));
	} else {
		float l = max(dot(normalize(NORMAL), normalize(vec3(-0.45, 0.6, 0.65))), 0.0);
		ALBEDO = c * (0.55 + 0.5 * l);
	}
}
