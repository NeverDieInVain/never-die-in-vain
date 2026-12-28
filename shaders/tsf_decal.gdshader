shader_type spatial;
// The TSFs' decals (scripts/tsf_decals.gd): every decal on every machine is a layer of one texture array, so all of them
// are one material. A layer is 144 px square: the 16 px pixel art nine times over, the 48 px flag three times (drawn with
// the nearest filter, exactly as their own little textures were), a player's own image up to 128 px in the middle.
// Lit per vertex and cut at half alpha, as Livery.decal_material: nothing to sort or blend.
render_mode vertex_lighting;

uniform sampler2DArray decals : source_color, filter_nearest, repeat_disable;
uniform sampler2DArray decals_soft : source_color, filter_linear_mipmap, repeat_disable;  // (the same array: photos and big images)
uniform vec3 tint = vec3(1.0);  // (a wreck's darkened paint: MechModel._dark_of)

varying flat float layer;
varying flat float soft;

void vertex() {
	layer = UV2.x;
	soft = UV2.y;
	// Drawn a hair nearer the camera than the armour it lies on (0.06% of the distance, along the line of sight, so it
	// doesn't move on screen): the far LOD of a plate, a few cm off its full shape, doesn't poke through.
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		v.z += 0.04;  // (the hangar bay's flat camera)
	} else {
		v *= 0.9994;
	}
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	ROUGHNESS = 0.9;  // (the light is worked out here, per vertex: as the old slots' StandardMaterial3D had it)
}

void fragment() {
	vec3 at = vec3(UV, floor(layer + 0.5));
	vec4 c = mix(texture(decals, at), texture(decals_soft, at), step(0.5, soft));
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
}
