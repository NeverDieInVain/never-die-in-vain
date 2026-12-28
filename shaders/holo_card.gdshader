shader_type canvas_item;
render_mode blend_add, unshaded;
// BETA-BASH holo foil (S-tier cards): a rainbow sheen sweeping diagonally across the card and a few
// twinkling glints. One ColorRect over the card; a handful of ALU ops a pixel, no textures.

uniform float strength = 0.32;
uniform float speed = 0.35;

vec3 rainbow(float t) {
	return 0.5 + 0.5 * cos(6.28318 * (t + vec3(0.0, 0.33, 0.67)));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float d = uv.x * 0.8 + uv.y * 1.2;
	float sweep = fract(TIME * speed);
	// a broad moving band (the light catching the foil) over a faint all-over rainbow
	float band = smoothstep(0.22, 0.0, abs(d - sweep * 2.6 + 0.3));
	vec3 col = rainbow(d * 1.5 - TIME * 0.2) * (0.25 + band * 1.2);
	// glints: a coarse grid, each cell twinkling on its own phase
	vec2 cell = floor(uv * vec2(9.0, 13.0));
	float h = hash(cell);
	vec2 f = fract(uv * vec2(9.0, 13.0)) - 0.5;
	float tw = pow(max(sin(TIME * 2.3 + h * 40.0), 0.0), 18.0);
	float star = max(0.0, 1.0 - (abs(f.x) + abs(f.y)) * 6.0) * tw * step(0.72, h);
	COLOR = vec4(col * strength + vec3(star), 1.0);
}
