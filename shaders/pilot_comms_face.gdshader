shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D original : source_color, filter_linear_mipmap;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform float eyelid;
uniform float eyebrow;
uniform float mouth;
uniform vec4 speech;
uniform vec2 expression; // signed curvature, stress
uniform vec3 skin_gain = vec3(1.);
uniform float male;
uniform float gaze;
uniform vec3 iris : source_color;

vec4 tile(float i, vec2 pos){
	vec2 uv = pos / vec2(160.,128.) + 0.5;
	float inside = float(max(abs(pos.x)/79.,abs(pos.y)/63.)<1.);
	vec4 a = texture(sheet, (vec2(mod(i,4.),floor(i/4.))+clamp(uv,0.01,0.99))/vec2(4.,7.));
	a.a *= inside;
	return a;
}
// Warp a single outline. Every intermediate shape has one lip edge and one
// mouth interior, even when the voice changes direction midway through a vowel.
vec4 speaking_mouth(vec2 p){
	float open = clamp(speech.x * (1.04 + .21*expression.y),0.,1.);
	float wide = speech.y;
	float roundness = speech.z;
	float teeth = speech.w;
	float smile = expression.x;
	float width = clamp(36. + 10.*wide - 20.*roundness + 5.*smile,17.,50.);
	float x = p.x / width;
	float envelope = max(0.,1.-x*x);
	float taper = mix(envelope, sqrt(envelope), clamp(.66*open+.83*roundness,0.,1.));
	float bend = smile * (4. - 10.*x*x) * (1.-.5*open);
	float radius = 1.95 + open*17.;
	float y = p.y - bend - open*3.2;
	float boundary = radius * taper;
	float aa = max(.85,.52*fwidth(y));
	float alpha = (1.-smoothstep(boundary-aa,boundary+aa,abs(y))) *
			(1.-smoothstep(width-aa,width+aa,abs(p.x)));
	// Keep the palette of the atlas's A cell while shaping the teeth and
	// tongue with the same outline, so they disappear behind closing lips.
	vec3 ink = tile(15.,vec2(0.,0.)).rgb;
	float inside = 1.-smoothstep(boundary-3.1-aa,boundary-3.1+aa,abs(y));
	float show = smoothstep(.065,.28,open);
	float tooth_depth = min(2.*boundary, (3.2+5.*teeth+wide)*(1.-.85*roundness));
	float enamel = 1.-smoothstep(-aa,aa,y+boundary-3.-tooth_depth);
	float tongue = smoothstep(-aa,aa,y-radius*(.35+.47*x*x));
	vec3 fill = mix(ink,vec3(.85,.16,.18),tongue*smoothstep(.18,.69,open));
	fill = mix(fill,vec3(1.,.9,.75),enamel);
	return vec4(mix(ink,fill,inside*show), alpha);
}

void fragment(){
	vec3 c = texture(original,UV).rgb;
	// Channels on the local head mesh store coordinates in a front orthograph.
	vec2 p = UV2 * 1024. - vec2(512.);
	vec2 eye = vec2(abs(p.x)-102., p.y);
	vec2 lip = p - vec2(-2.,mix(124.,138.,male));
	float mask = max(1.-smoothstep(.82,1.,length((eye-vec2(0.,-33.))/vec2(105.,112.))),
		1.-smoothstep(.71,1.,length((lip-vec2(0.,7.))/vec2(76.,41.))));
	vec3 base = vec3(.96,.55,.365);
	float blush = exp(-dot((eye-vec2(6.,54.))/vec2(51.,26.),(eye-vec2(6.,54.))/vec2(51.,26.)));
	base = mix(base, vec3(1.,.345,.28), blush*mix(.35,.13,male));
	c = mix(c,base,mask)*skin_gain;
	eye.y *= 1.+.23*male;
	vec4 e = tile(eyelid,eye);
	vec2 d = (eye+vec2(3.-gaze*sign(p.x),0.))/vec2(29.,36.);
	float r = length(d);
	vec3 color = mix(iris*.13,iris*1.55,smoothstep(-.3,.95,d.y));
	color = mix(vec3(.021,.008,.028),color,smoothstep(.37,.46,r)*(1.-smoothstep(.83,1.,r)));
	color = mix(color,vec3(.98,.93,.89)*(.74+.26*smoothstep(-.6,.02,d.y)),smoothstep(.97,1.04,r));
	float glint = 1.-smoothstep(.16,.23,length(d-vec2(-.48*sign(p.x),-.39)));
	glint += 1.-smoothstep(.05,.11,length(d-vec2(.34*sign(p.x),.49)));
	e.rgb = mix(e.rgb,mix(color,vec3(1.),glint),smoothstep(.4,.8,e.r));
	c = mix(c,e.rgb,e.a);
	vec4 b = tile(8.+eyebrow,vec2(eye.x,(eye.y+62.)/(1.+.68*male)));
	c = mix(c,b.rgb,b.a);
	lip /= vec2(1.08,1.06+.24*male);
	vec4 m = mouth < 0. ? speaking_mouth(lip) : tile(13.+mouth,lip);
	c = mix(c,m.rgb,m.a);
	float light = smoothstep(-.3,.8,dot(normalize(NORMAL),normalize(vec3(-.34,.38,1.))));
	vec3 lit = mix(vec3(.64,.53,.60),vec3(1.,.98,1.),light);
	float rim = pow(1.-max(0.,dot(normalize(NORMAL),VIEW)),3.);
	ALBEDO = c * lit + rim * vec3(.06,.13,.2);
}
