shader_type spatial;
// THE CITY PLANNER's lots' concrete (scripts/city_build.gd, yard key "": a works' yards, storage and lorry parks, any lot round a building;
// the Developer 2026-11-21, Shiomi rebuilt: "the industrial yards are plain flat grey"): poured concrete in 6 m bays with their joints,
// the bays each a shade of their own (poured on different days), patched bays, oil and rust stains, tyre-darkened tracks, a faded
// painted line now and then; GPT's painted concrete tile under it all, broken up by the ground's brush masses.
render_mode cull_disabled;

uniform sampler2D conc_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(0.86, 0.84, 0.8);

varying vec3 v_wp;

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), f.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_wp.xz;
	float fw = fwidth(p.x) + fwidth(p.y);
	float far = smoothstep(0.08, 0.35, fw);
	vec3 c = texture(conc_tex, p / 4.0).rgb * tint;
	float B = texture(paint_tex, p / 23.0 + 0.41).a;
	float V = texture(paint_tex, p / 170.0 + 0.71).a;
	c *= (0.88 + 0.18 * B) * (0.92 + 0.12 * V);
	// the bays: 6 m, each poured on its own day, some patched darker or newer
	vec2 bay = floor(p / 6.0);
	float bh = h12(bay + 13.0);
	c *= mix(0.92, 1.05, bh);
	if (h12(bay + 71.0) < 0.07) {
		c = mix(c, c * vec3(0.82, 0.83, 0.86), 0.8);  // (a bay cut out and re-poured: darker, cooler)
	}
	vec2 jf = abs(fract(p / 6.0) - 0.5) * 6.0;
	float joint = 1.0 - smoothstep(0.0, 0.03 + fw, 3.0 - max(jf.x, jf.y));
	c *= 1.0 - 0.22 * joint * (1.0 - far);
	// oil and rust stains, a tyre-dark grime in long soft tracks
	float oil = smoothstep(0.72, 0.86, vn(p / 3.2 + 7.0)) * smoothstep(0.4, 0.7, vn(p / 19.0 + 3.0));
	c *= 1.0 - 0.28 * oil;
	float rust = smoothstep(0.8, 0.9, vn(p / 5.0 + 41.0)) * step(0.7, h12(bay + 5.0));
	c = mix(c, c * vec3(1.05, 0.8, 0.62), rust * 0.6);
	float tyre = smoothstep(0.55, 0.75, vn(vec2(p.x / 40.0, p.y / 3.0) + 11.0)) * 0.5 + smoothstep(0.55, 0.75, vn(vec2(p.x / 3.0, p.y / 40.0) + 23.0)) * 0.5;
	c *= 1.0 - 0.12 * tyre;
	// a faded painted line along some bays' edges (lorry lanes, a storage area's border)
	float ln = (1.0 - smoothstep(0.08, 0.08 + fw, abs(jf.y - 2.6))) * step(0.82, h12(vec2(bay.y, 3.0))) * smoothstep(0.3, 0.6, vn(p / 2.0));
	c = mix(c, vec3(0.78, 0.7, 0.36), ln * 0.45 * (1.0 - far));
	ALBEDO = c * 0.8;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
