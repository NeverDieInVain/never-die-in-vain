shader_type spatial;
// A fine beam of light (scripts/laser_net.gd beam(): the Laser-class's shot; scripts/laser_tell.gd: the faint blue
// lock-on line while it charges; the Developer 2026-11-04: "not quite so chunky, looks like it could come out of their
// eye"). On a unit cylinder (radius 1 round its local y axis): `radius_m` metres across close up, but never thinner
// than `min_px` pixels on screen, so a beam from a Laser-class 3 km off still reads as a hairline instead of vanishing.
// Its node's x / z scale still thins it (the beam's fade: 1 -> 0.05 takes the pixel floor down with it). Soft edged
// (bright down the middle, nothing at the rim: light, not a tube).
// INSTANCE_CUSTOM.a (use_custom, the MultiMesh lock lines): a multiplier on its alpha.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.2, 0.1, 0.5);
uniform float radius_m = 0.2;
uniform float min_px = 1.5;  // in pixels of a 720-line view (the same share of any view's height)
uniform bool use_custom = false;
global uniform float px_floor_k;  // the width floor's scale: 1 flat; VR thinner (VrRig.PX_FLOOR_K: its wide view's pixels fill the eye)
uniform float flicker = 0.0;  // 0..1: a shimmer along it (the lock line)

varying float k;
varying float along;

void vertex() {
	vec4 axis = MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0);
	vec3 side = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xyz;
	float s = max(length(side), 1e-5);  // (its node's thickness scale: 1, down to 0.05 as it fades)
	float dist = max(-axis.z, 0.1);
	float mpp = 2.0 * dist / (720.0 * abs(PROJECTION_MATRIX[1][1]));
	float r = max(radius_m * s, min_px * px_floor_k * mpp * min(s, 1.0));
	POSITION = PROJECTION_MATRIX * vec4(axis.xyz + side / s * r, 1.0);
	k = use_custom ? INSTANCE_CUSTOM.a : 1.0;
	along = VERTEX.y;
}

void fragment() {
	float edge = abs(dot(NORMAL, VIEW));  // 1 down the middle, 0 at the rim
	float a = colour.a * k * smoothstep(0.0, 0.8, edge);
	if (flicker > 0.0) {
		a *= 1.0 - flicker * (0.5 + 0.5 * sin(along * 40.0 - TIME * 30.0)) * (0.6 + 0.4 * sin(TIME * 17.0));
	}
	ALBEDO = colour.rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
