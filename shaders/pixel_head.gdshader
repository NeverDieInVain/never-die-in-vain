shader_type spatial;
// A lobby pilot's pixel-art head (assets/sprites/pilot_heads.png, built by tools/pixel_heads/make_heads.py):
// a camera-facing quad that shows one atlas cell 1 texel = 1 sprite pixel. The atlas holds palette INDICES
// (L = index * 8), recoloured here through the look's palette (hair, skin, eyes, accent...).
// The head's outer outline is drawn into the art; it is written with alpha OUTER_A so the sprite's
// outline pass (shaders/sprite_outline.gdshader) knows not to outline it a second time.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform ivec2 cell = ivec2(0, 0);          // top-left texel of the cell
uniform ivec2 cell_size = ivec2(48, 64);
uniform bool flip = false;                 // mirror (the art faces screen-right)
uniform vec4 palette[32];                  // linear colours, one per index

// The WARDROBE (scripts/cosmetics.gd): a hat's clip (the head pixels above its band, marked in the hat's cell
// of assets/sprites/pilot_cosmetics.png with A = 128) are dropped, so hair never pokes through a cap; a
// cosmetic hairstyle's fx animates its hair here (1 flame: fire colours, flickering tongues; 2 starlight: a
// drifting wave in the long hair, a shimmer and twinkling stars).
uniform sampler2D clip_atlas : filter_nearest, repeat_disable;
uniform ivec2 clip_cell = ivec2(-1, -1);   // the hat's cell for this direction (x < 0: no clip)
uniform ivec2 clip_size = ivec2(48, 56);
uniform ivec2 clip_offset = ivec2(0, 12);  // head texel -> clip cell texel (the cosmetic cells' extra headroom)
uniform int hair_fx = 0;
// THE SOFT NECK (the refined base, the Developer 2026-10-29: "fix the neck seam"): from this row down (the row under the
// chin, over the bare 3D neck) the outline beside skin is dropped and the deep chin shadow eased to the plain shade, so
// the drawn neck runs on into the 3D one instead of ending in a dark band with grey ends. -1: off.
uniform int neck_row = -1;
uniform float fx_seed = 0.0;

const int OUTER = 2;
const float OUTER_A = 0.8;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

bool is_hair(int i) {
	return i >= 16 && i <= 19;
}

int idx_at(ivec2 t) {
	if (t.x < 0 || t.y < 0 || t.x >= cell_size.x || t.y >= cell_size.y) {
		return 0;
	}
	vec4 s = texelFetch(atlas, cell + t, 0);
	return s.a < 0.5 ? 0 : clamp(int(round(s.r * 255.0 / 8.0)), 0, 31);
}

vec3 fire(float h) {
	h = clamp(h, 0.0, 1.0);
	vec3 c = mix(vec3(0.55, 0.06, 0.03), vec3(0.95, 0.32, 0.05), smoothstep(0.0, 0.4, h));
	c = mix(c, vec3(1.0, 0.75, 0.15), smoothstep(0.4, 0.75, h));
	return mix(c, vec3(1.0, 0.97, 0.75), smoothstep(0.82, 1.0, h));
}

void fragment() {
	ivec2 t = clamp(ivec2(floor(UV * vec2(cell_size))), ivec2(0), cell_size - 1);
	if (flip) {
		t.x = cell_size.x - 1 - t.x;
	}
	if (clip_cell.x >= 0) {
		ivec2 ct = t + clip_offset;
		if (ct.y >= 0 && ct.y < clip_size.y && texelFetch(clip_atlas, clip_cell + ct, 0).a > 0.25) {
			discard;
		}
	}
	float tm = TIME + fx_seed;
	if (hair_fx == 2 && t.y > 40) {
		// the long hair drifts in a wind nobody else feels
		t.x += int(round(sin(tm * 2.2 + float(t.y) * 0.32) * 1.2 * smoothstep(40.0, 52.0, float(t.y))));
	}
	int i = idx_at(t);
	if (neck_row >= 0 && t.y >= neck_row) {
		if (i == OUTER) {
			for (int k = 1; k <= 2; k++) {  // (the outline is two texels thick at the neck's sides)
				int l = idx_at(t + ivec2(-k, 0));
				int r = idx_at(t + ivec2(k, 0));
				if ((l >= 3 && l <= 6) || (r >= 3 && r <= 6)) {
					discard;
				}
			}
		} else if (i == 6) {  // (P_SKIN_DEEP -> P_SKIN_SH)
			i = 5;
		}
	}
	vec3 col = palette[i].rgb;
	if (i == 0) {
		bool tongue = false;
		if (hair_fx == 1) {
			// flame tongues licking up off the top of the hair
			float n = hash(vec2(float(t.x), floor(tm * 9.0)));
			int reach = 1 + int(n * 3.5);
			for (int k = 1; k <= 4; k++) {
				if (!tongue && k <= reach && is_hair(idx_at(t + ivec2(0, k)))) {
					col = fire(0.55 + 0.45 * (1.0 - float(k) / float(reach + 1)));
					tongue = true;
				}
			}
		}
		if (!tongue) {
			discard;
		}
	}
	if (is_hair(i) && hair_fx == 1) {
		float tone = i == 16 ? 1.0 : (i == 17 ? 0.7 : (i == 18 ? 0.45 : 0.2));
		float wob = 0.22 * sin(tm * 7.0 + float(t.y) * 0.9 + float(t.x) * 0.45) + 0.12 * sin(tm * 13.0 - float(t.y) * 1.7);
		col = fire(tone * 0.6 + (1.0 - float(t.y) / 40.0) * 0.35 + wob);
	} else if (is_hair(i) && hair_fx == 2) {
		float band = smoothstep(0.75, 1.0, sin(float(t.y) * 0.35 - tm * 1.6 + float(t.x) * 0.1));
		// (a soft sheen and a few stars: at 0.6 / 6% the band read as white scratches across the head)
		col = mix(col, mix(col, vec3(0.85, 0.9, 1.0), 0.6), band * 0.3);
		float st = hash(vec2(t) + vec2(floor(tm * 3.0) * 3.17, 0.0));
		if (st > 0.982) {
			col = vec3(1.0, 0.98, 0.85);
		} else if (st > 0.968) {
			col = mix(col, vec3(0.75, 0.85, 1.0), 0.5);
		}
	}
	ALBEDO = col;
	ALPHA = i == OUTER ? OUTER_A : 1.0;
}
