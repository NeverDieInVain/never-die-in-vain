shader_type canvas_item;
// THE PICTURE GOING TO STATIC: your own death with AESTHETICS > DEATH SEQUENCES on OFF (CockpitDeath.fade). Laid over the view and
// under the HUD: the lines of the picture go to snow a few at a time, then the whole of it, then it dims so SIGNAL LOST reads on it.
uniform float cover : hint_range(0.0, 1.0) = 0.0; // how much of the picture's gone
uniform float level : hint_range(0.0, 1.0) = 1.0; // how bright the snow is

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float line = floor(SCREEN_UV.y * 120.0);
	float beat = floor(TIME * 16.0);
	float torn = step(hash21(vec2(floor(line / 3.0), beat)) * 0.6 + hash21(vec2(line, beat + 9.0)) * 0.4, cover * 1.05); // (the lines gone this beat)
	float snow = hash21(floor(SCREEN_UV * vec2(480.0, 270.0)) + fract(TIME * 13.7) * 97.0);
	float roll = smoothstep(0.75, 1.0, 1.0 - abs(fract(SCREEN_UV.y + TIME * 0.23) * 2.0 - 1.0)); // (a brighter band going slowly down it)
	float grey = (0.06 + 0.5 * snow * snow) * (1.0 + 0.35 * roll) * (0.88 + 0.12 * sin(SCREEN_UV.y * 270.0 * PI));
	COLOR = vec4(grey * vec3(0.88, 0.96, 1.0) * level, max(torn * smoothstep(0.0, 0.1, cover), cover * cover));
}
