// THE SEAWALL's BOX HANGAR, shared by its surface shaders (scripts/seawall_hangar.gd; the Developer 2026-12-06: "texture
// everything and check for Z fighting, generally improve the ambience of the launch room"). The hall's own space: x across,
// y up from the floor, z the depth in from the mouth line (SeawallHangar's sizes, kept here as constants: HW 64, H 34,
// LEN 200, the mouth 31 high, lanes at +-15 / +-45).
//   - tri_uv: a box's face mapped flat in metres from its position (no UVs made, nothing stretched)
//   - hall_light: the hall's light at a point, worked out here and not by lamps: the cool ambient falling off into the
//     mountain, the corners' shade, the day through the mouth (a pool down the floor, a slanting edge up the walls), the
//     pools under the roof's strip lights and the glow by the walls' strips, the alarm's red sweep.
const float HG_HW = 64.0;
const float HG_H = 34.0;
const float HG_LEN = 200.0;
const float HG_MOUTH_H = 31.0;
const float HG_SHAFT = 78.0;  // m in: where the day's edge through the mouth's top meets the floor

float hg_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hg_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hg_hash(i), hg_hash(i + vec2(1.0, 0.0)), f.x), mix(hg_hash(i + vec2(0.0, 1.0)), hg_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float hg_fbm(vec2 x) {
	return hg_noise(x) * 0.5 + hg_noise(x * 2.03 + 17.1) * 0.3 + hg_noise(x * 4.1 + 5.3) * 0.2;
}

vec2 tri_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.y > a.x && a.y > a.z) {
		return p.xz;
	}
	return a.x > a.z ? vec2(p.z, -p.y) : vec2(p.x, -p.y);
}

// A tile sampled at uv (in tiles) with every other tile, by its own number, turned over left to right or top to bottom
// and a shade lighter or darker: the same sheet no longer reads as the same stain in every bay (GPT's review 2026-12-06:
// "conspicuous repeated vertical streak bands across every bay"). A turned tile still meets its neighbour edge to edge.
vec3 hg_tile(sampler2D t, vec2 uvt) {
	vec2 id = floor(uvt);
	vec2 f = fract(uvt);
	vec2 dx = dFdx(uvt);
	vec2 dy = dFdy(uvt);
	float h = hg_hash(id + 3.1);
	if (h > 0.5) {
		f.x = 1.0 - f.x;
	}
	if (fract(h * 7.3) > 0.5) {
		f.y = 1.0 - f.y;
	}
	return textureGrad(t, f, dx, dy).rgb * (0.9 + 0.2 * fract(h * 13.7));
}

// NO REPEAT (the Developer 2026-12-06: "better textures in the hangar etc, so the same tile isnt repeating"; 2026-12-09: the
// floor "still looks tiled and repeating"). HEX TILING (Mikkelsen's "practical real-time hex-tiling", texture bombing): the
// plane cut into triangles about 0.29 of a tile across; each corner of the triangle grid reads the tile at its own random
// offset (and, with `spin` 1, turned end for end or not and leant up to 17 degrees), the three blended by the point's place in its triangle.
// No grid survives: a mark never comes back at a regular step. Three fetches.
vec3 hg_hex(sampler2D t, vec2 uvt, float spin) {
	vec2 dx = dFdx(uvt);
	vec2 dy = dFdy(uvt);
	vec2 st = uvt * 3.4641016;
	vec2 sk = vec2(st.x, -0.57735027 * st.x + 1.15470054 * st.y);
	vec2 base = floor(sk);
	vec3 tmp = vec3(fract(sk), 0.0);
	tmp.z = 1.0 - tmp.x - tmp.y;
	float s = step(0.0, -tmp.z);
	float s2 = 2.0 * s - 1.0;
	vec3 w = vec3(-tmp.z * s2, s - tmp.y * s2, s - tmp.x * s2);
	vec2 v[3] = vec2[3](base + vec2(s, s), base + vec2(s, 1.0 - s), base + vec2(1.0 - s, s));
	w = w * w;
	w = w * w * w;  // (sharp blends: each cell mostly its own sample, the tile's grain kept crisp)
	w /= (w.x + w.y + w.z);
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float h = hg_hash(v[i] + 0.37);
		float a = spin * (step(0.5, fract(h * 5.13)) * 3.1415927 + (fract(h * 17.31) - 0.5) * 0.6);  // (half turns and a lean: the streaks still run roughly down the lane, as wear does)
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 off = vec2(h, fract(h * 91.7)) * 7.0;
		acc += w[i] * textureGrad(t, r * uvt + off, r * dx, r * dy).rgb;
	}
	return acc;
}

// The tile's strongest marks softened: what's darker or lighter than its own average pulled in, the most so the most
// distinctive (the blotches the eye locks on to), so it reads as grain and the stains come from hg_grime.
vec3 hg_soft(sampler2D t, vec3 c, float k) {
	vec3 avg = textureLod(t, vec2(0.5), 10.0).rgb;
	vec3 d = c - avg;
	return avg + k * d / (1.0 + 3.0 * abs(d));
}

// Stains and wear that never repeat: world-space noise at ~40, ~14 and ~5 m, warped, multiplied in (0.6..1.15).
float hg_grime(vec2 uv, float seed) {
	vec2 q = uv + 9.0 * vec2(hg_noise(uv / 23.0 + seed), hg_noise(uv / 23.0 + seed + 5.2)) - 4.5;
	float big = hg_fbm(q / 40.0 + seed);
	float mid = hg_noise(q / 14.0 + seed + 3.3);
	float sm = hg_noise(q / 5.0 + seed + 7.7);
	return clamp(0.5 + 0.75 * big + 0.3 * (mid - 0.5) - 0.38 * smoothstep(0.6, 0.85, mid * 0.6 + sm * 0.4), 0.45, 1.2);
}

// (the first try, 2026-12-09, kept for comparison: --hangar-tiling=1) Inigo Quilez's "texture repetition" no. 3: the tile
// twice at offsets picked by a slow noise, blended. It hides a single repeat but the tile's own grid of marks still shows.
vec3 hg_iq(sampler2D t, vec2 uvt) {
	vec2 dx = dFdx(uvt);
	vec2 dy = dFdy(uvt);
	float l = hg_noise(uvt * 0.9 + 4.1) * 7.0;
	float ia = floor(l);
	float f = fract(l);
	vec2 oa = sin(vec2(3.0, 7.0) * ia);
	vec2 ob = sin(vec2(3.0, 7.0) * (ia + 1.0));
	vec3 ca = textureGrad(t, uvt + oa, dx, dy).rgb;
	vec3 cb = textureGrad(t, uvt + ob, dx, dy).rgb;
	vec3 d = ca - cb;
	return mix(ca, cb, smoothstep(0.2, 0.8, f - 0.1 * (d.x + d.y + d.z)));
}

// (the walls and roof: hex tiling, offsets only, so their stains still run down)
vec3 hg_norep(sampler2D t, vec2 uvt) {
	return hg_hex(t, uvt, 0.0);
}

// A second sheet (another pour of concrete, a patched plate) laid over the first in broad irregular patches, toned to it so it
// reads as the same stuff weathered differently, not as another material.
vec3 hg_patch(vec3 c, sampler2D t2, vec2 uv, float tile2, float amount, float seed) {
	float mk = smoothstep(0.48, 0.66, hg_fbm(uv / 26.0 + seed));
	if (mk < 0.001 || amount <= 0.0) {
		return c;
	}
	vec3 c2 = hg_norep(t2, uv / tile2 + seed);
	float a1 = dot(c, vec3(0.333));
	float a2 = max(dot(textureLod(t2, vec2(0.5), 10.0).rgb, vec3(0.333)), 0.05);
	c2 *= (0.82 + 0.3 * hg_noise(uv / 13.0 + seed)) * a1 / max(a1 * 0.4 + a2 * 0.6, 0.05);
	return mix(c, c2, mk * amount);
}

// The hall's own haze between the eye and a point `dist` m off, at p: smoke and dust hanging in it, pale by the mouth
// where the day's in it, dim in the depths (the anime frame's "smoky, shadowed" air).
// (cam: the eye in the hall's space. Only the way through the hall counts: seen from outside, from the mouth line in.)
vec3 hall_haze(vec3 col, vec3 cam, vec3 p) {
	float dist = length(p - cam);
	float k_out = 1.0;
	if (cam.z < 0.0) {
		dist *= clamp(p.z / max(p.z - cam.z, 0.01), 0.0, 1.0);
		k_out = 0.4;  // (looked into from the daylight, the hall reads dark, not as a lit fog)
	}
	float k = (1.0 - exp(-dist / 320.0)) * 0.36 * k_out;  // (thin: the far floor and the mouth stay clear, the Developer 2026-12-09)
	vec3 hz = mix(vec3(0.17, 0.2, 0.25), vec3(0.6, 0.66, 0.74), exp(-max(p.z, 0.0) / 55.0));
	return mix(col, hz, k);
}

// (how far x is from the nearest of the roof's strip-light rows: 6 m either side of each lane's middle)
float hg_strip_dx(float x) {
	float ax = abs(x);
	return min(min(abs(ax - 9.0), abs(ax - 21.0)), min(abs(ax - 39.0), abs(ax - 51.0)));
}

// THE BEACONS' LIGHT (the Developer 2026-12-06: "klaxons alarm lights etc"): each turning lamp's two beams swept over what's
// near it, worked out here for the nearest lamp on the wall (HG_BCN_Z0 + HG_BCN_DZ n, both walls) and the nearest at a
// lane (either side of its deflector's pit, behind it): no lights. Their places and phases are SeawallHangar's (_make_fx):
// the beams drawn turn by TIME * HG_BCN_W + the phase, as here.
const float HG_BCN_W = 5.2;
const float HG_BCN_Z0 = 20.0;
const float HG_BCN_DZ = 40.0;
const float HG_BCN_X = 62.6;
const float HG_BCN_Y = 15.5;
const float HG_LBCN_DX = 10.9;
const float HG_LBCN_Y = 3.4;
const float HG_LBCN_Z = 123.6;

float hg_beam(vec3 d, vec3 n, float a, float reach) {
	float r = max(length(d.xz), 0.3);
	vec2 dir = vec2(cos(a), -sin(a));
	float c = abs(dot(d.xz / r, dir));
	float lobe = pow(c, 10.0);
	float spread = exp(-pow(d.y / (0.4 * r + 1.0), 2.0));
	float facing = clamp(-dot(n, normalize(d)) * 0.8 + 0.3, 0.0, 1.0);
	return lobe * spread * facing / (1.0 + r * r / (reach * reach));
}

vec3 hg_beacons(vec3 p, vec3 n, float t) {
	float s = p.x < 0.0 ? -1.0 : 1.0;
	float k = clamp(floor((p.z - HG_BCN_Z0) / HG_BCN_DZ + 0.5), 0.0, 4.0);
	vec3 d = p - vec3(s * HG_BCN_X, (s > 0.0 && k == 1.0) ? 22.3 : HG_BCN_Y, HG_BCN_Z0 + HG_BCN_DZ * k);  // (that one on the control cabin's roof)
	float b = hg_beam(d, n, t * HG_BCN_W + k * 1.9 + (s > 0.0 ? 0.8 : 0.0), 30.0);
	float kf = clamp(floor((60.0 - p.x) / 30.0), 0.0, 3.0);
	float cx = 45.0 - 30.0 * kf;
	float s2 = p.x < cx ? -1.0 : 1.0;
	vec3 d2 = p - vec3(cx + s2 * HG_LBCN_DX, HG_LBCN_Y, HG_LBCN_Z);
	b += 0.9 * hg_beam(d2, n, t * HG_BCN_W + kf * 2.3 + (s2 > 0.0 ? 1.6 : 0.0) + 0.4, 14.0);
	return vec3(1.0, 0.46, 0.07) * 1.6 * b;
}

vec3 hall_light(vec3 p, vec3 n, float alarm, float t) {
	float depth = clamp(p.z / HG_LEN, 0.0, 1.0);
	vec3 amb = vec3(0.29, 0.33, 0.395) * mix(1.0, 0.74, depth);
	float dw = HG_HW - abs(p.x);
	float ao = 1.0;
	if (n.y > 0.5) {
		ao *= mix(0.62, 1.0, smoothstep(0.0, 10.0, dw));
	} else if (n.y < -0.5) {
		ao *= 0.5;  // (the roof stays in shadow between its lamps: a bunker, not a warehouse)
	} else {
		ao *= mix(0.62, 1.0, smoothstep(0.0, 7.0, p.y)) * mix(0.7, 1.0, smoothstep(0.0, 8.0, HG_H - p.y));
	}
	// the day through the mouth
	float fall = exp(-max(p.z, 0.0) / 58.0);
	float facing = clamp(0.6 - 0.5 * n.z + 0.3 * n.y, 0.12, 1.0);
	float under = HG_MOUTH_H * (1.0 - p.z / HG_SHAFT) - p.y;
	float direct = smoothstep(-2.0, 3.5, under) * smoothstep(-14.0, -9.0, p.z);
	vec3 day = vec3(1.0, 0.97, 0.9) * facing * (0.27 * fall + 0.66 * direct * exp(-max(p.z, 0.0) / 120.0));
	// the roof's strips: pools on the floor, a halo on the roof; the walls' strips: a band of glow
	vec3 strips = vec3(0.0);
	float along = 0.62 + 0.38 * cos((p.z - 10.85) / 15.0 * 6.2831853);
	float sdx = hg_strip_dx(p.x);
	if (n.y > 0.5) {
		strips += vec3(1.0, 0.93, 0.74) * 0.15 * exp(-sdx * sdx / 46.0) * along;
	} else if (n.y < -0.5) {
		strips += vec3(1.0, 0.93, 0.74) * 0.22 * exp(-sdx * sdx / 4.0) * along;
	}
	float wy = p.y - 22.0;
	strips += vec3(0.7, 0.9, 1.0) * 0.26 * exp(-wy * wy / 22.0) * smoothstep(5.0, 0.5, dw) * (0.8 + 0.2 * cos((p.z - 7.6) / 5.4 * 6.2831853)) * (1.0 - abs(n.y));
	vec3 l = amb * ao + day * mix(ao, 1.0, 0.5) + strips;
	if (alarm > 0.001) {
		float sw = 0.5 + 0.5 * sin(t * 4.4 - p.z * 0.055 + abs(p.x) * 0.03);
		l += alarm * vec3(1.0, 0.2, 0.06) * 0.12 * sw * sw * sw;
		l += alarm * hg_beacons(p, n, t);
	}
	return l;
}
