shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A big gun's shell in flight (the fleet's 46 cm rounds: scripts/bombardment.gd; the army's 155 mm: scripts/allies.gd),
// the Developer on the trailer, 2026-10-25: they read as "yellow nerf darts". A real shell is barely seen: a fast,
// faint streak, or nothing. So: a thread of pale light along the way it's going (the eye's / the camera's smear of a
// round doing hundreds of metres a second), brightest at its head, gone at its tail, soft across. Drawn on a unit
// PlaneMesh (x across, z along) in a MultiMesh: instance origin = the streak's middle, basis z = -(its direction x
// its length) (so the mesh's -z end is the head), turned to face the camera here. Thinner than px_floor pixels on
// screen it is widened to that, and dimmed as much (a far shell is a faint hair, never a slab).
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.78, 0.5);
uniform float width = 0.5;
uniform float px_floor = 1.2;
uniform float ref_h = 720.0;
uniform float fade0 = 2500.0;  // (m off: faint from here, gone by fade1; the orbital divers' pods are seen from as far as the sky is)
uniform float fade1 = 6000.0;
varying float va;
varying float vx;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 ax = MODEL_MATRIX[2].xyz;  // -(direction) x length
	float len = length(ax);
	va = 0.0;
	vx = 0.0;
	POSITION = vec4(2.0, 2.0, 2.0, 1.0);  // (a pooled instance put away, scaled to nothing: not drawn)
	if (len >= 0.05) {
		vec3 dir = -ax / len;
		vec3 p = o + ax * VERTEX.z;
		vec3 to_p = p - INV_VIEW_MATRIX[3].xyz;
		float d = max(length(to_p), 0.01);
		vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
		vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p + INV_VIEW_MATRIX[1].xyz, 1.0));
		float px_per_m = length(c1.xy / max(c1.w, 0.01) - c0.xy / max(c0.w, 0.01)) * ref_h * 0.5;
		float w = max(width, px_floor / max(px_per_m, 0.001));
		vec3 sd = cross(dir, to_p);
		vec3 side = length(sd) > 1e-4 * d ? normalize(sd) : normalize(cross(INV_VIEW_MATRIX[1].xyz, to_p));
		p += side * VERTEX.x * w;
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
		float head = 0.5 - VERTEX.z;  // 1 at the head, 0 at the tail
		va = head * head * clamp(width / w + 0.2, 0.2, 1.0) * (1.0 - smoothstep(fade0, fade1, d));
		vx = VERTEX.x * 2.0;
	}
}

void fragment() {
	ALBEDO = tint.rgb * tint.a * va * (1.0 - vx * vx);
}
