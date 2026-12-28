shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

// The waypoint holograms (scripts/waypoint_marker.gd): additive, unshaded, a scanline flicker.
// One shader, three meshes (the node is placed at the marker's centre, identity basis, under the
// world root, so MODEL_MATRIX's origin is the centre in render space):
//   mode 0  WALL:   a ring band (unit radius, y 0..1): radius `r`, `wall_h` tall, each vertex
//                   stood on the ground (the terrain's own height function) or flat at the centre.
//   mode 1  PAD:    a flat square (-1..1): a landing reticle of radius `r` drawn in the fragment.
//   mode 2  COLUMN: chevrons and a beam (x across, y up, in metres), turned to face the camera
//                   about the vertical and scaled up with distance so a far spot still reads.
// `appear` 0..1: the designation (the column drops in from above, the rings open out).

#include "res://shaders/height.gdshaderinc"

uniform int mode = 0;
uniform vec4 col : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform float r = 10.0;
uniform float wall_h = 6.0;
uniform bool conform = true;
uniform float strength = 1.0;
uniform float appear = 1.0;
uniform float pulse = 0.0;  // 0..1: on the spot / in position, a slow throb

varying float v_fade;
varying vec2 v_uv;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	v_uv = UV;
	v_fade = 1.0;
	float open = smoothstep(0.0, 1.0, appear);
	if (mode == 0) {
		float rr = r * mix(0.25, 1.0, open);
		vec2 xz = VERTEX.xz * rr;
		float base = 0.0;
		if (conform) {
			base = terrain_height(c.xz + xz + origin_xz) - c.y - 0.6;
		}
		VERTEX = vec3(xz.x, base + VERTEX.y * wall_h, xz.y);
	} else if (mode == 1) {
		VERTEX = vec3(VERTEX.x * r * mix(0.3, 1.0, open), 0.0, VERTEX.z * r * mix(0.3, 1.0, open));
	} else {
		vec2 to = cam.xz - c.xz;
		float d = length(to);
		vec2 dir = d > 0.01 ? to / d : vec2(0.0, 1.0);
		vec3 right = vec3(-dir.y, 0.0, dir.x);
		float s = clamp(d / 160.0, 1.0, 18.0);
		float drop = (1.0 - open) * 160.0;
		VERTEX = right * VERTEX.x * s + vec3(0.0, (VERTEX.y + drop) * s, 0.0);
		// Right over it (the cockpit sensor on the spot): the column gets out of the way.
		v_fade = smoothstep(14.0, 34.0, d) * open;
	}
}

void fragment() {
	float a = 0.0;
	float t = TIME;
	if (mode == 0) {
		// The band: brightest at the foot, fading up; vertical ribs crawling round it.
		float up = v_uv.y;
		float rib = smoothstep(0.82, 1.0, fract(v_uv.x * 96.0 - t * 0.6));
		a = (1.0 - up) * (1.0 - up) * 0.55 + rib * (1.0 - up) * 0.35;
		a += smoothstep(0.08, 0.0, up) * 0.5;  // the ground line
	} else if (mode == 1) {
		vec2 q = v_uv * 2.0 - 1.0;
		float d = length(q) * r;  // metres from the centre
		float px = max(fwidth(d), 0.05);
		float ring = 1.0 - smoothstep(0.35, 0.35 + px * 1.5, abs(d - r * 0.92));
		float ang = atan(q.y, q.x);
		float dash = step(0.5, fract(ang / 6.2831853 * 16.0 + t * 0.15));
		float inner = (1.0 - smoothstep(0.25, 0.25 + px * 1.5, abs(d - r * 0.55))) * dash;
		// Cross ticks, in from the ring.
		vec2 aq = abs(q) * r;
		float tick = 0.0;
		tick += (1.0 - smoothstep(0.3, 0.3 + px * 1.5, aq.x)) * step(r * 0.15, aq.y) * step(aq.y, r * 0.4);
		tick += (1.0 - smoothstep(0.3, 0.3 + px * 1.5, aq.y)) * step(r * 0.15, aq.x) * step(aq.x, r * 0.4);
		float dot_c = 1.0 - smoothstep(0.6, 0.6 + px * 1.5, d);
		float fill = (1.0 - smoothstep(r * 0.85, r * 0.95, d)) * 0.08;
		a = max(max(ring, inner * 0.8), max(min(tick, 1.0), dot_c)) + fill;
		a *= step(d, r);
	} else {
		// UV.x: 0 beam, 1 chevron; UV.y: the chevron's height up the column (0..1).
		if (v_uv.x < 0.5) {
			a = 0.25 * (1.0 - v_uv.y * 0.7);
		} else {
			// A wave running down the stack: each chevron lights in turn, top to bottom.
			float w = fract(v_uv.y * 1.0 + t * 0.9);
			a = 0.35 + 0.65 * smoothstep(0.6, 1.0, w);
		}
		a *= v_fade;
	}
	// The hologram: chunky scanlines in screen space, a little flicker, the throb.
	float scan = 0.7 + 0.3 * step(0.5, fract(FRAGCOORD.y * 0.25 + t * 2.0));
	float flick = 0.9 + 0.1 * sin(t * 41.0) * sin(t * 17.0 + 1.3);
	float throb = 1.0 + pulse * 0.6 * (0.5 + 0.5 * sin(t * 7.0));
	ALBEDO = col.rgb * a * scan * flick * throb * strength;
	ALPHA = 1.0;
}
