shader_type canvas_item;
render_mode unshaded;

uniform float shock;
uniform float force_g;

void fragment() {
	vec2 p = (UV-.5)*vec2(1.54,1.85);
	float rim = smoothstep(.31,1.05,length(p));
	float dark = .65*force_g*rim;
	float white = max(shock,0.);
	COLOR = vec4(mix(vec3(.049,.006,.008),vec3(1.,.9,.72),white/max(.001,dark+white)),min(.85,white+dark));
}
