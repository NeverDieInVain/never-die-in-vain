shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The connected base's props (2026-10-23; scripts/base3d.gd swaps the Blender prop kit's materials for this): the
// hub sprite, nearest filtered, cut-out alpha, and the player-relative cut - anything taller than a table that stands
// nearer the camera than the pilot is (lockers, racks, the hangar's gantries) is not drawn above cut_h.

global uniform vec3 cut_player;
global uniform vec3 cut_toward;

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_s : source_color, filter_linear_mipmap, repeat_enable;  // (a painted texture - the rug, the posters: smooth)
uniform bool smooth_tex = false;
uniform bool use_tex = false;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emit_energy = 0.0;
uniform bool emit_from_tex = false;  // (a lit screen / sign: its own picture glows, not a flat colour)
uniform bool scissor = false;
uniform float cut_h = 1.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (world_pos.y > cut_h && dot(world_pos - cut_player, cut_toward) > 0.35) {
		discard;
	}
	vec4 c = use_tex ? (smooth_tex ? texture(tex_s, UV) : texture(tex, UV)) * albedo : albedo;
	if (scissor && c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	ROUGHNESS = 1.0;
	EMISSION = (emit_from_tex ? c.rgb : emission) * emit_energy;
}
