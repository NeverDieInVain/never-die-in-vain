shader_type spatial;

// The Hive Superior's cluster of eyes (tools/blender/hive_superior.py sets v: 0 at each eye's middle, 1 at its back; the stalk's v is 1): pale, dark pupil, a wet look only as a hard gloss.
void fragment() {
	float v = 1.0 - UV.y;
	float pupil = 1.0 - smoothstep(0.1, 0.14, v);
	float ring = 1.0 - smoothstep(0.14, 0.24, v);
	vec3 white = mix(vec3(0.03, 0.04, 0.05), vec3(0.72, 0.78, 0.8), 1.0 - smoothstep(0.5, 0.9, v));
	ALBEDO = mix(mix(white, vec3(0.3, 0.5, 0.5), ring), vec3(0.01), pupil);
	ROUGHNESS = 0.2;
	SPECULAR = 0.6;
	EMISSION = vec3(0.12, 0.3, 0.3) * (1.0 - smoothstep(0.5, 0.9, v)) * (1.0 - pupil) * 0.5;
}
