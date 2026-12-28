shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform float power = 0.;
uniform float clock = 0.;
uniform bool motor = false;
uniform bool fleet = false;
varying float height;
varying float strength;
varying float offset;
void vertex(){
	height = UV.y;
	strength = fleet ? INSTANCE_CUSTOM.r : power;
	offset = fleet ? INSTANCE_CUSTOM.g : 0.;
	if (fleet) {
		VERTEX.y *= mix(1.,INSTANCE_CUSTOM.b,smoothstep(.26,.98,height));
		if (strength<.005) VERTEX = vec3(0.);
	}
	float k = height;
	float phase = (UV.x+offset)*6.2831853;
	float wave = sin(phase*9.+clock*19.-k*24.)+.4*sin(phase*17.-k*43.-clock*14.);
	if(motor){
		VERTEX.y *= power*(.93+.05*wave);
		VERTEX.xz *= (1.-.9*k)*(.88+.12*cos(k*26.)+.05*wave);
	} else {
		VERTEX.xz *= 1.0+wave*(.015+.085*k);
	}
}
void fragment(){
	float k = height;
	float t = clock+offset;
	vec2 uv = vec2(UV.x*2.,k*.38-t*.89);
	float a = texture(field,uv).r;
	float b = texture(field,uv*2.4+vec2(.08*a,t*.69)).r;
	float c = texture(field,uv*4.+vec2(.06*b,0.)).r;
	float f = a*.53+b*.31+c*.16;
	float edge = pow(max(0.,1.-abs(dot(normalize(NORMAL),normalize(VIEW)))),1.5);
	float bright;
	vec3 hue;
	if(motor) {
		bright = (1.-smoothstep(.08,1.,k+.68*(.5-f))) * (.58+sin(k*26.-t*4.)*.21);
		hue = mix(vec3(.08,.4,1.34),vec3(1.26,1.06,.73),1.-smoothstep(.05,.45,k));
	} else {
		float nose = exp(-k*12.);
		float skin = smoothstep(.31,.61,f-k*.19);
		bright = (skin*(edge*1.35+.18)+nose*1.12)*(1.-smoothstep(.14,1.,k));
		bright += smoothstep(.58,.69,f)*.76*(1.-k);
		hue = mix(vec3(1.67,.069,.008),vec3(4.8,2.35,.4),clamp(nose+skin*.5,0.,1.));
		if(fleet) {
			hue = mix(vec3(2.25,.081,.008),vec3(5.6,2.12,.38),clamp(1.3*nose+.21*skin,0.,1.));
			bright += .12*(1.-smoothstep(.02,.94,k))*(.38+skin);
		}
	}
	ALBEDO = bright*hue;
	ALPHA = strength;
}
