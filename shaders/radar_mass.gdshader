shader_type canvas_item;
// The BETA picture from RadarPlot's two MultiMeshes (scripts/radar_plot.gd): the herd mass (soft
// discs that melt together) and the creatures broken off it (dots). Each instance carries its
// world x, z in INSTANCE_CUSTOM.xy, the disc's fullness k in .z and its kind in .w (0 a mass disc,
// 1 a dot); the mesh is a unit quad (-1..1). The projection is done here, so the CPU writes the
// instances only when the plot rebuilds (4 Hz) and a redraw costs one draw call each, however big
// the herd.
//   The minimap (hud.gd _radar, linear_px = 0): north up, the square-root range scale, a disc's
//   size from its cell's size on that scale (bigger near you, so neighbours still touch), off the
//   12 km disc not drawn: exactly the old per-disc draw_texture_rect / per-dot draw_rect.
//   The tactical map (scripts/tac_map.gd, linear_px > 0): a linear scale (px a metre).
// No fragment(): the default (the blob texture times COLOR; the dots draw with no texture).

uniform vec2 me = vec2(0.0);        // world x, z at the centre
uniform vec2 centre = vec2(0.0);    // px
uniform float rad = 95.0;           // the minimap's radius, px
uniform float rng = 12000.0;        // m at the rim
uniform vec2 rot = vec2(1.0, 0.0);  // cos, sin of the minimap's turn (HEADING UP: the TSF's yaw; north up: 0)
uniform float cell = 400.0;         // RadarPlot.CELL
uniform float linear_px = 0.0;      // > 0: the tactical map's scale, px a metre
uniform float dot_px = 1.5;         // a dot's half size, px
uniform vec4 mass_col = vec4(0.95, 0.12, 0.1, 1.0);  // (alpha: 0.55 + 0.45 k, times mass_a)
uniform float mass_a = 1.0;
uniform vec4 dot_col = vec4(1.0, 0.18, 0.15, 1.0);

void vertex() {
	vec4 ic = INSTANCE_CUSTOM;
	vec2 d = ic.xy - me;
	float dl = length(d);
	bool is_dot = ic.w > 0.5;
	vec2 q;
	float rr;
	if (linear_px > 0.0) {
		q = centre + d * linear_px;
		float cp = max(cell * linear_px, 3.0);
		rr = is_dot ? dot_px : cp * (0.62 + 0.5 * sqrt(ic.z));
	} else {
		vec2 dr = vec2(d.x * rot.x - d.y * rot.y, d.x * rot.y + d.y * rot.x);
		q = dl < 0.5 ? centre : centre + dr * (rad * sqrt(min(dl, rng) / rng) / dl);
		float cp = clamp(cell * rad / (2.0 * sqrt(max(dl, 300.0) * rng)), 3.2, 14.0);
		rr = is_dot ? dot_px : cp * (1.0 + 0.9 * sqrt(ic.z));
		if (is_dot ? dl * dl >= rng * rng : dl > rng) {
			rr = 0.0;  // (off the disc: not drawn)
		}
	}
	VERTEX = q + VERTEX * rr;
	COLOR *= is_dot ? dot_col : vec4(mass_col.rgb, (0.55 + 0.45 * ic.z) * mass_a);  // (times the modulate)
}
