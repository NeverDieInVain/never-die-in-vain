shader_type spatial;
render_mode unshaded, cull_back;

// GROUND DETAIL (scripts/ground_detail.gd): the sparse points of interest over the painted ground
// (boulders, stone walls, old fences, stumps and logs, roadside shrines and jizo, signposts, utility
// poles, a broken-down car, ruined walls). One draw per draw group per 2 km chunk: a MultiMesh of a
// mesh of one or two kinds (UV.x: the kind of each vertex; GroundDetail.DRAW_GROUPS), each instance drawing
// only its own kind (INSTANCE_CUSTOM.x; the rest collapse to a point: nothing to rasterise).
//
// Lit as the painted ground is (terrain_pl.gdshader: unshaded, its own soft sun light, the warm / cool
// tint, the clouds' shade, display colours squared to linear at the end), so a boulder sits in the
// ground's light. Painted from the same sets: the ground's swatches (rock, moss) and PROPS STYLE's
// (boards, cedar, rust, plaster, stone, concrete, kawara, vermilion), projected on each face's
// dominant axis in world space (no UVs).
//
// No pop: each instance dissolves by its own distance (a screen dither over a wide band,
// INSTANCE_CUSTOM.y: where it is gone), finished well inside its chunk's visibility range.

const float POLE_BREAK = 1.3;  // (GroundDetail.POLE_BREAK)

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"

uniform sampler2DArray swatch : filter_linear_mipmap_anisotropic, repeat_enable;  // (display terms, as the ground's)
uniform sampler2DArray pl_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // (no source_color: display terms too)
uniform sampler2D wire_tex : filter_linear_mipmap, repeat_disable;  // (THE FRONT: GroundDetail.wire_texture)
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;

varying float v_keep;
varying vec3 v_wp;  // world position
varying vec3 v_wn;  // world normal
varying flat float v_mat;
varying vec3 v_col;
varying float v_ao;
varying float v_burnt;  // (THE FRONT: charred; INSTANCE_CUSTOM.z = tint + 8)
varying vec3 v_lp;  // the local position (the wire's coil is drawn on its cards from it)

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;  // (the instance's own origin, render space)
	float d = distance(c, CAMERA_POSITION_WORLD);
	float gone = INSTANCE_CUSTOM.y;
	// (fully in to 62% of the way, then dissolving: a wide band, the camera crosses it slowly)
	v_keep = 1.0 - smoothstep(gone * 0.62, gone, d);
	// INSTANCE_CUSTOM.w, what a TSF did to it on this machine (GroundDetail.smash_at): 0 whole, 1
	// crushed (gone), 2 a snapped pole's stump (cut at POLE_BREAK, the crossarm and box gone), 3 the
	// snapped top (cut below POLE_BREAK). The cut jagged, the same on both sides of the break.
	float mode = floor(INSTANCE_CUSTOM.w + 0.5);
	if (abs(UV.x - INSTANCE_CUSTOM.x) > 0.5 || v_keep <= 0.0 || mode == 1.0) {
		VERTEX = vec3(0.0);
	} else if (mode >= 2.0) {
		float jag = POLE_BREAK + 0.45 * fract(sin(dot(normalize(VERTEX.xz + vec2(1e-4)), vec2(12.9898, 78.233))) * 43758.5453);
		if (mode == 2.0) {
			if (length(VERTEX.xz) > 0.175) {  // (the shaft is 0.17 at its foot; the crossarm and box are further out)
				VERTEX = vec3(0.0);
			} else if (VERTEX.y > POLE_BREAK) {
				VERTEX.y = jag;
			}
		} else if (VERTEX.y < POLE_BREAK) {
			VERTEX.y = jag;
		}
	}
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wp = wp + vec3(origin_xz.x, 0.0, origin_xz.y);
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_mat = UV.y;
	v_burnt = step(4.0, INSTANCE_CUSTOM.z);
	v_col = COLOR.rgb * (INSTANCE_CUSTOM.z - 8.0 * v_burnt);
	v_lp = VERTEX;
	v_ao = COLOR.a;
}

// The swatch layers (terrain_pl.gdshader's SW_*) and their tiles in metres here.
const float SW_GRASS = 0.0;
const float SW_ROCK = 6.0;
const float SW_DIRT = 7.0;

void fragment() {
	float h = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (h >= v_keep) {
		discard;
	}
	vec3 n = normalize(v_wn);
	vec3 an = abs(n);
	vec2 p = an.y > an.x && an.y > an.z ? v_wp.xz : (an.x > an.z ? v_wp.zy : v_wp.xy);
	vec2 dpx = dFdx(p);
	vec2 dpy = dFdy(p);
	vec3 col = v_col;
	float m = v_mat;
	if (m >= 29.5) {
		// THE FRONT's concertina wire (GroundDetail W_WIRE's cards): the coil drawn once
		// (GroundDetail.wire_texture: alpha the coverage, mipmapped), cut out by a screen dither; its
		// coverage lifted a little as it thins with the mips, so far off it's a faint haze, not gone.
		float x = v_lp.x;
		vec4 wt = texture(wire_tex, vec2(x / 4.0, (v_lp.y - 0.05) / 0.82));
		float cov = min(wt.a * 1.8, 1.0);
		if (h >= cov) {
			discard;
		}
		col = vec3(0.3, 0.27, 0.24) * mix(0.7, 1.15, step(0.5, fract(x * 3.1)));
		n = normalize(vec3(0.0, 1.0, 0.0) + 0.6 * n);
	} else if (m >= 19.5) {
		// The ground's swatches (20 + layer): rock and scree, moss over the tops.
		float layer = m - 20.0;
		float tile = layer == SW_ROCK ? 4.0 : 3.0;
		// (the swatch's own painted colour, the vertex colour a tint on it)
		col *= textureGrad(swatch, vec3(p / tile, layer), dpx / tile, dpy / tile).rgb;
		vec3 t = col;
		if (layer == SW_ROCK) {
			// moss and grass over the up-facing tops (and lichen-dark on the shaded sides)
			float up = smoothstep(0.7, 0.95, n.y + 0.25 * (t.g - 0.5));
			vec3 moss = textureGrad(swatch, vec3(p / 5.0, SW_GRASS), dpx / 5.0, dpy / 5.0).rgb * vec3(0.92, 0.96, 0.82);
			col = mix(col, moss, up * 0.6);
		}
	} else if (m >= -0.5) {
		// PROPS STYLE's painted set (layer = m): its light and dark over the vertex colour.
		vec3 t = textureGrad(pl_tex, vec3(p / 2.4, m), dpx / 2.4, dpy / 2.4).rgb;
		vec3 avg = textureLod(pl_tex, vec3(0.5, 0.5, m), 12.0).rgb;
		vec3 r = t / max(avg, vec3(0.02));
		col *= mix(vec3(dot(r, vec3(0.3, 0.59, 0.11))), r, 0.35);
	}
	// THE FRONT: charred (burnt stumps and trunks, a burnt-out farmstead's walls): black char in patches
	// over the material, a little lighter ash on the tops, the odd bit of wood or plaster showing.
	if (v_burnt > 0.5) {
		float cn = fract(sin(dot(floor(v_wp.xz * 1.3 + v_wp.y * 0.9), vec2(12.9898, 78.233))) * 43758.5453);
		vec3 charc = vec3(0.075, 0.066, 0.06) * mix(0.75, 1.35, cn);
		charc = mix(charc, vec3(0.36, 0.34, 0.32), smoothstep(0.6, 0.95, n.y) * 0.35);
		col = mix(col, charc, mix(0.72, 0.95, cn));
	}
	// The ground's light: soft painted terminator, warm in the sun, cool in the shade, the faces'
	// hollows (vertex AO: the foot, the cracks) darker.
	vec3 sd = normalize(sun_dir);
	float lit = smoothstep(-0.35, 1.0, dot(n, sd));
	float light = (0.38 + 0.74 * lit) * v_ao;
	col *= mix(vec3(0.84, 0.91, 1.1), vec3(1.07, 1.02, 0.92), smoothstep(0.55, 1.0, light));
	col *= 1.0 - 0.25 * wet;
	ALBEDO = pow(clamp(col * light * light_tint * (wx_cloud_shade(v_wp.xz, sd) + wx_flash.w + wx_torch(v_wp)), vec3(0.0), vec3(4.0)), vec3(2.2));
}
