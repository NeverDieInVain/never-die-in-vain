shader_type canvas_item;
// The Laser-class's beam on your machine, from the seat (CockpitDeath.laser): heat 0..1 over the half
// second it takes. A white-hot glare where the beam comes through (src), the view shimmering and going
// orange-white as the cockpit superheats, blisters of char with glowing rims spreading out from the glare;
// then CockpitDeath's white flash (the machine going up) and black.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float heat = 0.0;
uniform float tsec = 0.0;
uniform vec2 src = vec2(0.56, 0.3);
// (scripts/laser_kill.gd, 2026-10-25) The hull melting through round the glare: 0 none .. 1 a hole a fifth of the
// screen across, its lip molten and dripping, the beam's white core through it.
uniform float melt = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	// Heat shimmer: the air in the cockpit boiling.
	vec2 wob = vec2(noise(uv * 18.0 + vec2(0.0, tsec * 9.0)), noise(uv * 18.0 + vec2(5.2, tsec * 11.0))) - 0.5;
	vec3 scr = texture(screen_tex, uv + wob * 0.025 * heat).rgb;
	float lum = dot(scr, vec3(0.3, 0.55, 0.15));
	// Graded toward the superheated orange-white.
	vec3 hot = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.95, 0.85), smoothstep(0.3, 0.9, heat)) * (0.6 + lum * 1.4);
	vec3 c = mix(scr, hot, smoothstep(0.1, 0.9, heat) * 0.7);
	// The glare where the beam burns through.
	float d = length(vec2((uv.x - src.x) * asp, uv.y - src.y));
	float glare = exp(-d * d / (0.02 + 0.25 * heat * heat)) * (0.7 + 0.3 * sin(tsec * 90.0));
	c += vec3(1.0, 0.9, 0.75) * glare * (0.6 + 1.6 * heat);
	// Blisters of char spreading out from it, their rims glowing.
	float n = noise(uv * vec2(14.0 * asp, 14.0)) * 0.6 + noise(uv * vec2(40.0 * asp, 40.0)) * 0.4;
	float front = heat * heat * 0.75 - d * 1.1 + (n - 0.5) * 0.3;  // (slow at first, racing out at the end)
	float char = smoothstep(0.0, 0.06, front);
	float rim = smoothstep(0.0, 0.03, front) * (1.0 - smoothstep(0.03, 0.09, front));
	c = mix(c, vec3(0.05, 0.02, 0.01), char * 0.85 * (1.0 - glare));
	c += vec3(1.0, 0.45, 0.05) * rim * 1.5;
	// The hole melting through: ragged, the lip molten orange-white, runs of it dripping down the screen.
	if (melt > 0.0) {
		vec2 q = vec2((uv.x - src.x) * asp, uv.y - src.y);
		float ang = atan(q.y, q.x);
		float hr = (0.02 + 0.075 * melt) * (1.0 + 0.08 * sin(ang * 3.0 + 1.3) + 0.06 * sin(ang * 5.0 + 0.4) + 0.05 * sin(ang * 11.0 + tsec * 4.0));
		float drip = smoothstep(0.0, 0.02, q.y) * (1.0 - smoothstep(0.0, 0.25 * melt, q.y)) * step(0.72, noise(vec2(uv.x * 60.0 * asp, 0.5)));
		float hd = length(q);
		float lip = smoothstep(hr * 1.6, hr, hd) * (1.0 - smoothstep(hr * 0.92, hr * 0.8, hd));
		float run = drip * step(abs(q.x), hr * 0.85) * step(hr * 0.9, hd);  // (under the hole: molten runs)
		float scorch = smoothstep(hr * 2.6, hr * 1.5, hd) * (1.0 - smoothstep(hr * 1.4, hr * 1.05, hd));  // (the charred plate round it)
		c = mix(c, vec3(0.07, 0.025, 0.01), scorch * 0.9);
		c = mix(c, vec3(1.0, 0.97, 0.92) * 2.2, smoothstep(hr, hr * 0.85, hd));
		c += vec3(1.0, 0.5, 0.1) * (lip * 2.2 + run * 1.4);
	}
	COLOR = vec4(c, 1.0);
}
