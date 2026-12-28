shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The jump units' plumes (MechModel.flames): a cone from the nozzle (local y -0.5) to the tip
// (+0.5), stretched by the model to the thrust. Additive, unshaded, all in the shader (no
// particles): a hot blue-white core and a bright ring at the nozzle, shock diamonds in the core
// at high thrust, an orange-violet translucent tail, a flickering turbulent edge, the
// afterburner's flare-out, and a sputter as it lights or cuts. One material per model (both
// plumes), the same draws as the old flat flame.

uniform float brake = 0.0;  // Forward main exhaust on the jump units.
uniform float power = 0.5;  // 0..1 thrust in use
uniform float boost = 0.0;  // 0..1 afterburner (boosting)
uniform float sputter = 0.0;  // 0..1 lighting or cutting out
uniform float alpha = 1.0;  // overall strength
uniform float rich = 0.0;  // 0..1 a richer, less efficient burn: yellow-orange (Shift boosting in jump mode, MechModel.skim_k)

varying float t;  // 0 at the nozzle .. 1 at the tip
varying float seed;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	t = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	seed = NODE_POSITION_WORLD.x * 0.37 + NODE_POSITION_WORLD.z * 0.11 + NODE_POSITION_WORLD.y * 0.05;
	// Turbulent edge: the cone's rings wobble, more toward the tail; the afterburner bulges it.
	float ang = atan(VERTEX.z, VERTEX.x);
	float wob = 1.0 + (noise(t * 7.0 - TIME * 16.0 + seed + ang * 1.3) - 0.5) * 0.55 * t;
	float flare = 1.0 + boost * 0.45 * smoothstep(0.0, 0.3, t) * (1.0 - t);
	VERTEX.xz *= wob * flare;
}

void fragment() {
	// (t is interpolated: across the tip cap, where every vertex has t = 1, it can come out a hair
	// over 1, and pow(1 - t, 0.9) of a negative is NaN: additive into the frame, the glow bloomed
	// each such pixel into a white orb at every plume's tip. Clamped, and the result guarded.)
	float tc = clamp(t, 0.0, 1.0);
	float facing = abs(dot(normalize(NORMAL + vec3(0.0, 1.0e-5, 0.0)), normalize(VIEW)));
	float core = facing * facing;
	float flick = 0.8 + 0.4 * noise(TIME * 31.0 + seed * 7.0);
	vec3 hot = vec3(0.8, 0.92, 1.0);
	vec3 blue = vec3(0.3, 0.55, 1.0);
	vec3 tail = vec3(0.95, 0.42, 0.55);  // orange going violet
	vec3 col = mix(hot, blue, smoothstep(0.0, 0.3, tc));
	col = mix(col, tail, smoothstep(0.3, 0.95, tc));
	col = mix(col, mix(vec3(0.36, 1.00, 1.6), vec3(0.07, 0.27, 1.0), smoothstep(0.18, 0.95, tc)), brake);
	vec3 warm = mix(vec3(1.0, 0.88, 0.6), vec3(1.0, 0.55, 0.16), smoothstep(0.05, 0.6, tc));  // (white-yellow at the nozzle to orange)
	col = mix(col, warm, clamp(rich, 0.0, 1.0) * 0.75);
	// Shock diamonds: bright beads down the core near the nozzle, at high thrust.
	float k = smoothstep(0.55, 1.0, power + boost * 0.5);
	float dia = pow(max(0.0, cos(tc * 6.2832 * (4.0 + boost * 2.0) - TIME * 2.0)), 8.0) * (1.0 - smoothstep(0.08, 0.55, tc)) * core * k;
	// The glow ring at the nozzle lip.
	float ring = (1.0 - smoothstep(0.0, 0.07, tc)) * (0.6 + 0.6 * (1.0 - facing));
	float edge = 0.65 + 0.7 * noise(UV.x * 14.0 + tc * 9.0 - TIME * 22.0 + seed);
	float body = pow(max(1.0 - tc, 0.0), 0.9) * mix(0.25 * edge, 1.0, core) * flick;
	float a = body + ring * 1.4 + dia * 1.8;
	a *= alpha * (1.0 + boost * 0.7);
	// Lighting / cutting out: it stutters.
	float sp = step(0.45, noise(TIME * 48.0 + seed * 3.0));
	a *= mix(1.0, sp, clamp(sputter, 0.0, 1.0));
	a *= 1.0 + 0.85 * brake;
	vec3 o = (col + vec3(1.0) * dia) * a;
	ALBEDO = (any(isnan(o)) || any(isinf(o))) ? vec3(0.0) : clamp(o, vec3(0.0), vec3(16.0));
}
