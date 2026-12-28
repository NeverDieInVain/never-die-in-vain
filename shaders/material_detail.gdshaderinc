// MATERIAL DETAIL (the Developer 2026-11-11, "push those 3": surfaces that answer the light like a newer game, still
// PS2-era, grim used kit). One shared system for the TSF armour (mech.gdshader, its per-pixel twin only), the swarm's
// big BETA (swarm.gdshader) and the Fort-class (fort.gdshader): a shared tileable detail normal / roughness tile
// (tools/material_detail_tex.py) laid on each model's own surface frame, blended by what the model already has (the
// TSF bakes' cavity / edge masks, the BETA's surfaces), faded out with distance. No tangents needed: the frame comes
// from the screen derivatives (Schueler's cotangent frame), so it works on every mesh as it is.
// The switch: the global mat_detail (scripts/material_detail.gd: MODEL DETAIL STANDARD / FAR / FARTHEST 1; SHORTEST /
// SHORT 0, the old look exactly, no samples taken).
global uniform float mat_detail;
// RG the normal's x, y (0.5 flat), B roughness (0.5 none), A grime (1 clean)
global uniform sampler2D mat_detail_hard : filter_linear_mipmap_anisotropic, repeat_enable;
// RG the normal, B wetness, A height
global uniform sampler2D mat_detail_organic : filter_linear_mipmap_anisotropic, repeat_enable;

// The tangent frame of a surface parameter `uv` (any units) at a view-space point p with normal n, from screen
// derivatives. Call in uniform control flow (outside per-pixel branches).
mat3 md_frame(vec3 n, vec3 p, vec2 uv) {
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 dp2p = cross(dp2, n);
	vec3 dp1p = cross(n, dp1);
	vec3 t = dp2p * du1.x + dp1p * du2.x;
	vec3 b = dp2p * du1.y + dp1p * du2.y;
	float im = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	return mat3(t * im, b * im, n);
}

// A tile's normal (RG) as a tangent-space xy, scaled by k.
vec2 md_nxy(vec4 tx, float k) {
	return (tx.rg * 2.0 - 1.0) * k;
}

// The normal bent by a tangent-space xy offset (from one or more tiles, summed).
vec3 md_bend(mat3 f, vec2 xy) {
	return normalize(f[2] + f[0] * xy.x + f[1] * xy.y);
}

// The sky's share on a bent normal against the surface's own (a grey sky's light is mostly ambient, flat: without this
// the relief vanishes under overcast): > 1 where the bend turns it up toward the sky, < 1 turned down. n, n0 view space.
float md_hemi(mat4 inv_view, vec3 n, vec3 n0, float k) {
	float d = (inv_view * vec4(n, 0.0)).y - (inv_view * vec4(n0, 0.0)).y;
	return 1.0 + clamp(d, -0.5, 0.5) * k;
}

// A height's bump straight off the screen (Mikkelsen's surface gradient): h in metres at the view-space point p.
// For smooth heights (a bake's occlusion and edges read a mip up): sharp ones facet.
vec3 md_bump(vec3 n, vec3 p, float h) {
	vec3 ss = dFdx(p);
	vec3 st = dFdy(p);
	vec3 r1 = cross(st, n);
	vec3 r2 = cross(n, ss);
	float det = dot(ss, r1);
	// (the slope capped at ~0.6: where a pixel quad straddles a UV seam the height jumps, and that is not a cliff)
	float hx = clamp(dFdx(h), -0.6 * length(ss), 0.6 * length(ss));
	float hy = clamp(dFdy(h), -0.6 * length(st), 0.6 * length(st));
	vec3 g = sign(det) * (hx * r1 + hy * r2);
	return normalize(abs(det) * n - g);
}
