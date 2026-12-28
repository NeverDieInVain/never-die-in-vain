shader_type spatial;
// TREES CLASSIC (Props._make_tree_mat): the low-poly species meshes' material, as the StandardMaterial3D it
// replaces (the atlas, nearest-filtered, times the vertex and instance colour; hard alpha; per-vertex light;
// both faces), plus THE GUSTS (wind_gust.gdshaderinc): a passing gust leans the crown downwind (more at the
// top, bent rather than stretched) and spring back after. Still air or SKY / WEATHER FX LOW: as before, still.
// Drawing only: the meshes, instances and breakage are Props' as ever (a felled tree lies still).
render_mode vertex_lighting, cull_disabled, skip_vertex_transform;

#include "res://shaders/wind_gust.gdshaderinc"

global uniform vec2 origin_xz;  // (height.gdshaderinc: the render origin's world xz)

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform float crown_h = 14.0;  // (the species' local heights, Props.SPECIES_H: ~11-18 m)

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gu = wx_gust(o.xz + origin_xz) * max(normalize(MODEL_MATRIX[1].xyz).y, 0.0);
	if (gu > 0.0) {
		float hf = clamp(VERTEX.y / crown_h, 0.0, 1.0);
		float gh = max(wp.y - o.y, 0.0);
		vec2 gd = wx_wind_dir() * gu * hf * gh * 0.05 * (0.9 + 0.1 * sin(TIME * 5.0 + dot(o.xz, vec2(0.13, 0.09)) + hf * 3.0));
		wp.xz += gd;
		wp.y -= dot(gd, gd) / max(2.0 * gh, 1.0);
	}
	if (COLOR.a < 0.4 && distance(INV_VIEW_MATRIX[3].xyz, o) < 285.0) {
		wp = o;  // (STREET TREES 3D: a card twinned with a 3D tree (instance alpha < 0.4) not drawn close to: the 3D one is)
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * COLOR.rgb;  // (never the instance alpha: 0.25 marks a card twinned with a 3D tree)
	ROUGHNESS = 1.0;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;  // (--opaque-trees keeps the old StandardMaterial3D, opaque)
}
