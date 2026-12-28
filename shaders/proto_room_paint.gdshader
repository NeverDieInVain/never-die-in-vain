shader_type spatial;
render_mode unshaded, cull_back;
// The full-3D lobby prototype's room (2026-10-23): the painting projected onto the room mesh (UVs from
// tools/blender/lobby_room.py --glb), unshaded (its light is painted in), with a CUTAWAY: any face pointing out of
// the room and towards the camera - the outside of the wall between you and the room when the view turns - is not
// drawn, and back faces are culled, so a near wall drops away to its top.

uniform sampler2D painting : source_color, filter_nearest;
uniform vec2 room_min = vec2(0.0);   // the floor's extent (m, x / z)
uniform vec2 room_max = vec2(14.0, 8.0);

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 c = (room_min + room_max) * 0.5;
	vec2 out_dir = world_pos.xz - c;
	// an outward-pointing upright face (beyond the floor's edge or on it), turned towards the camera: cut it away
	bool upright = abs(world_nrm.y) < 0.5;
	bool on_edge = world_pos.x <= room_min.x + 0.02 || world_pos.x >= room_max.x - 0.02
		|| world_pos.z <= room_min.y + 0.02 || world_pos.z >= room_max.y - 0.02;
	bool outward = dot(world_nrm.xz, out_dir) > 0.0 && on_edge;
	vec3 to_cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	// (not the south side: its outer face IS the painted cutaway, hanging below the floor, and its door frames)
	if (upright && outward && dot(world_nrm, to_cam) > 0.05 && world_nrm.z < 0.5 && world_pos.y > 0.01) {
		discard;
	}
	ALBEDO = texture(painting, UV).rgb;
}
