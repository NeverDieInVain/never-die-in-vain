// Props, vehicles, emplacements, base buildings: the old flat vertex-colour (or one-colour)
// look with the project's surface detail on top, the way the BETA (swarm.gdshader) and the
// buildings (building.gdshader) carry theirs. scripts/prop_detail.gd makes the materials.
//
// Colour: the vertex colour (use_vc; vc_srgb: stored sRGB, as BaseMaterial3D's
// vertex_color_is_srgb) times `albedo`. Detail: one small greyscale tile (assets/props/detail_*.png,
// tools/bake_prop_detail.py: paint seams and rivets, grime runs, chips and scuffs / speckle,
// stains and pits / stones) projected per face in the mesh's own space on its dominant axis (one
// sample: these are flat-shaded boxes and prisms, no UVs), `tile` metres a repeat, divided by the
// tile's mean so the prop keeps its tone; a second, 7x bigger read of the shared armour noise
// breaks the repeat up. It fades to the plain colour by detail_far (nothing shimmers far off,
// and a far prop costs what it did). ground_dirt > 0: dust darkening the lowest metres (object
// space: only for meshes whose origin is on the ground). top_tex: the tile up-facing faces get
// (a hangar's concrete floor under its steel walls; the same tile as detail_tex by default). Per-vertex lighting (PS2-era), as before.

uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D top_tex : source_color, filter_linear_mipmap, repeat_enable;  // up-facing faces (floors, slabs, roofs)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // assets/tsf/armour_noise.png
uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vc = true;
uniform bool vc_srgb = false;
uniform float tile = 2.0;
uniform float mean = 0.75;
uniform float top_mean = 0.75;
uniform float amount = 1.0;
uniform float detail_far = 450.0;
uniform float roughness_v = 1.0;
uniform float metallic_v = 0.0;
uniform float ground_dirt = 0.0;
uniform bool ruts = false;  // a gravel lane (props.gd lane()): COLOR.a runs 0 -> 1 across it

varying float across;
varying vec3 opos;
varying vec3 onrm;
varying vec3 vcol;
varying float near_k;

#ifdef PAINTERLY
// PROPS STYLE PAINTERLY (scripts/props_style.gd): the props keep their own colours, painted over with
// the light and dark of the shared hand-painted set (props_pl.gdshaderinc) instead of the detail tiles:
// pl_layer by the material's kind (rough: cast concrete, metal: painted steel, wood: weathered boards),
// pl_layer_top on up-facing faces; vermilion faces (torii, the chimneys' bands) the shrine wood's.
// Soft warm / cool light (per pixel), and the dissolve at the end of a mesh's reach.
#include "res://shaders/props_pl.gdshaderinc"
uniform int pl_layer = -1;
uniform int pl_layer_top = -1;
uniform int pl_layer_side = -1;  // (the side faces' layer, if not pl_layer's)
varying flat vec2 pl_keep;
#endif

void vertex() {
	vec3 c = vec3(1.0);
	if (use_vc) {
		c = COLOR.rgb;
		if (vc_srgb) {
			c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
		}
	}
	vcol = c * albedo.rgb;
	across = COLOR.a;
	opos = VERTEX;
	onrm = NORMAL;
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	near_k = clamp(2.0 - 2.0 * d / detail_far, 0.0, 1.0) * amount;
	ROUGHNESS = roughness_v;  // (per-vertex lighting reads it here)
#ifdef PAINTERLY
	pl_keep = pl_fade_keep(CAMERA_POSITION_WORLD);
	if (pl_keep.x >= 1.0 || pl_keep.y <= 0.0) {
		VERTEX = vec3(0.0);
	}
#endif
}

void fragment() {
	vec3 col = vcol;
#ifdef PAINTERLY
	int pl = pl_layer;
	if (pl >= 0) {
		vec3 an = abs(onrm);
		vec2 p;
		bool top = an.y > an.x && an.y > an.z;
		if (top) {
			p = opos.xz;
			pl = (onrm.y > 0.0 && pl_layer_top >= 0) ? pl_layer_top : pl;
		} else if (an.x > an.z) {
			p = vec2(onrm.x > 0.0 ? -opos.z : opos.z, -opos.y);
		} else {
			p = vec2(onrm.z > 0.0 ? opos.x : -opos.x, -opos.y);
		}
		if (!top) {
			pl = pl_layer_side >= 0 ? pl_layer_side : pl;
			// timber-brown faces (poles, sheds, posts, revetments) the weathered boards
			float lc = pl_lum(col);
			if (col.r > col.g && col.g > col.b && col.r - col.b > 0.1 && lc < 0.42 && col.b < col.r * 0.75) {
				pl = L_BOARDS;
			}
		}
		if (col.r > 0.3 && col.g < col.r * 0.42 && col.b < col.r * 0.36) {
			pl = L_VERMILION;
		}
		vec3 tc = texture(pl_tex, vec3(p / PL_TILE[pl], float(pl))).rgb / PL_MEAN[pl];
		col *= mix(vec3(pl_lum(tc)), tc, 0.3);
		// a painted wash: soft light and dark a few metres across
		float wash = texture(noise_tex, p / 9.0 + vec2(0.37, 0.71)).r;
		col *= 0.9 + 0.2 * wash;
		if (ground_dirt > 0.0) {
			col *= mix(0.8, 1.0, smoothstep(0.0, ground_dirt, opos.y));
		}
		col = mix(vec3(pl_lum(col)), col, 0.8) * vec3(1.03, 1.0, 0.95);  // (the painting's natural colour)
	} else if (near_k > 0.0) {
#else
	if (near_k > 0.0) {
#endif
		vec3 an = abs(onrm);
		vec2 p;
		bool top = an.y > an.x && an.y > an.z;
		if (top) {
			p = opos.xz;
		} else if (an.x > an.z) {
			p = vec2(onrm.x > 0.0 ? -opos.z : opos.z, -opos.y);
		} else {
			p = vec2(onrm.z > 0.0 ? opos.x : -opos.x, -opos.y);
		}
		float dt = (top && onrm.y > 0.0) ? texture(top_tex, p / tile).r * (mean / top_mean) : texture(detail_tex, p / tile).r;
		float big = texture(noise_tex, p / (tile * 7.0) + vec2(0.37, 0.71)).r;
		float m = (dt / mean) * (0.88 + 0.24 * big);
		if (ground_dirt > 0.0) {
			m *= mix(0.72, 1.0, smoothstep(0.0, ground_dirt, opos.y));
		}
		col *= mix(1.0, m, near_k);
	}
	if (ruts) {
		float r = max(1.0 - abs(across - 0.29) / 0.075, 0.0) + max(1.0 - abs(across - 0.71) / 0.075, 0.0);
		float verge = 1.0 - smoothstep(0.0, 0.1, min(across, 1.0 - across));
		col *= 1.0 - 0.2 * r * r;  // two wheel ruts
		col *= 1.0 + 0.06 * (1.0 - abs(across - 0.5) * 4.0) * step(abs(across - 0.5), 0.25);  // the crown between them
		col = mix(col, col * vec3(0.72, 0.82, 0.6), verge * 0.7);  // grass creeping in at the edges
	}
#ifdef PAINTERLY
	if (pl_dropped(pl_keep, FRAGCOORD.xy)) {
		discard;
	}
#endif
	ALBEDO = col;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
}
