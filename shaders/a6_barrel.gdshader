shader_type spatial;
// The A-6 Intruder's gun barrels (tools/blender/a6_wadatsumi.py: class "barrel"; scripts/a6_livery.gd): their own
// gunmetal (a seamless tile wrapped round each barrel, UV: round it / along it) and the steel heating under
// sustained fire (the Developer 2026-11-04: "wire in the red hot gun effect from lots of firing"), as the Type-87's
// (shaders/t87_heat.gdshader): a straw / bronze / blue temper tint first, then a dull red glow, orange at the hottest,
// running back from the muzzle as it builds. UV2.x the heat line (0 the breech .. 1 the muzzle), UV2.y which guns
// (0 the shoulder pods' 57 mm, 1 the wrists' 36 mm); heat_pods / heat_wrists per instance (Allies: Unit.walk_heat).

uniform sampler2D steel_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);  // (a wreck: darkened)
instance uniform float heat_pods : instance_index(0) = 0.0;
instance uniform float heat_wrists : instance_index(1) = 0.0;
instance uniform float damage : instance_index(2) = 0.0;  // (its wear: the steel sooted, Allies._walker_wear)

void fragment() {
	vec3 col = texture(steel_tex, UV).rgb * 1.7 * tint;  // (the tile is dark: 30-40%; lifted so the steel reads as steel, not a hole)
	float rough = 0.48;
	float metal = 0.45;
	vec3 em = vec3(0.0);
	float heat = UV2.y > 0.5 ? heat_wrists : heat_pods;
	if (heat > 0.002) {
		float along = UV2.x;
		float tmp = heat * (0.3 + 0.7 * along) * smoothstep(0.0, 0.15, along);
		vec3 tc = mix(vec3(0.62, 0.50, 0.28), vec3(0.38, 0.24, 0.36), smoothstep(0.32, 0.42, tmp));
		tc = mix(tc, vec3(0.20, 0.25, 0.40), smoothstep(0.42, 0.52, tmp));
		col = mix(col, tc * (0.45 + 0.55 * dot(col, vec3(0.33))) * tint, smoothstep(0.22, 0.34, tmp) * 0.6);
		rough = mix(rough, 0.85, smoothstep(0.3, 0.6, tmp));
		float g = smoothstep(0.55, 1.0, tmp);
		vec3 gc = mix(vec3(0.55, 0.04, 0.0), vec3(1.0, 0.42, 0.06), smoothstep(0.8, 1.0, tmp));
		em = gc * g * g * 3.0 * tint;
	}
	col *= 1.0 - damage * 0.45 * (0.5 + 0.5 * sin(UV.x * 19.0 + UV.y * 7.0));
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = em;
}
