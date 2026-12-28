shader_type spatial;
// A town's asphalt streets (Props._street / _street_poly / paved_street: THE SEAWALL's Shiomi, its ring road and its curved arterials).
// One mesh for all of them. Made on the main road's own recipe (terrain_pl.gdshader's ROAD v2), the Developer 2026-11-08: "those roads
// are still hideous and look cartoonish / untextured": GPT's painted tarmac broken up by the ground's brush masses (paint_tex), the
// wheel paths paler and polished with oil dark between them, grime tracked in along the edges, the road-space crack tile
// (road_crk: hairline cracks, tar-sealed cracks, repair patches), and the paint faded in long stretches, flaked, worn through to the
// aggregate and wavering as hand-painted lines do; the kerb a dull, stained concrete lip, not a pale outline. The paint and the kerbs
// stop short of the piece's ends (each piece runs junction to junction: the crossing's square plain asphalt where two overlap).
//   UV.x metres along the piece, UV.y 0..1 across it; UV2.x its width, UV2.y its length.
render_mode cull_disabled;

uniform sampler2D tarmac : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D road_crk : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float walk = 3.0;  // m of pavement either side of the asphalt (Props.STREET_WALK)
// A zone's "far_roads" (KUNIHARA 2026-12-13, the Developer "road looks a little broken in places"): its long country roads are seen from
// kilometres off, where the coarse far ground stood through them in dark pieces and the thin lines, smeared a pixel wide at full
// strength, turned the rest white. far_lift: past ~250 m the road rides a little over the ground and is drawn as if nearer (its place
// on the screen is the same); far_lines: the lines fade as they get thinner than a pixel.
uniform float far_lift = 0.0;
uniform float far_lines = 0.0;
uniform bool boulevards = false;  // Sado city strips end at the actual junction mouth.

varying vec3 v_wp;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (far_lift > 0.5) {
		float off = max(distance(v_wp, CAMERA_POSITION_WORLD) - 250.0, 0.0);
		VERTEX.y += min(off * 0.003, 7.0);
		// (along the eye's own line: never by POSITION, which once written anywhere must be written always: every other street was gone)
		VERTEX = mix(VERTEX, (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz, 0.012 * smoothstep(0.0, 800.0, off));
	}
}

// Antialias a stripe with half-width r, then lose it at distance instead of widening it.
float stripe(float d, float r, float pixel) {
	float a = max(0.01, pixel * 0.5);
	return (1.0 - smoothstep(max(0.0, r - a), r + a, abs(d))) * min(1.0, r / a);
}

void fragment() {
	float w = UV2.x;
	float len = UV2.y;
	float s = UV.x;
	float acr = (UV.y - 0.5) * (w + 2.0 * walk);  // metres from the centre line
	float ea = abs(acr);
	float side = acr < 0.0 ? 0.0 : 7.0;
	vec2 wxz = v_wp.xz;
	float fw = max(fwidth(s), fwidth(acr));  // (a pixel's size here, m)
	float aa = fw + 0.01;
	mat2 tr = mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96));
	vec4 tm = texture(tarmac, tr * wxz / 6.0 + 0.13);
	vec4 V2 = texture(paint_tex, wxz / 210.0 + 0.71);
	vec4 B = texture(paint_tex, wxz / 19.0 + 0.41);
	// (THE JUNCTION'S SQUARE, the Developer 2026-11-16: "lots of flickering roads where they overlap": two pieces lie in it at one height,
	// each with its own wheel paths, grime, cracks and patches laid along itself, so they fought pixel by pixel. In the square only what's
	// laid in the world is drawn: the same from either piece, no fight to see)
	float jn = 1.0 - smoothstep(w * 0.5 + walk, w * 0.5 + walk + 1.5, min(s, len - s));
	// ---- the asphalt: the swatch, the broad brush masses, warm and cool
	vec3 asph = tm.rgb * vec3(1.0, 0.98, 0.93) * (0.8 + 0.16 * V2.a) * (0.9 + 0.16 * B.a);
	asph += vec3(0.016, 0.009, -0.006) * (B.a - 0.5) * 2.0 + vec3(-0.006, -0.002, 0.009) * (V2.a - 0.5) * 2.0;
	if (boulevards) {
		// Strips are already clipped to the junction, including the tyre tracks.
		jn = 1.0 - smoothstep(2.0, 8.0, min(s,len-s));
		// Hold a consistent aggregate colour across broad, exposed junctions.
		asph = mix(asph, vec3(0.107,0.103,0.098), 0.28);
	}
	if (boulevards && len <= 0.0) {
		// Junction-local metres. Reuse the ground samples above and skip
		// the strip's kerbs, traffic tracks and lane shader on these faces.
		vec2 pixel = max(fwidth(UV), vec2(0.01));
		float px = max(pixel.x,pixel.y);
		vec2 slab = UV / vec2(34.0, 9.0);
		vec2 cell = floor(slab);
		vec2 edge = min(fract(slab), 1.0 - fract(slab)) * vec2(34.0,9.0);
		float resurface = smoothstep(0.65,0.74,hash12(cell + floor(w + len)));
		asph *= 1.0 - 0.19 * resurface * smoothstep(0.0,0.14 + px,min(edge.x,edge.y));
		if (len < -0.5) {
			// Avenues that continue through a T or oblique crossroads.
			float lateral = abs(UV.y)-w*0.25;
			float gap = stripe(mod(UV.x+1.5,6.0)-3.0,0.9,pixel.x);
			float lead = stripe(abs(lateral)-5.9,0.115,pixel.y) * gap;
			asph *= 1.0 - 0.095*stripe(lateral,6.0,pixel.y);
			asph = mix(asph,vec3(0.58,0.57,0.53),lead*0.51);
		}
		if (len < -25.0) {
			// Broken turn guides around the four corners, inside the kerb.
			vec2 q = abs(UV);
			float corner = -len >= 60.0 ? 24.0 : 15.0;
			vec2 bend = vec2(-len,w) * 0.5 + corner - q;
			float arc = stripe(length(bend) - (corner+10.0), 0.27, px);
			float dash = stripe(mod(bend.x - bend.y,7.0)-3.5,1.75,px);
			float guides = arc * dash * smoothstep(0.0, 1.0, min(bend.x,bend.y));
			asph = mix(asph, vec3(0.77,0.75,0.68), guides * (0.42 + 0.24*B.a) * (1.0-smoothstep(0.5,1.9,px)));
		}
		ALBEDO = asph * 0.8;
		ROUGHNESS = 0.91;
		SPECULAR = 0.2;
	} else {
		// the wheel paths paler and polished, the oil dark between them
		float wob = vnoise(vec2(s / 23.0, side + 47.0)) - 0.5;
		float lane = abs(ea - w * 0.25 + 0.4 * wob);
		float track = 1.0 - smoothstep(0.25, 0.7, abs(lane - 0.95));
		float oil = (1.0 - smoothstep(0.15, 0.6, lane)) * smoothstep(0.3, 0.7, B.a * 0.7 + V2.a * 0.3);
		track *= 1.0 - jn;
		oil *= 1.0 - jn;
		asph = mix(asph, vec3(dot(asph, vec3(0.333))) * 1.06, track * 0.35) * (1.0 + 0.03 * track);
		asph *= 1.0 - 0.08 * oil;
		// grime and grit tracked in along the edges
		float grime = smoothstep(w * 0.5 - 2.0 - 0.6 * vnoise(vec2(s / 7.0, side)), w * 0.5 - 0.3, ea);
		asph = mix(asph, vec3(0.33, 0.31, 0.27) * (0.85 + 0.3 * tm.a), grime * 0.35 * (1.0 - jn));
		// ---- cracks, tar seals and repair patches (the main road's road-space tile)
		vec2 ruv = vec2(acr / 32.0 + 0.5, s / 32.0);
		vec4 ck = texture(road_crk, ruv);
		float far = smoothstep(0.04, 0.16, fw);
		float crk_on = smoothstep(0.4, 0.7, vnoise(vec2(acr / 13.0, s / 41.0) + 5.3)) * (1.0 - jn);
		float dc = ck.r * 0.3;
		float aac = max(fwidth(dc), 0.002);
		float crk = (1.0 - smoothstep(0.02, 0.02 + aac, dc)) * crk_on * (1.0 - far);
		asph *= 1.0 - 0.3 * crk;
		float seal_on = smoothstep(0.3, 0.55, vnoise(vec2(acr / 17.0, s / 57.0) + 9.1)) * (1.0 - jn);
		float ds = (ck.g - 0.5) * 0.4;
		float aas = max(fwidth(ds) * 0.7, 0.002);
		float tar = (1.0 - smoothstep(-aas, aas, ds)) * seal_on * (1.0 - smoothstep(0.2, 0.6, fw));
		asph = mix(asph, vec3(0.13, 0.13, 0.14), tar * 0.8);
		float pid = floor(ck.a * 20.0 + 0.5);
		if (pid > 0.5 && jn < 0.99 && hash12(vec2(pid, floor(s / 32.0)) + 61.0) < 0.4) {
			float dp = (ck.b - 0.5) * 2.0;
			float aap = max(fwidth(dp) * 0.7, 0.003);
			float inp = 1.0 - smoothstep(-aap, aap, dp);
			asph = mix(asph, asph * vec3(0.8, 0.8, 0.83), inp * (1.0 - jn));
			float seam = (1.0 - smoothstep(0.015, 0.015 + aap, abs(dp + 0.01))) * (1.0 - smoothstep(0.08, 0.3, fw));
			asph = mix(asph, vec3(0.13, 0.13, 0.14), seam * 0.35 * (1.0 - jn));
		}
		// ---- out of the junction's square: the kerbs; the paint further in again
		float junc = min(s, len - s);
		float kerb_on = smoothstep(w * 0.5 - 0.2, w * 0.5 + 0.2, junc);
		if (ea > w * 0.5 && junc < w * 0.5 + walk) {
			discard;  // (the pavement stops at the crossing's mouth: the other street's own goes on round)
		}
		bool boulevard = boulevards && w >= 30.0 && len > 38.0;
		float paint_on = boulevard ? smoothstep(10.0, 12.0, junc) : smoothstep(w * 0.5 + 2.0, w * 0.5 + 3.0, junc);
		// ---- the paint: faded in long stretches, flaked in patches, worn through to the grain, thinner in the wheel paths, wavering
		float fade_l = mix(0.5, 0.9, vnoise(vec2(s / 25.0, side + 21.0)));
		float flake = smoothstep(0.5, 0.8, vnoise(vec2(s / 3.0, side + ea * 0.6 + 23.0)));
		float cov = fade_l * (1.0 - 0.7 * flake) * (1.0 - 0.4 * track);
		float thru = clamp((cov - 1.0 + (1.0 - tm.a) * 0.9 + 0.35 * B.a) * 5.0, 0.0, 1.0);
		float paint = mix(thru, cov * 0.8, far);
		if (boulevard) {
			paint = max(0.28, paint);
		}
		float lwav = 0.05 * wob + 0.02 * (vnoise(vec2(s / 0.9, side + 29.0)) - 0.5);
		float lwe = 0.03 * (vnoise(vec2(s / 0.35, side + 51.0)) - 0.5);
		vec3 white = mix(vec3(0.58, 0.57, 0.53), vec3(0.48, 0.47, 0.44), vnoise(vec2(s / 13.0, side + 53.0)));
		float eo = w * 0.5 - 0.75;
		float al = far_lines > 0.5 ? fwidth(acr) + 0.01 : aa;
		float edge = smoothstep(eo - 0.15 + lwav - lwe - al, eo - 0.15 + lwav - lwe, ea) * (1.0 - smoothstep(eo + lwav + lwe, eo + lwav + lwe + al, ea));
		edge *= far_lines > 0.5 ? sqrt(0.15 / (0.15 + max(al - 0.05, 0.0))) : 1.0;  // (its root: a little more than its share, or it goes too soon)
		asph = mix(asph, white * (0.88 + 0.22 * tm.a), edge * paint_on * paint * (boulevard ? 0.0 : 1.0));
		vec3 yel = mix(vec3(0.68, 0.58, 0.3), vec3(0.58, 0.52, 0.35), vnoise(vec2(s / 17.0, 91.0)));
		float ctr = 1.0 - smoothstep(0.08 + lwe, 0.08 + lwe + al, abs(acr - lwav * 0.5));
		ctr *= far_lines > 0.5 ? sqrt(0.16 / (0.16 + max(al - 0.05, 0.0))) : 1.0;
		float along_pixel = fwidth(s);
		if (boulevard) {
			// Traffic uses the middle of each carriageway. Everything else
			// here, including the intermittent central paving, stays flush.
			bool wide = w >= 60.0;
			float travel = ea - w*0.25;
			float approach = step(0.0, acr * (s-len*0.5));
			// Integer pattern shared with SadoTown._bayside. Use metre
			// rounding so interpolation noise cannot change an entire bay.
			float block_id = floor(len + 0.5);
			float run = hash12(vec2(block_id,17.0));
			float frontage = mod(block_id+side*3.0,11.0)/11.0;
			float turn = (1.0 - smoothstep(23.0,51.0,junc)) * approach;
			float half_road = wide ? 5.9 : 2.25;
			float inside = half_road + turn * 3.55 * step(84.0,len);
			float outer = half_road + (wide ? 0.0 : 1.5 * frontage);
			float carriage = max(-travel-inside,travel-outer);
			float open = smoothstep(7.0,15.0,junc);
			float apron = wide ? 12.0 : 3.5;
			float bay = mod(s+frontage*19.0,35.0);
			float access = smoothstep(1.0,4.0,min(bay,35.0-bay));
			float plots = mod(floor((s+frontage*19.0)/35.0)*5.0+block_id+side,11.0)/11.0;
			float parking = step(0.35,plots) * access * smoothstep(15.0,22.0,junc);
			float setback = apron - parking * (wide ? 4.8 : 1.4);
			float paved = smoothstep(setback-aa,setback+aa, travel);
			float median = smoothstep(0.6-aa,1.0+aa, -travel-inside);
			float split = mod(s+run*23.0, 53.0+run*16.0);
			float island = smoothstep(4.0,8.0,min(split,53.0+run*16.0-split));
			median *= island * smoothstep(12.0,19.0,junc);
			vec3 blocks = mix(asph*1.35,vec3(0.255,0.237,0.213),0.37);
			float seam = stripe(mod(s,2.4)-1.2,0.035,along_pixel);
			blocks *= 1.0-0.14*seam;
			asph = mix(asph,blocks * mix(vec3(1.09,0.88,0.76),vec3(0.9,0.99,1.0),plots),paved*open);
			asph = mix(asph,blocks*vec3(0.95,0.96,0.86),median);
			if (wide) {
				// Break the paved strip into low groundcover panels with
				// inset borders and gaps for access across the centre.
				float bed_len = 53.0+run*16.0;
				float margin = mix(10.0,6.7,run);
				// Two metre central path. Splay the ends in plan and give
				// the panels a narrow stone border so the edges read at speed.
				float d = max(ea-margin,1.15-ea);
				float cap = max(10.0-min(split,bed_len-split),20.0-junc);
				d = max(d,cap+max(0.0,ea-margin+2.5));
				float stone = stripe(d-0.2,0.23,fw);
				float bed = 1.0-smoothstep(-0.12-aa,0.05+aa,d);
				vec3 greens = mix(vec3(0.076,0.102,0.043),vec3(0.135,0.158,0.077),B.a);
				greens *= 0.70 + 0.60 * tm.a;
				float border = smoothstep(-1.0-aa,-0.03+aa,d);
				asph = mix(asph,greens*(1.0-0.32*border),bed);
				asph = mix(asph,blocks*1.4,stone);
				// A few empty service accesses have repaired concrete slabs.
				float joint = stripe(mod(travel,1.6)-0.8,0.035,al);
				asph *= 1.0 - 0.16*joint*max(paved,median)*(1.0-bed);
				float service = stripe(travel-11.9,0.10,al);
				asph = mix(asph,white,service*(1.0-parking)*open*0.36);
			}
			// Short bus / loading bays on some frontages. Other lots have
			// perpendicular parking ticks behind the local access lane.
			float curb = travel-apron;
			float loading = step(0.73,plots);
			float pocket = stripe(curb+(wide ? 2.5 : 0.85),wide ? 2.35 : 0.8,al) * parking;
			asph = mix(asph,asph*vec3(1.43,0.67,0.55),pocket*loading);
			// The centre of a parked vehicle is (spot + 0.5) * 2.8.
			float ticks = stripe(mod(bay+1.4,2.8)-1.4,0.082,along_pixel);
			float lanes = wide ? pocket * (1.0-loading) * ticks : 0.0;
			float dash = stripe(mod(s,10.0)-5.0,2.15,along_pixel);
			float through = wide ? stripe(abs(travel)-1.92,0.11,al) * dash : 0.0;
			float fork = stripe(travel+half_road,0.11,al) * smoothstep(0.4,2.7,inside-half_road);
			lanes = max(lanes, max(max(through,fork),stripe(travel-outer,0.12,al))*paint_on);
			if (!wide) {
				asph = mix(asph,asph*vec3(0.65,1.65,1.19),stripe(travel-outer-0.7,0.53,al)*open*(1.0-parking));
			}
			// A flush pedestrian refuge joins the two halves of a crossing.
			if (wide) {
				float pad = stripe(junc-4.35,2.45,along_pixel) * stripe(ea,8.3,al);
				asph = mix(asph,blocks*1.15,pad);
				asph = mix(asph,vec3(0.58,0.37,0.082),pad*stripe(ea-7.53,0.32,al)*0.8);
			}
			float crossing = stripe(mod(ea,1.10)-0.55,0.245,al) * stripe(junc-4.35,2.05,along_pixel);
			crossing *= smoothstep(wide ? 8.0 : 1.0,wide ? 8.6 : 1.6,ea);
			float stop = stripe(junc-9.35,0.26,along_pixel)*approach*(1.0-smoothstep(0.1,0.4,carriage));
			lanes = max(lanes,stop);
			float wear = min(1.0,0.13+paint+0.16*crossing);
			asph = mix(asph,white,max(lanes,crossing)*wear*(1.0-smoothstep(0.5,1.6,fw)));
			ctr = stripe(travel+inside,0.135,al);
			yel = vec3(0.86,0.48,0.09);
		}
		asph = mix(asph, yel * (0.9 + 0.2 * tm.a), ctr * paint_on * paint);
		// ---- the kerb: a low concrete lip at the asphalt's edge, its shadow in the gutter; the pavement's slabs beyond it
		float kerb = smoothstep(w * 0.5 - aa, w * 0.5, ea) * (1.0 - smoothstep(w * 0.5 + 0.3, w * 0.5 + 0.3 + aa, ea));
		float gutter = smoothstep(w * 0.5 - 0.35, w * 0.5, ea) * (1.0 - smoothstep(w * 0.5, w * 0.5 + aa, ea));
		asph *= 1.0 - 0.35 * gutter * kerb_on;
		if (boulevard && ea > w*0.5-0.85) {
			// Precast drainage channel and occasional slotted cast-iron cover.
			float lip = w*0.5-ea;
			float channel = stripe(lip-0.29,0.28,al);
			float joint = stripe(mod(s,1.6)-0.8,0.034,along_pixel);
			float grate = stripe(mod(s,22.4)-11.2,0.73,along_pixel);
			float slots = stripe(mod(s,0.155)-0.077,0.037,along_pixel);
			vec3 concrete = vec3(0.32,0.31,0.28)*(0.75+0.25*B.a)*(1.0-joint*0.65);
			vec3 cover = vec3(0.082,0.085,0.088)*(1.0-slots*0.87);
			asph = mix(asph,mix(concrete,cover,grate),channel*smoothstep(1.2,3.0,junc));
		}
		vec3 kc = vec3(0.5, 0.49, 0.46) * (0.82 + 0.3 * tm.a) * mix(0.82, 1.04, vnoise(vec2(s / 2.3, side + 3.0)));
		kc *= mix(1.0, 0.82, (1.0 - smoothstep(0.03, 0.03 + fw, abs(fract(s) - 0.5) - 0.47)) * (1.0 - far));  // (its 1 m stones' joints)
		if (ea > w * 0.5 + 0.3) {
			// the pavement: GPT's concrete at slab scale, 1.5 m slabs (joints across and one along), weathered, darker toward its outer edge
			vec3 slab = texture(concrete_tex, wxz / 9.0 + 0.3).rgb * vec3(0.98, 0.97, 0.94) * (0.86 + 0.18 * B.a);
			float wo = ea - w * 0.5 - 0.3;
			float jx = abs(fract(s / 1.5) - 0.5) * 1.5;
			float jy = abs(fract(wo / 1.35 + 0.5) - 0.5) * 1.35;
			float joint = (1.0 - smoothstep(0.02, 0.02 + fw, 0.75 - jx)) + (1.0 - smoothstep(0.02, 0.02 + fw, 0.675 - jy));
			slab *= 1.0 - 0.14 * clamp(joint, 0.0, 1.0) * (1.0 - far);
			slab = mix(slab, vec3(0.34, 0.33, 0.29), 0.3 * smoothstep(walk - 1.0, walk, wo) + 0.15 * smoothstep(0.55, 0.85, vnoise(wxz / 4.0 + 3.0)));
			asph = slab;
		}
		asph = mix(asph, kc, kerb * kerb_on);
		ALBEDO = asph * 0.8;  // (lit as a mesh, the map road by the ground's own light: kept from reading paler than the road it joins)
		ROUGHNESS = mix(0.93, 0.8, tar);
		SPECULAR = 0.2;
	}
}
