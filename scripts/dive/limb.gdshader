shader_type sky;
render_mode disable_fog;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
// NASA Blue Marble Next Generation, July 2004, with topography. North at top.
uniform sampler2D earth : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float approach = 0.0;
uniform float clock = 0.0;

// A shared geographic frame fixes the satellite layer to the terrain. Only the
// ray origins move appreciably over the short pass. Rotate west one turn per day.
vec2 project_geo(vec3 p) {
	const float north = radians(39.);
	float lat = asin(clamp(p.y*sin(north)-p.z*cos(north),-1.,1.));
	float lon = atan(p.x,p.y*cos(north)+p.z*sin(north))+radians(121.);
	return vec2(.5+lon/TAU-clock/86400.,.5-lat/PI);
}
float n(vec2 p) { return textureLod(field, p, 0.0).r; }
float puff(vec2 q) {
	return .57*n(q)+.28*n(q*2.38+.45)+.15*n(q*5.7+.17);
}
float hash(vec2 v){
	vec3 p = fract(v.xyx*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 light = normalize(vec3(-.68,.78,.16));
	vec3 sun = normalize(vec3(-.48,-.32,-.85));
	float h = mix(1.078,1.004,approach);
	float survey = smoothstep(-4.,0.,clock);
	if(clock<0.) h = mix(2.55,1.72,survey);
	float dist = -d.y*h;
	float b = h*h-dist*dist;
	float rim = 1.0-sqrt(max(0.0,b));
	float glow = max(0.,dot(d,sun));
	vec2 sp = d.xz / (.2+abs(d.y)) * 180.0;
	float star = smoothstep(.994,1.,hash(floor(sp))) * (1.0-smoothstep(.02,.24,length(fract(sp)-.5)));
	vec3 col = vec3(.0007,.0016,.005) + vec3(.68,.8,1.)*star;
	vec3 air = vec3(.095,.44,1.45);
	if (dist > 0.) {
		col += air * smoothstep(0.,.11,dist) * (.13*exp(-abs(rim)*41.)+1.1*exp(-abs(rim)*284.));
		if(rim>0.) {
			vec3 p = vec3(0.,h,0.)+d*(dist-sqrt(max(0.,1.-b)));
			float day = smoothstep(-.12,.62,dot(p,light));
			float incidence = clamp(-dot(p,d),0.,1.);
			vec2 geo = project_geo(p);
			vec3 topo = textureLod(earth,geo,clock<0. ? 1.4-survey : 0.).rgb;
			float water = smoothstep(.005,.028,topo.b-topo.r);
			vec3 base = topo*1.65+water*vec3(.001,.032,.092);
			base += vec3(.55,.55,.46)*pow(max(0.,dot(reflect(d,p),light)),45.)*.55*water;
			// The main weather deck is about 8 km above the surface. Intersect it
			// independently so the cloud tops rise relative to the distant mountains.
			const float top = 1.00128;
			vec3 cp = (vec3(0.,h,0.)+d*(dist-sqrt(max(0.,top*top-b))))/top;
			vec2 front = vec2(.01,.002);
			vec2 uv = project_geo(cp)+front;
			float lod = clock<0. ? .94-survey*.58 : 0.;
			float cover = textureLod(weather,uv,lod).r;
			float shadow = textureLod(weather,geo+front+vec2(-.00043,.00024),lod+.55).r;
			float edge = textureLod(weather,uv+vec2(-.0007,.00032),lod).r;
			float ridges = clamp((cover-edge)*1.65,-.3,.35);
			float amount = smoothstep(.025,.78,cover);
			float high = smoothstep(.02,.91,cover);
			if(clock>=0.) {
				// Add breakup below satellite resolution without animating the map.
				vec2 q = cp.xz*2.3+vec2(.45,.34);
				float cells = puff(q);
				float fine = puff(q*5.33+cells*.026);
				float detail = cells*.63+fine*.37-.5;
				cover *= .94+detail*.61;
				amount = smoothstep(.055,.78,cover+detail*.63);
				high = clamp(high*.86+detail*1.13,0.,1.);
				// Low, sunlit towers ahead of the entry path.
				float near_deck = smoothstep(.33,.98,approach);
				if(near_deck>0.) {
					vec2 local = cp.xz*7.75+vec2(.05,.92);
					float detail_top = puff(local*4.3+cells*.025);
					float bank = .49*puff(local)+.33*cells+.09*fine+.09*detail_top;
					float sunny = puff(local+vec2(-.016,.006));
					float thickness = smoothstep(.419,.601,bank+.039*cover);
					amount = max(amount,near_deck*thickness);
					high = mix(high,clamp(.19+.61*thickness+(bank-sunny)*2.6+.92*(detail_top-.5),0.,1.),near_deck*thickness);
					shadow = max(shadow,near_deck*smoothstep(.41,.60,puff(p.xz*7.75+vec2(.036,.925))));
				}
			}
			base *= 1.-.56*smoothstep(.08,.77,shadow);
			vec3 vapour = mix(vec3(.19,.30,.48),vec3(1.06,1.14,1.21),high)+ridges*.49;
			base = mix(base,vapour,amount*.98);
			float mist = exp(-incidence*7.);
			col = base*(.054+day*.73) + vec3(.014,.075,.205)*(.22+mist);
			col = mix(col,vec3(.31,.64,1.25),mist*.77);
			col += air * .8*exp(-rim*220.);
		}
	}
	col += vec3(1.0,.65,.37) * (pow(glow,25.)*.12+pow(glow,260.)*.55+pow(glow,2300.)*2.+smoothstep(.99991,.99994,glow)*12.);
	COLOR = col;
}
