shader_type spatial;
render_mode cull_back;

// THE HIVE'S TUNNELS (scripts/hive_tunnels.gd; meshes from tools/blender/hive_tunnel_kit.py), drawn as MultiMeshes:
// INSTANCE_CUSTOM.r is the piece's refinement (0 bare rock at the gate .. 1 most alien at the main shaft), .g its
// WEIRDNESS (1 a bore or a chamber; more in the hall, the chimney, the shafts; the most on the main shaft's rim).
// The hue is the mesh's vertex colour (linear); the GRAIN is the detail texture array (tools/gen_hive_tunnel_textures.py,
// assets/hive/tex/tunnel_detail.png: 0 bored rock, 1 scored stone, 2 ceramic plates, 3 dirt), sampled triplanar in
// world space: the walls take rock -> scored -> ceramic with depth, up-facing ground takes dirt and rubble.
// UV2.x marks the crystalline and ceramic faces: their MINERAL SHINE, a cool specular sheen that catches the TSF's lamps
// (killed in the texture's seams and chips). UV2.y is self-lit: only the daylight seen up through the gate's mouth.
// UV.x is the NODE mask: crystals, nodules and ports.
// ROUND 5 (the Developer: "more weirdness further in: seams of colour and pulsing light"), a gradient with depth, all in
// here (no light per seam): the gate's and the outer tier's rock stay plain; through the middle tier occasional thin
// mineral veins, a faint colour, barely glowing; in the inner tier veins of colour run along the ceramic plates' seams
// and cracks (the texture's own branching seams), breathing slowly and unevenly, with travelling pulses running along
// them, the nodes throbbing; the main shaft's rim the strongest. The colour an iridescent mineral palette (deep violet,
// cold cyan, sickly amber, a hint of magenta) drifting along a seam and over time like oil on water. Mostly dark: accents.
// And subtly wrong: some ceramic walls ripple slowly, a shimmer crawls over them.
uniform vec3 sheen_col : source_color = vec3(0.78, 0.8, 0.85);
uniform float sheen = 0.32;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tile_m = vec4(17.0, 19.0, 37.0, 11.0);  // metres a tile: rock, scored, ceramic, dirt (round 4: larger, the plates ~6 m)
uniform float vein_glow = 1.0;  // the whole effect's strength (tests, the graphics page)
uniform float vein_tile = 52.0;  // metres a tile of the veins' seam network

varying float k;
varying float weird;
varying vec3 wp;
varying vec3 wn;

// the deep tiers' strength: 0 in the rock, a trace through the middle tier, full from the inner
float deep(float kk) {
	return 0.1 * smoothstep(0.3, 0.42, kk) + 0.9 * smoothstep(0.56, 0.8, kk);
}

// the iridescent palette, cycling: deep violet, cold cyan, sickly amber, magenta
vec3 opal(float h) {
	vec3 c0 = vec3(0.32, 0.08, 0.85);
	vec3 c1 = vec3(0.05, 0.75, 0.9);
	vec3 c2 = vec3(0.85, 0.55, 0.06);
	vec3 c3 = vec3(0.8, 0.06, 0.55);
	float x = fract(h) * 4.0;
	float t = smoothstep(0.0, 1.0, fract(x));
	int i = int(floor(x));
	vec3 a = i == 0 ? c0 : (i == 1 ? c1 : (i == 2 ? c2 : c3));
	vec3 b = i == 0 ? c1 : (i == 1 ? c2 : (i == 2 ? c3 : c0));
	return mix(a, b, t);
}

void vertex() {
	k = INSTANCE_CUSTOM.r;
	weird = max(INSTANCE_CUSTOM.g, 1.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// subtly wrong: on some of the deep walls the surface ripples slowly, as if something moved under the plates
	float dk = max(deep(k), 0.85 * smoothstep(1.2, 1.3, weird));
	if (dk > 0.3 && wn.y < 0.5) {
		float patch = textureLod(detail, vec3(wp.xz / 160.0 + vec2(wp.y / 300.0), 0.0), 0.0).b;
		float rm = smoothstep(0.62, 0.8, patch) * dk;
		VERTEX += NORMAL * rm * 0.012 * sin(TIME * 0.9 + dot(wp, vec3(0.07, 0.05, 0.06)));
	}
}

vec3 tri(float slice, vec3 w, float t) {
	vec3 p = wp / t;
	vec3 a = texture(detail, vec3(p.zy, slice)).rgb;
	vec3 b = texture(detail, vec3(p.xz, slice)).rgb;
	vec3 c = texture(detail, vec3(p.xy, slice)).rgb;
	return a * w.x + b * w.y + c * w.z;
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	// the walls' grain by depth: rock, then scored stone, then ceramic plates
	float ws = clamp((k - 0.18) / 0.26, 0.0, 2.0);  // 0 .. 1 rock to scored (k 0.18 .. 0.44), 1 .. 2 scored to ceramic (.. 0.7)
	float s0 = floor(min(ws, 1.0));
	float f = ws - s0;
	vec3 d = tri(s0, w, tile_m[int(s0)]);
	if (f > 0.02) {
		d = mix(d, tri(s0 + 1.0, w, tile_m[int(s0) + 1]), smoothstep(0.0, 1.0, f));
	}
	// the ground: dirt and rubble where it faces up
	float g = smoothstep(0.55, 0.85, n.y);
	if (g > 0.01) {
		d = mix(d, tri(3.0, w, tile_m.w), g);
	}
	float det = d.r;
	float cav = d.g;
	float m = clamp(UV2.x, 0.0, 1.0) * (1.0 - cav);  // (no shine in the seams and chips)
	vec3 base = col * clamp(1.0 + 2.4 * (det - 0.5), 0.3, 1.8) * (1.0 - 0.4 * cav);
	// (round 4: a broad, soft variation over a couple of hundred metres, from the rock slice's blotches sampled very
	// large, so no tile repeats in step and the tone drifts instead of patching)
	float macro = texture(detail, vec3(wp.xz / 230.0 + vec2(wp.y / 410.0), 0.0)).b;
	base *= 0.86 + 0.28 * macro;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 emit = COLOR.rgb * UV2.y * 2.2;
	// (the hall, the chimney, the shafts and the pit chambers are clearly alien wherever they lie: their weirdness)
	float alien = smoothstep(1.2, 1.3, weird);
	float dk = max(deep(k), 0.85 * alien) * vein_glow;
	if (dk > 0.001) {
		// the veins: the ceramic slice's branching seams, at their own scale, where a broad mask lets them (rare in
		// the middle tier, most places deeper); not on the floor
		vec3 vs = tri(2.0, w, vein_tile);
		float region = texture(detail, vec3(wp.xz / 75.0 + vec2(wp.y / 90.0) + 0.37, 0.0)).b;
		float kk = max(smoothstep(0.42, 0.75, k), alien) * (0.85 + 0.15 * min(weird, 2.0));
		float on = smoothstep(mix(0.8, 0.44, kk), mix(0.9, 0.62, kk), region);
		float vein = smoothstep(0.2, 0.7, vs.g) * on * (1.0 - g);
		// the hue: drifting along the seam and over time, like oil on water
		float hue = region * 1.7 + dot(wp, vec3(0.0021, 0.0037, 0.0029)) + TIME * 0.018 + vs.b * 0.35;
		vec3 c = opal(hue);
		// breathing (slow, uneven) and travelling pulses running along the walls
		float breathe = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(TIME * 0.55 + region * 11.0 + 0.7 * sin(TIME * 0.23)), 2.0);
		float tp1 = pow(max(0.0, sin(dot(wp, vec3(0.021, 0.037, 0.017)) - TIME * 1.4 + region * 6.0)), 14.0);
		float tp2 = pow(max(0.0, sin(dot(wp, vec3(-0.031, 0.011, 0.026)) - TIME * 0.9)), 18.0);
		float pulse = 0.5 * breathe + 2.0 * (tp1 + 0.7 * tp2);
		emit += c * vein * pulse * dk * weird * 1.1;
		// the nodes: crystals, nodules, ports throbbing, each its own beat
		float node = clamp(UV.x, 0.0, 1.0);
		if (node > 0.01) {
			float beat = pow(0.5 + 0.5 * sin(TIME * (1.1 + 0.6 * region) + dot(wp, vec3(0.09, 0.05, 0.07))), 3.0);
			emit += opal(hue + 0.31) * node * (0.12 + 0.9 * beat) * dk * weird * 0.5;
		}
		// a shimmer crawling over some ceramic plates (the surface looks subtly wrong)
		float sh = smoothstep(0.6, 0.85, region) * pow(0.5 + 0.5 * sin(dot(wp, vec3(0.3, 0.17, 0.23)) + TIME * 2.1), 6.0);
		base = mix(base, base * (0.9 + 0.5 * opal(hue + 0.6)), sh * m * dk * 0.5);
		base *= 1.0 - 0.35 * vein;  // (the seam itself is dark where it isn't lit)
	}
	ALBEDO = mix(base, sheen_col * (0.4 + 0.6 * max(max(base.r, base.g), base.b)), fr * sheen * k * (0.35 + 0.65 * m));
	METALLIC = (0.05 + 0.35 * k) * (0.45 + 0.55 * m);
	ROUGHNESS = mix(0.93, mix(0.55, 0.2 + 0.2 * (1.0 - d.b), m), k) + 0.05 * cav;
	SPECULAR = (0.3 + (0.2 + 0.4 * m) * k) * (1.0 - 0.6 * cav);
	EMISSION = emit;
}
