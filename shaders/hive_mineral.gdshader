shader_type spatial;
render_mode cull_back;

// THE HIVE'S HARD SURFACES (scripts/hive_site.gd: the monument, the gates' teeth and linings, the wrecks; meshes from
// tools/blender/hive_kit.py). Albedo is the mesh's vertex colour (linear, as exported). The look (the Developer,
// 2026-10-24): engineered yet alien, mineral, a hard ceramic / metallic sheen, muted greys and dull bone-white,
// a faint sickly cast at grazing angles. No flesh, no wet highlights: one broad specular lobe, no clearcoat.
// Its own haze (FOG): the scene's fog colour and density (HiveSite copies them from the environment), thinned by
// haze_k, so the ~1,100 m monument still stands out of the air from the map's edge (15+ km) where the ground has faded.
uniform vec3 sheen_col : source_color = vec3(0.72, 0.76, 0.58);
uniform float sheen = 0.22;  // the grazing cast's strength
uniform float metal = 0.3;
uniform float rough = 0.42;
uniform vec3 fog_col : source_color = vec3(0.64, 0.67, 0.7);
uniform float fog_density = 0.0001;
uniform float haze_k = 0.18;  // x the scene's density
uniform float haze_max = 0.7;
// A real texture on it (the gates' funnels; the Developer 2026-11-17, HIVE BEACH: "clipping here, no texture"): GPT's slate
// tile (assets/terrain/hive_slate.png, the ground's), triplanar in world space at 9 m a tile, divided by its mean so the
// vertex colour's tone stays; tex_on 0 (the default): as before.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_on = 0.0;
uniform float tex_m = 9.0;
const vec3 TEX_MEAN = vec3(0.396, 0.412, 0.436);
// THE NAVAL HIVE's Meshy spire (2026-11-17): its baked albedo (UV) in place of the vertex colour when albedo_on is 1.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float albedo_on = 0.0;
uniform float albedo_gain = 1.0;  // (the spire's: its near-black slate lifted, so it reads as stone, not a bush, from the sea)
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = albedo_on > 0.0 ? texture(albedo_tex, UV).rgb * albedo_gain : COLOR.rgb;
	if (tex_on > 0.0) {
		vec3 bw = pow(abs(wnrm), vec3(4.0));
		bw /= bw.x + bw.y + bw.z;
		vec3 q = wpos / tex_m;
		vec3 d = texture(tex, q.zy).rgb * bw.x + texture(tex, q.xz).rgb * bw.y + texture(tex, q.xy).rgb * bw.z;
		c *= mix(vec3(1.0), d / TEX_MEAN, tex_on);
	}
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(c, sheen_col * (0.35 + 0.65 * max(max(c.r, c.g), c.b)), f * sheen);
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.55;
	float d = length(VERTEX);
	FOG = vec4(fog_col, min(haze_max, 1.0 - exp(-d * fog_density * haze_k)));
}
