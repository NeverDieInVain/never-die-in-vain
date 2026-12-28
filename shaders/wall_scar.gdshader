shader_type spatial;
// THE WALL'S SCARS (SeawallSite._scar): a crater where a Destroyer-class's blow landed. INSTANCE_CUSTOM.r a seed per scar, .g how heavy
// (1 a charge, 0.55 a headbutt). Textured (the Developer's playtest 2026-11-28 #7, "wall damage needs textures": it was flat procedural
// colour, a black blob with cartoon cracks): the fractured concrete (conc_tex, the breach rubble's: rubble_concrete.png) in the hollow,
// darker and rougher the deeper in, the reinforcing bars showing in the bottom of a heavy one, a pale spalled rim of fresh breaks, a
// dusty bruise round it, the cracks running out across the face. conc_tex unset: white (the old flat look, lit the same).
render_mode cull_back, depth_draw_never, specular_disabled;

uniform sampler2D conc_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float tile_m = 7.0;  // m of the face one repeat of conc_tex covers

varying float seed;
varying float heavy;
varying float size_m;

void vertex() {
	seed = INSTANCE_CUSTOM.r * 57.0;
	heavy = INSTANCE_CUSTOM.g;
	size_m = length(MODEL_MATRIX[0].xyz);
}

float wob(float a, float s) {
	return 0.5 * sin(a * 3.0 + s) + 0.3 * sin(a * 7.0 + s * 1.7) + 0.2 * sin(a * 13.0 + s * 2.3);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 tuv = UV * size_m / tile_m + vec2(fract(seed * 0.37), fract(seed * 0.71));
	vec3 tex = texture(conc_tex, tuv).rgb;
	float lum = dot(tex, vec3(0.333));
	vec3 tex2 = texture(conc_tex, tuv * 2.3 + 0.5).rgb;
	float lum2 = dot(tex2, vec3(0.333));
	// the broken edge: wobbling, and chipped by the texture's own grain
	float edge = 0.42 * heavy + 0.1 + 0.09 * wob(a, seed) + 0.05 * (lum2 - 0.5);
	float hollow = 1.0 - smoothstep(edge * 0.62, edge * 0.8, r);
	float rim = (1.0 - smoothstep(edge * 0.95, edge * 1.12, r)) * (1.0 - hollow);
	// a bruise of dust and spall round it, broken up by the grain
	float halo = (1.0 - smoothstep(edge * 1.05, edge * 1.6, r)) * (1.0 - hollow) * (1.0 - rim) * smoothstep(0.35, 0.65, lum2);
	// the cracks: a few jagged spokes, thinning out to the quad's edge
	float spokes = 7.0 + floor(fract(seed) * 4.0);
	float ang = a + 0.16 * sin(r * 13.0 + seed) + 0.07 * sin(r * 31.0 + seed * 1.3) + 0.05 * (lum - 0.5);
	float line = abs(fract(ang * spokes / TAU + seed * 0.13) - 0.5) * 2.0;
	float width = mix(0.09, 0.012, smoothstep(edge, 1.0, r));
	float keep = step(0.42, fract(floor(ang * spokes / TAU + seed * 0.13) * 0.37 + seed));
	float crack = (1.0 - smoothstep(width * 0.6, width, line)) * keep * (1.0 - smoothstep(0.72, 0.98, r)) * step(edge * 0.6, r);
	// the hollow's depth: deeper (darker) toward its middle, the texture's dark grains its holes
	float depth = 1.0 - clamp(r / max(edge * 0.8, 0.01), 0.0, 1.0);
	vec3 inside = tex * mix(0.55, 0.16, depth) * vec3(0.95, 0.94, 0.92);
	inside *= mix(1.0, 0.45, smoothstep(0.45, 0.25, lum));
	// the bars: a grid laid bare in a heavy blow's hollow, rusted, snapped here and there
	vec2 g = UV * size_m / 2.2 + vec2(0.37, 0.61);
	vec2 gl = abs(fract(g) - 0.5) * 2.0;
	float bar = max(1.0 - smoothstep(0.05, 0.1, gl.x), 1.0 - smoothstep(0.05, 0.1, gl.y));
	bar *= step(0.55, fract(sin(dot(floor(g), vec2(12.9898, 78.233)) + seed) * 43758.5453));
	bar *= hollow * smoothstep(0.62, 0.9, heavy) * (1.0 - smoothstep(0.55, 0.85, depth));
	vec3 col = inside;
	col = mix(col, vec3(0.2, 0.11, 0.06) * (0.6 + 0.5 * lum2), bar * 0.85);
	vec3 fresh = tex * vec3(1.12, 1.1, 1.05) + 0.06;  // fresh broken concrete, paler than the weathered face
	col = mix(col, fresh, rim);
	col = mix(col, tex * vec3(0.78, 0.76, 0.72), halo * (1.0 - rim));
	col = mix(col, tex * 0.12, crack);
	ALBEDO = col;
	ALPHA = max(max(hollow, rim * 0.95), max(crack * 0.92, halo * 0.45));
	ROUGHNESS = 1.0;
}
