// PROPS STYLE PAINTERLY (graphics layer 3): what the painterly buildings (building_pl.gdshader) and
// props (prop_detail_pl.gdshader) share. Included only under #define PAINTERLY: CLASSIC compiles none of it.
//
// - pl_tex: the shared hand-painted texture set (tools/style/make_props_textures.py from GPT's sheets,
//   calibrated to the painterly reference), one 512 px tile a layer; A = the tile's luminance detail.
// - The soft painted light: a softened terminator, the sunlit side warm, the shade cool (a faint cool
//   fill from the sun's own light on the faces turned from it), as the painted ground's.
// - The dither dissolve between LOD tiers, and at the end of a mesh's reach (no pop): per draw node,
//   instance uniforms set by scripts/props_style.gd. pl_c.xyz: the centre the engine measures the node's
//   visibility range from (its AABB's, in the props' frame = world). pl_fade: (fade-in from, to, fade-out from, to) in metres from it; 0 = no fade. A tier fading
//   in keeps the pixels a fading-out tier drops (the same screen dither): one or the other, never both.
//   (The centre is world, made render by the floating origin's origin_xz: these nodes sit unrotated at
//   the props' origin.)

uniform sampler2DArray pl_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform vec4 pl_c = vec4(0.0);
global uniform vec2 origin_xz;
instance uniform vec4 pl_fade = vec4(0.0);

const int L_PLASTER = 0; const int L_SHITAMI = 1; const int L_BOARDS = 2; const int L_CORR = 3;
const int L_CONCRETE = 4; const int L_VERMILION = 5; const int L_KAWARA = 6; const int L_KAWARA_BLUE = 7;
const int L_RUST = 8; const int L_THATCH = 9; const int L_STEEL = 10; const int L_STONE = 11;
// Each layer's mean colour (linear; printed by the tool) and its size on the wall (m a repeat).
const vec3 PL_MEAN[12] = vec3[12](
	vec3(0.6466, 0.6065, 0.5267), vec3(0.1142, 0.0985, 0.0880), vec3(0.2821, 0.2370, 0.1879), vec3(0.2947, 0.3016, 0.2485),
	vec3(0.3697, 0.3414, 0.3138), vec3(0.3031, 0.0580, 0.0251), vec3(0.1030, 0.0981, 0.0956), vec3(0.0619, 0.0831, 0.0983),
	vec3(0.2012, 0.0908, 0.0579), vec3(0.2770, 0.2188, 0.1405), vec3(0.1481, 0.1618, 0.1393), vec3(0.1939, 0.1758, 0.1568)
);
const float PL_TILE[12] = float[12](3.2, 2.2, 1.7, 2.9, 3.6, 2.0, 1.8, 1.8, 2.6, 2.4, 3.0, 2.6);

float pl_lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// The fade of this draw node at the camera: x = the dither level below which pixels go (fading in),
// y = the level from which they go (fading out). Fully gone: x >= 1 or y <= 0.
vec2 pl_fade_keep(vec3 cam) {
	float d = distance(cam, pl_c.xyz - vec3(origin_xz.x, 0.0, origin_xz.y));
	float s_in = pl_fade.y > 0.0 ? smoothstep(pl_fade.x, pl_fade.y, d) : 1.0;
	float s_out = pl_fade.w > 0.0 ? smoothstep(pl_fade.z, pl_fade.w, d) : 0.0;
	return vec2(1.0 - s_in, 1.0 - s_out);
}

// Interleaved-gradient screen dither (0..1).
bool pl_dropped(vec2 keep, vec2 frag) {
	float h = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	return h < keep.x || h >= keep.y;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// A soft painted terminator: half the old Lambert, half a broad wrapped step.
	float lit = smoothstep(-0.2, 0.7, ndl);
	float soft = mix(max(ndl, 0.0), lit * 0.82, 0.45);
	vec3 warm = vec3(1.08, 1.0, 0.84);
	vec3 cool = vec3(0.55, 0.72, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (1.0 / PI) * (warm * soft + cool * 0.15 * (1.0 - lit));
}
