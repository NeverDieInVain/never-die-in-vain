shader_type spatial;
render_mode unshaded, cull_disabled;
// A cockpit display panel showing the machine's own operating screen (FeedSplash) instead of the
// sensor feed: a small text page, chunky pixels, scanlines, a little phosphor bleed.

uniform sampler2D page : filter_nearest, repeat_disable;
uniform float power = 1.0;  // 0 a dead black screen .. 1 lit
uniform float flash = 0.0;  // the laser's red-out still gets through
uniform float roll = 0.0;  // 0..1 a sync roll / static as the feed comes or goes

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	if (roll > 0.001) {
		float row = floor(uv.y * 120.0);
		uv.x += (hash(vec2(row, floor(TIME * 24.0))) - 0.5) * 0.06 * roll;
		uv.y = fract(uv.y + roll * 0.15 * TIME);
	}
	vec3 col = texture(page, uv).rgb;
	// Phosphor bleed: a faint glow from the texel beside.
	col = max(col, texture(page, uv + vec2(0.004, 0.0)).rgb * 0.35);
	float line = 0.78 + 0.22 * step(0.5, fract(UV.y * 120.0));
	col *= line;
	vec2 e = min(UV, 1.0 - UV);
	col *= mix(0.6, 1.0, smoothstep(0.0, 0.06, min(e.x, e.y)));
	col += vec3(0.0, 0.012, 0.005);  // the tube is never quite black when it's on
	float n = hash(floor(UV * vec2(320.0, 180.0)) + floor(TIME * 30.0));
	col = mix(col, vec3(n * 0.7), roll * 0.6);
	col *= power;
	col = mix(col, vec3(1.0, 0.3, 0.22), flash);
	ALBEDO = col;
}
