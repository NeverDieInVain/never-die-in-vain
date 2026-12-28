shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Shared by the whole city. R < 1 is a parcel of smoke, R = 1 or 2 a flame.
// G is the burn scale, B the site's phase and A the individual card's variation.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
global uniform vec4 wx_wind;
global uniform vec4 wx_ground;
varying flat vec4 parcel;
varying flat float opacity;

void vertex() {
	float part = INSTANCE_CUSTOM.r;
	float k = INSTANCE_CUSTOM.g;
	float seed = INSTANCE_CUSTOM.b;
	float pattern = INSTANCE_CUSTOM.a;
	vec3 center = MODEL_MATRIX[3].xyz;
	float range_end = min(5650., 950. + k * 3600.);
	float d = length(CAMERA_POSITION_WORLD - center);
	float fade = 1. - smoothstep(range_end * .64, range_end, d);
	vec2 size;
	vec2 shift = vec2(0.);
	if (part < 1.) {
		// Each fire has one rise rate, so parcels stay spread through the column.
		float t = fract(part + seed + TIME * (.032 + .023 * seed));
		float h = t * (.48 + .52 * t);
		float curl = pattern * 6.283 + t * 4.;
		vec2 wind = wx_wind.xy * min(1., 10. / max(.1, wx_wind.z));
		center.xz += k * (wind * (15. + 6. * seed) * t * t + vec2(sin(curl),cos(curl)) * t * 13.);
		center.y += k * (6. + h * (151. + 62. * seed));
		size = k * (22. + 93. * sqrt(t)) * vec2(.93 + .26 * pattern, 1.3);
		fade *= smoothstep(0., .048, t) * (1. - smoothstep(.39, 1., t));
		parcel = vec4(t, pattern, seed, 0.);
	} else {
		float side = part - 1.;
		float flicker = sin(TIME * 5. + pattern * 20.);
		// The smaller lick burns at a fixed point to one side of the main fire.
		center.xz += side * k * 11. * vec2(cos(seed * 6.283), sin(seed * 6.283));
		size = k * (1. - .4 * side) * vec2(43., 33. + flicker * 2.5);
		shift.y = .39;
		fade *= 1. - .55 * wx_ground.x;
		float lean = clamp(dot(INV_VIEW_MATRIX[0].xz, wx_wind.xy) * .016, -.18, .18);
		parcel = vec4(lean, pattern, seed, 1.);
	}
	vec3 cam = (VIEW_MATRIX * vec4(center, 1.)).xyz;
	// Limit close-up overdraw when flying directly through a plume. Collapse
	// invisible cards in the vertex stage even when their district is in view.
	opacity = fade * smoothstep(.36, 1.02, length(cam) / size.x);
	cam.xy += (VERTEX.xy + shift) * size * step(.001, opacity);
	POSITION = PROJECTION_MATRIX * vec4(cam, 1.);
}

void fragment() {
	vec2 q = UV - .5;
	vec2 offset = parcel.yz * 5.;
	if (parcel.w < .5) {
		float t = parcel.x;
		float roll = texture(noise_tex, q * .42 + offset + vec2(0., TIME * .028)).g;
		float detail = texture(noise_tex, q * 1.53 + offset.yx + vec2(.007, .051) * TIME).b;
		float billow = .7 * roll + .3 * detail;
		float edge = length(q) + .36 * (.5 - billow);
		float body = (1. - smoothstep(.08, .48, edge)) * (1. - smoothstep(.40, .50, length(q)));
		float soot = .016 + .033 * parcel.z + t * .096 + (.55 - billow) * .058;
		float heat = (1. - smoothstep(0., .2, t)) * billow;
		ALBEDO = vec3(.99, .94, .91) * soot + vec3(.56, .083, .009) * heat;
		ALPHA = body * opacity * .81;
	} else {
		float y = 1. - UV.y;
		vec2 p = vec2(q.x - parcel.x * y * y, y);
		float speed = TIME * (.31 + .18 * parcel.y);
		float roll = texture(noise_tex, p * vec2(.69,.30) + offset - vec2(0., speed * .48)).g;
		float tips = texture(noise_tex, p * vec2(1.96,.73) + offset.yx - vec2(.02, speed)).b;
		float x = abs(p.x + (roll - .5) * y * .32);
		float fuel = .69 + (roll - .5) * .59 + (tips - .5) * .43 - y - x * 1.47;
		float base = smoothstep(.02, .15, y) * (1. - smoothstep(.28, .49, abs(q.x)));
		float tongue = smoothstep(.0, .115, fuel) * (1. - smoothstep(.78, .98, y));
		float glow = 1. - smoothstep(.0, .48, length(vec2(q.x, (y - .24) * .72)));
		vec3 fire = mix(vec3(1.45,.038,.002), vec3(5.3,.83,.018), smoothstep(.05, .39, fuel));
		fire += vec3(2.5,2.9,.61) * smoothstep(.35,.64,fuel);
		ALBEDO = mix(vec3(2.6,.16,.005), fire, tongue);
		ALPHA = base * opacity * min(1., tongue + .57 * glow * glow);
	}
}
