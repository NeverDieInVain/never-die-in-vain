shader_type spatial;
render_mode vertex_lighting;
// The Type-92's painted texture (tools/blender/k89_shield_bake.py): the map's colours as painted, the vertex colours say
// what the livery tints: R by its navy, G by its white.
// `wear` (the Developer 2026-11-09, per shield: MechV3.shield_wear): 0 as new; 0.25 chipped and pocked; 0.5 shot up, craters
// through the paint and soot round them; 0.75 very shot up, the holes starting to glow; 0.95 going, slag and hot metal. Nothing
// is computed on a sound shield, and the mesh never changes.
uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 dk_col : source_color = vec3(0.12, 0.15, 0.24);
uniform vec3 lt_col : source_color = vec3(0.84, 0.83, 0.78);
instance uniform float wear = 0.0;
varying vec3 obj;

void vertex() {
	ROUGHNESS = 0.68;
	obj = VERTEX;
}

float h13(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The nearest live pit in a grid of `cell` m across the plate (its x and y; z is through it): xy its way from the centre (length 1 at
// its rim), w a number of its own. No pit: length big.
vec3 pit_of(vec2 q, float cell, float chance, float seed, float rmin, float rmax) {
	vec2 c = q / cell;
	vec2 base = floor(c - 0.5);
	vec3 best = vec3(9.0, 0.0, 0.0);
	float bl = 81.0;
	for (int x = 0; x < 2; x++) { for (int y = 0; y < 2; y++) {
		vec3 id = vec3(base + vec2(float(x), float(y)), seed);
		if (h13(id) >= chance) {
			continue;
		}
		vec2 at = id.xy + 0.25 + 0.5 * vec2(h13(id + 11.0), h13(id + 23.0));
		float n = h13(id + 51.0);
		vec2 v = (c - at) / mix(rmin, rmax, n);
		float l = dot(v, v);
		if (l < bl) {
			bl = l;
			best = vec3(v, n);
		}
	}}
	return best;
}

// One layer of holes on `col`: soot round it, a thin torn edge of bare metal, black in the throat, its far wall catching the light. `d`: the ragged distance.
vec3 holes(vec3 col, float d, float y, float n, float soot) {
	if (d > 2.6) {
		return col;
	}
	col *= 1.0 - 0.8 * soot * smoothstep(2.5, 1.0, d);
	col = mix(col, vec3(0.36, 0.36, 0.38) * (0.75 + 0.5 * n), smoothstep(1.1, 0.96, d));
	col = mix(col, vec3(0.03, 0.028, 0.03), smoothstep(0.92, 0.74, d));
	return col + vec3(0.16) * smoothstep(0.86, 0.6, d) * smoothstep(0.1, 0.8, y) * smoothstep(0.2, 0.6, d);
}

void fragment() {
	vec3 tint = mix(mix(vec3(1.0), dk_col, COLOR.r), lt_col, COLOR.g);
	vec3 col = texture(albedo, UV).rgb * tint;
	vec3 hot = vec3(0.0);
	if (wear > 0.01) {
		float n1 = vnoise(obj * 1.7);
		float n2 = vnoise(obj * 7.0 + 3.0);
		// the paint going: small chips, fine and scattered, dark primer under them; grime over all of it
		float n3 = vnoise(obj * 19.0 + 5.0);
		float chip = smoothstep(0.8 - wear * 0.2, 0.86 - wear * 0.2, n3 * 0.7 + n2 * 0.3);
		col = mix(col, vec3(0.17, 0.17, 0.18), chip * 0.8);
		col *= 1.0 - 0.34 * wear * (0.5 + 0.5 * n1);
		// glancing scars, long and thin across the plate
		float scar = smoothstep(0.965 - wear * 0.06, 0.995, vnoise(obj * vec3(1.2, 11.0, 11.0) + 9.0));
		col = mix(col, vec3(0.62, 0.62, 0.65), scar * clamp(wear * 2.0, 0.0, 0.8));
		// the rounds that bit: small pocks, then craters
		float rag = (vnoise(obj * 11.0) - 0.5) * 0.34;
		vec3 sm = pit_of(obj.xy, 0.62, clamp(wear * 1.2, 0.0, 0.8), 7.0, 0.13, 0.27);
		col = holes(col, length(sm.xy) + rag, sm.y, sm.z, 0.55);
		vec3 big = pit_of(obj.xy, 1.3, clamp((wear - 0.3) * 1.5, 0.0, 0.85), 31.0, 0.16, 0.3);
		float bd = length(big.xy) + rag;
		col = holes(col, bd, big.y, big.z, 0.9);
		// past 0.65 the worst of them glow at the torn edge; at the end patches of the plate have run to slag, hot only where they meet the paint
		float heat = smoothstep(0.65, 1.0, wear);
		if (heat > 0.0) {
			float flick = 0.75 + 0.25 * sin(TIME * (2.0 + big.z * 3.0) + big.z * 40.0);
			float ring = smoothstep(0.62, 0.86, bd) * smoothstep(1.12, 0.9, bd);
			hot += vec3(1.5, 0.42, 0.06) * ring * step(big.z, heat * 1.3) * (0.4 + heat) * flick;
			float sl = n1 + (n2 - 0.5) * 0.14 + (wear - 0.95) * 1.5 - 0.07;
			float go = smoothstep(0.8, 0.93, wear);
			col = mix(col, vec3(0.04, 0.036, 0.038) + vec3(0.05) * n2, smoothstep(0.63, 0.67, sl) * go);
			hot += vec3(1.5, 0.5, 0.08) * smoothstep(0.61, 0.635, sl) * smoothstep(0.675, 0.65, sl) * go * flick;
		}
	}
	ALBEDO = col;
	EMISSION = hot;
	METALLIC = 0.15;
}
