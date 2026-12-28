shader_type spatial;
// LIT_GROUND (DefenceMeshes.trench_sync: made from this code with the define in front while TerrainView's LIT GROUND is
// on): the same colour carried through the engine's lighting as the painted ground's is, so the sun's SHADOWS (TSFs,
// BETA, the berms themselves), CONTACT SHADING and the world's lights reach the trenches as they reach the ground.
#ifdef LIT_GROUND
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform vec3 lit_amb = vec3(0.16, 0.17, 0.19);
uniform float lit_share = 2.5;
uniform float lit_lights = 1.0;
uniform float lit_shadow = 0.45;
#else
render_mode unshaded, cull_disabled;
#endif
// (the flat marks on the ground, 0.2-0.35 m over it, would lie across the cut over the duckboards: Gore's and
// SlideMarks' draw nowhere this reference is, Gore.TRENCH_REF; the ground's shaders write 0 back where they're in front)
stencil_mode write, compare_always, 4;
// THE TRENCHES (scripts/defence_meshes.gd _trench, scripts/defences.gd draws them; the Developer 2026-11-16: "they
// really stick out vs our better graphics now"): the earthworks drawn as the ground is, lit the same way (its sun,
// tint, cloud shadows and rain), so the berms sit in the land instead of reading as flat vertex-colour strips.
// DefenceMeshes.trench_sync keeps this material in step with TerrainView (the weather's look, GROUND CLASSIC /
// PAINTERLY, LIT GROUND and its ambient, THE FRONT's band).
//
// Per vertex (written by _trench / _bag_strip, kept in the build cache):
//   COLOR.rgb  a shade (display terms, ~0.85..1.1: each segment / bag a little different)
//   COLOR.a    packed: material * 32 + style * 8 (/ 255): flat, from the provoking vertex
//   UV         the trench's profile: x = u (m across from the centre line, + toward the enemy), y = height above
//              the ground there (m). Sandbags: the bag's own 0..1 x 0..1 (for its pillow shape).
//   UV2        the across direction (world xz, unit)
// Materials: 0 spoil (berms, outer slopes), 1 revetted wall, 2 mud floor, 3 duckboards, 4 sandbags, 5 firing step,
// 6 revetment posts. Styles: 0 fire, 1 support, 2 communication.
//
// - The berms take the ground's own colour round them: the ground's cover (grass, straw, the dry swathes, THE FRONT's
//   trampled grass and mud; CLASSIC's grass / dry / dirt) worked out per vertex from the same maps and noises the
//   ground's shader reads (its broad terms: the parts that show from a TSF's height), the spoil's earth showing
//   through it toward the crest and the cut's lip.
// - Detail: the trenches' own tiles (tools/trench_tex.py: berm soil, revetment planks, floor mud, burlap; albedo detail
//   and a normal map each, in two texture arrays), and the sandbags' pillow shape. detail = false (POTATO): the plain
//   colours, no tiles.
// - Light: the ground's (0.35 ambient + 0.75 N.sun, warm sun / cool shade, the cloud shadows, the rain's darkening).
// - In the cut: the sky it sees (ambient occlusion) and the sun's shadow from the parapet and parados, worked out
//   from the profile (a long wall each side: exact for a straight run, at no cost), so a trench's floor and walls
//   are dark and shadowed with or without SHADOWS. Rain: puddles on the floor (weather.gdshaderinc), a sheen.

#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"
#include "res://shaders/front_line.gdshaderinc"  // (THE FRONT: fb_line, fb_war; its uniforms from FrontBand.params)

uniform sampler2DArray swatch : filter_linear_mipmap_anisotropic, repeat_enable;  // assets/terrain/painterly_swatches.png
uniform sampler2DArray tr_alb : filter_linear_mipmap_anisotropic, repeat_enable;  // assets/props/trench/trench_albedo.png
uniform sampler2DArray tr_nrm : filter_linear_mipmap_anisotropic, repeat_enable;  // assets/props/trench/trench_normal.png
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;  // assets/terrain/painterly_ground.png (the ground's)
uniform sampler2D ground_lin : filter_linear_mipmap, repeat_enable;  // (the ground's macro noise: TerrainView's)
uniform sampler2D zone_lin : filter_linear, repeat_disable;  // (the zone map: Terrain.map_texture)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // assets/tsf/armour_noise.png
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform vec3 sky_col = vec3(0.6, 0.64, 0.68);
uniform bool classic = false;  // GROUND CLASSIC's colours for the cover
uniform bool detail = true;  // (POTATO: false)
global uniform vec2 origin_xz;
global uniform float zone_on;

const float T_N = 1025.0;  // (height.gdshaderinc's zone grid)
const float T_HALF = 16000.0;
const float T_CELL = 32000.0 / 1024.0;
const float SW_GRASS = 0.0;
const float SW_STRAW = 1.0;
const float SW_DIRT = 7.0;
const float SW_FLOWERS = 8.0;
const float S_BERM = 0.0;
const float S_PLANKS = 1.0;
const float S_MUD = 2.0;
const float S_BURLAP = 3.0;

// Each style's parapet (front) and parados (rear) edges the cut sees past: (u front, h front, u rear, h rear).
// (FIRE: the sandbags' top course; SUPPORT: its one course; COMM: the plain banks. As defence_meshes.gd's profiles.)
const vec4 EDGE[3] = vec4[3](vec4(1.2, 1.94, -1.25, 1.15), vec4(1.12, 1.44, -1.05, 1.1), vec4(0.8, 0.95, -0.8, 0.95));

varying vec3 v_w;
varying vec3 v_n;
varying vec3 v_shade;
varying flat float v_pk;
varying vec2 v_prof;
varying vec2 v_ax;
varying vec3 v_cover;
#ifdef LIT_GROUND
varying float v_shr;  // (this pixel's ambient share: 1 in the cut, where its own AO is already in the colour)
varying float v_sunv;  // (the sun past the parapet / parados here: the shadow map's shade only where that's 1)
#endif

float lum(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

float gp_soft(float x, float n, float w) {
	return smoothstep(0.5 - w, 0.5 + w, x + 0.3 * (n - 0.5));
}

// The ground's colour here (display terms, before its light), its broad terms only: terrain_pl.gdshader
// gp_ground_tex's far averages (grass and straw by the painted wash, the flowers, the dry swathes and the high ground,
// THE FRONT's trampled grass and churned mud), terrain.gdshader's for CLASSIC. Per vertex (textureLod).
vec3 ground_cover(vec2 p, float wy) {
	float m1 = textureLod(ground_lin, p / 1100.0, 0.0).r;
	vec2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
	float m2 = textureLod(ground_lin, r / 260.0 + 0.37, 0.0).r;
	vec3 col;
	if (classic) {
		vec3 grass = vec3(0.38, 0.45, 0.25);
		vec3 dry = vec3(0.53, 0.5, 0.32);
		col = mix(grass, dry, smoothstep(0.42, 0.58, smoothstep(zone_on > 0.5 ? 0.45 : 0.42, zone_on > 0.5 ? 0.7 : 0.66, m2 * 0.6 + m1 * 0.4)));
		if (zone_on < 0.5) {
			col = mix(col, vec3(0.5, 0.42, 0.31), smoothstep(0.42, 0.58, smoothstep(0.5, 0.74, m1)));
			col *= 0.86 + 0.28 * m2;
		}
		return col;
	}
	vec4 P2 = textureLod(paint_tex, p / 210.0 + 0.31, 2.0);
	vec4 P3 = textureLod(paint_tex, p / 900.0 + 0.57, 2.0);
	vec4 P1 = textureLod(paint_tex, p / 47.0 + 0.77, 2.0);
	float edge_n = (P2.a * 0.5 + P3.a * 0.5) * 0.65 + P1.a * 0.35;
	vec3 grass = textureLod(swatch, vec3(0.5, 0.5, SW_GRASS), 12.0).rgb * mix(0.86, 1.14, P1.a);
	vec3 straw = textureLod(swatch, vec3(0.5, 0.5, SW_STRAW), 12.0).rgb * vec3(0.92, 0.9, 0.84) * mix(0.9, 1.1, P1.a);
	straw = mix(vec3(lum(straw)), straw, 0.82);
	grass *= vec3(1.1, 1.08, 1.3) * mix(vec3(1.0), vec3(0.95, 0.965, 0.86), 0.12);
	float straw_k = smoothstep(0.58, 0.74, 0.3 + P1.r * 0.4) * 0.7;
	col = mix(grass, straw * 1.08, straw_k);
	float fl = smoothstep(0.64, 0.72, P2.a) * (1.0 - smoothstep(0.75, 0.85, P3.a));
	col = mix(col, textureLod(swatch, vec3(0.5, 0.5, SW_FLOWERS), 12.0).rgb, fl * 0.8);
	vec3 dirt = textureLod(swatch, vec3(0.5, 0.5, SW_DIRT), 12.0).rgb;
	float mk = 0.92 + 0.16 * mix(m2, edge_n, 0.5);
	if (zone_on > 0.5) {
		float dry_m = gp_soft(smoothstep(0.45, 0.7, m2 * 0.45 + m1 * 0.3 + 0.25 * smoothstep(60.0, 500.0, wy) + 0.05), edge_n, 0.14);
		col = mix(col, mix(straw, grass, 0.3), dry_m);
		col = mix(col, mix(straw, dirt, 0.35) * 1.05, gp_soft(smoothstep(700.0, 860.0, wy + 60.0 * (m2 - 0.5)), edge_n, 0.12));
	} else {
		// the corridor: the dry swathes, bare earth where m1 is high, the high ground
		float dry_m = gp_soft(smoothstep(0.42, 0.66, m2 * 0.6 + m1 * 0.4), edge_n, 0.14);
		col = mix(col, mix(straw, grass, 0.3), dry_m);
		col = mix(col, dirt * vec3(1.02, 0.94, 0.86), gp_soft(smoothstep(0.5, 0.74, m1), edge_n, 0.12));
		col = mix(col, mix(straw, dirt, 0.35) * 1.05, gp_soft(smoothstep(215.0, 300.0, wy + 40.0 * (m2 - 0.5)), edge_n, 0.12));
		mk = 0.9 + 0.2 * mix(m2, edge_n, 0.5);
	}
	if (fb_k.x > 0.5 && fb_on > 0.5) {
		// THE FRONT (front_band.gdshaderinc fb_paint's cover): trampled, yellowed grass, then churned mud
		vec3 l = fb_line(p);
		float w = fb_war(p, l);
		if (w > 0.002) {
			vec4 N1 = textureLod(paint_tex, p / 61.0 + 0.47, 2.0);
			vec4 N2 = textureLod(paint_tex, p / 19.0 + 0.83, 2.0);
			float churn_n = style_vnoise(p / 37.0 + 5.9);
			float dead = smoothstep(0.25, 0.65, w + 0.3 * (N1.a - 0.5)) * 0.85;
			vec3 dgrass = mix(vec3(0.412, 0.396, 0.216), vec3(0.325, 0.404, 0.188), smoothstep(0.55, 0.75, N1.b * 0.6 + churn_n * 0.4) * 0.75);
			col = mix(col, mix(col, dgrass, 0.8), dead);
			float mud_m = smoothstep(0.45, 0.6, w + 0.3 * (churn_n - 0.5) + 0.25 * (N2.a - 0.5));
			col = mix(col, mix(vec3(0.239, 0.212, 0.165), vec3(0.282, 0.231, 0.176), 0.6), mud_m);
		}
	}
	col *= mk;
	// the bushes' and clumps' shade far off, the ~70 m painted colour masses, the huge regions (gp_ground_tex's)
	col *= mix(vec3(1.0), vec3(0.72, 0.78, 0.84), smoothstep(0.5, 0.75, style_vnoise(p / 31.0 + 7.3)) * 0.85 * 0.35);
	float macro = textureLod(paint_tex, p / 70.0 + 0.13, 2.0).a;
	col *= mix(vec3(1.0), mix(vec3(1.06, 1.03, 0.9), vec3(0.9, 0.98, 1.03), macro), 0.5);
	mat2 hr = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	float huge = textureLod(paint_tex, hr * p / 4700.0 + 0.19, 0.0).a * 0.6 + textureLod(paint_tex, p / 2100.0 + 0.83, 0.0).a * 0.4;
	float band = smoothstep(80.0, 650.0, wy + 120.0 * (huge - 0.5));
	vec3 region = mix(vec3(1.05, 1.03, 0.92), vec3(0.9, 0.96, 1.02), smoothstep(0.3, 0.7, huge));
	region *= mix(1.04, 0.9, band) * mix(vec3(1.02, 1.0, 0.96), vec3(0.95, 0.98, 1.04), band);
	return col * region;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_w = wp.xyz + vec3(origin_xz.x, 0.0, origin_xz.y);
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_shade = COLOR.rgb;
	v_pk = floor(COLOR.a * 255.0 + 0.5);
	v_prof = UV;
	v_ax = UV2;
	v_cover = v_pk < 31.5 ? ground_cover(v_w.xz, v_w.y) : vec3(0.0);  // (the berms only)
}

// A tile's detail (x2 around its mean, so the colour keeps its value) and its normal's xy (tangent space, -1..1).
vec3 tile(vec2 p, float s) {
	return texture(tr_alb, vec3(p, s)).rgb * 2.0;
}

vec2 tnrm(vec2 p, float s) {
	return texture(tr_nrm, vec3(p, s)).rg * 2.0 - 1.0;
}

void fragment() {
	int mat = int(v_pk / 32.0);
	int sty = clamp(int(mod(v_pk, 32.0) / 8.0), 0, 2);
	vec2 wxz = v_w.xz;
	vec3 n = normalize(v_n);
	vec3 sd = normalize(sun_dir);
	vec2 ax = length(v_ax) > 0.01 ? normalize(v_ax) : vec2(0.0, 1.0);
	vec2 al = vec2(-ax.y, ax.x);
	float u = v_prof.x;
	float h = v_prof.y;
	float dist = length(VERTEX);
	float fw = max(length(dFdx(wxz)), length(dFdy(wxz)));  // (the pixel's footprint, m)
	vec4 nz = texture(noise_tex, wxz / 23.0 + vec2(0.31, 0.77));
	float dk = detail ? 1.0 - smoothstep(0.15, 0.6, fw) : 0.0;  // (the tiles' share: gone by ~400 m, and on POTATO)
	vec2 bump = vec2(0.0);  // (the tile's normal: xy in the face's own frame, bt = up / along)
	vec3 col;
	if (mat == 0) {
		// spoil: the ground's own cover over the berm (its colour round here: v_cover), thinning toward the crest and
		// the cut's lip where the earth thrown up shows through, packed dirt with clods and stones
		vec3 earth = vec3(0.37, 0.31, 0.24) * (0.88 + 0.24 * nz.r);
		earth = mix(earth, v_cover * 0.85, 0.35);  // (the place's own tone in it: dust and litter off the ground round it)
		float nmix = nz.g * 0.55 + texture(noise_tex, wxz / 4.3).r * 0.45;
		float cov = mix(0.92, 0.55, smoothstep(0.0, 1.1, h));
		float gr = smoothstep(1.0 - cov - 0.1, 1.0 - cov + 0.1, nmix);
		gr = max(gr, (1.0 - smoothstep(-0.1, 0.35, h)));
		gr = mix(gr, 1.0, smoothstep(80.0, 400.0, dist) * 0.45);  // (far off the bare patches are specks: the cover reads)
		vec3 cover = v_cover;
		if (dk > 0.0) {
			vec2 tp = wxz / 4.0;
			vec3 t = mix(tile(tp, S_BERM), tile(mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * wxz / 1.7 + 0.37, S_BERM), 0.35);
			earth *= mix(vec3(1.0), t, dk);
			// (the cover's own grain: the ground's swatch as a ratio to its average, as the ground's blades)
			if (!classic) {
				vec3 sg = texture(swatch, vec3(wxz / 6.0, SW_STRAW)).rgb / max(textureLod(swatch, vec3(0.5, 0.5, SW_STRAW), 12.0).rgb, vec3(0.05));
				cover *= mix(vec3(1.0), mix(vec3(lum(sg)), sg, 0.3), dk * 0.8);
			}
			bump = tnrm(tp, S_BERM) * dk * (1.0 - gr * 0.6);
		}
		col = mix(earth, cover, gr);
	} else if (mat == 2) {
		// the floor: trodden wet mud, dark
		col = vec3(0.25, 0.2, 0.15);
		if (dk > 0.0) {
			col *= mix(vec3(1.0), tile(wxz / 3.0, S_MUD), dk);
			bump = tnrm(wxz / 3.0, S_MUD) * dk;
		}
	} else if (mat == 4) {
		// sandbags: burlap, a pillow each (dark seams between, the belly catching the light), the weave close by
		vec2 b = v_prof;
		float e = min(min(b.x, 1.0 - b.x) * 1.7, min(b.y, 1.0 - b.y));
		float pillow = smoothstep(0.0, 0.22, e);
		vec3 burlap = vec3(0.5, 0.44, 0.32) * (0.9 + 0.2 * nz.r);
		col = burlap * mix(0.52, 1.06, pillow);
		if (dk > 0.0) {
			vec2 bp = vec2(dot(wxz, al), v_w.y + dot(wxz, ax)) / 0.6;
			col *= mix(vec3(1.0), tile(bp, S_BURLAP), dk);
		}
		col *= mix(vec3(1.0), vec3(0.8, 0.76, 0.7), smoothstep(0.55, 0.85, nz.a));  // (mud splashed, stained)
	} else {
		// timber: the revetment's boards (along the trench), the duckboards' slats (across it), the posts (upright)
		vec2 p;
		vec3 tint = vec3(0.42, 0.35, 0.26);
		if (mat == 3 || mat == 5) {
			p = vec2(dot(wxz, mat == 3 ? ax : al), dot(wxz, mat == 3 ? al : ax));
			tint = vec3(0.5, 0.42, 0.3);
		} else if (mat == 6) {
			p = vec2(v_w.y, dot(wxz, al));
			tint = vec3(0.32, 0.25, 0.18);
		} else {
			p = vec2(dot(wxz, al), v_w.y);
		}
		col = tint;
		if (dk > 0.0) {
			col *= mix(vec3(1.0), tile(p / 2.0, S_PLANKS), dk);
			bump = (mat == 1 ? tnrm(p / 2.0, S_PLANKS) : vec2(0.0)) * dk;
		}
		if (mat == 1) {
			// mud splashed up the foot of the walls
			col = mix(col, vec3(0.2, 0.17, 0.13), (1.0 - smoothstep(0.05, 0.45, h)) * 0.6);
		}
	}
	col *= v_shade;
	// (the tile's bumps on the face's normal: on the ground-facing berms and floor in world xz, on the walls along
	// the trench and up)
	if (bump != vec2(0.0)) {
		vec3 tb = mat == 1 ? vec3(al.x, 0.0, al.y) : vec3(1.0, 0.0, 0.0);
		vec3 bb = mat == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, -1.0);
		n = normalize(n + (tb * bump.x + bb * bump.y) * 0.6);
	}
	// ---- the light, as the painted ground's (terrain_pl.gdshader: 0.35 + 0.75 N.sun), with the cut's own sky and
	// sun: the parapet and the parados as two long walls, from where this pixel sits in the profile
	float sunk = max(dot(n, sd), 0.0);
	float ao = 1.0;
	float bounce = 0.0;
	if (mat != 4 && mat != 0 || (mat == 0 && h < 1.0 && u > EDGE[sty].z && u < EDGE[sty].x)) {
		vec4 EG = EDGE[sty];
		if (u > EG.z - 0.05 && u < EG.x + 0.05) {
			float tf = max(EG.y - h, 0.0) / max(EG.x - u, 0.05);
			float tr = max(EG.w - h, 0.0) / max(u - EG.z, 0.05);
			// the sky it sees (a slot between two walls: what's left of the half circle)
			float vis = clamp(1.0 - (atan(tf) + atan(tr)) / PI, 0.0, 1.0);
			ao = mix(0.58, 1.0, vis);
			bounce = 0.07 * (1.0 - vis);  // (the sunlit walls and floor lighting the shade a little)
			// the sun past the nearer edge its way: in shade below the line from the edge to the sun
			float su = dot(sd.xz, ax);
			float ts = sd.y / max(abs(su), 1.0e-3);
			float th = su > 0.0 ? tf : tr;
			sunk *= smoothstep(th * 0.85 - 0.05, th * 1.15 + 0.05, ts);
		}
	}
	// (the earthworks' faces lit as the ground; the timber and the bags a softer painted light, as the props')
	float light = (mat == 0 ? 0.35 + 0.75 * sunk : 0.46 + 0.66 * sunk) * ao + bounce;
#ifdef LIT_GROUND
	// (in the cut its own sky and sun are already in the colour: no negative share for CONTACT SHADING to turn
	// black, and the shadow map's shade only where the profile left the sun in)
	v_shr = ao < 0.999 ? 1.0 : lit_share;
	v_sunv = max(dot(n, sd), 0.0) > 0.001 ? clamp(sunk / max(dot(n, sd), 0.001), 0.0, 1.0) : 1.0;
#endif
	col *= mix(vec3(0.86, 0.92, 1.08), vec3(1.07, 1.02, 0.92), smoothstep(0.55, 1.05, light));
	col = mix(vec3(lum(col)), col, mix(0.86, 1.03, smoothstep(0.6, 1.05, light)));
	col *= 1.0 - 0.28 * wet;
	float lit = light;
	if (wx_ground.x > 0.0 || wx_ground.y > 0.0) {
		// rain: the sheen, and the floor's puddles (always a hollow: cavity 1)
		vec3 vw = normalize(v_w - (INV_VIEW_MATRIX[3].xyz + vec3(origin_xz.x, 0.0, origin_xz.y)));
		vec3 view = VIEW;
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		float g = clamp(-vw.y, 0.0, 1.0);
		vec3 sky = mix(sky_col * 1.04 + vec3(0.02), sky_col * vec3(0.6, 0.76, 1.02), sqrt(g));
		float rw = 0.0;
		bool flat_floor = mat == 2;
		col = wx_ground_wet(col, wxz, flat_floor ? 0.0 : 1.0 - n.y, flat_floor ? 1.0 : 0.0, sky, view, up, vw, sd, light_tint, dist, fw, 1.0, rw);
		lit = mix(lit, 0.95 * ao, rw);
	}
	ALBEDO = pow(clamp(col * lit * light_tint * (wx_cloud_shade(wxz, sd) + wx_flash.w + wx_torch(v_w)), vec3(0.0), vec3(4.0)), vec3(2.2));
#ifdef LIT_GROUND
	// (as terrain_pl.gdshader's LIT GROUND: most of it carried as EMISSION, a share as ALBEDO under the ambient)
	vec3 lit_f = ALBEDO;
	ALBEDO = lit_f * v_shr / max(lit_amb, vec3(0.02));
	EMISSION = lit_f * (1.0 - v_shr);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_n), 0.0)).xyz);  // (the mesh's own, whichever side: the shadow test's N.L)
#endif
}

#ifdef LIT_GROUND
// (terrain_pl.gdshader's: the sun is already in the colour, only its shadow taken back out; the world's lights added)
void light() {
	vec3 k = max(lit_amb, vec3(0.02)) / v_shr;
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT -= k * lit_shadow * (1.0 - ATTENUATION) * step(0.001, nl) * v_sunv;
	} else {
		DIFFUSE_LIGHT += k * LIGHT_COLOR * ATTENUATION * nl / PI * lit_lights;
	}
}
#endif
