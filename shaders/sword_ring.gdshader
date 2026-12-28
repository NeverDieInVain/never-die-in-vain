shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

// The sword's reach ring (SwordCqb._ring_tick) as a hologram (the Developer 2026-11-16: "can you make it
// more interesting and holographic"): a band on the ground at the blade's reach and a low glowing curtain
// standing on it. UV.x: round the ring (0..1, from the machine's +x toward +z); UV.y: 0..1 across the band
// (inside to outside), 1..2 up the curtain (its foot to its top).
// The band: two bright rims, a faint fill, dashes creeping round and a tick every 15 degrees. The curtain:
// fading upward, scanlines rising. All of it breathing and now and then glitching. With a BETA under the
// reticle within reach (`hot`), it goes amber and the arc facing it (`aim`) flares.

uniform vec4 col : source_color = vec4(0.45, 0.9, 1.0, 1.0);
uniform vec4 hot_col : source_color = vec4(1.0, 0.6, 0.15, 1.0);
uniform float hot = 0.0;    // 0..1 a BETA in reach under the reticle
uniform float aim = 0.0;    // its bearing round the ring (UV.x's units)
uniform float fade = 1.0;   // 0..1 the whole ring (drawn / sheathed)

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = TIME;
	vec3 c = mix(col.rgb, hot_col.rgb, hot);
	// toward the target: 1 there, 0 a quarter turn off
	float da = abs(fract(u - aim + 0.5) - 0.5);
	float face = hot * smoothstep(0.12, 0.0, da);
	float a;
	if (v <= 1.0) {
		// the band
		float rim = smoothstep(0.22, 0.0, v) + smoothstep(0.78, 1.0, v);
		float dash = step(0.55, fract(u * 72.0 - t * 0.35)) * smoothstep(0.15, 0.4, v) * smoothstep(0.85, 0.6, v);
		float tick = step(fract(u * 24.0 + 0.01), 0.02);
		a = rim * 0.9 + 0.12 + dash * 0.35 + tick * 0.8;
	} else {
		// the curtain
		float h = v - 1.0;
		float up = pow(1.0 - h, 2.2);
		float scan = 0.55 + 0.45 * step(0.5, fract(h * 7.0 - t * 1.4));
		float sweep = smoothstep(0.08, 0.0, abs(fract(u - t * 0.07) - 0.5) - 0.42);  // a brighter stripe running round
		a = up * (0.28 * scan + 0.35 * sweep) + smoothstep(0.06, 0.0, h) * 0.5;
		a *= 1.0 + face * 2.0;
	}
	// breathing, and a short glitch now and then (a slice of the ring blinks)
	float breathe = 0.85 + 0.15 * sin(t * 2.6);
	float slot = floor(t * 9.0);
	float glitch = step(0.93, hash(slot)) * step(abs(fract(u - hash(slot + 7.0)) - 0.5), 0.06);
	a *= breathe * (1.0 - glitch * 0.8) * (1.0 + face * 1.2) * (1.0 + hot * 0.25 * sin(t * 12.0));
	ALBEDO = c * min(a, 1.6) * fade * 0.17;  // (kept low: the glow pass blows anything brighter out to white)
}
