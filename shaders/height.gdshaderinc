// Same ground as scripts/terrain.gd height(): keep the two identical.
global uniform sampler2D height_map;
global uniform vec2 origin_xz; // world position of the render origin (origin shifting)
// The zone (Terrain.set_zone): the road's coefficients, and the zone map (R = detail damping).
global uniform vec4 road_k;  // a1, p1, a2, p2: road_x(z) = a1 sin(z / p1) + a2 sin(z / p2 + ph) + x0
global uniform vec2 road_k2; // ph, x0
global uniform sampler2D zone_map;
global uniform float zone_on; // 0 on the corridor (no zone map): the original sum exactly
// THE HIVE (hive_ground.gdshaderinc): x 1 on a zone with a "hive" block, yz the monument (world x, z), w the crater rim r.
global uniform vec4 zone_barren;
// Terrain version 2's micro-relief (Terrain.relief_on): x on, y the paddy terraces' step (m),
// z / w the main road's drawn ends (its ditches run between them). x = 0: version 1 exactly.
global uniform vec4 relief_k;

const float T_N = 1025.0;
const float T_HALF = 16000.0;
const float T_CELL = 32000.0 / 1024.0;

float road_x(float z) {
	return road_k.x * sin(z / road_k.y) + road_k.z * sin(z / road_k.w + road_k2.x) + road_k2.y;
}

// PAVED ROADS (Terrain._build_paved: a zone's "paved" builder roads, asagiri's expressway): the signed
// distance (m) to the nearest, +-64 m at most (a 1x1 "none" texture elsewhere: always 64).
global uniform sampler2D paved_map;
// Where the field jumps between texels (its far side, -64 m, against "no road", +64; two roads' fields meeting) the blend ran through 0
// and painted a thin crooked road there, 64 m to the left of every paved road (2026-12-13): the unsigned distances instead there, as
// Terrain.paved_dist does. Only looked at where the plain tap says "near a road".
float paved_mend(vec2 uv, float sd) {
	if (abs(sd) > 30.0) {
		return sd;
	}
	ivec2 n = textureSize(paved_map, 0);
	vec2 q = uv * vec2(n) - 0.5;
	ivec2 i = clamp(ivec2(floor(q)), ivec2(0), max(n - 2, ivec2(0)));
	vec4 d = vec4(texelFetch(paved_map, i, 0).r, texelFetch(paved_map, min(i + ivec2(1, 0), n - 1), 0).r,
		texelFetch(paved_map, min(i + ivec2(0, 1), n - 1), 0).r, texelFetch(paved_map, min(i + ivec2(1, 1), n - 1), 0).r);
	d = (d - 0.5) * 128.0;
	if (max(max(d.x, d.y), max(d.z, d.w)) - min(min(d.x, d.y), min(d.z, d.w)) < 32.0) {
		return sd;  // (one road's field: no more than the texels' diagonal between them)
	}
	d = abs(d);
	vec2 f = clamp(q - vec2(i), 0.0, 1.0);
	return mix(mix(d.x, d.y, f.x), mix(d.z, d.w, f.x), f.y);
}
float paved_sd(vec2 p) {
	vec2 uv = (p + 16000.0) / 32000.0;
	return paved_mend(uv, (texture(paved_map, uv).r - 0.5) * 128.0);
}
// (THE ROAD NETWORK, Terrain._build_paved: G the nearest paved road's class, 1 an expressway, 0 an arterial; both in one tap.
// The shaders draw an arterial as the expressway's cross section scaled by PAVED_ART_K about its centre line, no dividers.)
const float PAVED_ART_K = 12.2 / 6.6;
vec2 paved_sc(vec2 p) {
	vec2 uv = (p + 16000.0) / 32000.0;
	vec2 t = texture(paved_map, uv).rg;
	return vec2(paved_mend(uv, (t.r - 0.5) * 128.0), t.g);
}

// TOWN GROUND (Terrain._build_town_ground: a zone's "gardens" towns, asagiri's): 1 in a town whose lots are
// gardens, hedges and car parks rather than packed earth (a 1x1 black texture elsewhere: always 0).
global uniform sampler2D town_map;
float town_ground(vec2 p) {
	return texture(town_map, (p + 16000.0) / 32000.0).r;
}
// (G: a "ground": "paved" town, Minato's: its whole built-up area paved; town_ground and town_paved in one tap: town_rg)
vec2 town_rg(vec2 p) {
	return texture(town_map, (p + 16000.0) / 32000.0).rg;
}

float road_mask(vec2 p) {
	return 1.0 - smoothstep(14.0, 40.0, abs(p.x - road_x(p.y)));
}

float terrain_detail(vec2 p) {
	return 1.4 * sin(p.x * 0.045 + 1.7 * sin(p.y * 0.013)) * sin(p.y * 0.038 + 1.3 * sin(p.x * 0.011))
		+ 0.5 * sin(p.x * 0.13 + p.y * 0.07);
}

float terrain_base(vec2 p) {
	vec2 f = clamp((p + T_HALF) / T_CELL, vec2(0.0), vec2(T_N - 1.001));
	ivec2 c = ivec2(f);
	vec2 t = f - vec2(c);
	float a = mix(texelFetch(height_map, c, 0).r, texelFetch(height_map, c + ivec2(1, 0), 0).r, t.x);
	float b = mix(texelFetch(height_map, c + ivec2(0, 1), 0).r, texelFetch(height_map, c + ivec2(1, 1), 0).r, t.x);
	return mix(a, b, t.y);
}

// The zone map's detail damping (bilinear between cells, like the heights).
float terrain_flat(vec2 p) {
	vec2 f = clamp((p + T_HALF) / T_CELL, vec2(0.0), vec2(T_N - 1.001));
	ivec2 c = ivec2(f);
	vec2 t = f - vec2(c);
	float a = mix(texelFetch(zone_map, c, 0).r, texelFetch(zone_map, c + ivec2(1, 0), 0).r, t.x);
	float b = mix(texelFetch(zone_map, c + ivec2(0, 1), 0).r, texelFetch(zone_map, c + ivec2(1, 1), 0).r, t.x);
	return mix(a, b, t.y);
}

// The zone map, all four channels (bilinear between cells): R flat, G farmland, B water, A forest.
vec4 terrain_zone(vec2 p) {
	vec2 f = clamp((p + T_HALF) / T_CELL, vec2(0.0), vec2(T_N - 1.001));
	ivec2 c = ivec2(f);
	vec2 t = f - vec2(c);
	vec4 a = mix(texelFetch(zone_map, c, 0), texelFetch(zone_map, c + ivec2(1, 0), 0), t.x);
	vec4 b = mix(texelFetch(zone_map, c + ivec2(0, 1), 0), texelFetch(zone_map, c + ivec2(1, 1), 0), t.x);
	return mix(a, b, t.y);
}

// Version 2's micro-relief (Terrain.micro in scripts/terrain.gd: keep the two identical): paddy
// terraces on the farmland, raised farm tracks with ditches along the patchwork's 430 m block
// edges, roadside ditches along the main road. base: the heightmap; h: base + detail; zm: the
// zone map; road: the road mask; adx: metres off the road's centre line.
float terrain_micro(vec2 p, float base, float h, vec4 zm, float road, float adx) {
	float s = relief_k.y;
	float gt = smoothstep(0.45, 0.85, zm.g) * (1.0 - road);
	if (gt > 0.0) {
		float u = base / s;
		h = mix(h, s * (floor(u) + smoothstep(0.72, 1.0, fract(u))), gt);
		vec2 bf = fract(p / 430.0);
		vec2 be = min(bf, 1.0 - bf) * 430.0;
		float e = min(be.x, be.y);
		h += gt * (0.5 * (1.0 - smoothstep(1.8, 3.2, e)) - 0.45 * smoothstep(3.2, 4.2, e) * (1.0 - smoothstep(5.5, 7.0, e)));
	}
	if (adx < 28.0 && p.y > relief_k.z && p.y < relief_k.w) {
		h -= 1.2 * smoothstep(15.0, 18.5, adx) * (1.0 - smoothstep(23.0, 28.0, adx)) * (1.0 - clamp(zm.r - zm.g, 0.0, 1.0));
	}
	return h;
}

float terrain_height(vec2 p) {
	float m = road_mask(p);
	if (zone_on > 0.5) {
		if (relief_k.x > 0.5) {
			vec4 zm = terrain_zone(p);
			float base = terrain_base(p);
			float h = base + terrain_detail(p) * (1.0 - max(m, zm.r));
			return terrain_micro(p, base, h, zm, m, abs(p.x - road_x(p.y)));
		}
		m = max(m, terrain_flat(p));
	}
	return terrain_base(p) + terrain_detail(p) * (1.0 - m);
}

vec3 terrain_normal(vec2 p, float e) {
	float hx = terrain_height(p + vec2(e, 0.0)) - terrain_height(p - vec2(e, 0.0));
	float hz = terrain_height(p + vec2(0.0, e)) - terrain_height(p - vec2(0.0, e));
	return normalize(vec3(-hx, 2.0 * e, -hz));
}
