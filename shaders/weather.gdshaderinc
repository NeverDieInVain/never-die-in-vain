// The weather on the ground (scripts/weather.gd sets these globals; all zero at SKY / WEATHER FX LOW,
// and then this costs a couple of branches): cloud shadows drifting over the land, lightning,
// and in the rain a wet sheen and puddles in the low flat ground reflecting the sky.
// Any shader can include it; other ground-ish shaders (BETA, props) can read the same globals:
//   cloud_tex + cloud_drift + cloud_shade -> wx_cloud_shade(world_xz, sun_dir) (1 lit .. 0 shadowed)
//   wx_flash.w: a lightning flash's brightness now
//   wx_wind: x, z the wind (m/s, world), z... see weather.gd (trees / grass sway, later)

global uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;  // assets/sky/clouds.png
global uniform vec4 cloud_drift;  // xy: the wind's travel (m, world xz); zw: the camera's world xz
global uniform vec4 cloud_shade;  // x, y: cover threshold (lo, hi), z: shadow strength (0: off), w: 1 / tile (m)
global uniform vec4 wx_flash;  // xyz: toward the strike, w: brightness
global uniform vec4 wx_ground;  // x: puddles, y: wet sheen, z, w: spare
global uniform vec4 torch_a;  // THE FLASHLIGHT (scripts/flashlight.gd): xyz where it is (world), w its strength (0: off)
global uniform vec4 torch_b;  // xyz: its way, w: the cosine of its cone's half angle

const float TORCH_REACH = 420.0;  // m (flashlight.gd REACH)

// The TSF's flashlight on a world point, added to the cloud shade and the lightning by what paints its own light.
float wx_torch(vec3 wp) {
	if (torch_a.w <= 0.0) return 0.0;
	vec3 d = wp - torch_a.xyz;
	float l = max(length(d), 0.01);
	float f = max(1.0 - l / TORCH_REACH, 0.0);
	return torch_a.w * f * f * smoothstep(torch_b.w, mix(torch_b.w, 1.0, 0.6), dot(d / l, torch_b.xyz));
}

// The low cloud deck's shadow on a world point (the deck 1.6 km up, the sun's way from it).
float wx_cloud_shade(vec2 wxz, vec3 sun) {
	if (cloud_shade.z <= 0.0) return 1.0;
	vec2 p = (wxz + sun.xz / max(sun.y, 0.2) * 1600.0 + cloud_drift.xy) * cloud_shade.w;
	vec4 a = texture(cloud_tex, p);
	float n = a.r * 0.62 + a.b * 0.38;
	return 1.0 - cloud_shade.z * smoothstep(cloud_shade.x, cloud_shade.y, n);
}

// The ground colour (display terms, before the ground's own light) with the weather on it.
// cavity > 0 in hollows, slope 0 flat; sky the colour still water reflects; view / up in view space.
vec3 wx_ground_col(vec3 col, vec2 wxz, float slope, float cavity, vec3 sky, vec3 view, vec3 up) {
	if (wx_ground.y > 0.0) {
		float fres = pow(1.0 - clamp(dot(view, up), 0.0, 1.0), 4.0);
		col = mix(col, sky * 0.85, fres * 0.22 * wx_ground.y);  // a wet sheen at grazing angles
	}
	if (wx_ground.x > 0.0 && slope < 0.05) {
		vec4 n = texture(cloud_tex, wxz / 61.0);
		float pud = smoothstep(0.8, 0.84, n.b * 0.7 + n.r * 0.3 + cavity * 0.6 + wx_ground.x * 0.12 - slope * 3.0);
		vec4 rip = texture(cloud_tex, wxz / 3.0 + vec2(cloud_drift.x + cloud_drift.y, 0.0) * 0.01);
		vec3 water = mix(col * 0.45, sky * (0.8 + 0.2 * rip.g), 0.35 + 0.5 * pow(1.0 - clamp(dot(view, up), 0.0, 1.0), 2.0));
		col = mix(col, water, pud);
	}
	return col;
}

// ---- WET GROUND (the Developer 2026-11-14): the pieces WET PAVING (terrain_pl gp_wet_paved) and the grass and
// dirt puddles below share. All per pixel off wx_ground.x (the rain; 0 at SKY / WEATHER FX LOW and when dry).

// (style.gdshaderinc's style_hash, the same numbers: the rings land where WET PAVING's always did)
float wx_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// One layer of rain rings: a ring spreading and fading from a drop in some of the cells of p.
float wx_rip1(vec2 p, float t, float s) {
	vec2 c = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = wx_hash(c + s);
	vec2 o = (vec2(h, wx_hash(c + s + 3.7)) - 0.5) * 0.3;
	float ph = fract(t * 0.9 + h * 7.0);
	float d = length(f - o);
	return (1.0 - smoothstep(0.0, 0.035, abs(d - ph * 0.34))) * (1.0 - ph) * step(0.35, h);
}

// Rain rings on standing water close by (two staggered layers of drops, gone past ~45 m before they'd shimmer).
float wx_rings(vec2 wxz, float dist, float r) {
	if (dist >= 45.0) return 0.0;
	float t = TIME;
	return (wx_rip1(wxz / 0.75, t, 0.0) + wx_rip1(wxz / 0.6 + 0.37, t * 1.13, 5.0)) * (1.0 - smoothstep(25.0, 45.0, dist)) * r;
}

// What standing water mirrors, from the plain sky colour along vw (camera -> here, world): the cloud deck where
// the reflected ray meets it (1.6 km up, as the cloud shadows; one mipmapped cloud_tex fetch, faded out toward a
// grazing angle where it would only alias), and most of the ground's light tint (lt, storm ~0.6) taken back out,
// since what the water shows is the sky itself.
vec3 wx_mirror_sky(vec3 sky, vec2 wxz, vec3 vw, vec3 lt) {
	float cfar = smoothstep(0.06, 0.2, -vw.y);
	if (cfar > 0.0) {
		vec2 cuv = (wxz + vw.xz / max(-vw.y, 0.06) * 1600.0 + cloud_drift.xy) * cloud_shade.w;
		vec4 ca = texture(cloud_tex, cuv);
		float cc = smoothstep(cloud_shade.x - 0.15, cloud_shade.y, ca.r * 0.62 + ca.b * 0.38);
		sky *= mix(1.0, mix(1.12, 0.8, cc), cfar);
	}
	return sky * mix(1.0, 1.0 / max(dot(lt, vec3(0.3, 0.59, 0.11)), 0.5), 0.6);
}

// WET GRASS AND DIRT (the Developer 2026-11-14: the puddles on the grass and dirt were flat grey blotches): the
// ground's sheen as wx_ground_col, and the puddles as water - lying in the flat low ground and the hollows, a
// muddy dark floor under them looking down and the sky (its clouds) mirrored at a glancing angle, a shallow
// margin where the ground shows through, a darker soaked rim round each, a little wind ruffle, rain rings close
// by. More and bigger the harder it rains, none below a drizzle. Only while wx_ground.x > 0 (the caller's gate).
// col: the ground (display terms); sky: the plain sky the water sees along vw (terrain_pl gp_sky); sd: toward
// the sun; lt: the ground's light tint; dry: 0 where there's already water (rivers); rw out: how much of the
// result is the water's own (flat-lit by the caller, as WET PAVING's).
vec3 wx_ground_wet(vec3 col, vec2 wxz, float slope, float cavity, vec3 sky, vec3 view, vec3 up, vec3 vw, vec3 sd, vec3 lt,
		float dist, float fw, float dry, out float rw) {
	float r = wx_ground.x;
	rw = 0.0;
	float vu = clamp(dot(view, up), 0.0, 1.0);
	if (wx_ground.y > 0.0) {
		col = mix(col, sky * 0.85, pow(1.0 - vu, 4.0) * 0.22 * wx_ground.y);  // (the sheen, as wx_ground_col)
	}
	float on = smoothstep(0.05, 0.3, r) * dry * (1.0 - smoothstep(0.035, 0.06, slope));
	if (on <= 0.0) return col;
	// where it stands: patches ~30 m and their edges ~6 m, pushed up in the hollows, kept off any slope
	vec4 n1 = texture(cloud_tex, wxz / 31.0 + vec2(0.13, 0.57));
	vec4 n2 = texture(cloud_tex, wxz / 6.1 + vec2(0.52, 0.29));
	float pm = n1.b * 0.7 + n1.r * 0.3 + (n2.g - 0.5) * 0.14 + cavity * 0.6 - slope * 3.0;
	float th = mix(0.87, 0.73, r);
	float aa = 0.012 + min(fw * 0.04, 0.06);
	float deep = smoothstep(th, th + 0.035 + aa, pm) * on;  // (the margin shallow: the ground under it shows)
	float rim = smoothstep(th - 0.1, th + 0.01, pm) * on;
	// the soaked rim: the earth darker and browner, never paler
	col *= mix(vec3(1.0), vec3(0.6, 0.57, 0.52), rim * (1.0 - deep));
	if (deep <= 0.0) return col;
	float g = clamp(-vw.y, 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - g, 5.0);
	vec3 mir = wx_mirror_sky(sky, wxz, vw, lt);
	vec3 rv = vec3(vw.x, -vw.y, vw.z);
	float sdt = max(dot(rv, sd), 0.0);
	vec3 glow = lt * (pow(sdt, 10.0) * 0.18 + pow(sdt, 160.0) * 0.8);
	float rk = wx_rings(wxz, dist, r);
	float ruf = 0.93 + 0.14 * n2.r;  // (the wind's ruffle: never one flat colour)
	// the floor under it: the ground soaked into a dark muddy brown; looking down that's most of what shows
	vec3 floor_c = mix(col * 0.5, vec3(0.15, 0.125, 0.095), 0.35);
	vec3 water = mix(floor_c, mir * ruf, 0.36 + 0.56 * fres) * (1.0 + 0.5 * rk) + glow;
	// (no brighter than the sky it mirrors: a puddle never a pale blotch on its own)
	water = min(water, max(mir, col));
	rw = deep;
	return mix(col, water, deep);
}
