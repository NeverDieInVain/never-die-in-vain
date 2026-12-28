// Buildings: the breakable ones (scripts/props.gd, zone_props.gd: one mesh per kind, drawn as
// MultiMeshes) and the hard ones baked into static meshes (the airfield's hangars and tower).
//
// Colour (as before): vertex colour = the shade of each face, its ALPHA says which part it is:
// 1 wall (tinted by the instance's wall colour), 0.5 roof (tinted by one of the roof colours),
// 0 fixed. INSTANCE_CUSTOM: rgb = wall colour, a = roof index / 16, + 0.5 once wrecked, + the
// wreck variant (whole part). Wreck meshes hold every variant: UV.x = variant + 1 on each vertex,
// and the ones this instance doesn't use collapse to a point (no triangles drawn).
//
// Detail (PS2-era, worked out per face in METRES so it lines up whatever the instance's scale):
//   CUSTOM0  the face's extent in mesh units: walls (a0, a1, y0, y1) along their tangent axis and
//            up; roofs (a0, a1) along the ridge, (ridge, eave) across it; flat tops (x0, x1, z0, z1)
//   CUSTOM1  (surface, pattern, axis, w): axis +-1 a wall whose u runs along +-x (as seen from
//            outside, left to right), +-2 along +-z, 3 / 4 a roof slope with its ridge along x / z
//            (w = its rise in mesh units), 5 a flat top; w on walls a seed (0-1)
//   UV.y     > 0: a part laid per storey (balcony slabs and rails): storey k = UV.y, placed in
//            metres over the wall CUSTOM0.zw describes; CUSTOM1.w = its height over that floor (m)
// Surfaces: the wall / roof material (plaster, boards, concrete, corrugated sheet, kawara...);
// patterns: which openings (windows, doors, shop fronts, shutters, signs) a wall gets, laid out in
// bays and storeys from the face's size, picked per building from its seed. Openings and signs come
// from small baked atlases (tools/bake_building_detail.py); the materials, grime and streaks are
// procedural over the shared noise texture. Material detail fades out by detail_far; the openings
// stay (they're big) and blend to their average tone as they shrink under a few pixels, so nothing
// shimmers and the far box LOD (no CUSTOM data: surface 0) costs what it did.

uniform sampler2D facade : source_color, filter_linear_mipmap, repeat_disable;  // 8 x 4 tiles
uniform sampler2D signs : source_color, filter_linear_mipmap, repeat_disable;  // 16 boards, 8:1
uniform sampler2D ads : source_color, filter_linear_mipmap, repeat_disable;  // THE CITY'S DECOR (tools/bake_city_ads.py): 8 adverts 2:1 left, 16 hanging signs 1:4 right
uniform sampler2D plaster_tex : source_color, filter_linear_mipmap, repeat_enable;  // GPT's rendered wall, 6 m a tile (tools/make_gpt_detail.py)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // R mottle, G streaks, B chips, A scratches (2 m tile)
uniform float detail_far = 520.0;
// THE BIG BLOCKS COME APART (scripts/building_wounds.gd): column = the building's slot, rows 0-3 a wound each (its middle in metres in the
// building's own frame, its radius), row 4 (where its first floor is, the height of a storey: under 0 once its top's gone, the cosine and sine of its yaw)
uniform sampler2D wounds : filter_nearest, hint_default_black;
uniform float crisp = 0.0;  // (1: every building's faces lit flat, not only the very big ones': a zone's "crisp", KUNIHARA)
uniform vec3 tier_tint = vec3(1.0);  // (tests: props.gd --bldlod=tint colours the LOD tiers)

const vec3 ROOFS[8] = vec3[8](
	vec3(0.26, 0.27, 0.30), // kawara grey
	vec3(0.22, 0.27, 0.36), // glazed blue-grey
	vec3(0.45, 0.20, 0.14), // red tin
	vec3(0.24, 0.34, 0.27), // green tin
	vec3(0.36, 0.28, 0.20), // brown
	vec3(0.17, 0.17, 0.18), // black
	vec3(0.46, 0.46, 0.44), // galvanised
	vec3(0.40, 0.31, 0.24)  // rusty
);

// The facade atlas' tiles: their size on the wall (m). Keep in step with TILES in the bake script.
const vec2 TILE[32] = vec2[32](
	vec2(1.6, 1.1), vec2(1.6, 1.1), vec2(0.7, 0.6), vec2(0.9, 0.9), vec2(1.8, 1.2), vec2(1.8, 2.0), vec2(2.6, 1.7), vec2(3.0, 0.8),
	vec2(1.8, 2.0), vec2(0.9, 2.0), vec2(4.0, 4.0), vec2(3.2, 2.4), vec2(3.2, 2.4), vec2(3.0, 3.0), vec2(2.4, 2.2), vec2(1.2, 0.9),
	vec2(0.8, 0.6), vec2(0.6, 0.6), vec2(1.8, 1.0), vec2(1.8, 1.0), vec2(1.2, 0.9), vec2(2.6, 2.2), vec2(1.2, 1.0), vec2(0.9, 1.9),
	vec2(1.6, 1.1), vec2(1.8, 1.2), vec2(3.2, 2.4), vec2(3.2, 2.4), vec2(1.6, 2.2), vec2(1.0, 1.8), vec2(1.8, 2.0), vec2(1.0, 1.0)
);
const int T_SASH = 0; const int T_KOSHI = 1; const int T_SMALL = 2; const int T_KURA_WIN = 3;
const int T_FLAT_WIN = 4; const int T_BALC_DOOR = 5; const int T_SCHOOL = 6; const int T_STRIP = 7;
const int T_GENKAN = 8; const int T_STEEL_DOOR = 9; const int T_SHUTTER = 10; const int T_SHOP = 11;
const int T_SHOP_SHUT = 12; const int T_BARN_DOOR = 13; const int T_HALL_DOOR = 14; const int T_PREFAB_WIN = 15;
const int T_AC = 16; const int T_LOUVER = 17; const int T_RAIL = 18; const int T_RAIL_LAUNDRY = 19;
const int T_NOTICE = 20; const int T_GARAGE = 21; const int T_BARRED = 22; const int T_WOOD_DOOR = 23;
const int T_SASH_B = 24; const int T_FLAT_WIN_B = 25; const int T_SHOP_B = 26; const int T_SHOP_CLOSED = 27;
const int T_KURA_DOOR = 28; const int T_VENDING = 29; const int T_NOREN = 30;

// Surfaces (CUSTOM1.x). The AUTO ones are resolved per building in vertex().
const float S_PLASTER = 1.0; const float S_WOOD_H = 2.0; const float S_WOOD_V = 3.0; const float S_CONCRETE = 4.0;
const float S_CORR_WALL = 5.0; const float S_PREFAB = 6.0; const float S_KAWARA = 7.0; const float S_CORR_ROOF = 8.0;
const float S_FLAT_ROOF = 9.0; const float S_STONE = 10.0; const float S_NAMAKO = 11.0; const float S_AUTO_WALL = 12.0;
const float S_TILE_CLAD = 13.0; const float S_AWNING = 14.0; const float S_RAIL = 15.0; const float S_AUTO_ROOF = 16.0;
const float S_STEEL = 17.0; const float S_AUTO_WARE = 18.0; const float S_AUTO_SHOP = 19.0;
const float S_GLASS = 20.0; const float S_BRICK = 21.0;
// Patterns (CUSTOM1.y): which openings a wall gets.
const int P_HOUSE_FRONT = 1; const int P_HOUSE_BACK = 2; const int P_HOUSE_SIDE = 3; const int P_FLATS_FRONT = 4;
const int P_FLATS_BACK = 5; const int P_FLATS_END = 6; const int P_SHOP_FRONT = 7; const int P_WARE = 8;
const int P_WARE_FRONT = 9; const int P_HALL_FRONT = 10; const int P_HALL_BACK = 11; const int P_HALL_END = 12;
const int P_HUT_SIDE = 13; const int P_HUT_FRONT = 14; const int P_KURA_FRONT = 15; const int P_KURA_SIDE = 16;
const int P_BARN_FRONT = 17; const int P_BARN_SIDE = 18; const int P_SHED_FRONT = 19; const int P_HANGAR_SIDE = 20;
const int P_TOWER = 21; const int P_ROOF_SIGN = 22; const int P_VSIGN = 23; const int P_BILLBOARD = 24;
const int P_OFFICE = 25; const int P_GLASS = 26;  // (THE LOOKS: an office's or a brick block's walls by its style; a glass tower's curtain wall)

varying vec3 col;
varying vec2 fp;  // where on its face (m): u left to right, v up the wall (down the slope on a roof)
varying flat vec4 fs;  // face width, height (m), surface, pattern
varying flat vec4 fi;  // seed, roof index, storey (balcony parts), wall lightness
varying float dist;
varying flat float bv;  // the building's own variety (0-1, from where it stands: the same in every LOD tier and on every machine)
varying flat vec2 wd;  // THE BIG BLOCKS COME APART / THE LOOKS: its slot in `wounds` (0: whole), its style (CityPlan.LOOKS; 0: as ever)
varying vec3 lp;  // where on the building (m, its own frame, the foot of its middle 0)
global uniform vec4 beta_sun;  // (the direction to the sun (world), w its strength: Weather.apply)
varying flat float big;  // 1: a very big block (over 48 m wide or 38.5 m deep: THE WIDE CITY's slabs), its faces lit flat
#ifndef PAINTERLY
global uniform vec2 origin_xz;
#endif

// A building's own variety from where it stands in the world (4 m cells; the floating origin added back): integer maths, so the
// CPU's Props.roof_set gets the same answer (its landable roofs).
// The rooftop billboard's scale (THE CITY'S DECOR, slot 2): its 12 m, or 85 % of the roof's width if that's less (sx: the block's x scale).
float dk_kw(float sx) {
	return min(1.0, 0.85 * 34.0 * sx / 12.0);
}

float bvar(vec2 w) {
	ivec2 q = ivec2(floor(w / 4.0));
	uint h = (uint(q.x) * 73856093u) ^ (uint(q.y) * 19349663u);
	h ^= h >> 13u;
	h *= 1540483477u;
	h ^= h >> 15u;
	return float(h & 65535u) / 65536.0;
}

#ifdef PAINTERLY
// PROPS STYLE PAINTERLY (scripts/props_style.gd): the same faces, surfaces and openings, painted from
// the shared hand-painted set (props_pl.gdshaderinc) instead of the procedural materials; the facade
// atlas is facade_pl.png (set on the material); the soft warm / cool light; the LOD tiers dissolve.
#include "res://shaders/props_pl.gdshaderinc"
varying flat vec2 pl_keep;
// What each classic surface's colour usually is (its ratio to that, eased, gives a building its own
// variety and keeps the faces' baked shading).
const vec3 REF_PLASTER = vec3(0.76, 0.74, 0.67);
const vec3 REF_TIMBER = vec3(0.46, 0.37, 0.27);
const vec3 REF_CONCRETE = vec3(0.62, 0.60, 0.55);
const vec3 REF_STONE = vec3(0.46, 0.45, 0.42);
const vec3 PL_ROOFS[8] = vec3[8](
	vec3(0.26, 0.27, 0.30), vec3(0.22, 0.27, 0.36), vec3(0.45, 0.20, 0.14), vec3(0.24, 0.34, 0.27),
	vec3(0.36, 0.28, 0.20), vec3(0.17, 0.17, 0.18), vec3(0.46, 0.46, 0.44), vec3(0.40, 0.31, 0.24)
);

// The paint's own colour, the classic colour's ratio to its surface's usual one carried in part
// (lightness 60%, hue a third of that: no pink barns).
vec3 pl_own(vec3 c, vec3 ref, vec3 t) {
	vec3 r = c / max(ref, vec3(0.02));
	vec3 k = mix(vec3(pl_lum(r)), r, 0.35);
	return t * mix(vec3(1.0), k, 0.6);
}

// The classic colour, the paint's light and dark (and a little of its colour) over it.
vec3 pl_detail(vec3 c, vec3 t, int l) {
	vec3 tc = t / PL_MEAN[l];
	return c * mix(vec3(pl_lum(tc)), tc, 0.35);
}

// The painted layer of a surface (-1: keep the classic procedural material), and how it's coloured.
// Kawara: charcoal, or blue-grey for the glazed roofs, thatch for the brown ones (kayabuki farmhouses);
// tin roofs: rusty corrugated for the red and rusty ones, the painted corrugated sheet for the rest.
int pl_pick(float surf, int ri, out bool own, out vec3 ref) {
	own = true;
	ref = REF_PLASTER;
	if (surf == S_PLASTER) {
		return L_PLASTER;
	} else if (surf == S_WOOD_H) {
		ref = REF_TIMBER;
		return L_SHITAMI;
	} else if (surf == S_WOOD_V) {
		ref = REF_TIMBER;
		return L_BOARDS;
	} else if (surf == S_CONCRETE) {
		ref = REF_CONCRETE;
		return L_CONCRETE;
	} else if (surf == S_CORR_WALL) {
		own = false;
		return L_CORR;
	} else if (surf == S_PREFAB) {
		own = false;
		return L_PLASTER;
	} else if (surf == S_KAWARA) {
		ref = PL_ROOFS[ri == 4 ? 4 : (ri == 1 ? 1 : 0)];
		return ri == 1 ? L_KAWARA_BLUE : (ri == 4 ? L_THATCH : L_KAWARA);
	} else if (surf == S_CORR_ROOF) {
		ref = PL_ROOFS[ri];
		own = ri == 2 || ri == 7;
		return own ? L_RUST : L_CORR;
	} else if (surf == S_FLAT_ROOF) {
		own = false;
		return L_CONCRETE;
	} else if (surf == S_STONE) {
		ref = REF_STONE;
		return L_STONE;
	} else if (surf == S_STEEL) {
		own = false;
		return L_STEEL;
	}
	return -1;
}
#endif

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Storeys on a wall fh m high for a pattern: x count, y height, z the ground floor's own height.
vec3 storeys(float fh, int pat) {
	if (pat == P_FLATS_FRONT || pat == P_FLATS_BACK || pat == P_FLATS_END) {
		float n = max(1.0, floor(fh / 2.85));
		return vec3(n, fh / n, fh / n);
	}
	if (pat == P_SHOP_FRONT) {
		float n = max(1.0, floor((fh - 3.3) / 2.7) + 1.0);
		float g = n > 1.0 ? 3.3 : fh;
		return vec3(n, n > 1.0 ? (fh - g) / (n - 1.0) : fh, g);
	}
	if (pat == P_WARE || pat == P_WARE_FRONT || pat == P_BARN_SIDE || pat == P_BARN_FRONT || pat == P_HANGAR_SIDE) {
		return vec3(1.0, fh, fh);
	}
	if (pat == P_TOWER) {
		float n = max(1.0, floor(fh / 3.4));
		return vec3(n, fh / n, fh / n);
	}
	float n = max(1.0, floor(fh / 2.6 + 0.25));
	return vec3(n, fh / n, fh / n);
}

void vertex() {
	// (over the wall's colour, twice its slot: r, g, b's fours of bits; the custom data's halves keep the colour to 1/64)
	vec3 wq = floor(INSTANCE_CUSTOM.rgb * 0.5);
	vec3 wall = INSTANCE_CUSTOM.rgb - wq * 2.0;
	float a = INSTANCE_CUSTOM.a;
	float wrecked = step(0.5, fract(a));
	wd = vec2(wq.r + wq.g * 16.0 + wq.b * 256.0, UV.x > 0.5 ? 0.0 : floor(a));
	bool cut = wd.x > 0.5 && texelFetch(wounds, ivec2(int(wd.x + 0.5), 4), 0).y < 0.0;
	if (UV.x > 0.5 && abs(UV.x - 1.0 - floor(a)) > 0.5) {
		VERTEX = vec3(0.0);
	}
	int ri = int(mod(floor(a * 16.0 + 0.5), 8.0));
	bv = bvar(MODEL_MATRIX[3].xz + origin_xz);
	// THE ROOFS, VARIED (a block of flats' roof furniture, props.gd _rf: UV.x = -(set + 2), -1 every set): a set that isn't this
	// block's folded away; all of it kept at its size in metres over the roof (y 14.4) however tall the block.
	float rf = UV.x < -0.5 && UV.x > -10.0 ? -UV.x - 2.0 : -9.0;
	float rf_sy = length(MODEL_MATRIX[1].xyz);
	if (rf > -1.5) {
		if (cut || (rf > -0.5 && abs(rf - floor(bv * 4.0)) > 0.5)) {
			VERTEX = vec3(0.0);
		} else {
			VERTEX.y = 14.4 + (VERTEX.y - 14.4) / rf_sy;
		}
	}
	// THE CITY'S DECOR (props.gd _decor: UV.x = -(20 + slot)): shown on some of the kind's buildings by their own variety (a
	// block's hanging sign 40 %, a shop's 55 %, a block's rooftop billboard 30 %), the signs in metres from the ground, the
	// billboard in metres over the roof.
	float dk = UV.x < -19.5 ? -UV.x - 20.0 : -1.0;
	if (dk > -0.5) {
		float pk = dk < 0.5 ? 0.4 : (dk < 1.5 ? 0.55 : 0.3);
		if (cut || fract(bv * (7.13 + dk * 3.71)) >= pk || (wd.y > 0.5 && dk < 0.5)) {
			VERTEX = vec3(0.0);
		} else if (dk < 1.5) {
			VERTEX.y /= rf_sy;
		} else {
			// (the billboard: 2:1 whatever the block, 12 m wide or 85 % of a narrower roof, centred on it)
			VERTEX.x = (VERTEX.x - 7.0) * dk_kw(length(MODEL_MATRIX[0].xyz)) / length(MODEL_MATRIX[0].xyz);
			VERTEX.y = 14.4 + (VERTEX.y - 14.4) * dk_kw(length(MODEL_MATRIX[0].xyz)) / rf_sy;
		}
	}
	// THE FOOTING (the Developer 2026-11-21, Shiomi rebuilt: "tall sandy plinths, doors float"): the footing's top and the walls' foot
	// (nominal y 0.12..0.5) kept at their size in metres however tall the building is scaled: a 40 m block's footing stood 1.2 m
	// proud and its doors sat on top of it, a 100 m tower's 2 m.
	bool foot = rf < -1.5 && dk < -0.5 && rf_sy > 1.05 && VERTEX.y > 0.12 && VERTEX.y < 0.5;
	if (foot) {
		VERTEX.y /= rf_sy;
	}
	// (the boxes' corners share one smoothed normal: a house is too small to show it, a 120 m slab was lit like a barrel.
	// Nominal block of flats 34 x 14 m; the far box is a unit box, scaled in metres.)
	vec2 foot_m = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)) * (CUSTOM1.x > 0.5 ? vec2(34.0, 14.0) : vec2(1.0));
	big = foot_m.x > 48.0 || foot_m.y > 38.5 ? 1.0 : 0.0;
	bool big_far = (big > 0.5 || (crisp > 0.5 && rf_sy > 18.0)) && CUSTOM1.x < 0.5 && rf_sy > 8.0 && VERTEX.y > 0.3 && VERTEX.y < 1.1;
	if (big_far) {
		VERTEX.y = 1.0;  // (the far box's gable folded flat: a slab 3 km off isn't a giant's house)
	}
	if (wd.y > 0.5 && UV.y > 0.5) {
		VERTEX = vec3(0.0);  // (THE LOOKS: an office has no balconies)
	}
	float part = COLOR.a;
	vec3 tint = part >= 0.66 ? wall : (part >= 0.25 ? ROOFS[ri] / 0.3 : vec3(1.0));
	col = COLOR.rgb * tint * (1.0 - 0.3 * wrecked);
	if (big_far && part >= 0.25 && part < 0.66) {
		col = vec3(0.43, 0.44, 0.42);  // (its flat roof: the membrane's grey)
	}
	fs = vec4(0.0);
	fi = vec4(0.0);
	fp = vec2(0.0);
	float surf = CUSTOM1.x;
	if (surf > 0.5) {
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec4 c0 = CUSTOM0;
		float ax = CUSTOM1.z;
		int pat = int(CUSTOM1.y + 0.5);
		if (wd.y > 0.5 && pat >= P_FLATS_FRONT && pat <= P_FLATS_END) {
			pat = P_OFFICE;
			surf = wd.y > 1.5 && wd.y < 2.5 ? S_BRICK : S_CONCRETE;
		}
		if (rf > -1.5 && abs(ax) < 2.5) {
			c0.zw = 14.4 + (c0.zw - 14.4) / rf_sy;  // (the wall's own extent, moved as its vertices were)
		} else if (dk > 1.5 && abs(ax) < 2.5) {
			float kw = dk_kw(sc.x);
			c0.xy = (c0.xy - 7.0) * kw / sc.x;
			c0.zw = 14.4 + (c0.zw - 14.4) * kw / sc.y;
		} else if (dk > -0.5 && abs(ax) < 2.5) {
			c0.zw /= rf_sy;
		} else if (abs(ax) < 2.5 && sc.y > 1.05 && c0.z > 0.12 && c0.z < 0.5) {
			c0.z /= sc.y;  // (THE FOOTING: the wall's foot moved down as its vertices were)
		}
		float seed = hash12(vec2(float(INSTANCE_ID) * 0.137 + wall.r * 7.0, wall.g * 13.0 + wall.b * 3.0));
		float u = 0.0;
		float v = 0.0;
		float fw = 1.0;
		float fh = 1.0;
		float lv = UV.y;
		if (lv > 0.5) {
			// A balcony slab or rail on storey k of the wall CUSTOM0.zw describes (local y range).
			float base = c0.z * sc.y;
			vec3 st = storeys((c0.w - c0.z) * sc.y, pat);
			if (lv > st.x - 0.5) {
				VERTEX = vec3(0.0);
			} else {
				VERTEX.y = (base + st.z + (lv - 1.0) * st.y + CUSTOM1.w) / sc.y;
			}
			u = (ax > 0.0 ? VERTEX.x - c0.x : c0.y - VERTEX.x) * sc.x;
			fw = (c0.y - c0.x) * sc.x;
			v = CUSTOM1.w;
			fh = 1.0;
		} else if (abs(ax) < 1.5) {
			u = (ax > 0.0 ? VERTEX.x - c0.x : c0.y - VERTEX.x) * sc.x;
			fw = (c0.y - c0.x) * sc.x;
			v = (VERTEX.y - c0.z) * sc.y;
			fh = (c0.w - c0.z) * sc.y;
		} else if (abs(ax) < 2.5) {
			u = (ax > 0.0 ? VERTEX.z - c0.x : c0.y - VERTEX.z) * sc.z;
			fw = (c0.y - c0.x) * sc.z;
			v = (VERTEX.y - c0.z) * sc.y;
			fh = (c0.w - c0.z) * sc.y;
		} else if (ax < 4.5) {
			bool rx = ax < 3.5;
			float sa = rx ? sc.x : sc.z;
			float sp = rx ? sc.z : sc.x;
			u = ((rx ? VERTEX.x : VERTEX.z) - c0.x) * sa;
			fw = (c0.y - c0.x) * sa;
			float run = (c0.w - c0.z) * sp;
			float rise = CUSTOM1.w * sc.y;
			fh = length(vec2(run, rise));
			v = ((rx ? VERTEX.z : VERTEX.x) - c0.z) / (c0.w - c0.z) * fh;
		} else {
			u = (VERTEX.x - c0.x) * sc.x;
			v = (VERTEX.z - c0.z) * sc.z;
			fw = (c0.y - c0.x) * sc.x;
			fh = (c0.w - c0.z) * sc.z;
		}
		// The AUTO surfaces: what this building's walls / roof are made of.
		float lum = dot(wall, vec3(0.3, 0.55, 0.15));
		bool timber = wall.r - wall.b > 0.11 && lum < 0.58;
		if (surf > S_AUTO_WALL - 0.5 && surf < S_AUTO_WALL + 0.5) {
			surf = timber ? S_WOOD_H : S_PLASTER;
		} else if (surf > S_AUTO_ROOF - 0.5 && surf < S_AUTO_ROOF + 0.5) {
			surf = (ri == 2 || ri == 3 || ri == 6 || ri == 7) ? S_CORR_ROOF : S_KAWARA;
		} else if (surf > S_AUTO_WARE - 0.5 && surf < S_AUTO_WARE + 0.5) {
			surf = seed < 0.72 ? S_CORR_WALL : S_CONCRETE;
		} else if (surf > S_AUTO_SHOP - 0.5 && surf < S_AUTO_SHOP + 0.5) {
			surf = timber ? S_WOOD_H : (seed < 0.5 ? S_TILE_CLAD : S_PLASTER);
		} else if (surf == S_CONCRETE && (pat == P_FLATS_FRONT || pat == P_FLATS_BACK || pat == P_FLATS_END) && fract(bv * 7.3) < 0.28) {
			surf = S_TILE_CLAD;  // (a tiled block: the 70s and 80s mansions)
		}
		if (part < 0.25 && surf < S_KAWARA - 0.5) {
			lum = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
		}
		fp = vec2(u, v);
		fs = vec4(fw, fh, surf, float(pat));
		if (surf == S_FLAT_ROOF) {
			lum = dot(wall, vec3(0.3, 0.55, 0.15));  // (the membrane's shade: the face's own, whatever it's tinted)
		}
		fi = vec4(seed, float(ri), lv, lum);
	}
	if (surf < 0.5 && part >= 0.66 && NORMAL.y > 0.9) {
		col = COLOR.rgb * vec3(0.43, 0.44, 0.42) * (1.0 - 0.3 * wrecked);  // (a plain flat top, the far box's: the membrane's grey)
	}
	if (surf < 0.5 && part >= 0.66 && NORMAL.y <= 0.9 && wd.y > 0.5 && wd.y < 4.5) {
		// THE LOOKS, far off (the far box): the average of its windows and walls
		col = wd.y > 3.5 ? mix(wall * 0.55, vec3(0.50, 0.58, 0.64), 0.45) : col * (wd.y < 1.5 ? 0.74 : (wd.y < 2.5 ? 0.86 : 0.68));
	}
	lp = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), rf_sy, length(MODEL_MATRIX[2].xyz));
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
#ifdef PAINTERLY
	pl_keep = pl_fade_keep(CAMERA_POSITION_WORLD);
	if (pl_keep.x >= 1.0 || pl_keep.y <= 0.0) {
		VERTEX = vec3(0.0);  // (this tier is wholly dissolved here: nothing to draw)
	}
	if (surf < 0.5 && part >= 0.25 && !(part >= 0.66 && NORMAL.y > 0.9)) {
		// A tinted face with no detail data (the far box, plain parts): the painted surface's average,
		// so a building far off is the colour its painted walls and roof are up close.
		bool own;
		vec3 ref;
		float lw = dot(wall, vec3(0.3, 0.55, 0.15));
		float s = part >= 0.66 ? ((wall.r - wall.b > 0.11 && lw < 0.58) ? S_WOOD_H : S_PLASTER) : S_KAWARA;
		if (part < 0.66 && (ri == 2 || ri == 3 || ri == 6 || ri == 7)) {
			s = S_CORR_ROOF;
		}
		int l = pl_pick(s, ri, own, ref);
		col = own ? pl_own(col, ref, PL_MEAN[l]) : pl_detail(col, PL_MEAN[l], l);
	}
#endif
}

// --- materials (all multiply into the face's colour, so every wall / roof colour still works) ---

vec3 wall_material(vec3 c, float surf, vec2 p, vec2 sz, float mpp, vec4 n, float seed) {
	float aa = mpp * 0.8;
	if (surf == S_PLASTER) {
		c *= (0.95 + (n.r - 0.5) * 0.14) * (texture(plaster_tex, p / 6.0).r / 0.473);
	} else if (surf == S_WOOD_H) {
		// Shitami: overlapping horizontal boards 0.2 m, a shadow under each board's lower edge.
		float k = clamp(1.0 - mpp * 4.0 / 0.2, 0.0, 1.0);
		float fy = fract(p.y / 0.2);
		float bi = floor(p.y / 0.2);
		float sh = 1.0 - 0.32 * smoothstep(0.78, 0.98, fy) + 0.1 * (1.0 - smoothstep(0.0, 0.1 + aa * 5.0, fy));
		float tone = 0.9 + 0.18 * hash12(vec2(bi, floor(p.x / 3.6) + seed * 31.0));
		float grain = texture(noise_tex, vec2(p.x * 0.05, p.y * 2.5)).r;
		c *= mix(1.0, sh * tone * (0.92 + 0.16 * grain), k);
	} else if (surf == S_WOOD_V) {
		float k = clamp(1.0 - mpp * 4.0 / 0.24, 0.0, 1.0);
		float fx = fract(p.x / 0.24);
		float bi = floor(p.x / 0.24);
		float sh = fx < 0.16 ? 1.08 : (fx < 0.22 ? 0.72 : 1.0);
		float tone = 0.88 + 0.2 * hash12(vec2(bi, seed * 17.0));
		float grain = texture(noise_tex, vec2(p.x * 2.5, p.y * 0.05)).r;
		c *= mix(1.0, sh * tone * (0.92 + 0.16 * grain), k);
	} else if (surf == S_CONCRETE) {
		float k = clamp(1.0 - mpp * 6.0 / 0.9, 0.0, 1.0);
		vec2 q = p / vec2(1.8, 0.9);
		vec2 f = fract(q);
		vec2 e = min(f, 1.0 - f) * vec2(1.8, 0.9);
		float joint = 1.0 - smoothstep(0.0, 0.015 + aa, min(e.x, e.y));
		vec2 th = fract(p / 0.45) - 0.5;
		float tie = 1.0 - smoothstep(0.02, 0.035 + aa, length(th * 0.45));
		float tone = 0.94 + 0.1 * hash12(floor(q) + seed * 9.0);
		c *= mix(1.0, tone * (1.0 - 0.25 * joint) * (1.0 - 0.25 * tie * clamp(0.02 / mpp, 0.0, 1.0)), k) * (0.96 + (n.r - 0.5) * 0.12);
	} else if (surf == S_CORR_WALL || surf == S_CORR_ROOF) {
		float per = 0.18;
		float k = clamp(1.0 - mpp * 3.0 / per, 0.0, 1.0);
		float rib = 0.5 + 0.5 * sin(p.x / per * 6.2832);
		float lap = 1.0 - smoothstep(0.0, 0.02 + aa, abs(fract(p.y / 2.4) - 0.5) * 2.4 - 1.17);
		c *= mix(0.97, (0.86 + 0.24 * rib) * (1.0 - 0.2 * lap), k);
		// Rust: blotches and runs down from the laps.
		float rust = smoothstep(0.6, 0.85, n.b * 0.6 + texture(noise_tex, vec2(p.x * 0.3, p.y * 0.08)).g * 0.5);
		c = mix(c, vec3(0.36, 0.2, 0.11) * (0.8 + 0.4 * n.r), rust * 0.45);
	} else if (surf == S_PREFAB) {
		float k = clamp(1.0 - mpp * 6.0 / 0.9, 0.0, 1.0);
		float fx = fract(p.x / 0.9);
		float jx = 1.0 - smoothstep(0.0, 0.012 + aa, min(fx, 1.0 - fx) * 0.9);
		float tone = 0.95 + 0.08 * hash12(vec2(floor(p.x / 0.9), seed * 5.0));
		c *= mix(1.0, tone * (1.0 - 0.35 * jx), k);
	} else if (surf == S_STONE) {
		float k = clamp(1.0 - mpp * 6.0 / 0.3, 0.0, 1.0);
		float row = floor(p.y / 0.3);
		vec2 q = vec2((p.x + row * 0.3) / 0.6, p.y / 0.3);
		vec2 f = fract(q);
		vec2 e = min(f, 1.0 - f) * vec2(0.6, 0.3);
		float mortar = 1.0 - smoothstep(0.0, 0.02 + aa, min(e.x, e.y));
		float tone = 0.86 + 0.24 * hash12(floor(q) + seed * 3.0);
		c *= mix(1.0, tone * (1.0 + 0.25 * mortar), k);
	} else if (surf == S_NAMAKO) {
		// Namako-kabe: dark square tiles set diagonally, raised white plaster joints.
		float k = clamp(1.0 - mpp * 6.0 / 0.21, 0.0, 1.0);
		vec2 q = vec2(p.x + p.y, p.x - p.y) * (0.7071 / 0.21);
		vec2 f = abs(fract(q) - 0.5);
		float j = smoothstep(0.38, 0.46, max(f.x, f.y));
		c = mix(c, mix(c, vec3(0.82, 0.81, 0.77), j), k);
	} else if (surf == S_TILE_CLAD) {
		float k = clamp(1.0 - mpp * 6.0 / 0.1, 0.0, 1.0);
		vec2 f = abs(fract(p / vec2(0.2, 0.1)) - 0.5);
		float j = smoothstep(0.38, 0.48, max(f.x * 0.5, f.y));
		c *= mix(0.97, (1.0 - 0.18 * j) * (0.95 + 0.1 * hash12(floor(p / vec2(0.2, 0.1)))), k);
	} else if (surf == S_BRICK) {
		float k = clamp(1.0 - mpp * 5.0 / 0.16, 0.0, 1.0);
		float row = floor(p.y / 0.16);
		vec2 q = vec2(p.x / 0.46 + fract(row * 0.5), p.y / 0.16);
		vec2 f = abs(fract(q) - 0.5);
		float j = smoothstep(0.40, 0.48, max(f.x * 0.92 + 0.04, f.y));
		c *= mix(1.0, mix(0.84 + 0.3 * hash12(floor(q) + seed * 3.0), 1.22, j * 0.6), k) * (0.93 + (n.r - 0.5) * 0.18);
	} else if (surf == S_AWNING) {
		float st = step(0.5, fract(p.x / 0.9));
		int ci = int(seed * 4.0);
		vec3 ac = ci == 0 ? vec3(0.62, 0.12, 0.1) : (ci == 1 ? vec3(0.1, 0.36, 0.2) : (ci == 2 ? vec3(0.12, 0.22, 0.48) : vec3(0.7, 0.42, 0.1)));
		c = mix(ac, vec3(0.86, 0.84, 0.8), st) * (0.9 + 0.1 * n.r);
	} else if (surf == S_STEEL) {
		float k = clamp(1.0 - mpp * 4.0 / 0.6, 0.0, 1.0);
		float f = fract(p.y / 0.6);
		c *= mix(1.0, 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.08, f)) + 0.08 * smoothstep(0.9, 1.0, f), k);
		float rust = smoothstep(0.62, 0.9, texture(noise_tex, vec2(p.x * 0.4, p.y * 0.06)).g);
		c = mix(c, vec3(0.38, 0.24, 0.15), rust * 0.35);
	}
	return c;
}

vec3 roof_material(vec3 c, float surf, vec2 p, vec2 sz, float mpp, vec4 n, float seed) {
	float aa = mpp * 0.8;
	if (surf == S_KAWARA) {
		float row = 0.27;
		float k = clamp(1.0 - mpp * 3.0 / row, 0.0, 1.0);
		float fy = fract(p.y / row);
		float ri = floor(p.y / row);
		float cx = p.x / 0.3;
		float fx = fract(cx);
		float pan = 0.78 + 0.3 * sin(fx * 3.1416);  // the rounded tiles
		float lip = (1.0 - 0.38 * (1.0 - smoothstep(0.0, 0.18, fy))) * (1.0 + 0.12 * smoothstep(0.85, 1.0, fy));
		float tone = 0.9 + 0.2 * hash12(vec2(ri, floor(cx)) + seed * 11.0);
		float sh = pan * lip * tone;
		// The ridge cap and the eave's end tiles.
		float ridge = 1.0 - smoothstep(0.32, 0.36 + aa, p.y);
		sh = mix(sh, 0.72 + 0.18 * sin(fract(p.x / 0.45) * 3.1416), ridge);
		float eave = smoothstep(sz.y - 0.16 - aa, sz.y - 0.12, p.y);
		sh = mix(sh, 1.15, eave);
		c *= mix(0.93, sh, k);
		// Lichen and soot in patches.
		c = mix(c, c * vec3(0.8, 0.86, 0.72), smoothstep(0.55, 0.8, n.r) * 0.6);
	} else if (surf == S_CORR_ROOF) {
		c = wall_material(c, S_CORR_WALL, vec2(p.x, p.y), sz, mpp, n, seed);
	} else if (surf == S_FLAT_ROOF) {
		float k = clamp(1.0 - mpp * 6.0 / 1.0, 0.0, 1.0);
		vec2 f = abs(fract(p) - 0.5);
		float j = smoothstep(0.47, 0.5, max(f.x, f.y));
		c *= mix(1.0, 1.0 - 0.18 * j, k) * (0.92 + (n.r - 0.5) * 0.2);
		c = mix(c, c * 0.62, smoothstep(0.62, 0.82, n.b) * 0.7);  // tar patches, old puddles
	} else {
		c = wall_material(c, surf, p, sz, mpp, n, seed);
	}
	return c;
}

// --- openings: the atlas tile at this point of the wall (if any) -------------------------------

struct Opening {
	int tile;  // -1: none
	vec4 r;  // its rect on the face (m): x0, y0, w, h (y up)
	float cov;  // how much of a bay openings cover (the far average)
	vec3 bay;  // bay width, storey height, chance a bay has one
};

Opening opening(int pat, vec2 p, vec2 sz, float seed, float lv) {
	Opening o;
	o.tile = -1;
	o.r = vec4(-10.0);
	o.cov = 0.0;
	if (pat <= 0) {
		return o;
	}
	if (pat == P_FLATS_END && sz.x > 40.0) {
		pat = P_FLATS_BACK;  // (a very wide block's end is a front like the others, windows all over it: KUNIHARA's towers)
	}
	vec3 st = storeys(sz.y, pat);
	float bw = 2.8;
	if (pat == P_FLATS_FRONT || pat == P_FLATS_BACK) {
		bw = 3.4;
	} else if (pat == P_SHOP_FRONT) {
		bw = 3.6;
	} else if (pat == P_WARE || pat == P_WARE_FRONT) {
		bw = 7.5;
	} else if (pat == P_HALL_FRONT || pat == P_HALL_BACK) {
		bw = 3.4;
	} else if (pat == P_HUT_SIDE || pat == P_HUT_FRONT) {
		bw = 3.0;
	} else if (pat == P_BARN_SIDE) {
		bw = 5.0;
	} else if (pat == P_HANGAR_SIDE) {
		bw = 6.0;
	} else if (pat == P_TOWER) {
		bw = 2.6;
	} else if (pat == P_HOUSE_SIDE || pat == P_FLATS_END || pat == P_HALL_END || pat == P_KURA_FRONT || pat == P_KURA_SIDE
			|| pat == P_BARN_FRONT || pat == P_SHED_FRONT) {
		bw = max(sz.x, 0.5);  // one bay: centred
		if (pat == P_HOUSE_SIDE && sz.x > 7.0) {
			bw = sz.x * 0.5;
		}
	}
	float nb = max(1.0, floor(sz.x / bw + 0.02));
	float m = (sz.x - nb * bw) * 0.5;
	float bi = clamp(floor((p.x - m) / bw), 0.0, nb - 1.0);
	float bx = m + bi * bw;
	float si = clamp(floor((p.y - st.z) / st.y) + 1.0, 0.0, st.x - 1.0);  // storey (0: ground)
	float sy = si < 0.5 ? 0.0 : st.z + (si - 1.0) * st.y;
	float shh = si < 0.5 ? st.z : st.y;
	float h = hash12(vec2(bi * 1.37 + seed * 41.0, si * 2.11 + seed * 7.0));
	float h2 = hash12(vec2(seed * 13.0 + 3.1, bi + si * 5.0));
	int t = -1;
	float sill = 0.9;
	float present = 1.0;
	bool last = bi > nb - 1.5;
	bool first = bi < 0.5;
	if (pat == P_HOUSE_FRONT) {
		float door = nb - 1.0;  // (under the porch: the mesh's left end, as seen from the front)
		if (si < 0.5 && abs(bi - door) < 0.5) {
			t = T_GENKAN;
			sill = 0.0;
		} else {
			t = h < 0.45 ? T_SASH : (h < 0.7 ? T_KOSHI : (h < 0.88 ? T_SASH_B : -1));
			sill = si < 0.5 ? 0.85 : 0.8;
			present = 0.88;
		}
	} else if (pat == P_HOUSE_BACK) {
		t = h < 0.35 ? T_SASH : (h < 0.6 ? T_SMALL : (h < 0.8 ? T_SASH_B : -1));
		sill = t == T_SMALL ? 1.5 : 0.85;
		if (si < 0.5 && first && seed > 0.6) {
			t = T_WOOD_DOOR;
			sill = 0.0;
		}
		present = 0.8;
	} else if (pat == P_HOUSE_SIDE) {
		t = h < 0.35 ? T_SMALL : (h < 0.6 ? T_SASH : -1);
		sill = t == T_SMALL ? 1.5 : 0.85;
		if (t == -1 && si < 0.5 && h2 < 0.35) {
			t = T_AC;
			sill = 0.2;
		}
		present = 0.55;
	} else if (pat == P_FLATS_FRONT) {
		t = T_BALC_DOOR;
		sill = 0.05;
		if (si < 0.5) {
			t = h < 0.5 ? T_BALC_DOOR : T_FLAT_WIN;
			sill = t == T_FLAT_WIN ? 0.9 : 0.05;
			if (fract(seed * 3.91) < 0.35) {
				// shops along the ground floor (a mansion over a shotengai)
				t = h < 0.35 ? T_SHOP : (h < 0.55 ? T_SHOP_B : (h < 0.72 ? T_SHOP_SHUT : (h < 0.86 ? T_NOREN : T_SHOP_CLOSED)));
				sill = 0.0;
			}
		}
	} else if (pat == P_FLATS_BACK) {
		float stair = floor(nb * 0.5);
		if (abs(bi - stair) < 0.5) {
			t = si < 0.5 ? T_STEEL_DOOR : T_SMALL;
			sill = si < 0.5 ? 0.0 : 1.6;
		} else {
			float wk = fract(seed * 5.17);  // (each block its own windows: mostly one kind or the other)
			t = h < 0.15 + 0.7 * wk ? T_FLAT_WIN : (h < 0.85 ? T_FLAT_WIN_B : T_SMALL);
			sill = t == T_SMALL ? 1.5 : 0.9;
			if (h2 < 0.3 && t != T_SMALL) {
				// an air-conditioner beside the window: the rect moved to the bay's edge
				t = p.x - bx < 0.95 ? T_AC : t;
				sill = t == T_AC ? 0.3 : sill;
			}
		}
	} else if (pat == P_FLATS_END) {
		t = h < 0.4 ? T_SMALL : -1;
		sill = 1.5;
		present = 0.4;
	} else if (pat == P_SHOP_FRONT) {
		if (si < 0.5) {
			t = h < 0.3 ? T_SHOP : (h < 0.5 ? T_SHOP_B : (h < 0.65 ? T_SHOP_SHUT : (h < 0.78 ? T_NOREN : (h < 0.9 ? T_SHOP_CLOSED : T_VENDING))));
			sill = 0.0;
		} else {
			t = h < 0.5 ? T_SASH : (h < 0.8 ? T_SASH_B : T_FLAT_WIN);
			sill = 0.8;
		}
	} else if (pat == P_WARE || pat == P_WARE_FRONT) {
		// Shutters at ground level in most bays, a steel door in some; a band of high windows.
		float hi = sz.y - 1.5;
		if (p.y > hi - 0.3 && sz.y > 6.0) {
			bw = 3.75;
			nb = max(1.0, floor(sz.x / bw));
			m = (sz.x - nb * bw) * 0.5;
			bi = clamp(floor((p.x - m) / bw), 0.0, nb - 1.0);
			bx = m + bi * bw;
			t = T_STRIP;
			sill = hi;
			sy = 0.0;
			present = 0.9;
		} else {
			t = h < 0.62 ? T_SHUTTER : (h < 0.82 ? T_STEEL_DOOR : -1);
			sill = 0.0;
			sy = 0.0;
			present = 0.8;
		}
	} else if (pat == P_HALL_FRONT || pat == P_HALL_BACK) {
		float mid = floor(nb * 0.5);
		if (pat == P_HALL_FRONT && si < 0.5 && abs(bi - mid) < 0.5) {
			t = T_HALL_DOOR;
			sill = 0.0;
		} else {
			t = T_SCHOOL;
			sill = 0.85;
		}
	} else if (pat == P_HALL_END) {
		t = si < 0.5 ? T_STEEL_DOOR : T_LOUVER;
		sill = si < 0.5 ? 0.0 : 1.4;
		present = 0.7;
	} else if (pat == P_HUT_SIDE || pat == P_HUT_FRONT) {
		float mid = floor(nb * 0.5);
		if (pat == P_HUT_FRONT && si < 0.5 && abs(bi - mid) < 0.5) {
			t = T_STEEL_DOOR;
			sill = 0.0;
		} else {
			t = h < 0.7 ? T_PREFAB_WIN : (h < 0.85 ? T_BARRED : -1);
			sill = 1.0;
			present = 0.85;
		}
	} else if (pat == P_KURA_FRONT) {
		t = si < 0.5 ? T_KURA_DOOR : T_KURA_WIN;
		sill = si < 0.5 ? 0.0 : 1.0;
	} else if (pat == P_KURA_SIDE) {
		t = si > 0.5 && h < 0.6 ? T_KURA_WIN : -1;
		sill = 1.0;
		present = 0.6;
	} else if (pat == P_BARN_FRONT) {
		t = T_BARN_DOOR;
		sill = 0.0;
		if (p.y > 4.0) {
			t = T_WOOD_DOOR;  // the hayloft
			sill = min(6.4, sz.y - 2.0);
		}
	} else if (pat == P_BARN_SIDE) {
		t = h < 0.6 ? T_LOUVER : -1;
		sill = 3.6;
		present = 0.6;
	} else if (pat == P_SHED_FRONT) {
		t = seed < 0.5 ? T_WOOD_DOOR : T_GARAGE;
		sill = 0.0;
	} else if (pat == P_HANGAR_SIDE) {
		t = h < 0.75 ? T_STRIP : T_LOUVER;
		sill = sz.y - 2.2;
		sy = 0.0;
		present = 0.9;
	} else if (pat == P_TOWER) {
		t = si < 0.5 && first ? T_STEEL_DOOR : (h < 0.8 ? T_FLAT_WIN : -1);
		sill = t == T_STEEL_DOOR ? 0.0 : 1.0;
	}
	o.bay = vec3(bw, shh, present);
	if (t < 0) {
		o.cov = 0.0;
		return o;
	}
	vec2 ts = TILE[t];
	if (t == T_SHUTTER) {
		ts = vec2(min(4.6, bw - 1.4), min(4.4, sz.y - 2.2));
	} else if (t == T_SHOP || t == T_SHOP_B || t == T_SHOP_SHUT || t == T_SHOP_CLOSED) {
		ts = vec2(bw - 0.4, min(2.3, shh - 0.65));
	} else if (t == T_BARN_DOOR) {
		ts = vec2(min(5.0, sz.x * 0.45), min(4.4, sz.y * 0.75));
	} else if (t == T_STRIP && pat == P_HANGAR_SIDE) {
		ts = vec2(bw - 1.0, 1.0);
	}
	float x0 = bx + (bw - ts.x) * 0.5;
	if (t == T_AC) {
		x0 = bx + 0.1;
	}
	o.tile = t;
	o.r = vec4(x0, sy + sill, ts.x, ts.y);
	o.cov = ts.x * ts.y / (bw * shh) * present;
	return o;
}

vec4 atlas(int t, vec2 uv, vec2 dx, vec2 dy) {
	vec2 cell = vec2(float(t % 8), float(t / 8));
	vec2 q = (cell + vec2(uv.x, 1.0 - uv.y) * (62.0 / 64.0) + 1.0 / 64.0) * vec2(0.125, 0.25);
	return textureGrad(facade, q, dx * vec2(0.125, -0.25), dy * vec2(0.125, -0.25));
}

// --- THE LOOKS (the Developer 2026-12-14: "currently they are all grey concrete apartment buildings, maybe some sleeker glass buildings?") ---

// A line w m wide every `per` m at x, its edge softened over mpp m; its own average once it's too fine to draw.
float rule(float x, float per, float w, float mpp) {
	float d = abs(fract(x / per + 0.5) - 0.5) * per;
	float l = clamp((w * 0.5 + mpp * 0.5 - d) / mpp, 0.0, 1.0) * min(w / mpp, 1.0);
	return mix(l, w / per, smoothstep(0.25, 0.6, mpp / per));
}

// What a pane of glass shows along the reflected ray r (world): the sky over the far side of the street's roofs. In the albedo, so the
// weather and the hour light it as they do everything else.
vec3 in_the_glass(vec3 r) {
	float q = r.x / (abs(r.x) + abs(r.z) + 0.001) * 7.0 + (r.z > 0.0 ? 40.0 : 0.0);
	float top = 0.03 + 0.17 * hash12(vec2(floor(q), 3.7));
	vec3 sky = mix(vec3(0.74, 0.79, 0.82), vec3(0.30, 0.45, 0.62), clamp(r.y * 1.5, 0.0, 1.0));
	vec3 town = vec3(0.30, 0.31, 0.31) * (0.75 + 0.5 * hash12(vec2(floor(q), 9.1)));
	return mix(town, sky, smoothstep(top - 0.015, top + 0.015, r.y));
}

// An office's, a brick block's or a glass tower's wall at p (m) of a face sz: c its wall there, tint the wall's own colour, nw the face's
// normal and vw the way the eye looks (world), mp metres a pixel across and up. Everything from a few rules and one hash a pane.
vec3 looks(vec3 c, vec3 tint, float sty, vec2 p, vec2 sz, vec2 mp, float seed, vec3 nw, vec3 vw) {
	float glassy = step(3.5, sty);
	float kind = floor(fract(seed * 11.3) * 3.0);  // (three of each)
	float lobby = glassy > 0.5 ? 5.2 : 4.2;
	float sh = glassy > 0.5 ? 3.9 : (sty < 1.5 ? 3.7 : (sty < 2.5 ? 3.3 : 3.8));
	float n = max(1.0, floor((sz.y - lobby) / sh));
	sh = (sz.y - lobby) / n;
	float y = p.y - lobby;
	float fy = y - floor(y / sh) * sh;
	bool ground = p.y < lobby;
	float pw = glassy > 0.5 ? 1.5 : (sty < 1.5 ? 1.6 : (sty < 2.5 ? 3.1 : 3.4));  // (a pane, or a bay)
	float nb = max(1.0, floor(sz.x / pw + 0.5));
	pw = sz.x / nb;
	float fx = p.x - floor(p.x / pw) * pw;
	vec2 cell = vec2(floor(p.x / pw), ground ? -1.0 : floor(y / sh));
	float h = hash12(cell * vec2(1.31, 2.17) + seed * 37.0);
	float fine = 1.0 - smoothstep(0.2, 0.7, max(mp.x / pw, mp.y / sh));  // (a pane still bigger than a pixel or two)
	// the glass: its own tint, darker looking in, the sky and the street in it, each pane a hair out of true with the next
	vec3 nn = normalize(nw + vec3(h - 0.5, fract(h * 7.3) - 0.5, fract(h * 13.7) - 0.5) * 0.035 * fine);
	vec3 r = reflect(vw, nn);
	float f = 1.0 - clamp(dot(-vw, nw), 0.0, 1.0);
	f = (glassy > 0.5 ? 0.34 : 0.24) + (glassy > 0.5 ? 0.5 : 0.6) * f * f * f;
	vec3 deep = glassy > 0.5 ? tint * 0.36 : vec3(0.10, 0.125, 0.14);
	deep *= 0.8 + 0.4 * h * fine;
	if (h > 0.87) {
		deep = mix(deep, vec3(0.46, 0.45, 0.41), 0.45 * fine);  // (blinds down, a lit office)
	}
	vec3 g = mix(deep, in_the_glass(r) * (glassy > 0.5 ? mix(vec3(1.0), tint * 1.9, 0.45) : vec3(1.0)), f);
	g += vec3(1.0, 0.93, 0.8) * beta_sun.w * pow(max(dot(r, beta_sun.xyz), 0.0), 260.0) * (glassy > 0.5 ? 3.0 : 1.2);
	if (glassy > 0.5) {
		vec3 metal = vec3(0.60, 0.62, 0.63);
		if (ground) {
			// the lobby: set back in shadow behind its columns, a pale canopy edge over it
			vec3 lob = mix(vec3(0.09, 0.10, 0.105), g, 0.3) * (0.6 + 0.4 * p.y / lobby);
			lob = mix(lob, metal * 0.9, rule(p.x + 1.0, 6.0, 0.9, mp.x));
			return mix(lob, metal, smoothstep(lobby - 0.75 - mp.y, lobby - 0.75, p.y));
		}
		vec3 w = g;
		if (kind < 0.5) {  // a band at each floor, fine mullions
			float band = 1.0 - smoothstep(1.0 - mp.y, 1.0 + mp.y, fy);
			band = mix(band, 1.0 / sh, smoothstep(0.25, 0.6, mp.y / sh));
			w = mix(w, mix(tint * 0.55, g, 0.35), band * 0.85);
			w = mix(w, metal * 0.75, max(rule(p.x, pw, 0.08, mp.x), rule(y, sh, 0.1, mp.y)) * 0.8);
		} else if (kind < 1.5) {  // pale fins all the way up
			w = mix(w, metal * 0.6, rule(y, sh, 0.16, mp.y) * 0.8);
			w = mix(w, metal * 1.12, rule(p.x, pw * 2.0, 0.34, mp.x));
		} else {  // sheer: a joint every pane, a dark floor for the plant a third and two thirds up
			w = mix(w, tint * 0.22, max(rule(p.x, pw, 0.05, mp.x), rule(y, sh, 0.07, mp.y)) * 0.8);
			float fl = floor(y / sh);
			if (n > 9.0 && (abs(fl - floor(n * 0.36)) < 0.5 || abs(fl - floor(n * 0.7)) < 0.5)) {
				w = mix(vec3(0.17, 0.18, 0.19), vec3(0.27, 0.28, 0.29), rule(y, 0.45, 0.2, mp.y));
			}
		}
		return mix(w, metal, smoothstep(sz.y - 0.5 - mp.y, sz.y - 0.5, p.y));
	}
	float in_x;
	float in_y;
	vec2 rev = vec2(0.0);  // (how deep the window sits: its shadow at the head and one side)
	if (ground) {
		// the ground floor: shop and office glass between the piers
		in_x = min(fx, pw - fx) - (sty < 1.5 ? 0.12 : 0.4);
		in_y = min(p.y - 0.45, lobby - 0.9 - p.y);
		rev = vec2(0.15, 0.5);
	} else if (sty < 1.5) {  // ribbon windows
		in_x = min(fx, pw - fx) - 0.05;
		in_y = min(fy - 1.0, sh - 0.75 - fy);
		rev = vec2(0.0, 0.22);
	} else if (sty < 2.5) {  // punched windows, every other block's in pairs
		float x2 = kind < 1.5 ? fx : abs(fx - pw * 0.5) * 2.0 * 0.94;
		in_x = min(x2, pw - x2) - (kind < 1.5 ? 0.75 : 0.42);
		in_y = min(fy - 0.85, sh - 0.55 - fy);
		rev = vec2(0.12, 0.16);
	} else {  // a deep grid
		in_x = min(fx, pw - fx) - 0.42;
		in_y = min(fy - 0.45, sh - 0.38 - fy);
		rev = vec2(0.42, 0.6);
	}
	float win = clamp(in_x / mp.x + 0.5, 0.0, 1.0) * clamp(in_y / mp.y + 0.5, 0.0, 1.0);
	vec3 wg = g * (1.0 - 0.6 * clamp(1.0 - (sh - fy) / (0.75 + rev.y), 0.0, 1.0) * fine);
	if (rev.y > 0.0) {
		float head = ground ? lobby - 0.9 - p.y : (sty < 1.5 ? sh - 0.75 - fy : (sty < 2.5 ? sh - 0.55 - fy : sh - 0.38 - fy));
		wg *= 1.0 - 0.55 * (1.0 - smoothstep(rev.y * 0.8, rev.y + mp.y, head)) * fine;
	}
	if (rev.x > 0.0) {
		wg *= 1.0 - 0.4 * (1.0 - smoothstep(rev.x * 0.8, rev.x + mp.x, in_x)) * step(fx, pw * 0.5) * fine;
	}
	float avg = ground ? 0.6 : (sty < 1.5 ? 0.5 : (sty < 2.5 ? 0.28 : 0.58));
	win = mix(avg, win, fine);
	vec3 w = c;
	if (sty > 1.5 && sty < 2.5) {  // the brick's pale sills, floor bands and cornice
		float pale = max(rule(y, sh * (kind < 0.5 ? 1.0 : 4.0), 0.32, mp.y), smoothstep(sz.y - 1.1 - mp.y, sz.y - 1.1, p.y));
		pale = max(pale, (1.0 - win) * step(fy, 0.85) * step(0.62, fy) * step(-0.12, in_x) * fine);
		w = mix(w, vec3(0.66, 0.62, 0.54) * (c.r + c.g + c.b) / max(tint.r + tint.g + tint.b, 0.1), pale * 0.85);
	} else if (sty < 1.5) {  // the ribbon's bands: panel joints, a pale lip
		w *= 1.0 - 0.22 * rule(p.x, pw * 3.0, 0.06, mp.x);
	}
	return mix(w, wg, win);
}

// --- THE BIG BLOCKS COME APART (the Developer 2026-12-14: "add in destructability or damage modelling for them, but check its cheap"): the
// facade blown open where the building's wounds are, its floors, rooms and broken slab ends worked out along the eye's ray behind the
// wall: no mesh, no draw. Only a hurt building's pixels come here. -----------------------------------------------------------------

// Broken concrete at p (m): blocks of every size and tone, dark between; a stump of wall standing in it plain, stained (the mounds and
// rims BuildingWounds lays: style 5).
vec3 rubble(vec3 c, vec3 p) {
	vec2 q = (p.xz + vec2(p.y * 0.8, p.y * 0.6)) / 1.3;
	vec2 i = floor(q);
	vec2 f = fract(q);
	float d1 = 9.0;
	float d2 = 9.0;
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + vec2(hash12(i + g), hash12(i + g + 17.3)) - f;
			float t = hash12(i + g + 5.1) * 1.6 - 0.8;
			float d = max(abs(r.x + r.y * t), abs(r.y - r.x * t));
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = i + g;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float h = hash12(id + 3.3);
	vec3 tone = h > 0.93 ? vec3(1.0, 0.76, 0.64) : vec3(0.66 + 0.7 * h);
	float n = texture(noise_tex, q * 0.6).r;
	vec3 gn = cross(dFdx(p), dFdy(p));
	float lie = smoothstep(0.3, 0.6, abs(gn.y) / max(length(gn), 1e-9));  // (how flat it lies)
	float wall = 0.62 + 0.75 * texture(noise_tex, vec2(p.x + p.z, p.y * 0.35) * 0.11).r;
	return c * mix(vec3(wall), tone * mix(0.55, 1.0, smoothstep(0.0, 0.25, d2 - d1)), lie) * (0.75 + 0.5 * n);
}

vec3 wounded(vec3 c, vec3 rw, bool flat_top) {
	int s = int(wd.x + 0.5);
	vec4 k = texelFetch(wounds, ivec2(s, 4), 0);
	vec3 rd = vec3(rw.x * k.z - rw.z * k.w, rw.y, rw.x * k.w + rw.z * k.z);
	vec2 q = flat_top ? lp.xz : vec2(lp.x + lp.z, lp.y);
	float n1 = textureLod(noise_tex, q * 0.035, 1.0).r;
	float n2 = texture(noise_tex, q * 0.17).r;
	float e = 1000.0;
	vec4 w = vec4(0.0);
	float soot = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 o = texelFetch(wounds, ivec2(s, i), 0);
		if (o.w <= 0.0) {
			continue;
		}
		vec3 d = lp - o.xyz;
		float ee = length(d) - o.w;
		soot = max(soot, (1.0 - smoothstep(o.w * 0.45, o.w * 1.15, length(d.xz))) * smoothstep(-o.w * 0.5, o.w * 0.5, d.y) * (1.0 - smoothstep(o.w, o.w * 3.4, d.y)));
		if (ee < e) {
			e = ee;
			w = o;
		}
	}
	if (flat_top && k.y < 0.0) {
		// its top gone: the broken floor it ends on now
		return rubble(vec3(0.30, 0.285, 0.265), lp) * (0.6 + 0.8 * n1);
	}
	e += (n1 - 0.5) * (1.5 + w.w * 0.9) + (n2 - 0.5) * 1.5;
	if (e < 0.0) {
		float sh = max(abs(k.y), 2.5);
		float y = lp.y - k.x;
		float fy = y - floor(y / sh) * sh;
		float core = w.w * 0.6;
		vec3 conc = vec3(0.46, 0.44, 0.41) * (0.6 + 0.75 * n2);
		if (fy < 0.4 && e > -core * 0.55) {
			return conc * (1.0 - 0.45 * step(0.8, fract(q.x * 2.3)));  // (a slab's broken end, its bars)
		}
		rd.y = abs(rd.y) < 0.001 ? 0.001 : rd.y;
		float tf = rd.y < 0.0 ? (0.4 - fy) / rd.y : (sh - fy) / rd.y;
		tf = max(tf, 0.0);
		if (length(lp + rd * tf - w.xyz) < core * (0.8 + 0.5 * n1)) {
			tf += sh / abs(rd.y);  // (that floor's down: on to the next)
		}
		vec3 oc = lp - w.xyz;
		float b = dot(oc, rd);
		float rr = w.w * 1.1 + 6.0;
		float tb = -b + sqrt(max(b * b - dot(oc, oc) + rr * rr, 0.0));
		// the rooms' walls, every 5.6 m
		vec2 rh = vec2(abs(rd.x) < 0.001 ? 0.001 : rd.x, abs(rd.z) < 0.001 ? 0.001 : rd.z);
		vec2 tw = ((floor(lp.xz / 5.6 + 0.03 * sign(rh)) + step(vec2(0.0), rh)) * 5.6 - lp.xz) / rh;
		tw += step(tw * abs(rh), vec2(2.2)) * 5.6 / abs(rh);
		float tr = min(tw.x, tw.y);
		if (length(lp + rd * tr - w.xyz) < core) {
			tr = 1000.0;
		}
		float t = min(min(tf, tb), tr);
		vec3 hp = lp + rd * t;
		vec3 ic;
		if (t == tf) {
			ic = rd.y < 0.0 ? conc * 0.8 : vec3(0.17, 0.165, 0.155);
		} else if (t == tr) {
			float rm = hash12(floor(hp.xz / 5.6 + 0.01) + floor((hp.y - k.x) / sh) * 3.1);
			float up = fract((hp.y - k.x) / sh);
			ic = mix(vec3(0.36, 0.33, 0.28), vec3(0.23, 0.26, 0.26), step(0.55, rm)) * (0.45 + 0.4 * rm) * (0.55 + 0.6 * texture(noise_tex, vec2(hp.x + hp.z, hp.y) * 0.13).r) * (1.0 - 0.45 * up);
			ic *= 1.0 - 0.8 * step(abs(fract((hp.x + hp.z) / 5.6 + rm) - 0.5), 0.1) * step(up, 0.6);  // (a doorway)
		} else {
			ic = vec3(0.12, 0.11, 0.10) * (0.5 + n2);
		}
		return ic * exp(-t * 0.15) * (0.75 + 0.35 * n1);
	}
	// round it: the broken edge, cracked panes or bare concrete, scorched; soot up the wall over it
	if (e < 0.4) {
		return vec3(0.47, 0.45, 0.42) * (0.55 + 0.8 * n2);
	}
	if (wd.y > 3.5 && !flat_top) {
		// (whole panes out round it, more the nearer: each by how far its own middle is)
		float sh = max(abs(k.y), 2.5);
		float pw = fs.x / max(1.0, floor(fs.x / 1.5 + 0.5));
		vec2 cell = vec2(floor(fp.x / pw), floor((lp.y - k.x) / sh));
		vec2 ax = dFdx(fp);
		vec2 ay = dFdy(fp);
		float det = ax.x * ay.y - ax.y * ay.x;
		vec3 along = abs(det) > 1e-9 ? (dFdx(lp) * ay.y - dFdy(lp) * ax.y) / det : vec3(0.0);
		vec3 mid = lp + along * ((cell.x + 0.5) * pw - fp.x);
		mid.y = k.x + (cell.y + 0.5) * sh;
		float lost = hash12(cell * vec2(1.7, 2.3) + floor(wd.x) * 0.37);
		if (cell.y > -0.5 && lost > (length(mid - w.xyz) - w.w) / (w.w * 1.1 + 4.0)) {
			c = vec3(0.028, 0.03, 0.032) * (0.6 + 0.9 * lost) * (1.0 + 0.5 * n2);
		}
	}
	c *= mix(0.42, 1.0, smoothstep(0.3, 1.5 + w.w * 0.55, e + (n2 - 0.5) * 2.0));
	return c * (1.0 - 0.72 * soot * clamp(0.35 + 1.1 * n1, 0.0, 1.0));
}

void fragment() {
	vec3 c = col;
	float surf = fs.z;
	if (surf > 0.5) {
		vec2 p = fp;
		vec2 sz = fs.xy;
		vec2 dpx = dFdx(p);
		vec2 dpy = dFdy(p);
		float mpp = max(max(abs(dpx.x), abs(dpy.x)), max(abs(dpx.y), abs(dpy.y))) + 1e-4;  // metres per pixel
		float seed = fi.x;
		float near_k = clamp(2.0 - 2.0 * dist / detail_far, 0.0, 1.0);
		bool roof = surf > S_KAWARA - 0.5 && surf < S_FLAT_ROOF + 0.5;
		vec4 n = vec4(0.5);
#ifdef PAINTERLY
		bool own;
		vec3 ref;
		int pl = pl_pick(surf, int(fi.y + 0.5), own, ref);
		if (pl >= 0) {
			// The painted surface (mipmapped all the way out: it settles to its own average, no detail
			// popping in or out). Walls read with v up, roofs down the slope; each building's offset.
			vec2 uv = (roof ? p : vec2(p.x, -p.y)) / PL_TILE[pl] + vec2(seed * 3.7, 0.0);
			vec3 t = texture(pl_tex, vec3(uv, float(pl))).rgb;
			vec3 base = c;
			c = own ? pl_own(base, ref, t) : pl_detail(base, t, pl);
			int pat = int(fs.w + 0.5);
			float kd = clamp(1.6 - mpp * 10.0, 0.0, 1.0);  // (small things fade out under ~0.1 m a pixel)
			if (surf == S_PREFAB && kd > 0.0) {
				float fx = fract(p.x / 0.9);
				c *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.015 + mpp, min(fx, 1.0 - fx) * 0.9)) * kd;
			}
			if (surf == S_PLASTER && pat >= P_HOUSE_FRONT && pat <= P_HOUSE_SIDE && kd > 0.0) {
				// A Japanese house's pale plaster between dark timber: a board skirt along the foot of
				// the wall, a post at each corner.
				float skirt = 1.0 - smoothstep(0.82, 0.86 + mpp, p.y);
				float post = 1.0 - smoothstep(0.13, 0.15 + mpp, min(p.x, sz.x - p.x));
				vec3 dark = pl_own(base, REF_PLASTER, texture(pl_tex, vec3(vec2(p.x, -p.y) / PL_TILE[L_SHITAMI], float(L_SHITAMI))).rgb);
				vec3 postc = pl_own(base, REF_PLASTER, texture(pl_tex, vec3(vec2(p.x * 0.4, -p.y) / PL_TILE[L_BOARDS], float(L_BOARDS))).rgb * 0.42);
				c = mix(c, dark, skirt * kd);
				c = mix(c, postc, post * kd);
			}
		} else if (near_k > 0.0) {
			n = texture(noise_tex, p * 0.5 + vec2(seed * 7.13, seed * 3.31));
			vec3 m = roof ? roof_material(c, surf, p, sz, mpp, n, seed) : wall_material(c, surf, p, sz, mpp, n, seed);
			if (surf == S_RAIL) {
				m = c;
			}
			c = mix(c, m, near_k);
		}
#else
		if (near_k > 0.0) {
			n = texture(noise_tex, p * 0.5 + vec2(seed * 7.13, seed * 3.31));
			vec3 m = roof ? roof_material(c, surf, p, sz, mpp, n, seed) : wall_material(c, surf, p, sz, mpp, n, seed);
			if (surf == S_RAIL) {
				m = c;
			}
			c = mix(c, m, near_k);
		}
#endif
		if (surf == S_FLAT_ROOF) {
			// FLAT ROOFS (the Developer 2026-11-12: "hunt down any crude or non textured areas, e.g. tops of some buildings"): a grey
			// membrane, not the wall's paint: its laps every 2 m, damp patches and stains, a darker gutter round the edge.
			float shade = dot(col, vec3(0.3, 0.55, 0.15)) / max(fi.w, 0.05);
			vec3 mem = mix(vec3(0.47, 0.47, 0.45), vec3(0.39, 0.42, 0.40), fract(seed * 4.1)) * shade;
			mem *= 0.88 + 0.24 * texture(noise_tex, p * 0.11 + vec2(seed * 3.0, seed * 1.7)).r;
			float sx = min(fract(p.x / 2.0), 1.0 - fract(p.x / 2.0)) * 2.0;
			mem *= 1.0 - 0.16 * (1.0 - smoothstep(0.04, 0.04 + mpp, sx)) * clamp(0.06 / mpp, 0.0, 1.0);
			float e = min(min(p.x, sz.x - p.x), min(p.y, sz.y - p.y));
			mem *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.9, e));
			mem *= 1.0 - 0.2 * smoothstep(0.55, 0.8, texture(noise_tex, p * 0.03 + vec2(seed, seed * 2.3)).g);
			c = mem;
		}
		vec3 wall_c = c;
		if (!roof) {
			int pat = int(fs.w + 0.5);
			if (surf == S_RAIL) {
				// A balcony rail: the rail tile in every 1.8 m, futons and washing on some.
				float bi = floor(p.x / 1.8);
				int t = hash12(vec2(bi, fi.z * 3.0 + seed * 19.0)) < 0.22 ? T_RAIL_LAUNDRY : T_RAIL;
				vec2 uv = vec2(fract(p.x / 1.8), clamp(p.y / 1.0, 0.0, 1.0));
				vec4 tx = atlas(t, uv, dpx / vec2(1.8, 1.0), dpy / vec2(1.8, 1.0));
				c = mix(c, tx.rgb, tx.a * clamp(1.0 - (mpp - 0.3) * 2.0, 0.6, 1.0));
			} else if (pat == P_VSIGN || pat == P_BILLBOARD) {
				// THE CITY'S DECOR: a hanging sign or an advert from the ads atlas over the whole face, the building's own pick.
				vec2 su = clamp(p / max(sz, vec2(0.01)), 0.0, 1.0);
				vec2 q;
				if (pat == P_VSIGN) {
					float si = floor(fract(bv * 5.9) * 16.0);
					q = vec2(0.5 + mod(si, 8.0) * 0.0625 + su.x * 0.0625, floor(si / 8.0) * 0.5 + (1.0 - su.y) * 0.5);
				} else {
					float bi = floor(fract(bv * 3.3) * 8.0);
					q = vec2(mod(bi, 2.0) * 0.25 + su.x * 0.25, floor(bi / 2.0) * 0.25 + (1.0 - su.y) * 0.25);
				}
				vec4 tx = texture(ads, q);
				c = mix(c, tx.rgb, tx.a);
			} else if (pat >= P_OFFICE) {
				vec3 fv = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
				fv = dot(fv, VERTEX) > 0.0 ? -fv : fv;
				vec2 mp = max(abs(vec2(dpx.x, dpx.y)), abs(vec2(dpy.x, dpy.y))) + 1e-4;
				c = looks(c, col, pat == P_GLASS ? 4.0 : wd.y, p, sz, mp, bv, (INV_VIEW_MATRIX * vec4(fv, 0.0)).xyz, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz);
			} else if (pat > 0) {
				Opening o = opening(pat, p, sz, seed, fi.z);
				vec2 uv = (p - o.r.xy) / o.r.zw;
				float far_k = smoothstep(0.18, 0.45, mpp / min(o.bay.x, o.bay.y));
				if (o.tile >= 0 && far_k < 1.0) {
					// Inset: a shadow along the top and left inside the frame, a lit sill below.
					float aa = mpp;
					float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
					if (inside > 0.0) {
						vec4 tx = atlas(o.tile, uv, dpx / o.r.zw, dpy / o.r.zw);
						vec3 tc = tx.rgb;
						float top = 1.0 - smoothstep(0.0, 0.07 + aa, o.r.y + o.r.w - p.y);
						float left = 1.0 - smoothstep(0.0, 0.05 + aa, p.x - o.r.x);
						tc *= 1.0 - 0.45 * max(top, left) * step(0.5, tx.a);
						c = mix(c, mix(c, tc, tx.a), 1.0 - far_k);
					} else if (p.y < o.r.y && p.y > o.r.y - 0.07 && p.x > o.r.x - 0.06 && p.x < o.r.x + o.r.z + 0.06 && o.tile != T_AC && o.r.y > 0.3) {
						c = mix(c, c * 1.18 + 0.03, (1.0 - far_k) * clamp(0.06 / mpp, 0.0, 1.0));  // the sill
					}
					// Rain streaks running down from the sill.
#ifdef PAINTERLY
					if (false) {  // (painterly: clean painted walls)
#else
					if (near_k > 0.0 && p.x > o.r.x && p.x < o.r.x + o.r.z && p.y < o.r.y && p.y > o.r.y - 1.3 && o.r.y > 0.4) {
#endif
						float s = texture(noise_tex, vec2(p.x * 0.9 + seed * 3.0, p.y * 0.2)).g;
						c *= 1.0 - 0.22 * smoothstep(0.45, 0.8, s) * (1.0 - (o.r.y - p.y) / 1.3) * near_k;
					}
				}
				if (far_k > 0.0) {
					// Too small to draw: the average of the openings over the wall instead.
					vec4 avg = textureLod(facade, (vec2(float(o.tile % 8), float(o.tile / 8)) + 0.5) * vec2(0.125, 0.25), 6.0);
					float cov = o.tile >= 0 ? o.cov : 0.0;
					c = mix(c, mix(wall_c, avg.rgb, clamp(cov, 0.0, 0.6)), far_k);
				}
				// Signs: shops over the shop front, warehouses high on the front, the hall over its door.
				if (pat == P_SHOP_FRONT || pat == P_WARE_FRONT || pat == P_HALL_FRONT || pat == P_ROOF_SIGN) {
					vec4 sr;
					float si = 0.0;
					if (pat == P_ROOF_SIGN) {
						sr = vec4(0.15, 0.15, sz.x - 0.3, sz.y - 0.3);
						si = floor(fract(bv * 3.7) * 8.0);
					} else if (pat == P_SHOP_FRONT) {
						sr = vec4(0.4, 2.8, sz.x - 0.8, min(0.6, (sz.x - 0.8) / 7.0));
						si = floor(seed * 8.0);
					} else if (pat == P_WARE_FRONT) {
						float w = min(sz.x * 0.5, 9.0);
						sr = vec4((sz.x - w) * 0.5, sz.y - 2.6, w, w / 8.0);
						si = 8.0 + floor(fract(seed * 7.7) * 4.0);
					} else {
						sr = vec4(sz.x * 0.5 - 2.4, 2.45, 4.8, 0.6);
						si = 12.0 + floor(fract(seed * 5.3) * 2.0);
					}
					vec2 su = (p - sr.xy) / sr.zw;
					if (su.x > 0.0 && su.x < 1.0 && su.y > 0.0 && su.y < 1.0 && sr.z > 1.0 && sz.y > sr.y + sr.w) {
						vec2 q = vec2(su.x, (si + 1.0 - su.y) / 16.0);
						vec4 tx = textureGrad(signs, q, dpx / sr.zw * vec2(1.0, -1.0 / 16.0), dpy / sr.zw * vec2(1.0, -1.0 / 16.0));
						c = mix(c, tx.rgb, tx.a * (1.0 - 0.5 * far_k));
					}
				}
			}
			// THE BLOCKS, VARIED (the Developer 2026-11-12: "make them a bit more distinct so its not the same tower block everywhere"):
			// by the block's own variety, a band at each floor's slab (pale or dark), a painted crown under the parapet, and on the
			// end walls a tall stripe of colour (the danchi's painted ends). Lit as the wall is (its baked shade kept).
			if ((pat == P_FLATS_FRONT || pat == P_FLATS_BACK || pat == P_FLATS_END) && sz.y > 4.0 && surf != S_RAIL) {
				vec3 stn = storeys(sz.y, pat);
				float shade = dot(col, vec3(0.3, 0.55, 0.15)) / max(fi.w, 0.05);
				float b1 = fract(bv * 5.31);
				float b2 = fract(bv * 9.17);
				vec3 acc = b2 < 0.17 ? vec3(0.30, 0.47, 0.50) : (b2 < 0.33 ? vec3(0.72, 0.56, 0.26) : (b2 < 0.5 ? vec3(0.56, 0.26, 0.19)
					: (b2 < 0.67 ? vec3(0.27, 0.36, 0.55) : (b2 < 0.83 ? vec3(0.36, 0.50, 0.33) : vec3(0.86, 0.81, 0.69)))));
				acc = mix(vec3(dot(acc, vec3(0.3, 0.55, 0.15))), acc, 0.7) * shade;  // (weathered paint, not poster colours)
				// (painted on the wall, not over it, the Developer 2026-11-16 "poorly or unpainted texture sections": the stripes and crowns
				// read as flat colour; now they carry the wall's own grain and stains under the paint)
				acc *= (0.84 + 0.3 * texture(noise_tex, p * 0.45 + vec2(seed * 7.13, seed * 3.31)).r) * (0.88 + 0.24 * texture(noise_tex, p * 0.06 + vec2(seed, seed * 2.3)).g);
				if (b1 < 0.5 && p.y > stn.z - 0.2) {
					float fy = mod(p.y - stn.z + 0.12, stn.y);
					float band = 1.0 - smoothstep(0.26, 0.26 + mpp, fy);
					c = mix(c, b1 < 0.22 ? wall_c * 1.3 + 0.03 : wall_c * 0.62, band * 0.85);
				}
				if (b2 < 0.5 && pat != P_FLATS_END && p.y > sz.y - 0.9) {
					c = mix(c, acc, 0.9);
				}
				if (pat == P_FLATS_END && b2 > 0.3) {
					float x = abs(p.x / max(sz.x, 0.1) - 0.5);
					c = mix(c, acc, (1.0 - smoothstep(0.13, 0.13 + mpp / max(sz.x, 0.1), x)) * step(stn.z, p.y) * 0.9);
				} else if (pat == P_FLATS_END && fract(bv * 17.3) < 0.7 && sz.x > 6.0 && sz.y > 9.0) {
					// THE CITY'S DECOR: an advert painted up the end wall, weathered into it (the wall's own light).
					float mw = min(sz.x * 0.8, 14.0);
					vec2 r0 = vec2((sz.x - mw) * 0.5, sz.y - 1.4 - mw * 0.5);
					vec2 su = (p - r0) / vec2(mw, mw * 0.5);
					if (su.x > 0.0 && su.x < 1.0 && su.y > 0.0 && su.y < 1.0) {
						float bi = floor(fract(bv * 23.1) * 8.0);
						vec4 tx = texture(ads, vec2(mod(bi, 2.0) * 0.25 + su.x * 0.25, floor(bi / 2.0) * 0.25 + (1.0 - su.y) * 0.25));
						c = mix(c, tx.rgb * shade * (0.8 + 0.2 * n.r), 0.88 * tx.a);
					}
				}
			}
			// Grime: dirt up from the ground, a shadow under the eaves, streaks down from the top.
#ifdef PAINTERLY
			if (surf != S_RAIL && surf != S_AWNING && surf != S_GLASS) {
				// Soft painted grounding and a shade under the eaves (no streaks: the reference's walls are clean).
				float g = (1.0 - smoothstep(0.0, 1.2, p.y)) * 0.16 + smoothstep(sz.y - 0.7, sz.y, p.y) * 0.14;
				c *= (1.0 - g) * (0.95 + 0.08 * clamp(p.y / max(sz.y, 0.1), 0.0, 1.0));
			}
			if (false) {
				float s = 0.0;
#else
			if (near_k > 0.0 && surf != S_RAIL && surf != S_AWNING && surf != S_GLASS) {
				float s = texture(noise_tex, vec2(p.x * 0.6 + seed * 5.7, p.y * 0.12)).g;
#endif
				float g = (1.0 - smoothstep(0.0, 0.9, p.y)) * (0.18 + 0.25 * n.r);
				g += smoothstep(sz.y - 0.6, sz.y, p.y) * 0.16;
				g += smoothstep(0.55, 0.85, s) * 0.18 * smoothstep(0.3, 1.0, p.y / max(sz.y, 0.1));
				c *= 1.0 - clamp(g, 0.0, 0.5) * near_k;
			}
#ifdef PAINTERLY
		} else {
			// Roofs: a soft darkening toward the eaves.
			c *= 1.0 - smoothstep(sz.y * 0.5, sz.y, p.y) * 0.1;
		}
		if (false) {
		} else if (false) {
#else
		} else if (near_k > 0.0) {
#endif
			// Roofs: streaks down the slope, soot and moss toward the eaves.
			float s = texture(noise_tex, vec2(p.x * 0.5 + seed * 2.3, p.y * 0.1)).g;
			c *= 1.0 - (smoothstep(0.55, 0.85, s) * 0.15 + smoothstep(sz.y * 0.6, sz.y, p.y) * 0.08) * near_k;
		}
	}
	if (wd.y > 4.5) {
		c = rubble(c, lp);
	} else if (wd.x > 0.5) {
		c = wounded(c, (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz, fs.z > S_FLAT_ROOF - 0.5 && fs.z < S_FLAT_ROOF + 0.5);
	}
#ifdef PAINTERLY
	if (pl_dropped(pl_keep, FRAGCOORD.xy)) {
		discard;
	}
#endif
	if (big + crisp + wd.y > 0.5) {
		vec3 fnm = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(fnm, VERTEX) > 0.0 ? -fnm : fnm;
	}
	ALBEDO = c * tier_tint;
	ROUGHNESS = 1.0;
}
