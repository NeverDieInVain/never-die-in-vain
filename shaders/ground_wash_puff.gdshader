shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// GROUND WASH (scripts/ground_wash.gd): the jump units' downwash kicking up the ground. One MultiMesh
// of camera-facing quads, aged and drifted here from their spawn data: the CPU only writes new ones
// (a fixed ring, the oldest recycled). Two kinds:
//   puff   a soft billow of dust (spray over water) that grows, slows and fades
//   fleck  a small chip flung out and falling back (grass and leaves on meadow, clods on earth,
//          droplets over water)
// Instance data: the basis' x scale the start size, its y scale the lifetime (s), the origin the
// spawn point in WORLD space (origin subtracted here); INSTANCE_CUSTOM xyz the velocity, w the birth
// time; COLOR r a shade, g the kind (0 puff, 1 fleck; +2 over the sea), b the drag, a the alpha.
// What it's made of is read off the zone map where it was born (GPU: no CPU per particle).

#include "res://shaders/height.gdshaderinc"

uniform sampler2D dot : filter_linear;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // assets/tsf/armour_noise.png (R mottle): the billow's lumpy edge
uniform float now = 0.0;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark; 0 by day)
global uniform sampler2D beach_paint;  // (THE BEACH PAINT: R sand; a 1x1 black image on every other zone)
uniform vec3 origin = vec3(0.0);
uniform vec3 sun_tint : source_color = vec3(1.0);  // the light's colour (dusk, overcast)
varying vec4 v_col;
varying float v_fleck;
varying vec3 v_seed;  // x, y: the noise offset, z: age (the billow churns)

float h1(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void vertex() {
	float s0 = length(MODEL_MATRIX[0].xyz);
	float life = length(MODEL_MATRIX[1].xyz);
	float age = now - INSTANCE_CUSTOM.w;
	float k = age / life;
	float fleck = step(0.5, mod(COLOR.g, 2.0));
	float sea = step(1.5, COLOR.g);
	float drag = max(COLOR.b * 4.0, 0.05);
	vec3 born = MODEL_MATRIX[3].xyz;
	vec3 at = born - origin + INSTANCE_CUSTOM.xyz * (1.0 - exp(-drag * age)) / drag;
	// Flecks fall (and stop at the ground they were thrown from); puffs grow and climb a little.
	at.y -= fleck * 6.0 * age * age;
	at.y = max(at.y, born.y - 1.2);
	float s = s0 * mix(1.0 + k * 2.8, 1.0, fleck);
	if (k < 0.0 || k >= 1.0) s = 0.0;
	// What the ground is where it was born: water (spray), farmland (earth), else grass.
	vec4 z = zone_on > 0.5 ? terrain_zone(born.xz) : vec4(0.0);
	float water = max(smoothstep(0.35, 0.65, z.b), sea);
	float farm = clamp(z.g * 0.75, 0.0, 1.0);
	float r = h1(born);
	vec3 dust = mix(vec3(0.78, 0.74, 0.63), vec3(0.66, 0.54, 0.4), farm);  // pale meadow dust .. brown earth (lighter than the ground: it reads against it)
	vec3 chip = mix(mix(vec3(0.2, 0.29, 0.09), vec3(0.38, 0.36, 0.17), r), mix(vec3(0.25, 0.18, 0.11), vec3(0.4, 0.31, 0.2), r), farm);
	// (on the beach: warm sand, a cloud of it, and grains not grass)
	float sand = textureLod(beach_paint, (born.xz + 16000.0) / 32000.0, 0.0).r;
	dust = mix(dust, vec3(0.9, 0.83, 0.66), sand);
	chip = mix(chip, mix(vec3(0.82, 0.74, 0.55), vec3(0.62, 0.55, 0.4), r), sand);
	vec3 spray = vec3(0.86, 0.9, 0.93);
	vec3 col = mix(mix(dust, chip, fleck), spray, water);
	float a = COLOR.a * mix(1.0, 1.25, water);
	// Puffs: in fast, out slow. Flecks: solid, gone at the end.
	a *= mix(sqrt(max(1.0 - k, 0.0)) * (1.0 - k * 0.3) * min(age * 20.0, 1.0), 1.0 - smoothstep(0.8, 1.0, k), fleck);
	// Spin the flecks' quads so they tumble (a leaf turning in the air).
	float ang = fleck * (r * 6.28 + age * (6.0 + r * 10.0));
	vec3 rx = INV_VIEW_MATRIX[0].xyz * cos(ang) + INV_VIEW_MATRIX[1].xyz * sin(ang);
	vec3 ry = -INV_VIEW_MATRIX[0].xyz * sin(ang) + INV_VIEW_MATRIX[1].xyz * cos(ang);
	mat4 bb = mat4(vec4(rx * s, 0.0), vec4(ry * s, 0.0), vec4(INV_VIEW_MATRIX[2].xyz * s, 0.0), vec4(at, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_col = vec4(col * COLOR.r * sun_tint, a);
	v_fleck = fleck;
	v_seed = vec3(r * 7.31, fract(r * 13.7) * 5.1, age);
}

void fragment() {
	float d = texture(dot, UV).a;
	// A billow, not a disc: its edge eaten into lumps by the mottle, churning as it rolls out.
	float n = texture(noise_tex, UV * 0.45 + v_seed.xy + vec2(0.0, -v_seed.z * 0.05)).r;
	d = mix(smoothstep(0.0, 0.75, d - (n - 0.5) * 0.7) * smoothstep(0.0, 0.3, d), d, v_fleck);  // (and never past the dot: no square edges)
	// A soft volume: the top of a billow catches the sun, the underside sits in its own shade.
	vec3 c = v_col.rgb * mix(1.12, 0.78, UV.y * (1.0 - v_fleck));
	float a = mix(d * (1.0 - smoothstep(0.62, 0.98, UV.y)), smoothstep(0.25, 0.55, d), v_fleck);  // (a billow's foot soft: it meets the ground without a cut line)
	ALBEDO = c * (1.0 - wx_ground.z);
	ALPHA = clamp(v_col.a * a, 0.0, 1.0);
}
