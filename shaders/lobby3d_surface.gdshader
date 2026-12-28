shader_type spatial;
render_mode cull_back, specular_disabled;
// The full-3D lobby's surfaces (2026-10-23): the hub-style painted texture (nearest filtered, repeating), lit softly,
// and the CUTAWAY, The Sims style: every face of a wall carries the way that wall faces out of the room (vertex colour
// R, B = 0.5 + 0.5 * x, y with G = 0; tools/blender/lobby3d_room.py). While a wall faces the camera - it stands
// between the camera and the room - everything of it above a low stub is not drawn, from whichever side you look.
// The connected base (scripts/base3d.gd) adds a player-relative cut: a wall across the view that stands between the
// camera and the pilot (nearer the camera than the pilot is) goes down to its stub too, whichever room it belongs to.

global uniform vec3 cut_player;   // the pilot (m); scripts/base3d.gd sets it every frame
global uniform vec3 cut_toward;   // horizontal unit vector from the scene toward the camera

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_s : source_color, filter_linear_mipmap, repeat_enable;  // (a painted texture: smooth, mipmapped)
uniform bool smooth_tex = false;
uniform bool use_tex = true;
uniform vec3 tint : source_color = vec3(1.0);
uniform float emit = 0.0;
uniform float stub = 0.12;  // m of a cut-away wall left standing, to show where it runs
uniform bool player_cut = false;

varying vec4 vcol;
varying vec3 world_pos;

void vertex() {
	vcol = COLOR;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (vcol.g < 0.5 && world_pos.y > stub) {  // part of a wall, above its stub
		vec3 out_dir = vec3(vcol.r * 2.0 - 1.0, 0.0, vcol.b * 2.0 - 1.0);  // (game y = Godot +z)
		// (with the player cut on, the camera's way comes from cut_toward, not this pass's view: the shadow pass
		// then cuts the same walls, so a cut-away wall casts no shadow either)
		vec3 to_cam = player_cut ? cut_toward : (INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
		if (dot(out_dir, to_cam) > 0.08) {
			discard;
		}
		if (player_cut && abs(dot(out_dir, cut_toward)) > 0.4 && dot(world_pos - cut_player, cut_toward) > 0.35) {
			discard;
		}
	}
	vec3 c = use_tex ? (smooth_tex ? texture(tex_s, UV).rgb : texture(tex, UV).rgb) * tint : tint;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * emit;
}
