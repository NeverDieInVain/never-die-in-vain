shader_type spatial;
// THE SUIT'S GLOSS (the Developer 2026-10-28, the refined hardsuit: "try latex and try a satin sheen"): the chibi body's
// vertex colours, shaded in soft cartoon bands, plus a specular highlight and a rim light so a near-black suit reads as
// a material instead of a dark blob. Two looks from the same shader (Chibi._gloss_material):
//   latex: a small, sharp, bright highlight and a crisp rim (wet, plugsuit-like);
//   satin: a broad, soft, dim sheen and a gentle rim.
// Two-sided (the body's parts can part as it moves: the inside shows, not the room).
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float band_soft = 0.08;      // the cartoon bands' edge softness
uniform float shade_floor = 0.3;     // the darkest band's brightness (of full light)
uniform float shininess = 60.0;      // the highlight's tightness (latex high, satin low)
uniform float spec_strength = 0.9;   // its brightness
uniform float spec_cut = 0.5;        // where it switches on (latex: a crisp edge)
uniform float spec_soft = 0.05;      // ... and how soft that edge is (satin: very)
uniform vec3 spec_tint = vec3(0.85, 0.88, 1.0);
uniform float rim_strength = 0.35;
uniform float rim_power = 3.0;
uniform float spec_steps = 0.0;
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;  // (the armour: a painted texture)
uniform bool use_tex = false;
// PIXEL SHADING (the Developer 2026-10-28: "make the body pixelly a little"): the lighting worked out once per block of
// screen pixels the size of one of the pixel head's texels (1/96 m), so the shading, the highlights and the texture come
// out in chunky pixels like the head's; the silhouette stays the 3D one.
// THE WEAVE (the Developer 2026-10-28: "the ultra shiny look isn't great: a textured ballistic weave type fabric, fake
// some pixelly-ness in the texture"): a small basket-weave tile laid on the suit in the part's own space (it rides
// with each limb, no swimming), one tile pixel = one pixel-head texel in the world, nearest-sampled: square pixels;
// it darkens / lightens the suit's colour round 0.5 grey. Planar from the axis the surface faces most (no blending:
// blended pixels would blur).
uniform sampler2D weave_tex : filter_nearest, repeat_enable;
uniform bool use_weave = false;
uniform float weave_px = 16.0;       // the tile's pixels
uniform float weave_strength = 0.9;  // 0: none, 1: the full contrast
varying vec3 l_pos;
varying float v_scale;  // (the part's world scale: l_pos / v_scale is the chibi's own model space)
varying vec3 l_nrm;
uniform bool pixelate = false;
// SELF-LIT (bare skin on the refined base, the Developer 2026-10-29: "make sure skin tone matches the head"): the pixel
// head is unlit, its palette's skin as drawn; the body's skin shaded the same way, in two flat bands from a fixed light
// (view space, up and to the left) as EMISSION, so it matches the head whatever the room's light. The shadow band is the
// head palette's P_SKIN_SH (darker, a touch more saturated).
uniform bool self_lit = false;
// THE BASE'S FABRICS (the Developer 2026-10-29: "apply suitable textures to both"): the clothes' vertex alpha picks a
// pixel tile (Chibi.CLOTH_DENIM 0.9: the trousers' twill, Chibi.CLOTH_KNIT 0.82: the top's rib knit; skin 1.0 and the
// flat decals 0.5 get none; Chibi.CLOTH_DENIM_DECAL 0.6, the pockets: a decal, no outline, the denim), laid like the weave: planar in the part's own space, one tile texel per head texel.
uniform bool cloth_tex = false;
uniform sampler2D denim_tex : filter_nearest, repeat_enable;
uniform sampler2D knit_tex : filter_nearest, repeat_enable;
uniform sampler2D leather_tex : filter_nearest, repeat_enable;  // (Chibi.CLOTH_LEATHER 0.835: the boots)
uniform float cloth_strength = 0.55;
uniform vec3 self_shade = vec3(0.86, 0.79, 0.75);
uniform float texels_per_m = 96.0;  // (Chibi.HEAD_PPM)      // > 0: the highlight snapped to flat tones (pixel-art style), e.g. 2

void vertex() {
	l_pos = VERTEX * length(MODEL_MATRIX[0].xyz);  // (the part's own space, in world metres)
	l_nrm = NORMAL;
	v_scale = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	vec3 c = COLOR.rgb;  // (the vertex colours are sRGB, as the chibi's StandardMaterial reads them)
	ALBEDO = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	vec2 uv = UV;
	if (pixelate) {
		// the block: one head texel on screen (an orthographic camera: PROJECTION_MATRIX[1][1] = 2 / its height in m)
		float ppm = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5;
		float blk = max(1.0, floor(ppm / texels_per_m + 0.5));
		vec2 off = mod(FRAGCOORD.xy, vec2(blk)) - vec2(blk) * 0.5 + 0.5;
		// the normal (and the texture's UV) as at the block's centre: the same lighting for the whole block
		NORMAL = normalize(NORMAL - dFdx(NORMAL) * off.x - dFdy(NORMAL) * off.y);
		uv = UV - dFdx(UV) * off.x - dFdy(UV) * off.y;
	}
	if (use_tex) {
		// the texture's metal, shaded by the plate's own colour against the standard plate grey (#9ea3ad, ~0.37 linear):
		// a darker plate (the knee's lower panel) gets darker metal
		ALBEDO = texture(albedo_tex, uv).rgb * clamp(ALBEDO / 0.37, vec3(0.0), vec3(1.6));
	}
	if (use_weave) {
		vec3 an = abs(l_nrm);
		vec2 pl = an.x > an.y && an.x > an.z ? l_pos.zy : (an.y > an.z ? l_pos.xz : l_pos.xy);
		float w = texture(weave_tex, pl * texels_per_m / weave_px).r;
		ALBEDO *= mix(1.0, w * 2.0, weave_strength);
	}
	ROUGHNESS = 1.0;
	if (cloth_tex && ((COLOR.a > 0.77 && COLOR.a < 0.95) || (COLOR.a > 0.55 && COLOR.a < 0.65))) {
		vec3 an = abs(l_nrm);
		vec2 pl = an.x > an.y && an.x > an.z ? l_pos.zy : (an.y > an.z ? l_pos.xz : l_pos.xy);
		vec2 tuv = pl * texels_per_m / 16.0;
		// (0.9 / 0.6 the denim (0.6: the pockets), 0.835 the leather, 0.79 the knit)
		float w = COLOR.a > 0.86 || COLOR.a < 0.65 ? texture(denim_tex, tuv).r
			: (COLOR.a > 0.812 ? texture(leather_tex, tuv).r : texture(knit_tex, tuv).r);
		ALBEDO *= mix(1.0, w * 2.0, cloth_strength);
		// THE CARGO TROUSERS' POCKETS (Chibi.CLOTH_DENIM_POCKETS_L / _R: the byte says which leg), drawn on the cloth in
		// head-texel pixels (the Developer 2026-10-29: as quads they hovered off the model): the back pocket on the seat,
		// the cargo pocket and its flap on the outside of the thigh; a shade darker, a lighter stitched edge
		int code = int(round(COLOR.a * 255.0));
		if (code == 231 || code == 233) {
			float sd = code == 231 ? -1.0 : 1.0;
			float g = texels_per_m * 2.0;  // (a grid twice the head's: at the head's own, the stitching was a 1 cm band)
			float tx = 1.0 / (g * v_scale);  // (one of its pixels, in model space)
			vec3 q = (floor(l_pos * g) + 0.5) / g / v_scale;
			float k = 1.0;
			vec2 bd = vec2(q.x - sd * 0.012, q.y + 0.045);  // the back pocket: 46 x 50 mm
			if (l_nrm.z > 0.3 && abs(bd.x) < 0.023 && abs(bd.y) < 0.025) {
				bool edge = abs(bd.x) > 0.023 - tx || abs(bd.y) > 0.025 - tx;
				k = edge ? 1.3 : 0.86;
			}
			vec2 cd = vec2(q.z - 0.004, q.y + 0.152);  // the cargo pocket: 50 x 82 mm, a 16 mm flap on top
			if (l_nrm.x * sd > 0.55 && abs(cd.x) < 0.025 && abs(cd.y) < 0.041) {
				bool edge = abs(cd.x) > 0.025 - tx || abs(cd.y) > 0.041 - tx;
				bool flap = cd.y > 0.041 - 0.016;
				bool flap_edge = abs(cd.y - (0.041 - 0.016)) < tx;
				k = edge || flap_edge ? 1.3 : (flap ? 0.72 : 0.86);
			}
			ALBEDO *= k;
		}
	}
	if (self_lit) {
		float ndl = dot(NORMAL, normalize(vec3(-0.35, 0.6, 0.72)));
		if (pixelate) {
			float ppm = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5;
			float blk = max(1.0, floor(ppm / texels_per_m + 0.5));
			vec2 cell = floor(FRAGCOORD.xy / blk);
			ndl += (mod(cell.x + 2.0 * mod(cell.y, 2.0), 4.0) / 3.0 - 0.5) * 0.22;
		}
		EMISSION = ALBEDO * mix(self_shade * self_shade, vec3(1.0), step(0.05, ndl));  // (the tint squared: linear light)
		ALBEDO = vec3(0.0);
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float bs = band_soft;
	if (pixelate) {
		// hard bands, their edges dithered in a 2 x 2 checker of head-texel blocks (pixel art's own way to blend)
		float ppm = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5;
		float blk = max(1.0, floor(ppm / texels_per_m + 0.5));
		vec2 cell = floor(FRAGCOORD.xy / blk);
		float bayer = mod(cell.x + 2.0 * mod(cell.y, 2.0), 4.0);  // 0, 1, 2, 3 in a 2 x 2 pattern
		ndl += (bayer / 3.0 - 0.5) * 0.22;
		bs = 0.0;
	}
	// three bands: shadow, mid, lit
	float b = mix(shade_floor, 0.62, smoothstep(-0.15 - bs, -0.15 + bs, ndl));
	b = mix(b, 1.0, smoothstep(0.45 - bs, 0.45 + bs, ndl));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
	// the highlight (Blinn) and the rim, only where the light reaches
	vec3 h = normalize(LIGHT + VIEW);
	float s = pow(max(dot(NORMAL, h), 0.0), shininess);
	s = smoothstep(spec_cut - spec_soft, spec_cut + spec_soft, s) * step(0.0, ndl);
	if (spec_steps > 0.0 || pixelate) {
		float st = spec_steps > 0.0 ? spec_steps : 2.0;
		s = floor(s * st + 0.5) / st;
	}
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), rim_power) * smoothstep(-0.2, 0.4, ndl);
	SPECULAR_LIGHT += (spec_tint * s * spec_strength + spec_tint * rim * rim_strength) * LIGHT_COLOR * ATTENUATION;
}
