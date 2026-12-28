shader_type spatial;
// THE CITY PLANNER's house drives (scripts/city_build.gd; the Developer 2026-11-19: "texture the driveways"): poured concrete
// (GPT's broom-finished tile, tools/make_suburb_tiles.py) with its brush lines across the drive, a cut joint every JOINT m,
// or tarmac; worn darker where the wheels run, a cast edge down its sides.
// UV2 per vertex: (the drive's long axis, rad; its centre line's offset across that axis, m).
render_mode cull_disabled;

uniform sampler2D conc_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;
uniform float tarmac = 0.0;  // 1: a tarmac drive

const float TILE_M = 2.0;  // m a concrete tile
const float JOINT = 2.4;  // m between its cut joints
const float WHEEL = 0.78;  // m off the centre line: the wheel tracks
const float HALF_W = 1.5;  // m: half the drive's width (CityPlan.DRIVE_W)

varying vec3 v_wp;
varying vec2 v_tag;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tag = UV2;
}

void fragment() {
	vec2 ax = vec2(cos(v_tag.x), sin(v_tag.x));
	vec2 p = v_wp.xz;
	float along = dot(p, ax);
	float across = dot(p, vec2(-ax.y, ax.x)) - v_tag.y;
	float B = texture(paint_tex, p / 9.0 + 0.27).a;
	float wheel = exp(-pow((abs(across) - WHEEL) / 0.22, 2.0));
	vec3 c;
	if (tarmac > 0.5) {
		c = texture(tarmac_tex, p / 6.0).rgb * vec3(0.62, 0.62, 0.64);
		c *= 1.0 - 0.10 * wheel;
		c = mix(c, vec3(0.5, 0.5, 0.5) * 0.62, 0.25 * smoothstep(HALF_W - 0.18, HALF_W - 0.05, abs(across)));  // (its rolled edge)
	} else {
		c = texture(conc_tex, vec2(across, along) / TILE_M).rgb * 1.02;
		float j = abs(fract(along / JOINT) - 0.5) * JOINT;  // (m from the nearest joint... measured from mid-slab)
		float joint = smoothstep(JOINT * 0.5 - 0.035, JOINT * 0.5 - 0.012, j);
		c *= 1.0 - 0.38 * joint;
		c *= 1.0 - 0.13 * wheel * (0.7 + 0.6 * B);
		c *= 1.0 + 0.06 * smoothstep(HALF_W - 0.14, HALF_W - 0.04, abs(across));  // (the cast edge, a touch lighter)
	}
	ALBEDO = c * (0.94 + 0.10 * B);
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
