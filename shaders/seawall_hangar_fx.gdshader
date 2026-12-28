// THE SEAWALL's BOX HANGAR: its additive effects, one shader (scripts/seawall_hangar.gd), by `kind`:
//   0 THE SHAFT: the day through the mouth as slanted sheets of lit haze, one under another (cheap geometry, not volumetric
//     fog): each fades at its edges and toward the back, where it's seen edge on, and close to the camera; dust drifts in it.
//   1 A BEACON: a warning lamp's two turning beams (crossed quads swung round the lamp's own post in the vertex shader,
//     each lamp its own phase, its MultiMesh custom data; COLOR.r 1 a beam, 0 the head) and its glowing head. Shown through the alarm, the clearance and the shot.
//   2 A LAMP'S HALO: a soft glow card under a strip light.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/seawall_hangar.gdshaderinc"

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.9);
uniform float strength = 0.1;
instance uniform float phase = 0.0;

varying vec3 lp;
varying vec3 vn;
varying vec3 vv;
varying float vk;

void vertex() {
	vk = 1.0;
	if (kind == 1) {
		float a = TIME * 5.2 + phase + INSTANCE_CUSTOM.r;  // (the MultiMesh's lamp's phase: SeawallHangar.beacon_spots, as hg_beacons)
		vec3 r = VERTEX;
		VERTEX = vec3(r.x * cos(a) + r.z * sin(a), r.y, -r.x * sin(a) + r.z * cos(a));
		vec3 rn = NORMAL;
		NORMAL = vec3(rn.x * cos(a) + rn.z * sin(a), rn.y, -rn.x * sin(a) + rn.z * cos(a));
		vk = COLOR.r;  // (1: a beam, 0: the head)
	}
	lp = VERTEX;
	vn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vv = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = strength;
	if (kind == 0) {
		float edge_on = smoothstep(0.02, 0.35, abs(dot(normalize(vn), normalize(-vv))));
		float back = smoothstep(HG_SHAFT + 4.0, 18.0, lp.z) * smoothstep(-12.0, -2.0, lp.z);
		float side = smoothstep(61.0, 50.0, abs(lp.x));
		float dust = 0.55 + 0.45 * hg_fbm(vec2(lp.x / 9.0 + TIME * 0.05, lp.z / 14.0 - TIME * 0.11));
		float streak = 0.75 + 0.25 * hg_noise(vec2(lp.x / 3.3, 1.7));
		float dist = length(vv);
		float near = smoothstep(6.0, 40.0, dist) * smoothstep(330.0, 170.0, dist);  // (not from right inside it; not from outside the mountain)
		a *= edge_on * back * side * dust * streak * near;
	} else if (kind == 1) {
		float along = UV.x;  // (0 at the lamp, 1 at the beam's end)
		float across = 1.0 - abs(UV.y * 2.0 - 1.0);
		a *= mix(1.6, (1.0 - along) * (1.0 - along) * across * across, vk);
		a *= smoothstep(0.04, 0.3, abs(dot(normalize(vn), normalize(-vv))));  // (a sheet seen edge on: gone, not a hard line)
	} else {
		vec2 q = UV * 2.0 - 1.0;
		a *= pow(max(1.0 - dot(q, q), 0.0), 2.0);
	}
	ALBEDO = tint * a;
	ALPHA = 1.0;
}
