shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// The bombers' sticks of bombs falling (scripts/bombing.gd: _stick): one MultiMesh of the Blender bomb
// (assets/aircraft/bombers.glb "bomb", nose toward -z) that the GPU animates from each bomb's release data, so the CPU
// writes a bomb once, when it's let go, and never again (DefenceFx's way). Per instance: the transform's origin = where
// it leaves the bay; INSTANCE_CUSTOM = (birth time, forward speed x, forward speed z, fall acceleration). It keeps the
// bomber's way on and falls faster and faster, nose dropping toward its path (level as it leaves the bay, steeper as it
// falls). Hidden before its birth, after `life`, and past lod_far from the camera (a 3 m bomb is under a pixel there).
uniform float t_now;
uniform float life = 7.0;
uniform float size = 1.0;
uniform float lod_far = 2600.0;

void vertex() {
	float age = t_now - INSTANCE_CUSTOM.x;
	vec3 v0 = vec3(INSTANCE_CUSTOM.y, 0.0, INSTANCE_CUSTOM.z);
	float a = INSTANCE_CUSTOM.w;
	vec3 off = v0 * age - vec3(0.0, 0.5 * a * age * age, 0.0);
	vec3 at = (MODEL_MATRIX * vec4(off, 1.0)).xyz;
	if (age < 0.0 || age > life || distance(at, INV_VIEW_MATRIX[3].xyz) > lod_far) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		// (the nose lags its path a little at first: a released bomb noses over, it doesn't snap to it)
		vec3 vel = v0 - vec3(0.0, a * age * min(age / 1.2, 1.0), 0.0);
		vec3 f = normalize(vel);
		vec3 r = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
		vec3 u = cross(r, f);
		mat3 rot = mat3(r, u, -f);  // (the mesh's -z along the path)
		// a slow wobble about its long axis, per bomb
		float w = sin(age * 2.3 + INSTANCE_CUSTOM.x * 17.0) * 0.06;
		vec3 p = VERTEX * size;
		p = vec3(p.x + p.y * w, p.y - p.x * w, p.z);
		VERTEX = rot * p + off;
		NORMAL = rot * NORMAL;
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));  // (written in both branches: see the hidden one)
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	METALLIC = 0.25;
}
