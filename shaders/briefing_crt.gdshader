shader_type canvas_item;
// The briefing screen's CRT glass (scripts/briefing.gd): scanlines, a slow rolling bar, a
// vignette and a little snow, drawn as a translucent overlay (no screen read: one cheap quad).

uniform float time = 0.0;
uniform vec2 px_size = vec2(1280.0, 720.0);
uniform float flash = 0.0;  // a step change: the tube flickers

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * px_size;
	float a = 0.0;
	a += mod(p.y, 3.0) < 1.0 ? 0.06 : 0.0;                       // faint scanlines (the wall draws its own)
	float roll = fract(UV.y - time * 0.07);
	a += smoothstep(0.0, 0.05, roll) * (1.0 - smoothstep(0.05, 0.14, roll)) * -0.06;  // rolling bar (lighter)
	vec2 d = UV - 0.5;
	a += smoothstep(0.35, 0.78, length(d * vec2(1.0, 1.25))) * 0.45;  // vignette
	float snow = hash(floor(p / 2.0) + floor(time * 24.0));
	a += (snow - 0.5) * 0.06;
	a += flash * 0.25 * hash(vec2(floor(p.y / 4.0), floor(time * 30.0)));
	COLOR = a >= 0.0 ? vec4(0.0, 0.0, 0.0, clamp(a, 0.0, 0.9)) : vec4(0.6, 0.9, 1.0, -a);
}
