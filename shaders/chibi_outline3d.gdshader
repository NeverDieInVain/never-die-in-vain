shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
// The 3D chibi's dark outline in the full-3D lobby (2026-10-23): an inverted hull (the mesh grown along its normals,
// only its back faces drawn), the same ink as the chibi sprites' outline shader (shaders/sprite_outline.gdshader).
// 2026-10-24 clean-up (the Developer: "black outlines not touching anything"):
// - it grows along the SMOOTHED normals Chibi.MB keeps in the tangents (one closed shell; grown along the flat
//   normals the faces split apart and the ink floated off the body); meshes without them grow along NORMAL;
// - the chibi's flat decals (vertex alpha Chibi.DECAL = 0.5: piping, plates laid on the suit, rank bars) get no hull;
// - the hull sits a little BEHIND in depth, so a part's ink can't poke through a surface just in front of it (the shin
//   inside the boot top): the ink shows at real silhouettes only.
uniform vec4 ink : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform float width = 0.011;  // m: about one screen pixel at the lobby's 96 px per metre
uniform float push = 0.03;    // m the ink sits behind
varying float v_keep;

void vertex() {
	v_keep = COLOR.a;
	if (COLOR.a > 0.75) {
		vec3 n = NORMAL;
		if (dot(TANGENT, NORMAL) > 0.2) {  // (a real tangent lies across the normal: not ours)
			n = normalize(TANGENT);
		}
		VERTEX += n * width;
	}
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z -= push;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	if (v_keep < 0.75) {
		discard;
	}
	ALBEDO = ink.rgb;
}
