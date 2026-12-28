shader_type canvas_item;
render_mode unshaded;
uniform float glow;
uniform float glint;
uniform float drift;
varying vec2 local;
void vertex(){
	local=VERTEX;
}
void fragment(){
	vec2 pixel=floor(local);
	float grit=fract(52.982*fract(dot(pixel,vec2(.06711,.005837))));
	vec2 p=SCREEN_UV-.5;
	float rim=smoothstep(.008,.044,.5-max(abs(p.x),abs(p.y)));
	float sweep=exp(-6.*abs(p.x-.27*p.y-drift));
	vec3 c=COLOR.rgb;
	float metal=clamp(dot(c,vec3(1.1,1.2,1.1)),0.,1.);
	c *= .74+.32*grit+.41*sweep;
	c += metal*(.1+rim)*vec3(.73,.21,.032)*glow;
	c += metal*(.23+rim)*vec3(.48,.75,1.)*glint;
	COLOR=vec4(c,COLOR.a);
}
