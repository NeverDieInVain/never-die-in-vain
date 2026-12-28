// THE BEACH PAINT (THE SEAWALL, the Developer 2026-11-03: "implement a proper beach, sandy and or rocky"; "the areas to
// the side being too sheer rocky and mountainous for beta landings"). A zone with "beach_paint" (tools/zone_builder.gd
// bakes data/zones/<id>_beach.bin, RGBA8 N^2; Terrain sets this sampler; a 1x1 black image on every other zone):
// R sand, G rock, B wet. Both terrain shaders paint it over their own ground after their shore sand:
//   sand    pale warm sand, a grain and wind ripples up close, darker and wet down by the water
//   rock    shingle and boulders on the beach's rocky ends, bare grey rock on the headlands' cliffs: blocks with dark
//           joints up close, a mottle of greys far off
// Fine detail fades with the pixel's footprint (fwidth): no moire at range. Display (sRGB) terms, as the callers.
global uniform sampler2D beach_paint;
global uniform vec4 clarity;  // BETA CLARITY (scripts/clarity.gd): y 1: the wet sand darker, smoother, faint ripples

vec3 beach_paint_col(vec2 p, vec3 col, float m1, float m2) {
	vec4 bp = texture(beach_paint, (p + 16000.0) / 32000.0);
	if (bp.r + bp.g < 0.02) {
		return col;
	}
	float fw = length(fwidth(p));
	float near = 1.0 - smoothstep(0.6, 3.0, fw);
	// (the grain's cells on a turned lattice, and only while a cell is several pixels wide: at mid range the 1.3 m
	// squares read as a grid ruled across the beach, the Developer 2026-11-04 "fix any ugly assets")
	vec2 pr = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82)) * p;
	float gr = fract(sin(dot(floor(pr / 1.3), vec2(12.9898, 78.233))) * 43758.5453);
	float grn = 1.0 - smoothstep(0.08, 0.3, fw);
	// (BETA CLARITY: toward the waterline the sand smooths, its grain and wind ripples fading out, and darkens
	// over a wider band, with very faint low swash ripples along the shore up close; wk 0 everywhere else)
	float wk = clarity.y * smoothstep(0.05, 0.55, bp.b);
	float dry = 1.0 - 0.85 * wk;
	vec3 sand = vec3(0.80, 0.74, 0.58) * (0.95 + 0.07 * m2 + 0.035 * (gr - 0.5) * grn * dry);  // (2026-11-13, "too lumpy": the grain's and ripples' contrast halved; broad zones carry it)
	sand *= 1.0 - 0.03 * grn * dry * smoothstep(0.55, 1.0, sin(p.x * 0.85 + p.y * 0.3 + 4.0 * m1));  // (wind ripples)
	sand = mix(sand, vec3(0.50, 0.45, 0.36) * (0.94 + 0.12 * m2 * dry), max(smoothstep(0.3, 0.75, bp.b), 0.6 * wk));
	if (wk > 0.0) {
		float sw = 1.0 - smoothstep(0.15, 0.8, fw);
		sand *= 1.0 - 0.03 * wk * sw * (0.5 + 0.5 * sin(p.y * 1.6 + 0.6 * sin(p.x * 0.045) + 3.0 * m1));
	}
	// Rock: boulders ~4 m across (Voronoi cells round a jittered point in each 4 m cell: irregular stones, not a grid of
	// squares) under an 11 m mottle for the big ones; the joint the gap between the two nearest stones.
	float h2 = fract(sin(dot(floor(p / 11.0), vec2(9.31, 33.7))) * 24634.6345);
	float h1 = 0.0;
	float joint = 1.0;
	if (bp.g > 0.05) {
		vec2 c0 = floor(p / 4.0);
		vec2 q = p / 4.0;
		float d1 = 9.0;
		float d2 = 9.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 c = c0 + vec2(float(i), float(j));
				vec2 o = vec2(fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453), fract(sin(dot(c, vec2(269.5, 183.3))) * 43758.5453));
				float d = length(q - c - 0.15 - 0.7 * o);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					h1 = fract(sin(dot(c, vec2(27.17, 61.73))) * 43758.5453);
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
		joint = smoothstep(0.0, 0.12, d2 - d1);
	}
	// THE BETA'S TRACKS (the Developer 2026-11-13: "footprints from beta maybe, varying sand heights"): where the swarm came
	// ashore, trodden lanes up the beach from the sea toward the wall (THE SEAWALL's shore runs east-west: the lanes along z,
	// wandering), each darker and churned, full of prints: a pit with its pale kicked-up rim, ~0.7 m. Gaps along them and
	// between; the prints fade out with the pixel's footprint (no shimmer far off) and in the swash (the sea smooths them).
	{
		float wx = p.x + 30.0 * sin(p.y * 0.011 + 1.3) + 14.0 * sin(p.y * 0.031) + 4.0 * sin(p.y * 0.093 + p.x * 0.02);
		float lc = floor(wx / 38.0);
		float lh = fract(sin(lc * 91.7 + 3.1) * 43758.5453);
		float lw = 4.0 + 9.0 * lh;
		float lu = wx - (lc + 0.5) * 38.0;
		float lane = step(0.35, lh) * (1.0 - smoothstep(lw * 0.6, lw, abs(lu)));
		lane *= smoothstep(0.15, 0.45, 0.5 + 0.5 * sin(p.y * 0.006 + lh * 6.0)) * (1.0 - smoothstep(0.3, 0.7, bp.b));
		// (GPT 2026-11-13: "smooth painted tire tracks": broken into churned patches, ragged-edged, not ribbons)
		lane *= smoothstep(0.35, 0.6, 0.5 + 0.25 * sin(p.y * 0.071 + lh * 13.0) + 0.25 * sin(p.y * 0.029 + p.x * 0.05 + lh * 7.0));
		if (lane > 0.001) {
			vec2 pc = vec2(lu / 3.0, p.y / 4.0);
			vec2 ci = floor(pc);
			vec2 jit = vec2(fract(sin(dot(ci, vec2(17.1, 31.7))) * 43758.5453), fract(sin(dot(ci, vec2(63.7, 11.3))) * 23421.631));
			vec2 f = fract(pc) - 0.3 - 0.4 * jit;
			float pr = length(f * vec2(1.0, 1.35));
			float has = step(0.35, jit.x * 0.7 + jit.y * 0.5);
			float pit = (1.0 - smoothstep(0.13, 0.2, pr)) * has;
			float rim = smoothstep(0.15, 0.21, pr) * (1.0 - smoothstep(0.21, 0.3, pr)) * has;
			float kd = clamp(1.0 - fw * 0.9, 0.0, 1.0);
			sand *= 1.0 - 0.045 * lane;
			sand *= 1.0 - kd * lane * (0.2 * pit - 0.1 * rim);
		}
	}
	vec3 rock = mix(vec3(0.33, 0.32, 0.30), vec3(0.55, 0.53, 0.49), 0.6 * h1 + 0.4 * h2);
	rock *= mix(1.0, mix(0.5, 1.0, joint), near);
	float rk = smoothstep(0.35, 0.7, bp.g + 0.3 * (m1 - 0.5) + 0.25 * (h1 - 0.5));  // (h1, the stone's: the patch's edge runs round whole stones)
	float sd = smoothstep(0.2, 0.55, bp.r + 0.2 * (m2 - 0.5));
	return mix(col, mix(sand, rock, rk), max(sd, rk));
}
