shader_type spatial;
// HEAT HAZE (scripts/heat_haze.gd, Game.GFX "haze"): the air shimmering behind the jump units' plumes and round a
// Laser-class's beam. A refraction: the frame behind (the opaque pass, hint_screen_texture) read back a pixel or two
// off, the offset from a slow scrolling noise that flows away from the nozzle (or along the beam). Its strength is
// a shift in world metres turned into screen space by the depth, so it stays a faint ripple close up and nothing
// far off. No GDScript per frame: everything it needs is in its node's transform.
//   Plume (beam = false): a child of the flame (MechModel.flames), so the flame's scale says how hard it burns
//   (length over width) and it shows only while the flame does.
//   Beam (beam = true): a layer of the beam (LaserNet.beam), radius_m metres round it (never under min_px on
//   screen), fading as the beam thins (its node's x / z scale 1 -> 0.05).
// Drawn before the other transparent things (render_priority -1): the flames and the beams add their light over it.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool beam = false;
uniform float shift_m = 0.05;  // the apparent shift at full strength, metres at the haze
uniform float mesh_h = 1.4;  // the plume mesh's height (its y runs -mesh_h/2 .. +mesh_h/2)
uniform float radius_m = 2.4;  // beam: the haze's radius round the beam
uniform float min_px = 5.0;  // beam: at least this many pixels of a 720-line view across
global uniform float px_floor_k;  // the width floor's scale: 1 flat; VR thinner (VrRig.PX_FLOOR_K: its wide view's pixels fill the eye)
uniform float flow = 6.0;  // metres a second the ripples travel

varying vec2 fc;  // the noise's coordinates in metres: x round the axis, y along it
varying float a01;  // 0 at the nozzle (the beam's eye) .. 1 at the far end
varying float str;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float len = length(MODEL_MATRIX[1].xyz);
	float ang = atan(VERTEX.z, VERTEX.x);
	if (beam) {
		vec4 axis = MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0);
		vec3 side = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xyz;
		float s = max(length(side), 1e-5);
		float dist = max(-axis.z, 0.1);
		float mpp = 2.0 * dist / (720.0 * abs(PROJECTION_MATRIX[1][1]));
		float r = max(radius_m * s, min_px * px_floor_k * mpp * min(s, 1.0));
		POSITION = PROJECTION_MATRIX * vec4(axis.xyz + side / s * r, 1.0);
		a01 = VERTEX.y + 0.5;
		str = smoothstep(0.05, 0.7, s);
		fc = vec2(ang * radius_m, a01 * len);
	} else {
		float wid = max(length(MODEL_MATRIX[0].xyz), 1e-3);
		a01 = clamp(VERTEX.y / mesh_h + 0.5, 0.0, 1.0);
		str = 0.45 + 0.55 * smoothstep(1.5, 8.0, len / wid);  // idling a little, a hard burn the most
		fc = vec2(ang * wid, a01 * len * mesh_h);
	}
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float m = smoothstep(0.15, 0.8, facing);  // nothing at the rim: no outline
	if (beam) {
		m *= smoothstep(0.0, 0.01, a01) * (1.0 - smoothstep(0.99, 1.0, a01));
	} else {
		m *= smoothstep(0.0, 0.14, a01) * (1.0 - smoothstep(0.45, 1.0, a01));
	}
	m *= str;
	float depth = max(-VERTEX.z, 0.5);
	vec2 q = vec2(fc.x * 0.9, fc.y * 0.55 - TIME * flow);
	vec2 d = vec2(vnoise(q), vnoise(q + vec2(17.3, 5.1))) - 0.5;
	vec2 q2 = vec2(fc.x * 2.1, fc.y * 1.3 - TIME * flow * 1.6);
	d += 0.5 * (vec2(vnoise(q2 + vec2(3.7, 9.2)), vnoise(q2 + vec2(11.1, 2.3))) - 0.5);
	vec2 sh = d * 2.0 * shift_m * m * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * 0.5 / depth;
	float sl = length(sh);
	sh *= min(1.0, 0.006 / max(sl, 1e-6));  // never more than ~0.6% of the view
	vec2 uv = SCREEN_UV + sh;
	// Nothing in front of the haze pulled into it (a leg, the hull): there, the frame as it is.
	float zd = texture(depth_tex, uv).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, zd, 1.0);
	if (-vp.z / vp.w < depth) {
		uv = SCREEN_UV;
	}
	ALBEDO = textureLod(screen_tex, uv, 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.08, m);
}
