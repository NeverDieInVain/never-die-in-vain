shader_type canvas_item;
// The head sensor's snow on the zoom inset (ZoomView), as retinal_world.gdshader's over the main picture.
uniform float amount : hint_range(0.0, 1.0) = 0.0; // Cockpit.static_amount

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float snow = hash21(floor(SCREEN_UV * vec2(480.0, 270.0)) + fract(TIME * 13.7) * 97.0);
	COLOR = vec4(vec3(snow) * 0.8, amount * 0.8);
}
