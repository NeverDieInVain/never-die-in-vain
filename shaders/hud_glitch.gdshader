shader_type canvas_item;
// A HIT'S INTERFERENCE ON THE HUD (scripts/hud_glitch.gd; the Developer 2026-12-17, offered the HUD flickering with the picture as it's
// part of the same projection: "yep good add it in"): the same ragged front as shaders/retinal_world's, the same lines at the
// same moment, over the HUD's own drawing: its rows jump sideways, lines of it drop out, a crackle along the edge. On the HUD
// only while a hit's front is running (and for the load's first frames, to have it built).

uniform float ripple_k = 0.0; // as shaders/retinal_world's
uniform float ripple_at = 0.0;
uniform vec3 ripple_dir = vec3(0.0, 0.0, -1.0); // where it was hit, from the eye, the VIEW's own space (retinal_world's is the cockpit's)
uniform vec2 tans = vec2(1.3, 0.75); // the pilot camera's half width and height
uniform vec2 view_size = vec2(1920.0, 1080.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// how far the front is past this point (over 0: not here yet), as retinal_world works it out
float front(vec2 uv, float beat) {
	float line = floor(uv.y * 120.0);
	float reach = hash21(vec2(line, beat)) * 0.10 + hash21(vec2(floor(line / 7.0), beat + 3.0)) * 0.16;
	vec3 ray = normalize(vec3((uv.x * 2.0 - 1.0) * tans.x, (1.0 - uv.y * 2.0) * tans.y, -1.0));
	return acos(clamp(dot(ray, ripple_dir), -1.0, 1.0)) - ripple_at - reach + 0.13;
}

float broken(float d) {
	return (d > 0.0 ? exp(-d * d * 900.0) : exp(d * 9.0)) * ripple_k;
}

void vertex() {
	if (ripple_k > 0.001) {
		vec2 uv = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / view_size;
		float beat = floor(TIME * 22.0);
		float band = floor(uv.y * 40.0); // (the picture's own torn bands)
		VERTEX.x -= (hash21(vec2(band, beat + 5.0)) - 0.5) * 0.04 * broken(front(uv, beat)) * step(0.4, hash21(vec2(band, beat + 8.0))) * view_size.x;
	}
}

void fragment() {
	if (ripple_k > 0.001) {
		float beat = floor(TIME * 22.0);
		float line = floor(SCREEN_UV.y * 120.0);
		float d = front(SCREEN_UV, beat);
		float hit = broken(d);
		COLOR.a *= 1.0 - hit * (0.25 + 0.7 * step(0.62, hash21(vec2(line, beat + 17.0)))); // (dimmed, some lines all but gone)
		COLOR.rgb += vec3(0.35, 0.4, 0.4) * exp(-d * d * 5000.0) * ripple_k;
	}
}
