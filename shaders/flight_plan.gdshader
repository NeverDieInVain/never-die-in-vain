shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled, world_vertex_coords;

// The flight plan's route ribbon (scripts/flight_plan.gd): the waypoint holograms' look
// (shaders/hologram.gdshader: additive, unshaded, chunky scanlines, a flicker), green.
// The mesh is the route's centre line, two vertices per sample: NORMAL the way along, UV.x metres
// along the plan, UV.y the side (-1 / 1). The vertex shader spreads each pair across the line of
// sight (a ribbon always turned to the camera, wider far off so it stays a few pixels), the
// fragment draws chevrons scrolling slowly along the way (faded out where they'd alias: far off
// only the thin line is left), shows only from where you are (`prog`) to `ahead` m on, and thins
// out right by the camera so it never fills the canopy.

uniform vec4 col : source_color = vec4(0.35, 1.0, 0.55, 1.0);
uniform float prog = 0.0;     // m along the plan the pilot has come
uniform float ahead = 2800.0; // m of it shown
uniform float fade = 1.0;     // a new plan fades in
uniform float strength = 1.0;

varying float v_s;
varying float v_side;
varying float v_cam;

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 tg = normalize(NORMAL);
	vec3 to = cam - VERTEX;
	float d = max(length(to), 0.01);
	vec3 side = cross(tg, to / d);
	float sl = length(side);
	side = sl > 0.05 ? side / sl : vec3(-tg.z, 0.0, tg.x);
	float hw = clamp(d * 0.006, 1.2, 18.0);  // (~2 px of the 480-line world view either side)
	VERTEX += side * UV.y * hw;
	v_s = UV.x;
	v_side = UV.y;
	v_cam = d;
}

void fragment() {
	float t = TIME;
	float rel = v_s - prog;
	// The stretch shown: from just behind you to `ahead` m on (the current leg, the next one or two).
	float win = smoothstep(-20.0, 60.0, rel) * (1.0 - smoothstep(ahead * 0.6, ahead, rel));
	float nearf = smoothstep(40.0, 200.0, v_cam);
	float farf = 1.0 - smoothstep(ahead * 0.9, ahead * 1.25, v_cam);
	float ay = abs(v_side);
	// Chevrons pointing the way (the tip, the centre, ahead of the arms), crawling on ~10 m/s.
	float ph = (v_s + ay * 7.0) / 22.0 - t * 0.45;
	float f = fract(ph);
	float fw = fwidth(ph);
	float chev = (smoothstep(0.0, 0.07, f) - smoothstep(0.26, 0.34, f)) * (1.0 - smoothstep(0.2, 0.55, fw));
	float edge = smoothstep(0.72, 0.95, ay) * 0.3;
	float core = (1.0 - smoothstep(0.0, 0.4, ay)) * 0.3;
	float a = max(chev * 0.8, edge) + core + 0.04;
	float scan = 0.7 + 0.3 * step(0.5, fract(FRAGCOORD.y * 0.25 + t * 2.0));
	float flick = 0.9 + 0.1 * sin(t * 41.0) * sin(t * 17.0 + 1.3);
	ALBEDO = col.rgb * a * win * nearf * farf * scan * flick * strength * fade;
	ALPHA = 1.0;
}
