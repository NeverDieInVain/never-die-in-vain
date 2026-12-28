shader_type spatial;
// SMOKING (scripts/chibi_smoke.gd): the cigarette sprite (mode 0: its texture, the ember texels lit by `glow`), the
// ember's glow (mode 1: an additive-looking soft disc) and the smoke puffs (mode 2: a pixel disc on `texels` grid).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform int mode = 0;
uniform sampler2D tex : filter_nearest, source_color;
uniform float glow = 0.4;
uniform float lit = 1.0;  // 0: unlit, its end the tobacco's brown
uniform vec4 col : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float texels = 8.0;  // the disc's width in head texels (its pixel grid)

void fragment() {
	if (mode == 0) {
		vec4 c = texture(tex, UV);
		if (c.a < 0.25) discard;
		if (c.a < 0.75) {  // the ember: dull red smouldering, orange-yellow when drawn on
			c.rgb = lit > 0.5 ? mix(vec3(0.55, 0.12, 0.05), vec3(1.6, 0.85, 0.3), glow) : vec3(0.62, 0.45, 0.28);
		}
		ALBEDO = c.rgb;
	} else {
		vec2 q = (floor(UV * texels) + 0.5) / texels - 0.5;
		float d = length(q) * 2.0;
		if (d > 1.0) discard;
		if (mode == 1) {
			ALBEDO = col.rgb * 1.4;
			ALPHA = alpha * (1.0 - d) * (1.0 - d);
		} else {
			// a soft puff, a touch lighter on top
			ALBEDO = col.rgb * (0.92 + 0.12 * step(q.y, -0.1));
			ALPHA = alpha * (1.0 - d * d);
		}
	}
}
