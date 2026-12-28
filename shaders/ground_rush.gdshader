shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// SPEED FX (scripts/ground_wash.gd): low and fast, the near ground rushing past: grass, leaves, dust
// and grit hanging in the first few metres over the ground, fixed in the world and wrapped in a box
// round whichever camera is drawing (as SpeedFx's air streaks), each one a short streak along the
// direction of travel. Draped on the terrain here (height.gdshaderinc), coloured by the land (the
// zone map: spray over water). All on the GPU: the CPU sets a few uniforms a frame.

#include "res://shaders/height.gdshaderinc"

uniform vec3 wind_dir = vec3(0.0, 0.0, -1.0);
uniform vec2 orig_mod = vec2(0.0);
uniform float box = 150.0;
uniform float len = 2.0;
uniform float alpha = 0.0;
uniform float band = 2.6;
uniform vec3 sun_tint : source_color = vec3(1.0);
varying float v_a;
varying vec3 v_col;

float h1(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float r = h1(seed);
	float r2 = h1(seed.zxy + 3.1);
	float r3 = h1(seed.yzx + 7.7);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float hb = box * 0.5;
	vec2 pxz = cam.xz - vec2(hb) + mod(seed.xz - cam.xz - orig_mod + vec2(hb), vec2(box));
	vec2 wxz = pxz + origin_xz;
	vec3 p = vec3(pxz.x, terrain_height(wxz) + 0.2 + r3 * r3 * band, pxz.y);
	vec3 rel = p - cam;
	float d = length(rel);
	float edge = max(abs(rel.x), abs(rel.z));
	float fade = smoothstep(3.0, 9.0, d) * (1.0 - smoothstep(hb * 0.55, hb * 0.95, edge));
	vec3 view = rel / max(d, 0.001);
	vec3 side = cross(wind_dir, view);
	if (length(side) < 0.02) side = cross(vec3(0.0, 1.0, 0.0), view);
	side = normalize(side);
	float w = max(0.1 + r2 * 0.16, d * 0.0028);  // (never under ~1.5 px: no sparkle)
	float l = len * (0.45 + r) + 0.25;
	vec3 wv = p + wind_dir * l * VERTEX.y + side * w * VERTEX.x;
	VERTEX = (VIEW_MATRIX * vec4(wv, 1.0)).xyz;
	v_a = fade * alpha * (0.45 + 0.55 * r);
	vec4 z = zone_on > 0.5 ? terrain_zone(wxz) : vec4(0.0);
	float water = smoothstep(0.35, 0.65, z.b);
	vec3 grass = mix(vec3(0.12, 0.17, 0.05), vec3(0.62, 0.6, 0.36), r2 * r2);  // dark leaves .. sunlit straw
	vec3 dirt = mix(vec3(0.2, 0.14, 0.09), vec3(0.62, 0.55, 0.42), r2 * r2);
	v_col = mix(mix(grass, dirt, clamp(z.g * 0.6 + r3 * 0.35, 0.0, 1.0)), vec3(0.85, 0.9, 0.94), water) * sun_tint;
}

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	ALBEDO = v_col;
	ALPHA = clamp(v_a * (1.0 - q.y * q.y) * (1.0 - q.x * q.x), 0.0, 1.0);
}
