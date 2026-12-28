shader_type spatial;
render_mode unshaded, cull_back;
// The refine trial's chibi body (look["refine"], scripts/chibi.gd _ramp_material): a hand-set 3-tone ramp instead
// of the 3D light's smooth falloff. Each (flat-shaded) face takes one of three tones from its angle to the sun:
// LIGHT (warm, lifted), MID (the vertex colour as authored) or SHADOW (darker, shifted cool/violet), so the
// pixel sprite gets clean colour regions rather than a soft gradient.

// Round 2: a top-left key light of its own (screen left, up, a little toward the camera), so a chibi facing the
// camera reads lit on its left, authored colour across the front, shadow down its right; the light tone a cool
// lift (+light_add) rather than a multiply, so the near-black navy cloth still gets a visible highlight.
uniform vec3 to_sun = vec3(-0.55, 0.7, 0.45);  // world direction toward the light (+X screen right, +Z the camera)
uniform float light_at = 0.6;    // facing the light more than this: the light tone
uniform float shadow_at = -0.15; // less than this: the shadow tone
uniform vec3 shadow_mul = vec3(0.58, 0.6, 0.76);
uniform vec3 light_mul = vec3(1.1, 1.08, 1.05);
uniform vec3 light_add = vec3(0.065, 0.068, 0.085);

varying vec3 wn;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	vec3 c = COLOR.rgb;  // authored sRGB vertex colour
	float l = dot(normalize(wn), normalize(to_sun));
	vec3 o = c;
	if (l > light_at) {
		o = min(c * light_mul + light_add, vec3(1.0));
	} else if (l < shadow_at) {
		o = c * shadow_mul;
	}
	ALBEDO = to_linear(o);
}
