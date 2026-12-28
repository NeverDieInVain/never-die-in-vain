shader_type spatial;
render_mode cull_disabled;
// The Blender Type-87 and its pylon 87-P (WeaponMeshes.textured_glb): the baked albedo on painted metal, as
// their StandardMaterial3D was, and the 36 mm barrel heating up under sustained fire (the Developer 2026-11-01:
// "a gunbarrel heating up view both external and cockpit view when firing machine gun for a long time").
// barrel_heat (per instance, 0-1: MechModel.gun_heat; the cockpit's guns show the player's machine's): the
// heat runs back from the muzzle as it builds, a straw / bronze / blue temper tint first, then a dull red
// glow, orange at the hottest. In the gun's own mesh frame (the glb's units, either hand's mirror image):
// the lower barrel from BARREL_Z.x (the muzzle) back to BARREL_Z.y (the receiver's face), round the bore
// line at BORE_Y; the 120 mm above it sits outside BORE_R and stays cold.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);  // MechModel.wreck(): darkened
uniform float metallic_k = 0.12;  // (painted metal: a strong sheen washed the navy out to grey)
uniform float roughness_k = 0.78;
uniform float specular_k = 0.35;
instance uniform float barrel_heat = 0.0;

// (per gun, the Type-87's by default: the AMWS-21's set in WeaponMeshes.amws())
uniform vec2 BARREL_Z = vec2(-4.91, -2.15);
uniform float BORE_Y = 1.05;
uniform float BORE_R = 0.34;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;  // (the AMWS-21's: off on the Type-87s)
uniform bool use_normal = false;
uniform sampler2D rm_tex : hint_default_white, filter_linear_mipmap_anisotropic;  // (R roughness, G metal: the AMWS-21's)
uniform bool use_rm = false;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * tint;
	float rough = roughness_k;
	float metal = metallic_k;
	if (use_rm) {
		vec2 rm = texture(rm_tex, UV).rg;
		rough = rm.r;
		metal = rm.g;
	}
	vec3 em = vec3(0.0);
	if (barrel_heat > 0.002) {
		float along = clamp((lp.z - BARREL_Z.y) / (BARREL_Z.x - BARREL_Z.y), 0.0, 1.0);  // 0 the receiver .. 1 the muzzle
		float ring = 1.0 - smoothstep(BORE_R - 0.05, BORE_R, length(vec2(lp.x, lp.y - BORE_Y)));
		float tmp = barrel_heat * (0.3 + 0.7 * along) * ring * smoothstep(0.0, 0.1, along);
		// Temper colours as the steel heats: straw, bronze-purple, then blue (a tint over the paint, not a repaint).
		vec3 tc = mix(vec3(0.62, 0.50, 0.28), vec3(0.38, 0.24, 0.36), smoothstep(0.32, 0.42, tmp));
		tc = mix(tc, vec3(0.20, 0.25, 0.40), smoothstep(0.42, 0.52, tmp));
		col = mix(col, tc * (0.55 + 0.45 * dot(col, vec3(0.33))) * tint, smoothstep(0.22, 0.34, tmp) * 0.55);
		rough = mix(rough, 0.9, smoothstep(0.3, 0.6, tmp));  // (the paint burnt matt)
		// The glow: a dull red past ~0.55, orange at the muzzle when it's hottest.
		float g = smoothstep(0.55, 1.0, tmp);
		vec3 gc = mix(vec3(0.55, 0.04, 0.0), vec3(1.0, 0.42, 0.06), smoothstep(0.8, 1.0, tmp));
		em = gc * g * g * 3.0 * tint;
	}
	ALBEDO = col;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = specular_k;
	EMISSION = em;
}
