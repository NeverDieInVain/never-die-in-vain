shader_type spatial;
// The A-10's rotaries (tools/blender/a10_torso.py's parts "gun" and "bar", scripts/a10_guns.gd): GPT's gunmetal tile laid on from the three
// axes (tools/a10_surface_tex.py; the grain along the barrels), the vertex colour darkening what's meant to be darker, and the steel heating
// under sustained fire as the Type-87's and the Intruder's (shaders/t87_heat.gdshader, a6_barrel.gdshader): a straw / bronze / blue temper
// tint first, then a dull red glow, orange at the hottest, running back from the muzzle as it builds.
// barrel_heat per instance, 0-1: MechModel.gun_heat 2 / 3 (the mount: none, it's behind BARREL_Z.y).
uniform sampler2D gun_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 2.4;  // metres a tile
instance uniform float barrel_heat = 0.0;
uniform vec2 BARREL_Z = vec2(-8.1, -2.3);  // the muzzle, the breech end (the gun's frame)
varying float along;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	along = clamp((VERTEX.z - BARREL_Z.y) / (BARREL_Z.x - BARREL_Z.y), 0.0, 1.0);
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 w = pow(abs(normalize(ln)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = lp / tile_m;
	vec3 tile = texture(gun_tex, p.zy).rgb * w.x + texture(gun_tex, p.zx).rgb * w.y + texture(gun_tex, p.xy).rgb * w.z;
	vec3 col = tile * COLOR.rgb * 11.0;  // (the frame grey, 0.2 in sRGB-ish terms, leaves the tile a little lifted: it reads as steel, not a hole)
	float rough = 0.5;
	vec3 em = vec3(0.0);
	float heat = barrel_heat;
	if (heat > 0.002) {
		float tmp = heat * (0.3 + 0.7 * along) * smoothstep(0.0, 0.15, along);
		vec3 tc = mix(vec3(0.62, 0.50, 0.28), vec3(0.38, 0.24, 0.36), smoothstep(0.32, 0.42, tmp));
		tc = mix(tc, vec3(0.20, 0.25, 0.40), smoothstep(0.42, 0.52, tmp));
		col = mix(col, tc * 0.6, smoothstep(0.22, 0.34, tmp) * 0.6);
		rough = mix(rough, 0.85, smoothstep(0.3, 0.6, tmp));
		float g = smoothstep(0.55, 1.0, tmp);
		vec3 gc = mix(vec3(0.55, 0.04, 0.0), vec3(1.0, 0.42, 0.06), smoothstep(0.8, 1.0, tmp));
		em = gc * g * g * 3.0;
	}
	ALBEDO = col;
	METALLIC = 0.45;
	ROUGHNESS = rough;
	EMISSION = em;
}
