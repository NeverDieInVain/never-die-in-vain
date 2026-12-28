// LIGHT SHAFTS (scripts/light_shafts.gd; the Developer 2026-11-11, "what about lighting like godrays or something"):
// a faint beam of light falling through a break in the grey deck. One MultiMesh of open cylinders, each slanted
// along the sun (the instance's basis: x / z the radius, y the axis from the ground to the deck), drifting with
// the cloud deck (the global cloud_drift: the same travel as the cloud shadows on the ground).
// Unshaded, additive, no depth write, no fog (faded by distance here instead), no shadows.
//   - soft sides: the surface fades where it turns edge-on (|N.V|), front and back faces both drawn: a soft
//     glowing volume, never a flat card
//   - a vertical gradient: fades into the ground at the foot and into the deck toward the top
//   - soft where it meets the ground or anything else (the depth texture: soft-particle style)
//   - fades out near the camera (per pixel and per beam: flying through it shows nothing)
//   - faint streaks and dust from the cloud texture (the global cloud_tex: no extra texture), a slow breathing
// INSTANCE_CUSTOM: x the beam's fade (0..1, the script's fade in / out), y its seed, z its own strength.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, world_vertex_coords;

global uniform vec4 cloud_drift;  // xy: the wind's travel (m, world xz)
global uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(0.9, 0.91, 0.93);
uniform float strength = 0.05;
uniform float near_fade = 750.0;  // m: a pixel nearer than this fades out (gone at 30% of it)
uniform float far_fade = 11000.0;  // m: gone by here
uniform float soft = 90.0;  // m: the soft blend where it meets the ground

varying float v_k;  // the beam's fade x the camera-near-the-beam fade
varying float v_seed;
varying vec3 v_axis;  // the beam's axis (view space, unit): seen along it, the beam fades (never an X or a point)
varying vec3 v_n;  // the true surface normal (view space): the slant shears the cylinder, so the engine's (horizontal) one is wrong

void vertex() {
	// (the beam's frame drifts with the deck: placed in the cloud frame, world = cloud - drift)
	VERTEX.xz -= cloud_drift.xy;
	vec3 base = MODEL_MATRIX[3].xyz;
	base.xz -= cloud_drift.xy;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float r = length(MODEL_MATRIX[0].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float t = clamp(dot(cam - base, axis) / max(dot(axis, axis), 1.0), 0.0, 1.0);
	float d = length(cam - (base + axis * t));
	v_k = INSTANCE_CUSTOM.x * INSTANCE_CUSTOM.z * smoothstep(r * 0.3, r * 0.3 + 500.0, d);
	v_axis = normalize((VIEW_MATRIX * vec4(axis, 0.0)).xyz);
	v_seed = INSTANCE_CUSTOM.y;
	float ang = UV.x * 6.2831853;
	mat3 m = mat3(MODEL_MATRIX);
	v_n = (VIEW_MATRIX * vec4(normalize(transpose(inverse(m)) * vec3(cos(ang), 0.0, sin(ang))), 0.0)).xyz;
}

void fragment() {
	if (v_k <= 0.001) {
		discard;
	}
	float h = UV.y;  // 0 the foot, 1 the deck
	// light landing: brightest in the lower middle (a few hundred m over the ground), soft at the very foot, only a
	// gentle trace right under the deck (never glowing streaks painted on the cloud)
	float grad = smoothstep(0.0, 0.1, h) * (1.0 - 0.82 * smoothstep(0.18, 0.75, h)) * (1.0 - smoothstep(0.85, 1.0, h));
	// broad, diffuse sides (no bright tube): a gentle fall-off to the silhouette
	float nv = abs(dot(normalize(v_n), normalize(VIEW)));
	float edge = nv * (0.6 + 0.4 * nv);
	// seen along its axis (toward the sun, or a far beam's foot end-on) it would pinch to an X or a point: faded out
	float along = abs(dot(normalize(VIEW), v_axis));
	float side = 1.0 - smoothstep(0.6, 0.9, along);
	// streaks along the beam (the texture tiles: x round the cylinder a whole number of times) and dust drifting down it
	float s1 = texture(cloud_tex, vec2(UV.x * 3.0 + v_seed, h * 0.16 + v_seed * 0.37 - TIME * 0.0035)).r;
	float s2 = texture(cloud_tex, vec2(UV.x * 7.0 - v_seed, h * 1.6 + TIME * 0.006)).b;
	// broken up along its length: brighter and fainter stretches, slowly shifting (never one even tube)
	float s3 = texture(cloud_tex, vec2(v_seed * 0.73 + UV.x * 0.15, h * 0.45 + TIME * 0.0012)).g;
	// (separate rays with darker gaps between them, never one even sheet)
	float streak = (0.12 + 1.5 * smoothstep(0.3, 0.72, s1)) * (0.85 + 0.3 * s2) * (0.45 + 0.55 * smoothstep(0.15, 0.75, s3));
	float breath = 0.74 + 0.18 * sin(TIME * 0.11 + v_seed * 6.2832) + 0.08 * sin(TIME * 0.043 + v_seed * 2.7);
	float dist = length(VERTEX);
	float nearf = smoothstep(near_fade * 0.3, near_fade, dist);
	float farf = 1.0 - smoothstep(far_fade * 0.55, far_fade, dist);
	// far off, the foot (where perspective squeezes the beam toward a point at the horizon) dimmed: never a spotlight
	// shining up out of the horizon
	farf *= mix(1.0, smoothstep(0.05, 0.45, h), smoothstep(2500.0, 6500.0, dist));
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene = -sp.z / sp.w;
	float softf = clamp((scene + VERTEX.z) / soft, 0.0, 1.0);
	ALBEDO = tint;
	ALPHA = clamp(strength * v_k * grad * edge * side * streak * breath * nearf * farf * softf, 0.0, 1.0);
}
