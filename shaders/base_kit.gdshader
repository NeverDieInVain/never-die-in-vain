shader_type spatial;
render_mode cull_back, specular_disabled;

// The military base kit (scripts/base_kit.gd; tools/blender/base_kit.py -> assets/base/base_kit.glb): every base
// building and prop in ONE material, so a whole base merges into a draw or two. The GPT-painted surfaces are the
// layers of one Texture2DArray (tools/blender/base_kit_tex.py: concrete, corrugated steel, olive paint, prefab
// panels... 512 px), with their normal maps (rgb) and roughness (a) in a second (256 px); the facade parts, the
// stencils (alpha: cut out) and the lamp palette are a third, 1024 px (tools/blender/base_kit_layers.py).
//   UV    the surface's own tiling (metres / the layer's tile size, set in Blender; atlas cells for the trims)
//   UV2   x: the layer (0.. the surfaces, 20.. the atlases), y: emission (lit windows, lamps, beacons; else 0)
//   COLOR the baked shade: ambient occlusion, grime at the foot of walls, per-part tint (linear, multiplied)
// The light is the props' painted light (props_pl.gdshaderinc): a softened terminator, the sunlit side warm, the
// shade cool, so the kit sits with the rest of the scenery.
// No tangents: the normal map's frame comes from the screen-space derivatives (the meshes are merged by
// transform at load, a few hundred thousand vertices, and nothing has to carry tangents through that).

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray atlas_arr : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;  // a soft tone wash so a tile doesn't repeat visibly
uniform sampler2D big_wall : filter_linear_mipmap_anisotropic, repeat_enable;  // layer 19: Hangar Four's outside, GPT's whole wall (gain / 2)
uniform vec2 big_wall_tiles = vec2(0.04444, 0.06667);  // UV (4 m a tile) to the painting's 90 x 60 m
uniform float macro_scale = 0.011;
uniform float macro_k = 0.14;
uniform float normal_k = 0.9;
uniform float emit_k = 2.2;
uniform float metal = 0.05;

varying flat float layer;
varying float emit;
varying vec3 wpos;

void vertex() {
	layer = floor(UV2.x + 0.5);
	emit = UV2.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 gx = dFdx(UV);  // (explicit gradients: the array sampled is picked per face)
	vec2 gy = dFdy(UV);
	vec4 a4;
	vec4 nr;
	vec3 big = vec3(1.0);
	if (layer > 16.5 && layer < 19.5) {  // (corr_wall's tile and normals under the painting; 18: at half its size; 17: on corr_roof)
		vec2 bt = big_wall_tiles * (layer > 17.5 && layer < 18.5 ? 2.0 : 1.0);
		float base = layer < 17.5 ? 2.0 : 1.0;
		big = 2.0 * textureGrad(big_wall, UV * bt, gx * bt, gy * bt).rgb;
		a4 = textureGrad(albedo_arr, vec3(UV, base), gx, gy);
		nr = textureGrad(normal_arr, vec3(UV, base), gx, gy);
	} else if (layer > 19.5) {
		a4 = textureGrad(atlas_arr, vec3(UV, layer - 20.0), gx, gy);
		nr = vec4(0.5, 0.5, 1.0, layer > 21.5 ? 0.3 : 0.6);
		if (layer < 21.5 && layer > 20.5 && a4.a < 0.5) {
			discard;  // (the stencils: digits, the firefly, signs: cut out of their quads)
		}
	} else {
		a4 = textureGrad(albedo_arr, vec3(UV, layer), gx, gy);
		nr = textureGrad(normal_arr, vec3(UV, layer), gx, gy);
	}
	vec3 a = a4.rgb * big;
	vec2 q = wpos.xz + wpos.yy * vec2(0.6, -0.3);
	float m = texture(macro_tex, q * macro_scale).r * 0.65 + texture(macro_tex, q.yx * macro_scale * 3.1 + vec2(0.37, 0.11)).g * 0.35;
	vec3 col = a * COLOR.rgb * (1.0 + macro_k * (m * 2.0 - 1.0) * (1.0 - emit));
	ALBEDO = col;
	// The normal map in the cotangent frame from the derivatives (view space).
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 du1 = dFdx(UV);
	vec2 du2 = dFdy(UV);
	vec3 n0 = normalize(NORMAL);
	vec3 p2 = cross(dp2, n0);
	vec3 p1 = cross(n0, dp1);
	vec3 t = p2 * du1.x + p1 * du2.x;
	vec3 b = p2 * du1.y + p1 * du2.y;
	float im = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	vec3 nm = nr.rgb * 2.0 - 1.0;
	nm.xy *= normal_k;
	NORMAL = normalize(t * im * nm.x - b * im * nm.y + n0 * nm.z);
	ROUGHNESS = nr.a;
	METALLIC = metal;
	EMISSION = a * emit * emit_k;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.2, 0.7, ndl);
	float soft = mix(max(ndl, 0.0), lit * 0.82, 0.45);
	vec3 warm = vec3(1.08, 1.0, 0.84);
	vec3 cool = vec3(0.55, 0.72, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (1.0 / PI) * (warm * soft + cool * 0.24 * (1.0 - lit));
}
