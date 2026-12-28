// THE ISO ROOMS' ANIME OUTLINE (2026-10-26, the Developer: "some kind of 2d anime / cel shading type outline thing ... to
// give furniture etc a distincter outline"). An inverted hull: the mesh again, pushed out along its normals and drawn
// back-faces only in the ink colour, so only a silhouette rim shows round it (never lines over faces or creases: the
// screen-space ink pass's squiggles). On the props and pilots as a material next_pass (IsoTest.outline).
// width is in model units: the iso camera is orthographic, so IsoTest sets it to about one internal pixel.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform float width = 0.012;
uniform vec3 ink : source_color = vec3(0.07, 0.045, 0.03);

void vertex() {
	VERTEX += normalize(NORMAL) * width;
}

void fragment() {
	ALBEDO = ink;
}
