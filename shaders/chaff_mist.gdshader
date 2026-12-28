shader_type spatial;
// Chaff: a fine metallic mist, not smoke (the Developer, 2026-10-10: "a mild particulate").
// One MultiMesh of tiny quads shared by every cloud (scripts/chaff.gd); everything moves here on the
// GPU: each speck's place in the cloud (COLOR.rgb: a point in the unit ball, 0..1 packed), the cloud's
// radius / density / age (instance uniforms per cloud), a slow fall and drift, and a glint as the
// flake turns to the light (silvery to coppery). Additive and sparse: you see where it is, and
// through it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float radius = 70.0;
instance uniform float density = 1.0;  // 1 fresh .. 0 gone
instance uniform float age = 0.0;
// A Laser-class beam refracted on the cloud (scripts/laser_net.gd refract_fx): the flakes round where it
// struck flare red-orange to white, bigger, for a moment (flash 1 -> 0; Chaff.flash). World position.
instance uniform vec3 flash_at = vec3(0.0);
instance uniform float flash = 0.0;
const float FLASH_R = 90.0;  // m: how far round the strike the flakes light
uniform float speck = 0.5;  // m: a flake's quad (fine: a glint, not a flake you can count)
uniform vec3 silver : source_color = vec3(0.72, 0.76, 0.84);
uniform vec3 copper : source_color = vec3(0.9, 0.6, 0.38);

varying float v_glint;
varying vec3 v_tint;
varying vec2 v_uv;
varying float v_fade;
varying float v_flash;

void vertex() {
	vec3 off = (COLOR.rgb * 2.0 - 1.0) * vec3(1.0, 0.55, 1.0);  // the unit ball, flattened (a bank, not a ball)
	float ph = INSTANCE_CUSTOM.x * 6.2832;
	float f = mix(1.5, 6.0, INSTANCE_CUSTOM.y);
	float fall = mix(0.4, 1.8, INSTANCE_CUSTOM.z);  // m/s: flakes settle at their own rate
	// Each cloud's own random turn (the node's basis) so the shared pattern never repeats.
	vec3 c = (MODEL_MATRIX * vec4(off * radius, 1.0)).xyz;
	c.y -= fall * age;
	c.xz += vec2(sin(age * 0.11 + ph), cos(age * 0.09 + ph * 1.3)) * (4.0 + age * 0.25);  // a slow drift
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float dist = length(cam - c);
	float sz = speck * max(1.0, dist / 350.0);  // (far off a flake stays a pixel or so, not nothing)
	v_flash = 0.0;
	if (flash > 0.001) {
		vec3 fd = c - flash_at;
		v_flash = flash * exp(-dot(fd, fd) / (FLASH_R * FLASH_R));
		sz *= 1.0 + 6.0 * v_flash;  // (a lit flake flares bigger: the sparkle in the mist)
	}
	// THE TAIL-OFF (scripts/chaff.gd density): as the cloud thins, flakes drop out (a hash of each one's place), so it
	// visibly goes from a bank to a sparse scatter: the player can read how much it still covers.
	float keep = fract(sin(dot(COLOR.rgb, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	if (keep > density) {
		sz = 0.0;
	}
	vec4 vc = VIEW_MATRIX * vec4(c, 1.0);
	vc.xy += VERTEX.xy * sz;
	POSITION = PROJECTION_MATRIX * vc;
	// The glint: mostly dim, a sharp flash now and then as the flake turns.
	float s = 0.5 + 0.5 * sin(TIME * f + ph);
	v_glint = 0.14 + 1.5 * pow(s, 20.0);
	v_tint = INSTANCE_CUSTOM.w > 0.8 ? copper : silver;  // (one in five a coppery flake)
	v_uv = UV;
	v_fade = clamp(1.0 - (dist - 2500.0) / 5000.0, 0.0, 1.0) * smoothstep(6.0, 40.0, dist);  // (and none right in your face)  // (fogged out far off: additive specks don't take the fog)
}

void fragment() {
	vec2 q = v_uv * 2.0 - 1.0;
	float d = clamp(1.0 - dot(q, q), 0.0, 1.0);
	ALBEDO = v_tint * v_glint * d * d * sqrt(density) * v_fade * 0.8;  // (fewer flakes carry the thinning; each dims a little)
	if (v_flash > 0.001) {
		float tw = 0.6 + 0.4 * sin(TIME * 40.0 + v_glint * 17.0);  // (a crackle across the lit flakes)
		ALBEDO += mix(vec3(1.0, 0.25, 0.08), vec3(1.0, 0.9, 0.75), v_flash) * v_flash * d * d * tw * 8.0 * v_fade;
	}
}
