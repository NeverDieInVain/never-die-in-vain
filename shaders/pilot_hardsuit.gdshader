// The PILOT HARDSUIT on the skinned pilot body (PilotFigure outfit "hardsuit"; docs/pilot_skinned.md, "The hardsuit").
// One material a sex (one draw a figure, as the gel suit's): the repainted albedo and a mask, both on the
// gel body's own UVs (tools/blender/hardsuit_tex.py). Per figure (instance uniforms, no material copies):
// the TRIM colour on the piping, the RANK as bars across the shoulder plates (1-3 dark; ACE one gold;
// KENSEI gold and red); the plates themselves always the light grey.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
// R the piping; G the shoulder plates (0 off them, else 0.1 + 0.9 u: u across the plate from the shoulder
// outward); B the gloss, or on the plates v (front to back)
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;

instance uniform vec3 trim = vec3(0.63, 0.03, 0.025);  // linear
instance uniform float bars = 0.0;  // 0..3 bars
instance uniform float gold = 0.0;  // 1: the first bar gold (ACE, KENSEI)
instance uniform float mark = 0.0;  // 1: the second bar red (KENSEI)

const vec3 GOLD = vec3(0.69, 0.43, 0.075);
const vec3 BAR = vec3(0.0075, 0.0075, 0.011);  // #15151b: dark bars (white on the light grey read poorly; as the chibi)
const vec3 MARK = vec3(0.7, 0.02, 0.015);

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	vec3 m = texture(mask_tex, UV).rgb;
	float plate = smoothstep(0.03, 0.08, m.g);
	float u = clamp((m.g - 0.1) / 0.9, 0.0, 1.0);
	float v = m.b;
	float face = plate * smoothstep(0.1, 0.16, v) * (1.0 - smoothstep(0.84, 0.9, v));
	// the knee lights (the albedo's own pure red)
	float light = clamp((a.r - 4.0 * max(a.g, a.b) - 0.3) * 3.0, 0.0, 1.0);
	// the RANK: bars across the plate (the first nearest the shoulder), the plate itself never recoloured:
	// ROOKIE / PILOT / VETERAN 1-3 dark bars; ACE one gold bar; KENSEI a gold bar and a red one
	float fw = clamp(fwidth(u), 0.004, 0.03);  // (capped: u jumps at the plates' UV seams)
	float b = 0.0;
	float bg = 0.0;
	vec3 bc = BAR;
	for (int i = 0; i < 3; i++) {
		float on = step(float(i) + 0.5, bars);
		float c = 0.3 + 0.2 * float(i);
		float k = on * (1.0 - smoothstep(0.055, 0.055 + fw, abs(u - c)));
		vec3 col = (i == 0 && gold > 0.5) ? GOLD : ((i == 1 && mark > 0.5) ? MARK : BAR);
		if (k > b) {
			b = k;
			bc = col;
			bg = (i == 0 && gold > 0.5) ? 1.0 : 0.0;
		}
	}
	b *= face;
	a = mix(a, bc, b);
	// the piping, in the trim colour
	float pipe = m.r * (1.0 - plate);
	a = mix(a, trim, pipe);
	ALBEDO = a;
	float gloss = mix(m.b, 0.5, plate);  // (the plates: satin, flat: no streaky reflections)
	ROUGHNESS = mix(0.8, 0.14, gloss);
	METALLIC = plate * mix(0.1, 0.7, b * bg);
	SPECULAR = 0.5;
	CLEARCOAT = (1.0 - plate) * smoothstep(0.7, 0.85, gloss) * 0.6;
	CLEARCOAT_ROUGHNESS = 0.12;
	RIM = 0.25;
	RIM_TINT = 0.4;
	EMISSION = trim * pipe * 0.06 + vec3(1.0, 0.08, 0.05) * light * 1.6;
}
