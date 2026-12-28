shader_type canvas_item;
// The Fort-class's acid on your canopy (scripts/fort_class.gd _acid_screen): amount 0..1 how much is on it. Streaks
// running down the glass from blotches near the top, sickly green-yellow and smeared, the edges frosted where it's
// eaten in; drawn over the view, no screen read (cheap).

uniform float amount = 0.0;
uniform float tsec = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	// Runs: here and there, each its own width, start and length, wobbling as it goes.
	float cols = 20.0;
	float wob = (noise(vec2(uv.y * 7.0, floor(uv.x * cols) * 3.1)) - 0.5) * 0.35;
	float cx = floor(uv.x * cols + wob);
	float fx = fract(uv.x * cols + wob);
	float r = hash(vec2(cx, 7.0));
	float on = step(1.0 - amount * 0.6, r);
	float xo = 0.25 + 0.5 * fract(r * 17.3);
	float w = 0.04 + 0.16 * fract(r * 29.1);
	float y0 = fract(r * 41.7) * 0.55;
	float len = (0.15 + 0.6 * fract(r * 5.1)) * amount + tsec * 0.01 * fract(r * 3.3);
	float run = on * smoothstep(w, w * 0.3, abs(fx - xo)) * smoothstep(y0 - 0.02, y0 + 0.02, uv.y) * smoothstep(y0 + len, y0 + len - 0.06, uv.y);
	// Blotches where it landed, mostly up top.
	float bl = smoothstep(0.55, 0.75, noise(uv * vec2(9.0, 6.0) + vec2(3.1, 0.0))) * smoothstep(0.75, 0.0, uv.y) * smoothstep(0.0, 0.6, amount);
	// The frosted, eaten edges of the glass.
	vec2 e = min(uv, 1.0 - uv);
	float edge = smoothstep(0.18, 0.0, min(e.x, e.y)) * noise(uv * 30.0) * amount;
	float a = clamp(run * 0.45 + bl * 0.4 + edge * 0.45, 0.0, 0.7) * clamp(amount * 1.5, 0.0, 1.0);
	vec3 col = mix(vec3(0.55, 0.75, 0.12), vec3(0.85, 0.95, 0.4), run) * (0.8 + 0.3 * noise(uv * 40.0 + tsec));
	COLOR = vec4(col, a);
}
