// THE SCARS ON THE BIG BUILDINGS (scripts/building_scars.gd; the Developer 2026-11-20: "some kind of visible damage system
// for larger buildings that dont get destroyed"): GPT's painted damage decals (assets/props/building_scars.png, 4 x 2 cells:
// scorch, craters, shell hole, cracks / smashed windows, burnt-out window, spalled corner, soot streak), each a square quad
// laid a hand's breadth off a wall. INSTANCE_CUSTOM: r = the cell (0-7), g = its opacity, b = mirrored (> 0.5), a = the wall's
// colour packed (r * 65536 + g * 256 + b, 0-255 each): the decals' pale broken concrete takes it (GPT's critique 2026-11-20: the
// pale backing clashed with the facades, "giant stickers").
// Lit softly (the walls' sun), a touch of the paint's own colour kept; faded out with distance (fade_a .. fade_b m).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float fade_a = 900.0;
uniform float fade_b = 1400.0;

varying float v_alpha;
varying vec3 v_wall;

void vertex() {
	float cell = floor(INSTANCE_CUSTOM.r + 0.5);
	vec2 uv = UV;
	if (INSTANCE_CUSTOM.b > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec2 cr = vec2(mod(cell, 4.0), floor(cell / 4.0));
	UV = (cr + clamp(uv, vec2(0.004), vec2(0.996))) * vec2(0.25, 0.5);
	v_alpha = INSTANCE_CUSTOM.g;
	float w = INSTANCE_CUSTOM.a;
	v_wall = vec3(floor(w / 65536.0), floor(mod(w, 65536.0) / 256.0), mod(w, 256.0)) / 255.0;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	float l = dot(t.rgb, vec3(0.3, 0.5, 0.2));
	vec3 c = mix(vec3(l), t.rgb, 0.65);
	float sat = max(max(t.r, t.g), t.b) - min(min(t.r, t.g), t.b);
	float pale = smoothstep(0.1, 0.32, l) * (1.0 - smoothstep(0.04, 0.14, sat));  // (the broken concrete, not the soot, glass or rust: linear colour)
	float wl = max(dot(v_wall, vec3(0.3, 0.5, 0.2)), 0.15);
	c = mix(c, v_wall * (l / wl) * 0.92, pale * 0.7);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	float d = length(VERTEX);
	ALPHA = t.a * v_alpha * (1.0 - smoothstep(fade_a, fade_b, d));
}
