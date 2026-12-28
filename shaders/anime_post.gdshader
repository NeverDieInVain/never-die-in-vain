shader_type spatial;
// The LIGHT ANIME TREATMENT (graphics page: ANIME LOOK; scripts/anime_look.gd): full-screen quads
// drawn first in the transparent pass over what the opaque pass left, from its depth and normals:
//   ink     thin dark lines where the depth folds toward the camera (silhouettes, box edges) and
//           where the normal turns sharply (creases), fading out with distance (none far off: no
//           shimmer on the herd or the ground);
//   bands   the key light's diffuse snapped toward soft bands: the colour times
//           (ambient + sun x banded N.L) / (ambient + sun x N.L), so every material (per-vertex lit
//           too) keeps its own paint and only the light's shape changes;
//   GLOSS   (a second, additive quad on the machines only) a crisp sun glint and a sky rim light.
// Only pixels whose stencil carries the quad's mark are touched (anime_look.gd swaps the TSF,
// vehicle, building and prop shaders to write it while it's on): the BETA, the ground, the sky,
// effects and the HUD never are. anime_look.gd builds the variants from this file: the stencil
// reference (1 the world, 2 the machines, 3 the cockpit) and GLOSS / DEBUG defined after line 1.
#if defined(GLOSS)
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#elif defined(DEBUG)
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#else
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#endif
stencil_mode read, compare_equal, 1;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D nr_tex : hint_normal_roughness_texture, filter_nearest;

uniform float ink_px = 1.0;  // tap offset, pixels per 600 lines of this viewport (at least 1)
uniform float ink_k = 0.8;  // ink strength 0-1
uniform float ink_dark = 0.2;  // the colour multiplier under full ink
uniform float ink_near = 80.0;  // full ink up to here (m)...
uniform float ink_far = 260.0;  // ...none from here
uniform float depth_k = 0.04;  // relative depth fold that inks
uniform float crease = 0.35;  // 1 - N.N' that inks a crease
uniform float crease_k = 0.6;  // crease ink vs silhouette ink
uniform bool taps8 = false;  // diagonals too (STRONG)

uniform float band_k = 0.6;  // 0 the original light, 1 fully banded
uniform float band_soft = 0.08;  // the bands' ramp width in N.L
uniform float band_far = 900.0;  // bands (and gloss) fade out by here (m)
uniform float spec_k = 0.0;  // GLOSS: the glint's strength
uniform float spec_t = 0.99;  // GLOSS: N.H where it starts
uniform float rim_k = 0.0;  // GLOSS: the rim's strength
uniform float rim_t = 0.6;  // GLOSS: 1 - N.V where it starts
uniform vec3 rim_col : source_color = vec3(0.62, 0.74, 0.9);

uniform vec3 light_dir = vec3(0.0, 1.0, 0.0);  // world, toward the light (directional)
uniform bool light_point = false;  // the cockpit: a point light at light_pos instead
uniform vec3 light_pos = vec3(0.0);
uniform float amb = 0.35;  // ambient luminance
uniform float sun = 1.0;  // the key light's luminance
uniform vec3 sun_col : source_color = vec3(1.0);
uniform int debug = 0;  // DEBUG: 1 normals, 2 ink, 3 the light ratio (x0.5)

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_z(vec2 uv, mat4 ip) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = ip * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 nrm(vec2 uv) {
	vec3 n = textureLod(nr_tex, uv, 0.0).xyz * 2.0 - 1.0;
	return dot(n, n) > 1.0e-6 ? normalize(n) : vec3(0.0, 0.0, 1.0);  // (a blank normal: no NaN for the glow to bloom)
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 vp4 = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, d, 1.0);
	vec3 vpos = vp4.xyz / vp4.w;
	float zc = -vpos.z;
	vec3 nc = nrm(uv);
	vec3 lv = light_point ? normalize((VIEW_MATRIX * vec4(light_pos, 1.0)).xyz - vpos)
		: normalize((VIEW_MATRIX * vec4(light_dir, 0.0)).xyz);
	float ndl = dot(nc, lv);
	float lit = max(ndl, 0.0);
	float fade = 1.0 - smoothstep(band_far * 0.5, band_far, zc);
#if defined(GLOSS)
	vec3 v = normalize(-vpos);
	float glint = smoothstep(spec_t, spec_t + 0.006, dot(nc, normalize(lv + v))) * step(0.0, ndl);
	float rim = smoothstep(rim_t, rim_t + 0.12, 1.0 - max(dot(nc, v), 0.0));
	ALBEDO = clamp((sun_col * (spec_k * glint) + rim_col * (rim_k * rim * (0.3 + 0.7 * lit))) * fade, vec3(0.0), vec3(4.0));
#else
	// Ink: the depth's second difference across each axis (the near side of a fold only), and creases.
	float ink = 0.0;
	if (ink_k > 0.0 && zc < ink_far) {
		vec2 px = ink_px * max(1.0, round(VIEWPORT_SIZE.y / 600.0)) / VIEWPORT_SIZE;
		vec2 ax[4] = vec2[](vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(0.7071, 0.7071), vec2(0.7071, -0.7071));
		int n = taps8 ? 4 : 2;
		float edge = 0.0;
		for (int i = 0; i < n; i++) {
			vec2 o = ax[i] * px;
			float za = lin_z(uv + o, INV_PROJECTION_MATRIX);
			float zb = lin_z(uv - o, INV_PROJECTION_MATRIX);
			float lap = (za + zb - 2.0 * zc) / max(zc, 0.5);
			edge = max(edge, smoothstep(depth_k, depth_k * 2.5, lap));
			float cr = max(1.0 - dot(nc, nrm(uv + o)), 1.0 - dot(nc, nrm(uv - o)));
			edge = max(edge, crease_k * smoothstep(crease, crease + 0.2, cr));
		}
		ink = edge * ink_k * (1.0 - smoothstep(ink_near, ink_far, zc));
	}
	// Bands: the key light's shape, snapped (shadow side, a broad mid-tone, the lit side).
	float s = band_soft;
	float banded = 0.5 * smoothstep(0.05 - s, 0.05 + s, ndl) + 0.5 * smoothstep(0.45 - s, 0.45 + s, ndl);
	float bl = mix(lit, banded, band_k);
	float ratio = clamp((amb + sun * bl) / max(amb + sun * lit, 0.02), 0.6, 1.6);
	ratio = mix(1.0, ratio, fade);
	ALBEDO = vec3(ratio * mix(1.0, ink_dark, ink));
#if defined(DEBUG)
	ALBEDO = debug == 1 ? nc * 0.5 + 0.5 : debug == 2 ? vec3(1.0 - ink) : vec3(ratio * 0.5);
#endif
#endif
}
