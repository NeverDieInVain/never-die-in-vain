shader_type canvas_item;
// Recolours a keyed pilot portrait (tools/portraits/process.py): the hair was painted in a pure green
// key and the irises in a pure cyan key; mask_tex marks them (R hair, G iris) and the skin (B).
// The key's brightness becomes the shading of the new colour; its whiteness becomes the highlights.
// Skin is scaled per channel from the portrait's own lit skin tone to the chosen one.

uniform sampler2D mask_tex : filter_linear;
uniform vec3 hair_col = vec3(0.23, 0.16, 0.13);
uniform vec3 eye_col = vec3(0.16, 0.37, 0.82);
uniform vec3 skin_col = vec3(0.95, 0.77, 0.62);
uniform vec3 skin_base = vec3(0.99, 0.81, 0.67);
// The suit's piping (the set 4 busts' <id>_trim.png, R): the look's SUIT colour, the trim (the Developer 2026-11-02)
uniform sampler2D trim_tex : filter_linear;
uniform bool has_trim = false;
uniform vec3 trim_col = vec3(1.0, 0.45, 0.1);

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// key pixel -> the same shade of `col`. mid = the key's midtone brightness.
vec3 retint(vec3 key, vec3 col, float mid) {
	float v = max(key.r, max(key.g, key.b));
	float s = v > 0.001 ? (v - min(key.r, min(key.g, key.b))) / v : 0.0;
	// very dark targets (black hair) get a slight blue-grey lift so the shading still reads
	vec3 c = col + vec3(0.07, 0.075, 0.1) * (1.0 - smoothstep(0.0, 0.3, lum(col)));
	float shade = v / mid;
	vec3 o = shade < 1.0 ? mix(c * 0.18, c, shade) : mix(c, mix(c, vec3(1.0), 0.55), clamp((shade - 1.0) * 2.5, 0.0, 1.0));
	// desaturated key = a painted highlight / catchlight
	float hi = clamp((0.85 - s) / 0.6, 0.0, 1.0) * smoothstep(0.35, 0.8, v);
	return mix(o, mix(c, vec3(1.0), 0.7), hi);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 m = texture(mask_tex, UV).rgb;
	vec3 rgb = c.rgb;
	rgb = mix(rgb, retint(c.rgb, hair_col, 0.72), m.r);
	// (the irises sit on the crop's eye line, 0.47 of the side: process.py; the cyan key also caught the hardsuit's blue
	// neck and shoulder lights lower down, which then glowed in the eye colour. The Developer 2026-11-11: "weird graphical errors")
	rgb = mix(rgb, retint(c.rgb, eye_col, 0.85), m.g * (1.0 - smoothstep(0.53, 0.56, UV.y)));
	rgb = mix(rgb, clamp(c.rgb * skin_col / max(skin_base, vec3(0.05)), 0.0, 1.0), m.b);
	if (has_trim) {
		rgb = mix(rgb, retint(c.rgb, trim_col, 0.9), texture(trim_tex, UV).r);
	}
	COLOR = vec4(rgb, c.a);  // (COLOR already holds the texture: replace, do not multiply)
}
