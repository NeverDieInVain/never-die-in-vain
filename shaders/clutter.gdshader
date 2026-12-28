shader_type spatial;
// PAINTED mission style: near-camera ground clutter (scripts/mission_style.gd). One MultiMesh per
// kind; its instances are a W x W grid of cells that wraps round the camera (each instance owns
// the world cell congruent to it, mod W, nearest the camera), so nothing is placed on the CPU and
// every camera (main sensor, chase view) sees the same things at the same spots: what stands in a
// cell is a hash of the world cell and the zone map, the same on every machine. Cosmetic: no
// collision, nothing networked. Unshaded and lit like the ground (terrain.gdshader's light, cloud
// shadows, the weather's tint), alpha-scissored pixel-art cards and low-poly bodies.
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_opaque;

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"

#include "res://shaders/wind_gust.gdshaderinc"  // (wx_wind: scripts/weather.gd; the gusts)

const int K_GRASS = 0;
const int K_BUSH = 1;
const int K_CONIFER = 2;
const int K_ROCK = 3;
const int K_BAMBOO = 4;
const int K_STRAW = 5;
const int K_POST = 6;
const int K_WAR = 7;
const int K_SHRINE = 8;

uniform int kind = 0;
uniform float cell = 4.0;  // m per grid cell
uniform int grid = 32;  // W: cells per side (K_POST: posts per side of the road)
uniform float reach = 200.0;  // m: none past this (shrinking in over the last quarter)
uniform float k_density = 1.0;
uniform sampler2D atlas : filter_nearest_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform vec2 road_z = vec2(-1.0e9, 1.0e9);
uniform vec4 runway = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 apron = vec4(0.0, 0.0, 0.0, 0.0);
uniform float sea_level = -1000000.0;

varying vec3 v_col;
varying vec2 v_tile;  // the atlas tile offset (a grass card's variant picks its tile)

float hash_sin(vec2 p) {  // (terrain.gdshader hash2: the field patchwork must agree)
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// terrain.gdshader fields(): which plot this is. x: m to the plot's levee, y: the crop roll t,
// z: m to the block's farm track, w: the plot's rows angle (rad).
vec4 plot_at(vec2 p) {
	const float BLOCK = 430.0;
	vec2 bc = floor(p / BLOCK);
	float h1 = hash_sin(bc);
	float h2 = hash_sin(bc + 17.3);
	float a = (h1 - 0.5) * 0.5;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = r * p;
	vec2 size = vec2(34.0 + 26.0 * h2, 70.0 + 50.0 * h1);
	vec2 cid = floor(q / size);
	vec2 f = fract(q / size);
	float t = hash_sin(cid + bc * 7.13);
	vec2 edge = min(f, 1.0 - f) * size;
	vec2 be = min(fract(p / BLOCK), 1.0 - fract(p / BLOCK)) * BLOCK;
	return vec4(min(edge.x, edge.y), t, min(be.x, be.y), a);
}

void kill(inout vec3 v) {
	v = vec3(0.0, 0.0, 10.0);  // (every vertex of the instance at one point behind the camera: nothing drawn)
}

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 camw = cam.xz + origin_xz;
	float id = float(INSTANCE_ID);
	float W = float(grid);
	vec2 p;  // world xz of this instance
	vec2 k;  // its cell
	float yaw;
	float side = 1.0;
	if (kind == K_POST) {
		// Reflector posts both sides of the main road, every 40 m.
		float j = floor(id / 2.0);
		side = mod(id, 2.0) < 0.5 ? -1.0 : 1.0;
		float z = (floor(camw.y / 40.0) + j - floor(W * 0.5)) * 40.0;
		p = vec2(road_x(z) + side * 13.4, z);
		k = vec2(side, z);
		float dz = 2.0;
		yaw = atan(road_x(z + dz) - road_x(z - dz), 2.0 * dz) + (side < 0.0 ? 3.14159 : 0.0);
	} else {
		vec2 slot = vec2(mod(id, W), floor(id / W));
		vec2 cc = floor(camw / cell);
		k = slot + W * floor((cc - slot) / W + 0.5);
		p = (k + 0.12 + 0.76 * vec2(style_hash(k + 1.7), style_hash(k + 9.1))) * cell;
		yaw = style_hash(k + 4.4) * 6.2832;
	}
	float h0 = style_hash(k * 1.31 + float(kind) * 17.0);  // the density roll
	float d = distance(p, camw);
	float keep = 1.0;
	if (d > reach) keep = 0.0;
	// Behind the camera (well clear of the view, allowing for a look down from height): skip the rest.
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	float fl = length(fwd.xz);
	if (keep > 0.0 && fl > 0.3 && dot(p - camw, fwd.xz / fl) < -0.25 * d && d > 25.0 + 3.0 * max(cam.y - terrain_base(camw), 0.0)) keep = 0.0;
	if (keep > 0.0 && style_keepout(p) > 0.5) keep = 0.0;
	float adx = abs(p.x - road_x(p.y));
	bool on_road = p.y > road_z.x && p.y < road_z.y;
	if (kind != K_POST && on_road && adx < 19.0) keep = 0.0;
	if (kind != K_POST && abs(paved_sd(p)) < 19.0) keep = 0.0;  // (a paved road: the expressway)
	if (kind == K_POST && !on_road) keep = 0.0;
	if (p.x > apron.x - 25.0 && p.x < apron.z + 25.0 && p.y > apron.y - 25.0 && p.y < apron.w + 25.0) keep = 0.0;
	if (runway.w > 0.0 && abs(p.x - runway.x) < runway.w + 40.0 && p.y > runway.y - 60.0 && p.y < runway.z + 60.0) keep = 0.0;
	if (keep <= 0.0) {
		kill(VERTEX);
	} else {
		vec4 zm = zone_on > 0.5 ? terrain_zone(p) : vec4(0.0, 0.0, 0.0, 0.0);
		float n1 = style_vnoise(p / 55.0);
		float n2 = style_vnoise(p / 17.0 + 3.1);
		float settled = zm.r * (1.0 - zm.g) * (1.0 - zm.a);
		float farm = step(0.5, zm.g);
		float forest = zm.a;
		float edge_f = clamp(zm.a * (1.0 - zm.a) * 4.0, 0.0, 1.0);
		float open_g = (1.0 - farm) * (1.0 - smoothstep(0.3, 0.6, forest)) * (1.0 - smoothstep(0.3, 0.6, settled));
		float water = zm.b;
		float bank = smoothstep(0.05, 0.25, water) * (1.0 - smoothstep(0.4, 0.55, water));
		float war = style_war(p);
		vec4 pl = farm > 0.5 ? plot_at(p) : vec4(99.0, 0.0, 99.0, 0.0);
		float levee = farm * (1.0 - step(1.6, pl.x));
		float hedge = farm * (1.0 - step(6.0, pl.z)) * step(2.6, pl.z);  // (beside the track, not on it)
		float verge = on_road ? (1.0 - step(34.0, adx)) : 0.0;
		float want = 0.0;
		float variant = 0.0;
		vec3 tint = vec3(1.0);
		float hv = style_hash(k + 2.9);  // variety
		if (kind == K_GRASS) {
			want = open_g * (0.42 + 0.5 * n1) + forest * 0.2 + levee * 0.75 + bank * 0.95 + verge * 0.4 + settled * 0.12;
			want *= 1.0 - 0.6 * war;
			variant = bank > 0.3 ? 2.0 : (n2 > 0.86 && open_g > 0.5 ? 1.0 : (hv > 0.88 && open_g > 0.5 ? 3.0 : 0.0));
			tint = mix(vec3(0.95, 1.0, 0.95), vec3(1.12, 1.04, 0.82), smoothstep(0.5, 0.85, n1 * 0.6 + n2 * 0.4)) * (0.86 + 0.24 * hv);
			tint = mix(tint, vec3(0.95, 0.78, 0.55), war);
		} else if (kind == K_BUSH) {
			want = open_g * (0.1 + 0.4 * smoothstep(0.5, 0.8, n1)) + edge_f * 0.55 + hedge * 0.7 + verge * 0.25 + settled * 0.1 + bank * 0.25;
			want *= 1.0 - 0.8 * war;
			float hue = style_hash(k + 6.6);
			tint = hue < 0.035 ? vec3(1.55, 0.85, 0.45) : (hue < 0.1 ? vec3(1.35, 1.12, 0.5) : (hue < 0.45 ? vec3(0.9, 0.98, 0.9) : vec3(1.12, 1.1, 0.95)));
			tint *= 0.92 + 0.26 * hv;
		} else if (kind == K_CONIFER) {
			want = edge_f * 0.4 + forest * 0.12 + open_g * (0.03 + 0.2 * smoothstep(0.45, 0.8, n1)) + hedge * 0.12;
			want *= 1.0 - 0.9 * war;
			tint = vec3(0.9 + 0.2 * hv, 0.92 + 0.16 * hv, 0.9 + 0.2 * style_hash(k + 3.3));
		} else if (kind == K_ROCK) {
			want = open_g * (0.06 + 0.3 * smoothstep(0.6, 0.85, n1)) + bank * 0.35 + war * 0.1 + forest * 0.04 + smoothstep(0.7, 0.9, n2) * open_g * 0.35;
			tint = vec3(0.92 + 0.16 * hv) * mix(vec3(1.0), vec3(1.06, 1.0, 0.9), style_hash(k + 8.1));
		} else if (kind == K_BAMBOO) {
			float grove = smoothstep(0.74, 0.8, style_vnoise(p / 70.0 + 7.7));
			want = grove * (open_g * 0.25 + edge_f * 0.9 + clamp(settled * 2.0, 0.0, 0.8) + hedge * 0.3) * (1.0 - war);
			tint = vec3(0.68, 0.74, 0.7) * (0.9 + 0.2 * hv);
		} else if (kind == K_STRAW) {
			bool ripe = pl.y >= 0.55 && pl.y < 0.68;
			// Stacks out in the harvested plots; drying racks (hasa) along the levees.
			if (ripe && pl.x > 4.0) { want = 0.55; variant = 0.0; }
			if (ripe && pl.x > 1.8 && pl.x < 4.0) { want = 0.9; variant = 1.0; yaw = -pl.w + (style_hash(floor(p / 30.0)) > 0.5 ? 1.5708 : 0.0); }
			want *= farm * (1.0 - war);
			tint = vec3(0.92 + 0.16 * hv);
		} else if (kind == K_POST) {
			want = 1.0;
		} else if (kind == K_WAR) {
			want = war * war * 0.65;
			variant = floor(hv * 4.0);
			tint = vec3(0.85 + 0.3 * style_hash(k + 5.5));
		} else if (kind == K_SHRINE) {
			// A wayside shrine at the corner of a block of fields, or a forest edge above the houses.
			want = farm * (1.0 - step(16.0, pl.z)) * 0.18 + edge_f * clamp(settled * 3.0, 0.0, 1.0) * 0.4;
			want *= 1.0 - war;
		}
		want = kind == K_WAR ? want : want * (1.0 - smoothstep(0.35, 0.5, water) * (kind == K_GRASS ? 0.0 : 1.0));
		if (zone_barren.x > 0.5) want = kind == K_ROCK ? 0.12 + 0.4 * smoothstep(0.55, 0.85, n1) : 0.0;  // (THE HIVE: bare rock, rubble only)
		if (kind == K_GRASS && water > 0.6) want = 0.0;
		want *= k_density * style_k.y;
		// Thinner with distance (the far ring keeps only the bigger things).
		want *= 1.0 - 0.5 * smoothstep(reach * 0.45, reach, d);
		float h = h0 < want ? terrain_height(p) : 0.0;
		if (sea_level > -1000.0 && h < sea_level + 1.2) want = 0.0;
		if (h0 >= want) {
			kill(VERTEX);
		} else {
			// Steepness: two more taps (the rocks crowd the steep, the straw and shrines want it flat).
			float hx = terrain_height(p + vec2(2.0, 0.0));
			float hz = terrain_height(p + vec2(0.0, 2.0));
			vec3 gn = normalize(vec3(h - hx, 2.0, h - hz));
			float slope = 1.0 - gn.y;
			if ((kind == K_STRAW || kind == K_SHRINE) && slope > 0.06) {
				kill(VERTEX);
			} else {
				float s = 0.75 + 0.55 * style_hash(k + 5.2);
				if (kind == K_POST) s = 1.0;
				if (kind == K_ROCK) s *= 1.0 + 1.6 * smoothstep(0.08, 0.35, slope) + 1.2 * step(0.85, hv);
				vec3 stretch = kind == K_ROCK ? vec3(0.75 + 0.5 * style_hash(k + 12.3), 0.6 + 0.7 * style_hash(k + 13.9), 0.75 + 0.5 * hv) : vec3(1.0);
				s *= 1.0 - smoothstep(reach * 0.75, reach, d);  // grow in at the edge, no pop
				// Variants: verts tagged with another variant fold away (CUSTOM0.x); the grass
				// card picks its atlas tile instead, and grows taller for the susuki and reeds.
				vec3 lv = VERTEX;
				float vt = CUSTOM0.x;
				if (kind == K_GRASS) {
					v_tile = variant == 1.0 ? vec2(0.5, 0.5) : (variant == 2.0 ? vec2(0.75, 0.5) : (variant == 3.0 ? vec2(0.75, 0.75) : vec2(0.0)));
					lv.y *= variant == 1.0 ? 1.9 : (variant == 2.0 ? 2.0 : 1.0);
				} else {
					v_tile = vec2(0.0);
					if (vt >= 0.0 && abs(vt - variant) > 0.5) lv = vec3(0.0);
				}
				// Wind: tops sway (CUSTOM0.y: 0 at the root, 1 at the tip).
				float sway = CUSTOM0.y * (kind == K_GRASS ? 0.12 : (kind == K_BAMBOO ? 0.35 : (kind == K_BUSH ? 0.05 : 0.0)));
				vec2 wdir = wx_wind.xy * 0.08 + vec2(0.25, 0.1);
				float ph = TIME * 1.7 + hv * 6.28 + dot(p, vec2(0.05, 0.03));
				vec3 sw = vec3(wdir.x, 0.0, wdir.y) * sway * (0.6 + 0.4 * sin(ph));
				float c = cos(yaw);
				float sn = sin(yaw);
				mat3 rot = mat3(vec3(c, 0.0, -sn), vec3(0.0, 1.0, 0.0), vec3(sn, 0.0, c));
				vec3 wp = rot * (lv * stretch * s) + sw * lv.y;
				float sink = kind == K_ROCK ? 0.25 * s : 0.08;
				vec3 rp = vec3(p.x - origin_xz.x, h - sink, p.y - origin_xz.y) + wp;
				// THE GUSTS (wind_gust.gdshaderinc): a passing gust lays the grass and bamboo over downwind
				float gsw = CUSTOM0.y * (kind == K_GRASS ? 0.7 : (kind == K_BAMBOO ? 0.6 : (kind == K_BUSH ? 0.12 : 0.0)));
				float gu = gsw > 0.0 ? wx_gust(p) : 0.0;
				if (gu > 0.0) {
					float lh = max(lv.y * s, 0.05);
					vec2 gd = wx_wind_dir() * gu * gsw * lh * (0.85 + 0.15 * sin(TIME * 7.0 + hv * 6.28));
					rp.xz += gd;
					rp.y -= dot(gd, gd) / (2.0 * lh);
				}
				VERTEX = (VIEW_MATRIX * vec4(rp, 1.0)).xyz;
				// Light: as the ground (terrain.gdshader), the face's own normal wrapped soft for the
				// foliage, the vertex colour's ambient occlusion, cloud shadows, the weather.
				vec3 nw = normalize(rot * NORMAL);
				vec3 sd = normalize(sun_dir);
				float lam = kind == K_ROCK || kind == K_POST || kind == K_SHRINE || kind == K_WAR ? max(dot(nw, sd), 0.0) : clamp(dot(nw, sd) * 0.5 + 0.5, 0.0, 1.0);
				float light = 0.42 + 0.68 * lam;
				light = 0.62 + (light - 0.62) * style_tune.x;  // (the SUNLIGHT tuning, as the ground)
				float shade = wx_cloud_shade(p, sd) + wx_flash.w + wx_torch(vec3(p.x, h, p.y));
				v_col = COLOR.rgb * tint * light * shade * light_tint * (1.0 - 0.28 * wet);
				v_col *= 1.0 + 0.35 * gu * (0.4 + 0.6 * CUSTOM0.y);  // (a gust shows the blades' pale sides)
				NORMAL = (VIEW_MATRIX * vec4(nw, 0.0)).xyz;
			}
		}
	}
}

void fragment() {
	vec4 t = texture(atlas, UV + v_tile);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// With MSAA: alpha to coverage on the cut-out edges (clean foliage edges; nothing without MSAA).
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
	ALBEDO = pow(clamp(t.rgb * v_col, 0.0, 1.0), vec3(2.2));  // (the palette is picked in display terms, as the ground's)
}
