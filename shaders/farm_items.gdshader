shader_type spatial;
render_mode cull_disabled, specular_disabled;

// FARM FIELDS' items (scripts/farm_items.gd): hay racks, straw stacks, wrapped bales, field sheds, water
// tanks, pumps, roadside jizo, tractors, kei trucks. Static meshes merged per 2 km chunk (one draw each),
// world-space vertices. Per vertex: COLOR the colour (linear), UV.x the PROPS STYLE PAINTERLY layer it
// is painted with (< 0: none), CUSTOM0 xyz the item's origin (mesh space), w its reach (m).
// Each item dissolves on its own over the last ~28% of its reach (the props' screen dither): no pop,
// and an item past its reach has its vertices folded away (no fragments).
// UV.y: a smashable item's id + 1 (0: not one); its texel in `smashed` set = crushed under a TSF on this
// machine (FarmItems.smash_at): folded away.
#include "res://shaders/props_pl.gdshaderinc"

uniform sampler2D smashed : filter_nearest, hint_default_black;

varying vec3 vcol;
varying flat float layer;
varying vec3 wpos;
varying vec3 wnrm;
varying flat float keep;

void vertex() {
	vcol = COLOR.rgb;
	layer = UV.x;
	wpos = VERTEX;
	wnrm = NORMAL;
	vec3 c = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	float d = distance(c, CAMERA_POSITION_WORLD);
	keep = 1.0 - smoothstep(CUSTOM0.w * 0.72, CUSTOM0.w, d);
	if (keep <= 0.0) {
		VERTEX = vec3(0.0);
	} else if (UV.y > 0.5) {
		int id = int(UV.y + 0.5) - 1;
		int w = textureSize(smashed, 0).x;
		if (texelFetch(smashed, ivec2(id % w, id / w), 0).r > 0.5) {
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	if (pl_dropped(vec2(0.0, keep), FRAGCOORD.xy)) {
		discard;
	}
	vec3 col = vcol;
	int pl = int(layer + 0.5);
	if (layer >= 0.0) {
		vec3 an = abs(wnrm);
		vec2 p = an.y > an.x && an.y > an.z ? wpos.xz : (an.x > an.z ? vec2(wpos.z, -wpos.y) : vec2(wpos.x, -wpos.y));
		vec3 tc = texture(pl_tex, vec3(p / PL_TILE[pl], float(pl))).rgb / PL_MEAN[pl];
		col *= mix(vec3(pl_lum(tc)), tc, 0.3);
	}
	col = mix(vec3(pl_lum(col)), col, 0.85) * vec3(1.03, 1.0, 0.95);  // (the painting's natural colour)
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
