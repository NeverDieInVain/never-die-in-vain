shader_type spatial;
render_mode cull_back;

// THE HIVE'S MONUMENT (scripts/hive_site.gd; mesh, UVs and both maps from tools/blender/hive_kit.py, docs/maps/hive_plan.md
// section 7). Phase 3c: its slabs textured. One material, two 1024 tiling maps (mipmapped, VRAM-compressed), each a
// 150 m square of plate surface (the UVs run along each plate: the strata follow it), sampled twice: as authored and
// 6x finer up close (faded out by distance, so nothing shimmers from the 15 km approach).
//   detail  R tone (mineral grain, bands, the strata's dark lines), G dust / grime blotches, B chips, A roughness
//   normal  the strata's grooves and the grain
// The mesh's vertex colour is each plate's tone (silver, blue-grey steel, a few graphite; dusted at the foot); its
// alpha the face's kind: 1 a plate's face, 0.5 an edge (chipped bright where B says), 0 an underside or the hull
// (grime). Dust settles on the upward faces (world normal), thicker low down and in the blotches; the sheen is a
// sharp metallic-ceramic lobe that catches the sun, and a cool grazing cast. Its own haze (FOG), as hive_mineral.
uniform sampler2D detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dust_col : source_color = vec3(0.62, 0.52, 0.38);
uniform vec3 chip_col : source_color = vec3(0.95, 0.96, 0.98);
uniform vec3 sheen_col : source_color = vec3(0.74, 0.78, 0.86);
uniform float sheen = 0.3;
uniform float metal = 0.5;
uniform float fine_far = 900.0;  // the fine pass gone by this far (m)
uniform vec3 fog_col : source_color = vec3(0.64, 0.67, 0.7);
uniform float fog_density = 0.0001;
uniform float haze_k = 0.18;
uniform float haze_max = 0.7;

varying vec3 wn;
varying float wy;

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y;  // (height over the monument's foot)
}

void fragment() {
	float d = length(VERTEX);
	float fine = 1.0 - smoothstep(fine_far * 0.4, fine_far, d);
	vec4 t = texture(detail, UV);
	vec4 t2 = texture(detail, UV * 6.0 + vec2(0.37, 0.61));
	float tone = mix(t.r, t.r * 0.6 + t2.r * 0.4, fine);
	float kind = COLOR.a;
	float edge = 1.0 - abs(kind - 0.5) * 2.0;  // (1 on an edge)
	float face = step(0.75, kind);
	float grime = 1.0 - step(0.25, kind);
	vec3 c = COLOR.rgb * (0.42 + 0.62 * tone);
	// chipped, brighter edges
	float chip = edge * clamp(t.b * 1.6 + 0.35 * t2.b * fine, 0.0, 1.0);
	c = mix(c, chip_col * (0.88 + 0.2 * tone), edge * (0.3 + 0.65 * chip));  // (3e: every edge paler, the chips near white: the chevrons read)
	// dust on the upward faces (thicker low down and in the blotches) and grime in the joints and undersides
	float up = smoothstep(0.25, 0.85, wn.y);
	float dust = up * clamp(t.g * 1.2 + 0.25 * (1.0 - smoothstep(60.0, 420.0, wy)), 0.0, 1.0) * (0.12 + 0.6 * face) * (1.0 - grime);
	c = mix(c, dust_col * (0.9 + 0.15 * t2.g), clamp(dust, 0.0, 0.6));
	c *= 1.0 - grime * (0.35 + 0.25 * t.g);
	c = mix(c, vec3(0.05, 0.058, 0.075) * (0.8 + 0.5 * tone), grime * 0.75);  // (the hull and undersides: cold graphite)
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(c, sheen_col * (0.35 + 0.65 * max(max(c.r, c.g), c.b)), f * sheen * (1.0 - dust));
	vec3 nm = texture(detail_n, UV).rgb;
	vec3 nm2 = texture(detail_n, UV * 6.0 + vec2(0.37, 0.61)).rgb;
	NORMAL_MAP = normalize(mix(nm, normalize(nm + nm2 - vec3(0.5, 0.5, 1.0)), 0.6 * fine));
	NORMAL_MAP_DEPTH = 1.0 - 0.6 * dust;
	METALLIC = metal * (1.0 - dust) * (1.0 - grime);  // (the dark joints diffuse: as metal they mirrored the brown bowl)
	ROUGHNESS = clamp(0.22 + 0.45 * t.a + 0.45 * dust + 0.45 * grime, 0.0, 1.0);
	SPECULAR = 0.6 - 0.45 * grime;
	FOG = vec4(fog_col, min(haze_max, 1.0 - exp(-d * fog_density * haze_k)));
}
