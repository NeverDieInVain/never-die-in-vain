shader_type spatial;
render_mode cull_disabled;

// THE FACTORY'S MACHINES AND THE DEFENCES (tools/blender/hive_trunk_props.py set=factory): Meshy's own texture, as it is. What it painted blue or acid yellow lights itself,
// so a machine shows its seams from across a cavern with no lamp on it.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = false;
uniform float glow = 2.2;
instance uniform float big_k = 0.0;
instance uniform float gape = 0.0;  // THE SEALER (HiveTunnels._gate_open): 0 not one, over 0 shut and breathing, 1 drawn back into its rim, a ring of muscle
// THE VOXEL HIVE's (VoxelTunnels._machine_surfaces): where it meets the rock it turns into it, the same rock laid on in world space. 0 elsewhere.
uniform int rock_at = 0;  // 1: its foot (a turret, a pustule), 2: its rim (a sealer)
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
varying float k;
varying vec3 wp;
varying vec3 wn;
varying float rock_d;  // m into the rock's end of it
varying vec2 od;  // (a sealer: where this was from its middle, before it drew back)

void vertex() {
	k = max(INSTANCE_CUSTOM.r, big_k);
	rock_d = rock_at == 1 ? 7.0 - VERTEX.y : (rock_at == 2 ? (length(VERTEX.xy - vec2(0.0, 110.0)) - 104.0) * 0.5 : -100.0);
	od = VERTEX.xy - vec2(0.0, 110.0);
	if (gape > 0.0) {
		vec2 d = VERTEX.xy - vec2(0.0, 110.0);
		float r = length(d);
		float a = atan(d.y, d.x);
		float g = gape + 0.018 * (0.5 + 0.5 * sin(TIME * 1.3 + r * 0.03));
		const float GATE_RADIUS = 118.0;
		if (r < GATE_RADIUS && r > 0.01) {
			// (its middle drawn out to the rim, bunching into folds as it goes)
			float in_k = 1.0 - r / GATE_RADIUS;
			float r2 = GATE_RADIUS - (GATE_RADIUS - r) * (1.0 - 0.93 * g);
			r2 -= 6.0 * g * in_k * (0.5 + 0.5 * cos(a * 13.0));
			VERTEX.xy = vec2(0.0, 110.0) + d / r * r2;
			VERTEX.z += g * (1.0 - g * 0.4) * in_k * 26.0 * cos(a * 13.0);
		}
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
}

vec4 rock(vec3 p, vec3 n, vec3 dx, vec3 dy) {  // (its colour, and the grain)
	vec3 b = pow(abs(n), vec3(4.0));
	b /= max(b.x + b.y + b.z, 0.001);
	vec3 c = textureGrad(rock_tex, p.zy / 61.0, dx.zy / 61.0, dy.zy / 61.0).rgb * b.x + textureGrad(rock_tex, p.xz / 61.0, dx.xz / 61.0, dy.xz / 61.0).rgb * b.y
		+ textureGrad(rock_tex, p.xy / 61.0, dx.xy / 61.0, dy.xy / 61.0).rgb * b.z;
	float g = textureGrad(rock_n, vec3(p.zy / 23.0, 1.0), dx.zy / 23.0, dy.zy / 23.0).b * b.x + textureGrad(rock_n, vec3(p.xz / 23.0, 1.0), dx.xz / 23.0, dy.xz / 23.0).b * b.y
		+ textureGrad(rock_n, vec3(p.xy / 23.0, 1.0), dx.xy / 23.0, dy.xy / 23.0).b * b.z;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	vec3 col = mix(vec3(l), c, 0.55) * (0.65 + 1.5 * g);
	// (a foot stands in the floor's dust, whichever way its own faces lean; a rim in the wall)
	float dust = rock_at == 1 ? 1.0 : smoothstep(0.5, 0.94, n.y);
	return vec4(mix(col, vec3(0.147, 0.119, 0.089) * (0.5 + l) * (0.7 + 1.2 * g), dust * 0.75) * mix(1.0, 0.72, dust), g);
}

void fragment() {
	// (its middle parts: what lay across it would be drawn right over the opening)
	if (gape > 0.01 && length(od) < 38.0 * smoothstep(0.0, 0.25, gape) * (0.85 + 0.15 * cos(atan(od.y, od.x) * 13.0))) {
		discard;
	}
	vec3 c = texture(albedo_tex, UV).rgb;
	float to_rock = 0.0;
	if (rock_at > 0) {
		vec3 dx = dFdx(wp);
		vec3 dy = dFdy(wp);
		float pale = smoothstep(0.25, 0.6, min(c.r, min(c.g, c.b)));
		c *= mix(vec3(1.0), vec3(0.58, 0.575, 0.58), pale);  // (its cream plates to the walls' stone; what's dark or lit left alone)
		if (rock_d > -4.0) {
			vec4 r = rock(wp, normalize(wn), dx, dy);
			to_rock = smoothstep(-1.5, 4.5, rock_d + (r.a - 0.4) * 9.0);  // (its edge ragged with the grain)
			c = mix(c, r.rgb, to_rock);
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).xyz;
		NORMAL_MAP_DEPTH = 1.0 - 0.6 * to_rock;
	}
	float blue = smoothstep(0.1, 0.35, c.b - max(c.r, c.g * 0.85));
	float acid = smoothstep(0.08, 0.3, min(c.r, c.g) - c.b);
	EMISSION = (vec3(0.14, 0.38, 1.0) * blue + vec3(0.72, 0.8, 0.12) * acid * step(0.35, c.g)) * glow * (0.3 + dot(c, vec3(0.5))) * (1.0 - to_rock);
	// (the deep's ambient: a machine's never a black shape in its own blue, it's lit by it. Teal at the core; none up in the outer tunnels, where it's pitch black)
	EMISSION += c * mix(vec3(0.16, 0.3, 0.75), vec3(0.2, 0.55, 0.5), smoothstep(1.7, 1.85, k)) * smoothstep(0.95, 1.2, k) * (0.55 + 1.3 * smoothstep(1.7, 1.85, k));
}
