shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)

// One ground quad, four grade samples. The skirt darkens towards the wall
// without a depth lookup or a shadow pass. Local coordinates survive rebasing.
uniform sampler2D fracture : source_color, filter_linear_mipmap, repeat_enable;
varying flat float fallen;
varying flat float timber;
varying vec2 offset;
varying flat vec2 extent;
varying flat float reach;
varying flat float strength;
varying flat vec2 bias;

void vertex() {
	vec2 t = VERTEX.xz + 0.5;
	VERTEX.y = mix(mix(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM.g, t.x),
		mix(INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.a, t.x), t.y);
	vec3 x = MODEL_MATRIX[0].xyz;
	vec3 z = MODEL_MATRIX[2].xyz;
	extent = 0.5 * vec2(length(x), length(z));
	offset = VERTEX.xz * extent * 2.0;
	reach = clamp(min(extent.x, extent.y) * 0.58, 3.0, 13.0);
	// Reuse this quad for the dust footprint after a hit. Instance colour
	// carries the projected impact direction, building family and state.
	fallen = 1.0 - COLOR.a;
	timber = COLOR.b;
	vec3 direction = fallen > 0.5 ? vec3(COLOR.r*2.0-1.0,0.0,COLOR.g*2.0-1.0) : vec3(0.8,0.0,-0.6);
	bias = vec2(dot(normalize(x),direction), dot(normalize(z),direction));
	strength = 1.0 - smoothstep(900.0, 2100.0, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
}

void fragment() {
	vec2 half_size = extent - vec2(reach);
	if (fallen > 0.5) {
		// Windrow on the impact side, kept inside the existing foundation
		// skirt. No extra decals, colliders, or particles left after a fall.
		float spill = min(reach, 5.4);
		vec2 edge = max(abs(offset - bias * spill * 0.27) - half_size, vec2(0.0));
		float grit = texture(fracture, offset / 4.1).g;
		float band = length(edge) / spill;
		float floor_dust = 1.0 - smoothstep(0.12,0.68,band + (grit - 0.15)*0.72);
		vec3 soil = mix(vec3(0.082,0.076,0.071),vec3(0.094,0.062,0.043),timber);
		ALBEDO = soil * (0.26 + grit*2.9 + band*0.45) * (1.0 - wx_ground.z);
		ALPHA = strength * floor_dust * 0.82;
	} else {
		float contact = length(max(abs(offset) - half_size, vec2(0.0)));
		float shade = length(max(abs(offset - bias * reach * 0.50) - half_size, vec2(0.0)));
		float foot = 1.0 - smoothstep(0.0, reach * 0.55, contact);
		float projected = 1.0 - smoothstep(0.04, reach * 0.50, shade);
		ALBEDO = vec3(0.012,0.018,0.032);
		ALPHA = strength * (0.29 * foot + 0.37 * projected);
	}
}
