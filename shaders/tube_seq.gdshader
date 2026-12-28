// THE SEAWALL's launch tubes' lights, sequenced (the Developer 2026-11-08: "do a startup sequence, flashing lights klaxons etc,
// launch count down from the tube operator etc, sell the ambience and immersion"): the light strips high up the bores and the
// lamps low down (tools/blender/seawall_tubes.py tube_strip / tube_lamp). SeawallSite.tube_seq sets the mode:
//   0 standing by: steady white;  1 THE SEQUENCE: the strips dimmed, red flashes rolling down the bore, the lamps flashing red
//   (the two rows out of step);  2 LAUNCH: green, a chase of light racing out toward the mouth ahead of the shuttle, the
//   bore behind it steady green;  3 after: steady white again.
// depth: the bore's model-space z (m in from the mouth).
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

uniform int mode = 0;
uniform float t = 0.0;        // s since the mode began
uniform float cat_d = 1.0e6;  // the shuttle's depth (mode 2)
uniform float lamp = 0.0;     // 1: the low lamps' material

varying float depth;

void vertex() {
	depth = VERTEX.z;
}

void fragment() {
	vec3 white = vec3(1.0, 0.96, 0.88) * (lamp > 0.5 ? 1.6 : 2.2);
	vec3 c = white;
	if (mode == 1) {
		float roll = fract(t * 0.9 - depth / 90.0);  // red bands rolling out of the deep toward the mouth
		float on = smoothstep(0.0, 0.08, roll) * (1.0 - smoothstep(0.35, 0.5, roll));
		if (lamp > 0.5) {
			float f = step(0.5, fract(t * 1.6));
			c = mix(vec3(0.18, 0.02, 0.01), vec3(2.8, 0.18, 0.08), f);
		} else {
			c = mix(white * 0.18, vec3(2.4, 0.16, 0.07), on);
		}
	} else if (mode == 2) {
		vec3 g = vec3(0.25, 2.4, 0.6);
		if (depth > cat_d + 20.0) {
			c = g * 0.55;  // behind the shuttle: the bore gone green
		} else {
			float p = fract((depth + t * 260.0) / 48.0);  // a chase racing out toward the mouth
			float on = 1.0 - smoothstep(0.0, 0.3, p);
			c = mix(g * 0.12, g * 1.3, on);
		}
		if (lamp > 0.5) {
			c *= 0.8;
		}
	}
	ALBEDO = c;
}
