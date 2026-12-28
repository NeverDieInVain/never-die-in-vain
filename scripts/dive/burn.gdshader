shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
varying vec2 plume;
varying float thrust;

void vertex(){
	vec3 axis = MODEL_MATRIX[2].xyz;
	vec3 point = MODEL_MATRIX[3].xyz + axis*VERTEX.z;
	float length_m = length(axis);
	vec3 right = normalize(cross(axis,point-INV_VIEW_MATRIX[3].xyz)+vec3(.00001));
	plume = vec2(VERTEX.x*2.,VERTEX.z+.5);
	thrust = smoothstep(.25,9.,length_m);
	point += right*VERTEX.x*11.0*thrust;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point,1.);
}
void fragment(){
	float y = plume.y;
	float x = abs(plume.x);
	float ripple = .81+.19*cos(42.*y-12.*TIME+sin(y*12.));
	float hot = exp(-8.*x/(.6+ripple))*(1.-smoothstep(.09,.82,y));
	float glow = exp(-4.9*x)*(1.-smoothstep(.15,1.,y));
	vec3 col = vec3(.083,.37,1.34)*glow + vec3(.94,1.28,1.48)*hot*hot*ripple*2.;
	ALBEDO = col * thrust * smoothstep(0.,.055,y);
}
