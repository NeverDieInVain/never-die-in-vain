shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

// The laser ceiling hologram (scripts/ceiling_holo.gd): a red sheet over a local patch round the
// player at the height where the mech's top would be seen. The waypoint holograms' style
// (shaders/hologram.gdshader): additive, unshaded, chunky scanlines and a flicker; both sides
// drawn (from under it you see it overhead, breached you look down through it).
// The mesh is a flat grid (x, z metres from the patch corner, the node sits at that corner under
// the world root); the heights come from `hmap`, one texel per ceiling sample: R the height
// (absolute world y), G how sure it is (1 sampled, ~0.5 a provisional guess, 0 no ceiling there).

uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float samples = 11.0;     // texels per side
uniform vec4 col : source_color = vec4(1.0, 0.13, 0.08, 1.0);
uniform float fade = 0.0;          // 0..1 the whole sheet (warning up / gone)
uniform float breach = 0.0;        // 0..1 the player is above it: the pulsing glow
uniform vec3 head = vec3(0.0);     // the player's top, absolute world position
uniform float radius = 430.0;      // m: the round patch's edge (fades out before it)
uniform float anchor = 0.0;        // m added at the player (fading over anchor_r): the HUD's exact ceiling
uniform float anchor_r = 250.0;
uniform float lift = 0.0;          // m added everywhere: the sky opening (the last Laser-class dead, CeilingHolo.open_sky)
// Seen from outside the machine (third person: CeilingHolo.clear_k 0 cockpit .. 1): a clear hole round the TSF, the sheet
// fading in from clear_in to clear_out m off its top, the near glow gone (the Developer 2026-11-19: "a bit offensive for
// third person view players, it needs removing close to the TSF").
uniform float clear_k = 0.0;
uniform float clear_in = 45.0;
uniform float clear_out = 140.0;

global uniform vec2 origin_xz;

varying vec3 v_abs;     // absolute world position of the sheet here
varying float v_conf;
varying float v_cam;    // distance to the camera

void vertex() {
	vec2 st = (UV * (samples - 1.0) + 0.5) / samples;
	vec2 hc = textureLod(hmap, st, 0.0).rg;
	v_conf = hc.y;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;  // render space (flat for now)
	vec2 abs_xz = world.xz + origin_xz;
	// The coarse samples, pinned to the HUD's exact figure round the player.
	float h = hc.x + anchor * exp(-length(abs_xz - head.xz) / anchor_r) + lift;
	VERTEX.y = h;
	world.y += h;
	v_abs = vec3(abs_xz.x, world.y, abs_xz.y);
	v_cam = distance(world, INV_VIEW_MATRIX[3].xyz);
}

// Distance to the nearest edge of a hex cell (pointy-top hexes, `s` metres across the flats).
float hex_edge(vec2 p, float s) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 q = p / s;
	vec2 a = mod(q, r) - h;
	vec2 b = mod(q - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 ag = abs(g);
	float d = max(dot(ag, normalize(vec2(1.0, 1.7320508))), ag.x);
	return (0.5 - d) * s;  // metres to the cell's edge
}

void fragment() {
	float t = TIME;
	float conf = clamp(v_conf, 0.0, 1.0);
	if (conf < 0.02) {
		discard;
	}
	float d_xz = length(v_abs.xz - head.xz);
	float edge = 1.0 - smoothstep(radius * 0.55, radius, d_xz);
	// The hex lattice: thin lines, faded out where they'd shimmer (smaller than a pixel or two).
	float he = hex_edge(v_abs.xz, 22.0);
	float px = max(fwidth(he), 0.02);
	float hexl = (1.0 - smoothstep(0.35, 0.35 + px * 1.5, he)) * (1.0 - smoothstep(0.6, 2.0, px));
	// Height contours every 10 m: the shape of the ceiling.
	float hy = v_abs.y / 10.0;
	float hpx = max(fwidth(hy), 0.001);
	float topo = 1.0 - smoothstep(0.0, hpx * 1.5, min(fract(hy), 1.0 - fract(hy)));
	// Where the sheet is at the player's own height: the line you'd cross flying level from here.
	float gap = v_abs.y - head.y;
	float gpx = max(fwidth(gap), 0.05);
	float level_line = 1.0 - smoothstep(0.6, 0.6 + gpx * 2.0, abs(gap));
	// Brighter where it's closest to the player.
	float near = exp(-distance(v_abs, head) / 140.0);
	near *= 1.0 - clear_k;
	float a = 0.035 + hexl * 0.32 + topo * 0.22 * (1.0 - near * 0.5) + near * 0.28 + level_line * 0.9;
	// Breached: the sheet pulses (a ring rippling out from under the machine, and a throb).
	float ripple = smoothstep(0.75, 1.0, fract(d_xz / 90.0 - t * 1.4)) * (1.0 - smoothstep(60.0, radius, d_xz));
	float throb = 1.0 + breach * (0.55 * (0.5 + 0.5 * sin(t * 8.0)) + ripple * 0.9);
	a *= throb;
	a += breach * 0.06;
	// The hologram: chunky scanlines in screen space, a little flicker.
	float scan = 0.7 + 0.3 * step(0.5, fract(FRAGCOORD.y * 0.25 + t * 2.0));
	float flick = 0.9 + 0.1 * sin(t * 41.0) * sin(t * 17.0 + 1.3);
	// Right up against the camera it would fill the canopy: it thins out there.
	float cam = smoothstep(6.0, 45.0, v_cam);
	float clear = mix(1.0, smoothstep(clear_in, clear_out, distance(v_abs, head)), clear_k);
	ALBEDO = col.rgb * a * scan * flick * edge * mix(0.45, 1.0, conf) * cam * clear * fade;
	ALPHA = 1.0;
}
