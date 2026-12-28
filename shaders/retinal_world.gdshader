shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// THE LORE COCKPIT'S RETINAL PROJECTION (scripts/cockpit_lore.gd): the world, straight into the eye. A big quad
// on the pilot camera near its far plane, behind the (faded) cockpit: each pixel looks the main head sensor's picture up along its own
// line of sight from the eye, so the outside is seen as if there were no cockpit at all.

uniform sampler2D feed : source_color, filter_linear, repeat_disable;
uniform mat3 main_inv = mat3(1.0); // cockpit space -> the main sensor's own space
uniform float tan_h = 1.0;
uniform float tan_v = 0.6;
uniform float brightness = 1.0;
uniform float flash = 0.0;
// THE PROJECTION COMING UP / GOING AWAY (Cockpit._feeds_retinal; the Developer 2026-12-15: "a better fade in / fade out for the
// retinal heads up display ... something sci fi"). reveal 0: nothing; 1: the whole picture. Coming up, the picture opens up and
// down from the eye-line, fine scan lines settling out of it; going away it closes back to the line. The light on its edges is
// shaders/retinal_edge (drawn over the cockpit; the same numbers). At 1 none of this is in the picture.
uniform float reveal = 1.0;
// THE PICTURE BREAKING DOWN (CockpitDeath, the cockpit's deaths in the LORE layouts: what the screens' rupture is to the CLASSIC
// cockpit). damage 0..1: bands of it torn sideways, the whole of it rolling in jumps, its colours split apart, blocks of it stuck
// dark or bright. dead 0..1: it dies away to nothing (the real cockpit is shown again behind it: Cockpit.retinal_quiet).
// static_amount 0..1 (Cockpit.static_amount, what the CLASSIC screens show as snow: a hit, the feeds failing as the hatch is
// worked on): snow over the picture, and some of the tearing with it.
uniform float damage = 0.0;
uniform float static_amount = 0.0;
uniform float dead = 0.0;
uniform float rup_seed = 0.0;
// A HIT'S INTERFERENCE (Cockpit.hit_ripple; the Developer 2026-12-17: "a ripple visual effect ... when taking damage etc, nothing drastic",
// then, of a watery one: "more like an electrical / static / signal loss type ripple"): the signal breaking up in a front that runs
// out over the picture from the side that was hit. Each scan line has its own reach, so it's ragged; in it the lines are torn
// sideways, the colours split, snow and a few dead lines, a crackle of light along its edge, and the picture is clean again behind
// it: a blink of "this is a projection in your eye, not your own sight" ("a brief reminder / read that you are viewing through a
// retinal HUD, not your eyeballs"). ripple_k 0: none, and nothing of it worked out.
uniform float ripple_k = 0.0; // 0..1, easing out as it spreads (the cockpit's side does it)
uniform float ripple_at = 0.0; // radians the front has come from the hit
uniform vec3 ripple_dir = vec3(0.0, 0.0, -1.0); // where it was hit, from the eye, cockpit space

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

uniform vec2 vr_tan = vec2(0.0); // VR (VrRig): the half angles' tangents the effects are laid out over, the same place for both eyes; 0: the screen's own

void fragment() {
	vec4 vw = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0); // (each pixel's own line of sight)
	vec3 look = vw.xyz / vw.w - EYE_OFFSET; // (from this eye: in a headset the near plane is given from between the two, EYE_OFFSET 0 on a monitor)
	vec3 ray = mat3(INV_VIEW_MATRIX) * normalize(look); // (the line of sight, cockpit space)
	vec2 suv = vr_tan.x > 0.0 ? 0.5 + vec2(0.5, -0.5) * look.xy / (-look.z * vr_tan) : SCREEN_UV;
	float hit = 0.0; // how broken up the signal is here, 0..1
	float arc = 0.0; // the crackle on the front's edge
	float line = floor(suv.y * 120.0);
	float beat = floor(TIME * 22.0) + rup_seed;
	if (ripple_k > 0.001) {
		float reach = hash21(vec2(line, beat)) * 0.10 + hash21(vec2(floor(line / 7.0), beat + 3.0)) * 0.16; // (single lines, and bunches of them)
		float d = acos(clamp(dot(ray, ripple_dir), -1.0, 1.0)) - ripple_at - reach + 0.13;
		hit = (d > 0.0 ? exp(-d * d * 900.0) : exp(d * 9.0)) * ripple_k; // (a sharp front, a short tail behind it: a band going by, not a fog over the aim)
		arc = exp(-d * d * 5000.0) * step(0.45, hash21(vec2(line, beat + 11.0))) * ripple_k;
	}
	vec3 q = main_inv * ray;
	vec2 uv = vec2(q.x / -q.z / tan_h, q.y / -q.z / tan_v) * 0.5 + 0.5;
	uv.y = 1.0 - uv.y;
	if (hit > 0.004) {
		uv.x += (hash21(vec2(floor(line / 3.0), beat + 5.0)) - 0.5) * 0.075 * hit * step(0.4, hash21(vec2(floor(line / 3.0), beat + 8.0)));
	}
	vec3 c;
	float dmg = max(damage, static_amount * 0.7);
	if (dmg > 0.001) {
		float tick = floor(TIME * 14.0) + rup_seed;
		float band = floor(suv.y * 26.0 + hash21(vec2(tick, 3.0)) * 26.0);
		float torn = step(1.0 - 0.55 * dmg, hash21(vec2(band, tick)));
		uv.x += (hash21(vec2(band * 1.7, tick + 9.0)) - 0.5) * 0.22 * dmg * torn;
		uv.y = fract(uv.y + step(0.86, hash21(vec2(floor(TIME * 6.0) + rup_seed, 5.0))) * dmg * (0.08 + 0.3 * hash21(vec2(tick, 7.0))));
		float split = 0.012 * dmg * (0.4 + torn);
		vec2 cu = clamp(uv, vec2(0.001), vec2(0.999));
		c = q.z < 0.0 ? vec3(texture(feed, clamp(uv + vec2(split, 0.0), vec2(0.001), vec2(0.999))).r, texture(feed, cu).g, texture(feed, clamp(uv - vec2(split, 0.0), vec2(0.001), vec2(0.999))).b) : vec3(0.0);
		vec2 blk = floor(suv * vec2(40.0, 22.0));
		float stuck = hash21(blk + floor(TIME * 3.0) * 0.37 + rup_seed);
		if (stuck < 0.12 * dmg) {
			c = stuck < 0.02 * dmg ? vec3(0.75, 0.85, 0.9) : c * 0.08;
		}
		c *= 1.0 - 0.35 * dmg * hash21(vec2(suv.y * 400.0, tick)); // (a hash of noisy lines over it)
	} else if (hit > 0.004) {
		vec2 sp = vec2(0.007 * hit, 0.0);
		c = q.z < 0.0 ? vec3(texture(feed, clamp(uv + sp, vec2(0.001), vec2(0.999))).r, texture(feed, clamp(uv, vec2(0.001), vec2(0.999))).g, texture(feed, clamp(uv - sp, vec2(0.001), vec2(0.999))).b) : vec3(0.0);
	} else {
		c = q.z < 0.0 ? texture(feed, clamp(uv, vec2(0.001), vec2(0.999))).rgb : vec3(0.0);
	}
	if (hit > 0.004) {
		float grain = hash21(floor(suv * vec2(640.0, 360.0)) + fract(TIME * 13.7) * 97.0);
		c = mix(c, vec3(grain) * vec3(0.75, 0.9, 1.0), hit * 0.24);
		c *= 1.0 - 0.75 * hit * step(0.86, hash21(vec2(line, beat + 17.0))); // (dead lines)
		c += vec3(0.45, 0.85, 1.0) * arc * 0.55; // (shaders/retinal_edge's colour)
	}
	if (static_amount > 0.001) {
		float snow = hash21(floor(suv * vec2(480.0, 270.0)) + fract(TIME * 13.7) * 97.0);
		c = mix(c, vec3(snow) * 0.8, clamp(static_amount, 0.0, 1.0) * 0.8);
	}
	c *= 1.0 - dead;
	if (reveal < 0.999) {
		vec2 p = suv * 2.0 - 1.0;
		float w = smoothstep(0.0, 0.28, reveal) * 1.05; // the line's half length
		float h = mix(0.003, 1.12, pow(smoothstep(0.16, 1.0, reveal), 1.7)); // the opening's half height
		float across = 1.0 - smoothstep(w - 0.04, w, abs(p.x));
		float open = across * (1.0 - smoothstep(h - 0.012, h, abs(p.y)));
		float settle = 1.0 - smoothstep(0.45, 1.0, reveal);
		float lines = 1.0 - settle * 0.3 * (0.5 + 0.5 * sin(FRAGCOORD.y * 2.1));
		c *= open * lines * (1.0 + settle * 0.25);
	}
	ALBEDO = c * brightness + vec3(flash);
}
