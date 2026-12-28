// STREET TREES 3D (the Developer 2026-12-10: "use the tree generator options"): a city's street trees close to, EZ-Tree
// meshes (assets/trees/street3d/ez_*.glb, tools/blender/eztree_street.py: bark and an alpha-cut leaf sprig), one
// MultiMesh a species and surface (CityBuild._trees_3d). Drawn out to near_end m, dithered out over its last fade m; past it the painted card
// tree stands in (tree_pl.gdshader hides a twinned card inside twin_near). A gentle sway, the instance colour's tint.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float near_end = 300.0;
uniform float fade = 30.0;
uniform float sway = 1.0;
uniform vec3 tint = vec3(1.0);  // (the leaf sprig's colour: glTF keeps no Blender tint)
uniform float desat = 0.0;  // (the sprig greyed first: a cherry's pink from a green leaf)

varying float v_fade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(INV_VIEW_MATRIX[3].xyz, o);
	v_fade = 1.0 - smoothstep(near_end - fade, near_end, d);
	if (d > near_end) {
		VERTEX = vec3(0.0);
	} else {
		float hf = clamp(VERTEX.y / 12.0, 0.0, 1.0);
		float ph = o.x * 0.13 + o.z * 0.07;
		VERTEX.xz += vec2(sin(TIME * 0.9 + ph), cos(TIME * 0.7 + ph * 1.3)) * hf * hf * 0.12 * sway;
	}
}

void fragment() {
	if (v_fade < 0.999 && hash(floor(FRAGCOORD.xy)) > v_fade) {
		discard;
	}
	vec4 t = texture(tex, UV);
	vec3 c = mix(t.rgb, vec3(dot(t.rgb, vec3(0.3, 0.59, 0.11)) * 1.35), desat);
	ALBEDO = c * tint * COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
