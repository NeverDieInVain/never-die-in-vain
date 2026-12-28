// THE BASE'S ROOM VEIL (the Developer 2026-10-29: "rooms not visible to the player fade to black, and when they walk
// into a room, that room is what is visible with nothing else"): a full-screen pass over the connected base that turns
// every pixel black unless the floor plan point under it (from the depth) lies in a lit room, or in the glimpse round
// an open door. ChibiLobby feeds the rooms' rects and how lit each is (fading as she walks between them); rooms fully
// dark are hidden outright there, so they cost nothing.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 rects[32];   // (32: the base has 20 rooms; at 16 the last four bedrooms stayed black) x, z, x2, z2 (world metres, the wall lines grown a little so the walls count)
uniform float lit[32];    // 0 dark .. 1 lit
uniform int count = 0;
uniform vec4 spots[32];   // an open door's glimpse: x, z, radius, brightness
uniform int spot_count = 0;
uniform float feather = 0.12;
// an open door from her room (2026-11-03, the Developer: "only the silhouette through the open door"): the room beyond
// lit only where the camera's line through the point passes through the doorway (the camera's orthographic: one line)
uniform vec4 holes[16];   // centre x, z, the wall along z (1) or x (0), the opening's half width
uniform vec4 holes_b[16]; // the opening's height, how lit, the room beyond's index in rects
uniform int hole_count = 0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float b = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 r = rects[i];
		vec2 out_by = max(vec2(r.x - w.x, r.y - w.z), vec2(w.x - r.z, w.z - r.w));
		float o = max(max(out_by.x, out_by.y), 0.0);
		b = max(b, lit[i] * (1.0 - smoothstep(0.0, feather, o)));
	}
	for (int i = 0; i < spot_count; i++) {
		vec4 s = spots[i];
		float t = 1.0 - smoothstep(s.z * 0.35, s.z, length(w.xz - s.xy));
		b = max(b, s.w * t);
	}
	vec3 fwd = -normalize(INV_VIEW_MATRIX[2].xyz);
	for (int i = 0; i < hole_count; i++) {
		vec4 h = holes[i];
		vec4 hb = holes_b[i];
		vec4 r = rects[int(hb.z)];
		if (w.x < r.x || w.x > r.z || w.z < r.y || w.z > r.w) {
			continue;
		}
		float t = h.z > 0.5 ? (h.x - w.x) / fwd.x : (h.y - w.z) / fwd.z;
		vec3 p = w + fwd * t;
		float lat = abs(h.z > 0.5 ? p.z - h.y : p.x - h.x);
		float m = (1.0 - smoothstep(h.w - 0.06, h.w, lat)) * (1.0 - smoothstep(hb.x - 0.06, hb.x, p.y)) * step(-0.05, p.y);
		b = max(b, hb.y * m);
	}
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - b;
}
