shader_type spatial;
// GROUND PAINTERLY's grass tufts and bushes (graphics layer 1, TerrainView._make_foliage): GPT's painted
// foliage cards (assets/props/painterly_cards.png, 4 x 3: sugi, 3 sugi, broadleaf, small bush / wide
// bush, green tuft, straw tuft, susuki / bamboo, reeds, wildflowers, autumn bush) on two crossed quads.
// One MultiMesh per kind, its instances a W x W grid of cells wrapping round the camera (each instance
// owns the world cell congruent to it, mod W, nearest the camera): no CPU work, nothing networked, the
// same plants at the same spots on every machine (a hash of the cell and the ground). Cosmetic: nothing
// to hit. No pop-in: whether a cell holds a plant never depends on the distance, and over the last 40%
// of the reach each one shrinks and dissolves (alpha to coverage) into the painted ground's grass.
// Where they grow follows terrain_pl.gdshader gp_ground_tex: tufts in the grass (gathered in clumps,
// thick along the field edges), a few straw tufts on the earth, bushes in loose groups.
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_opaque;

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"
#include "res://shaders/wind_gust.gdshaderinc"  // (wx_wind, the gusts)

uniform int kind = 0;  // 0 tufts, 1 bushes, 2 blades, 3 far bushes (the bushes' own spots, one card each)
uniform float cell = 1.8;
uniform int grid = 96;
uniform float reach = 85.0;
uniform float density = 1.0;
uniform float cone_cos = 0.26;  // (cos of the cone's half angle, ~75 degrees: wider than the view)
uniform sampler2D cards : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cards2 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;  // (more ground cover: painterly_tufts2.png)
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;  // (the ground's painted wash)
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform vec2 road_z = vec2(-1.0e9, 1.0e9);
uniform vec4 runway = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 apron = vec4(0.0, 0.0, 0.0, 0.0);
uniform float sea_level = -1000000.0;
uniform vec4 patch = vec4(0.0, 0.0, 0.0, -1.0);  // (the test patch: only inside it)

uniform bool solid = false;
uniform float near_reach = 190.0;  // (kind 3: the near bushes' reach; the far cards take over across its last 40%)
uniform bool blades = false;  // (kind 2: the blade-grass carpet near the ground: TerrainView._blade_mesh)  // (the bushes: a low-poly lumpy mesh, not a card: TerrainView._bush_mesh)
varying vec3 v_col;
varying vec3 v_n;
varying vec3 v_w;
varying float v_up;
varying vec2 v_card;
varying float v_atlas;  // 0 cards, 1 cards2
varying float v_fade;
varying float v_in;  // (kind 3: how far the near bush has dissolved here: the far card fills in the rest)

void kill(inout vec3 v) {
	v = vec3(0.0, 0.0, 10.0);  // (behind the camera: nothing drawn)
}

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 camw = cam.xz + origin_xz;
	float id = float(INSTANCE_ID);
	float W = float(grid);
	vec2 slot = vec2(mod(id, W), floor(id / W));
	// A cone, not a circle (the Developer: the game is flown first-person): the grid is centred ahead
	// of the camera, so its cells reach about half as far again in front, and a cell outside a cone a
	// little wider than the view is dropped at once (the cheapest test first). A small circle round
	// the camera is always kept (looking down). Where a plant stands is still the world's alone, so
	// turning shows the same plants, already there: nothing pops.
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	float fl = length(fwd.xz);
	vec2 f2 = fl > 0.25 ? fwd.xz / fl : vec2(0.0);
	vec2 centre = camw + f2 * reach * 0.42;
	vec2 cc = floor(centre / cell);
	vec2 k = slot + W * floor((cc - slot) / W + 0.5);
	vec2 p = (k + 0.1 + 0.8 * vec2(style_hash(k + 1.7), style_hash(k + 9.1))) * cell;
	float d = distance(p, camw);
	if (fl > 0.25 && d > 14.0 && dot((p - camw) / d, f2) < cone_cos) {
		d = 1.0e9;  // (outside the cone: killed by the reach test below)
	}
	float h0 = style_hash(k * 1.31 + float(kind == 3 ? 1 : kind) * 17.0);  // (kind 3: the bushes' own)
	float hv = style_hash(k + 2.9);
	float adx = abs(p.x - road_x(p.y));
	bool on_road = p.y > road_z.x && p.y < road_z.y;
	bool clear = d < reach && !(kind == 3 && d < near_reach * 0.6) && !(on_road && adx < 9.0) && !(abs(paved_sd(p)) < 13.0)
		&& !(p.x > apron.x - 25.0 && p.x < apron.z + 25.0 && p.y > apron.y - 25.0 && p.y < apron.w + 25.0)
		&& !(runway.w > 0.0 && abs(p.x - runway.x) < runway.w + 40.0 && p.y > runway.y - 60.0 && p.y < runway.z + 60.0)
		&& !(patch.w > 0.0 && max(abs(p.x - patch.x), abs(p.y - patch.y)) > patch.z)
		&& !(zone_barren.x > 0.5);  // (THE HIVE: nothing grows)
	if (!clear) {
		kill(VERTEX);
	} else {
		vec4 zm = zone_on > 0.5 ? terrain_zone(p) : vec4(0.0);
		// The ground's own masks (gp_ground_tex): the farmland's earth, forest, settled ground, water.
		float P2 = textureLod(paint_tex, p / 210.0 + 0.31, 0.0).a;
		float P3 = textureLod(paint_tex, p / 900.0 + 0.57, 0.0).a;
		float e = P2 * 0.7 + P3 * 0.3;
		float farm = step(0.5, zm.g + 0.3 * (P3 - 0.5));
		float earth = farm * smoothstep(0.6, 0.69, e);
		float fedge = farm * smoothstep(0.55, 0.61, e) * (1.0 - smoothstep(0.65, 0.71, e));  // (round an earth patch)
		float fo = step(0.5, zm.a + 0.2 * (P2 - 0.5));
		float settled = smoothstep(0.55, 0.8, zm.r * (1.0 - zm.g) * (1.0 - zm.a));
		float wet_g = smoothstep(0.3, 0.5, zm.b);
		float grassy = (1.0 - earth) * (1.0 - fo) * (1.0 - settled) * (1.0 - wet_g);
		float verge = on_road ? (1.0 - smoothstep(14.0, 18.0, adx)) : 0.0;
		float n = style_vnoise(p / 23.0) * 0.65 + style_vnoise(p / 7.0) * 0.35;
		float want;
		vec2 tile;
		float hgt;
		float wid;
		if (kind == 2) {
			// the blade carpet: all through the grass, thinner at the field edges, none on the earth
			float cl = smoothstep(0.35, 0.7, n);
			want = grassy * (0.55 + 0.45 * cl) + fedge * 0.5 + verge * 0.5;
			tile = vec2(0.0);
			hgt = 0.75 * (0.7 + 0.6 * style_hash(k + 3.7));
			wid = 1.0;
		} else if (kind == 0) {
			// tufts in clumps through the grass, thick round the earth and along the road
			float cl = smoothstep(0.45, 0.7, n);
			want = grassy * (0.05 + 1.1 * cl * cl) + fedge * 1.2 + verge * 0.7 + earth * 0.012;
			// Sixteen kinds of ground cover, weighted: mostly grass clumps (lush, thin, mixed, dry), now
			// and then dock, clover, fern, sedge, flowering grass, weeds, a sapling, susuki.
			// [atlas, tile, height m, width / height]
			v_atlas = 1.0;
			hgt = 1.3;
			float wr = 1.5;
			if (hv < 0.17) { tile = vec2(0.0, 0.0); hgt = 1.2; wr = 1.6; }
			else if (hv < 0.25) { tile = vec2(1.0, 0.0); hgt = 1.5; wr = 0.9; }
			else if (hv < 0.40) { tile = vec2(2.0, 0.0); hgt = 1.3; }
			else if (hv < 0.48) { tile = vec2(3.0, 0.0); hgt = 1.3; }
			else if (hv < 0.52) { tile = vec2(0.0, 1.0); hgt = 0.9; wr = 1.6; }
			else if (hv < 0.60) { tile = vec2(1.0, 1.0); hgt = 0.55; wr = 3.0; }
			else if (hv < 0.64) { tile = vec2(2.0, 1.0); hgt = 1.1; wr = 1.6; }
			else if (hv < 0.69) { tile = vec2(3.0, 1.0); hgt = 1.5; wr = 1.1; }
			else if (hv < 0.75) { tile = vec2(0.0, 2.0); hgt = 1.1; }
			else if (hv < 0.81) { tile = vec2(1.0, 2.0); hgt = 1.1; }
			else if (hv < 0.87) { tile = vec2(2.0, 2.0); hgt = 1.2; }
			else if (hv < 0.89) { tile = vec2(3.0, 2.0); hgt = 2.3; wr = 0.9; }
			else {
				v_atlas = 0.0;
				tile = hv < 0.93 ? vec2(1.0, 1.0) : (hv < 0.96 ? vec2(2.0, 1.0) : (hv < 0.98 ? vec2(3.0, 1.0) : vec2(2.0, 2.0)));
				hgt = tile == vec2(3.0, 1.0) ? 2.2 : 1.3;
			}
			if (earth > 0.5) {  // (on the earth: a dry clump now and then)
				v_atlas = 1.0;
				tile = hv < 0.5 ? vec2(3.0, 0.0) : vec2(2.0, 2.0);
				hgt = 1.1;
				wr = 1.5;
			}
			hgt *= 1.3;
			wid = hgt * wr;
		} else {
			// bushes in loose groups through the grass and along the edges
			float g = smoothstep(0.5, 0.75, style_vnoise(p / 31.0 + 7.3));
			want = grassy * g * 0.9 + fedge * 0.75 + verge * 0.4;
			tile = hv < 0.5 ? vec2(3.0, 0.0) : vec2(0.0, 1.0);  // (summer: no autumn bushes)
			v_atlas = 0.0;
			hgt = tile.y == 1.0 ? 3.0 : 3.4;
			wid = tile.y == 1.0 ? 6.0 : 4.0;
			if (solid) {
				// round bushes and low wide ones
				hgt = hv < 0.5 ? 2.6 : 2.0;
				wid = hv < 0.5 ? 3.4 : 5.2;
				float sz = 0.55 + 0.9 * style_hash(k + 8.8);  // (from a knee-high shrub to a big clump)
				hgt *= sz;
				wid *= sz;
			}
		}
		want *= density;
		// (the cheap tests first: most cells are empty, and the height and slope cost three lookups)
		float h = 0.0;
		if (h0 < want) {
			h = terrain_height(p);
			float hx = terrain_height(p + vec2(2.0, 0.0));
			float hz = terrain_height(p + vec2(0.0, 2.0));
			float slope = 1.0 - normalize(vec3(h - hx, 2.0, h - hz)).y;
			want *= 1.0 - smoothstep(0.1, 0.16, slope);
			if (sea_level > -1000.0 && h < sea_level + 1.0) want = 0.0;
		}
		if (h0 >= want) {
			kill(VERTEX);
		} else {
			float s = 0.7 + 0.6 * style_hash(k + 5.2);
			v_fade = 1.0 - smoothstep(reach * 0.6, reach, d);
			v_in = 0.0;
			if (kind == 3) {
				// far: one card, taking over from the near bush as it dissolves, then out into the
				// ground's painted clumps at the far end (slowly: over the last quarter)
				v_fade = 1.0 - smoothstep(reach * 0.75, reach, d);
				v_in = 1.0 - smoothstep(near_reach * 0.6, near_reach, d);
			} else {
				s *= blades ? v_fade : mix(0.5, 1.0, v_fade);  // (blades sink into the ground)
			}
			float yaw = style_hash(k + 4.4) * 6.2832;
			float c = cos(yaw);
			float sn = sin(yaw);
			mat3 rot = mat3(vec3(c, 0.0, -sn), vec3(0.0, 1.0, 0.0), vec3(sn, 0.0, c));
			vec3 lv = VERTEX * vec3(wid, hgt, wid) * s;
			float up = 1.0 - UV.y;
			float ph = TIME * 1.5 + hv * 6.28 + dot(p, vec2(0.05, 0.03));
			vec2 wd = wx_wind.xy * 0.06 + vec2(0.2, 0.08);
			lv.xz += wd * up * up * (kind == 0 ? 0.22 : (kind == 2 ? 0.45 : 0.06)) * hgt * (0.6 + 0.4 * sin(ph));
			vec3 rp = vec3(p.x - origin_xz.x, h - 0.1, p.y - origin_xz.y) + rot * lv;
			if (kind == 3) {
				// a billboard turned to the camera about the upright (the bush's painted face)
				vec3 rgt = INV_VIEW_MATRIX[0].xyz;
				rgt = normalize(vec3(rgt.x, 0.0, rgt.z) + vec3(1.0e-4, 0.0, 0.0));
				rp = vec3(p.x - origin_xz.x, h - 0.1, p.y - origin_xz.y) + rgt * VERTEX.x * wid * 1.05 * s + vec3(0.0, VERTEX.y * hgt * s, 0.0);
				v_w = rp + vec3(origin_xz.x, 0.0, origin_xz.y);
			}
			// THE GUSTS (wind_gust.gdshaderinc): a passing gust lays the grass over downwind (bent, not
			// stretched: the tip comes down as it leans) and flutters it; the bushes barely stir
			float gu = kind == 3 ? 0.0 : wx_gust(p);
			if (gu > 0.0) {
				float gk = (kind == 0 ? 0.6 : (kind == 2 ? 0.8 : 0.08)) * hgt * s * up * up;
				vec2 gd = wx_wind_dir() * gu * gk * (0.85 + 0.15 * sin(TIME * 7.0 + hv * 6.28 + up * 2.0));
				rp.xz += gd;
				rp.y -= dot(gd, gd) / max(2.0 * hgt * s, 0.2);
			}
			VERTEX = (VIEW_MATRIX * vec4(rp, 1.0)).xyz;
			if (blades) {
				v_w = rp + vec3(origin_xz.x, 0.0, origin_xz.y);
				v_up = up;
			}
			if (solid) {
				vec3 wn = normalize(rot * (NORMAL / vec3(wid, hgt, wid)));
				v_n = wn;
				v_w = rp + vec3(origin_xz.x, 0.0, origin_xz.y);
				v_up = up;
				NORMAL = (VIEW_MATRIX * vec4(wn, 0.0)).xyz;
			} else {
				NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
			}
			v_card = tile;
			// warm sun on the tops, cool shade at the root; cloud shadows; the weather
			float lit = mix(0.62, 1.08, up * 0.7 + 0.3);
			float shade = wx_cloud_shade(p, normalize(sun_dir)) + wx_flash.w + wx_torch(vec3(p.x, h, p.y));
			v_col = vec3(lit) * mix(vec3(0.74, 0.84, 0.98), vec3(1.04, 1.0, 0.94), up) * shade * light_tint * (1.0 - 0.25 * wet) * (0.88 + 0.24 * style_hash(k + 6.6));
			v_col *= 1.0 + (kind == 1 ? 0.06 : 0.35) * gu * (0.4 + 0.6 * up);  // (a gust shows the blades' pale sides)
			if (solid) {
				v_col = vec3(shade) * light_tint * (1.0 - 0.25 * wet) * mix(vec3(0.9, 0.95, 1.0), vec3(1.08, 1.04, 0.95), style_hash(k + 6.6));
			}
		}
	}
}

void fragment() {
	if (blades) {
		// A painted blade: deep cool green at the root to a sunlit yellow-green tip, the hue drifting
		// in broad patches with the ground's painted wash (straw-touched here and there).
		float wash = texture(paint_tex, v_w.xz / 9.0 + 0.31).a;
		vec3 root = vec3(0.06, 0.1, 0.035);
		vec3 tip = mix(vec3(0.34, 0.4, 0.09), vec3(0.52, 0.46, 0.16), smoothstep(0.5, 0.8, wash));
		ALBEDO = mix(root, tip, pow(clamp(v_up, 0.0, 1.0), 1.2)) * v_col;
	} else if (solid) {
		// A painted bush: a cluster of GPT's painted bush cards (upright and tipped, so it reads from
		// above too), lit as one soft clump: the normals point out from its heart, sun side warm, the
		// shade cool. It dissolves (a world-fixed dither) over the end of its reach.
		vec2 uv = (v_card + clamp(UV, vec2(0.004), vec2(0.996))) / vec2(4.0, 3.0);
		vec4 t = texture(cards, uv);
		float l = dot(normalize(v_n), normalize(sun_dir)) * 0.5 + 0.5;
		vec3 light = mix(vec3(0.5, 0.58, 0.68), vec3(1.12, 1.06, 0.92), smoothstep(0.25, 0.95, l)) * mix(0.8, 1.05, v_up);
		ALBEDO = t.rgb * light * v_col;
		ALPHA = t.a * clamp(v_fade * 1.6 - style_hash(floor(v_w.xz * 2.5)) + 0.25, 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		ALPHA_ANTIALIASING_EDGE = 0.3;
		ALPHA_TEXTURE_COORDINATE = uv * vec2(textureSize(cards, 0));
	} else {
	vec2 uv = (v_card + clamp(UV, vec2(0.004), vec2(0.996))) / vec2(4.0, 3.0);
	vec4 t = v_atlas > 0.5 ? texture(cards2, uv) : texture(cards, uv);
	ALPHA = t.a * (0.35 + 0.65 * v_fade) * smoothstep(0.0, 0.25, v_fade);
	if (kind == 3) {
		// the near bush's dissolve, complemented: where its dither has left, this card is
		ALPHA = t.a * step(clamp(v_in * 1.6 - 0.25, 0.0, 1.0), style_hash(floor(v_w.xz * 2.5))) * clamp(v_fade * 1.6 - style_hash(floor(v_w.xz * 2.5) + 7.0) + 0.25, 0.0, 1.0);
	}
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = uv * vec2(v_atlas > 0.5 ? textureSize(cards2, 0) : textureSize(cards, 0));
	ALBEDO = t.rgb * v_col;
}
}
