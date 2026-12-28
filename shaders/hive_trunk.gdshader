shader_type spatial;
render_mode cull_disabled;

// THE HIVE'S TRUNK (scripts/hive_tunnels.gd, a layout with look.material "trunk"; meshes from tools/blender/hive_trunk_kit.py),
// drawn as MultiMeshes: INSTANCE_CUSTOM.r is the depth (0 bare rock .. 1 the heart). The Developer 2026-11-06: "start it as
// just bare rock and gradually greensheen it further in", dry and hard, a metallic oxide on the ridges, never a wet glow.
// The Meshy texture gives the plates; at this size (a 300 m piece on one 2048 map) it's soft up close, so the detail array
// (assets/hive/tex/tunnel_detail.png: 0 bored rock, 1 scored stone, 2 ceramic plates, 3 dirt) lays grain over it, triplanar.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_wall = 23.0;  // metres a tile
uniform float tile_floor = 13.0;
uniform vec3 sheen_col : source_color = vec3(0.28, 0.42, 0.34);  // (2026-11-11, the Developer: "make both more subtle rather than so overwhelmingly coloured", "more subtle tones rather than this room is blue, this room is green": greyed from 0.16, 0.5, 0.33)
// (a prop's solid core, the filled-in parts between its plates: no UVs of its own, so the prop's own texture laid over it
// in world space, a shade darker: the same rock, sunk in the gaps)
uniform bool core = false;
uniform float core_tile = 37.0;
uniform float core_shade = 0.62;

// (depth over 1: the factory and the core. The Developer 2026-11-06: "I like the organic tentacle conduits and blue glow"; the core's teal is the frame of the Superior)
uniform vec3 deep_col : source_color = vec3(0.26, 0.38, 0.6);  // (greyed from 0.1, 0.42, 1.0, the same day; 2026-11-12 "gone a little too far now, a touch more color especially in the floor conduits": a little back)
uniform vec3 core_col : source_color = vec3(0.3, 0.9, 0.82);
uniform vec3 bone_col : source_color = vec3(0.62, 0.57, 0.47);

instance uniform float big_k = 0.0;  // (the core's cavern, one mesh, not a MultiMesh: hive_tunnels.gd "big")
varying float k;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	k = max(INSTANCE_CUSTOM.r, big_k);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float tri(vec3 p, vec3 n, float slice, float tile) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= max(b.x + b.y + b.z, 0.001);
	return texture(detail, vec3(p.zy / tile, slice)).r * b.x
		+ texture(detail, vec3(p.xz / tile, slice)).r * b.y
		+ texture(detail, vec3(p.xy / tile, slice)).r * b.z;
}

vec3 tri_col(vec3 p, vec3 n, float tile) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= max(b.x + b.y + b.z, 0.001);
	return texture(albedo_tex, p.zy / tile).rgb * b.x + texture(albedo_tex, p.xz / tile).rgb * b.y + texture(albedo_tex, p.xy / tile).rgb * b.z;
}

// (a cheap value noise for the conduits: GPT's art pass, 2026-11-12)
float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float deep = smoothstep(1.0, 1.25, k);
	// (the green into the blue: over the whole first descent and the Foundry, not a few hundred metres, so the two run into each other)
	vec3 sheen = mix(mix(sheen_col, deep_col, smoothstep(0.85, 1.45, k)), core_col, smoothstep(1.7, 1.85, k));
	// (the conduits and veins keep the full colour: the Developer 2026-11-12, "a touch more color especially in the floor conduits", "just not so much
	// ambient color EVERYWHERE": the colour in the lines, the rest of the rock near grey)
	vec3 vivid = mix(mix(vec3(0.16, 0.5, 0.33), vec3(0.1, 0.42, 1.0), smoothstep(0.85, 1.45, k)), core_col, smoothstep(1.7, 1.85, k));
	float in_core = smoothstep(1.7, 1.85, k);
	float tone = mix(0.6, 1.0, in_core);  // (the glow's strength outside the core: toned down the same day; the core's as it was)
	vec3 base = core ? tri_col(wp, wn, core_tile) * core_shade : texture(albedo_tex, UV).rgb;
	float lum = dot(base, vec3(0.3, 0.55, 0.15));
	float up = smoothstep(0.55, 0.8, abs(wn.y));
	float grain = mix(tri(wp, wn, mix(0.0, 1.0, k), tile_wall), tri(wp, wn, 3.0, tile_floor), up);
	vec3 col = base * (0.7 + 1.6 * grain);
	// the sheen: on the plates' ridges and lit faces of the wall (not the floor), growing with depth
	float ridge = smoothstep(0.03, 0.2, lum) * (1.0 - up);
	float g = smoothstep(0.03, 0.9, min(k, 1.0));
	col = mix(mix(col, vec3(lum) * (0.7 + 1.6 * grain), 0.6), col, g);
	col = mix(col, (col + 0.03) * sheen * mix(3.4, 4.5, in_core), g * ridge * 0.75 * (1.0 - 0.6 * deep));
	col = mix(col, bone_col * (0.5 + lum * 2.0) * (0.7 + 1.2 * grain), deep * ridge * 0.75);  // (the deep's plates turn to bone)
	// (the deep's own faint glow, on the plates' ridges: it's there with no lamp on it)
	EMISSION = core ? vec3(0.0) : mix(sheen, vivid, 0.5) * ridge * smoothstep(0.3, 1.0, k) * (0.25 + grain) * (0.1 + 0.25 * deep) * tone;
	float groove = 0.0;
	if (deep > 0.0 && !core) {
		// THE CONDUITS (the Developer 2026-11-12: the floor lines looked "a bit cartoony"; GPT's pass): two families of wandering channels, each on its own
		// (not one sine times another: that drew a grid with star-bright crossings), warped broadly so no rhythm shows, thicker and thinner along their
		// length, fading under the crust in places, sunk in a darker groove in the rock, the light in them a muted colour with little halo
		vec2 q = wp.xz + wp.y * 0.6;
		q += (vec2(noise2(q * 0.009 + 4.1), noise2(q * 0.011 + 19.7)) - 0.5) * 8.0;
		float broad_n = noise2(q * 0.012);
		float fine_n = noise2(q * 0.045 + 17.3);
		float d1 = abs(sin(q.x * 0.031 + sin(q.y * 0.023) * 2.6));
		float d2 = abs(sin(q.y * 0.037 + sin(q.x * 0.019) * 2.6));
		float swell = mix(0.65, 1.4, noise2(q * 0.09 + 41.0));  // (each trunk thicker and thinner over 8-15 m stretches)
		float width1 = mix(0.010, 0.027, broad_n) * swell;
		float width2 = mix(0.007, 0.017, fine_n);
		float aa1 = max(fwidth(d1) * 1.25, 0.0015);
		float aa2 = max(fwidth(d2) * 1.25, 0.0015);
		float crust = mix(0.18, 1.0, smoothstep(0.28, 0.6, fine_n));
		float dim = mix(0.15, 1.0, smoothstep(0.22, 0.42, noise2(q * 0.07 + 3.3)));  // (about a quarter of a trunk down to a faint glow under the crust)
		float core1 = (1.0 - smoothstep(width1, width1 + aa1, d1)) * crust * dim;
		float core2 = (1.0 - smoothstep(width2, width2 + aa2, d2)) * mix(0.35, 1.0, crust) * 0.35;
		float vein = max(core1, core2) * (0.94 + 0.06 * sin(TIME * 0.32 - q.x * 0.018 + broad_n * 6.283));  // (a slow drift of 6%, never a pulse)
		float near = 1.0 - smoothstep(150.0, 650.0, length(VERTEX));  // (far off they'd alias to dots)
		groove = max(1.0 - smoothstep(width1 * 4.0, width1 * 7.0 + aa1, d1), (1.0 - smoothstep(width2 * 4.0, width2 * 7.0 + aa2, d2)) * 0.45) * near;  // (the groove runs on unbroken where the light's dim)
		float halo = max((1.0 - smoothstep(width1 * 2.0, width1 * 10.0 + aa1, d1)) * dim, (1.0 - smoothstep(width2 * 2.0, width2 * 9.0 + aa2, d2)) * 0.25) * crust;
		vec3 vein_col = mix(vec3(dot(vivid, vec3(0.2126, 0.7152, 0.0722))), vivid, mix(0.6, 1.0, in_core)) * mix(vec3(0.88, 1.02, 0.98), vec3(0.92, 0.98, 1.08), broad_n);
		EMISSION += vein_col * vein * deep * near * mix(0.06, 0.48, up);
		EMISSION += vein_col * halo * deep * near * mix(0.015, 0.1, up);
		// (in_core: the core's cavern, lit enough to see how big it is; elsewhere only a little of the deep's colour in the rock)
		EMISSION += sheen * col * deep * (0.08 * tone + 1.2 * in_core);
	}
	col *= 1.0 - groove * 0.18;  // (the channel sunk in the rock: dark round the light)
	ALBEDO = col * mix(1.0, 0.5, up);  // (the floor faces the lamp square on: it'd wash out)
	if (!core) {
		NORMAL_MAP = texture(normal_tex, UV).xyz;
		NORMAL_MAP_DEPTH = 1.2;
	}
	METALLIC = g * ridge * 0.55;
	ROUGHNESS = mix(mix(0.92, 0.52, g * ridge), 0.78, groove * 0.25);
	SPECULAR = core ? 0.15 : 0.3 + 0.3 * g;
}
