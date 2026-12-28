shader_type spatial;
// TREES PAINTERLY (Props.set_tree_style): GPT's painted tree cards (assets/props/painterly_trees.png, 4 x 2:
// sugi, keyaki, bamboo, red pine whole trees / a sugi foliage mass, a leaf clump, a sugi crown and a
// broadleaf crown from above) on the trees' own MultiMeshes: the same instances (placed from the zone
// data, the same on every machine; snapped, felled and hidden by Props as before), only the mesh and
// this material swapped. Each species' mesh (Props._pl_mesh) holds two levels of detail, told apart by
// UV2.x: 0 the near tree (a low-poly painted trunk, the whole-tree card crossed three ways, and leafy
// cards round the crown volume: tiers of drooping cedar sprays, clumps of leaves, pine pads), 1 one
// card turned to the camera about the tree's own up (the same painted tree, the same size, in the same
// spot). Both are drawn by the same draw; each instance picks per vertex by its distance:
//   near_a .. near_b   the near tree dissolves away pixel by pixel as the card fills in the same pixels
//                      (complementary screen dithers: never both, never neither)
//   far_a .. far_b     the card dissolves into the ground's painted forest canopy
// Lit as soft painted clumps (unshaded: the light is worked out here, per vertex, like the ground's
// foliage): normals out from each clump's heart, the sun side warm yellow-green, the shade cool and blue,
// darker low in the crown; cloud shadows, lightning, the wet; a gentle sway in the wind, more at the top.
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_opaque;

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/weather.gdshaderinc"
#include "res://shaders/style.gdshaderinc"
#include "res://shaders/front_line.gdshaderinc"  // (THE FRONT: FrontBand.apply sets its uniforms)
#include "res://shaders/wind_gust.gdshaderinc"  // (wx_wind, the gusts)

uniform sampler2D cards : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);
uniform vec3 light_tint = vec3(1.0);
uniform float wet = 0.0;
uniform float near_a = 230.0;
uniform float near_b = 320.0;
uniform float far_a = 1800.0;
uniform float far_b = 2050.0;
uniform float paint_k = 0.86;  // (the painted cards' brightness)
uniform float sway = 1.0;
uniform float twin_near = 285.0;  // (STREET TREES 3D: a card twinned with a 3D tree, its instance alpha < 0.4, hidden this near)
// THE WASH (the Developer's playtest 2026-10-19, note #7: "need some kind of near fly by shaking / swept aside
// motion"): up to 4 TSFs low over the trees (Props.update_wash: the nearest airborne ones, each frame), every
// tree near one bent away from it, shaken, and sprung back behind it. No state per tree: a tree ahead of a
// machine leans away as it comes (the bow), one it has passed swings back and settles (a damped spring on how
// long ago it went by: its distance behind / its speed), a hovering one blows the trees round it outwards.
// wash_p: world x, y (its jets' height), z, reach (m); wash_v: its flat heading x, z, speed (m/s), strength 0..1.
uniform int wash_n = 0;
uniform vec4 wash_p[4];
uniform vec4 wash_v[4];

varying vec3 v_col;
varying float v_k;  // (0 near .. 1 the far card)
varying float v_fade;
varying float v_far;
varying float v_dead;  // (THE FRONT: how scorched a tree standing at its band's edge is)
varying float v_edge;  // (the near tree's leaf cards: 1 facing the camera .. 0 edge on)

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(cam, o);
	float k = smoothstep(near_a, near_b, d);
	float fade = 1.0 - smoothstep(far_a, far_b, d);
	bool far = UV2.x > 0.5;
	v_far = far ? 1.0 : 0.0;
	v_k = k;
	v_fade = fade;
	// THE FRONT: the trees left standing at its band's edges are scorched (inside it they're burnt-out
	// stumps and trunks: Props.tree_fate, GroundDetail.burnt_tree_meshes), more the deeper in
	v_dead = 0.0;
	v_edge = 1.0;
	vec2 q = o.xz + origin_xz;
	float sq = dot(q - fb_pts[0], fb_k.yz);  // (a cheap bound first: most trees are nowhere near the band)
	if (fb_k.x > 0.5 && fb_on > 0.5 && sq > -1500.0 && (sq < 4500.0 || fb_deep > 0.0)) {
		vec3 fl = fb_line(q);
		float dw = fb_war(q, fl);
		v_dead = smoothstep(0.08, 0.4, dw) * (0.6 + 0.4 * style_hash(floor(q * 0.73) + 5.1));
	}
	if ((far && (k <= 0.0 || fade <= 0.0)) || (!far && k >= 1.0) || (COLOR.a < 0.4 && d < twin_near)) {
		VERTEX = vec3(0.0, 0.0, 10.0);  // (behind the camera: nothing drawn)
	} else {
		vec3 up = MODEL_MATRIX[1].xyz;
		float sxz = length(MODEL_MATRIX[0].xyz);
		vec3 upn = normalize(up);
		vec3 wp;
		vec3 wn;
		float hf = UV2.y;  // (height up the tree, 0..1)
		vec3 wxz = o + vec3(origin_xz.x, 0.0, origin_xz.y);
		if (far) {
			// one card turned to the camera about the tree's up (a felled tree still lies along its trunk)
			vec3 tc = cam - o;
			vec3 r = cross(upn, tc);
			float rl = length(r);
			r = rl > 1.0e-3 * length(tc) ? r / rl : INV_VIEW_MATRIX[0].xyz;
			wp = o + r * VERTEX.x * sxz + up * VERTEX.y;
			// a soft ball of light across the card: the sun's side of it lit, the far side in shade
			vec3 tcn = normalize(tc - upn * dot(tc, upn));
			wn = normalize(r * VERTEX.x / max(abs(VERTEX.x), 1.0) * 0.9 + upn * (hf - 0.35) * 1.4 + tcn * 0.45);
		} else {
			wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
		}
		// the wind: the crown leans and sways (more at the top), each tree on its own phase
		float ph = TIME * 1.1 + dot(wxz.xz, vec2(0.031, 0.047));
		vec2 wd = wx_wind.xy * 0.05 + vec2(0.16, 0.07);
		float sw = hf * hf * sway * length(up);
		// THE GUSTS (wind_gust.gdshaderinc): a passing gust leans the crown downwind (bent, not stretched)
		// and shakes the leaves harder; a felled tree lies still
		float gu = wx_gust(wxz.xz) * max(upn.y, 0.0);
		wp.xz += wd * sw * (0.55 + 0.45 * sin(ph)) * 0.12 + vec2(sin(ph * 2.3 + UV.x * 9.0), cos(ph * 1.9 + UV.y * 7.0)) * sw * 0.025 * (1.0 + 2.5 * gu);
		if (gu > 0.0) {
			float gh = max(wp.y - o.y, 0.0);
			vec2 gd = wx_wind_dir() * gu * hf * gh * 0.05 * sway;
			wp.xz += gd;
			wp.y -= dot(gd, gd) / max(2.0 * gh, 1.0);
		}
		// the wash: bent away from a TSF going low over it (more at the top), shaken, sprung back behind it
		if (wash_n > 0) {
			vec2 push = vec2(0.0);
			float shake = 0.0;
			for (int i = 0; i < wash_n; i++) {
				vec4 p = wash_p[i];
				vec4 v = wash_v[i];
				vec2 rel = wxz.xz - p.xz;
				float r2 = dot(rel, rel);
				if (r2 > p.w * p.w * 9.0) {
					continue;
				}
				float along = dot(rel, v.xy);
				vec2 latv = rel - v.xy * along;
				float lat = length(latv);
				float lk = 1.0 - smoothstep(p.w * 0.25, p.w, lat);
				float vk = 1.0 - smoothstep(18.0, 70.0, p.y - wxz.y);  // (its jets' height over the tree's foot)
				float age = max(-along, 0.0) / max(v.z, 6.0);
				float t = along > 0.0 ? exp(-along / (0.35 * p.w + 6.0)) : exp(-age * 2.4) * cos(age * 8.0);
				float a = v.w * lk * vk * t;
				vec2 out_dir = (lat > 0.5 ? latv / lat : vec2(0.0)) * 0.8 + v.xy * 0.55;
				push += out_dir * a;
				shake += abs(a) * (along > 0.0 ? 1.0 : exp(-age * 1.5));
			}
			float pl = length(push);
			if (pl > 1.0) {
				push /= pl;
			}
			float hh = max(wp.y - o.y, 0.0);  // (this vertex's height up the tree)
			vec2 disp = push * hh * hf * 0.45 + vec2(sin(TIME * 13.0 + ph * 3.0 + UV.x * 5.0), cos(TIME * 11.0 + ph * 2.0)) * min(shake, 1.0) * hh * hf * 0.05;
			wp.xz += disp;
			wp.y -= dot(disp, disp) / max(2.0 * hh, 1.0);  // (bent, not stretched: the top comes down as it leans)
		}
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		NORMAL = mat3(VIEW_MATRIX) * wn;
		// a near card seen edge on thins to its painted core (CUSTOM0: its own facing, Props._pl_quad; the
		// lighting's normals are the crown's): no hard lines across the crown from its cards' edges
		vec3 cn = mat3(MODEL_MATRIX) * CUSTOM0.xyz;
		if (!far && dot(cn, cn) > 0.01) {
			v_edge = abs(dot(normalize(cn), normalize(cam - wp)));
		}
		float l = dot(wn, normalize(sun_dir)) * 0.5 + 0.5;
		vec3 light = mix(vec3(0.5, 0.58, 0.72), vec3(1.02, 0.97, 0.84), smoothstep(0.22, 0.95, l)) * mix(0.68, 1.04, hf);
		float shade = wx_cloud_shade(wxz.xz, normalize(sun_dir)) + wx_flash.w + wx_torch(wp + vec3(origin_xz.x, 0.0, origin_xz.y));
		v_col = COLOR.rgb * light * shade * light_tint * (1.0 - 0.25 * wet) * paint_k * (1.0 + 0.07 * gu * hf);
	}
}

void fragment() {
	vec4 t = texture(cards, UV);
	float h = style_hash(floor(FRAGCOORD.xy));
	float keep = v_far > 0.5 ? step(h, v_k - 0.001) * step(style_hash(floor(FRAGCOORD.xy) + 17.3), v_fade) : step(v_k, h);
	ALBEDO = t.rgb * v_col;
	if (v_dead > 0.01) {
		// scorched: the leaves browned and blackened in patches (by the card's own brushwork), the trunk
		// darker; a few leaves dropped where it's worst
		float green = step(t.r * 0.97, t.g) * step(t.b * 1.08, t.g);
		float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
		float patchy = smoothstep(0.25, 0.75, fract(lum * 7.3 + UV.x * 3.1));
		vec3 sc = mix(vec3(lum) * vec3(1.15, 0.92, 0.62), vec3(0.1, 0.085, 0.07), 0.45 * patchy);
		ALBEDO = mix(ALBEDO, sc * dot(v_col, vec3(0.33, 0.34, 0.33)) * 1.1, v_dead * mix(0.45, 0.85, green));
		t.a *= 1.0 - green * step(0.8, patchy) * smoothstep(0.6, 1.0, v_dead);
	}
	// (alpha scissor only: alpha to coverage costs an extra pass a batch. The mips soften the cut-out far
	// off, so the alpha is lifted with the mip level: far trees keep their body instead of thinning away.)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// (OpenGL has no textureQueryLod: the shader failed to compile, NDIV-38. The level from the UV's screen derivatives.)
	vec2 ts = vec2(textureSize(cards, 0));
	vec2 ddx = dFdx(UV) * ts;
	vec2 ddy = dFdy(UV) * ts;
	float mip = clamp(0.5 * log2(max(max(dot(ddx, ddx), dot(ddy, ddy)), 1e-8)), 0.0, log2(max(ts.x, ts.y)));
#else
	float mip = max(textureQueryLod(cards, UV).x, 0.0);
#endif
	ALPHA = t.a * (1.0 + 0.3 * mip) * keep * smoothstep(0.12, 0.5, v_edge);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
