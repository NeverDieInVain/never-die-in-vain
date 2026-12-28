shader_type canvas_item;
// THE TACTICAL MAP's ground (scripts/tac_map.gd): one quad over the map's rect. The zone's relief
// comes from the texture baked once per zone (tacmap_bake.gdshader + the roads and rivers); here,
// per pixel and only while the map is up: the contours (from the heightmap: crisp at any zoom), the
// grid, and the hologram in the pilot's eyes: scanlines, a cyan glow at the rim, a slight colour
// split toward the edges, a flicker as it opens. North up, linear scale.

uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 view_c = vec2(0.0);     // world x, z at the rect's centre
uniform float m_px = 20.0;           // metres a pixel
uniform vec2 rect_px = vec2(1000.0, 600.0);
uniform float world_size = 32000.0;
uniform float grid_m = 1000.0;
uniform float contour_m = 20.0;
uniform float open = 1.0;            // 0..1 as it comes up
uniform float alpha = 0.8;
uniform float ui = 1.0;              // the HUD's scale (px per 720p px)

void fragment() {
	vec2 px = UV * rect_px;
	vec2 w = view_c + (px - rect_px * 0.5) * m_px;
	vec2 uv = (w + world_size * 0.5) / world_size;
	// the colour split: grows toward the edges (a projection's lens), a pixel or two at the rim
	vec2 fromc = (UV - 0.5) * 2.0;
	float edge = dot(fromc, fromc);
	vec2 ca = fromc * edge * 1.6 * ui * m_px / world_size;
	vec3 col;
	col.r = texture(relief, uv + ca).r;
	col.g = texture(relief, uv).g;
	col.b = texture(relief, uv - ca).b;
	bool inside = uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0;
	if (!inside) {
		// off the zone: nothing known, a dark hatch
		float hatch = mod(px.x + px.y, 14.0 * ui) < 1.2 * ui ? 1.0 : 0.0;
		col = vec3(0.01, 0.03, 0.045) + vec3(0.03, 0.08, 0.1) * hatch;
	} else {
		// contours: every contour_m (major every 5th), thinned out when zoomed far out
		float h = texture(heights, uv).r;
		float c = h / contour_m;
		float fw = max(fwidth(c), 0.0001);
		float line = 1.0 - smoothstep(0.0, fw * 1.1, abs(fract(c + 0.5) - 0.5));
		bool major = mod(floor(c + 0.5), 5.0) < 0.5;
		float crowd = clamp(1.6 - fw * 3.0, 0.0, 1.0);  // (contours closer than ~3 px: the minors fade)
		col += vec3(0.16, 0.52, 0.6) * line * (major ? 0.55 : 0.22 * crowd);
	}
	// the grid (grid_m), labels drawn by tac_map.gd
	vec2 g = abs(fract(w / grid_m + 0.5) - 0.5) * grid_m / m_px;
	float gl = 1.0 - smoothstep(0.35 * ui, 1.1 * ui, min(g.x, g.y));
	col += vec3(0.12, 0.34, 0.42) * gl * 0.45;
	// the hologram: scanlines, a slow bright band rolling down, a glow round the rim
	float scan = mod(FRAGCOORD.y, 3.0) < 1.0 ? 0.78 : 1.0;
	float band = 0.05 * smoothstep(0.0, 1.0, 1.0 - abs(fract(UV.y - TIME * 0.11) - 0.5) * 8.0);
	vec2 rim = min(px, rect_px - px) / ui;
	float glow = exp(-min(rim.x, rim.y) / 10.0);
	col = col * scan + vec3(0.25, 0.75, 1.0) * (band + glow * 0.5);
	// coming up: rows sweep in from the centre, with a flicker
	float rows = abs(UV.y - 0.5) * 2.0;
	float shown = step(rows, open * 1.25 - 0.1);
	float flick = open < 1.0 ? 0.75 + 0.25 * sin(TIME * 90.0 + UV.y * 40.0) : 1.0;
	COLOR = vec4(col * flick, alpha * shown * clamp(open * 1.6, 0.0, 1.0));
}
