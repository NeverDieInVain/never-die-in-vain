shader_type spatial;
// PAINTED mission style: the distant mountains (scripts/mission_style.gd). Three ridgelines of a
// low-poly ring that stays centred on the camera (no parallax: they're tens of km off), hazed
// into the fog's colour by distance and toward their feet, banded with an ordered dither like
// the lounge's pixel art, and a flat hazy apron under them so a high view never sees the edge of
// the drawn ground. Unshaded, no fog of its own (it is the haze), no shadows, one draw.
//   VERTEX.xz: the direction times the ridge's share of the radius; VERTEX.y: height as a share
//   of the radius (< 0: the skirt down out of sight); UV.x the ridge (0 near .. 2 far, 3 apron);
//   UV.y 0 at the foot .. 1 at the crest; COLOR.r the face's light (sun side lighter).
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform, depth_draw_opaque;

global uniform vec4 zone_barren;  // (THE HIVE: the ridges past the levelled ground are stripped too: rock, not forest)
uniform float radius = 20000.0;
uniform float base_y = 0.0;
uniform vec3 haze_col : source_color = vec3(0.64, 0.67, 0.7);
uniform vec3 near_col : source_color = vec3(0.22, 0.31, 0.25);  // forested ridges
uniform vec3 far_col : source_color = vec3(0.38, 0.42, 0.6);  // blue with distance
uniform vec3 light_tint = vec3(1.0);
uniform float haze_k = 1.0;  // the weather's extra haze (fog, rain)
uniform float fog_density = 0.00007;  // (the environment's: the ridges are at least as hazy as the ground that far off)

varying float v_layer;
varying float v_up;
varying float v_lit;

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 rp = vec3(cam.x + VERTEX.x * radius, base_y + VERTEX.y * radius, cam.z + VERTEX.z * radius);
	if (VERTEX.y < 0.0) {
		rp.y = base_y - 4000.0;
	}
	VERTEX = (VIEW_MATRIX * vec4(rp, 1.0)).xyz;
	if (zone_barren.x > 0.5) {
		// THE HIVE: the ridges drawn at the far plane's depth, behind everything: the monument (15-22 km off from
		// the map's edges and corners) stands in front of them, not hidden behind a ring 12-20 km out.
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
		POSITION.z = POSITION.w * 1.0e-8;  // (reversed Z: 0 is the far plane)
	}
	v_layer = UV.x;
	v_up = UV.y;
	v_lit = COLOR.r;
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int b[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(b[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	// The haze: more on the far ridges and down at their feet (the valleys between hold the air).
	float far = clamp(v_layer / 2.0, 0.0, 1.0);
	float hz = mix(0.2, 0.5, far) + 0.3 * (1.0 - v_up) * (1.0 - 0.3 * far);
	float dist = radius * mix(0.8, 1.0, far);
	hz = max(hz, 0.62 * (1.0 - exp(-fog_density * dist)));
	if (v_layer > 2.5) hz = 0.86;  // the apron: barely there
	hz = 1.0 - (1.0 - clamp(hz, 0.0, 1.0)) / haze_k;
	vec3 body = mix(zone_barren.x > 0.5 && zone_barren.x < 1.5 ? vec3(0.36, 0.33, 0.30) : near_col, far_col, far)  /* (THE DUSTBOWL, 2: its own near colour) */ * mix(0.82, 1.12, v_lit);
	// Bands: the haze stepped through a few shades with an ordered dither (the lounge's pixel art).
	float steps = 10.0;
	float f = fract(hz * steps);  // (flat bands; only a narrow seam between two is dithered)
	float q = (floor(hz * steps) + step(bayer4(FRAGCOORD.xy), clamp((f - 0.4) / 0.2, 0.0, 1.0))) / steps;
	vec3 col = mix(body * light_tint, haze_col, clamp(q, 0.0, 1.0));
	ALBEDO = clamp(col, vec3(0.0), vec3(1.5));  // (an MSAA edge pixel: no NaN for the glow, as terrain.gdshader)
}
