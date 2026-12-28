shader_type spatial;
// LIT GROUND (Game.GFX "litground", TerrainView.set_lit: this code with LIT_GROUND defined in front): the same
// painted colour, lit through the engine so the ground takes part in its lighting: most of it carried as
// EMISSION, a share (lit_share) as ALBEDO under the scene's ambient light, so SSAO darkens the ground round the
// machines' and the BETA's feet and under walls, SSIL bounces onto it, the world's lights (blasts, muzzle
// flashes, flares) light it, and the sun's shadows fall on it (SHADOWS). With no SSAO, no lights and no shadows
// it is today's picture exactly (ALBEDO x ambient + EMISSION = the unshaded colour).
#ifdef LIT_GROUND
render_mode cull_back, specular_disabled, diffuse_lambert;
uniform vec3 lit_amb = vec3(0.16, 0.17, 0.19);  // the scene's ambient light (linear, x its energy): TerrainView keeps it
uniform float lit_share = 2.5;  // the share of the ground's light carried as ambient (what SSAO darkens); above 1 the
// EMISSION goes negative and the SSAO pools are that much deeper, the colour still exact where nothing occludes
uniform float lit_lights = 1.0;  // x the world's omni lights on it
uniform float lit_shadow = 0.45;  // how much of the colour a sun shadow takes (SHADOWS on)
#else
render_mode unshaded, cull_back;
#endif
stencil_mode write, compare_always, 0;  // (a hill in front of a trench keeps its marks: trench.gdshader, Gore.TRENCH_REF)

// GROUND PAINTERLY (graphics layer 1: SETTINGS > GRAPHICS > GROUND, Game.GFX "ground",
// --ground=classic|painterly): the ground's painted shader. TerrainView.set_ground swaps the rings' materials
// between shaders/terrain.gdshader (CLASSIC, untouched: byte-identical, no cost) and this one. The vertex
// stage is terrain.gdshader's exactly (the same heights, normals and light): keep the two identical.

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"
#include "res://shaders/front_line.gdshaderinc"  // (THE FRONT: the line, per vertex)
#include "res://shaders/hive_ground.gdshaderinc"
#include "res://shaders/dust_ground.gdshaderinc"  // (THE DUSTBOWL: zone_barren.x 2)
#include "res://shaders/beach_ground.gdshaderinc"  // (THE BEACH PAINT)
#include "res://shaders/water.gdshaderinc"  // (WATER v2: the rivers)

// Smooth macro noise (same 64px tile as ground_tex, but bilinear): drives where materials go.
uniform sampler2D ground_lin : filter_linear_mipmap, repeat_enable;
// Geomorphing (CDLOD): over the outer part of each ring its odd vertices slide onto the coarser ring's
// grid, so at its edge it is exactly the next ring (no seam, no step) and as the camera moves the
// detail fades in and out smoothly instead of popping when a ring snaps along (TerrainView).
uniform float ring_s = 4.0;  // this ring's vertex spacing (m)
uniform float ring_half = 192.0;  // its half extent (m)
uniform float morph_on = 0.0;  // 0 for the outermost ring (nothing coarser to meet)
uniform float level_drop = 0.0; // coarser rings sit fractionally lower so finer rings win overlaps
uniform float normal_step = 4.0;
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
// Weather (Weather.apply): the light's colour and strength, and how rain-dark the ground is.
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform vec3 sky_col = vec3(0.6, 0.64, 0.68); // what still water reflects
// A zone's map (Terrain.map_texture), bilinear: R flat, G farmland, B water, A forest.
uniform sampler2D zone_lin : filter_linear, repeat_disable;
uniform vec4 runway = vec4(0.0, 0.0, 0.0, -1.0); // x, z0, z1, half width (< 0: none)
uniform vec4 apron = vec4(0.0, 0.0, 0.0, 0.0); // x0, z0, x1, z1
// THE CUT (THE SEAWALL's launch tubes, 2026-11-08): a box of the hill hidden behind the portal's face, where the bores' mouths
// run through it (the ground's 31 m cells can't step there): x, z its mouth line's middle; zw the way in (unit). cut_b: x the
// half width across, y how far in (< 0: none), z / w the heights it spans. Set by TerrainView from the zone's "gallery".
uniform vec4 cut_a = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 cut_b = vec4(0.0, -1.0, 0.0, 0.0);
// A zone with a sea (Terrain.sea_level): sand on the beaches and dunes, wet sand at the water's edge.
uniform float sea_level = -1000000.0;
// The main road is drawn only between these z (a zone's "road_z"; the corridor: all of it).
uniform vec2 road_z = vec2(-1.0e9, 1.0e9);
// A zone's "road_style": "city" (THE SEAWALL's highway through Shiomi, the Developer 2026-11-04 "pretty it up"): not the
// old country road but a kept city highway: straight edges, a kerb and a concrete pavement each side, then a mown verge;
// four lanes (white dashed dividers), a double yellow centre line; no potholes, no grass over the edge, fewer cracks.
uniform float road_city = 0.0;
uniform float city_green = 0.0;  // (a zone's "city_ground": "grass", KUNIHARA: its cities stand on the map's own grass, up to the kerb; terrain_view.gd)

// ---- The painted ground: hand-painted, seamless, colour-calibrated tiles (GPT's swatches,
// tools/style/make_ground_textures.py: a Texture2DArray, mipmapped, anisotropic) over CLASSIC's layout,
// the farming districts' field patchwork (FARM FIELDS: farm_land.gdshaderinc, scripts/farm_land.gd),
// an overgrown old country road. No fine noise anywhere: nothing to shimmer at speed.
uniform sampler2D paint_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // A: the big painted wash
uniform sampler2DArray swatch : filter_linear_mipmap_anisotropic, repeat_enable;  // (display terms, as the palette)
// The test patch (TerrainView ground patch): x, z, half size; w > 0: draw only inside it (an
// overlay a hair above CLASSIC's ground), with a thin border.
uniform vec4 patch = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec3 canopy_far = vec3(0.0);  // (TREES PAINTERLY: the canopy deepens x .. y m out, by z: TerrainView.set_canopy)
// ---- RELIEF (GROUND PAINTERLY's fake 3D: TerrainView.RELIEF, --ground-relief=off for A/B): each
// swatch's relief tile (tools/style/make_ground_relief.py: RG the normal's x, z, B height, A cavity),
// sampled with the swatch it belongs to and lit by the sun: tufts, clods, furrow ridges and stones
// catch the light and shade their far side, the hollows between them darker. Near only (it fades out
// with the swatches' own detail, into their painted average); mipmapped: nothing shimmers.
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_on = 1.0;
uniform float rl_k = 1.5;  // the bumps' steepness
// ---- ROAD v2 (the main road: tools/style/make_road_textures.py): GPT's painted tarmac (RGB, A its
// grain; world space, ~6 m a tile) and one 32 m road-space tile of distance fields (R open cracks, G the
// sealant, B repair patches, A their ids). Data, not colour: no sRGB on the second.
uniform sampler2D blade_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // GPT's grass blades, 3 m a tile, a multiplier (tools/make_gpt_detail.py)
uniform sampler2D tarmac_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // (the airfield apron's concrete: raw values, as the flat grey it replaces)
uniform sampler2D road_crk : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec2 v_wxz;
varying float v_light;
varying float v_slope;
varying float v_wy;
varying float v_cavity;
varying vec3 v_n;  // (RELIEF: the ground's own normal, for the bumps to tilt)
varying vec4 v_fb;  // (THE FRONT: x the signed distance to the line, y along it, z how torn up, w a 170 m noise)

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (morph_on > 0.5) {
		vec2 dd = abs(wp.xz - INV_VIEW_MATRIX[3].xz);
		float mk = smoothstep(0.6, 0.86, max(dd.x, dd.y) / ring_half);
		VERTEX.xz -= fract(VERTEX.xz / (2.0 * ring_s)) * 2.0 * ring_s * mk;
		wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	v_wxz = wp.xz + origin_xz;
	float h = terrain_height(v_wxz);
	// (the test patch's overlay sits over CLASSIC's ground: higher the further off, past the depth
	// buffer's precision and the coarse rings' drop, so CLASSIC never shows through it)
	float pd_cam = length(wp - INV_VIEW_MATRIX[3].xyz);
	VERTEX.y = h - level_drop + (patch.w > 0.0 ? 0.08 + 0.0025 * pd_cam + level_drop * 1.5 : 0.0);
	v_wy = h;
	// Normal from four taps (as terrain_normal), reusing them for a curvature term.
	float e = normal_step;
	float hxp = terrain_height(v_wxz + vec2(e, 0.0));
	float hxm = terrain_height(v_wxz - vec2(e, 0.0));
	float hzp = terrain_height(v_wxz + vec2(0.0, e));
	float hzm = terrain_height(v_wxz - vec2(0.0, e));
	vec3 n = normalize(vec3(hxm - hxp, 2.0 * e, hzm - hzp));
	v_slope = 1.0 - n.y;
	v_n = n;
#ifdef LIT_GROUND
	NORMAL = n;  // (the depth-normal buffer: SSAO / SSIL read it)
#endif
	// > 0 in hollows and gullies, < 0 on crests (height change over the tap distance).
	v_cavity = clamp((hxp + hxm + hzp + hzm - 4.0 * h) / max(e, 6.0) * 0.6, -1.0, 1.0);
	float sun = max(dot(n, normalize(sun_dir)), 0.0);
	v_light = 0.35 + 0.75 * sun;
	v_light *= 1.0 - 0.22 * max(v_cavity, 0.0) + 0.08 * max(-v_cavity, 0.0); // dark hollows, lit crests
	// THE FRONT: the line and the band's strength here (smooth: per vertex, interpolated)
	v_fb = vec4(-1.0e6, 0.0, 0.0, 0.0);
	if (fb_k.x > 0.5 && fb_on > 0.5) {
		vec3 fl = fb_line(v_wxz);
		float w = fb_war(v_wxz, fl);
		v_fb = vec4(fl.x, fl.y, w, w > 0.0 ? style_vnoise(v_wxz / 170.0 + 2.7) : 0.5);  // (w: the band's big lobes)
	}
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// ---- The painted ground's functions (ported from the paused MISSION STYLE PAINTERLY
// branch, the ground only). The swatches' layers (tile sizes in m where they're used):
const float SW_GRASS = 0.0;  // 8 m (and 3.7 x that, turned, blended in)
const float SW_STRAW = 1.0;  // 6 m
const float SW_PADDY = 2.0;  // 11 m (rows 0.9 m)
const float SW_PLOUGH = 3.0;  // 12 m (furrows ~1.1 m)
const float SW_CROP = 4.0;  // 15 m
const float SW_CANOPY = 5.0;  // 34 m
const float SW_ROCK = 6.0;  // 10 m
const float SW_DIRT = 7.0;  // 9 m
const float SW_FLOWERS = 8.0;  // 6 m

// A step anti-aliased over w (a pixel's footprint): crisp edges, never stair-stepped or shimmering.
float gp_step(float edge, float x, float w) {
	return smoothstep(edge - w, edge + w, x);
}

// A swatch with the derivatives given (safe under divergent branches).
vec4 swg(vec2 uv, vec2 gx, vec2 gy, float m, float layer) {
	return textureGrad(swatch, vec3(uv / m, layer), gx / m, gy / m);
}

// A swatch blended with itself 3.7 x larger and turned (the repeats broken up); k: how much of the large one.
vec4 sw2(vec2 p, vec2 gx, vec2 gy, float m, float layer, float k) {
	vec4 a = swg(p, gx, gy, m, layer);
	mat2 t = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	vec4 b = swg(t * p + 0.37 * m * 3.7, t * gx, t * gy, m * 3.7, layer);
	return mix(a, b, k);
}

// A swatch of rows (crop, furrows: regular, so they'd moire at a glancing angle even mipmapped):
// faded to the swatch's average once a row (period m) is under a few pixels.
vec4 swr(vec2 uv, vec2 gx, vec2 gy, float m, float layer, float period) {
	vec4 a = swg(uv, gx, gy, m, layer);
	vec4 avg = textureLod(swatch, vec3(0.5, 0.5, layer), 12.0);
	float k = max(length(gx), length(gy)) / period;
	return mix(a, avg, smoothstep(0.12, 0.4, k));
}

// RELIEF: a swatch's relief tile, with the derivatives given (as swg). Flat: all 0.5.
const vec4 RL_FLAT = vec4(0.5);
vec4 rlg(vec2 uv, vec2 gx, vec2 gy, float m, float layer) {
	return textureGrad(relief, vec3(uv / m, layer), gx / m, gy / m);
}

// What still water mirrors looking along vw (camera -> here, world): the weather's horizon colour
// (sky_col) at a grazing angle, a deeper blue toward the zenith looking straight down (in rain and
// overcast sky_col is grey, and so is this).
vec3 gp_sky(vec3 vw) {
	float g = clamp(-vw.y, 0.0, 1.0);
	return mix(sky_col * 1.04 + vec3(0.02), sky_col * vec3(0.6, 0.76, 1.02), sqrt(g));
}

// WET PAVING (the Developer 2026-11-14: a proper wet look on the roads and concrete in the rain): asphalt, the
// runway, the apron and the towns' paving darkened and glossy, the sky in them at a glancing angle, the sun's
// glow smeared toward the viewer, and standing water - puddles in the wheel paths, along the road's edge and
// at the slabs' joints - mirroring the sky, rain rings on them close by. Only while wx_ground.x (the rain,
// Weather at SKY / WEATHER FX MEDIUM and up) is above zero: at LOW, and dry, the paving is exactly as before.
// All per pixel: no reflections of the world (the sky only), no extra pass, no CPU.
// col: the paving's colour (display terms, already rain-darkened by `wet`); rut: where water gathers (0..1);
// conc: 1 for concrete (lighter, darkens less, holds less water); pud: the puddle's share; rw: how much of the
// result is reflection (flat-lit by the caller, as water).
// (the rain rings and the mirrored sky: weather.gdshaderinc's wx_rings / wx_mirror_sky, shared with the grass and
// dirt puddles, wx_ground_wet)
vec3 gp_wet_paved(vec3 col, vec2 wxz, vec3 vw, vec3 sd, float dist, float fw, float rut, float conc, out float pud, out float rw) {
	float r = wx_ground.x;
	float g = clamp(-vw.y, 0.0, 1.0);  // (1 looking straight down)
	float fres = 0.03 + 0.97 * pow(1.0 - g, 5.0);
	// the sky, its cloud deck mirrored and most of the storm's light tint taken back out (weather.gdshaderinc)
	vec3 sky = wx_mirror_sky(gp_sky(vw), wxz, vw, light_tint);
	// the sun (dim behind the deck in rain): a broad glow down the wet road toward it, and a tight streak
	vec3 rv = vec3(vw.x, -vw.y, vw.z);
	float sdt = max(dot(rv, sd), 0.0);
	vec3 glow = light_tint * (pow(sdt, 10.0) * 0.22 + pow(sdt, 160.0) * 0.9);
	// soaked: darker (concrete a little less) and a touch richer, before the gloss
	vec3 wc = col * mix(1.0, mix(0.72, 0.8, conc), smoothstep(0.0, 0.45, r));
	wc = mix(vec3(dot(wc, vec3(0.3, 0.59, 0.11))), wc, 1.12);
	// the wet gloss: a blurred sky at a glancing angle, more as the rain gets heavier
	float sheen = fres * mix(0.35, 0.65, r) * smoothstep(0.0, 0.25, r);
	wc = mix(wc, sky, sheen) + glow * 0.45 * sheen;
	// standing water: two noises (patches ~20 m, their edges ~5 m) pushed up where it gathers; more and bigger
	// puddles the harder it rains; a darker damp rim round each
	vec4 n1 = texture(cloud_tex, wxz / 23.0 + vec2(0.31, 0.17));
	vec4 n2 = texture(cloud_tex, wxz / 5.3 + vec2(0.71, 0.43));
	float pm = n1.b * 0.5 + n1.r * 0.12 + n2.g * 0.18 + rut * 0.36;
	float th = mix(0.9, 0.73, r);
	float aa = 0.01 + min(fw * 0.08, 0.08);
	pud = smoothstep(th, th + aa, pm) * smoothstep(0.05, 0.3, r);
	wc *= 1.0 - 0.2 * smoothstep(th - 0.09, th, pm) * (1.0 - pud) * smoothstep(0.05, 0.3, r);
	rw = sheen;
	if (pud > 0.0) {
		// the puddle: a mirror of the sky (the ground under it shows looking straight down), the sun's streak in it;
		// rain rings close by (two staggered layers of drops, gone past ~45 m before they'd shimmer)
		float rk = wx_rings(wxz, dist, r);
		// (the surface not quite still: the wind's ruffle a few percent across it, so it never reads as flat paint)
		float ruf = 0.94 + 0.12 * n2.r;
		vec3 mir = mix(col * 0.4, sky * ruf, 0.45 + 0.47 * fres) * (1.0 + 0.6 * rk) + glow;
		wc = mix(wc, mir, pud);
		rw = mix(rw, 1.0, pud);
	}
	return wc;
}

#include "res://shaders/farm_land.gdshaderinc"  // (FARM FIELDS: gp_farm)
#include "res://shaders/front_band.gdshaderinc"  // (THE FRONT: fb_paint, fb_light)

// Warm ploughed earth from the furrowed swatch (pl: swr's sample; A: its light / dark detail): the
// reference's brown, the ridges lit warm and the troughs in cool shade, its contrast up to the
// reference's painted clods.
vec3 gp_earth(vec4 pl) {
	vec3 e = mix(vec3(dot(pl.rgb, vec3(0.3, 0.59, 0.11))), pl.rgb, 0.8) * vec3(0.97, 0.92, 1.04);
	return e * mix(vec3(0.7, 0.71, 0.82), vec3(1.16, 1.09, 0.97), smoothstep(0.12, 0.88, pl.a));
}

// A soft, organic threshold: CLASSIC's hard dithered step(0.5, x + dither) as a smooth blend over
// +-w, its edge wandering with the big painted wash (n: 0..1, ~100-200 m blobs) instead of pixel noise.
float gp_soft(float x, float n, float w) {
	return smoothstep(0.5 - w, 0.5 + w, x + 0.3 * (n - 0.5));
}

// CLASSIC's layout exactly (the same zone-map areas and thresholds: open grass, dry swathes, high
// ground, yards, beaches, farmland, forest, rock, water), each area repainted with the painted swatches,
// and the edges between them soft, wandering blends instead of dithered camo. The farmland: the FARM
// FIELDS (gp_farm: plots in the farming districts, meadow round them); with them off (--fields=off), big
// soft masses of green crop, warm ploughed earth and straw. The display colour before the light; water:
// what mirrors the sky.

// The zone map's water (B) smoothed (the Developer: river banks jaggy): a cubic B-spline over the 31 m
// cells from four bilinear reads, so the bank is a smooth curve instead of the cells' straight runs.
float gp_water_smooth(vec2 p) {
	// (a 5-tap blur over half a cell on the bilinear map: the cells' straight runs rounded off)
	vec2 uv = ((p + T_HALF) / T_CELL + 0.5) / T_N;
	float o = 0.55 / T_N;
	float c = textureLod(zone_lin, uv, 0.0).b;
	float n = textureLod(zone_lin, uv + vec2(o, o), 0.0).b + textureLod(zone_lin, uv + vec2(-o, o), 0.0).b
		+ textureLod(zone_lin, uv + vec2(o, -o), 0.0).b + textureLod(zone_lin, uv + vec2(-o, -o), 0.0).b;
	return c * 0.4 + n * 0.15;
}

// CLIFF STRATA (a trial, OFF unless --cliff-strata: the Developer 2026-12-09, the SEAWALL hangar's face read as one flat
// dark slab): on the steep rock, bands of strata along the contour (their tone each its own, warmer or greyer, dipping and
// wandering), a lighter ledge along each band's top catching the sun and a dark line under it, broken vertical cracks and
// a broad lighter / darker wash; every line faded out as it shrinks under a pixel. w: how much of the ground is rock.
// (compiled in only with --cliff-strata: TerrainView._build_pl prepends the define; off, the ground's shader is unchanged)
#ifdef CLIFF_STRATA
uniform float cliff_k = 0.0;

float cs_vn(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 cliff_strata(vec3 col, vec2 p, vec2 dpx, vec2 dpy, float wy, vec3 nrm, float slope, float w) {
	float st = smoothstep(0.08, 0.22, slope) * w * cliff_k;  // (wherever the ground is painted as rock)
	if (st <= 0.001) {
		return col;
	}
	vec2 dn = nrm.xz / max(length(nrm.xz), 1.0e-4);
	vec2 tang = vec2(-dn.y, dn.x);
	vec2 grad = -nrm.xz / max(nrm.y, 0.2);
	float s = dot(p, tang);
	float fs = abs(dot(dpx, tang)) + abs(dot(dpy, tang));  // (a pixel's footprint along the contour, and up the face)
	float fy = abs(dot(dpx, grad)) + abs(dot(dpy, grad)) + 0.25 * (abs(dpx.y) + abs(dpy.y));
	// the strata: ~6.5 m bands, dipping and wandering along the face
	float h = wy + 9.0 * (cs_vn(vec2(s / 70.0, 0.3)) - 0.5) + 2.5 * cs_vn(vec2(s / 16.0, 7.1));
	float bh = 6.5;
	float b = floor(h / bh);
	float t = fract(h / bh);
	float r = hash2(vec2(b, 3.1));
	float r2 = hash2(vec2(b, 9.7));
	vec3 tone = mix(vec3(0.8, 0.82, 0.86), vec3(1.22, 1.12, 0.96), r) * (0.92 + 0.16 * r2);
	float aa = 1.0 - smoothstep(0.03, 0.14, fy / bh);  // (the lines go as a band nears a few pixels)
	float sunf = 0.55 + 0.45 * max(dot(nrm, normalize(sun_dir)), 0.0);
	float ledge = smoothstep(0.8, 0.88, t) * (1.0 - smoothstep(0.95, 0.99, t));
	float under = 1.0 - smoothstep(0.0, 0.08, t);
	// the cracks: down the face every ~9 m, some, broken
	float u = s / 9.0 + 0.7 * cs_vn(vec2(s / 23.0, wy / 26.0));
	float ci = floor(u);
	float cw = 0.035 + 1.5 * fs / 9.0;
	float crack = (1.0 - smoothstep(0.0, cw, abs(fract(u) - 0.5))) * step(0.62, hash2(vec2(ci, 1.3)))
		* smoothstep(0.5, 0.65, cs_vn(vec2(ci * 3.7, wy / 7.0))) * (1.0 - smoothstep(0.05, 0.2, fs / 9.0));
	float wash = 0.86 + 0.3 * cs_vn(vec2(s / 95.0, wy / 55.0));
	vec3 c = col * tone * wash * 1.08;
	c *= 1.0 + 0.32 * ledge * sunf * aa;
	c *= 1.0 - 0.3 * under * aa;
	c *= 1.0 - 0.32 * crack;
	return mix(col, c, st);
}
#endif

// THE MOUNTAIN PAINT (THE SEAWALL, the Developer 2026-11-05: "mountain area is crappy needs better textures"): a zone's
// "mountain" {alt0, alt1} (Terrain sets the global uniform mountain: x on, y alt0, z alt1; 0 on every other zone).
// With height (alt0 .. alt1, wandering with the paint's masses) the grass dries to an olive upland grass, scree spills
// down the middle slopes and bare rock takes the steep ground from a gentler slope; on the steep faces the rock is
// mapped across the slope (along the contour, up the face) in horizontal strata, not smeared down from above.
global uniform vec4 mountain;

uniform sampler2D mtn_rock : filter_linear_mipmap_anisotropic, repeat_enable;  // (GPT 2026-11-05: a rock face seen straight on)
uniform sampler2D mtn_scree : filter_linear_mipmap_anisotropic, repeat_enable;  // (GPT 2026-11-05: scree and upland grass, top down)

vec3 mtn_paint(vec2 p, vec2 dpx, vec2 dpy, vec3 col, float slope, float wy, vec3 nrm, float cavity, float m1, float m2,
		float far_k, inout vec4 rel, bool rl_on) {
	float alt = smoothstep(mountain.y, mountain.z, wy + 90.0 * (m1 - 0.5) + 60.0 * (m2 - 0.5));
	if (alt <= 0.001 && slope < 0.25) {
		return col;
	}
	// upland grass: drier, olive, as it climbs
	float grassy = 1.0 - smoothstep(0.12, 0.45, slope);
	vec3 dry = mix(vec3(0.50, 0.49, 0.30), vec3(0.40, 0.42, 0.28), m2) * (0.9 + 0.2 * m1);
	col = mix(col, mix(col, dry, 0.7), alt * grassy);
	// THE ROCK: on the steep ground the rock face mapped across the slope (along the contour, up the face: its ledges
	// level, as a cliff's), from above on the gentler; two scales turned against each other (no tiling read at range)
	vec2 dn = nrm.xz / max(length(nrm.xz), 1.0e-4);
	vec2 tang = vec2(-dn.y, dn.x);
	vec2 grad = -nrm.xz / max(nrm.y, 0.2);
	vec2 suv = vec2(dot(p, tang), -wy);
	vec2 sgx = vec2(dot(dpx, tang), -dot(dpx, grad));
	vec2 sgy = vec2(dot(dpy, tang), -dot(dpy, grad));
	mat2 rt = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	// (GPT's review: "uniform TV static" at range: the rock's detail fades to its broad tone as its texels shrink under a
	// pixel (rf), a mid-scale sample carrying the variation there; mapped larger, 60 / 200 m)
	vec2 rfoot = max(abs(sgx), abs(sgy));
	float rf = smoothstep(0.04, 0.2, max(rfoot.x, rfoot.y) / 60.0 * 8.0);
	vec3 side_near = textureGrad(mtn_rock, suv / 60.0, sgx / 60.0, sgy / 60.0).rgb;
	vec3 side_mid = textureGrad(mtn_rock, vec2(suv.x / 200.0 + 0.37, suv.y / 170.0), vec2(sgx.x / 200.0, sgx.y / 170.0), vec2(sgy.x / 200.0, sgy.y / 170.0)).rgb;
	vec3 rock_avg = textureLod(mtn_rock, vec2(0.5), 11.0).rgb;
	vec3 side = mix(mix(side_near, side_mid, 0.35), mix(rock_avg, side_mid, 0.45), rf);
	vec3 top_near = textureGrad(mtn_rock, p / 70.0, dpx / 70.0, dpy / 70.0).rgb;
	vec3 top_mid = textureGrad(mtn_rock, rt * p / 230.0, rt * dpx / 230.0, rt * dpy / 230.0).rgb;
	vec3 top = mix(mix(top_near, top_mid, 0.4), mix(rock_avg, top_mid, 0.45), far_k);
	float steep = smoothstep(0.28, 0.55, slope);
	vec3 rock = mix(top, side, steep) * mix(0.9, 1.08, m1);
	rock *= 1.0 - 0.25 * max(cavity, 0.0);  // (dark gullies)
	float rk_lo = mix(0.24, 0.1, alt);
	// (the boundaries broken by the paint's large masses, ~200-900 m, not banded along the contours: GPT's review)
	float brk = 0.22 * (m1 - 0.5) + 0.18 * (m2 - 0.5);
	float rk = smoothstep(rk_lo, rk_lo + 0.18, slope + brk + 0.06 * max(-cavity, 0.0));  // (crests barer)
	// SCREE: rubble and upland grass on the middle slopes up high, in tongues down the gullies
	// (and gathered under the rock: the rubble a cliff sheds, its band just below where the rock starts)
	float below = smoothstep(rk_lo - 0.12, rk_lo, slope + brk) * (1.0 - rk);
	float sc = max(alt * smoothstep(0.04, 0.14, slope) * (1.0 - rk) * smoothstep(0.4, 0.68, m1 * 0.55 + m2 * 0.25 + 0.4 * max(cavity, 0.0) + 0.1),
		below * smoothstep(0.3, 0.6, m2 + 0.3 * alt));
	vec3 scree = mix(textureGrad(mtn_scree, p / 16.0, dpx / 16.0, dpy / 16.0).rgb,
		textureGrad(mtn_scree, rt * p / 57.0, rt * dpx / 57.0, rt * dpy / 57.0).rgb, 0.4);
	col = mix(col, scree, sc);
	col = mix(col, rock, rk);
	if (rl_on && rk > 0.0) {
		rel = mix(rel, RL_FLAT, rk);  // (the rock's own texture carries its relief: the grass's tufts off it)
	}
#ifdef CLIFF_STRATA
	col = cliff_strata(col, p, dpx, dpy, wy, nrm, slope, rk);  // (CLIFF STRATA: off unless --cliff-strata)
#endif
	return col;
}

vec3 gp_ground_tex(vec2 p, vec2 dpx, vec2 dpy, float m1, float m2, float slope, float wy, float cavity, float fw, vec3 vw, float dist, out float water, out vec4 rel,
		out vec3 fbg, out float fbw, out float fbm, vec3 nrm, out float hard) {
	// (dpx, dpy: p's derivatives, taken before the road's branch round this)
	vec4 P2 = texture(paint_tex, p / 210.0 + 0.31);
	vec4 P3 = texture(paint_tex, p / 900.0 + 0.57);
	vec4 P1 = texture(paint_tex, p / 47.0 + 0.77);  // (the brushwork's mid scale: straw tones in the grass)
	float wash = P2.a * 0.5 + P3.a * 0.5;
	float edge_n = wash * 0.65 + P1.a * 0.35;  // (where the areas' edges wander: ~50-200 m)
	water = 0.0;
	hard = 0.0;  // (WET PAVING: how much of this is hard paving)
	fbg = vec3(0.0);  // (THE FRONT: its relief's slope, the band's strength, its craters' mask)
	fbw = 0.0;
	fbm = 0.0;
	// Open grass: lush, straw tones through it in soft painted strokes, a few flowering patches.
	// The reference's grass: warmer, yellower, and painted in clumps of light and shadow every few
	// metres (sunlit yellow-green tops, cool deep-green hollows), straw drawn through it in streaks.
	// (the swatches' own tufts repeat every few metres: past ~50 m they fade to their average colour,
	// the painted masses carrying the variation there, so no dotted repeat from the air. Cost: the
	// swatches, clumps and streaks are only read where they still show, the near ground; the far
	// ground is their averages and the painted masses alone.)
	float foot = max(length(dpx), length(dpy));
	float far_k = smoothstep(0.03, 0.14, foot / 8.0);
	vec3 grass_avg = textureLod(swatch, vec3(0.5, 0.5, SW_GRASS), 12.0).rgb * mix(0.86, 1.14, P1.a);
	vec3 straw_avg = textureLod(swatch, vec3(0.5, 0.5, SW_STRAW), 12.0).rgb * vec3(0.92, 0.9, 0.84) * mix(0.9, 1.1, P1.a);
	vec3 grass = grass_avg;
	vec3 straw = straw_avg;
	float near_k = (1.0 - far_k) * (1.0 - smoothstep(35.0, 130.0, dist));
	near_k *= 1.0 - smoothstep(0.8, 0.95, v_fb.z);  // (THE FRONT: its heart is all mud; the turf's clumps aren't needed there)
	float streak = 0.5;
	vec4 C2 = vec4(0.5);
	if (far_k < 0.999) {
		grass = mix(sw2(p, dpx, dpy, 8.0, SW_GRASS, 0.35).rgb * vec3(1.0, 1.0, 0.98), grass_avg, far_k);
		straw = mix(sw2(p, dpx, dpy, 6.0, SW_STRAW, 0.35).rgb * vec3(0.92, 0.9, 0.84), straw_avg, far_k);
	}
	// (RELIEF: the turf's tufts, the grass's own (the straw streaks and flowers are tufts too); the
	// layers below mix theirs in where they paint. rl_on: near enough for any of it.)
	bool rl_on = relief_on > 0.5 && far_k < 0.999;
	rel = rl_on ? rlg(p, dpx, dpy, 8.0, SW_GRASS) : RL_FLAT;
	straw = mix(vec3(dot(straw, vec3(0.3, 0.59, 0.11))), straw, 0.82);  // (the reference's straw: dry, not orange)
	grass *= vec3(1.1, 1.08, 1.3);
	// (the swatch is painted for the air: low over it, it smeared. Individual blades where a pixel is small enough to show them,
	// the Developer 2026-11-09; gone by about 60 m, so the far ground pays nothing.)
	float blade_k = near_k * (1.0 - smoothstep(0.03, 0.12, foot));
	if (blade_k > 0.001) {
		float bl = textureGrad(blade_tex, p / 3.0, dpx / 3.0, dpy / 3.0).r / 0.371;
		grass *= mix(1.0, bl, blade_k * 0.8);
		straw *= mix(1.0, bl, blade_k * 0.6);
	}
	float ck = 0.12;
	vec2 hum = vec2(0.0);  // (RELIEF: the turf's hummocks' slope, world xz)
	if (near_k > 0.001) {
		vec4 C1 = textureGrad(paint_tex, p / 5.3 + 0.21, dpx / 5.3, dpy / 5.3);
		C2 = textureGrad(paint_tex, p / 17.0 + 0.63, dpx / 17.0, dpy / 17.0);
		float clump = clamp(C1.a * 0.55 + C2.a * 0.45, 0.0, 1.0);
		float cfade = 1.0 - smoothstep(0.12, 0.55, foot / 5.3);  // (clumps under a pixel: their average)
		ck = cfade * near_k * 0.8 + 0.12;
		if (rl_on) {
			// RELIEF: the turf's hummocks, from the clumps' own light and dark (~1-3 m: a lumpy meadow,
			// not a lawn), their slope from its screen derivatives (no extra taps: the clumps are
			// smooth, and gone (cfade, near_k) before they're fine enough to break up).
			vec2 dc = vec2(dFdx(clump), dFdy(clump));
			float det = dpx.x * dpy.y - dpx.y * dpy.x;
			vec2 g = abs(det) > 1.0e-8 ? vec2(dc.x * dpy.y - dc.y * dpx.y, dc.y * dpx.x - dc.x * dpy.x) / det : vec2(0.0);
			hum = clamp(g, vec2(-1.5), vec2(1.5)) * cfade * near_k;
		}
		grass *= mix(vec3(1.0), mix(vec3(0.68, 0.78, 0.76), vec3(1.22, 1.15, 0.96), smoothstep(0.3, 0.72, clump)), ck);
		mat2 sr = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94));
		vec2 sp = sr * p;
		streak = mix(textureGrad(paint_tex, sp / vec2(2.6, 11.0) + 0.41, (sr * dpx) / vec2(2.6, 11.0), (sr * dpy) / vec2(2.6, 11.0)).a, 0.5, far_k);
	} else {
		grass *= mix(vec3(1.0), (vec3(0.68, 0.78, 0.76) + vec3(1.22, 1.15, 0.96)) * 0.5, 0.12);
	}
	float straw_k = smoothstep(0.58, 0.74, streak * 0.6 + P1.r * 0.4) * 0.7;
	vec3 col = mix(grass, straw * 1.08, straw_k);
	vec4 rel_straw = rl_on ? rlg(p, dpx, dpy, 6.0, SW_STRAW) : RL_FLAT;  // (RELIEF: the straw's own strokes)
	rel = mix(rel, rel_straw, straw_k);
	float fl = smoothstep(0.64, 0.72, P2.a) * (1.0 - smoothstep(0.75, 0.85, P3.a));
	if (fl > 0.0) {
		col = mix(col, swg(p, dpx, dpy, 6.0, SW_FLOWERS).rgb, fl * 0.8);
	}
	vec3 dirt = textureLod(swatch, vec3(0.5, 0.5, SW_DIRT), 12.0).rgb;
	if (far_k < 0.999) {
		dirt = mix(sw2(p, dpx, dpy, 9.0, SW_DIRT, 0.4).rgb, dirt, far_k);
	}
	float earth_m = 0.0;
	float grassy_m = 1.0;
	float fo_rel = 0.0;  // (RELIEF: the forest's share, its own fade)
	float fo_far = 1.0;
	if (zone_on > 0.5) {
		vec4 zm = texture(zone_lin, ((p + T_HALF) / T_CELL + 0.5) / T_N);
		// dry swathes (CLASSIC's dry grass), the high ground pale and dry
		// (the dry swathes biased onto the crests and the high ground, the lush grass into the hollows:
		// bands that follow the land, not islands of noise)
		float dry_m = gp_soft(smoothstep(0.45, 0.7, m2 * 0.45 + m1 * 0.3 + 0.25 * smoothstep(60.0, 500.0, wy) - 0.35 * cavity + 0.05), edge_n, 0.14);
		col = mix(col, mix(straw, grass, 0.3), dry_m);
		rel = mix(rel, rel_straw, dry_m * 0.7);
		col = mix(col, mix(straw, dirt, 0.35) * 1.05, gp_soft(smoothstep(700.0, 860.0, wy + 60.0 * (m2 - 0.5)), edge_n, 0.12));
		// settled ground (villages, the airfield, river gravel): packed earth, garden grass through it
		float settled = zm.r * (1.0 - zm.g) * (1.0 - zm.a);
		vec3 yard = mix(dirt, grass * 0.95, smoothstep(0.45, 0.65, P2.a * 0.6 + m2 * 0.4));
		// (TOWN GROUND: a "gardens" town's lots are lawns, hedged gardens and grey car parks and yards, in ~20-40 m
		// patches, not a farmyard's packed earth; height.gdshaderinc town_ground, 0 in every other zone)
		vec2 trg = town_rg(p);  // (R: TOWN GROUND's gardens, G: PAVED; one tap)
		float tgd = trg.r;
		if (tgd > 0.01) {
			float lot = style_vnoise(p / 26.0 + 3.1);
			float fine = style_vnoise(p / 7.0 + 11.7);
			vec3 lawn = grass * mix(0.82, 0.98, fine);
			vec3 park = vec3(0.40, 0.40, 0.385) * mix(0.88, 1.08, fine);
			vec3 hedge = grass * 0.58;
			vec3 tg = mix(lawn, park, smoothstep(0.52, 0.56, lot));
			tg = mix(tg, hedge, smoothstep(0.78, 0.82, fine) * (1.0 - smoothstep(0.52, 0.56, lot)));
			tg = mix(tg, grass * 0.72, (1.0 - smoothstep(0.27, 0.30, lot)) * 0.6);  // (garden beds and allotments)
			yard = mix(yard, city_green > 0.5 ? col : tg, tgd);
		}
		float yard_m = gp_soft(smoothstep(0.55, 0.8, settled), edge_n, 0.12);
		col = mix(col, yard, yard_m);
		// (PAVED, Minato's "ground": "paved", the Developer 2026-11-02: "textures for around the buildings not just the grass
		// and dirt": the whole built-up area paved: concrete slabs on a 2.5 m joint grid (faded out with distance, no
		// shimmer), asphalt car parks and yards, lawn and garden patches, worn earth here and there; G of town_rg, 0 elsewhere)
		float hard_k = 0.0;  // (how much of this is hard paving: no tufts on it)
		if (trg.g > 0.01) {
			float lot2 = style_vnoise(p / 31.0 + 7.3);
			float fine2 = style_vnoise(p / 6.0 + 2.9);
			vec2 jg = 0.5 - abs(fract(p / 2.5) - 0.5);
			float jw = fwidth(p.x / 2.5) + fwidth(p.y / 2.5);
			float joint = (1.0 - smoothstep(0.0, jw * 1.5 + 0.01, min(jg.x, jg.y))) * (1.0 - smoothstep(0.06, 0.2, jw));
			// (LOTS, the Developer 2026-11-16: "lots of poorly or unpainted texture sections": the slabs, tarmac and lawn came in soft
			// noise blobs, with orange dirt spots over them, shapeless; now rectangular lots ~22 x 16 m as a town's are laid, each one
			// thing: slab paving, a tarmac yard (its parking bays painted), a lawn behind a hedge, packed gravel; a darker seam between)
			// (rows ~16 m deep, each staggered and cut into lots of its own width, 14-28 m: no chessboard)
			float lrow = floor(p.y / 16.0);
			float lrh = fract(sin(lrow * 91.7 + 3.1) * 43758.5453);
			vec2 lsz = vec2(14.0 + 14.0 * lrh, 16.0);
			float lx = p.x + lrh * 37.0;
			vec2 lc2 = vec2(floor(lx / lsz.x), lrow);
			float lh2 = fract(sin(dot(lc2, vec2(127.1, 311.7))) * 43758.5453);
			vec2 lf = vec2(fract(lx / lsz.x) * lsz.x, fract(p.y / 16.0) * 16.0);
			float le2 = min(min(lf.x, lsz.x - lf.x), min(lf.y, lsz.y - lf.y));  // (m to the lot's edge)
			float lwf = fwidth(p.x) + fwidth(p.y);
			vec3 slab = vec3(0.56, 0.55, 0.51) * mix(0.9, 1.04, fine2) * (1.0 - 0.2 * joint) * mix(0.94, 1.04, lot2);
			vec3 tar = textureGrad(tarmac_tex, p / 6.0 + 0.37, dpx / 6.0, dpy / 6.0).rgb * 1.02 * mix(0.92, 1.06, lot2);
			float bay = 1.0 - smoothstep(0.06, 0.06 + lwf, abs(fract(lf.x / 2.5) - 0.5) * 2.5 - 1.15);  // (the bays' lines, 2.5 m)
			bay *= step(1.5, lf.y) * step(lf.y, 6.5) * step(1.0, lf.x) * step(lf.x, lsz.x - 1.0) * (1.0 - smoothstep(0.08, 0.25, lwf));
			tar = mix(tar, vec3(0.6, 0.6, 0.57), bay * 0.55);
			vec3 lawn2 = grass * mix(0.82, 0.98, fine2);
			lawn2 = mix(lawn2, grass * 0.6, 1.0 - smoothstep(0.7, 1.0 + lwf, le2));  // (its hedge round the edge)
			vec3 grv = vec3(0.5, 0.49, 0.46) * mix(0.88, 1.06, fine2);
			vec3 pv = lh2 < 0.58 ? slab : (lh2 < 0.8 ? tar : (lh2 < 0.92 ? lawn2 : grv));
			pv *= 1.0 - 0.1 * (1.0 - smoothstep(0.0, 0.35 + lwf * 2.0, le2));  // (the seam between lots)
			pv *= 1.0 - 0.08 * smoothstep(0.82, 0.9, fine2) * step(lh2, 0.8);  // (a stain now and then on the hard ones)
			hard_k = (lh2 < 0.8 || lh2 >= 0.92) ? 1.0 : 0.0;
			if (trg.r < 0.05) {
				// (an INDUSTRIAL ZONE, G alone (Terrain._build_town_ground "industry"; the Developer 2026-11-04: "the industrial areas
				// need concrete and tarmac not grass patches"): a patchwork of rectangular lots ~48 m, each cool grey concrete
				// (5 m slabs, joints) or tarmac (the roads' painted tarmac), a few tyre and oil stains; no lawn, no blotches)
				vec2 lc = floor(p / 48.0);
				float lh = fract(sin(dot(lc, vec2(41.3, 289.1))) * 43758.5453);
				vec2 jg5 = 0.5 - abs(fract(p / 5.0) - 0.5);
				float jw5 = fwidth(p.x / 5.0) + fwidth(p.y / 5.0);
				float joint5 = (1.0 - smoothstep(0.0, jw5 * 1.5 + 0.01, min(jg5.x, jg5.y))) * (1.0 - smoothstep(0.06, 0.2, jw5));
				vec3 conc = vec3(0.50, 0.50, 0.49) * mix(0.93, 1.03, fine2) * mix(0.95, 1.04, lh) * (1.0 - 0.2 * joint5);
				vec3 tm = textureGrad(tarmac_tex, p / 6.0 + 0.21, dpx / 6.0, dpy / 6.0).rgb * 0.92;
				pv = lh < 0.42 ? tm : conc;
				vec2 le = min(fract(p / 48.0), 1.0 - fract(p / 48.0)) * 48.0;  // (the lots' edges: a darker seam)
				pv *= 1.0 - 0.18 * (1.0 - smoothstep(0.0, 0.5 + fwidth(p.x) * 2.0, min(le.x, le.y)));
				pv *= 1.0 - 0.1 * smoothstep(0.8, 0.88, style_vnoise(p / 7.0 + 4.1));  // (tyre and oil stains)
				hard_k = 1.0;
			}
			float pvm = gp_soft(smoothstep(0.35, 0.7, trg.g), edge_n, 0.12);
			hard_k *= pvm;
			col = mix(col, pv, pvm);
		}
		if (rl_on && yard_m > 0.01) {
			rel = mix(rel, rlg(p, dpx, dpy, 9.0, SW_DIRT), yard_m * (1.0 - smoothstep(0.45, 0.65, P2.a * 0.6 + m2 * 0.4)));
		}
		// (the Developer 2026-11-13, behind THE SEAWALL: "it shouldnt be so lumpy if its concrete or tarmac": the grass's tufts were
		// left on the paving; on concrete and tarmac the relief goes flat, the lawn and worn-earth patches keep theirs)
		rel = mix(rel, RL_FLAT, hard_k);
		hard = hard_k;
		if (sea_level > -1000.0) {
			float above = wy - sea_level;
			vec3 sand = dirt * mix(vec3(0.85, 0.85, 0.8), vec3(1.25, 1.22, 1.12), smoothstep(0.4, 1.6, above));
			sand = mix(sand, grass * 0.92, gp_soft(smoothstep(4.0, 7.5, above) * 0.8 + 0.3 * (m2 - 0.5), edge_n, 0.12));
			col = mix(col, sand, gp_soft(1.0 - smoothstep(5.0, 8.0, above + 3.0 * (m1 - 0.5)), edge_n, 0.1) * (1.0 - smoothstep(0.4, 0.6, zm.g)) * (1.0 - smoothstep(0.5, 0.7, settled)));
			col = beach_paint_col(p, col, m1, m2);  // (THE BEACH PAINT: a zone's baked sand and rock, beach_ground.gdshaderinc)
			// (THE BEACH's relief, 2026-11-13: "it looks too lumpy", GPT: the grass's and dirt's tufts were on the sand, porridge
			// over every square metre. On sand: faint wind ripples instead, ~0.55 m, wavering ridges across the onshore wind, a
			// couple of centimetres; flatter down by the water and gone with the pixel's footprint)
			vec4 bpr = texture(beach_paint, (p + 16000.0) / 32000.0);
			float sk = smoothstep(0.2, 0.55, bpr.r) * (1.0 - smoothstep(0.35, 0.7, bpr.g));
			if (sk > 0.001) {
				float ph = (p.y + 0.6 * sin(p.x * 0.35) + 0.25 * sin(p.x * 1.3 + p.y * 0.4)) * TAU / 0.55;
				float rf = clamp(1.0 - fw * 3.0, 0.0, 1.0) * (1.0 - smoothstep(0.2, 0.6, bpr.b));
				rel = mix(rel, vec4(0.5, 0.5 + 0.035 * cos(ph) * rf, 0.5 + 0.1 * sin(ph) * rf, 0.5), sk * 0.9);
				// (GPT: the dunes read flat in a uniform sand: their lee faces, the slopes facing away from the sea, a shade darker
				// and cooler, the faces to the sea a touch paler)
				float lee = nrm.z;  // (THE SEAWALL: the sea to -z)
				col *= mix(vec3(1.0), mix(vec3(1.05, 1.04, 1.0), vec3(0.8, 0.82, 0.87), smoothstep(-0.01, 0.05, lee)), sk * smoothstep(0.015, 0.05, abs(lee)));  // (a crisp turn at the crest)
			}
		}
		// ---- FARM FIELDS hook (shaders/farm_land.gdshaderinc gp_farm, the field painter's): on the
		// zone's farmland, the plots of the farming districts; the rest of it stays the meadow.
		if (farm_on > 0.5 && zm.g > 0.12) {
			float fld = 0.0;
			col = gp_farm(p, dpx, dpy, fw, vw, normalize(sun_dir), col, grass, straw, dirt, wash, P2.a, far_k, zm.g, water, fld);
			if (blade_k > 0.001) {  // (the crops smeared low over them too: the blades on what's green, not on bare earth)
				float gk = smoothstep(0.01, 0.1, col.g - max(col.r, col.b));
				if (gk > 0.001) {
					col *= mix(1.0, textureGrad(blade_tex, p / 2.2 + 0.4, dpx / 2.2, dpy / 2.2).r / 0.371, blade_k * gk * 0.75);
				}
			}
			earth_m = fld;
		} else {
			// Farmland (where CLASSIC draws its fields): no plots, the land's own colours in big soft
			// masses: green crop, warm ploughed earth (soft furrows near), and straw.
			float farm = gp_soft(zm.g, P3.a, 0.1);
			if (farm > 0.0) {
				float e = P2.a * 0.7 + P3.a * 0.3;
				// The reference's foreground: grassy, straw-streaked ground and warm, red-brown ploughed
				// earth in soft painted masses (furrows soft and sunlit on the ridges, cool in the troughs).
				vec4 pl = far_k < 0.999 ? swr(p, dpx, dpy, 12.0, SW_PLOUGH, 1.1) : textureLod(swatch, vec3(0.5, 0.5, SW_PLOUGH), 12.0);
				float fl2 = dot(pl.rgb, vec3(0.3, 0.59, 0.11));
				vec3 earth = mix(vec3(0.15, 0.105, 0.08), vec3(0.5, 0.38, 0.26), smoothstep(0.06, 0.55, fl2));
				earth = mix(earth, vec3(0.33, 0.25, 0.18), far_k);  // (far: the furrows' mean, a muted brown, not the swatch's salmon)
				float clod = dot(dirt, vec3(0.3, 0.59, 0.11));
				earth *= mix(0.7, 1.22, smoothstep(0.15, 0.55, clod)) * mix(0.9, 1.08, C2.a);
				earth = mix(vec3(dot(earth, vec3(0.3, 0.59, 0.11))), earth, 0.8);
				earth = mix(earth, straw * 0.75, 0.12 * smoothstep(0.6, 0.8, streak));  // (stubble and dry litter on it)
				vec3 fc = col;
				fc = mix(fc, earth, smoothstep(0.6, 0.69, e));
				earth_m = farm * smoothstep(0.6, 0.69, e);
				col = mix(col, fc, farm);
				if (rl_on && earth_m > 0.01) {
					// (the furrows' ridges and clods; flat once the rows are too fine to draw, as swr fades them)
					vec4 rp = mix(rlg(p, dpx, dpy, 12.0, SW_PLOUGH), RL_FLAT, smoothstep(0.12, 0.4, foot / 1.1));
					rel = mix(rel, rp, earth_m);
				}
			}
		}
		// ---- (end of the FARM FIELDS hook)
		// Forest floor: the painted canopy, whole stands a little bluer or yellower.
		float fo = gp_soft(zm.a, P2.a, 0.1);
		grassy_m = (1.0 - fo) * (1.0 - smoothstep(0.55, 0.8, settled));
		if (fo > 0.0) {
			// (the crowns' own pattern only near; from height (a 34 m tile repeating every few dozen
			// pixels read as scales) the forest is a broad dark painted mass: two canopy reads at very
			// different scales, one turned, under a big non-repeating mask, and only sparse lit
			// clusters of crowns in it)
			float fo_k = smoothstep(0.008, 0.035, foot / 34.0);
			vec3 forest = vec3(0.0);
			if (fo_k < 0.999) {
				forest = sw2(p, dpx, dpy, 34.0, SW_CANOPY, 0.4).rgb;
			}
			if (fo_k > 0.001) {
				vec3 cav = textureLod(swatch, vec3(0.5, 0.5, SW_CANOPY), 12.0).rgb;
				mat2 ft = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
				vec3 cb = swg(ft * p + 91.0, ft * dpx, ft * dpy, 610.0, SW_CANOPY).rgb;
				vec3 cs = swg(p, dpx, dpy, 125.8, SW_CANOPY).rgb;
				float cl = dot(cb, vec3(0.3, 0.59, 0.11)) / dot(cav, vec3(0.3, 0.59, 0.11));
				float hl = smoothstep(1.05, 1.35, cl * (0.75 + 0.5 * P3.a));  // (the sparse lit clusters)
				float fine = 1.0 - smoothstep(0.03, 0.12, foot / 125.8);  // (the smaller read: gone quickly)
				vec3 mass = cav * 0.8 * mix(0.88, 1.08, P3.a * 0.6 + P2.a * 0.4);
				mass *= mix(vec3(1.0), (cs / cav) * 0.5 + 0.5, 0.5 * fine);
				mass = mix(mass, cb * 1.08, hl * 0.55);
				forest = mix(forest, mass, fo_k);
			}
			forest *= mix(vec3(0.92, 0.98, 1.06), vec3(1.08, 1.04, 0.9), smoothstep(0.3, 0.7, P3.a));
			// (TREES PAINTERLY: where the far tree cards thin out, the canopy takes on the tree masses' deeper tone)
			forest *= mix(vec3(1.0), vec3(0.74, 0.8, 0.8), canopy_far.z * smoothstep(canopy_far.x, canopy_far.y, dist));
			col = mix(col, forest, fo);
			if (relief_on > 0.5 && fo > 0.01) {
				// (the crowns: at the colour's own scale, and further out than the rest, the forest's
				// tile being big: TREES' far cards thin out over it)
				fo_far = smoothstep(0.004, 0.02, foot / 34.0);  // (gone well before the crowns would read as scales)
				rel = mix(rel, fo_far < 0.999 ? rlg(p, dpx, dpy, 34.0, SW_CANOPY) : RL_FLAT, fo);
				fo_rel = fo;
			}
		}
		float rk = gp_soft(smoothstep(0.2, 0.42, slope + 0.06 * (m2 - 0.5)), edge_n, 0.12);
		if (mountain.x > 0.5) {
			col = mtn_paint(p, dpx, dpy, col, slope, wy, nrm, cavity, m1, m2, far_k, rel, rl_on);  // (THE MOUNTAIN PAINT)
		} else if (rk > 0.0) {
			col = mix(col, swg(p, dpx, dpy, 10.0, SW_ROCK).rgb, rk);
			if (rl_on) {
				rel = mix(rel, rlg(p, dpx, dpy, 10.0, SW_ROCK), rk);
			}
#ifdef CLIFF_STRATA
			col = cliff_strata(col, p, dpx, dpy, wy, nrm, slope, rk);  // (CLIFF STRATA: off unless --cliff-strata)
#endif
		}
		// ---- THE FRONT (front_band.gdshaderinc, scripts/front_band.gd): the war-torn band along the
		// line, over the land (fields, meadow, the forest floor a little); the rivers still run through it.
		if (fb_k.x > 0.5 && fb_on > 0.5) {
			vec3 fl3 = v_fb.xyw;  // (s, t, the big noise)
			fbw = clamp(v_fb.z, 0.0, 1.0);
			if (fbw > 0.002) {
				col = fb_paint(p, fl3, fbw, col, grass, straw, dirt, dpx, dpy, foot, far_k, fo, vw, wet, water, rel, fbg, fbm);
				grassy_m *= 1.0 - smoothstep(0.2, 0.6, fbw);
			}
		}
		col *= 0.92 + 0.16 * mix(m2, edge_n, 0.5);
		// Water: rivers and streams, the sky in them. The bank a smooth organic curve (the smoothed map,
		// wobbled a few metres by broad noise), a wet muddy and reedy strip along it; the water cheap
		// painted ripples (two slow-drifting reads of the painted wash, faded out with distance: no
		// shimmer), darker in the deep middle, a glint toward the sun, more sky at a glancing angle.
		if (zm.b > 0.05) {
			float wob = textureLod(paint_tex, p / 140.0 + 0.19, 0.0).a - 0.5;
			float ws = gp_water_smooth(p + vec2(wob * 5.0, -wob * 4.0)) + wob * 0.03;
			float bank = smoothstep(0.3, 0.5, ws) * (1.0 - smoothstep(0.5, 0.62, ws));
			col = mix(col, mix(dirt * vec3(0.62, 0.6, 0.55), grass * vec3(0.7, 0.8, 0.62), smoothstep(0.42, 0.3, ws)), bank * 0.75);
			float wv = gp_step(0.5, ws, max(fw / 30.0, 0.01));
			if (wv > 0.0) {
				// WATER v2 (shaders/water.gdshaderinc, as the sea): the current's ripples flow downstream (the channel's
				// way from the smoothed map's gradient, downhill by the heightmap; flow-mapped: two phases of the
				// ripple tile sliding along it, cross-faded so none ever stretches), a broad still layer under them;
				// the sky's gradient by Fresnel, the sun's glint. water_q 0: one read, drifting.
				float near = 1.0 - smoothstep(250.0, 1200.0, dist);  // (by distance: ripples to the mid-distance, flat beyond)
				vec2 zuv = ((p + T_HALF) / T_CELL + 0.5) / T_N;
				float zo = 1.3 / T_N;
				vec2 zg = vec2(textureLod(zone_lin, zuv + vec2(zo, 0.0), 0.0).b - textureLod(zone_lin, zuv - vec2(zo, 0.0), 0.0).b,
					textureLod(zone_lin, zuv + vec2(0.0, zo), 0.0).b - textureLod(zone_lin, zuv - vec2(0.0, zo), 0.0).b);
				float zgl = length(zg);
				vec2 fdir = zgl > 1e-4 ? vec2(-zg.y, zg.x) / zgl : vec2(0.0, 1.0);
				if (terrain_base(p + fdir * 260.0) > terrain_base(p - fdir * 260.0)) {
					fdir = -fdir;
				}
				float fk = smoothstep(0.02, 0.35, zgl);  // (how sure of the way: the middle of a wide river drifts on its own)
				vec2 rn;
				float rh;
				if (water_q > 0.5) {
					float ph0 = fract(TIME * 0.16);
					float ph1 = fract(TIME * 0.16 + 0.5);
					float wa = 1.0 - abs(ph0 * 2.0 - 1.0);
					vec2 fl = fdir * fk * 9.0;  // (m a cycle: ~1.4 m/s)
					vec4 ra = texture(water_tex, water_rot(0.7) * (p - fl * ph0) / 10.0);
					vec4 rb = texture(water_tex, water_rot(0.7) * (p - fl * ph1) / 10.0 + 0.5);
					vec4 rc = texture(water_tex, water_rot(2.3) * p / 37.0 + vec2(0.006, -0.004) * TIME);
					rn = mix(rb.rg, ra.rg, wa) - 0.5;
					rn = rn * (0.45 * near + 0.08) + (rc.rg - 0.5) * 0.3;
					rh = mix(rb.a, ra.a, wa) * 0.6 + rc.a * 0.4;
				} else {
					vec4 ra = texture(water_tex, p / 14.0 - fdir * fk * TIME * 0.09);
					rn = (ra.rg - 0.5) * 0.35;
					rh = ra.a;
				}
				vec3 wn = normalize(vec3(rn.x, 1.0, rn.y));
				float rip = mix(0.5, rh, near);
				float deep = smoothstep(0.55, 0.85, ws);
				float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(wn, -vw), 0.0, 1.0), 5.0);
				vec3 body = mix(vec3(0.24, 0.32, 0.3), vec3(0.12, 0.19, 0.2), deep);
				vec3 rsky = water_sky(reflect(vw, wn), sky_col);
				vec3 riv = mix(body, rsky, clamp(0.22 + 0.7 * fres, 0.0, 0.9));
				riv *= mix(0.9, 1.08, rip);
				// painted flow streaks: long pale strokes along the current, sky-lit, carried downstream
				vec2 fq = vec2(dot(p, vec2(-fdir.y, fdir.x)), dot(p, fdir));
				float st = textureLod(paint_tex, vec2(fq.x / 4.0, (fq.y - TIME * 1.4 * fk) / 60.0), 0.0).a;
				riv = mix(riv, rsky * 1.08, smoothstep(0.62, 0.8, st) * 0.3 * near * fk);
				riv += water_sun(wn, -vw, normalize(sun_dir), 1.0 - near, near * water_q * 0.5, vec3(1.0)) * 0.7;
				riv = mix(riv, mix(dirt, vec3(0.5, 0.55, 0.5), 0.5), (1.0 - smoothstep(0.5, 0.56, ws)) * 0.35);  // (shallow, muddy edge)
				col = mix(col, riv, wv);
				water = wv;
			}
		}
	} else {
		// The corridor: CLASSIC's dry swathes, bare earth in the hollows, the high ground, rock.
		float dry_m = gp_soft(smoothstep(0.42, 0.66, m2 * 0.6 + m1 * 0.4), edge_n, 0.14);
		col = mix(col, mix(straw, grass, 0.3), dry_m);
		rel = mix(rel, rel_straw, dry_m * 0.7);
		vec3 earth = dirt * vec3(1.02, 0.94, 0.86);
		float earth_c = gp_soft(smoothstep(0.5, 0.74, m1 + 0.12 * cavity), edge_n, 0.12);
		col = mix(col, earth, earth_c);
		if (rl_on && earth_c > 0.01) {
			rel = mix(rel, rlg(p, dpx, dpy, 9.0, SW_DIRT), earth_c);
		}
		col = mix(col, mix(straw, dirt, 0.35) * 1.05, gp_soft(smoothstep(215.0, 300.0, wy + 40.0 * (m2 - 0.5)), edge_n, 0.12));
		float rk = gp_soft(smoothstep(0.12, 0.3, slope + 0.06 * (m2 - 0.5)), edge_n, 0.12);
		if (rk > 0.0) {
			col = mix(col, swg(p, dpx, dpy, 10.0, SW_ROCK).rgb, rk);
			if (rl_on) {
				rel = mix(rel, rlg(p, dpx, dpy, 10.0, SW_ROCK), rk);
			}
#ifdef CLIFF_STRATA
			col = cliff_strata(col, p, dpx, dpy, wy, nrm, slope, rk);  // (CLIFF STRATA: off unless --cliff-strata)
#endif
		}
		col *= 0.9 + 0.2 * mix(m2, edge_n, 0.5);
	}
	// The ground under the grass clumps and the bushes (the same masks ground_foliage.gdshader grows
	// them from): darker and cooler, so they sit in their own shade as the reference's do.
	// Far off, past the bushes' cards (~650 m), the same groups are painted in as deep green clumps,
	// coming in under the cards before they go: the bushes never stop at a line (no pop-in).
	if (grassy_m > 0.01) {
		float g = smoothstep(0.5, 0.75, style_vnoise(p / 31.0 + 7.3));
		float under = g * 0.85;
		if (near_k > 0.001) {
			float n = style_vnoise(p / 23.0) * 0.65 + style_vnoise(p / 7.0) * 0.35;
			float cl = smoothstep(0.45, 0.7, n);
			under = max(cl * cl * 0.7, under);
		}
		under *= (1.0 - earth_m) * grassy_m;
		col *= mix(vec3(1.0), vec3(0.72, 0.78, 0.84), under * mix(0.35, 1.0, smoothstep(0.0, 0.4, near_k)));
		float far_b = smoothstep(330.0, 490.0, dist);
		if (far_b > 0.0) {
			vec3 bush_col = vec3(0.075, 0.115, 0.045) * mix(0.85, 1.25, P1.a);
			col = mix(col, bush_col, g * (1.0 - earth_m) * grassy_m * far_b * 0.55);
		}
	}
	// Broad painted colour masses (~70 m): warmer yellow-greens and cooler deep greens.
	float macro = textureGrad(paint_tex, p / 70.0 + 0.13, dpx / 70.0, dpy / 70.0).a;
	col *= mix(vec3(1.0), mix(vec3(1.06, 1.03, 0.9), vec3(0.9, 0.98, 1.03), macro), 0.5 * (1.0 - water));
	// COMPOSITION (from height the areas read as camouflage: equal islands, equally strong, everywhere):
	// - a huge world-space colour map (~2-5 km, two turned reads): whole stretches of country warmer
	//   and lighter or cooler and deeper, so the land reads in broad painted regions;
	// - coherent bands by height: the valley floors warm, the high ground cooler and deeper;
	// - with distance the layers' value and hue drawn together (their islands still there, softer),
	//   the ground a touch less saturated and contrasty overall (the bright yellow-green kept for the
	//   sunlit patches: gp_fragment).
	if (water < 0.99) {
		mat2 hr = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
		float huge = texture(paint_tex, hr * p / 4700.0 + 0.19).a * 0.6 + texture(paint_tex, p / 2100.0 + 0.83).a * 0.4;
		float band = smoothstep(80.0, 650.0, wy + 120.0 * (huge - 0.5));
		vec3 region = mix(vec3(1.05, 1.03, 0.92), vec3(0.9, 0.96, 1.02), smoothstep(0.3, 0.7, huge));
		region *= mix(1.04, 0.9, band) * mix(vec3(1.02, 1.0, 0.96), vec3(0.95, 0.98, 1.04), band);
		col *= mix(vec3(1.0), region, 1.0 - water);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		float farc = smoothstep(300.0, 2200.0, dist) * (1.0 - water) * (1.0 - 0.5 * fbw);  // (the band stays brown far off)
		// (value toward the region's own level, hue toward grey a little: the islands calmer)
		float target = mix(0.3, 0.24, band) * mix(1.06, 0.94, huge);
		col *= mix(1.0, mix(lum, target, 0.6) / max(lum, 0.01), farc);
		// (hue: the browns and greens drawn toward the region's olive, then a little less saturated)
		vec3 olive = vec3(0.3, 0.31, 0.2) * (target / 0.28);
		float lum2 = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, olive * (lum2 / dot(olive, vec3(0.3, 0.59, 0.11))), 0.3 * farc);
		col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, mix(0.92, 0.8, farc));
	}
	// (RELIEF: the hummocks on the open grass; all of it gone into the painted average as the
	// swatches go; none on the water)
	rel.rg -= hum * 0.22 * grassy_m * (1.0 - earth_m);
	rel = mix(rel, RL_FLAT, max(mix(far_k, fo_far, fo_rel), water));
	return col;
}

// GROUND PAINTERLY's fragment: the ground, the airfield, the road, then CLASSIC's light, weather and
// output exactly (so it sits under today's sky and sun). Returns the ALBEDO.
vec3 gp_fragment(vec2 wxz, float light, float slope, float wy, float cavity, float m1, float m2, vec3 vw, float dist, vec3 view, vec3 up, vec3 gn) {
	float fw = length(fwidth(wxz));
	vec3 sd = normalize(sun_dir);
	float water = 0.0;
	vec3 col;
	vec4 rel = RL_FLAT;  // (RELIEF)
	float pvd = 0.0;  // (WET PAVING: how much of this is paving, its concrete, where water gathers on it)
	float pvc = 0.0;
	float pvr = 0.0;
	vec3 fbg;  // (THE FRONT)
	float fbw;
	float fbm;
	// The main road's distance first (ROAD v2): deep on the asphalt the ground under it never shows, so
	// it isn't painted there (unless THE FRONT's band is, whose ground the road through it is mixed with).
	// (the derivatives before any branch: across the lines, crisp even at a glancing angle)
	float sdx = wxz.x - road_x(wxz.y);
	float rdx = abs(sdx);
	if (wxz.y < road_z.x || wxz.y > road_z.y) rdx = 1.0e6;
	vec2 psc = paved_sc(wxz);  // (a paved road: the expressway, drawn as the main road; THE ROAD NETWORK's arterials narrower)
	float art = 1.0 - step(0.5, psc.y);  // (1: the nearest paved road is an arterial)
	float psd = psc.x * mix(1.0, PAVED_ART_K, art);  // (an arterial: the expressway's cross section scaled down to it)
	if (abs(psd) < rdx) {
		sdx = psd;
		rdx = abs(psd);
	} else {
		art = 0.0;
	}
	float fwr = clamp(fwidth(rdx) * 0.7, 0.004, 4.0);
	float fwy = fwidth(wxz.y);
	vec2 dwx = dFdx(wxz);
	vec2 dwy = dFdy(wxz);
	float dsx = dFdx(sdx);
	float dsy = dFdy(sdx);
	if (rdx < 9.0 && !(fb_k.x > 0.5 && fb_on > 0.5 && v_fb.z > 0.002)) {
		col = vec3(0.3);
		fbg = vec3(0.0);
		fbw = 0.0;
		fbm = 0.0;
	} else {
		col = gp_ground_tex(wxz, dwx, dwy, m1, m2, slope, wy, cavity, fw, vw, dist, water, rel, fbg, fbw, fbm, v_n, pvd);
		pvc = 0.6;  // (the towns' paving: slabs and tarmac)
	}
	// The airfield: CLASSIC's concrete and asphalt, clean (no pixel grain), the joints and markings anti-aliased.
	if (wxz.x > apron.x && wxz.x < apron.z && wxz.y > apron.y && wxz.y < apron.w) {
		vec2 jt = min(fract(wxz / 10.0), 1.0 - fract(wxz / 10.0)) * 10.0;
		// (the Developer's LASERJAGD notes 2026-10-21 #8, "still no textures on this base's concrete flooring": the
		// slabs' own concrete (concrete_tex: the base kit's apron tile, 20 m a tile, its joints on these 10 m lines;
		// tools/style/make_road_textures.py concrete()), the joints drawn over it as before)
		vec3 conc = textureGrad(concrete_tex, wxz / 20.0 + 0.5, dwx / 20.0, dwy / 20.0).rgb;
		col = conc * (0.95 + 0.08 * m2) * mix(0.84, 1.0, gp_step(0.12, min(jt.x, jt.y), fw));
		water = 0.0;
		pvd = 1.0;
		pvc = 1.0;
		pvr = 0.5 * (1.0 - smoothstep(0.2, 1.6, min(jt.x, jt.y)));  // (the slabs settle at their joints)
		rel = RL_FLAT;
	}
	if (runway.w > 0.0) {
		float rwx = abs(wxz.x - runway.x);
		if (rwx < runway.w + 3.0 && wxz.y > runway.y - 3.0 && wxz.y < runway.z + 3.0) {
			float zin = min(wxz.y - runway.y, runway.z - wxz.y);
			col = vec3(0.30, 0.30, 0.31) * (0.94 + 0.12 * m2);
			col = mix(col, vec3(0.74, 0.74, 0.70), gp_step(runway.w - 1.2, rwx, fw) * (1.0 - gp_step(runway.w, rwx, fw)));  // edge lines
			col = mix(col, vec3(0.76, 0.76, 0.72), (1.0 - gp_step(0.5, rwx, fw)) * step(fract(wxz.y / 50.0), 0.6) * step(60.0, zin));  // centre line
			if (zin > 6.0 && zin < 36.0 && rwx < runway.w - 3.0) col = mix(col, vec3(0.78, 0.78, 0.74), 1.0 - gp_step(0.5, fract(rwx / 3.6), fw / 3.6));  // piano keys
			if (zin < 3.0) col = vec3(0.8, 0.8, 0.76) * step(rwx, runway.w);  // threshold bar
			if (rwx > runway.w) col = vec3(0.45, 0.43, 0.38);  // shoulders
			pvd = 1.0 - step(runway.w, rwx);
			pvc = 0.0;
			pvr = 0.35 * smoothstep(runway.w - 6.0, runway.w - 0.5, rwx);  // (the crown drains to the edges)
			water = 0.0;
			rel = RL_FLAT;
		}
	}
	// The main road (ROAD v2, after the Developer: "streaky", "needs a painterly matching tarmac
	// textured look", "the lines a little perfect"): an old country road in painted tarmac. GPT's painted
	// tarmac swatch (tarmac_tex, world space, ~6 m a tile, mipmapped and anisotropic: its aggregate
	// crisp near, its average far, never stretched), toned by the painted wash in soft brush-sized
	// masses, the wheel paths a touch paler and smoother, oil darker between them. Cracks, tar-sealed
	// cracks and repair patches from one 32 m road-space tile of distance fields (road_crk,
	// tools/style/make_road_textures.py): hairline, branching, alligator nets in the wheel paths, the
	// sealant bands glossy, the patches irregular with sealed edges; each shown only on some stretches
	// and repeats (the tile never reads). Lines painted by hand: their edges waver, the paint worn
	// through to the grain, flaked in patches, gone in places, dirty and varying along their length,
	// the cracks running through them. A few small potholes; the crumbling edge, a grit strip with
	// broken bits of asphalt, a dusty shoulder whose width wanders, grass creeping over the edge in
	// irregular tongues, then a straw-and-green verge with bare patches. Only paint: the road's shape
	// and collision are the height field's.
	if (rdx < 24.0) {
		vec3 band_c = col;  // (THE FRONT: the band's ground here, for the road through it)
		float band_wat = water;
		float side = sdx < 0.0 ? 0.0 : 17.0;
		// (the edge's noise only out where the edge can be: it never comes in past ~9.6 m)
		float n1 = 0.5;
		float n3 = 0.5;
		float tongue = 0.0;
		float a_edge = 12.2;
		if (rdx > 8.5) {
			n1 = style_vnoise(vec2(wxz.y / 21.0, side));  // the shoulder's wander (~20 m)
			float n2 = style_vnoise(vec2(wxz.y / 7.0, side + 5.0));  // grass tongues (~7 m)
			n3 = style_vnoise(vec2(wxz.y / 37.0, side + 9.0));  // overgrown stretches (~40 m)
			tongue = smoothstep(0.55, 0.8, n2) * smoothstep(0.3, 0.65, n3) * (1.0 - road_city);
			// (the Developer: roads too crisp) the asphalt's edge wobbles and crumbles: broad wander (~15 m),
			// bites (~2.5 m) and the odd chunk gone (~1 m), so it never runs as a ruled line
			float e_w = 0.45 * (style_vnoise(vec2(wxz.y / 15.0, side + 31.0)) - 0.5);
			float e_b = 0.55 * smoothstep(0.55, 0.9, style_vnoise(vec2(wxz.y / 2.5, side + 33.0)));
			float e_c = 0.35 * smoothstep(0.7, 0.95, style_vnoise(vec2(wxz.y / 1.0, side + 37.0)));
			a_edge = 12.2 + (e_w - e_b - e_c) * (1.0 - road_city);
		}
		float grass_in = a_edge - 1.4 * tongue;  // where the grass reaches in to (over the asphalt's edge)
		vec4 V2 = textureGrad(paint_tex, wxz / 210.0 + 0.71, dwx / 210.0, dwy / 210.0);
		// the tarmac: the painted swatch (turned a little off the road's line, so its tile never lines up
		// with it), A its grain
		mat2 tr = mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96));
		vec4 tm = textureGrad(tarmac_tex, tr * wxz / 6.0 + 0.13, tr * dwx / 6.0, tr * dwy / 6.0);
		// (the road-space tile: R open cracks, G the sealant, B the patches, A the patches' ids)
		vec2 ruv = vec2(sdx / 32.0 + 0.5, wxz.y / 32.0);
		vec4 ck = textureGrad(road_crk, ruv, vec2(dsx, dwx.y) / 32.0, vec2(dsy, dwy.y) / 32.0);
		vec3 rc = col;
		float gwat = water;
		// (the verge, shoulder and grit: only out where they can show; inside that the asphalt alone)
		vec3 vg = vec3(0.0);
		vec3 verge = vec3(0.0);
		vec3 dust = vec3(0.0);
		if (rdx > 8.5) {
			vg = swg(wxz, dwx, dwy, 6.0, SW_GRASS).rgb * vec3(1.06, 0.96, 1.04);
			verge = mix(vg, swg(wxz, dwx, dwy, 6.0, SW_STRAW).rgb, 0.15 + 0.5 * smoothstep(0.5, 0.68, V2.a * 0.7 + n3 * 0.3));
			dust = swg(wxz, dwx, dwy, 9.0, SW_DIRT).rgb * vec3(1.06, 1.02, 0.96);
			float shoulder = mix(13.5 + 2.4 * (n1 - 0.5) + 1.2 * (n3 - 0.5), grass_in, smoothstep(0.0, 0.25, tongue));
			float vergeo = 19.0 + 6.0 * (style_vnoise(vec2(wxz.y / 29.0, side + 3.0)) - 0.5);
			// bare patches in the verge (~9 m noise: soft-edged, never fine)
			verge = mix(verge, dust, 0.8 * gp_step(0.7, style_vnoise(wxz / 9.0 + side), 0.05 + fw / 9.0));
			rc = mix(col, verge, 1.0 - gp_step(vergeo, rdx, 1.0 + fwr));
			rc = mix(rc, dust, 1.0 - gp_step(shoulder, rdx, 0.3 + fwr));
			// the grit kicked off the edge: a grey-brown strip just outside the asphalt, speckled with the
			// tarmac's own aggregate, broken bits of asphalt lying in it (gone into the strip's tone far off)
			float grit = 1.0 - gp_step(a_edge + 0.9 + 0.6 * style_vnoise(vec2(wxz.y / 4.0, side + 41.0)), rdx, 0.25 + fwr);
			rc = mix(rc, mix(dust, vec3(0.36, 0.35, 0.33), 0.55) * (0.82 + 0.36 * tm.a), grit * 0.75);
			float bits = gp_step(0.66, style_vnoise(wxz / 0.45 + 17.0), 0.04 + fw / 0.45) * (1.0 - smoothstep(0.1, 0.8, rdx - a_edge)) * (1.0 - smoothstep(0.06, 0.2, fw));
			rc = mix(rc, tm.rgb * 0.85, bits * 0.9);
			gwat *= gp_step(vergeo, rdx, 1.0);
			if (road_city > 0.5) {
				// (city) a mown verge out to ~19 m, the pavement's concrete slabs (3 m joints), the kerb's pale stones
				vec3 mown = vg * vec3(0.98, 1.04, 0.96);
				rc = mix(col, mown, 1.0 - gp_step(vergeo, rdx, 1.0 + fwr));
				float pv_out = a_edge + 4.6;
				vec3 slab = textureGrad(concrete_tex, wxz / 12.0 + 0.3, dwx / 12.0, dwy / 12.0).rgb * vec3(1.02, 1.0, 0.97);
				float jt = min(fract(wxz.y / 3.0), 1.0 - fract(wxz.y / 3.0)) * 3.0;
				slab *= mix(0.86, 1.0, gp_step(0.05, jt, fwy + 0.01));
				rc = mix(rc, slab, 1.0 - gp_step(pv_out, rdx, 0.05 + fwr));
				float kerb = 1.0 - gp_step(a_edge + 0.35, rdx, 0.03 + fwr);
				rc = mix(rc, vec3(0.62, 0.61, 0.58) * (0.92 + 0.12 * tm.a), kerb);
				gwat *= gp_step(pv_out, rdx, 1.0);
			}
		}
		// ---- the asphalt
		float wob = style_vnoise(vec2(wxz.y / 23.0, side + 47.0)) - 0.5;  // (the wheel paths wander)
		vec4 B = textureGrad(paint_tex, wxz / 19.0 + 0.41, dwx / 19.0, dwy / 19.0);  // (brush-sized masses)
		vec3 asph = tm.rgb * (0.9 + 0.16 * V2.a) * (0.95 + 0.08 * m2) * (0.94 + 0.12 * B.a);
		asph += vec3(0.014, 0.008, -0.006) * (B.a - 0.5) * 2.0 + vec3(-0.006, -0.002, 0.008) * (V2.a - 0.5) * 2.0;  // (warm and cool)
		// the wheel paths a touch paler and polished (less grain), oil dark between them, the crown too
		float lane = road_city > 0.5 ? min(abs(rdx - 2.8), abs(rdx - 8.4)) : abs(rdx - 5.6 + 0.5 * wob);
		float track = 1.0 - smoothstep(0.2, 0.62, abs(lane - 1.0));
		float oil = (1.0 - smoothstep(0.15, 0.55, lane)) * smoothstep(0.3, 0.7, B.a * 0.7 + V2.a * 0.3);
		asph = mix(asph, vec3(dot(asph, vec3(0.333))) * 1.05, track * 0.4) * (1.0 + 0.025 * track);
		asph *= (1.0 - 0.05 * oil) * mix(0.93, 1.0, smoothstep(0.6, 2.2, rdx));
		// dirt tracked in along the edges, and the edge's broken lip drawn dark
		asph = mix(asph, dust * 0.85, smoothstep(a_edge - 2.4, a_edge - 0.1, rdx) * 0.3);
		asph *= 1.0 - 0.3 * (1.0 - smoothstep(0.02, 0.06 + fwr, a_edge - rdx));
		// ---- the paint: faded in long stretches (~25 m), flaked in patches (~3 m), worn through to the
		// grain (where the aggregate's tops have lost it first), thinner in the wheel paths; the lines'
		// edges and ends waver a little (painted by hand), the colour dirty and varying along them.
		float mk = 1.0 - 0.45 * smoothstep(150.0, 700.0, dist);  // (the markings fade sooner with distance)
		mk *= 1.0 - smoothstep(0.1, 0.45, fbw);  // (THE FRONT: no paint left on the road through it)
		if (rdx < 0.9 + fwr || abs(rdx - 11.17) < 1.0 + fwr || (road_city > 0.5 && art < 0.5 && abs(rdx - 5.6) < 0.6 + fwr)) {  // (only near the lines; an arterial: no lane dividers)
			float fade_l = mix(0.45, 0.95, style_vnoise(vec2(wxz.y / 25.0, side + 21.0)));
			fade_l = mix(fade_l, 0.85 + 0.12 * fade_l, road_city);  // (city: kept, repainted)
			float flake = smoothstep(0.5, 0.8, style_vnoise(vec2(wxz.y / 3.0, side + rdx * 0.6 + 23.0)));
			float cov = fade_l * (1.0 - 0.75 * flake) * (1.0 - 0.4 * track);
			// (near: the grain decides where it's worn through, crisp; far: the coverage itself, no sparkle)
			float thru = clamp((cov - 1.0 + (1.0 - tm.a) * 0.9 + 0.35 * B.a) * 5.0, 0.0, 1.0);
			float paint = mix(thru, cov, smoothstep(0.03, 0.12, fw));
			float lwav = 0.06 * wob + 0.022 * (style_vnoise(vec2(wxz.y / 0.9, side + 29.0)) - 0.5);  // (the hand's waver)
			float lwe = 0.035 * (style_vnoise(vec2(wxz.y / 0.35, side + 51.0)) - 0.5);  // (the edge's raggedness)
			float aal = fwr + 0.01;
			float edge_ln = gp_step(10.95 + lwav - lwe, rdx, aal) * (1.0 - gp_step(11.4 + lwav + lwe, rdx, aal));
			vec3 white = mix(vec3(0.68, 0.67, 0.61), vec3(0.58, 0.57, 0.52), style_vnoise(vec2(wxz.y / 13.0, side + 53.0)));
			asph = mix(asph, white * (0.9 + 0.2 * tm.a), mk * paint * edge_ln);
			float dash_t = fract(wxz.y / 24.0 + 0.004 * (style_vnoise(vec2(sdx * 4.0, wxz.y / 1.3)) - 0.5));
			float dash = (1.0 - gp_step(0.3 + lwav * 0.5 + lwe, rdx, aal)) * (1.0 - gp_step(0.5, dash_t, fwy / 24.0 + 0.002));
			vec3 yel = mix(vec3(0.7, 0.6, 0.3), vec3(0.6, 0.54, 0.36), style_vnoise(vec2(wxz.y / 17.0, 91.0)));
			if (road_city > 0.5) {
				// (city) the double yellow down the middle (solid), white dashed lane dividers (8 m paint, 12 m gaps)
				float dbl = gp_step(0.1, rdx, aal) * (1.0 - gp_step(0.26, rdx, aal));
				asph = mix(asph, yel * (0.95 + 0.2 * tm.a), mk * paint * dbl);
				float ld = (1.0 - gp_step(0.075, abs(rdx - 5.6 + lwav * 0.3), aal)) * (1.0 - gp_step(0.4, fract(wxz.y / 20.0), fwy / 20.0 + 0.002));
				asph = mix(asph, white * (0.9 + 0.2 * tm.a), mk * paint * ld * (1.0 - art));
			} else {
				asph = mix(asph, yel * (0.9 + 0.2 * tm.a), mk * paint * mix(0.75, 1.0, style_vnoise(vec2(wxz.y / 30.0, 93.0))) * dash);
			}
		}
		// ---- cracks (hairline, crisp, gone before they'd shimmer), on some stretches more than others
		float px_m = sqrt(length(dwx) * length(dwy));  // (a pixel's size on the ground, m)
		float crk_on = smoothstep(0.45, 0.72, style_vnoise(vec2(sdx / 13.0, wxz.y / 41.0) + 5.3));
		float seal_on = smoothstep(0.3, 0.55, style_vnoise(vec2(sdx / 17.0, wxz.y / 57.0) + 9.1));
		crk_on *= 1.0 - 0.6 * road_city;
		crk_on = max(crk_on, smoothstep(0.1, 0.5, fbw));  // (THE FRONT: cracked all over)
		float dc = ck.r * 0.3;
		float aac = max(fwidth(dc), 0.002);
		// (the field's mips average the distance up near a line: as the footprint grows the line is drawn
		// wider and fainter to match, the same ink, so it never breaks into dashes far off)
		float hwc = 0.017 + 0.09 * max(length(dwx), length(dwy));  // (~ the mip the 4x anisotropic picks)
		float crk = (1.0 - smoothstep(hwc, hwc + aac, dc)) * (0.017 / hwc) * crk_on * (1.0 - smoothstep(0.04, 0.16, px_m));
		asph *= 1.0 - 0.3 * crk * mix(0.45, 1.0, smoothstep(0.3, 0.6, tm.a));  // (broken, lost into the aggregate here and there)
		// tar-sealed cracks: dark glossy bands (the sky a little in them at a glancing angle)
		float ds = (ck.g - 0.5) * 0.4;
		float aas = max(fwidth(ds) * 0.7, 0.002);
		float tar = (1.0 - smoothstep(-aas, aas, ds)) * seal_on * (1.0 - smoothstep(0.2, 0.6, px_m));
		vec3 tar_c = vec3(0.15, 0.15, 0.16) + gp_sky(vw) * 0.18 * pow(1.0 - abs(vw.y), 4.0);
		asph = mix(asph, tar_c, tar * 0.9);
		// repair patches: newer, darker, smoother tarmac in irregular cut shapes, their edges sealed; each
		// shown on only some repeats of the tile
		float pid = floor(ck.a * 20.0 + 0.5);
		if (pid > 0.5 && style_hash(vec2(pid, floor(wxz.y / 32.0)) + 61.0) < 0.38) {
			float dp = (ck.b - 0.5) * 2.0;
			float aap = max(fwidth(dp) * 0.7, 0.003);
			float inp = (1.0 - smoothstep(-aap, aap, dp)) * (1.0 - smoothstep(0.1, 0.4, fbw));  // (none in THE FRONT's band)
			vec3 tmean = textureLod(tarmac_tex, vec2(0.5), 12.0).rgb;
			vec3 newer = mix(asph, tmean * (0.94 + 0.12 * V2.a), 0.15) * vec3(0.92, 0.92, 0.94);
			asph = mix(asph, newer, inp);
			float seam = (1.0 - smoothstep(0.015, 0.015 + aap, abs(dp + 0.01))) * (1.0 - smoothstep(0.08, 0.3, px_m)) * (1.0 - smoothstep(0.1, 0.4, fbw));
			asph = mix(asph, tar_c, seam * 0.3);
		}
		// Potholes: one 6 x 11 m cell in ~25 holds one (deterministic from the world position): a darker
		// painted pit with a lighter broken rim, a third of them holding rainwater; faded out before
		// they're a couple of pixels (no sparkle far off).
		float pwat = 0.0;
		vec2 rq = vec2(sdx, wxz.y);
		vec2 pcl = floor(rq / vec2(6.0, 11.0));
		if (road_city < 0.5 && style_hash(pcl + 41.0) < 0.04 && rdx < 10.6) {
			vec2 ctr = (pcl + 0.5 + (vec2(style_hash(pcl + 1.7), style_hash(pcl + 2.9)) - 0.5) * 0.4) * vec2(6.0, 11.0);
			float rad = 0.3 + 0.5 * style_hash(pcl + 5.1);
			vec2 dd = (rq - ctr) / vec2(rad, rad * (1.0 + 0.6 * style_hash(pcl + 7.3)));
			float rr = length(dd) * (1.0 + 0.13 * sin(atan(dd.y, dd.x) * 3.0 + style_hash(pcl + 8.8) * 6.28));
			float aa = fwr / rad + 0.04;
			float vis = 1.0 - smoothstep(0.1, 0.25, fwr / rad);
			float hole = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, rr)) * vis;
			float rim = (1.0 - smoothstep(1.3 - aa, 1.3 + aa, rr)) * vis - hole;
			bool wet_hole = style_hash(pcl + 13.1) < 0.35;
			vec3 pit = asph * vec3(0.72, 0.71, 0.72);
			if (wet_hole) pit = mix(asph * 0.7, gp_sky(vw), 0.6);
			asph = mix(asph, asph * 1.2 + vec3(0.03, 0.025, 0.02), rim * 0.8);
			asph = mix(asph, pit, hole);
			pwat = wet_hole ? hole : 0.0;
		}
		float on_asph = 1.0 - gp_step(a_edge, rdx, fwr + 0.04);
		rc = mix(rc, asph, on_asph);
		float over = 0.0;
		if (rdx > 8.5) {
			// the grass over the asphalt's edge
			over = gp_step(grass_in, rdx, 0.15 + fwr) * smoothstep(0.02, 0.2, tongue) * on_asph;
			rc = mix(rc, mix(vg, verge, 0.5), over);
		}
		col = rc;
		water = mix(gwat, pwat, on_asph * (1.0 - over));
		// (WET PAVING: the asphalt; water in the wheel paths and along the edge, where the crown drains to)
		pvd = mix(pvd, 1.0, on_asph * (1.0 - over));
		pvc *= 1.0 - on_asph;
		pvr = mix(pvr, max(track * 0.55, smoothstep(a_edge - 2.4, a_edge - 0.7, rdx) * 0.7), on_asph);
		pvd *= 1.0 - pwat;
		rel = mix(rel, RL_FLAT, on_asph * (1.0 - over));  // (RELIEF: the asphalt flat)
		if (fbw > 0.0) {
			// THE FRONT: the verge and shoulder torn up as the land round them, the asphalt cracked all
			// over and cratered (the craters' water in it too), mud tracked over what's left and slabs of
			// it gone, the rest wet and dark; its relief only where it's broken
			float dmg = smoothstep(0.1, 0.6, fbw);
			// (the asphalt itself only DMG_ROAD as torn up as the land round it: the Developer's 0.6.7 report #6,
			// "the road out should actually be a road for the buses": through the band it read as mud, the
			// evacuation's buses driving it looked to be crossing a field. Still cracked, dirty, holed here and there)
			float dmg_r = dmg * 0.4;
			float hole = on_asph * clamp(fbm, 0.0, 1.0) * dmg_r;
			col = mix(col, band_c, (1.0 - on_asph) * dmg * 0.85);
			col = mix(col, band_c * vec3(0.9, 0.88, 0.85), on_asph * dmg_r * 0.35 * smoothstep(0.45, 0.7, B.a * 0.6 + V2.a * 0.4));
			col = mix(col, band_c, hole);
			// broken up: slabs gone and mud over 35-50% of it (their edges along the cracks' net), the rest
			// wet and dark
			float brk_n = style_vnoise(wxz / 6.0 + 7.0) * 0.7 + B.a * 0.3 - 0.06 * (1.0 - smoothstep(0.0, 0.25, dc));
			float brk = on_asph * dmg_r * gp_step(0.53, brk_n, 0.015 + fw / 6.0);
			col = mix(col, mix(vec3(0.26, 0.265, 0.25), col, 0.5), on_asph * dmg * 0.4);
			col = mix(col, band_c * 0.75, on_asph * dmg_r * 0.2);  // (ash and dirt over all of it)  // (wet, a touch lighter than the mud round it)
			col = mix(col, band_c * 0.9 + vec3(0.03, 0.02, 0.0), brk);
			water = max(water, band_wat * hole);
			pvd *= 1.0 - max(hole, brk);
			fbg.z *= 1.0 - on_asph * (1.0 - clamp(fbm, 0.0, 1.0) * dmg_r);
		}
	}
	// RELIEF: the bumps lit by the sun. The relief's normal tilts the ground's own (gn), and the light
	// changes by what that tilt does to the sun term (CLASSIC's 0.75 x N.L): a tuft's sunlit face
	// brighter (and so warmer, by the tint below), its far face and the hollows darker and cooler.
	// The cavity darkens the hollows between them; their tops catch a little more light.
	if (relief_on > 0.5) {
		vec2 dn = (rel.rg * 2.0 - 1.0) * rl_k;
		vec3 nb = normalize(vec3(gn.x + dn.x * gn.y, gn.y, gn.z + dn.y * gn.y));
		// (a softened terminator: a painted shade, not a hard black edge)
		light += clamp(0.8 * (smoothstep(-0.45, 1.0, dot(nb, sd)) - smoothstep(-0.45, 1.0, dot(gn, sd))), -0.3, 0.3);
		// (the cavity and the height: 0.5 their tile's mean, so the ground's average light is unchanged
		// and nothing bands where the relief fades)
		light *= 1.0 + 0.5 * (rel.a - 0.5);
	}
	// THE FRONT: its craters, trenches and ruts lit by the sun (not on the water).
	if (fbg.z > 0.0) {
		light += fb_light(gn, sd, fbg.xy) * fbg.z * (1.0 - water);
	}
	// CLASSIC's light (the slope's shading, the hollows), the water flat-lit; the weather; the output.
	float lit = mix(light, 0.95, water);
	// The reference's light on the land: warm where the sun falls, cool blue in the shade (a tint
	// by the slope's own sun term, neutral at the average, so the ground's brightness is unchanged).
	col *= mix(vec3(0.86, 0.92, 1.08), vec3(1.07, 1.02, 0.92), smoothstep(0.55, 1.05, light)) * mix(1.0, 0.0, water) + water;
	// (the palette: the bright yellow-green kept for the sunlit, sun-facing ground; the shade side
	// calmer, a little less saturated)
	col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, mix(0.86, 1.03, smoothstep(0.6, 1.05, light)) * (1.0 - water) + water);
	col *= 1.0 - 0.28 * wet;
	if (wx_ground.x > 0.0) {
		// WET GRASS AND DIRT (weather.gdshaderinc: the sheen, the puddles as water mirroring the sky; only in rain at
		// SKY / WEATHER FX MEDIUM and up, wx_ground being zero at LOW), flat-lit where it's water
		float grw;
		vec3 gcol = wx_ground_wet(col, wxz, slope, cavity, gp_sky(vw), view, up, vw, sd, light_tint, dist, fw, 1.0 - water, grw);
		if (pvd > 0.001) {
			// WET PAVING (in place of the general sheen and puddles there)
			float pud;
			float rw;
			vec3 pcol = gp_wet_paved(col, wxz, vw, sd, dist, fw, pvr, pvc, pud, rw);
			col = mix(gcol, pcol, pvd);
			grw = mix(grw, rw, pvd);
		} else {
			col = gcol;
		}
		lit = mix(lit, 0.95, grw);
	}
	return pow(clamp(col * lit * light_tint * (wx_cloud_shade(wxz, sd) + wx_flash.w + wx_torch(vec3(wxz.x, wy, wxz.y))), vec3(0.0), vec3(4.0)), vec3(2.2));
}

void fragment() {
	// (With MSAA a pixel on the ground's silhouette against the sky is shaded at its centre even
	// when that lies outside the triangle: the varyings are extrapolated, and on the long thin
	// triangles near the horizon that can run off to inf / NaN. A NaN or inf pixel, bloomed by the
	// glow, was a white orb with a black speck at its heart on the far hills. Clamped here, and the
	// colour clamped at the end.)
	vec2 wxz = clamp(v_wxz, vec2(-1.0e5), vec2(1.0e5));
	float pd = 0.0;
	if (patch.w > 0.0) {
		pd = max(abs(wxz.x - patch.x), abs(wxz.y - patch.y)) - patch.z;
		if (pd > 0.0) {
			discard;
		}
	}
	float light = clamp(v_light, 0.0, 2.0);
	float slope = clamp(v_slope, 0.0, 1.0);
	float wy = clamp(v_wy, -5000.0, 10000.0);
	if (cut_b.y > 0.0) {
		vec2 cr = wxz - cut_a.xy;
		float cd = dot(cr, cut_a.zw);
		float cl = abs(cr.y * cut_a.z - cr.x * cut_a.w);
		if (cd > -3.0 && cd < cut_b.y && cl < cut_b.x && wy > cut_b.z && wy < cut_b.w) {
			discard;
		}
	}
	float cavity = clamp(v_cavity, -1.0, 1.0);
	// Two macro noises at unrelated scales/angles so nothing tiles at a glance.
	float m1 = texture(ground_lin, wxz / 1100.0).r;
	vec2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wxz;
	float m2 = texture(ground_lin, r / 260.0 + 0.37).r;
	// (GROUND PAINTERLY: terrain_pl.gdshader gp_fragment)
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);  // camera -> here, world
	if (zone_barren.x > 0.5) {
		// THE HIVE (hive_ground.gdshaderinc): bare rock, lit as CLASSIC lights it (no puddles: the hollows held sky-blue rings).
		vec3 hc = zone_barren.x > 1.5 ? dust_haze(dust_ground(wxz, wy, slope, cavity, m1, m2), length(VERTEX), wy, INV_VIEW_MATRIX[3].y) * (1.0 - 0.28 * wet)  // (THE DUSTBOWL)
			: hive_dust(hive_ground(wxz, wy, slope, cavity, m1, m2), length(VERTEX), wy, INV_VIEW_MATRIX[3].y) * (1.0 - 0.28 * wet);
		ALBEDO = pow(clamp(hc * light * light_tint * (wx_cloud_shade(wxz, normalize(sun_dir)) + wx_flash.w + wx_torch(vec3(wxz.x, wy, wxz.y))), vec3(0.0), vec3(4.0)), vec3(2.2));
	} else {
		ALBEDO = gp_fragment(wxz, light, slope, wy, cavity, m1, m2, vw, length(VERTEX), VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, normalize(v_n));
	}
	if (patch.w > 0.0 && pd > -1.2) {
		ALBEDO = vec3(0.95, 0.75, 0.2);  // the patch's border
	}
#ifdef LIT_GROUND
	vec3 lit_f = ALBEDO;  // (the unshaded colour)
	ALBEDO = lit_f * lit_share / max(lit_amb, vec3(0.02));
	EMISSION = lit_f * (1.0 - lit_share);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
#endif
}

#ifdef LIT_GROUND
// ALBEDO x (this x the light) = the unshaded colour x the light: the world's lights on the painted colour.
void light() {
	vec3 k = max(lit_amb, vec3(0.02)) / lit_share;
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		// (the sun is already in the painted colour; only its shadow is taken back out: lit_shadow of the colour)
		DIFFUSE_LIGHT -= k * lit_shadow * (1.0 - ATTENUATION) * step(0.001, nl);
	} else {
		DIFFUSE_LIGHT += k * LIGHT_COLOR * ATTENUATION * nl / PI * lit_lights;
	}
}
#endif
