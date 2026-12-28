// THE SEAWALL's BOX HANGAR: every built surface but the floor (scripts/seawall_hangar.gd). A tile laid flat on each face in
// metres (tri_uv), broken up by a second, larger, turned layer of itself and by stains (runs down from the top of a wall,
// dirt along its foot), lit by the hall's own worked-out light (hall_light: no lamps). `glow`: a light fitting. `heat`:
// a blast deflector's face after a launch (per instance).
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://shaders/seawall_hangar.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 12.0;
uniform sampler2D tex2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // (a second sheet in patches: hg_patch)
uniform float tile2_m = 14.0;
uniform float patch_k = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float macro = 0.5;
uniform float grime = 0.5;
uniform float lit_k = 1.0;  // 1: the hall's light where it stands; 0: `flat_l` everywhere (a part that moves)
uniform float flat_l = 0.55;
uniform float glow = 0.0;
uniform float dado = 0.0;  // 1: a wall: the dark painted band along its foot, its yellow line
uniform float alarm = 0.0;
uniform float flash = 0.0;
uniform int tiling = 2;  // 2: hex tiling; 1: the earlier blend (--hangar-tiling=1)
uniform float jumble = 0.0;  // 1: its tiles turned over and shaded at random (hg_tile)
uniform float haze_k = 1.0;  // the hall's haze over it (0: a part in its own frame)  // 1: a lamp that blinks (the signal through the alarm)
instance uniform float heat = 0.0;

varying vec3 lp;
varying vec3 ln;
varying flat vec3 cam_l;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	cam_l = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(ln);
	vec2 uv = tri_uv(lp, n);
	vec3 c = jumble > 0.5 ? (tiling >= 2 ? hg_norep(tex, uv / tile_m) : hg_iq(tex, uv / tile_m)) : texture(tex, uv / tile_m).rgb;
	if (patch_k > 0.0) {
		c = hg_patch(c, tex2, uv, tile2_m, patch_k, ln.x * 3.1 + ln.z * 5.7);
		// (each bay between the piers its own pour: a shade lighter or darker, a touch warmer or cooler)
		if (abs(n.y) < 0.5) {
			float bay = hg_hash(vec2(floor((lp.z - 24.0) / 30.0), sign(lp.x) + 2.0 * sign(lp.z - 199.0)));
			c *= mix(vec3(1.0), vec3(0.88 + 0.2 * bay, 0.89 + 0.18 * bay, 0.9 + 0.16 * fract(bay * 7.1)), patch_k);
		}
	}
	if (macro > 0.0) {
		float m = dot(texture(tex, uv.yx / (tile_m * 4.37) + vec2(0.31, 0.67)).rgb, vec3(0.333));
		float avg = dot(textureLod(tex, vec2(0.5), 10.0).rgb, vec3(0.333));
		c *= mix(1.0, clamp(0.55 + 0.45 * m / max(avg, 0.05), 0.6, 1.3), macro);
		c *= mix(1.0, 0.8 + 0.4 * hg_fbm(uv / 23.0), macro);
	}
	if (grime > 0.0 && abs(n.y) < 0.5) {
		// (runs down from the top, in streaks; dirt and scuffs along the foot)
		float run = smoothstep(0.42, 0.85, hg_noise(vec2(uv.x / 1.6, 3.7))) * hg_noise(vec2(uv.x / 0.35, lp.y / 9.0));
		float top = smoothstep(HG_H - 16.0, HG_H, lp.y);
		float foot = smoothstep(2.6, 0.0, lp.y) * (0.5 + 0.5 * hg_noise(uv / 2.3));
		c *= 1.0 - grime * (0.5 * run * top + 0.45 * foot);
	}
	if (dado > 0.5 && abs(n.y) < 0.5) {
		float worn = 0.75 + 0.25 * hg_noise(uv / 1.1);
		c = mix(c, c * vec3(0.3, 0.36, 0.42), smoothstep(4.6, 4.5, lp.y) * worn);
		c = mix(c, vec3(0.42, 0.31, 0.05), smoothstep(0.22, 0.17, abs(lp.y - 4.85)) * step(0.42, hg_noise(uv / 0.9) + 0.15 * hg_noise(uv / 7.0)));
	}
	c *= tint * COLOR.rgb;
	// (a part that moves: lit flat, shaded only by which way each face looks in its own frame, so its ribs and edges read)
	vec3 l = mix(vec3(flat_l * (0.8 + 0.22 * n.y + 0.16 * abs(n.x) - 0.1 * abs(n.z))), hall_light(lp, n, alarm, TIME), lit_k);
	vec3 outc = c * l;
	if (glow > 0.0) {
		// (a lamp's glass: brightest where it faces the eye, softer to its rim, so a round lens or diffuser reads round; out
		// or dim lamps (their vertex colour) glow less; a faint hot core)
		float fc = max(dot(n, normalize(cam_l - lp)), 0.0);
		float lk = max(max(COLOR.r, COLOR.g), COLOR.b);
		float shape = 0.4 + 0.5 * fc + 0.4 * pow(fc, 8.0);
		float fl = mix(1.0, 0.15 + 0.85 * step(0.45, fract(TIME * 1.4)), flash);
		outc += tint * glow * lk * shape * fl;
		outc += vec3(1.0, 0.86, 0.62) * max(glow - 1.0, 0.0) * 0.4 * pow(fc, 3.0) * lk * fl;  // (a hot core in a bright lamp)
	}
	if (heat > 0.001) {
		float hn = hg_fbm(uv / 2.1 + vec2(0.0, TIME * 0.6));
		outc += vec3(1.0, 0.36, 0.08) * heat * (0.25 + 0.75 * hn) * max(n.y, 0.0);
	}
	if (haze_k > 0.0) {
		outc = hall_haze(outc, cam_l, lp);
	}
	ALBEDO = outc;
}
