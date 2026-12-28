shader_type spatial;
// The A-6 Intruder's armour and frame (scripts/a6_livery.gd; the Developer 2026-11-07: "proper GPT mech scale textures", "like with the
// a10"): the livery's colour over the baked shading map (detail_tex, UV: ambient occlusion, worn edges), and GPT's tile at the machine's
// own scale over that (surf_tex, tools/a6_surface_tex.py). The model is skinned, so a projection here would slide as its limbs move:
// UV2 holds each plate's own flat projection in metres, laid on in Blender, and rides with it.

uniform vec3 base_color : source_color = vec3(0.5);
uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D surf_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 channel = vec2(1.0, 0.0);  // (which of the tile's: armour, frame)
uniform float tile_m = 8.0;  // metres a repeat
uniform float surf_k = 0.85;  // how strongly (0.85 on a contrast of 0.2: the paint +-17%)
uniform float roughness_k = 0.75;
instance uniform float damage : instance_index(2) = 0.0;  // (0 fresh .. 1 battered: Allies._walker_wear; the Developer 2026-11-07 "damage textures")

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 s = texture(surf_tex, UV2 / tile_m).rgb;
	float t = s.r * channel.x + s.g * channel.y;
	ALBEDO = base_color * texture(detail_tex, UV).rgb * (1.0 + (t - 0.5) * surf_k);
	ROUGHNESS = clamp(roughness_k + (0.5 - t) * 0.3, 0.0, 1.0);  // (the rubbed bright patches a little sleeker)
	METALLIC = 0.0;
	if (damage > 0.01) {
		// (in each plate's own metres, UV2, so it rides with the limbs) scorch: blotches spreading as it's hurt, sooty black inside
		// and the paint chipped back to rust-brown primer round them (so they read on the dark plates too); gouges: broad
		// scrapes down to bright bare steel, from a third of the way on
		float n = vnoise(UV2 * 0.6) * 0.55 + vnoise(UV2 * 1.8) * 0.3 + vnoise(UV2 * 5.0) * 0.15;
		float edge = 0.97 - damage * 0.3;
		float chip = smoothstep(edge - 0.03, edge, n);
		float soot = smoothstep(edge + 0.012, edge + 0.06, n);
		ALBEDO = mix(ALBEDO, vec3(0.24, 0.15, 0.1) * (0.8 + 0.4 * vnoise(UV2 * 6.0)), chip * (1.0 - soot) * 0.85);
		ALBEDO = mix(ALBEDO, vec3(0.025, 0.022, 0.02), soot * 0.92);
		ROUGHNESS = mix(ROUGHNESS, 0.95, chip);
		float g = vnoise(vec2(UV2.x * 0.3, UV2.y * 2.2) + 31.0) * 0.8 + vnoise(UV2 * 2.0 + 3.0) * 0.2;
		float gouge = smoothstep(0.7, 0.76, g) * step(0.6, vnoise(UV2 * 0.4 + 7.0)) * smoothstep(0.3, 0.7, damage);
		ALBEDO = mix(ALBEDO, vec3(0.62, 0.62, 0.6), gouge);
		METALLIC = mix(METALLIC, 0.85, gouge);
		ROUGHNESS = mix(ROUGHNESS, 0.3, gouge);
	}
}
