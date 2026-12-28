shader_type canvas_item;
// THE SIMULATOR DECK's CRT look (SimDeck look 3, a preview): the world's picture as a 1998 simulator
// monitor shows it: a slight barrel, scanlines, a little colour bleed, a flicker and a vignette.

uniform float curve = 0.035;
uniform float scan = 0.28;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv *= 1.0 + curve * dot(uv, uv);
	vec2 cuv = uv * 0.5 + 0.5;
	if (cuv.x < 0.0 || cuv.y < 0.0 || cuv.x > 1.0 || cuv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float px = 1.0 / float(textureSize(TEXTURE, 0).x);
		vec3 c;
		c.r = texture(TEXTURE, cuv + vec2(px * 1.5, 0.0)).r;
		c.g = texture(TEXTURE, cuv).g;
		c.b = texture(TEXTURE, cuv - vec2(px * 1.5, 0.0)).b;
		float line = 0.5 + 0.5 * sin(cuv.y * float(textureSize(TEXTURE, 0).y) * 3.14159);
		c *= 1.0 - scan * line;
		c *= 0.97 + 0.03 * sin(TIME * 60.0);
		c *= smoothstep(1.45, 0.6, length(uv));
		COLOR = vec4(c * 1.15, 1.0);
	}
}
