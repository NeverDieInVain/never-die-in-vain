shader_type spatial;
// SKY STYLE PAINTERLY: the mountains (scripts/sky_style.gd _make_ring). Three ranges round
// the camera, beyond the drawn ground (the near one forested and darkest, the far one tall, peaked and
// pale), blue with aerial perspective, mist lying at their feet, each face lit or in shade by where it
// turns against the sun (the profile's slope, baked per vertex: COLOR.r), stepped like an anime film
// background, the step wavering down the faces like spurs and gullies. The ring stays centred on the
// camera (no parallax: they're 13-21 km off), so it can't pop. Unshaded, no fog of its own (it is the
// haze), no shadows, one draw.
//   VERTEX.xz: the direction times the range's share of the radius; VERTEX.y: height as a share of the
//   radius (< 0: the skirt down out of sight); UV.x the range (0 near .. 2 far, 3 the apron);
//   UV.y 0 at the foot .. 1 at the crest; COLOR.r the smoothed profile's slope (0.5: flat).
render_mode unshaded, fog_disabled, cull_disabled, skip_vertex_transform, depth_draw_opaque;

#include "res://shaders/style.gdshaderinc"

global uniform vec4 zone_barren;  // (THE HIVE: hive_ground.gdshaderinc)
uniform float radius = 20000.0;
uniform float base_y = 0.0;
uniform vec3 haze_col : source_color = vec3(0.64, 0.67, 0.7);
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark; 0 by day)
uniform float haze_k = 1.0;  // the weather's extra haze (fog, rain)
uniform float fog_density = 0.00007;  // (the environment's: the ranges are at least as hazy as the ground that far off)
uniform float contrast = 1.0;
uniform float mist_k = 1.0;
uniform vec3 sky_h : source_color = vec3(0.78, 0.84, 0.92);  // the horizon sky (the mist takes its tint)
uniform float range_dark = 1.0;  // overcast: the ranges a little darker  // (the valley mist at their feet)  // the sun's light and shade (overcast: less)
// The ranges, lit and in shade: near (forested), mid, far.
uniform vec3 near_lit : source_color = vec3(0.42, 0.56, 0.6);
uniform vec3 near_sh : source_color = vec3(0.2, 0.3, 0.5);
uniform vec3 mid_lit : source_color = vec3(0.55, 0.66, 0.8);
uniform vec3 mid_sh : source_color = vec3(0.33, 0.43, 0.68);
uniform vec3 far_lit : source_color = vec3(0.74, 0.8, 0.92);
uniform vec3 far_sh : source_color = vec3(0.54, 0.62, 0.84);

varying float v_layer;
varying float v_up;
varying float v_ndl;
varying float v_az;
varying vec2 v_dir;  // (the direction: the angle is taken per pixel, so no triangle spans its wrap)
varying float v_hm;  // metres above the ranges' base
varying float v_crest;  // this column's crest height over the tallest (0..1): saddles low
uniform sampler2DArray swatch : filter_linear_mipmap_anisotropic, repeat_enable;  // (the ground's painted tiles: terrain_view.gd)

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 d = normalize(VERTEX.xz + vec2(1.0e-6, 0.0));
	vec3 rp = vec3(cam.x + VERTEX.x * radius, base_y + VERTEX.y * radius, cam.z + VERTEX.z * radius);
	if (VERTEX.y < 0.0) {
		rp.y = base_y - 4000.0;
	}
	VERTEX = (VIEW_MATRIX * vec4(rp, 1.0)).xyz;
	// A backdrop: drawn at the far end of the depth range (the ranges in order, near over far), so
	// every real hill in the map stands in front of it, however far off (the ring is centred on the
	// camera: in some directions it would otherwise stand inside the map, a wall before the hills).
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = POSITION.w * (0.00006 - 0.00001 * min(UV.x, 3.0));
	// (THE HIVE, zone_barren: the backdrop pushed back to the far plane's depth (x 0.002: x 0.2 still hid the monument's
	// top from 12 km on), so the 940 m monument stands in front of it from the map's edges and corners, 15-22 km off: at
	// the usual depth everything past ~8 km of the camera is behind the ranges)
	if (zone_barren.x > 0.5) POSITION.z *= 0.002;
	v_layer = UV.x;
	v_crest = clamp(COLOR.g, 0.0, 1.0);
	v_up = UV.y;
	v_az = atan(d.x, -d.y);
	v_dir = d;
	v_hm = max(UV.y > 0.5 ? rp.y - base_y : 0.0, 0.0);
	// The face: turned toward the camera (the side we see), tipped up, and along the ring by the slope.
	float sl = (COLOR.r - 0.5) * 2.0;
	vec2 tg = vec2(-d.y, d.x);
	vec3 n = normalize(vec3(0.0, 0.45, 0.0) + vec3(-d.x, 0.0, -d.y) * 0.6 - vec3(tg.x, 0.0, tg.y) * sl * 1.4);
	v_ndl = dot(n, normalize(sun_dir));
}

void fragment() {
	float up = clamp(v_up, 0.0, 1.0);
	float az = atan(v_dir.x, -v_dir.y);
	float far = clamp(v_layer / 2.0, 0.0, 1.0);
	// The light: the face's, wavering down it (spurs, gullies): a soft wrap.
	// (broad wavering only: the fine noise along the ring read as vertical streaks, a curtain)
	float wv = style_vnoise(vec2((az + 3.1416) * (5.0 + 3.0 * far), up * 4.5 + v_layer * 7.0)) - 0.5;  // (broad strata, not streaks)
	float s = clamp(v_ndl, -1.0, 1.0) + wv * 0.45 * (1.15 - up);
	float cel = smoothstep(-0.3, 0.55, s);  // (soft: the painterly definition, not cel-shaded)
	cel = mix(0.5, cel, contrast);
	vec3 lit_c = far < 0.5 ? mix(near_lit, mid_lit, far * 2.0) : mix(mid_lit, far_lit, far * 2.0 - 1.0);
	vec3 sh_c = far < 0.5 ? mix(near_sh, mid_sh, far * 2.0) : mix(mid_sh, far_sh, far * 2.0 - 1.0);
	vec3 col = mix(sh_c * (1.0 - wx_ground.z), lit_c * light_tint * (1.0 - 0.9 * wx_ground.z), cel);
	col *= 0.94 + 0.1 * up;  // (sky-lit toward the crest)
	// Depth hierarchy (GPT round 2): the near range darker with one or two broad facets per massif,
	// each further range flatter and nearer the horizon colour (no stacked paper cut-outs).
	float facet = style_vnoise(vec2((az + 3.1416) * 1.6 + v_layer * 3.0, 0.0));
	col *= mix(mix(0.8, 1.03, smoothstep(0.3, 0.7, facet + (cel - 0.5) * 0.6)), 1.0, far) * mix(range_dark, 1.0, far * 0.5);
	// Painted texture: the forest canopy on the lower slopes, rock and scrub toward the crests (the
	// ground's own tiles, seen side on, a few hundred metres to the tile); fainter on the far ranges.
	float rr = radius * mix(0.72, 1.0, far);
	float ts = mix(700.0, 1300.0, far);
	ts = 6.2832 * rr / max(round(6.2832 * rr / ts), 1.0);  // (a whole number of tiles round the ring: no seam)
	vec2 tuv = vec2(az * rr, -v_hm) / ts;
	// (the angle's derivatives taken across its wrap: no mip seam where it jumps)
	float dax = dFdx(az);
	float day = dFdy(az);
	dax -= 6.2832 * round(dax / 6.2832);
	day -= 6.2832 * round(day / 6.2832);
	vec2 gx = vec2(dax * rr, -dFdx(v_hm)) / ts;
	vec2 gy = vec2(day * rr, -dFdy(v_hm)) / ts;
	vec3 can = textureGrad(swatch, vec3(tuv, 5.0), gx, gy).rgb;
	vec3 rok = textureGrad(swatch, vec3(tuv * 1.3 + 0.4, 6.0), gx * 1.3, gy * 1.3).rgb;
	float rocky = smoothstep(0.55, 0.95, up + 0.25 * wv);
	vec3 tx = mix(can / vec3(0.2, 0.3, 0.19), rok / vec3(0.48, 0.47, 0.41), rocky);  // (each over its average)
	// (in broad masses: forest in the folds, scrub and rock on the lit ridges, by a slow noise)
	float mat = style_vnoise(vec2((az + 3.1416) * 3.0, v_hm / 140.0 + v_layer * 5.0));
	rocky = clamp(rocky + smoothstep(0.55, 0.75, mat) * smoothstep(0.0, 0.4, s) * 0.6, 0.0, 1.0);
	tx = mix(can / vec3(0.2, 0.3, 0.19), rok / vec3(0.48, 0.47, 0.41), rocky);
	float kd = 0.0;  // (no texture on the backdrop: it streaked up the faces; 2-3 flat painted values, GPT)
	col *= mix(vec3(1.0), clamp(tx, vec3(0.3), vec3(2.0)), kd);
	// Mist lying at their feet, and the haze: the far ranges hazier, at least as hazy as the ground.
	float mist = pow(1.0 - up, 3.2) * mix(0.35, 0.5, far) * mist_k;
	float dist = radius * mix(0.72, 1.0, far);
	float hz = max(mix(0.04, 0.2, far), 0.4 * (1.0 - exp(-fog_density * dist)));
	hz = 1.0 - (1.0 - clamp(hz, 0.0, 1.0)) / haze_k;
	vec3 mist_c = mix(haze_col, vec3(0.8, 0.84, 0.9) * (1.0 - wx_ground.z), 0.5);
	col = mix(col, mist_c, clamp(mist, 0.0, 1.0));
	col = mix(col, haze_col, hz);
	// Mist belts across the faces (GPT round 2): long overlapping patches, not a level wall: a static
	// macro mask round the ring breaks each belt up, its height and thickness wander slowly, it pools in
	// the saddles (low crests) and lets ridges through; tinted to the sky's horizon; the upper belt subtler.
	float drift_t = TIME * 0.0012;
	float macro = style_vnoise(vec2((az + 3.1416) * 2.2, v_layer * 3.7 + 11.0));
	float h1 = 0.42 + 0.16 * style_vnoise(vec2(az * 1.3 + 4.0, v_layer));
	float w1 = mix(0.06, 0.18, style_vnoise(vec2(az * 2.6 + drift_t * 5.0, v_layer + 2.0)));
	float b1 = smoothstep(w1, 0.0, abs(up - h1));
	float h2 = 0.74 + 0.1 * style_vnoise(vec2(az * 1.9 - 3.0, v_layer * 2.0));
	float b2 = smoothstep(0.08, 0.0, abs(up - h2)) * 0.45;
	float patches = smoothstep(0.4, 0.7, macro) * smoothstep(0.3, 0.62, style_vnoise(vec2((az + 3.1416) * 7.0 + drift_t * 9.0, v_layer * 2.0 + 7.0)));
	float saddle = 1.0 - smoothstep(0.5, 0.95, v_crest);  // (more where the crest dips)
	float belt = clamp((b1 + b2) * patches * mix(0.55, 1.0, saddle) * mix(0.5, 0.8, far) * mist_k, 0.0, 0.75);
	col = mix(col, mix(haze_col, sky_h * light_tint, 0.5), belt);
	if (v_layer > 2.5) col = mix(haze_col, near_sh * light_tint, 0.3);  // the apron: far land in the haze
	ALBEDO = clamp(col, vec3(0.0), vec3(1.5));
}
