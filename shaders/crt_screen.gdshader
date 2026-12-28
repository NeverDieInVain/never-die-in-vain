shader_type canvas_item;
// The CRT terminal's glass (LoungeAmenities.CrtTerminal): over the monitor's screen rect only, while it is
// open. Reads what is drawn under it (the terminal's text) and gives it a slightly curved glass, scanlines,
// a green phosphor tint with a soft glow, and a vignette towards the curved edges.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_uv_size = vec2(0.5, 0.75);  // the screen rect's size as a fraction of the viewport (set by the terminal)
uniform float curve = 0.06;
uniform float scan = 0.22;
uniform vec3 phosphor = vec3(0.55, 1.0, 0.62);

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv *= 1.0 + curve * dot(uv, uv);  // barrel: the glass bulges
	vec2 cuv = uv * 0.5 + 0.5;
	if (cuv.x < 0.0 || cuv.y < 0.0 || cuv.x > 1.0 || cuv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec2 suv = SCREEN_UV + (cuv - UV) * rect_uv_size;  // the same point of the picture under the bulge
		vec3 c = texture(screen_tex, suv).rgb;
		vec3 glow = textureLod(screen_tex, suv, 2.5).rgb;
		float lum = dot(c, vec3(0.3, 0.55, 0.15));
		vec3 col = phosphor * (lum * 1.1 + 0.03) + glow * phosphor * 0.35;
		float line = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159 * 0.5);
		col *= 1.0 - scan * line;
		float vig = smoothstep(1.35, 0.55, length(uv));
		col *= vig;
		col += vec3(0.02, 0.05, 0.03) * (1.0 - vig);
		COLOR = vec4(col, 1.0);
	}
}
