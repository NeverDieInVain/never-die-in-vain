shader_type spatial;
render_mode diffuse_burley;
// The Reaver (scripts/reaver.gd; one skinned mesh, tools/reaver_bake.gd). Its vertex colours (Codex's, their shading baked in) say
// what each bit is: red = muscle, raw and drying, wet only down in the creases; pale = bone, dry, grained; green = the same shell
// grown old: dark horn, charred at its tips (the Developer 2026-12-23: the green "a bit out of place", "a bit less shiny, better
// textures"); the eyes burn, brighter as it winds up (glow). The grain: its own tile (tools/reaver_shell_tex.py) along each plate and
// muscle (CUSTOM0), and the big BETA's organic one, broad and faint. Where the stains, the mottle and the blood runs lie, and how
// far along its own plate a point is (root 0, tip 1), is worked out in the bake (CUSTOM1), not here at every pixel.
#include "res://shaders/material_detail.gdshaderinc"
uniform sampler2D shell : filter_linear_mipmap_anisotropic, repeat_enable;  // R shell height, G its stain, B muscle fibres
uniform float glow = 0.0;
uniform float hurt = 0.0;
uniform float dead = 0.0;
uniform vec3 mod_tint : source_color = vec3(1.0);  // (a mod's "tint": Reaver.mod_make; the eyes keep their own)
varying vec4 tint;
varying vec3 rp;
varying vec4 stains;

void vertex() {
	tint = COLOR;
	rp = CUSTOM0.xyz + CUSTOM0.w * vec3(0.37, 0.71, 0.53);
	stains = CUSTOM1;
}

void fragment() {
	vec3 c = tint.rgb;
	bool eye = c.r > 0.94 && c.g < 0.115;
	float top = max(c.r, max(c.g, c.b));
	float low = min(c.r, min(c.g, c.b));
	float sat = (top - low) / max(top, 0.001);
	float flesh = smoothstep(0.42, 0.62, sat) * step(c.g, c.r);
	float horn = smoothstep(0.12, 0.4, sat) * step(c.r, c.g);
	float bone = clamp(1.0 - flesh - horn, 0.0, 1.0);
	float lum = dot(c, vec3(0.35, 0.5, 0.15));  // (Codex's shading, kept: only the colour is changed)
	float big = stains.r;
	float mid = stains.g;
	float tip = stains.a;
	// How light each bit's own paint is against that kind's middle (measured on the mesh by Codex): the folds and undersides.
	float shade_f = pow(clamp(top / 0.125, 0.06, 1.65), 0.75);
	float shade_b = pow(clamp(lum / 0.252, 0.06, 1.65), 0.75);
	float shade_h = pow(clamp(lum / 0.092, 0.06, 1.65), 0.75);
	float root = 1.0 - smoothstep(0.0, 0.3, tip);
	float burnt = smoothstep(0.84, 0.95, tip + (mid - 0.5) * 0.08);
	vec3 col_b = mix(vec3(0.285, 0.228, 0.135), vec3(0.085, 0.045, 0.024), clamp(root * 0.75 + smoothstep(0.35, 0.72, big * 0.6 + mid * 0.4) * 0.7, 0.0, 0.92));
	vec3 col_h = mix(vec3(0.078, 0.046, 0.027), vec3(0.04, 0.023, 0.015), smoothstep(0.35, 0.7, mid));
	vec3 shell_c = mix(col_b * shade_b * bone + col_h * shade_h * horn, vec3(0.021, 0.014, 0.011), burnt * 0.9);
	vec3 col_f = mix(vec3(0.088, 0.0185, 0.0145), vec3(0.036, 0.0085, 0.0085), smoothstep(0.3, 0.72, mid * 0.6 + big * 0.4));
	float hard = bone + horn;
	c = shell_c * hard + col_f * shade_f * flesh;
	// growth rings across the plates, and blood dried where it ran out of the joints
	c *= 1.0 - 0.13 * hard * smoothstep(0.35, 1.0, sin(rp.y * 5.2 + big * 5.0));
	float run = smoothstep(0.62, 0.88, stains.b) * (1.0 - smoothstep(0.1, 0.55, tip));
	c = mix(c, vec3(0.045, 0.008, 0.006), run * 0.75 * hard);
	float rough = mix(mix(0.82, 0.76, horn), 0.62, flesh);
	float md_k = mat_detail * (1.0 - smoothstep(70.0, 160.0, length(VERTEX)));
	if (mat_detail > 0.0) {
		vec3 an = abs(cross(dFdx(rp), dFdy(rp)));  // (the face as it lies in its own piece, not as it's posed: the grain never jumps)
		vec2 q = (an.x > an.z ? rp.zy : rp.xy);  // (V along the piece)
		vec4 ts = texture(shell, q * mix(vec2(0.42, 0.34), vec2(0.5, 0.26), flesh));
		vec4 tb = texture(mat_detail_organic, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * q * 0.2);
		float h = mix(ts.r, ts.b, flesh);
		vec3 n1 = normalize(mix(NORMAL, md_bump(NORMAL, VERTEX, mix(0.022, 0.032, flesh) * h), md_k));
		float grime = mix(ts.g, 0.4 + 0.68 * ts.b, flesh);
		c *= mix(1.0, (0.12 + 0.93 * grime) * (0.82 + 0.3 * h) * (0.88 + 0.2 * tb.a), md_k) * md_hemi(INV_VIEW_MATRIX, n1, NORMAL, 0.35);
		// wet only down in the grooves of shaded muscle
		rough = mix(rough, 0.33, flesh * (1.0 - smoothstep(0.38, 0.6, ts.b)) * (1.0 - smoothstep(0.055, 0.18, top)) * md_k);
		NORMAL = n1;
	}
	c = mix(c, c * vec3(0.5, 0.42, 0.42), dead);
	// (hit: it reddens, its bone still bone: under steady fire it's hit all the time)
	ALBEDO = c * mod_tint * mix(vec3(1.0), vec3(1.35, 0.8, 0.72), hurt) + vec3(0.018, 0.001, 0.0) * hurt;
	ROUGHNESS = clamp(rough, 0.3, 1.0);
	SPECULAR = mix(0.24, 0.3, flesh);
	if (eye) {
		ALBEDO = tint.rgb * (1.0 - 0.8 * dead);
		EMISSION = vec3(2.5, 0.072, 0.017) * (1.0 + glow * 4.0) * (1.0 - dead);
	}
}
