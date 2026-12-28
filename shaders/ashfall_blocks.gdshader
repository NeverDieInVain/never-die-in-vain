shader_type spatial;
render_mode cull_back;
global uniform vec2 origin_xz;
uniform sampler2D cement : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shale : source_color, filter_linear_mipmap, repeat_enable;
varying flat float seed;
varying vec4 heat;
varying vec3 wn;
varying vec2 metres;
void vertex() {
	seed = floor(INSTANCE_CUSTOM.a*600.0);
	// Only hot lots carry a world position. Cold instances have the
	// original facade tint in RGB, with every component below one.
	heat = vec4(0.);
	if (INSTANCE_CUSTOM.g > 1.) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
		wp.xz += origin_xz; // Instance anchors stay in map coordinates as the player recentres.
		heat.xyz = (wp - INSTANCE_CUSTOM.rgb) / 24.;
		heat.w = .8 + .2 * sin(TIME * 5. + seed);
	}
	wn = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	metres = UV;
}
float ash_hash(vec2 p) {
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	a+=dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}
float ash_noise(vec2 p) {
	vec2 f=fract(p);
	vec2 i=floor(p);
	f=f*f*(3.-2.*f);
	return mix(mix(ash_hash(i),ash_hash(i+vec2(1.,0.)),f.x),mix(ash_hash(i+vec2(0.,1.)),ash_hash(i+1.),f.x),f.y);
}
void fragment() {
	float dist=length(VERTEX);
	vec2 p = metres + vec2(seed*3.,0.);
	vec2 uv = p * vec2(.065,.08);
	vec3 concrete = texture(cement,uv).rgb;
	vec3 grit = texture(shale,p/23.).rgb;
	float style = mod(seed,5.);
	float fw = max(.012,length(fwidth(metres)));
	float closeup = 1.-smoothstep(560.,1500.,dist);
	float a = ash_noise(p/vec2(12.,10.));
	float soot = ash_noise(p/vec2(4.8,12.)+32.);
	// Resolve narrow streaks and individual panes only while a pixel
	// covers less than the feature. Otherwise use the local average.
	float run = mix(ash_hash(vec2(floor(p.x*1.9),seed)),.5,smoothstep(.14,.59,fw));
	vec3 surface = COLOR.rgb * (.66+.46*a+.18*run*closeup);
	surface *= mix(vec3(1.),concrete*3.5,.4);
	float glass = 0.;
	if (COLOR.a>.94) {
		vec2 cell = vec2(style<2. ? 3.5 : 2.6,4.);
		vec2 tile=floor(metres/cell);
		vec2 f=fract(metres/cell);
		float resolved = 1.-smoothstep(.55,2.6,fw);
		float pane = mix(.5,ash_hash(tile+seed),resolved);
		float band = style<1. ? .075 : (style<3. ? .15 : .28);
		float margin = style<1. ? .12 : (style<3. ? .36 : .22);
		vec2 e=min(f,1.-f)*cell;
		float beam = mod(tile.x,5.)<.5 ? .24*resolved : 0.;
		float frame = min(e.x-margin-beam,e.y-band*4.);
		float w = smoothstep(-fw*.45,.035+fw*.45,frame);
		w = mix(.48,w,resolved);
		float pit = smoothstep(.44,.68,soot*.48+a*.52+.14*(pane-.5));
		float wreck = smoothstep(.51,.7,soot*.39+a*.42+pane*.19);
		float split = smoothstep(.64,.72,pane)*smoothstep(.26,.34,pit)*resolved;
		vec3 c = mix(vec3(.31,.298,.267),vec3(.17,.185,.197),step(2.5,style));
		c *= (.76+.39*ash_hash(vec2(seed,1.)))*(.85+.27*run*closeup)*(.45+concrete*1.93);
		c *= 1.-.66*pit;
		// Shattered glazing, soot fingers, exposed black floor voids and spalled slab edges.
		vec3 pane_col = mix(vec3(.016,.021,.025),vec3(.084,.116,.136),pane*(1.-pit));
		pane_col *= 1.-.78*max(wreck,split);
		float lip = 1.-smoothstep(.04,.12+fw,e.y);
		surface = mix(c,pane_col,w);
		surface *= 1.-.51*split*pit;
		surface += lip*vec3(.042,.039,.036)*(1.-pit)*min(1.,.58/fw);
		surface = mix(surface,grit*.36, wreck*.68);
		glass = w*(1.-pit)*resolved;
	} else if (COLOR.a>.44 && COLOR.a<.64) {
		vec2 joint=abs(mod(metres+4.,8.)-4.);
		float seam=(1.-smoothstep(0.,.08+fw,min(joint.x,joint.y)))*min(1.,.19/fw);
		surface *= (1.-.45*seam)*(.6+.57*soot);
	} else {
		surface *= mix(vec3(1.),grit*5.5,.32);
	}
	surface *= .73+.27*max(wn.y,0.)+.15*max(0.,dot(wn,vec3(-.75,.1,.61)));
	ALBEDO = max(surface,vec3(.004));
	ROUGHNESS = .94-.59*glass;
	SPECULAR = .18+.18*glass;
	// Soft reflected firelight on slab faces and broken window frames.
	float falloff = max(0., 1. - dot(heat.xyz, heat.xyz));
	float bounce = clamp(.72 - 1.5 * dot(heat.xyz, wn), .23, 1.);
	EMISSION = vec3(.72,.106,.011) * falloff * falloff * heat.w * bounce * (.24 + a * .64) * (1. - .6 * glass);
}
