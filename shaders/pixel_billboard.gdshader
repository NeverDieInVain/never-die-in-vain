shader_type spatial;
// ChibiPixel3D's picture in the room: a quad turned to face the camera (keeping its own place and size), the live
// sprite texture drawn nearest-filtered, unshaded (its light was in the sprite's own little world), with a 1-pixel dark
// outline round the figure (a transparent texel next to an opaque one).
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
uniform vec4 outline_col : source_color = vec4(0.07, 0.06, 0.09, 1.0);

void vertex() {
	// billboard: the camera's own axes at this node's position, the node's scale kept
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 ts = vec2(textureSize(tex, 0));
	vec2 uv = UV;
	vec4 c = texture(tex, uv);
	if (c.a < 0.5) {
		float n = 0.0;
		n = max(n, texture(tex, uv + vec2(1.0, 0.0) / ts).a);
		n = max(n, texture(tex, uv - vec2(1.0, 0.0) / ts).a);
		n = max(n, texture(tex, uv + vec2(0.0, 1.0) / ts).a);
		n = max(n, texture(tex, uv - vec2(0.0, 1.0) / ts).a);
		if (n < 0.5) {
			discard;
		}
		c = outline_col;
	}
	ALBEDO = c.rgb;
}
