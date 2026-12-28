shader_type canvas_item;
// The zoom inset (ZoomView) in the cockpit's SCREEN LOOK (see screen_feed.gdshader's `look`): the
// same scanlines / pixel grid / cool cast, vignette and fringe / glass sheen and roll over the
// optics' picture, so the inset reads as the same kind of screen as the panels. Only set for
// looks 2-5: CURRENT and CLEAR draw the inset plain (no material, no cost). (The inset is already
// shown decoded, like the CLEAR looks' panels.)

uniform int look = 1;

void fragment() {
	vec2 e = min(UV, 1.0 - UV);
	float ed = min(e.x, e.y);
	vec3 col = COLOR.rgb;
	if (look == 2) {
		col *= 1.0 - 0.08 * mod(floor(FRAGCOORD.y), 2.0);
	} else if (look == 3) {
		vec2 tc = FRAGCOORD.xy / 2.7;  // (about the panels' grid on screen)
		vec2 cell = fract(tc);
		float k = clamp(smoothstep(2.0, 5.0, 1.0 / max(fwidth(tc.x), 1e-4)) + 0.6 * (1.0 - smoothstep(0.0, 0.15, ed)), 0.35, 1.0);
		vec3 sub = clamp(1.0 - abs(cell.x * 3.0 - vec3(0.5, 1.5, 2.5)), 0.0, 1.0);
		float gap = smoothstep(0.0, 0.14, cell.y) * (1.0 - smoothstep(0.86, 1.0, cell.y));
		col *= mix(vec3(1.0), (0.6 + 0.8 * sub) * (0.7 + 0.3 * gap), 0.3 * k);
	} else if (look == 4) {
		float fr = 1.0 - smoothstep(0.0, 0.2, ed);
		if (fr > 0.01) {
			vec2 off = (UV - 0.5) * fr * 0.006;
			col.r = texture(TEXTURE, UV + off).r;
			col.b = texture(TEXTURE, UV - off).b;
		}
		col *= vec3(0.94, 1.0, 1.06) * mix(0.8, 1.0, smoothstep(0.0, 0.12, ed));
	} else if (look == 5) {
		float d = UV.x * 0.55 + UV.y;
		float sh = 1.0 - smoothstep(0.0, 0.1, abs(fract(d * 0.5) - 0.3)) + 0.5 * (1.0 - smoothstep(0.0, 0.03, abs(fract(d * 0.5) - 0.48)));
		float r = abs(fract(UV.y - TIME * 0.045) - 0.5);
		col = col * (1.0 + 0.05 * (1.0 - smoothstep(0.0, 0.04, r))) + vec3(0.7, 0.8, 0.9) * 0.06 * sh;
	}
	COLOR.rgb = col;
}
