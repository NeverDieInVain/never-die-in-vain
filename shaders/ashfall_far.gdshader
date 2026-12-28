shader_type spatial;
varying vec3 local;
varying flat float tint;
void vertex(){
	// Match the torn side of the near roof using the original box vertices.
	float low_side = mix(step(0.,VERTEX.x),step(VERTEX.x,0.),INSTANCE_CUSTOM.g);
	VERTEX.y -= step(0.,VERTEX.y)*low_side*INSTANCE_CUSTOM.r;
	local = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	tint = INSTANCE_CUSTOM.a*(1.-INSTANCE_CUSTOM.b*.56);
}
void fragment(){
	float fw = max(.01, fwidth(local.y));
	float band = smoothstep(0.,.25,abs(fract(local.y*.25)-.5));
	float facade = mix(.58,band,1.-smoothstep(.62,3.,fw));
	ALBEDO = vec3(.124,.123,.119)*(.61+tint*.7)*(.66+facade*.56);
	ROUGHNESS=1.;
}
