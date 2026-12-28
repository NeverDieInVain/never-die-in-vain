shader_type spatial;
render_mode cull_back;

// THE HIVE'S ROCKS (scripts/hive_rocks.gd; the Developer 2026-12-10: "give them proper textures"): a real stone tile wrapped
// triplanar over each rock IN ITS OWN SPACE, in metres (TEX_M a tile), so the stone stays the same size on a 2 m block and a 20 m
// crag, leans with the rock, and doesn't swim when the floating origin moves. Each rock's slice of the tile is its own.
// The mesh's vertex colour still says how light each face is (split faces, the darker foot, dust on the tops).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tex_mean = vec3(0.1, 0.11, 0.12);  // the tile's mean, linear
uniform float tex_m = 8.0;
uniform float hue = 0.0;  // 1 the tile's own colour, 0 the vertex colour's (the concrete: its grey and its rust)
uniform float bump = 1.3;
uniform float gain = 1.0;
uniform float rough = 0.92;
uniform float big = 0.75;  // the broad patches' strength
// the Hive's haze, as hive_mineral.gdshader's (HiveSite copies the scene's)
uniform vec3 fog_col : source_color = vec3(0.64, 0.67, 0.7);
uniform float fog_density = 0.0001;
uniform float haze_max = 0.7;

varying vec3 opos;
varying vec3 onrm;
varying flat vec3 ax;
varying flat vec3 ay;
varying flat vec3 az;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float id = float(INSTANCE_ID);
	opos = VERTEX * s / tex_m + fract(vec3(id * 0.618, id * 0.755, id * 0.57));
	onrm = NORMAL / s;
	ax = normalize(MODELVIEW_MATRIX[0].xyz);
	ay = normalize(MODELVIEW_MATRIX[1].xyz);
	az = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec3 n = normalize(onrm);
	float d = length(VERTEX);
	vec3 bw = pow(abs(n), vec3(6.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 t = texture(tex, opos.zy).rgb * bw.x + texture(tex, opos.xz).rgb * bw.y + texture(tex, opos.xy).rgb * bw.z;
	const vec3 LUM = vec3(0.3, 0.59, 0.11);
	// (the same stone four times the size under it: broad darker and dustier patches, so a 20 m crag isn't one even grain)
	vec3 q = opos * 0.23 + 0.37;
	vec3 g = texture(tex, q.zy).rgb * bw.x + texture(tex, q.xz).rgb * bw.y + texture(tex, q.xy).rgb * bw.z;
	t *= mix(1.0, dot(g, LUM) / dot(tex_mean, LUM), big);
	vec3 own = COLOR.rgb * t / tex_mean;
	vec3 tile = t * dot(COLOR.rgb, LUM) / dot(tex_mean, LUM);
	ALBEDO = mix(own, tile, hue) * gain;
	float bk = bump * (1.0 - smoothstep(250.0, 500.0, d));
	if (bk > 0.0) {
		vec2 bx = texture(tex_n, opos.zy).xy * 2.0 - 1.0;
		vec2 by = texture(tex_n, opos.xz).xy * 2.0 - 1.0;
		vec2 bz = texture(tex_n, opos.xy).xy * 2.0 - 1.0;
		// (each plane's lean, laid on the face's own normal; the images' y runs down)
		vec3 m = vec3(0.0, -bx.y, bx.x) * bw.x + vec3(by.x, 0.0, -by.y) * bw.y + vec3(bz.x, -bz.y, 0.0) * bw.z;
		m = normalize(n + m * bk);
		NORMAL = normalize(ax * m.x + ay * m.y + az * m.z);
	}
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	FOG = vec4(fog_col, min(haze_max, 1.0 - exp(-d * fog_density)));
}
