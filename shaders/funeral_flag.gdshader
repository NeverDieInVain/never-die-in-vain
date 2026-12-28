shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The funeral's flag on a light wind (scripts/funeral_3d.gd): the cloth's rows moved more the further from the pole,
// a slow roll down its length, a little droop at half mast.
uniform sampler2D tex : source_color, filter_nearest;
uniform float amp = 0.11;
uniform float speed = 1.5;

void vertex() {
	float k = UV.x;
	float w = sin(VERTEX.x * 3.1 - TIME * speed) + 0.4 * sin(VERTEX.x * 6.7 - TIME * speed * 1.7 + VERTEX.y);
	VERTEX.z += w * amp * k;
	VERTEX.y -= k * k * 0.16;
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * (0.86 + 0.14 * sin(UV.x * 18.0 - TIME * 1.5));
}
