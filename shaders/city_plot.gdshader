shader_type spatial;
// THE CITY PLANNER's lawns (scripts/city_build.gd; the Developer 2026-11-19: "fix the textures for the suburb, they are a bit
// muddy and unclear what they are meant to be on the ground"): gardens, meadows, a suburb's plots, a shrine's grove. The
// painted lawn tile (tools/make_suburb_tiles.py: GPT's, in the painterly swatches' style) at two crossed scales so no repeat
// shows, faintly mown in bands along its block. (Its field plots went: "you dont have farm ground in a city".)
// UV2 per vertex: (the block's long axis, rad; the block's seed).
render_mode cull_disabled;

uniform sampler2D lawn_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;

const float LAWN_M = 4.0;  // m a lawn tile (and its second, crossed, at LAWN_M * 2.9)

varying vec3 v_wp;
varying vec2 v_tag;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tag = UV2;
}

void fragment() {
	vec2 ax = vec2(cos(v_tag.x), sin(v_tag.x));
	vec2 p = v_wp.xz;
	float across = dot(p, vec2(-ax.y, ax.x));  // (across the block: the mowing bands run along it)
	float B = texture(paint_tex, p / 23.0 + 0.41).a;
	float V = texture(paint_tex, p / 170.0 + 0.71).a;
	vec3 a = texture(lawn_tex, p / LAWN_M).rgb;
	vec3 b = texture(lawn_tex, vec2(p.y, -p.x) / (LAWN_M * 2.9) + 0.37).rgb;
	float band = smoothstep(0.35, 0.65, abs(fract((across + v_tag.y * 3.1) / 10.0) - 0.5) * 2.0);
	vec3 c = mix(a, b, 0.45) * (0.95 + 0.08 * band) * (0.92 + 0.12 * B) * (0.95 + 0.08 * V);
	ALBEDO = c * 0.92;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
