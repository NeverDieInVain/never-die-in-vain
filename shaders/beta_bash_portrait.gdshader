shader_type canvas_item;
render_mode unshaded;

// Frame one cell of the existing paper-backed atlas over a pixel-art landscape.
uniform sampler2D backing : filter_linear, repeat_disable;
uniform vec4 cell; // normalised x, y, width, height
uniform vec3 sky : source_color;
uniform vec3 horizon : source_color;
uniform vec3 hills : source_color;
uniform float variant;
uniform bool locked;

varying vec4 tint;
void vertex() {
	tint = COLOR;
}

float noise_at(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float ridge(float x) {
	return mix(noise_at(vec2(floor(x), 5.0)), noise_at(vec2(floor(x)+1.0, 5.0)), fract(x));
}

vec3 landscape(vec2 p) {
	float x = p.x + variant * 13.1;
	vec3 c = mix(sky, horizon, smoothstep(-0.08, 0.66, p.y));
	// Offset sun, halo and thin banks of backlit cloud.
	vec2 sun = vec2(mod(variant, 2.0) < 1.0 ? 0.18 : 0.82, 0.31);
	float d = length((p - sun) * vec2(1.76, 1.0));
	c = mix(c, vec3(1.0, 0.98, 0.76), 0.5 * exp(-6.0*d) + 0.5 * step(d, 0.136));
	float cloud = ridge(x * 11.0) * 0.10 + ridge(x * 34.0) * 0.025;
	if (p.y > 0.35 - cloud && p.y < 0.31 || p.y > 0.48 - cloud * 0.65 && p.y < 0.46) {
		c = mix(c, vec3(1.0, 0.95, 0.85), 0.58);
	}
	// Three overlapping ridges, then a reflecting shoreline.
	float far_y = 0.61 - 0.24 * ridge(x*7.0) - 0.04 * ridge(x*37.0);
	float near_y = 0.73 - 0.22 * ridge(x*9.0 + 4.0) - 0.05 * ridge(x*55.0);
	if (p.y > far_y) c = mix(horizon, hills, 0.32);
	if (p.y > near_y) c = mix(horizon, hills, 0.62);
	if (p.y > 0.78 - 0.10 * ridge(12.0*x) - 0.09 * ridge(107.0*x)) c = hills;
	if (p.y > 0.76) {
		float sparkle = noise_at(floor(vec2(x*17.0, p.y*92.0)));
		float light = 0.5 * exp(-10.0 * abs(p.x - sun.x));
		c = mix(hills, horizon, 0.55 - (p.y-0.76) + light + (sparkle > 0.81 ? 0.25 : 0.0));
	}
	// Four point highlights in the sky.
	vec2 grid = p * vec2(8.0, 5.0);
	float s = noise_at(floor(grid) + variant);
	vec2 pt = abs(fract(grid) - 0.5);
	if (p.y < 0.68 && s > 0.76 && min(pt.x, pt.y) + 0.24 * max(pt.x, pt.y) < 0.057) c = vec3(1.0);
	return c;
}

void fragment() {
	vec2 p = floor(UV * vec2(160.0, 90.0)) / vec2(160.0, 90.0);
	vec3 bg = landscape(p);
	vec2 local = (UV - 0.5) * vec2(1.55, 1.0) + 0.5;
	vec2 pad = 0.5 * TEXTURE_PIXEL_SIZE / cell.zw;
	vec2 uv = cell.xy + clamp(local, pad, 1.0 - pad) * cell.zw;
	vec3 art = texture(TEXTURE, uv).rgb;
	float paper = distance(art, vec3(0.942, 0.929, 0.901));
	float mask = mix(1.0, smoothstep(0.05, 0.32, paper), smoothstep(0.01, 1.0, texture(backing, uv).r));
	if (abs(local.x - 0.5) > 0.5) mask = 0.0;
	// The printed contact shadows pick up the landscape colour.
	if (mask < 1.0 && local.y > 0.68 && max(art.r, art.g) - art.b < 0.1) art *= bg * 0.76;
	vec3 rgb = mix(bg, art, mask);
	if (locked) rgb = mix(bg * 0.35, vec3(0.065, 0.066, 0.13), mask);
	COLOR = vec4(rgb, 1.0) * tint;
}
