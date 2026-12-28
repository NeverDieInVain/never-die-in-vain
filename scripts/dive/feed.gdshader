shader_type canvas_item;
uniform sampler2D field : repeat_enable, filter_linear;
uniform float clock;
uniform float heat;
uniform float veil;
uniform float flash;
uniform float rush;
uniform bool pod_lens = false;
uniform float lens_pulse;
uniform float lens_load;
uniform float lens_kick;
uniform float amount = 1.;

void fragment() {
	vec2 p = UV-.5;
	float r = dot(p,p);
	float line = texture(field,vec2(.4,UV.y*3.+clock*3.)).r-.5;
	vec2 uv = UV + vec2(line*heat*heat*.006,0.);
	if(pod_lens){
		// Curvature stays slight around the sight and grows towards the gasket.
		uv += p*(.038-.135*r);
		float shear = texture(field,vec2(p.x*.63,p.y*.39-clock*.49)).r-.5;
		uv += p*(shear*r*heat*.11+lens_kick*.009);
		uv.x += line*lens_pulse*.008;
	}
	vec3 pic = texture(TEXTURE,uv).rgb;
	if (rush>.01) {
		float speed = rush*smoothstep(.025,.34,r);
		vec2 shift = p*speed*.028;
		pic = pic*.45 + texture(TEXTURE,uv-shift).rgb*.32 + texture(TEXTURE,uv-shift*2.).rgb*.23;
		vec2 slip = vec2(p.x*2.4+p.y*.34,p.y*.048+clock*1.74);
		float ice = smoothstep(.69,.82,texture(field,slip).r);
		pic += vec3(.51,.72,1.)*speed*ice*.21;
	}
	float a = texture(field,p*.45-vec2(.13,.07)*clock).r;
	float b = texture(field,p*1.6+vec2(a*.17,clock*.23)).r;
	vec3 scene = pic;
	float damp = 0.;
	if(clock>17.65 && clock<23.2){
		// Four planes at staggered distances. Each expands away from the
		// sightline and falls out of view as the lens passes through it.
		vec2 ray = p*vec2(1.78,1.);
		vec3 fog = vec3(.72,.80,.89);
		float opacity = 0.;
		for(int i=3;i>=0;--i) {
			float fi = float(i);
			float travel = (clock-17.65-fi*.735)/3.34;
			float gate = smoothstep(0.,.48,travel)*(1.-smoothstep(.84,1.,travel));
			float depth = max(.018,.63*(1.-travel));
			vec2 pos = ray*depth+vec2(.353+.227*fi,.55+.643*fi)+vec2(-.026,.061)*travel;
			float wide = texture(field,pos*.57).r;
			vec2 detail = pos*2.14+wide*.092;
			float mid = texture(field,detail).r;
			float fine = texture(field,detail*2.6).r;
			float level = wide*.61+mid*.27+fine*.12;
			float alpha = gate*smoothstep(.41-.17*veil,.64-.21*veil,level);
			float light = texture(field,pos*.57+vec2(-.016,-.007)).r;
			float shade = clamp(.49+(wide-light)*1.44+(level-.5)*1.35+.29*(mid-.5),0.,1.);
			vec3 bright = mix(vec3(.34,.45,.59),vec3(.99,.974,.94),shade);
			bright *= 1.-.18*smoothstep(20.37,21.56,clock);
			fog = mix(fog,bright,alpha);
			opacity = mix(opacity,1.,alpha*.84);
		}
		damp = mix(opacity,1.,veil);
		pic = mix(pic,fog,damp);
	}
	float noise = texture(field,UV*6.+fract(clock*14.)).r-.5;
	float stripes = sin(FRAGCOORD.y*2.09)*.011;
	vec3 grade = pic*(1.-r*.69-.12*heat)+noise*(.023+.07*heat)+stripes;
	if (pod_lens) {
		// Flare recovery, edge-only colour split and a fixed reflection in the glass.
		vec2 split = p*r*(.006+.009*heat+.012*lens_pulse);
		grade.r += (texture(TEXTURE,uv+split).r-scene.r)*.47*(1.-damp);
		grade.b += (texture(TEXTURE,uv-split).b-scene.b)*.47*(1.-damp);
		float grime = texture(field,p*2.6+.28).r;
		float reflection = exp(-15.*abs(p.y-.21*p.x+.32+.017*sin(clock)));
		grade += vec3(.15,.24,.37)*reflection*grime*(.38+heat+lens_pulse);
		grade *= 1.-.25*lens_pulse-.08*lens_load;
		grade += vec3(.46,.67,.94)*pow(lens_pulse,3.)*(.23+r+.18*grime);
		// Hot gas streams around the lens aperture, leaving the middle readable.
		float radius = length(p*vec2(1.09,1.42));
		float edge = smoothstep(.36,.83,radius+.075*(a-.5));
		float hot = max(heat,.38*smoothstep(20.,22.,clock)*(1.-smoothstep(23.,30.,clock)));
		float az = atan(p.y,p.x)/TAU;
		vec2 flow = vec2(az*2.+.027*(b-.5),radius*.20-clock*.61);
		float plume = texture(field,flow).r+.31*texture(field,flow*vec2(3.,2.)).r;
		float strands = texture(field,vec2(az*5.+a*.013,radius*.12-clock*.78)).r;
		grade *= 1.-.48*edge;
		vec3 fire = mix(vec3(.85,.065,.011),vec3(1.19,.65,.25),smoothstep(.64,1.,plume));
		grade += fire*hot*edge*(.19+.67*smoothstep(.41,.92,plume)+.64*smoothstep(.55,.78,strands));
	}
	grade += vec3(1.,.23,.04)*(r*r*1.68*heat+flash*.35) + vec3(.7,.72,.74)*flash;
	COLOR = vec4(mix(pic,grade,amount),1.);
}
