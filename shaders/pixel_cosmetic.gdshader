shader_type spatial;
// A lobby pilot's WARDROBE overlay (scripts/cosmetics.gd, Chibi._build_cosmetics): hats, eyewear, face
// items, headsets and the halo, up to LAYERS of them stacked on one camera-facing quad in front of the pixel
// head (shaders/pixel_head.gdshader). Each layer is a cell of assets/sprites/pilot_cosmetics.png
// (tools/pixel_heads/make_cosmetics.py): palette INDICES (L = index * 8), recoloured here per layer
// (its a / b / glow colours) and animated by its fx, all on the GPU (no per-frame work on the CPU).
// Keep the palette in sync with make_cosmetics.py (and preview_cosmetics.py's cos_palette).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;

const int LAYERS = 5;
uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform ivec2 cell_size = ivec2(48, 56);
uniform bool flip = false;
uniform vec2 cells[5];           // top-left texel of each layer's cell for this direction; x < 0 = none
uniform vec4 col_a[5];
uniform vec4 col_b[5];
uniform vec4 col_glow[5];
uniform int fx[5];               // 0 none, 1 glow (pulse), 2 sparkle (twinkles on the metal), 3 charge (a Laser-class's), 4 rainbow
uniform vec4 skin = vec4(0.95, 0.77, 0.62, 1.0);
uniform vec4 hair = vec4(0.29, 0.18, 0.14, 1.0);
uniform float seed = 0.0;        // (per pilot: the twinkles don't sync up across the lounge)

const vec3 LINE = vec3(0.071, 0.059, 0.09);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

vec4 pal(int i, int l, ivec2 t) {
	vec3 a = col_a[l].rgb;
	vec3 b = col_b[l].rgb;
	vec3 g = col_glow[l].rgb;
	int f = fx[l];
	if (f == 4) {
		a = mix(a, hue(fract(TIME * 0.2 + float(t.y) * 0.03)), 0.7);
	}
	if (f == 1) {
		g = mix(g, vec3(1.0), 0.18 + 0.18 * sin(TIME * 3.0 + seed));
	} else if (f == 3) {
		// 2.5 s of charge (dull to bright), a white flash, again
		float c = fract((TIME + seed) / 3.0);
		g = c < 0.83 ? mix(g * 0.35, g, c / 0.83) : mix(vec3(1.0), g, (c - 0.83) / 0.17);
	}
	vec4 o;
	switch (i) {
		case 1: o = vec4(LINE, 1.0); break;
		case 2: o = vec4(LINE, 0.8); break;
		case 3: o = vec4(mix(a, vec3(1.0), 0.22), 1.0); break;
		case 4: o = vec4(a, 1.0); break;
		case 5: o = vec4(a * 0.7, 1.0); break;
		case 6: o = vec4(mix(b, vec3(1.0), 0.22), 1.0); break;
		case 7: o = vec4(b, 1.0); break;
		case 8: o = vec4(b * 0.7, 1.0); break;
		case 9: o = vec4(0.965, 0.84, 0.43, 1.0); break;
		case 10: o = vec4(0.83, 0.67, 0.27, 1.0); break;
		case 11: o = vec4(0.59, 0.44, 0.16, 1.0); break;
		case 12: o = vec4(0.84, 0.855, 0.886, 1.0); break;
		case 13: o = vec4(0.643, 0.659, 0.698, 1.0); break;
		case 14: o = vec4(0.431, 0.447, 0.494, 1.0); break;
		case 15: o = vec4(0.94, 0.94, 0.925, 1.0); break;
		case 16: o = vec4(0.745, 0.76, 0.8, 1.0); break;
		case 17: o = vec4(0.102, 0.094, 0.118, 1.0); break;
		case 18: o = vec4(0.306, 0.33, 0.408, 1.0); break;
		case 19: o = vec4(g, 1.0); break;
		case 20: o = vec4(mix(g, vec3(1.0), 0.55), 1.0); break;
		case 21: o = vec4(0.667, 0.843, 0.94, 0.35); break;
		case 22: o = vec4(0.92, 0.97, 1.0, 0.75); break;
		case 23: o = vec4(skin.rgb, 1.0); break;
		case 24: o = vec4(skin.rgb * 0.85, 1.0); break;
		case 25: o = vec4(hair.rgb, 1.0); break;
		case 26: o = vec4(hair.rgb * 0.75, 1.0); break;
		case 27: o = vec4(0.77, 0.11, 0.2, 1.0); break;
		case 28: o = vec4(1.0, 0.51, 0.59, 1.0); break;
		case 29: o = vec4(0.0, 0.0, 0.0, 0.3); break;
		case 30: o = vec4(0.157, 0.376, 0.863, 1.0); break;
		default: o = vec4(1.0, 0.0, 1.0, 1.0); break;
	}
	if (f == 2 && (i == 9 || i == 10 || i == 15 || i == 27 || i == 30)) {
		// sparkle: a few pixels of the gold / gems catch the light, a new few every 1/6 s
		float h = hash(vec2(t) + vec2(floor((TIME + seed) * 6.0) * 7.31, float(l)));
		if (h > 0.94) {
			o = vec4(1.0, 1.0, 0.92, 1.0);
		}
	}
	return o;
}

void fragment() {
	ivec2 t = clamp(ivec2(floor(UV * vec2(cell_size))), ivec2(0), cell_size - 1);
	if (flip) {
		t.x = cell_size.x - 1 - t.x;
	}
	vec3 rgb = vec3(0.0);
	float a = 0.0;
	for (int l = 0; l < LAYERS; l++) {
		if (cells[l].x < 0.0) {
			continue;
		}
		vec4 s = texelFetch(atlas, ivec2(cells[l]) + t, 0);
		if (s.a < 0.75) {
			continue;  // (empty, or a hat's clip mark: the head shader's business)
		}
		int i = clamp(int(round(s.r * 255.0 / 8.0)), 0, 31);
		if (i == 0) {
			continue;
		}
		vec4 c = pal(i, l, t);
		if (i == 2 && a > 0.5) {
			continue;  // (an outline doesn't cut into a layer under it)
		}
		rgb = c.rgb * c.a + rgb * (1.0 - c.a);
		a = c.a + a * (1.0 - c.a);
	}
	if (a < 0.01) {
		discard;
	}
	ALBEDO = rgb / a;
	ALPHA = a;
}
