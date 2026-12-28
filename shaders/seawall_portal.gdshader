// THE SEAWALL's BOX HANGAR from outside (scripts/seawall_hangar.gd; the Developer 2026-12-06: "tidy up the outside it
// curently looks very odd and artificial (the cliff face)"): the rock skirt round the mouth and the concrete of its portal
// frame and lip. Painted and lit as the ground is (shaders/terrain_pl.gdshader: its mountain rock mapped across the face at
// 60 / 200 m, the same texture, the same painted sun 0.35 + 0.75 n.l, the same light_tint and gamma), so the skirt reads as
// the hill's own rock in whatever light the mission has. `rock` 0: concrete, a tile laid flat in metres, weathered: runs
// down from its top edge, damp at its foot, toned to sit in the cliff.
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://shaders/seawall_hangar.gdshaderinc"

uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rock = 1.0;
uniform float tile_m = 14.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 suv0 = vec3(0.0, 1.0, 300.0);  // the face's own mapping, as the ground's: along the contour = x + y * local x; z: the floor's height
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.3);  // (world; SeawallHangar keeps these two level with the ground's)
uniform vec3 light_tint = vec3(1.0);
uniform float top_y = 37.0;
uniform float rock_k = 0.4;  // how much of the rock tile's own contrast shows  // (concrete: its top edge, where the runs start)
uniform float strata = 0.0;  // CLIFF STRATA (--cliff-strata, a trial, OFF by default: as the ground's, terrain_pl.gdshader cliff_strata)

varying vec3 lp;
varying vec3 ln;
varying vec3 wn;
varying vec4 vc;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vc = COLOR;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 c;
	vec3 nl = normalize(wn);
	float bk = 1.0;
	if (rock > 0.5) {
		// (the collar lit with the ground's own normal at its edge, its own faces only round the frame: no seam, no ledge
		// catching the sun white where the hillside is in shade; the Developer 2026-12-09: "needs blending more")
		bk = vc.a;
		vec3 gn = normalize(vc.rgb * 2.0 - 1.0);
		nl = normalize(mix(gn, nl, 0.5 * bk));
		vec2 suv = vec2(suv0.x + suv0.y * lp.x, -(suv0.z + lp.y));
		vec2 fw = fwidth(suv);
		float rf = smoothstep(0.04, 0.2, max(fw.x, fw.y) / 60.0 * 8.0);
		vec3 near = texture(tex, suv / 60.0).rgb;
		vec3 mid = texture(tex, vec2(suv.x / 200.0 + 0.37, suv.y / 170.0)).rgb;
		vec3 avg = textureLod(tex, vec2(0.5), 11.0).rgb;
		c = mix(mix(near, mid, 0.35), mix(avg, mid, 0.45), rf);
		// (the cliff here is drawn near flat by the ground's own paint: the outcrop's rock held close to its broad tone;
		// close to, a finer layer of the same rock)
		c = mix(avg, c, rock_k * (0.25 + 0.6 * bk));  // (toward its edge only the rock's broad tone: no pattern to seam against the ground's)
		vec3 fine = texture(tex, suv / 13.0 + 0.21).rgb;
		c *= mix(vec3(1.0), 0.75 + 0.5 * fine / max(avg, vec3(0.05)) * 0.5, (1.0 - smoothstep(0.0, 0.05, max(fw.x, fw.y) / 60.0 * 8.0)) * 0.5);
		// (gullies down the face: the cliff's own faint streaks)
		c *= 0.9 + 0.2 * hg_noise(vec2(suv.x / 7.0, suv.y / 90.0));
		c *= tint * mix(vec3(1.0), vec3(0.86, 0.9, 0.97), bk);  // (its own faces brighter in the sun than the ground's smooth slope: held to its tone)
		if (strata > 0.5) {
			// (CLIFF STRATA, as the ground's: ~6.5 m bands along the contour, each its own tone, wandering; a sunlit ledge
			// along each band's top, a dark line under it; broken cracks down the face; every line gone under a pixel)
			float s = suv.x;
			float wy = -suv.y;
			float h = wy + 9.0 * (hg_noise(vec2(s / 70.0, 0.3)) - 0.5) + 2.5 * hg_noise(vec2(s / 16.0, 7.1));
			float b = floor(h / 6.5);
			float t = fract(h / 6.5);
			float r = hg_hash(vec2(b, 3.1));
			vec3 tone = mix(vec3(0.8, 0.82, 0.86), vec3(1.22, 1.12, 0.96), r) * (0.92 + 0.16 * hg_hash(vec2(b, 9.7)));
			float aa = 1.0 - smoothstep(0.03, 0.14, fw.y / 6.5);
			float sunf = 0.55 + 0.45 * max(dot(nl, normalize(sun_dir)), 0.0);
			float ledge = smoothstep(0.8, 0.88, t) * (1.0 - smoothstep(0.95, 0.99, t));
			float under = 1.0 - smoothstep(0.0, 0.08, t);
			float u = s / 9.0 + 0.7 * hg_noise(vec2(s / 23.0, wy / 26.0));
			float ci = floor(u);
			float crack = (1.0 - smoothstep(0.0, 0.035 + 1.5 * fw.x / 9.0, abs(fract(u) - 0.5))) * step(0.62, hg_hash(vec2(ci, 1.3)))
				* smoothstep(0.5, 0.65, hg_noise(vec2(ci * 3.7, wy / 7.0))) * (1.0 - smoothstep(0.05, 0.2, fw.x / 9.0));
			c *= tone * (0.86 + 0.3 * hg_noise(vec2(s / 95.0, wy / 55.0))) * 1.08;
			c *= (1.0 + 0.32 * ledge * sunf * aa) * (1.0 - 0.3 * under * aa) * (1.0 - 0.32 * crack);
		}
	} else {
		vec2 uv = tri_uv(lp, n);
		c = hg_soft(tex, texture(tex, uv / tile_m).rgb, 0.7);
		c *= 0.75 + 0.4 * hg_fbm(uv / 9.0) * hg_fbm(uv / 23.0 + 4.0);
		if (abs(n.y) < 0.5) {
			// (weathered: dark runs down from the lintel's and jambs' tops, long and many, damp at the foot)
			float run = smoothstep(0.3, 0.75, hg_noise(vec2(uv.x / 1.4, 9.1))) * (0.45 + 0.55 * hg_noise(vec2(uv.x / 0.35, lp.y / 9.0)));
			c *= 1.0 - 0.6 * run * smoothstep(top_y - 30.0, top_y - 2.0, lp.y);
			c *= 1.0 - 0.35 * smoothstep(4.0, 0.0, lp.y - (top_y - 44.0)) * hg_noise(uv / 2.7);
		}
		// (its outer edges into the rock: dirtied and darkened toward the rock's tone over the last few metres)
		float ed = max(smoothstep(60.0, 70.0, abs(lp.x)), smoothstep(top_y - 6.0, top_y, lp.y));
		c = mix(c, c * vec3(0.55, 0.56, 0.58), ed * (0.6 + 0.4 * hg_noise(uv / 1.3)));
		c *= tint;
	}
	// (the launches' soot: a fan of dark streaks down the rock and the lip's face under the mouth, fading out and down)
	float fan = smoothstep(80.0, 50.0, abs(lp.x) - max(-lp.y, 0.0) * 0.35) * smoothstep(-55.0, -6.0, lp.y - 14.0 * hg_noise(vec2(lp.x / 11.0, 1.7))) * smoothstep(1.0, -2.5, lp.y) * smoothstep(0.0, 0.5, bk);
	if (fan > 0.001) {
		float st = 0.45 + 0.55 * hg_noise(vec2(lp.x / 1.7, lp.y / 30.0)) * hg_noise(vec2(lp.x / 9.0, 3.3));
		c *= 1.0 - 0.6 * fan * st;
	}
	float sun = max(dot(nl, normalize(sun_dir)), 0.0);
	ALBEDO = pow(clamp(c * (0.35 + 0.75 * sun) * light_tint, vec3(0.0), vec3(4.0)), vec3(2.2));
}
