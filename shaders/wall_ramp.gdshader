// THE SEAWALL's ramps (scripts/seawall_site.gd _ramp_mesh; the Developer 2026-11-21 "texture to match"): the wall's own concrete at
// the wall's own tiling and shading (shaders/wall_section.gdshader): the deck the walkway's slab tile with its large slow variation,
// the faces the board-marked formwork, one texture height per 72 m of wall from the foot at -6.
// UV in metres: the deck along the wall / out from it, the faces along the wall / height. COLOR.r 1 on the deck.
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform sampler2D face_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float face_tile = 72.0;
uniform float top_tile = 26.0;

varying float v_deck;

void vertex() {
	v_deck = COLOR.r;
}

float macro(vec2 p) {
	return 0.5 + 0.28 * sin(p.x * 0.031 + 1.7 * sin(p.y * 0.019)) * sin(p.y * 0.027 + 1.3 * sin(p.x * 0.013))
		+ 0.14 * sin(p.x * 0.11 + p.y * 0.07) * sin(p.y * 0.13 - p.x * 0.05);
}

void fragment() {
	if (v_deck > 0.5) {
		vec3 c = texture(top_tex, UV / top_tile).rgb;
		ALBEDO = c * mix(0.5, 0.74, macro(UV));
		ROUGHNESS = 0.92;
	} else {
		float v = 1.0 - clamp((UV.y + 6.0) / 72.0, 0.0, 1.0);
		ALBEDO = texture(face_tex, vec2(UV.x / face_tile, v)).rgb * 1.15;
		ROUGHNESS = 0.95;
	}
}
