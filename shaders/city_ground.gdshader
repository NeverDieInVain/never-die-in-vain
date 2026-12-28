shader_type spatial;
// THE CITY PLANNER's yards (scripts/city_build.gd): one swatch of the painterly ground atlas (assets/terrain/painterly_swatches.png,
// nine 512 px squares down it: 0 grass, 7 packed earth, 8 grass with flowers), laid in world space and tiled, broken up by the
// ground's brush masses (paint_tex) so its repeat doesn't read. Its own swatch only: no bleed from the next one down.
render_mode cull_disabled;

uniform sampler2D swatches : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;
uniform float idx = 0.0;  // which swatch
uniform float tile = 8.0;  // m a tile
uniform vec3 tint = vec3(1.0);

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = v_wp.xz / tile;
	vec2 f = fract(q);
	f = mix(vec2(0.004), vec2(0.996), f);  // (a hair in from the edges: the next swatch never bleeds in)
	vec2 uv = vec2(f.x, (idx + f.y) / 9.0);
	vec2 dx = dFdx(q) * vec2(1.0, 1.0 / 9.0);
	vec2 dy = dFdy(q) * vec2(1.0, 1.0 / 9.0);
	vec3 c = textureGrad(swatches, uv, dx, dy).rgb;
	float B = texture(paint_tex, v_wp.xz / 23.0 + 0.41).a;
	float V = texture(paint_tex, v_wp.xz / 170.0 + 0.71).a;
	c *= (0.86 + 0.2 * B) * (0.9 + 0.14 * V);
	ALBEDO = c * tint * 0.85;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
