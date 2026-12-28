// STREET TREES: DETAILED (the Developer 2026-12-14, Codex's Grove Plus pack: "put into 0.7.5, toggleable in options but this
// will be the default"): a city's street trees as full meshes with their colours on the vertices, no texture and no tint
// (assets/trees/street3d/grove/gr_*.glb: near, _mid and _far, CityBuild._trees_grove swaps them by distance). One opaque
// surface, both sides drawn. Codex's summer.gdshader with the 3D street trees' own hand-over added: drawn out to near_end m,
// dithered out over its last fade m, the painted card past it (tree_pl.gdshader hides a twinned card inside twin_near).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float breeze : hint_range(0.0, 2.0) = 0.75;
uniform float near_end = 300.0;
uniform float fade = 30.0;

varying float v_fade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float d = distance(INV_VIEW_MATRIX[3].xyz, root);
	v_fade = 1.0 - smoothstep(near_end - fade, near_end, d);
	if (d > near_end) {
		VERTEX = vec3(0.0);
	} else {
		float phase = dot(root.xz, vec2(0.113, 0.077));
		float h = max(VERTEX.y, 0.0);
		float sway = h * h * 0.0008 * breeze;
		VERTEX.xz += sway * vec2(sin(TIME * 0.87 + phase + h * 0.1), 0.55 * cos(TIME * 1.21 + phase));
	}
}

void fragment() {
	if (v_fade < 0.999 && hash(floor(FRAGCOORD.xy)) > v_fade) {
		discard;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(COLOR.rgb, vec3(0.0)), vec3(0.454545)) : COLOR.rgb;
	ROUGHNESS = 0.95;
}
