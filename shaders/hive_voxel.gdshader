shader_type spatial;

// THE HIVE'S TUNNELS FROM VOXELS (scripts/voxel_tunnels.gd; meshes from tools/gen_hive_voxel.py): no UVs, so the trunk's own Meshy
// rock (hive_trunk_kit_Image_0.jpg, the loose reference) is laid on in world space from three sides, the detail array's grain over it
// (assets/hive/tex/hive_rock_n.png: 0 bored rock, 1 scored stone, 2 ceramic plates, 3 dirt, 4 the Meshy rock's relief). Baked per vertex (CUSTOM0): r the
// ambient occlusion off the distance field (the crevices, the floor's edges, behind the ribs), g the depth (0 bare rock .. 1 the
// deep: the trunk's dry green sheen on the walls' ridges, never a wet glow), b how far to the side of the nearest conduit in the floor
// (24 m either way, 0.5 on it: thin lit lines under the crust, brighter with depth), a how grown it is rather than bored (the baffles, the
// columns, the burrows' rims: pale dry bone in fine layers). The look the Developer liked in the trunk: pitch black
// at the start, the lamps showing everything.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray rock_n : filter_linear_mipmap_anisotropic, repeat_enable;  // (tools/gen_hive_rock_normals.py: rg the relief, b the grain; slice 4 the Meshy rock's relief)
uniform float tile_rock = 61.0;  // metres a tile of the Meshy rock
uniform float tile_wall = 23.0;  // ... of the grain
uniform float tile_floor = 13.0;
uniform vec3 sheen_col : source_color = vec3(0.28, 0.42, 0.34);
uniform vec3 bone_col : source_color = vec3(0.66, 0.6, 0.5);
uniform vec3 line_col : source_color = vec3(0.3, 0.62, 1.0);
uniform float bump = 1.0;  // how strong the relief is
const float SLOPE = 1.5;  // (gen_hive_rock_normals.py's)
uniform vec3 floor_col : source_color = vec3(0.42, 0.38, 0.33);

varying float ao;
varying float k;
varying float line_m;
varying float grown;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	ao = CUSTOM0.r;
	k = CUSTOM0.g * 1.2;
	line_m = (CUSTOM0.b * 2.0 - 1.0) * 24.0;
	grown = CUSTOM0.a;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 blend_w(vec3 n) {
	vec3 b = pow(abs(n), vec3(4.0));
	b = max(b / max(b.x + b.y + b.z, 0.001) - 0.04, 0.0);  // (under 0.04: not read at all, eased to nothing)
	b /= b.x + b.y + b.z;
	return b;
}

// (only the sides that show: most of the rock faces one way and the steep blend leaves the others nothing, so it's one or two reads, not
// three. The derivatives from outside the branches, or the mips break along their edges.)
// The grain (w) and which way its relief leans the surface (xyz, in the world).
vec4 tri(vec3 p, vec3 dx, vec3 dy, vec3 b, float slice, float tile) {
	vec4 s = vec4(0.0);
	if (b.x > 0.0) { vec3 t = textureGrad(rock_n, vec3(p.zy / tile, slice), dx.zy / tile, dy.zy / tile).rgb; s += vec4(0.0, t.g - 0.5, t.r - 0.5, t.b) * b.x; }
	if (b.y > 0.0) { vec3 t = textureGrad(rock_n, vec3(p.xz / tile, slice), dx.xz / tile, dy.xz / tile).rgb; s += vec4(t.r - 0.5, 0.0, t.g - 0.5, t.b) * b.y; }
	if (b.z > 0.0) { vec3 t = textureGrad(rock_n, vec3(p.xy / tile, slice), dx.xy / tile, dy.xy / tile).rgb; s += vec4(t.r - 0.5, t.g - 0.5, 0.0, t.b) * b.z; }
	return s;
}

vec3 tri_col(vec3 p, vec3 dx, vec3 dy, vec3 b, float tile) {
	vec3 s = vec3(0.0);
	if (b.x > 0.0) { s += textureGrad(albedo_tex, p.zy / tile, dx.zy / tile, dy.zy / tile).rgb * b.x; }
	if (b.y > 0.0) { s += textureGrad(albedo_tex, p.xz / tile, dx.xz / tile, dy.xz / tile).rgb * b.y; }
	if (b.z > 0.0) { s += textureGrad(albedo_tex, p.xy / tile, dx.xy / tile, dy.xy / tile).rgb * b.z; }
	return s;
}

void fragment() {
	vec3 b = blend_w(wn);
	vec3 dx = dFdx(wp);
	vec3 dy = dFdy(wp);
	vec3 base = tri_col(wp, dx, dy, b, tile_rock);
	// (a second, larger tiling under it: no repeat shows across a 300 m cavern)
#ifndef LITE
	base = mix(base, tri_col(wp * 0.37 + 11.0, dx * 0.37, dy * 0.37, b, tile_rock), 0.4);
#endif
	float up = smoothstep(0.5, 0.94, wn.y);
	vec4 gr = vec4(0.0);
	if (up < 0.99) { gr += tri(wp, dx, dy, b, floor(clamp(k, 0.0, 1.0) + 0.5), tile_wall) * (1.0 - up); }
	if (up > 0.01) {  // (the floor: flat, one read)
		vec3 t = textureGrad(rock_n, vec3(wp.xz / tile_floor, 3.0), dx.xz / tile_floor, dy.xz / tile_floor).rgb;
		gr += vec4(t.r - 0.5, 0.0, t.g - 0.5, t.b) * up;
	}
	float grain = gr.w;
	float lum = dot(base, vec3(0.3, 0.55, 0.15));
	vec3 col = mix(vec3(lum), base, 0.55) * (0.65 + 1.5 * grain);
	col = mix(col, floor_col * (0.5 + lum) * (0.7 + 1.2 * grain), up * 0.6);  // (the floor: earthier, dustier)
	// the sheen: on the lit ridges of the walls, growing with depth
	float ridge = smoothstep(0.04, 0.22, lum) * (1.0 - up);
	float g = smoothstep(0.05, 0.9, k);
	col = mix(col, (col + 0.03) * sheen_col * 3.4, g * ridge * 0.6);
	// (the rock's own colour drifts over tens of metres, the same over the walls and what's grown out of them: warm where it's old, cold where it's cut)
	float drift = 0.5 + 0.25 * sin(wp.x * 0.019 + 1.6 * sin(wp.z * 0.011)) + 0.25 * sin(wp.z * 0.023 - wp.y * 0.031 + 1.2 * sin(wp.x * 0.013));
	col *= mix(vec3(0.9, 0.96, 1.08), vec3(1.16, 1.02, 0.86), drift);
	// what's worn: the lips and the tips gone pale, in streaks and patches, never a painted band (the same rock under it: its light and dark kept)
	float dist = length(VERTEX);
	float gw = smoothstep(0.18, 0.95, grown * (0.62 + 0.38 * drift) + (grain - 0.4) * 0.55 + (lum - 0.3) * 0.5) * (1.0 - up);
#ifndef LITE
	// (thin layers in it, dipping and swelling, in places none)
	float dip = 3.2 * sin(wp.x * 0.041 + 1.7 * sin(wp.z * 0.023)) + 2.6 * sin(wp.z * 0.057 + wp.y * 0.031);
	float ly = wp.y * 0.72 + dip + lum * 7.0;
	float lay = 0.5 + 0.28 * sin(ly) + 0.22 * sin(ly * 2.63 + 1.3 * sin(ly * 0.37) + grain * 2.0);
	lay = mix(0.5, lay, smoothstep(-0.3, 0.8, sin(wp.y * 0.047 + dip * 0.6) + 0.5 * sin(wp.x * 0.029 - wp.z * 0.037)) * (1.0 - smoothstep(90.0, 260.0, dist)));
#else
	float lay = 0.5;
#endif
	col = mix(col, bone_col * (0.12 + 1.15 * lum + 0.6 * grain) * (0.8 + 0.2 * lay), gw * 0.58);
#ifndef LITE
	// the relief: the grain's near, the rock's own further off, both from the baked slopes (the mips flatten them with distance: nothing to speckle)
	float bk = bump * (1.0 - smoothstep(220.0, 520.0, dist));
	if (bk > 0.01) {
		vec3 lean = gr.xyz * (0.8 - 0.25 * up);
		if (up < 0.99) { lean += tri(wp, dx, dy, b, 4.0, tile_rock).xyz * (1.0 - up); }
		lean *= 2.0 * SLOPE * bk;
		vec3 n = normalize(wn);
		lean -= n * dot(lean, n);
		NORMAL = normalize((VIEW_MATRIX * vec4(n + lean, 0.0)).xyz);
	}
#endif
	// the conduits: a thin line, broken where the crust's thick, a faint pulse running down it
	float lw = max(0.32, fwidth(line_m) * 0.8);
	float ln = (1.0 - smoothstep(lw * 0.5, lw, abs(line_m))) * step(abs(line_m), 23.0) * up * min(1.0, 0.32 / lw * 1.6);
	// (where one conduit's reach gives way to another's the count jumps from side to side: no line there)
	float jump = 1.0 - smoothstep(1.3, 1.9, fwidth(line_m) / max(length(vec2(length(dx), length(dy))), 1e-4));
	ln *= jump;
	float halo = jump * exp(-abs(line_m) * 0.55) * step(abs(line_m), 23.0) * up;
	float gap = smoothstep(0.1, 0.32, grain + lum * 0.4) * (0.65 + 0.35 * sin(TIME * 0.9 - (wp.x + wp.z) * 0.05));
	float deep = smoothstep(0.28, 1.0, k);
	float occ = mix(0.18, 1.0, smoothstep(0.05, 0.75, ao));
	ALBEDO = col * occ * mix(1.0, 0.66, up);  // (the floor faces the lamp square on: it'd wash out)
	EMISSION = sheen_col * ridge * smoothstep(0.35, 1.0, k) * (0.25 + grain) * 0.08 * occ
		+ line_col * (ln * 1.5 + halo * 0.05) * gap * deep;
	AO = occ;
	METALLIC = g * ridge * 0.5;
	ROUGHNESS = mix(0.92, 0.55, g * ridge);
	SPECULAR = 0.3 + 0.25 * g;
}
