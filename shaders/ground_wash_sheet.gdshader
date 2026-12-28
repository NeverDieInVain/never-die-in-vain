shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// GROUND WASH (scripts/ground_wash.gd): one sheet laid on the ground under each TSF (one MultiMesh
// instance a machine, one draw for them all), draped over the terrain here in the vertex shader
// (the same height function as the ground: shaders/height.gdshaderinc). It carries:
//   contact  a soft dark smudge right under the machine: the ambient occlusion of 50 tonnes of
//            metal standing (or hovering) over the ground, fading with the height
//   wash     the jump units' downwash flattening and scouring the ground: streaks of dust racing
//            outward from under the machine (hovering), or back along the flight line in a long
//            wake (NOE), a blasted patch in the middle; on water, spray and rings of ripples
//   glow     the plumes' warm light on the ground under them, very low down
// Instance: the basis' x / z columns the sheet's right and back (scaled to its radius, m), the
// origin under the machine (render space, its y ignored); INSTANCE_CUSTOM x contact, y wash,
// z glow, w stretch (0 hovering .. 1 flat out: the wake).

#include "res://shaders/height.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // assets/tsf/armour_noise.png: R mottle, G streaks
uniform float now = 0.0;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark; 0 by day)
global uniform sampler2D beach_paint;  // (THE BEACH PAINT: R sand)
uniform vec3 sun_tint : source_color = vec3(1.0);

varying vec2 v_m;  // metres from the machine: x right, y back
varying vec2 v_world;
varying vec4 v_k;
varying float v_rad;

void vertex() {
	vec2 lp = VERTEX.xz;  // -1..1 (the PlaneMesh is 2 m), +y back
	float st = INSTANCE_CUSTOM.w;
	lp.y *= lp.y > 0.0 ? 1.0 + st * 2.4 : 1.0 - st * 0.45;  // the wake: drawn out behind, pulled in ahead
	vec3 wp = (MODEL_MATRIX * vec4(lp.x, 0.0, lp.y, 1.0)).xyz;
	v_world = wp.xz + origin_xz;
	wp.y = terrain_height(v_world) + 0.12;
	float rad = length(MODEL_MATRIX[0].xyz);
	v_m = vec2(lp.x, lp.y) * rad;
	v_rad = rad;
	v_k = INSTANCE_CUSTOM;
	vec4 vv = VIEW_MATRIX * vec4(wp, 1.0);
	// Pulled toward the camera a little (more far off, where the ground's own grid is coarser), so the
	// ground's triangles never cut through it: a decal's depth bias.
	float d = length(vv.xyz);
	vv.xyz -= vv.xyz / max(d, 0.001) * min(0.5 + d * 0.006, d * 0.5);
	VERTEX = vv.xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

// The noise tile read along a polar coordinate without the seam's mip jump (textureGrad from the
// continuous derivatives).
float polar_noise(vec2 uv, vec2 dx, vec2 dy, int ch) {
	vec4 n = textureGrad(noise_tex, uv, dx, dy);
	return ch == 0 ? n.r : n.g;
}

void fragment() {
	float contact = v_k.x;
	float wash = v_k.y;
	float glow = v_k.z;
	float st = v_k.w;
	vec2 m = v_m;
	float r = length(m);
	// Contact shadow: a TSF's footprint (longer than wide), dark in the middle, soft at the edge.
	float cs = 1.0 - smoothstep(0.0, 7.5, length(m * vec2(1.25, 0.85)));
	float a_dark = contact * cs * cs * 0.75;
	// The land under it (the zone map): water, farmland (earth), else grass.
	vec4 z = zone_on > 0.5 ? terrain_zone(v_world) : vec4(0.0);
	float water = smoothstep(0.35, 0.65, z.b);
	float farm = clamp(z.g * 0.75, 0.0, 1.0);
	vec3 dust = mix(vec3(0.72, 0.68, 0.56), vec3(0.62, 0.5, 0.37), farm);
	dust = mix(dust, vec3(0.88, 0.81, 0.64), textureLod(beach_paint, (v_world + 16000.0) / 32000.0, 0.0).r);  // (sand: the beach's own)
	// The wash: streaks racing outward (polar), or back along the flight line (the wake).
	float rr = max(r, 0.001);
	vec2 drr = vec2(dFdx(r), dFdy(r));
	vec2 dang = vec2(m.y * dFdx(m.x) - m.x * dFdx(m.y), m.y * dFdy(m.x) - m.x * dFdy(m.y)) / (rr * rr * 6.2832);
	float ang = atan(m.x, m.y) / 6.2832;
	float t = now;
	vec2 uv1 = vec2(ang * 7.0, r / 26.0 - t * 0.85);
	vec2 uv2 = vec2(ang * 13.0 + 0.37, r / 11.0 - t * 1.7);
	float n1 = polar_noise(uv1, vec2(dang.x * 7.0, drr.x / 26.0), vec2(dang.y * 7.0, drr.y / 26.0), 1);
	float n2 = polar_noise(uv2, vec2(dang.x * 13.0, drr.x / 11.0), vec2(dang.y * 13.0, drr.y / 11.0), 0);
	float radial = n1 * 0.65 + n2 * 0.55;
	vec2 wv = vec2(m.x / 10.0, m.y / 46.0 - t * (1.6 + st * 2.4));
	float wake = texture(noise_tex, wv).g * 0.7 + texture(noise_tex, wv * vec2(2.3, 1.7) + 0.5).r * 0.5;
	float pat = mix(radial, wake, st);
	float reach = v_rad;
	float ring = smoothstep(3.0, 11.0, r) * (1.0 - smoothstep(reach * 0.35, reach * 0.95, r));  // (from a few metres out: the streaks don't converge into spokes)
	ring = mix(ring, (1.0 - smoothstep(reach * 0.2, reach * 0.9, abs(m.x) * 2.2)) * smoothstep(-8.0, 6.0, m.y) * (1.0 - smoothstep(reach * 0.5, reach * 2.2, m.y)), st);
	float a_dust = wash * ring * smoothstep(0.3, 0.95, pat) * 0.8;
	// The blasted patch under the units: flattened, darker ground (wet sheen on water).
	float blast = wash * (1.0 - smoothstep(1.5, 10.0, r)) * (1.0 - st) * 0.3;
	a_dark = a_dark + blast * (1.0 - a_dark);
	// Water: rings of ripples running out and a whiter spray.
	float rip = 0.5 + 0.5 * sin(r * 1.25 - t * 9.0 + pat * 2.0);
	float a_spray = water * wash * ring * (0.18 + 0.42 * rip * smoothstep(0.3, 0.9, pat));
	a_dust = mix(a_dust, a_spray, water);
	vec3 c_dust = mix(dust, vec3(0.88, 0.92, 0.95), water) * sun_tint;
	// Composite: dust over the dark smudge, then the plumes' glow over that.
	float a = a_dust + a_dark * (1.0 - a_dust);
	vec3 c = (c_dust * a_dust + vec3(0.04, 0.045, 0.05) * a_dark * (1.0 - a_dust)) / max(a, 1e-4);
	float g = glow * pow(1.0 - smoothstep(0.0, 11.0, length(m - vec2(0.0, 2.0))), 2.0);
	vec3 hot = vec3(1.6, 0.95, 0.6);
	c = mix(c, hot, clamp(g / max(a + g, 1e-4), 0.0, 1.0));
	a = a + g * 0.45 * (1.0 - a);
	ALBEDO = c * (1.0 - wx_ground.z);
	ALPHA = clamp(a, 0.0, 1.0);
}
