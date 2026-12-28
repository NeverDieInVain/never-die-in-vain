shader_type spatial;
render_mode cull_back;

// The TSF carrier's painted surfaces (scripts/carrier_ship.gd puts it on the glTF's tiling materials: hull, deck,
// island, machinery, hangar): the GPT-painted tile and its normal map as the Blender build mapped them, plus a
// broad wash of tone across the ship by world position (two slow noise samples) so a 24 m tile doesn't repeat
// visibly down a 300 m deck: one more texture read, no new geometry.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable; // (the ocean's ripple noise)
uniform float macro_scale = 0.0045; // 1 / m
uniform float macro_k = 0.16; // how far the wash moves the tone (+-)
uniform float normal_k = 1.0;
uniform float rough = 0.85;
uniform float metal = 0.12;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	vec2 q = wpos.xz + wpos.yy * vec2(0.7, -0.4);
	float m = texture(macro_tex, q * macro_scale).r * 0.6 + texture(macro_tex, q.yx * macro_scale * 2.9 + vec2(0.31, 0.17)).g * 0.4;
	ALBEDO = a * (1.0 + macro_k * (m * 2.0 - 1.0));
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_k;
	ROUGHNESS = rough;
	METALLIC = metal;
}
