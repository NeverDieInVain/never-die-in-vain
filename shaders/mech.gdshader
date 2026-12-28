shader_type spatial;
render_mode vertex_lighting;
// The TSF's armour: every rigid part is ONE vertex-coloured mesh (scripts/mech_model.gd), so a
// whole part is one draw. Per vertex: COLOR.rgb the paint (sRGB), COLOR.a the kind of box:
//   1.0 plain paint, 0.5 camo pattern (UV baked from the old box-local triplanar), 0.0 lit-up
//   (intakes, visor, nozzles: unshaded in look). Per-vertex shading, roughness 0.8.
//
// Surface detail (PS2-era: painted-in relief, no per-pixel lighting), worked out per box face:
//   UV2      the point on its face in metres from the face's top-left as you look at it (u right,
//            v down on a side face)
//   CUSTOM0  the face's size (u, v metres), a seed (0-1) and its facing (1 side, 0.9 the side
//            facet of a v2 loft, 0.8 a facet of a smooth shell (MechT89N: one plate, no seams or rivets), 0.5 top, 0.25 underside; 0 no detail: lit-up bits, the far
//            silhouette)
// From those: panel seams (a dark groove with a lit lip below it), rivet rows along the top edge
// and over the seams, a catch-light on top edges and a shadow along bottom ones, chipped paint on
// the edges and scuffs (bare metal through it), per-plate tone, grime and streaks gathering down
// each face (and more dust low on the legs: `low`), and the odd maintenance stencil. All of it
// multiplies or mixes into the paint, so every livery (colours, camo) keeps working. It fades
// out with distance (gone by detail_far, = MechModel.lod_mid) and with pixel size, so nothing
// shimmers and the far LODs cost what they did. `wear` (per part, from its damage) makes the plate
// scrappier, never repaints it (the Developer 2026-10-16: the livery reads to the end): soot patches,
// scratches, dents, then plating torn open on the frame underneath, embers in it at the worst (the
// sparks and smoke are MechModel's). Textures: tools/bake_tsf_detail.py.

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/material_detail.gdshaderinc"

// MISSION STYLE PAINTED (scripts/mission_style.gd; all zero at CLASSIC, outside sorties, and then
// none of this runs): x the hand-painted variation (per-plate hue, soft top-to-bottom gradients,
// lit tops), y a soft ambient occlusion (undersides, low parts), z contact shading near the ground.
global uniform vec4 style_mat;
// GROUND WASH (scripts/ground_wash.gd; zero outside sorties): x contact shading near the ground, y a
// soft ambient occlusion low on the machine (legs, jump units, undersides), whatever the MISSION
// STYLE: the TSF sits in the scene instead of hovering over it (with the contact shadow under it).
global uniform vec4 tsf_ground;

uniform sampler2D pattern : source_color, filter_nearest, repeat_enable;
// A detail map (the t89n's Meshy parts, scripts/mech_t89n.gd): a grey multiplier on the paint, stored
// halved, read through UV (Meshy's own). Off for every other style.
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_detail = false;
// Clean plates (V3, the Developer 2026-10-14: the reference's own segmentation, not ours): every face
// as a smooth shell's (no plate grid, rivets, chips or edge lines), the seams only where the model has them.
uniform bool clean = false;
// The Kagerou's bake (tools/blender/k89_torso.py, the Developer 2026-10-14): read through UV on its Blender
// parts (UV.x < 0: a part with no bake). R ambient occlusion (recesses dark), G its real plate edges (worn,
// lighter paint, more chipping).
uniform sampler2D bake_tex : hint_default_white, filter_linear_mipmap;
uniform bool use_bake = false;
// A second bake for parts built apart (the F-4's back pylons, tools/blender/f4_jian_pylons.py: their own occlusion and worn edges,
// the Developer 2026-11-11 "give pylons appropriate graphic works"): UV.x >= 2 reads it at UV - (2, 0). Same material, one more
// sampler bound; a part's own branch, no cost elsewhere.
uniform sampler2D bake2_tex : hint_default_white, filter_linear_mipmap;
vec3 bake_at(vec2 uv) {
	return uv.x >= 2.0 ? texture(bake2_tex, uv - vec2(2.0, 0.0)).rgb : texture(bake_tex, uv).rgb;
}
// The Kagerou's surface textures (tools/k89_surface_tex.py: GPT-painted, one 512 px tile, a channel a
// material: R painted armour, G bare metal, B the composite), 0.5 grey = no change, multiplied over
// whatever paint is there (liveries, camo, the bake all as they were), laid on the surface-detail frame.
uniform sampler2D surf_tex : filter_linear_mipmap, repeat_enable;
uniform bool use_surf = false;
uniform float surf_k = 1.2;  // how strongly (1.2: the paint +-11%, the metal +-19%)
// (the A-10's frame, the Developer 2026-11-07: "cant tell anything has been applied": a multiply hardly shows on dark paint, so its metal
// wears GPT's tile in its own colours, tools/a10_surface_tex.py; the paint under it still darkens it, grooves and baked shadow)
uniform sampler2D metal_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_metal_tex = false;
uniform float metal_tile = 0.3;  // tiles a metre (big: on a 25 m machine a fine tile's marks are under a pixel)
uniform float metal_gain = 1.25;
uniform float surf_paint_k = 1.0;  // the painted armour's share of surf_k (the Kagerou 0.55: the A-10's white tile, less speckled)
// (the navy plates, the Developer 2026-11-08: "the navy blue metal parts need a proper texture": GPT's navy paint tile as a colour
// ratio, 0.5 none, tools/k89_navy_tex.py; the livery's own colour keeps its hue under it)
uniform sampler2D navy_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_navy_tex = false;
uniform float navy_tile = 0.45;  // tiles a metre (one per 2.2 m: its rivets and chips read)
// (the F-4, the Developer 2026-11-11: "make it look really nice"): the bake's B channel, its panel lines, darken painted armour by
// panel_k (the other bakes' B is 0); gloss: a shiny composite's sky reflection on painted armour and the frame (MechV3.ASSETS "gloss";
// 0 none, every other model): the sky's colour in the reflection above the horizon, the ground's below, stronger at grazing angles,
// held back in the baked occlusion. A few sums a pixel, no texture.
uniform float panel_k = 0.0;  // (off: the Developer 2026-11-11 of the F-4, "I said borderless": no panel lines on the armour)
uniform float gloss = 0.0;
uniform float hot_rough = 0.0;  // (more roughness on hot metal: burnt, no clean glint; the F-4's 0.55, MechV3.ASSETS "hot_rough")
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // R mottle, G streaks, B chips, A scratches (2 m tile)
uniform sampler2D stencil_tex : filter_linear_mipmap;  // 2 x 4 stencils, white + alpha
uniform vec3 tint = vec3(1.0);  // wreck(): darkened
uniform float detail_far = 230.0;
instance uniform float wear = 0.0;  // battle damage on this part: 0 sound, 1 wrecked
instance uniform float low = 0.0;  // how low on the machine the part is (feet 1): road dust

varying vec3 paint;
varying float kind;
varying vec4 face;
varying float near_k;
varying float v_contact;
varying float v_contact_soft;  // (GROUND WASH: the ground's occlusion reaching further up, softly)

// The materials (scripts/mech_v3.gd MAT_KINDS: the Kagerou), off COLOR.a: ~0.9 bare metal, ~0.8 a dark
// matte composite; 1 painted armour (0.5 camo, 0 lit as ever).
float is_metal(float kd) {
	return step(0.85, kd) * step(kd, 0.95);
}
float is_rubber(float kd) {
	return step(0.75, kd) * step(kd, 0.85);
}
float is_hot(float kd) {  // (bare metal that runs hot: MechV3.MAT_HOT, the jump units' intakes and nozzles; also is_metal)
	return step(0.925, kd) * step(kd, 0.95);
}
float is_clean_paint(float kd) {  // (painted armour with no scratches: the Kagerou's navy)
	return step(0.965, kd) * step(kd, 0.995);
}

void vertex() {
	vec3 c = COLOR.rgb;
	paint = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	kind = COLOR.a;
	face = CUSTOM0;
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	near_k = clamp(2.0 - 2.0 * d / detail_far, 0.0, 1.0);  // full to half of detail_far, none past it
	ROUGHNESS = 0.8 - 0.35 * is_metal(COLOR.a) + 0.2 * is_rubber(COLOR.a) + hot_rough * is_hot(COLOR.a);  // per-vertex lighting takes its roughness here
	v_contact = 0.0;
	v_contact_soft = 0.0;
	if (style_mat.z > 0.0 || tsf_ground.x > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float hg = wp.y - terrain_height(wp.xz + origin_xz);
		v_contact = 1.0 - smoothstep(0.0, 2.8, hg);
		v_contact_soft = 1.0 - smoothstep(0.0, 9.0, hg);
	}
}

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = paint;
#ifdef MECH_PP
	// MATERIAL DETAIL (shaders/material_detail.gdshaderinc; the per-pixel twin only: the vertex-lit armour has no use for a
	// normal). Clean, crisp plates (the Developer 2026-11-11 on round 1: "not a fan of the F4 crumpled"): no tile in the
	// normal at all (no dents, no warping, no scratches bent into the light). Only the bake's own shape, restrained: its
	// recesses a little sunk and its plate edges rounded into a narrow bevel (read a mip up), on painted armour and the
	// composite, none on bare metal or the glossy frame (no glints off the head); then roughness by the bake (recesses and
	// grime rougher, worn edges smoother) with a faint broad variation from the armour tile, and grime settled in the
	// recesses. No panel lines (the F-4 stays borderless). Within MD_FAR m (whole to MD_NEAR), nothing on the lit parts.
	const float MD_NEAR = 35.0;
	const float MD_FAR = 80.0;
	float md_k = 0.0;
	float md_rough = 0.0;
	float md_grime = 1.0;
	vec3 md_n = NORMAL;
	if (mat_detail > 0.0) {  // (a uniform: the derivatives below stay in uniform control flow)
		md_k = mat_detail * (1.0 - smoothstep(MD_NEAR, MD_FAR, length(VERTEX))) * step(0.25, kind) * step(0.02, face.x);
		float mk = is_metal(kind);
		float rk = is_rubber(kind);
		vec2 bkm = vec2(1.0, 0.0);
		if (use_bake) {
			vec3 bb = UV.x >= 2.0 ? texture(bake2_tex, UV - vec2(2.0, 0.0), 1.5).rgb : texture(bake_tex, UV, 1.5).rgb;
			bkm = UV.x >= 0.0 ? bb.rg : vec2(1.0, 0.0);
			float bh = (0.015 * (bkm.x - 1.0) - 0.012 * bkm.y) * (1.0 - 0.7 * gloss);  // (metres: the recesses sunk, the edges rounded down; a glossy finish (the F-4) much less: its sharp highlight would sparkle on the bevels)
			md_n = normalize(mix(NORMAL, md_bump(NORMAL, VERTEX, bh), md_k * (1.0 - mk)));
		}
		float tb = texture(mat_detail_hard, UV2 * (1.0 / 6.0) + face.z * vec2(1.9, 4.3), 4.0).b;  // (very broad: a patch, never a speck)
		md_rough = md_k * ((tb - 0.5) * 0.2 + 0.14 * (1.0 - bkm.x) - 0.1 * bkm.y * (1.0 - rk));
		md_grime = mix(1.0, mix(0.9, 1.0, bkm.x), md_k * (1.0 - 0.5 * mk));
	}
#endif
	if (kind > 0.25 && kind < 0.75) {
		// (a baked model's parts (the Kagerou): UV is the bake's, so the camo runs on the surface-detail frame
		// instead, projected per part, one 16 px tile per 6 m as the boxes')
		vec2 puv = (use_bake && face.x > 0.0) ? UV2 * (1.0 / 6.0) + vec2(face.z * 3.7, face.z * 1.9) : UV;
		col = texture(pattern, puv).rgb * paint;  // (paint is white on camo, darker in a v2 panel line)
	}
	if (use_detail && face.w < 0.01 && kind > 0.25) {  // (only the Meshy parts: no surface-detail frame)
		col *= pow(texture(detail_tex, UV).r * 2.0, 1.8);  // (an sRGB-space ratio, applied to linear paint)
	}
	float metal_k = is_metal(kind);
	float rubber_k = is_rubber(kind);
	float bedge = 0.0;
	float occl = 1.0;
	if (use_bake && kind > 0.25 && UV.x >= 0.0) {
		vec3 bk = bake_at(UV).rgb;
		occl = mix(0.3, 1.0, pow(bk.r, 1.4));
		col *= occl;  // the recesses in their own shadow (at any range: it's the shape)
		bedge = bk.g;
		col *= 1.0 - panel_k * bk.b * step(0.95, kind);  // (B: the baked panel lines on painted armour, the F-4's; 0 on the rest's bakes)
	}
	if (use_surf && kind > 0.25 && face.x > 0.0) {
		vec3 sv = texture(surf_tex, UV2 * 0.4 + face.z * vec2(5.3, 2.9)).rgb;  // (one tile per 2.5 m)
		float s = metal_k > 0.5 ? sv.g : (rubber_k > 0.5 ? sv.b : sv.r);
		if (metal_k > 0.5 && use_metal_tex) {
			vec3 mt = texture(metal_tex, UV2 * metal_tile + face.z * vec2(5.3, 2.9)).rgb;
			// (up close a finer repeat of its own grain fades in over the broad bands)
			float mfine = smoothstep(0.03, 0.008, max(fwidth(UV2.x), fwidth(UV2.y)));
			if (mfine > 0.0) {
				mt *= mix(1.0, 0.45 + 1.5 * dot(texture(metal_tex, UV2 * metal_tile * 6.0 + face.z * vec2(2.1, 4.7)).rgb, vec3(0.33)) / 0.1, mfine * 0.5);
			}
			col = mt * metal_gain * clamp(dot(col, vec3(0.33)) / 0.05, 0.25, 1.25);
		} else if (use_navy_tex && is_clean_paint(kind) > 0.5) {
			col *= texture(navy_tex, UV2 * navy_tile + face.z * vec2(5.3, 2.9)).rgb * 2.0;
		} else {
			col *= 1.0 + (s - 0.5) * surf_k * (metal_k + rubber_k > 0.5 ? 1.0 : surf_paint_k);
		}
	}
	col *= 1.0 - 0.1 * wear;  // battle grime at any range (a touch: the paint keeps its colour)
	vec3 ember = vec3(0.0);
	float k = near_k * step(0.25, kind) * step(0.05, face.w) * step(0.02, face.x);
	// (the pixel size before the branch: inside it, where k falls to 0 across a pixel quad, the derivatives are undefined)
	float mpp_q = max(max(fwidth(UV2.x), fwidth(UV2.y)), 1e-4);
	if (k > 0.0) {
		vec2 p = UV2;
		vec2 sz = face.xy;
		float seed = face.z;
		bool side = face.w > 0.75;
		bool shell = clean || abs(face.w - 0.8) < 0.04;  // (one smooth faceted shell, MechT89N: no plate seams or rivets, soft edges)
		float mpp = mpp_q;  // metres per pixel here
		float aa = mpp * 0.75;
		vec4 n = texture(noise_tex, p * 0.5 + vec2(seed * 7.13, seed * 3.31));
		float streak = texture(noise_tex, vec2(p.x * 0.6 + seed * 5.7, p.y * 0.25)).g;
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		vec3 base = col;

		// Panels: a face splits into plates about 1.2 x 1.4 m (none on small faces).
		vec2 np = max(round(sz / vec2(1.2, 1.4)), vec2(1.0));
		np = mix(np, vec2(1.0), step(sz, vec2(0.7)));
		if (shell) {
			np = vec2(1.0);
		}
		vec2 cell = sz / np;
		vec2 q = p / cell;
		vec2 ci = clamp(floor(q), vec2(0.0), np - 1.0);
		col *= shell ? 1.0 + (n.r - 0.5) * 0.1 : 0.93 + 0.13 * hash12(ci + seed * 17.0) + (n.r - 0.5) * 0.14;  // plate tone (none across a shell's facets), mottle
		if (style_mat.x > 0.0) {
			// PAINTED: each plate its own gentle hue, a soft painted gradient down each side face.
			vec3 hv = vec3(hash12(ci + seed * 31.0), hash12(ci + seed * 53.0 + 1.0), hash12(ci + seed * 71.0 + 2.0)) - 0.5;
			col *= 1.0 + style_mat.x * hv * vec3(0.11, 0.08, 0.12);
			if (side) {
				float gy2 = clamp(p.y / max(sz.y, 0.01), 0.0, 1.0);
				col *= mix(vec3(1.0), mix(vec3(1.09, 1.06, 1.0), vec3(0.86, 0.88, 0.96), gy2), style_mat.x);
			}
		}
		float shade = 0.0;
		float lines = clamp(0.08 / mpp, 0.0, 1.0);  // seams and rivets fade once under a pixel
		if (np.x > 1.5) {
			float sx = clamp(round(q.x), 1.0, np.x - 1.0) * cell.x;
			float d = abs(p.x - sx);
			shade -= 0.55 * (1.0 - smoothstep(0.022 - aa, 0.022 + aa, d));
			shade += 0.14 * (1.0 - smoothstep(0.0, aa + 0.016, abs(p.x - sx + 0.04)));  // lit west lip
		}
		float sy = -1.0;
		if (np.y > 1.5) {
			sy = clamp(round(q.y), 1.0, np.y - 1.0) * cell.y;
			float d = abs(p.y - sy);
			shade -= 0.58 * (1.0 - smoothstep(0.022 - aa, 0.022 + aa, d));
			shade += 0.2 * (1.0 - smoothstep(0.0, aa + 0.016, abs(p.y - sy - 0.04)));  // lit lip below
		}
		// Rivet rows: along the top edge of a side face and over a horizontal seam (most faces).
		if (side && !shell && seed > 0.3 && sz.x > 0.5) {
			float ry = (sy > 0.0 && abs(p.y - sy) < abs(p.y - 0.1)) ? sy - 0.09 : 0.1;
			float rx = (fract((p.x - 0.12) / 0.26) - 0.5) * 0.26;
			float inside = step(0.1, p.x) * step(p.x, sz.x - 0.1);
			vec2 rv = vec2(rx, p.y - ry);
			float dome = (1.0 - smoothstep(0.03 - aa, 0.03 + aa, length(rv))) * inside;
			shade += dome * (rv.y < -0.008 ? 0.4 : -0.3);
			shade -= 0.2 * (1.0 - smoothstep(0.03, 0.05 + aa, length(rv - vec2(0.0, 0.02)))) * inside * (1.0 - dome);  // its shadow
		}
		// Edges: a catch-light along the top, a dark crease along the bottom.
		float e_top = p.y;
		float e_bot = sz.y - p.y;
		float e = min(min(p.x, sz.x - p.x), min(e_top, e_bot));
		if (side) {
			shade += (shell ? 0.0 : 0.22) * (1.0 - smoothstep(0.0, 0.03 + aa, e_top));
			shade -= (shell ? 0.0 : 0.2) * (1.0 - smoothstep(0.0, 0.07 + aa, e_bot));
		} else {
			shade += (shell ? 0.0 : 0.12) * (1.0 - smoothstep(0.0, 0.03 + aa, e));
		}
		col = col * (1.0 + shade * lines) + max(shade, 0.0) * lines * 0.05;  // (dark paint still catches the light)
		// Grime: gathering down each side face, streaks running from the top, road dust low down.
		if (side) {
			float gy = clamp(p.y / max(sz.y, 0.01), 0.0, 1.0);
			float grime = smoothstep(0.25, 1.0, gy) * (0.3 + 0.6 * n.r) + smoothstep(0.45, 0.85, streak) * 0.5 * (0.35 + gy);
			grime += low * (0.2 + 0.4 * gy) * (0.4 + n.r);
			col *= mix(vec3(1.0), vec3(0.62, 0.58, 0.52), clamp(grime, 0.0, 0.75));
		}
		// Chipped edges and scuffs: bare metal (and a darker primer in the bigger chips).
		float edge = (1.0 - smoothstep(0.01, 0.1, e)) * (shell ? 0.0 : (abs(face.w - 0.9) < 0.05 ? 0.4 : 1.0));  // (v2 loft facets: less; a smooth shell's facets: none)
		col = mix(col, col * 1.24 + vec3(0.05), bedge * 0.8 * (1.0 - rubber_k * 0.8));  // the baked edges: worn, lighter paint (bright bare metal on the frame; hardly any on the composite)
		edge = max(edge, bedge * 0.8);
		float cv = n.b * (0.55 + 0.45 * edge) + edge * 0.3 + wear * 0.08;
		cv *= 1.0 - 0.75 * (metal_k + rubber_k);  // (no paint to chip on bare metal or the composite)
		float chip = smoothstep(0.7, 0.75, cv) * clamp(0.05 / mpp, 0.0, 1.0);
		float scuff = n.a * (0.15 + 0.35 * wear) * lines * (1.0 - is_clean_paint(kind) * (1.0 - wear));
		vec3 metal = vec3(0.4, 0.41, 0.43);
		col = mix(col, metal, clamp(chip * 0.7 + scuff * 0.4, 0.0, 0.85));
		col = mix(col, vec3(0.16, 0.13, 0.11), smoothstep(0.86, 0.92, cv) * 0.6);
		// Stencils: on about four side faces in ten that are big enough, near the top corner.
		if (!clean && side && seed < (shell ? 0.12 : 0.42) && sz.x > 0.8 && sz.y > 0.5) {  // (none on V3's clean plates: a blank base, the livery adds markings)
			vec2 ss = vec2(0.72, 0.36) * min(1.0, sz.x / 1.8);
			vec2 o = vec2(fract(seed * 13.7) > 0.5 ? sz.x - ss.x - 0.14 : 0.14, 0.18);
			vec2 sp = (p - o) / ss;
			if (sp.x > 0.0 && sp.x < 1.0 && sp.y > 0.0 && sp.y < 1.0) {
				float idx = floor(fract(seed * 7.31) * 8.0);
				vec2 at = (vec2(mod(idx, 2.0), floor(idx * 0.5)) + sp) * vec2(0.5, 0.25);
				float a = texture(stencil_tex, at).a * (1.0 - chip) * clamp(0.012 / mpp, 0.0, 1.0);
				col = mix(col, lum > 0.18 ? vec3(0.05, 0.05, 0.055) : vec3(0.78, 0.76, 0.7), a * 0.85);
			}
		}
		// Bare metal: a brushed grain along the part, cool; the composite: dead matte, a faint mottle only.
		if (metal_k > 0.0) {
			float br = texture(noise_tex, vec2(p.x * 3.0 + seed * 3.7, p.y * 0.12)).g;
			if (!use_metal_tex)  // (its own tile would be lost under this)
				col = mix(col, vec3(0.085, 0.09, 0.1), 0.55) * vec3(0.92, 0.97, 1.05) * (0.85 + 0.3 * br);  // (lifted to a gunmetal grey: the frame's near-black read as nothing)
			float hot = is_hot(kind);
			if (hot > 0.0) {
				// Heat-weathered (the Developer 2026-10-20: read more metal, with weathering): a stronger brushed
				// grain, the heat's discolouration (straw and bronze into blue, patchy), soot gathered in streaks,
				// pitting, and bright bare metal worn on its edges.
				col = mix(col, vec3(0.13, 0.12, 0.11), 0.35) * (0.85 + 0.45 * br);  // (darker, sootier steel, a harder grain)
				float hn = texture(noise_tex, p * 0.9 + vec2(seed * 2.3, 0.0)).g;
				vec3 heat = mix(vec3(1.35, 1.0, 0.6), vec3(0.7, 0.82, 1.4), smoothstep(0.35, 0.75, hn));
				col *= mix(vec3(1.0), heat, 0.8);
				float soot = smoothstep(0.35, 0.75, streak) * 0.7 + smoothstep(0.5, 0.8, n.r) * 0.45;
				col *= 1.0 - clamp(soot, 0.0, 0.85);
				col *= 1.0 - 0.35 * smoothstep(0.78, 0.86, n.b);  // (pitting)
				// (worn bright edges: a smooth shell's (V3, the Blender parts) are the bake's real edges, its face frame being a projection
				// with no edges of its own (the Developer 2026-11-11, the F-4's nozzle "applied patchily": the frame's u ran negative over
				// half the bell, read as one long edge, and that half washed out pale grey))
				float hedge = shell ? bedge : 1.0 - smoothstep(0.0, 0.06 + aa, e);
				col = mix(col, vec3(0.55, 0.56, 0.58), hedge * 0.45 * lines);
			}
		}
		if (rubber_k > 0.0) {
			col = mix(col, base * (0.9 + 0.12 * n.r), 0.6);  // (most of the grime and streaks taken back out: it's not paint)
		}
		// Battle damage (the Developer 2026-10-16): scrappier and messier as it wears, the paint left on.
		if (wear > 0.0) {
			// (Anti-aliased throughout, the Developer's report 2026-10-18 "still seeing damage texture flickering
			// on wingmate TSFs": every hard-edged feature here fades out by its size in pixels (dk, hk) and has
			// soft edges, so a machine swaying a fraction of a pixel no longer makes the dents and tears crawl.)
			float dk = clamp(0.08 / mpp - 0.6, 0.0, 1.0);  // dents (0.13-0.3 m round): whole to 5 cm a pixel, gone by 13
			float hk = clamp(0.12 / mpp - 0.6, 0.0, 1.0);  // tears (0.14-0.4 m round): whole to 7.5 cm a pixel, gone by 20
			// Soot and scorch: blotches (a coarse read of the mottle) covering up to ~40% of the plate,
			// multiplied in so the livery shows through, heat-browned at their edges.
			float nl = texture(noise_tex, p * 0.16 + vec2(seed * 2.9, seed * 6.1)).r * 0.75 + n.r * 0.25;
			float sk = smoothstep(1.02 - wear * 0.42, 1.14 - wear * 0.42, nl);
			col *= mix(vec3(1.0), mix(vec3(0.62, 0.5, 0.4), vec3(0.2, 0.18, 0.17), sk), clamp(sk * 1.6, 0.0, 1.0) * (0.55 + 0.4 * wear));
			// Dents: one in some 0.7 m cells (more as it wears), a hollow lit from above, a crease round it.
			vec2 dc = floor(p / 0.7);
			if (dk > 0.0 && hash12(dc + seed * 41.0) < wear * 1.1 - 0.12) {
				vec2 dcen = (dc + 0.25 + 0.5 * vec2(hash12(dc + seed * 5.0 + 3.1), hash12(dc + seed * 9.0 + 7.7))) * 0.7;
				float dr = 0.13 + 0.17 * hash12(dc + seed * 13.0);
				vec2 dv = (p - dcen) / dr;
				float dl = length(dv) * (0.85 + 0.3 * n.g);
				float hollow = 1.0 - smoothstep(0.8 - aa / dr, 1.0 + aa / dr, dl);
				float slope = dv.y / max(dl, 0.05) * smoothstep(0.15, 0.9, dl);  // (v runs down: the lower wall faces up)
				col *= 1.0 + hollow * (0.42 * slope - 0.1) * lines * dk;
				col *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.07 + aa / dr, abs(dl - 1.0))) * lines * dk * (0.4 + n.r);  // the crease
				col = mix(col, vec3(0.42, 0.42, 0.44), smoothstep(0.55, 0.7, n.r) * smoothstep(1.2, 0.95, dl) * smoothstep(0.8, 0.95, dl) * 0.5 * dk);  // paint cracked off the rim
			}
			// Torn plating (from about half): a ragged hole on the frame underneath, its edge peeled back
			// bright, soot round it; embers glowing in it at the worst.
			vec2 hc = floor(p / 1.15 + vec2(0.37, 0.61));
			if (hk > 0.0 && hash12(hc + seed * 23.0) < (wear - 0.4) * 0.6) {
				vec2 hcen = (hc - vec2(0.37, 0.61) + 0.3 + 0.4 * vec2(hash12(hc + seed * 3.3), hash12(hc + seed * 7.9 + 1.7))) * 1.15;
				float hr = (0.2 + 0.22 * hash12(hc + seed * 17.0)) * (0.7 + 0.6 * clamp(wear - 0.4, 0.0, 0.6) / 0.6);
				vec2 hv = (p - hcen) / hr;
				vec2 hn = hv / max(length(hv), 1e-3);
				// (textureLod: inside a branch taken per 1.15 m cell the implicit derivatives are undefined where a pixel
				// quad straddles a cell's edge, and the mip it picked there sparkled from frame to frame. Its mip by hand:
				// the noise is read round a circle (by the direction from the tear's middle), so a pixel steps
				// RAG_UV * texels * mpp / r of it; at mip 0 from beyond a few metres that's several texels a pixel and the
				// edge (and the scorch and cavity it bounds) turned to a per-pixel speckle that boiled as the machine
				// swayed: the Developer's "damage texture overlay still flickers", 2026-10-19 note #9. Now the mip that
				// keeps it to a texel a pixel: far off the tongues average out to a clean round tear, steady.)
				float rag_tpp = float(textureSize(noise_tex, 0).x) * 0.22 * mpp / max(length(p - hcen), hr * 0.5);
				float rag = textureLod(noise_tex, hn * 0.22 + vec2(seed * 4.1 + hc.x * 0.37, hc.y * 0.71), max(log2(max(rag_tpp, 1e-4)), 0.0)).r - 0.5;  // (ragged round the edge: tongues of plate)
				float hd = length(hv) * (1.0 + rag * 0.9);
				float ea = aa / hr;  // (a pixel, in the tear's own units)
				col *= 1.0 - 0.6 * hk * (1.0 - smoothstep(1.0, 1.9, hd));  // scorched round the tear
				float rim = (1.0 - smoothstep(0.0, 0.14 + ea, abs(hd - 1.06))) * smoothstep(0.98 - ea, 0.98 + ea, hd);
				col = mix(col, vec3(0.5, 0.5, 0.52) * (0.8 + 0.4 * n.a), rim * 0.85 * hk);  // the torn edge, bare and bright
				float tear_in = (1.0 - smoothstep(1.0 - ea, 1.0 + ea, hd)) * hk;  // (inside the tear, its edge soft)
				if (tear_in > 0.0) {
					// The frame: a dark cavity, a girder or two across it at its own angle, gunmetal catching light.
					vec2 fq = p - hcen;
					float ga = hash12(hc + seed * 61.0) * 3.14159;
					vec2 gd = vec2(cos(ga), sin(ga));
					float g1 = abs(dot(fq, vec2(-gd.y, gd.x)) - (hash12(hc + 2.3) - 0.5) * hr);
					float g2 = abs(dot(fq, gd) - (hash12(hc + 5.9) - 0.5) * hr * 1.2);
					float gird = max(1.0 - smoothstep(0.05, 0.05 + aa, g1), (1.0 - smoothstep(0.035, 0.035 + aa, g2)) * step(0.4, hash12(hc + 8.1)));
					float lip = (1.0 - smoothstep(0.0, 0.025 + aa, abs(g1 - 0.05))) * step(0.0, dot(fq, vec2(-gd.y, gd.x)));  // its lit edge
					float deep = smoothstep(1.0, 0.25, hd);
					vec3 fr = mix(vec3(0.05, 0.05, 0.055) * (1.0 - 0.6 * deep), vec3(0.23, 0.24, 0.26) * (0.8 + 0.4 * n.r), gird) + vec3(0.18) * lip * gird;
					float rib = gird;
					col = mix(col, fr, tear_in);
					// Embers: the worst of it glowing deep in the tear, breathing slowly (one pulse for the whole tear:
					// a per-pixel phase made it crawl and sparkle).
					float hot = smoothstep(0.82, 1.0, wear) * deep * smoothstep(0.5, 0.75, n.r) * (1.0 - rib) * tear_in;
					hot *= 0.75 + 0.25 * sin(TIME * (2.0 + 1.5 * seed) + hash12(hc + seed * 3.0) * 6.28);
					ember = vec3(1.0, 0.36, 0.08) * hot * 1.2;
				}
			}
		}
		ember *= k;
		col = mix(base, col, k);
	}
	if (kind > 0.25 && (style_mat.x > 0.0 || style_mat.y > 0.0 || style_mat.z > 0.0 || tsf_ground.x > 0.0)) {
		// PAINTED form: lit tops a touch warmer, undersides and the low parts in a soft shade, and
		// the parts near the ground darkened (contact shading). GROUND WASH (tsf_ground): the same
		// occlusion and contact, a little stronger low down, at any MISSION STYLE.
		float top = step(0.4, face.w) * step(face.w, 0.6);
		float under = step(0.15, face.w) * step(face.w, 0.35);
		col *= 1.0 + style_mat.x * top * vec3(0.07, 0.055, 0.02);
		col *= 1.0 - max(style_mat.y * (under * 0.32 + low * 0.1), tsf_ground.y * (under * 0.3 + low * 0.2));
		col *= 1.0 - max(style_mat.z * 0.45, tsf_ground.x * 0.5) * v_contact;
		col *= 1.0 - tsf_ground.x * 0.22 * v_contact_soft * v_contact_soft;
	}
	if (gloss > 0.0 && kind > 0.85 && !(kind > 0.925 && kind < 0.95)) {  // (painted armour and the frame; not hot metal or the composite)
		vec3 wr = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		float sky = smoothstep(-0.08, 0.3, wr.y);
		float gk = gloss * (0.25 + 0.75 * fres) * occl * (1.0 - 0.5 * wear);
		col *= 1.0 + (sky - 0.6) * 0.45 * gk;  // (the ground darkens what reflects it, the sky lifts the rest)
		col += vec3(0.42, 0.5, 0.62) * sky * fres * 0.4 * gk;  // (and a cool sky sheen at grazing angles)
	}
	if (metal_k > 0.0) {
		// a sheen at grazing angles (vertex lighting has no real highlights: this reads as metal)
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		col += vec3(0.3, 0.32, 0.36) * rim * (0.4 + 0.6 * near_k) * (1.0 - (0.6 + 0.4 * hot_rough / 0.55) * is_hot(kind));  // (less of the clean sheen on hot, sooty metal)
	}
	col *= tint;
	ROUGHNESS = 0.8 - 0.35 * metal_k + 0.2 * rubber_k + hot_rough * is_hot(kind);
#ifdef MECH_PP
	// PER-PIXEL (MechModel.pp_material: this code with no vertex_lighting, on the machines near the camera; the Developer
	// 2026-11-11: the big plates shaded flat): the sun's highlight moves across a plate. A glossy finish (`gloss`, the F-4's)
	// less rough on painted armour and the frame so the highlight reads; no glint down in the baked recesses.
	ROUGHNESS -= 0.42 * gloss * step(0.85, kind) * (1.0 - is_hot(kind));
	SPECULAR = 0.5 * occl;
	if (mat_detail > 0.0) {
		col *= md_grime * md_hemi(INV_VIEW_MATRIX, md_n, NORMAL, 0.8);
		NORMAL = md_n;
		ROUGHNESS = clamp(ROUGHNESS + md_rough, 0.0, 1.0);
		// PAINTED METAL (the Developer 2026-11-11, of the F-4: "a shinier metal one for the white bits"): a glossy machine's
		// (`gloss`: the F-4 only) light, unsaturated painted armour (its white; not the red or the dark composite, whatever the
		// livery) reads as painted metal: smoother (0.4, rougher down in the recesses: never a chrome blow-out on a facet), a stronger specular with a touch of
		// metal in it, so a clean crisp highlight sweeps across the flat plates and the sky shows in them; the diffuse lifted
		// back for the metal's share; the bake's worn edges a little brighter (paint thinned to the metal). Flat plates only:
		// no normal detail.
		float pl = dot(paint, vec3(0.2126, 0.7152, 0.0722));
		float ps = (max(max(paint.r, paint.g), paint.b) - min(min(paint.r, paint.g), paint.b)) / max(pl, 0.01);
		float wp = gloss * md_k * step(0.995, kind) * smoothstep(0.25, 0.45, pl) * (1.0 - smoothstep(0.12, 0.3, ps));
		ROUGHNESS = mix(ROUGHNESS, 0.4 + 0.2 * (1.0 - occl), wp);
		SPECULAR = mix(SPECULAR, 0.68 * occl, wp);
		METALLIC = 0.16 * wp;
		// (a glossy facet that mirrors the bright sky (the head's top) less of a mirror: under a grey sky it blew out to chrome)
		float upf = smoothstep(0.15, 0.6, (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y) * gloss * md_k * step(0.85, kind) * (1.0 - is_hot(kind));  // (any glossy part: the head's top is not the white paint)
		ROUGHNESS += 0.16 * upf;
		SPECULAR *= 1.0 - 0.4 * upf;
		col *= 1.0 + 0.14 * wp;
		col = mix(col, col * 1.15 + vec3(0.02), bedge * 0.6 * wp);
	}
#endif
	if (kind < 0.25) {
		// LIT PARTS: a lamp behind a glass cover (the Developer 2026-11-11: flat stickers; then of the dotted LED grid, "the LED
		// panelling texture sucks, can you do a better glassy type one"). The light seen through the glass: brightest and a
		// touch whiter in the middle, falling off softly toward a darker bezel (the bake's occlusion and edges; a box-built
		// lamp: its own face's edges, MechModel._merge), a faint reflector ribbing behind it (UV2, metres; faded by pixel
		// size: none at range); the glass itself dark and smooth, so the sun and the sky show on it as a clean reflection
		// (the engine's own specular, low roughness) plus a cool sky sheen at grazing angles. Still the livery's lights
		// colour, about as bright as before. Every armour-shader machine.
		float inner = 1.0;
		float bez = 0.0;
		if (use_bake && UV.x >= 0.0) {
			vec3 lb = bake_at(UV).rgb;
			inner = smoothstep(0.35, 1.0, lb.r) * (1.0 - smoothstep(0.1, 0.8, lb.g));
			bez = smoothstep(0.3, 0.9, lb.g);
		} else if (face.x > 0.0 && face.w < 0.01) {
			vec2 ed = min(UV2, face.xy - UV2) / max(min(face.x, face.y) * 0.5, 0.02);
			float m = min(ed.x, ed.y);
			inner = smoothstep(0.05, 1.0, m);
			bez = 1.0 - smoothstep(0.0, 0.15, m);
		}
		float rib = 0.5 + 0.5 * cos(UV2.y * (6.2832 / 0.045));
		float rk = clamp(0.045 * 0.3 / mpp_q - 0.5, 0.0, 1.0);  // (whole from ~4 px a rib, gone under ~2)
		vec3 e = col * (0.3 + 0.8 * inner) * (1.0 - 0.06 * rk + 0.12 * rk * rib * inner) * (1.0 - 0.55 * bez);
		e += vec3(dot(col, vec3(0.3, 0.55, 0.15))) * inner * inner * inner * 0.28;  // (the hot middle, whiter)
		vec3 lwr = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float lfr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		e += vec3(0.5, 0.56, 0.64) * smoothstep(0.1, 0.5, lwr.y) * (0.04 + 0.25 * lfr) * (1.0 - 0.6 * bez);
		ROUGHNESS = mix(0.1, 0.45, bez);  // (the glass smooth, the bezel not)
		ALBEDO = vec3(0.0);
		SPECULAR = 0.6 * (1.0 - 0.5 * bez);
		EMISSION = e;
	} else {
		ALBEDO = col;
		EMISSION = ember;
	}
}
