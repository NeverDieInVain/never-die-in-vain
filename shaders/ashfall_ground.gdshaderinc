// A finite fracture per damaged patch. Linear folds give the break a different
// direction at each scale. Keep the long split and its two forks in the same frame.
float ashfall_split(float x, vec4 phase) {
	vec4 v = abs(fract(x*vec4(.133,.43,1.21,3.73)+phase)-.5)-.25;
	return dot(v,vec4(2.34,.92,.37,.126));
}

// Signed distance in metres, with subpixel coverage and a narrow chipped lip.
float ashfall_cut(float d, float width, float px, float grit) {
	float aa = max(px*.56,.003);
	float groove = 1.-smoothstep(max(width-aa,0.),width+aa,abs(d));
	float lip = 1.-smoothstep(.0,aa+width*.73,abs(d-width*1.8));
	return (groove*(.51+.17*grit)-.12*lip)*min(1.,width/aa);
}

float ashfall_fracture(vec2 p, float fw, float weather, float grain) {
	// No high-frequency detail on distant blocks or at grazing angles.
	if (fw >= .48) { return 0.; }
	vec2 tile = mat2(vec2(.8,.6),vec2(-.6,.8))*p/16.;
	vec2 id = floor(tile);
	vec2 seed = hs_hash2(id);
	vec2 more = hs_hash2(id+vec2(74.1,28.4));
	vec2 q = (fract(tile)-.5)*16. - (more-.5)*3.2;
	float angle = seed.x*6.2831853;
	vec2 axis = vec2(cos(angle),sin(angle));
	vec2 local_p = vec2(dot(q,axis),dot(q,vec2(-axis.y,axis.x)));
	float half_len = 2.6+seed.y*3.42;
	float x = local_p.x;
	float t = x/half_len;
	float y = local_p.y-ashfall_split(x,vec4(seed,more));
	float chips = clamp((grain-.66)*1.4,0.,1.);
	float width = mix(.018,.061,more.y)*(.67+.63*chips);
	float taper = 1.-smoothstep(.21,1.,abs(t));
	float cut = ashfall_cut(y,width*taper,fw,chips);

	// Opposite-sided, unequal branches taper out into the intact surface.
	vec2 u = vec2(x+half_len*(.11+.42*more.x),half_len*(.03+.27*more.y)-x);
	vec2 slope = vec2(.61+.46*more.y,.72+.55*seed.x);
	vec2 reach = half_len*vec2(.24+.39*seed.x,.19+.27*more.x);
	vec2 fork = vec2(y,-y) - slope*u;
	fork += .27*(abs(fract(u*1.07+seed)-.5)-abs(seed-.5));
	vec2 strength = smoothstep(vec2(0.),vec2(.09),u)*(1.-smoothstep(.15*reach,reach,u));
	cut = max(cut,ashfall_cut(fork.x,width*.58*strength.x,fw,chips));
	cut = max(cut,ashfall_cut(fork.y,width*.43*strength.y,fw,chips));
	float damaged = smoothstep(.18,.58,weather+.34*(seed.y-.5));
	return cut*damaged*(1.-smoothstep(.12,.48,fw));
}

// Both terrain styles use these metres in world space. The roads cannot flicker against terrain.
vec3 ashfall_streets(vec2 p, float fw, vec4 hp, float pitch) {
	vec2 d = abs(mod(p + pitch*.5, pitch) - pitch*.5);
	vec2 street = floor(p/pitch+.5);
	vec2 width = mix(vec2(14.0),vec2(25.0),1.0-step(vec2(.5),mod(abs(street),4.0)));
	vec2 edge = d-width;
	bool ns = edge.x < edge.y;
	float cross_d = ns ? d.x : d.y;
	float along = ns ? p.y : p.x;
	float curb = min(edge.x,edge.y);
	float end = max(edge.x,edge.y);
	float aa = clamp(fw,.035,6.);
	float road = 1.0-smoothstep(-aa,aa,curb);
	float ver = style_vnoise(p*.024);
	float soot = style_vnoise(p*.009+5.);
	float stains = style_vnoise(p*.14);
	// Filter dust and aggregate at grazing angles. Narrow street markings
	// get area coverage instead of switching on and off between frames.
	float grain = mix(texture(hive_dust_tex,p/5.0).r/HIVE_DUST_MEAN.r,1.,smoothstep(.16,1.25,fw));
	vec3 stone = mix(texture(hive_slate_tex,p/14.0).rgb/HIVE_SLATE_MEAN,vec3(1.),smoothstep(.65,3.8,fw));
	vec2 joint = abs(mod(p+5.,10.)-5.);
	float seam = (1.0-smoothstep(.0,aa+.09,min(joint.x,joint.y)))*min(1.,.22/aa);
	float part = mix(hs_hash2(floor(p/vec2(48.,53.))).x,.5,smoothstep(5.,33.,fw));
	vec3 block = mix(vec3(.355,.346,.327),vec3(.50,.485,.45),part);
	block *= 1.0-.34*seam;
	// Disappearing kerbs, faded median, lane dashes, stop bars and the remnants of crosswalks.
	vec3 asphalt = vec3(.254,.26,.267) * (.85+.29*stains+.19*ver);
	vec3 base = mix(block,asphalt,road);
	base *= 1.0 + .23*(1.0-smoothstep(.25,aa+1.,abs(curb-1.)));
	float paint = smoothstep(.29,.7,stains*.56+ver*.44)*min(1.,.45/aa);
	float dash = (1.-smoothstep(0.,.19+aa,abs(mod(cross_d+2.25,4.5)-2.25)))*(1.-smoothstep(3.5-aa,3.5+aa,abs(mod(along-2.5,12.)-6.)));
	float line = (1.-smoothstep(.0,.24+aa,abs(curb+1.5)));
	float bars = (1.-smoothstep(1.35,1.65+aa,abs(end-4.)))*mix(1.-smoothstep(.45-aa,.45+aa,abs(mod(cross_d-.45,1.8)-.9)),.5,smoothstep(.24,.9,aa));
	float median = 1.-smoothstep(.05,.26+aa,abs(cross_d-.42));
	base += paint*road*(vec3(.36,.34,.30)*(bars + max(line,dash)*smoothstep(6.,9.,end)) + vec3(.38,.24,.08)*median*smoothstep(6.,10.,end));
	float burn = smoothstep(.47,.71, .47*soot+.27*stains+.26*ver + .26*hp.r+.32*hp.g);
	base = mix(base,vec3(.32,.285,.247)*stone,.36*burn);
	base *= (.78+.34*ver+.15*stains)*mix(vec3(1.),stone,.39)*mix(1.,grain,.61);
	base *= (1.-.52*hp.r)*(1.-.57*hp.g)*(1.-.37*burn);
	// Veins of fractured concrete, drifts of coal dust and scraps of the foundations.
	vec2 off = vec2(style_vnoise(p/6.),style_vnoise(p/8.+3.))-.5;
	float ash = style_vnoise(p/62.+off*.09);
	float abraded = smoothstep(.49,.78,ash*.51+stains*.23+ver*.26+.08*hp.r);
	vec2 cell = abs(mod(p+off*.45,vec2(29.,19.))-vec2(14.5,9.5));
	float trench = (1.-smoothstep(.0,1.1+aa,min(cell.x,cell.y)))*min(1.,1.6/aa);
	base *= 1.-trench*.39*(1.-road)*smoothstep(.3,.65,ver);
	float drift = (.26+.48*stains+.26*soot)*(.53+.47*grain);
	vec3 dirt = mix(vec3(.235,.218,.207),vec3(.49,.433,.36),drift)*stone;
	base = mix(base,dirt,abraded*.91);
	float fracture = ashfall_fracture(p,fw,ash+.14*hp.g+.1*hp.r,grain);
	base *= (1.-fracture*(1.-.72*abraded))*(1.-.31*hp.g);
	// The four baked channels hold foundations, burnt bowls, the advancing
	// rock shelf and ejecta. Reuse the existing material samples for all four.
	float rim = hp.a;
	float rock = smoothstep(.08,.76,hp.b);
	float wear = smoothstep(.12,.66,max(max(rim,rock),hp.g)+.21*(ver+stains-1.));
	vec3 scree = mix(vec3(.18,.157,.139),vec3(.48,.39,.296),drift);
	scree = mix(scree,vec3(.235,.218,.203)*(.73+.44*soot),rock);
	scree *= (.56+.59*ver+.22*stains)*mix(vec3(1.),stone,.89)*(.27+.73*grain);
	scree *= (1.-.61*hp.g)*(1.+.45*rim)*(1.-.21*burn);
	base = mix(base,scree,wear*(.72+.28*smoothstep(.21,.73,ash)));
	return base;
}
