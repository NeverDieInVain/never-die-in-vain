shader_type spatial;
render_mode cull_disabled, vertex_lighting, specular_disabled;
// Allied vehicles and crew (scripts/allies.gd): MultiMesh instances, flat vertex colours, PS1
// vertex lighting. INSTANCE_CUSTOM.r = how burnt out it is (0 intact .. 1 a blackened wreck);
// INSTANCE_CUSTOM.g = an ember glow low down while it's still burning; INSTANCE_CUSTOM.b = its
// number (0..1: which of the decal atlas's 8 stencil numbers its number faces show).

// Surface detail (scripts/prop_detail.gd's tiles, tools/bake_prop_detail.py): painted-steel seams,
// rivets, grime runs, chips and scuffs projected per face in the vehicle's own space (one sample
// on the dominant axis), plus road dust on the lowest metre; it fades out by detail_far. The crew
// figures get a finer cloth tile (a copy of the material: allies.gd).
// The decal atlas (scripts/ally_meshes.gd atlas(), tools/blender/army_vehicles_tex.py): albedo =
// mix(paint, decal, its alpha). Plain faces sit on its clear corner, meshes without UVs (the crew)
// on texel 0, 0 (clear), and a material that sets none gets the transparent default. Faces whose
// UV2.x is 1 are the numbers, shifted to the vehicle's own.

uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D atlas_tex : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
// The camouflage paint (2026-11-20, tools/make_vehicle_camo.py from GPT's JGSDF tile): on faces whose UV2.y is 1 (the
// OLIVE paint, tools/blender/army_vehicles.py), projected like the detail (dominant axis, the part's own space),
// camo_tile metres a tile, each vehicle shifted by its instance so a platoon isn't one pattern. The vertex colour
// there is OLIVE times the baked light, so its ratio to OLIVE_LIN carries that light onto the camouflage.
uniform sampler2D camo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool camo_on = false;
uniform float camo_tile = 6.0;
const float OLIVE_LIN = 0.1065;  // (OLIVE's green, 0.36 sRGB, linear)
uniform float tile = 2.2;
uniform float mean = 0.760;
uniform float detail_far = 380.0;
uniform float dust = 1.0;
uniform float amount = 0.7;
// The vehicle crews v2 (tools/blender/vehicle_crew_v2.py; their own copy of the material, allies.gd): no decal atlas;
// infantry v2's texture (assets/allies/infantry_tex.png) a multiplier on the colour (0.5 = none) carrying the
// Type 2 camouflage and the painted face, and a third of the figures in the plain olive drab copy of the cloth rows.
uniform bool cloth = false;
uniform sampler2D cloth_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
const float OD_SHIFT = 96.0 / 256.0;  // (infantry_v2.py: the plain olive drab copy of rows 0-96)

varying vec3 vcol;
varying float glow;
varying vec3 opos;
varying vec3 onrm;
varying float near_k;
varying float burnt_v;
varying float camo_k;
varying vec2 camo_off;
varying float light_k;

void vertex() {
	float burnt = INSTANCE_CUSTOM.r;
	vec3 soot = vec3(0.075, 0.07, 0.065) + COLOR.rgb * 0.12;
	vcol = mix(COLOR.rgb, soot, burnt);
	burnt_v = burnt;
	camo_k = (camo_on && UV2.y > 0.5) ? 1.0 : 0.0;
	light_k = COLOR.g / OLIVE_LIN;
	camo_off = vec2(fract(sin(float(INSTANCE_ID) * 78.233) * 43758.5453), fract(sin(float(INSTANCE_ID) * 39.425) * 24634.6345));
	if (cloth && UV.y < OD_SHIFT && fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) < 0.33) {
		UV.y += OD_SHIFT;
	}
	if (UV2.x > 0.5) {
		UV.x += floor(clamp(INSTANCE_CUSTOM.b, 0.0, 0.999) * 8.0) * 0.125;  // (its own number's cell)
	}
	glow = INSTANCE_CUSTOM.g * clamp(1.0 - VERTEX.y * 0.8, 0.0, 1.0) * (0.6 + 0.4 * sin(TIME * 9.0 + VERTEX.x * 3.0));
	opos = VERTEX;
	onrm = NORMAL;
	near_k = clamp(2.0 - 2.0 * length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) / detail_far, 0.0, 1.0);
}

void fragment() {
	vec3 col;
	if (cloth) {
		col = vcol * mix(texture(cloth_tex, UV).rgb * 2.0, vec3(1.0), burnt_v);
	} else {
		vec3 paint = vcol;
		if (camo_k > 0.5) {
			vec3 cn = abs(onrm);
			vec2 cp;
			if (cn.y > cn.x && cn.y > cn.z) {
				cp = opos.xz;
			} else if (cn.x > cn.z) {
				cp = vec2(onrm.x > 0.0 ? -opos.z : opos.z, -opos.y);
			} else {
				cp = vec2(onrm.z > 0.0 ? opos.x : -opos.x, -opos.y);
			}
			vec3 soot = vec3(0.075, 0.07, 0.065);
			paint = mix(texture(camo_tex, cp / camo_tile + camo_off).rgb * light_k, soot, burnt_v);
		}
		vec4 dc = texture(atlas_tex, UV);
		col = mix(paint, dc.rgb * (1.0 - 0.85 * burnt_v), dc.a);
	}
	if (near_k > 0.0) {
		vec3 an = abs(onrm);
		vec2 p;
		if (an.y > an.x && an.y > an.z) {
			p = opos.xz;
		} else if (an.x > an.z) {
			p = vec2(onrm.x > 0.0 ? -opos.z : opos.z, -opos.y);
		} else {
			p = vec2(onrm.z > 0.0 ? opos.x : -opos.x, -opos.y);
		}
		float m = texture(detail_tex, p / tile).r / mean;
		m *= 0.88 + 0.24 * texture(noise_tex, p / (tile * 7.0) + vec2(0.21, 0.63)).r;
		m *= mix(0.7, 1.0, smoothstep(0.0, 1.1, opos.y) * dust + (1.0 - dust));  // road dust low down
		col *= mix(1.0, m, near_k * amount);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	EMISSION = vec3(0.8, 0.22, 0.04) * glow * 0.3;
}
