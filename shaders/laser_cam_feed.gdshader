shader_type canvas_item;
// The LASER-CLASS camera's picture (scripts/laser_cam.gd): a cockpit sensor feed, not a window. A little
// green in the greys, scanlines, a darkened edge, a faint roll of interference; the red of the tell kept.

uniform float lines = 160.0;  // scanlines down the picture (its render height)
uniform float t = 0.0;

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	float red = clamp((c.r - max(c.g, c.b)) * 2.5, 0.0, 1.0);  // (the tell's red / amber stays itself)
	vec3 g = vec3(l * 0.78, l * 1.06, l * 0.82) * 1.08;
	c = mix(mix(c, g, 0.55), c, red);
	c *= 0.86 + 0.14 * sin(UV.y * lines * 3.14159);
	float roll = smoothstep(0.0, 0.04, abs(fract(UV.y - t * 0.11) - 0.5));
	c *= 0.94 + 0.06 * roll;
	vec2 v = UV - 0.5;
	c *= 1.0 - dot(v, v) * 0.9;
	COLOR = vec4(c, 1.0);
}
