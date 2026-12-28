// THE SIMULATOR'S MOCK CITY (scripts/sim_city.gd; the Developer 2026-11-06: "a crude computer generated city"): flat-filled
// polygons, three tones by which way a face looks, a grid of window lines, bright wireframe edges a fixed width on screen,
// the odd lit window. UV is 0..1 across each face (tools/blender/sim_city_kit.py); INSTANCE_CUSTOM is the block's fill colour.
shader_type spatial;
render_mode unshaded, cull_back;

varying vec3 v_n;
varying vec3 v_size;
varying vec3 v_fill;
varying vec3 v_local;
uniform float rise = 1.0;  // (the simulator booting: the blocks grow out of the grid)

void vertex() {
	VERTEX.y *= rise;
	v_n = NORMAL;
	v_size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_fill = INSTANCE_CUSTOM.rgb;
	v_local = VERTEX * v_size;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 n = normalize(v_n);
	float tone = n.y > 0.5 ? 1.15 : (abs(n.x) > 0.5 ? 0.72 : 0.45);
	vec3 col = v_fill * tone;
	if (n.y < 0.5) {
		// walls: floors every 6 m, bays every 9 m
		float along = abs(n.x) > 0.5 ? v_local.z : v_local.x;
		vec2 cell = vec2(along / 9.0, v_local.y / 6.0);
		vec2 f = abs(fract(cell) - 0.5);
		float win = smoothstep(0.42, 0.40, max(f.x, f.y));
		float lit = step(0.93, hash(floor(cell) + floor(v_size.xz)));
		col = mix(col * 0.72, col, win);
		col = mix(col, vec3(0.75, 0.95, 1.0), lit * win * 0.7);
	}
	// the wireframe: this face's edges, ~1.6 px whatever the distance
	vec2 e = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(1.0e-5));
	float edge = 1.0 - smoothstep(1.0, 1.9, min(e.x, e.y));
	col = mix(col, vec3(0.3, 0.95, 1.0), edge);
	ALBEDO = col;
}
