shader_type canvas_item;
// THE TACTICAL MAP's veil (scripts/tac_map.gd): the retinal projection over the whole view while
// Tab is held. The world stays visible through it (gameplay goes on), dimmed and tinted cyan, with
// fine scanlines, a soft glow pooling at the edges of the eye's field and a faint curved reticle
// grid, as a helmet's visor projection. One quad, no textures.

uniform float open = 1.0;
uniform vec2 px = vec2(1280.0, 720.0);
uniform float ui = 1.0;

void fragment() {
	vec2 c = (UV - 0.5) * vec2(px.x / px.y, 1.0) * 2.0;
	float r = length(c);
	float vig = smoothstep(0.75, 1.9, r);
	vec3 col = vec3(0.0, 0.05, 0.07);
	float a = 0.42 + 0.35 * vig;
	// scanlines and a faint visor curvature grid (lines bowed round the eye)
	float scan = mod(FRAGCOORD.y, 3.0 * ui) < ui ? 1.0 : 0.0;
	vec2 bow = c * (1.0 + 0.08 * r * r);
	vec2 gd = abs(fract(bow * 4.0 + 0.5) - 0.5) / fwidth(bow * 4.0);
	float grid = 1.0 - smoothstep(0.0, 1.2, min(gd.x, gd.y));
	col += vec3(0.2, 0.65, 0.85) * (vig * 0.35 + scan * 0.04 + grid * 0.035);
	COLOR = vec4(col, a * open);
}
