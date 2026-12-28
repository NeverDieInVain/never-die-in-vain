// THE HIVE'S GROUND (a zone with a "hive" block: data/zones/hive.json, docs/maps/hive_plan.md). Terrain.set_zone sets
// zone_barren (height.gdshaderinc): x 1 on such a zone, yz the monument's centre (world x, z), w the crater rim's
// radius, and hive_paint (tools/gen_hive.gd's paint: R worn lanes and trails, G scorch, B churned rock, A the army's
// ground; a 1x1 black image elsewhere). Both terrain shaders (CLASSIC and PAINTERLY) paint it instead of their own
// ground: no grass, no fields, no forest. Bare rock mined down to bedrock, the way a machine would leave it:
//   the beds       each bench of the open pit (16 m a step) its own rock bed: ochre, grey, rust-brown, pale
//                  limestone, in turn by height (the strata read across the whole plain, not just on the cut faces),
//                  under a broad regional drift between warm and cold rock
//   the passes     the plain cut in long straight swaths (~70 m), each a shade apart, their direction turning slowly
//                  over the map (the strip-mining passes, read from the air as a regular pattern)
//   the cuts       banded strata on every cut face (bench risers, quarry benches, buttes, the crater's steps, the
//                  beds' banks, the trenches), and darker than the benches: the relief shows through the haze
//   the paint      the haul lanes and the BETA's trails pale and worn smooth, the old battlefields and the gates'
//                  mouths scorched black, churned rubble round the gates and in the trenches, the army's tracked
//                  earth on its pads, firebases and lines
//   bedrock, spoil (phase 3e) broad patches of bare, cracked bedrock; scattered lumps of spoil; up close, wind
//                  ripples and grain in the dust across the whole plain; the palette warm tan, ochre and brown
//   the crater     the bowl's tan dust swept into fine spiral streaks out from the monument's foot, over the lip
//                  and down the apron (phase 3, after the Developer's reference)
// Fine detail fades with the pixel's footprint (fwidth): no moire at range. Display (sRGB) terms, as the callers.
global uniform sampler2D hive_paint;
// (THE NAVAL HIVE, the Developer 2026-11-03: "it currently looks a bit soil rather than bedrock, too brown"): a zone's
// hive "ground_tone" (Terrain.set_zone): x how far the plain's warm tans go to weathered bedrock greys (0: THE HIVE as
// it was), the warm dust kept in the hollows and grooves, on the strand and (half) in the crater's swept bowl.
global uniform vec4 hive_tone;

// THE SLATE GROUND (a zone's hive "ground_slate", hive_tone.y; BEACHHEAD's coast, the Developer 2026-11-15: "very brown ...
// hard to really see the beta against it", then a reference: "greys and muted browns ... nothing that reads as muddy
// brown", "do a full revamp of the floor look, try and match the reference image"). Instead of the warm quarry paint:
//   the plates    the plain a pavement of broken slate slabs at two sizes (~28 m and ~8 m, a little stretched along the
//                 mining passes), each its own grey and faintly tilted (one edge lit, one shaded: they read as raised
//                 plates), dark cracks between them with dust settled along their edges
//   the dust      muted grey-beige dust and gravel in broad drifts, the hollows, the worn lanes, the strand and the
//                 crater's swept bowl; pebbly up close
//   the faces     cut faces in layered courses of darker and lighter grey, darker than the shelves
//   the colour    (the Developer: "more beige dust and any tricks for getting a bit of color in there ... its suppose to be
//                 desolate") all from the ground's own minerals, muted: the slabs a cool blue-grey against the warm dust;
//                 some slabs ochre- or rust-stained, rust bleeding from their cracks; ochre and iron-red courses in the cut
//                 faces; a burnt-umber ring round the scorch; near the Hive a faint verdigris in the cracks (its residue)
// The plates fade with the pixel's footprint (fwidth); each size is skipped where a pixel spans it.
// GPT's top-down tiles at their real size (tools/make_hive_ground_tiles.py; TerrainView binds them on a slate zone and sets
// hive_tex_on): the slate 8 m a tile, the dust and gravel 3 m; each divided by its mean, so it adds detail and keeps the
// ground's own tone (the mips settle to 1 with distance)
uniform sampler2D hive_slate_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hive_dust_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float hive_tex_on = 0.0;
uniform float hive_face_on = 1.0;  // (THE CUT FACES' STONE: 0 with --no-hive-stone, the look before it, to measure against)
const vec3 HIVE_SLATE_MEAN = vec3(0.396, 0.412, 0.436);
const vec3 HIVE_DUST_MEAN = vec3(0.626, 0.623, 0.604);

vec2 hs_hash2(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

// x the edge distance (F2 - F1, cell units), y the cell's hash, zw the offset to the cell's centre (cell units)
vec4 hs_plates(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 c1 = vec2(0.0);
	vec2 id1 = n;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + 0.15 + 0.7 * hs_hash2(n + g) - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				c1 = r;
				id1 = n + g;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec4(sqrt(d2) - sqrt(d1), fract(sin(dot(id1, vec2(41.3, 289.1))) * 15731.743), c1);
}

vec3 hive_slate(vec2 p, float wy, float slope, float cavity, float m1, float m2, float fw, vec4 hp, float h1, float near,
		float bedrock, float cracks, float band, float streak, float bowl, float reach) {
	vec3 rock_dk = vec3(0.33, 0.36, 0.40);
	vec3 rock_lt = vec3(0.60, 0.62, 0.65);
	vec3 dust = vec3(0.63, 0.60, 0.54);
	vec3 ochre = vec3(0.70, 0.56, 0.34);
	vec3 rust = vec3(0.58, 0.34, 0.22);
	vec3 crack_c = vec3(0.15, 0.15, 0.16);
	// regional: darker and paler slate in broad sweeps
	float reg = smoothstep(0.2, 0.8, m1 * 0.55 + 0.45 * style_vnoise(p / 260.0 + 2.3));
	vec3 col = mix(rock_dk, rock_lt, reg);
	col *= 0.9 + 0.2 * style_vnoise(p / 45.0 + 9.1);
	col *= 0.9 + 0.2 * mix(0.5, style_vnoise(p / 12.0 + 3.3), 1.0 - smoothstep(2.0, 6.0, fw));  // (stains, weathering)
	// the plates, stretched a little along the passes (their direction turning over the map, as the passes)
	float ang = floor(m1 * 5.0) * 0.73 + 0.3;
	vec2 q = vec2(dot(p, vec2(cos(ang), sin(ang))), dot(p, vec2(-sin(ang), cos(ang))));
	vec2 qs = q * vec2(0.75, 1.0);
	// THE CUT FACES' STONE (the Developer 2026-12-14: "proper textures"): the tiles and plates lie flat on the map, so on steep
	// ground they smeared down the face and only the courses were left, ruled stripes. There the slate tile is laid on the face
	// itself (from the side, by which way it looks), and the plates fade out. Only steep ground pays for it.
	float steep = smoothstep(0.07, 0.26, slope) * hive_tex_on * hive_face_on;
	vec3 wdx = vec3(dFdx(p.x), dFdx(wy), dFdx(p.y));
	vec3 wdy = vec3(dFdy(p.x), dFdy(wy), dFdy(p.y));
	float edge_dust = 0.0;
	float stain = 0.0;
	float stain_id = 0.0;
	float crack0 = 0.0;
	for (int k = 0; k < 3; k++) {
		float sz = k == 0 ? 28.0 : (k == 1 ? 8.0 : 2.6);
		float fade = 1.0 - smoothstep(k == 0 ? 3.0 : (k == 1 ? 0.8 : 0.25), k == 0 ? 10.0 : (k == 1 ? 2.6 : 0.8), fw);
		fade *= 1.0 - 0.85 * steep;
		fade *= k == 2 ? 1.0 - 0.75 * hive_tex_on : 1.0;  // (the finest fragments: the slate tile's own when it's bound)
		if (fade <= 0.0) {
			continue;
		}
		vec4 v = hs_plates(qs / sz + vec2(17.3, 5.1) * float(k));
		float tone = k == 2 ? 0.93 + 0.14 * v.y : (k == 0 ? 0.74 + 0.52 * v.y : 0.82 + 0.36 * v.y);
		vec2 tdir = vec2(cos(v.y * 40.0), sin(v.y * 40.0));
		float tilt = 1.0 + (k == 0 ? 0.30 : (k == 1 ? 0.22 : 0.12)) * dot(v.zw, tdir);
		col *= mix(1.0, tone * tilt, fade);
		float w = max((k == 0 ? 0.6 : (k == 1 ? 0.25 : 0.06)) / sz, fw / sz * 0.9);
		float cr = 1.0 - smoothstep(0.0, w, v.x);
		edge_dust = max(edge_dust, (1.0 - smoothstep(w, w * 5.0, v.x)) * fade);
		col = mix(col, crack_c, cr * fade * (k == 0 ? 0.9 : (k == 1 ? 0.75 : 0.45)));
		// a lit lip beside the crack: the plate's raised edge
		col *= 1.0 + (k == 2 ? 0.06 : 0.18) * fade * (smoothstep(w, w * 2.0, v.x) - smoothstep(w * 2.0, w * 4.0, v.x));
		if (k == 0) {
			stain = step(0.84, v.y) * fade;
			stain_id = v.y;
			crack0 = (1.0 - smoothstep(w, w * 9.0, v.x)) * fade;
		}
		if (k == 2 && v.y > 0.86) {
			// loose stones: a few of the small fragments lifted, a lit top and a dark rim
			float st = fade * (1.0 - smoothstep(0.25, 0.8, fw));
			col *= 1.0 + st * (0.18 + 0.3 * dot(v.zw, vec2(-0.6, -0.8)));
			col = mix(col, crack_c, st * (1.0 - smoothstep(0.0, 0.12, v.x)) * 0.8);
		}
	}
	// the slate tile over the plates: two samples (8 m, and 19 m turned), so it never reads as a repeat
	vec2 dpx = dFdx(p);
	vec2 dpy = dFdy(p);
	vec3 dust_det = vec3(1.0);
	if (hive_tex_on > 0.0) {
		mat2 rt = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
		vec3 s1 = textureGrad(hive_slate_tex, p / 8.0, dpx / 8.0, dpy / 8.0).rgb / HIVE_SLATE_MEAN;
		vec3 s2 = textureGrad(hive_slate_tex, rt * p / 19.0 + 0.37, rt * dpx / 19.0, rt * dpy / 19.0).rgb / HIVE_SLATE_MEAN;
		if (steep > 0.0) {
			vec3 fnr = abs(cross(wdx, wdy));
			vec2 sw = pow(fnr.xz / max(fnr.x + fnr.z, 1e-6), vec2(3.0));
			sw /= sw.x + sw.y;
			vec2 sa = vec2(p.y, -wy);
			vec2 sb = vec2(p.x, -wy);
			vec2 sax = vec2(wdx.z, -wdx.y);
			vec2 say = vec2(wdy.z, -wdy.y);
			vec2 sbx = vec2(wdx.x, -wdx.y);
			vec2 sby = vec2(wdy.x, -wdy.y);
			vec3 f1 = (textureGrad(hive_slate_tex, sa / 11.0, sax / 11.0, say / 11.0).rgb * sw.x
				+ textureGrad(hive_slate_tex, sb / 11.0, sbx / 11.0, sby / 11.0).rgb * sw.y) / HIVE_SLATE_MEAN;
			vec3 f2 = (textureGrad(hive_slate_tex, rt * sa / 47.0 + 0.21, rt * sax / 47.0, rt * say / 47.0).rgb * sw.x
				+ textureGrad(hive_slate_tex, rt * sb / 47.0 + 0.21, rt * sbx / 47.0, rt * sby / 47.0).rgb * sw.y) / HIVE_SLATE_MEAN;
			s1 = mix(s1, f1 * mix(vec3(1.0), f2, 0.75), steep);
			s2 = mix(s2, vec3(1.0), steep);
		}
		col *= mix(vec3(1.0), s1 * mix(vec3(1.0), s2, 0.35), hive_tex_on * 0.9);
		vec3 g1 = textureGrad(hive_dust_tex, p / 3.0, dpx / 3.0, dpy / 3.0).rgb / HIVE_DUST_MEAN;
		vec3 g2 = textureGrad(hive_dust_tex, rt * p / 11.0 + 0.61, rt * dpx / 11.0, rt * dpy / 11.0).rgb / HIVE_DUST_MEAN;
		// (its brightness only, softened: at a low angle the 3 m tile's own colour and blotches read as a brown checker)
		float gl = dot(mix(g1, g2, 0.45), vec3(0.32, 0.5, 0.18));
		dust_det = vec3(mix(1.0, gl, 0.6 * hive_tex_on));
	}
	// some plates ochre- or rust-stained (mottled), the stain bleeding out of their cracks
	vec3 stain_c = stain_id > 0.93 ? rust : ochre;
	float mot = 0.6 + 0.4 * style_vnoise(p / 5.0 + 6.1);
	col = mix(col, stain_c * (0.85 + 0.3 * h1), stain * 0.42 * mot);
	col = mix(col, rust * 0.8, crack0 * 0.3 * step(0.7, stain_id) * (1.0 - stain));
	// near the Hive: a faint verdigris in the cracks and hollows (its residue)
	col = mix(col, vec3(0.30, 0.42, 0.38), max(crack0, clamp(cavity * 2.0, 0.0, 1.0)) * reach * 0.25);
	// the dust: broad drifts, the hollows, the worn lanes, the crack edges, the strand, the crater's swept bowl
	float dm = smoothstep(0.4, 0.75, style_vnoise(p / 95.0 + 4.4) * 0.5 + style_vnoise(p / 31.0 + 8.8) * 0.2 + m2 * 0.3);
	dm = max(dm, clamp(cavity * 2.5, 0.0, 0.8));
	dm = max(dm, clamp(hp.r, 0.0, 1.0) * 0.75);
	dm = max(dm, (1.0 - smoothstep(1.5, 8.0, wy)) * (0.4 + 0.4 * style_vnoise(p / 23.0)));  // (the strand: dust in drifts, the slabs showing between)
	dm = max(dm, max(bowl * 0.75, reach * 0.4));
	dm = max(dm, edge_dust * 0.55);
	dm *= 1.0 - 0.65 * steep;  // (no dust lies on a cut face: its stone shows)
	vec3 dcol = dust * (0.9 + 0.2 * style_vnoise(p / 7.0 + 1.7)) * dust_det;
	col = mix(col, dcol, clamp(dm, 0.0, 0.85));
	// gravel up close: pebbles darker and paler in the dust and on the plates
	vec2 gc = floor(p / 0.55);
	float gh = fract(sin(dot(gc, vec2(12.9898, 78.233))) * 43758.5453);
	float peb = (step(0.82, gh) * -0.22 + step(gh, 0.08) * 0.14) * (0.4 + 0.6 * dm);
	col *= 1.0 + near * (peb * (1.0 - hive_tex_on) + 0.1 * (h1 - 0.5));  // (square cells: off when the dust tile's real gravel is bound)
	// bare bedrock: darker, cracked
	col = mix(col, col * 0.84, bedrock * 0.6);
	col *= 1.0 - 0.45 * cracks;
	// the paint: churned rubble darker, the army's tracked ground, the scorch near black
	col = mix(col, vec3(0.30, 0.30, 0.31) * (0.85 + 0.3 * h1), hp.b * 0.5);
	col = mix(col, vec3(0.42, 0.41, 0.38), hp.a * 0.6);
	float burn = clamp(hp.g * (0.55 + 0.7 * m2), 0.0, 0.88) * (1.0 - 0.6 * steep);  // (the scorch is the mouth's floor's: the hill over it only smoked)
	col = mix(col, vec3(0.40, 0.27, 0.19) * (0.85 + 0.3 * h1), smoothstep(0.05, 0.3, burn) * (1.0 - smoothstep(0.35, 0.7, burn)) * 0.55);  // (the burnt-umber ring)
	col = mix(col, vec3(0.10, 0.10, 0.10), smoothstep(0.3, 0.88, burn) * 0.88);
	// the cut faces: layered courses, darker than the shelves. (The Developer 2026-11-17, HIVE BEACH: "terrain here very
	// striated": hard 3.4 m bands on steep ground aliased into contour stripes and moire from any distance.) Now ~6 m
	// courses, wavy (warped by broad noise, so no ruled contour lines), each edge anti-aliased by how many metres of
	// height a pixel spans and faded to its mean once a course is under ~2 px; the slate's own colour and grain kept
	// under them, the courses only a tone on it.
	float swy = wy + 7.0 * style_vnoise(p / 55.0 + 3.1) + 2.5 * style_vnoise(p / 13.0 + 8.4);
	float cw = 6.2;
	float cb = fwidth(swy) / cw;  // (courses a pixel)
	float sharp = 1.0 - smoothstep(0.15, 0.5, cb);
	float tri = abs(fract(swy / cw + 0.25 * m2) - 0.5) * 2.0;
	float sq = mix(0.5, smoothstep(0.5 - 0.5 * min(cb * 2.0, 1.0) - 0.08, 0.5 + 0.5 * min(cb * 2.0, 1.0) + 0.08, tri), sharp);
	vec3 strata = col * mix(mix(0.62, 0.95, sq), mix(0.80, 0.92, sq), hive_tex_on * hive_face_on) * (0.94 + 0.12 * h1);  // (faint over the face's own stone)
	float course = fract(sin(floor(swy / cw + 0.25 * m2) * 61.7 + 2.9) * 4375.85);  // (some courses mineral-coloured)
	strata = mix(strata, (course > 0.86 ? rust : ochre) * mix(0.55, 0.8, sq) * (0.9 + 0.2 * h1), step(0.72, course) * mix(0.45, 0.16, hive_tex_on * hive_face_on) * sharp);
	col = mix(col, strata, smoothstep(0.1, 0.28, slope));
	col *= 1.0 - 0.25 * smoothstep(0.06, 0.35, slope);
	// the hollows darker
	col *= 1.0 - 0.3 * clamp(cavity * 2.0, 0.0, 1.0);
	// the crater's swept streaks
	col *= 1.0 - 0.15 * streak;  // (halved 2026-11-17 with the grooves' relief: "terrain here very striated")
	return col;
}

#include "res://shaders/ashfall_ground.gdshaderinc"

vec3 hive_ground(vec2 p, float wy, float slope, float cavity, float m1, float m2) {
	float fw = length(fwidth(p));  // metres a pixel
	if (hive_tone.z > 0.0 && length(p)>590.) {
		return ashfall_streets(p,fw,texture(hive_paint, ((p + T_HALF) / T_CELL + 0.5) / T_N),hive_tone.z);
	}
	// (phase 3e: warm tan, ochre and brown, toward the Developer's reference; was a cold grey-beige)
	vec3 rock = vec3(0.47, 0.39, 0.30);
	vec3 spoil = vec3(0.58, 0.47, 0.34);
	vec3 slab = vec3(0.35, 0.30, 0.25);
	vec3 dark = vec3(0.21, 0.17, 0.14);
	// (a 3 m grain: smooth value noise, settling to its mean where a pixel spans a cell. Was a hard-edged hash per 3 m
	// square, which read as a blocky checker on the bluff and inside the bedrock's cracks, the Developer 2026-11-04)
	float h1 = mix(0.5, style_vnoise(p / 3.0), 1.0 - smoothstep(0.6, 1.5, fw));
	float near = 1.0 - smoothstep(1.0, 4.0, fw);
	vec4 hp = texture(hive_paint, ((p + T_HALF) / T_CELL + 0.5) / T_N);
	vec3 col = mix(rock, spoil, 0.6 * smoothstep(0.4, 0.85, m1 * 0.55 + m2 * 0.45));
	col = mix(col, slab, smoothstep(0.6, 0.8, 1.0 - m1) * 0.35);
	// The beds: each bench's rock (by height, a little ragged), and the regional drift.
	float lvl = floor((wy - 279.0) / 16.0 + 0.2 * (m2 - 0.5));
	float hl = fract(sin(lvl * 47.13 + 1.7) * 3758.5453);
	vec3 bed = hl < 0.25 ? vec3(1.18, 1.02, 0.80) : (hl < 0.5 ? vec3(0.92, 0.95, 1.0) : (hl < 0.75 ? vec3(1.06, 0.90, 0.80) : vec3(1.22, 1.16, 1.04)));
	col *= mix(vec3(1.0), bed, 0.55);
	float reg = smoothstep(0.3, 0.7, m1 * 0.5 + 0.5 * sin(p.x / 5300.0 + 1.3) * cos(p.y / 4100.0 - 0.4));
	col *= mix(vec3(1.07, 0.97, 0.86), vec3(0.93, 0.92, 0.92), reg);
	// The passes: straight swaths, alternating a few per cent in tone, a thin dark kerf between them.
	float ang = floor(m1 * 5.0) * 0.73 + 0.3;  // (one direction per mining panel: the panels follow the macro noise)
	float u = dot(p, vec2(cos(ang), sin(ang))) / 70.0;
	float pass_id = floor(u);
	float tone = fract(sin(pass_id * 91.7 + 3.1) * 4375.85);
	col *= 0.92 + 0.12 * tone;
	float kerf = 1.0 - smoothstep(0.0, max(0.02, fw / 70.0 * 1.5), min(fract(u), 1.0 - fract(u)));
	col *= 1.0 - 0.1 * kerf * (1.0 - smoothstep(4.0, 12.0, fw));
	// Grain and fine scratches along the pass, near only.
	col *= 1.0 + (0.08 * h1 - 0.04) * near;
	float sc = sin(dot(p, vec2(-sin(ang), cos(ang))) / 1.3 + h1 * 2.0);
	col *= 1.0 + 0.035 * sc * near;
	// The paint: worn lanes and trails (pale, smooth), churned rubble, the army's tracked earth, then the scorch.
	col = mix(col, vec3(0.70, 0.61, 0.48) * (0.96 + 0.08 * h1), clamp(hp.r, 0.0, 1.0) * 0.62);  // (lanes, trails, the craters' ejecta)
	col = mix(col, vec3(0.36, 0.29, 0.23), hp.b * 0.45);
	col *= 1.0 - hp.b * (0.12 + 0.3 * h1) * (0.4 + 0.6 * near);
	float tracks = 0.5 + 0.5 * sin(dot(p, vec2(0.6, 0.8)) / 3.1) * sin(dot(p, vec2(-0.8, 0.6)) / 5.3);
	col = mix(col, vec3(0.45, 0.40, 0.31) * (0.9 + 0.15 * tracks * near), hp.a * 0.75);
	float burn = hp.g * (0.55 + 0.7 * m2) * (0.85 + 0.3 * h1);
	col = mix(col, vec3(0.12, 0.11, 0.10), clamp(burn, 0.0, 0.88));
	// (phase 3e) Exposed bedrock: broad patches where the dust has blown off the planed rock, darker and greyer, cracked
	// up close; and scattered spoil: lumps of broken rock lying about, darker and paler, mid range and in
	float bp = 0.5 + 0.5 * sin(p.x / 610.0 + 2.0 * sin(p.y / 870.0)) * sin(p.y / 530.0 + 1.7 * sin(p.x / 760.0));
	float bedrock = smoothstep(0.6, 0.74, bp * 0.7 + m1 * 0.3);
	// (the cracks: two families, wandering and each broken into runs by its own noise, so they never close into a grid of
	// squares, the Developer 2026-11-04: "squares on the ground"; only where there is bedrock and up close)
	float cracks = 0.0;
	if (bedrock > 0.0 && fw < 2.0) {
		vec2 pw = p + 7.0 * vec2(style_vnoise(p / 19.0), style_vnoise(p / 19.0 + 5.2)) - 3.5;
		float crk = abs(fract(dot(pw, vec2(0.071, 0.043)) + 0.35 * sin(p.y * 0.031 + p.x * 0.017)) - 0.5);
		float crk2 = abs(fract(dot(pw, vec2(-0.052, 0.083)) + 0.3 * sin(p.x * 0.027)) - 0.5);
		float run1 = smoothstep(0.5, 0.62, style_vnoise(p / 8.0 + 1.3));
		float run2 = smoothstep(0.5, 0.62, style_vnoise(p / 8.0 + 7.9));
		float cw = 0.02 + 0.03 * fw;
		cracks = max((1.0 - smoothstep(0.0, cw, crk)) * run1, (1.0 - smoothstep(0.0, cw, crk2)) * run2) * (1.0 - smoothstep(0.6, 2.0, fw));
	}
	col = mix(col, vec3(0.28, 0.25, 0.22) * (0.88 + 0.24 * h1) * (1.0 - 0.35 * cracks), bedrock * 0.75);
	// (spoil: one lump in some of the 13 m cells, jittered, its size varying, a dark lump with a pale lit side; no grid)
	vec2 sc11 = floor(p / 13.0);
	float sh = fract(sin(dot(sc11, vec2(127.1, 311.7))) * 43758.5453);
	vec2 so = vec2(fract(sh * 13.7), fract(sh * 71.3)) - 0.5;
	vec2 lp = fract(p / 13.0) - 0.5 - so * 0.6;
	float lr = 0.05 + 0.14 * fract(sh * 5.31);
	float lump = 1.0 - smoothstep(lr * 0.6, lr, length(lp));
	float smid = 1.0 - smoothstep(1.5, 5.0, fw);
	float spd = smoothstep(0.45, 0.75, m2 * 0.6 + bp * 0.4) * (1.0 - bedrock * 0.5) * step(0.72, fract(sh * 3.77));
	col *= 1.0 - lump * spd * smid * (0.16 - 0.3 * clamp(lp.y / max(lr, 0.01), -0.5, 0.5));
	// Cut faces: strata, banded by height (a few metres each), lighter and darker courses.
	float band = fract(wy / 3.4 + 0.25 * m2);
	vec3 strata = mix(vec3(0.30, 0.24, 0.19), vec3(0.6, 0.5, 0.38), step(0.5, band)) * (0.92 + 0.16 * h1) * mix(vec3(1.0), bed, 0.5);
	col = mix(col, strata, smoothstep(0.08, 0.2, slope));
	col *= 1.0 - 0.5 * smoothstep(0.06, 0.35, slope);  // (the cut faces read darker than the benches: the relief shows through the haze)
	// Hollows darker (the bench toes, the haul lanes, the gates' throats), crests a touch paler.
	col = mix(col, dark, clamp(cavity * 2.2, 0.0, 0.65));
	col *= 1.0 + 0.1 * clamp(-cavity * 2.0, 0.0, 1.0);
	// Round the monument (phase 3, the Developer's reference): the bowl's dusty tan-brown ground, swept into fine
	// streaks streaming out from the foot along the same spiral as the baked grooves (tools/gen_hive.gd _grooves:
	// swirl 0.32 per e-fold from the floor's edge, 0.389 of the rim's radius), over the lip and fading down the apron.
	vec2 d = p - zone_barren.yz;
	float r = length(d);
	float th = atan(d.x, -d.y);
	float rw = zone_barren.w;
	float phi = th + 0.32 * log(max(r, 100.0) / (0.389 * rw));
	float reach = 1.0 - smoothstep(rw * 1.0, rw * 2.4, r);
	float bowl = 1.0 - smoothstep(rw * 0.98, rw * 1.12, r);
	col = mix(col, vec3(0.53, 0.39, 0.25) * (0.94 + 0.12 * h1), max(bowl * 0.7, reach * 0.45));  // (phase 3b: warmer, browner)
	float sp1 = 6.2832 * r / 150.0;  // (metres between streaks: they fade where a pixel spans them)
	float sp2 = 6.2832 * r / 420.0;
	float wv = 0.9 * sin(r / 330.0 + 3.0 * th) + 0.5 * sin(r / 170.0 - 5.0 * th);  // (a slow wander, no fine noise: it would ring)
	float s1 = pow(abs(sin(phi * 75.0 + wv)), 3.0) * (1.0 - smoothstep(0.25, 0.6, fw / sp1));
	float s2 = pow(abs(sin(phi * 210.0 + 1.6 * wv)), 4.0) * (1.0 - smoothstep(0.25, 0.6, fw / sp2));
	float streak = (0.7 * s1 + 0.45 * s2) * reach * (0.6 + 0.4 * smoothstep(-0.2, 0.5, sin(4.0 * th + 0.7)));
	col *= 1.0 - 0.32 * streak;
	col = mix(col, vec3(0.64, 0.52, 0.37), 0.2 * reach * (1.0 - s1) * bowl);
	// (phase 3c) up close, the swept dust textured: wind ripples (~2.6 m) across the streaks, crests wandering, a
	// broad mottle of paler and darker drifts (~25 m) and a fine pebbly grain; all faded by the pixel's footprint
	float rnear = (1.0 - smoothstep(0.35, 1.1, fw)) * reach;
	float rmid = (1.0 - smoothstep(3.0, 9.0, fw)) * reach;
	float rw2 = sin(phi * 900.0) * 1.6 + sin(dot(p, vec2(0.031, 0.047))) * 2.0;
	float rip = sin(r / 2.6 * 6.2832 + rw2);
	float g07 = style_vnoise(p / 0.7);  // (smooth, not a hard 0.7 m square: pixel blocks up close)
	col *= 1.0 + rnear * (0.09 * rip + 0.1 * g07 - 0.05);
	float drift = sin(p.x / 23.0 + 1.3 * sin(p.y / 41.0)) * sin(p.y / 29.0 + 1.1 * sin(p.x / 37.0));
	col *= 1.0 + 0.08 * drift * rmid;
	// (phase 3e) Up close across the whole plain (as in the bowl): wind ripples in the dust (~2.4 m, crests along the
	// wind), a pebbly grain, none on the bare bedrock; faded by the pixel's footprint
	float pnear = (1.0 - smoothstep(0.35, 1.1, fw)) * (1.0 - reach);
	float prip = sin(dot(p, vec2(0.6, 0.8)) / 2.4 * 6.2832 + 1.5 * sin(dot(p, vec2(-0.8, 0.6)) / 17.0));
	float pg = g07;
	col *= 1.0 + pnear * (0.045 * prip * (1.0 - bedrock) * (1.0 - smoothstep(0.1, 0.3, slope)) + 0.1 * pg - 0.05);
	if (hive_tone.z > 0.0) {
		// A ragged apron. The same slate at both sides of the blend, even looking straight down.
		float radius = length(p);
		float jag = (style_vnoise(p/96.)-.5)*165.0 + (style_vnoise(p/24.)-.5)*46.0;
		jag += sin(atan(p.y,p.x)*17.+radius*.021)*22.;
		float urban = smoothstep(235.,450.,radius+jag);
		vec3 floor_col = hive_slate(p,wy,slope,cavity,m1,m2,fw,hp,h1,near,bedrock,cracks,band,streak,bowl,reach);
		floor_col *= .66 + .26*style_vnoise(p*.03) + .10*smoothstep(54.,130.,radius);
		return mix(floor_col, ashfall_streets(p,fw,hp,hive_tone.z),urban);
	}
	if (hive_tone.y > 0.0) {
		return hive_slate(p, wy, slope, cavity, m1, m2, fw, hp, h1, near, bedrock, cracks, band, streak, bowl, reach);
	}
	if (hive_tone.x > 0.0) {
		// weathered bedrock: the tone kept, the hue to a cool slate / ash grey (slate where darker, ash where lit),
		// the cut faces' courses darker
		float lum = dot(col, vec3(0.32, 0.5, 0.18));
		vec3 grey = mix(vec3(0.86, 0.92, 1.0), vec3(1.0, 0.99, 0.95), smoothstep(0.25, 0.5, lum)) * lum * 1.04;
		grey *= 1.0 - 0.18 * smoothstep(0.08, 0.3, slope);
		float keep_warm = max(clamp(cavity * 3.0, 0.0, 0.55), hp.r * 0.4);  // (dust in the hollows, the worn lanes)
		keep_warm = max(keep_warm, 1.0 - smoothstep(1.5, 6.0, wy));  // (the strand)
		keep_warm = max(keep_warm, 0.5 * max(bowl, reach * 0.6));  // (the crater's swept dust, half)
		col = mix(col, grey, hive_tone.x * (1.0 - keep_warm));
	}
	return col;
}

// The dust layer: the low air over the plain thick with the quarry's dust, the ground fading into a warm haze with
// distance (dist: m from the camera), thinning with height above the plain (wy): the monument and the high benches
// stand up out of it. A LAYER: looked down through from high up (cam_y, the camera's height) there is less of it in
// the way. Mixed into the ground's colour before its light (both terrain shaders), on top of the scene's own fog.
vec3 hive_dust(vec3 col, float dist, float wy, float cam_y) {
	float k = (1.0 - exp(-dist / 9000.0)) * (1.0 - smoothstep(300.0, 560.0, wy));
	k *= 1.0 - 0.75 * smoothstep(80.0, 900.0, cam_y - wy);
	vec3 haze = mix(vec3(0.68, 0.56, 0.42), vec3(0.62, 0.60, 0.57), hive_tone.x * 0.7);  // (3e: warm dust; greyer on a grey zone)
	haze = mix(haze, vec3(0.64, 0.64, 0.64), hive_tone.y * 0.8);  // (grey over slate)
	return mix(col, haze, clamp(k, 0.0, 1.0) * 0.4);
}
