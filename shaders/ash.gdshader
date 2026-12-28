shader_type spatial;
// Battlefield air (scripts/weather.gd, SKY / WEATHER FX MEDIUM+ near the front: THE FRONT's band,
// Weather._front_k): fine ash drifting on the wind round the camera, a few faint embers. Like the
// rain: every flake's four corners share a home point in a BOX; the point drifts with the wind, sways,
// wraps round the camera, and the quad faces it. One draw, no per-frame script beyond the uniforms.
// (2026-10-13, the Developer: "big and blobby". Now thin, soft-edged flakes held to a few pixels at
// any distance (never a big sprite up close), fluttering as they tumble (the flake's width turns
// through its edge), kept off the lens, thinning out with distance before they're sub-pixel.)
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)

uniform vec3 box = vec3(140.0, 70.0, 140.0);
uniform vec3 drift = vec3(3.0, -0.6, 1.0);  // m/s: the wind, and a slow fall
uniform float amount = 0.0;  // 0..1 how thick the air is with it
uniform float drift_t = 0.0;  // the drift's clock (Weather: no TIME jump on a tier change)
uniform vec3 ash_col : source_color = vec3(0.3, 0.29, 0.28);
uniform vec3 ember_col = vec3(2.2, 0.8, 0.22);  // HDR, faint: the glow just catches them

varying float fade;
varying float ember;
varying vec2 q;

float h1(float n) {
	return fract(sin(n) * 43758.5453);
}

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float id = VERTEX.x * 0.731 + VERTEX.y * 1.37 + VERTEX.z * 0.193;
	float r = h1(id);
	ember = step(0.94, r);
	vec3 sw = vec3(sin(drift_t * (0.35 + 0.5 * r) + id), cos(drift_t * (0.5 + r * 0.4) + id * 1.3) * 0.5, cos(drift_t * (0.4 + 0.6 * r) + id * 2.1));
	vec3 p = VERTEX + drift * drift_t * (0.6 + 0.5 * r) + sw * 1.4 + vec3(0.0, ember * drift_t * 0.8, 0.0);  // (embers rise in the heat)
	p = mod(p - cam + box * 0.5, box) - box * 0.5 + cam;
	vec3 to_cam = normalize(cam - p);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam) + vec3(1e-4, 0.0, 0.0));
	vec3 up = cross(to_cam, side);
	float d = length(p - cam);
	// a flake: 4-10 cm, thin (a third as wide), tumbling: its width turning through its edge
	float tumble = drift_t * (0.8 + 1.6 * r) + id;
	float flut = 0.25 + 0.75 * abs(cos(drift_t * (1.3 + 2.0 * h1(id + 5.0)) + id * 3.0));
	vec2 c = UV * 2.0 - 1.0;
	vec2 sc = vec2(c.x, c.y * 0.33 * flut);
	vec2 rc = vec2(sc.x * cos(tumble) - sc.y * sin(tumble), sc.x * sin(tumble) + sc.y * cos(tumble));
	float s = mix(0.04, 0.1, h1(id + 3.0)) * (ember > 0.5 ? 0.5 : 1.0);
	// (held to ~5 px across at 1080p however near: never a blob over the view)
	float px = d * 0.0013;  // (~one pixel's size at d, 70 degrees)
	s = min(s, px * 2.6);
	// (and never under ~1.5 px: past that, fainter instead of smaller, so nothing sparkles)
	float under = s / max(px * 1.5, 1.0e-4);
	s = max(s, px * 1.5);
	VERTEX = p + (side * rc.x + up * rc.y) * s;
	fade = smoothstep(box.x * 0.5, box.x * 0.25, d) * smoothstep(2.0, 6.0, d) * min(under, 1.0);
	q = c;
}

void fragment() {
	// soft-edged thin flake (the quad's own shape is already the flake: soft ends, soft sides)
	float shape = (1.0 - smoothstep(0.4, 1.0, abs(q.x))) * (1.0 - smoothstep(0.3, 1.0, abs(q.y)));
	if (ember > 0.5) {
		float fl = 0.6 + 0.4 * sin(TIME * 7.0 + q.x * 3.0 + FRAGCOORD.x * 0.01);
		ALBEDO = ember_col * fl;
	} else {
		ALBEDO = ash_col * (1.0 - wx_ground.z);
	}
	ALPHA = shape * fade * amount * (ember > 0.5 ? 0.6 : 0.55);
}
