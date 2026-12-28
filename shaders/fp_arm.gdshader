// The cockpit's arms and hands (FpArms, the Developer 2026-11-14: "texture please"): GPT's two tiles laid on the armour shader's
// surface-detail frame (UV2, MechV2.append_mesh: metres along each face), the white on painted armour (COLOR.a 1), the dark on the
// rest (the hands, the wrist mounts, the navy: COLOR.a < 1). Seen at arm's length only, so no range fade, no bake, no wear.
shader_type spatial;

uniform sampler2D white_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dark_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.25;  // tiles a unit
uniform float dark_gain = 2.4;  // (the dark tile lifted a touch so its lines read; still black)

varying float kind;
varying float seed;

void vertex() {
	kind = COLOR.a;
	seed = CUSTOM0.z;
}

void fragment() {
	vec2 uv = UV2 * tile + seed * vec2(5.3, 2.9);
	if (kind > 0.99) {
		ALBEDO = texture(white_tex, uv).rgb * (COLOR.rgb / vec3(0.84, 0.83, 0.78));
		ROUGHNESS = 0.72;
		METALLIC = 0.0;
	} else {
		vec3 d = texture(dark_tex, uv).rgb * dark_gain;
		ALBEDO = kind > 0.965 ? d * (COLOR.rgb / vec3(0.12)) : d;  // (the navy: the dark tile in its colour)
		ROUGHNESS = 0.6;
		METALLIC = 0.15;
	}
	SPECULAR = 0.35;
}
