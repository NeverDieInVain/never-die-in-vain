shader_type canvas_item;
// A 1-pixel dark outline around a sprite's opaque pixels: the hand-drawn pixel-art edge.
// Pixels that already ARE an outline (the pixel heads draw theirs into the art and write them with
// alpha ~0.8, see shaders/pixel_head.gdshader) are shown but not outlined again.

uniform vec4 outline : source_color = vec4(0.07, 0.06, 0.09, 1.0);

float solid(vec4 c) {
	return c.a > 0.9 ? 1.0 : 0.0;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float a = solid(texture(TEXTURE, UV + vec2(px.x, 0))) + solid(texture(TEXTURE, UV - vec2(px.x, 0)))
			+ solid(texture(TEXTURE, UV + vec2(0, px.y))) + solid(texture(TEXTURE, UV - vec2(0, px.y)));
		COLOR = a > 0.5 ? outline : vec4(0.0);
	} else {
		COLOR = vec4(c.a < 0.9 ? outline.rgb : c.rgb, 1.0);
	}
}
