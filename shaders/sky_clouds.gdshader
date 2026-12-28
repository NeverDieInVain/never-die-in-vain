shader_type spatial;
// SKY STYLE PAINTERLY: GPT's painted cumulus (assets/sky/painterly_clouds.png, 4 x 2, keyed by
// tools/style/key_clouds.py) as cards on the sky dome (scripts/sky_style.gd _make_clouds). Each card
// faces the camera at its own direction, drifts slowly round with the wind, and is drawn at the far
// end of the depth range (so it sits over the sky and behind every hill, tree and machine). Painted
// lit from the left: a card whose sun lies to its right is mirrored. The weather fades them out
// (overcast: the procedural deck takes over), and tints them with its cloud light. One draw.
//   VERTEX: the card's direction (unit); UV: its corner (0..1); UV2: its half width, half height
//   (radians-ish); COLOR: r the atlas column / 4, g the row / 2, b a seed.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_mix, skip_vertex_transform;

global uniform vec4 zone_barren;  // (THE HIVE: height.gdshaderinc)
uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_disable;
uniform float amount = 1.0;  // the weather's: 1 fair .. 0 overcast
uniform vec3 lit_col : source_color = vec3(1.0);
uniform vec3 away_col : source_color = vec3(1.0);  // (a sunset: the clouds away from the sun)
uniform float sun_side = 0.0;  // how much the light depends on the sun's side (a sunset: 1)
uniform vec3 shade_tint : source_color = vec3(0.86, 0.9, 1.0);
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform float drift = 0.0;  // radians round the sky the deck has drifted (the wind, over time)
uniform vec3 haze_col : source_color = vec3(0.7, 0.76, 0.85);

varying vec2 v_uv;
varying vec2 v_card;  // (the corner 0..1: some paintings run to their atlas cell's edge, so a card's border fades out)
varying float v_fade;
varying float v_low;
varying float v_toward;

void vertex() {
	vec3 d = VERTEX;
	float c = cos(drift);
	float s = sin(drift);
	d = vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
	vec3 rgt = normalize(cross(vec3(0.0, 1.0, 0.0), d));
	vec3 up = normalize(cross(d, rgt));
	vec2 corner = (UV - 0.5) * vec2(2.0, -2.0);
	vec3 wdir = normalize(d + rgt * corner.x * UV2.x + up * corner.y * UV2.y);
	// mirrored when the sun is to the card's right (they're painted lit from the left)
	bool flip = dot(rgt, normalize(sun_dir)) > 0.0;
	vec2 cell = vec2(COLOR.r * 4.0, COLOR.g * 2.0);
	float u = flip ? 1.0 - UV.x : UV.x;
	v_card = UV;
	v_uv = (cell + vec2(clamp(u, 0.004, 0.996), clamp(UV.y, 0.004, 0.996))) / vec2(4.0, 2.0);
	vec3 vdir = (VIEW_MATRIX * vec4(wdir, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(vdir * 1000.0, 1.0);
	POSITION.z = POSITION.w * 0.00002;  // (reversed depth: just in front of the sky, behind the world)
	if (zone_barren.x > 0.5) POSITION.z *= 0.002;  // (THE HIVE: behind the 940 m monument from the map's edge too; at 0.00002 a
	// card on the horizon hid it from ~12 km out, the near plane being 0.08-0.5 m)
	v_low = d.y;
	vec2 hs = normalize(sun_dir.xz + vec2(1.0e-5, 0.0));
	v_toward = dot(normalize(d.xz + vec2(1.0e-5, 0.0)), hs) * 0.5 + 0.5;
	v_fade = amount * smoothstep(-0.005, 0.04, d.y);  // (into the horizon haze)
}

void fragment() {
	vec4 t = texture(clouds, v_uv);
	vec3 lc = mix(lit_col, mix(away_col, lit_col, smoothstep(0.35, 0.95, v_toward)), sun_side);
	vec3 col = t.rgb * mix(shade_tint, vec3(1.0), smoothstep(0.35, 0.85, dot(t.rgb, vec3(0.33)))) * lc;
	col = mix(haze_col, col, smoothstep(0.0, 0.12, v_low));  // (low ones fade into the horizon haze)
	ALBEDO = col;
	vec2 e = min(v_card, 1.0 - v_card);
	ALPHA = t.a * v_fade * smoothstep(0.0, 0.14, e.x) * smoothstep(0.0, 0.14, e.y);
}
