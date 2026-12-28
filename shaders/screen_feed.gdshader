shader_type spatial;
render_mode unshaded, cull_disabled;
// A cockpit display panel showing the head-sensor camera feed.
// Each fragment looks up the feed along the line from the nominal eye point, so with the
// pilot's head at rest the panels line up like one window; when the head moves, the picture
// stays on the panels and the seams show. It's a screen, not glass.

uniform sampler2D feed : filter_nearest, repeat_disable;
uniform mat3 sensor_inv = mat3(1.0); // cockpit space -> sensor camera space (commanded aim only)
uniform float tan_h = 1.0;
uniform float tan_v = 0.6;
uniform float brightness = 1.0;
uniform float static_amount = 0.0; // signal loss
uniform float flash = 0.0;
uniform vec3 tint = vec3(1.0);
// The main head sensor, used wherever it sees this part of the panel (it follows the pilot's
// look, carries the mech's arms, and fills gaps the panel's own sensor can't see).
uniform sampler2D main_feed : filter_nearest, repeat_disable;
uniform mat3 main_inv = mat3(1.0);
uniform float main_tan_h = 1.0;
uniform float main_tan_v = 0.6;
// COCKPIT VIEW NEW (cockpit.gd _fit_main): the main sensor's frustum is off-centre, fitted to the
// pilot's view: its centre in tangent space (0 in CLASSIC), and whether this panel's own sensor is
// live (CLASSIC) or idle (NEW: the main sensor covers every panel the pilot can see).
uniform vec2 main_tan_c = vec2(0.0);
uniform bool use_own = true;
// 1: SPEED SMEAR STRONG's interlace tear; 0: none (SUBTLE / OFF).
uniform float smear_tear = 1.0;
// --ckdebug: tint each pixel by where it came from (green main, blue own sensor, red stretched).
uniform int debug_src = 0;
// Speed (set by SpeedFx): an analog smear, ghosting and interlace tear growing toward the edges
// of the view with airspeed, and a little chroma split on boost. The centre stays crisp.
uniform float speed_fx = 0.0;
uniform float boost_fx = 0.0;
// The screen being destroyed (CockpitDeath's crush; all 0 otherwise, and then none of it costs
// anything beyond a few branches). damage: the picture breaking down (torn rows, a rolling band,
// the colour channels split, dead and stuck blocks and lines, flicker). rupture: the panel itself
// split open round rup_uv (jagged rays, the image smeared out across them, the backlight bleeding
// white-blue through the splits, liquid-crystal bruising round it). bulge: metres the surface is
// pushed in toward the pilot round rup_uv (needs a subdivided panel mesh). dead: the picture gone
// (only the bleed through the splits left, fading).
uniform float damage = 0.0;
uniform float rupture = 0.0;
uniform vec2 rup_uv = vec2(0.5);
uniform float rup_seed = 0.0;
uniform float bulge = 0.0;
uniform float dead = 0.0;
// The screen's look (the graphics page's SCREEN LOOK, Game.GFX "screenlook"; --screenlook=<name>).
// 0 CURRENT: the original: the feed's sRGB values shown as if linear (so lifted, washed greys),
// a deep falloff at the panel edges. Every other look shows the feed as it really is (decoded, like
// the zoom inset) with only a hairline of bezel shade, then: 1 CLEAR nothing more; 2 SCANLINE every
// other screen row a touch darker; 3 LCD a faint pixel grid and RGB subpixel stripes, showing mostly
// up close and at the edges; 4 COOL a slight cool cast, a soft vignette at the bezel and a little
// colour fringe at the edges only; 5 GLASS a faint sheen on the panel's glass that moves with the
// head, and a slow, barely-there refresh roll. A uniform branch: a few ALU ops, no extra pass
// (COOL's fringe: two extra taps in the outer band of each panel only).
uniform int look = 0;
// Rain on the sensor's lens (scripts/weather.gd screen_rain at SKY / WEATHER FX MEDIUM+; 0 costs one
// branch): drops in two sizes bending the picture, beading, sliding down, running back at speed.
// Laid out on the panels themselves (by the direction from the nominal eye point, in cockpit space),
// so they stay put on the glass as the pilot looks round; the sensor following the look used to carry
// them with it (player report NDIV-19: "follows your line of sight ... the droplets are kind of large").
uniform float rain = 0.0;
uniform float rain_speed = 0.0;  // 0..1 airspeed

bool project(mat3 inv, float th, float tv, vec2 c, vec3 p, out vec2 uv) {
	vec3 v = inv * p;
	if (v.z > -0.01) return false;
	vec2 ndc = vec2((v.x / -v.z - c.x) / th, (v.y / -v.z - c.y) / tv);
	uv = vec2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
	return uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
}

varying vec3 cp;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// One layer of lens drops at `p` (radians across and down from the nominal eye point, fragment()'s rq),
// `scale` cells a radian: xy the picture's bend, z the drop.
vec3 lens_drops(vec2 p, float scale, float seed) {
	vec2 g = p * scale;
	g.y -= TIME * (0.08 + rain_speed * 2.2);
	vec2 id = floor(g);
	float h = hash(id + seed);
	if (h > rain * 0.4) return vec3(0.0);
	vec2 f = fract(g) - 0.5;
	float life = fract(TIME * (0.1 + 0.12 * h) + h * 7.0);
	vec2 dv = f - (vec2(hash(id + seed + 3.1), hash(id + seed + 5.7)) - 0.5) * 0.5;
	dv.y *= mix(1.0, 0.35, rain_speed);  // (stretched into runs at speed)
	float r = (0.07 + 0.12 * hash(id + seed + 9.0)) * (1.0 - life * life) * 0.75;  // (x0.75: a little smaller, NDIV-19)
	float m = 1.0 - smoothstep(r * 0.7, r, length(dv));
	return vec3(-dv / max(r, 0.001) * 0.008 * m, m);
}

void vertex() {
	if (bulge != 0.0) {
		float d = distance(UV * vec2(1.6, 1.0), rup_uv * vec2(1.6, 1.0));
		float ang = atan(UV.y - rup_uv.y, UV.x - rup_uv.x);
		float jag = 0.75 + 0.5 * hash(vec2(floor(ang * 2.2 + rup_seed), rup_seed));
		VERTEX.z += bulge * jag * (1.0 - smoothstep(0.0, 0.75, d));
	}
	cp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The rupture at panel uv `p`: x = 1 inside a gash (the panel torn open: two long ragged tears
// through the hit, wide at it and tapering away, not a starburst: it's a display, not glass),
// y = 0..1 inside the dented crater round the hit (the smear), z = the outward angle (the smear's way).
vec3 splits(vec2 p) {
	vec2 q = (p - rup_uv) * vec2(1.6, 1.0);
	float d = length(q);
	float ang = atan(q.y, q.x);
	float zone = 1.0 - smoothstep(rupture * 0.1, rupture * 0.3, d);
	float gash = 0.0;
	for (int k = 0; k < 2; k++) {
		float a = rup_seed * 1.7 + float(k) * 2.1 + hash(vec2(rup_seed, float(k))) * 0.8;
		vec2 dir = vec2(cos(a), sin(a));
		float along = dot(q, dir);
		float len = rupture * (0.35 + 0.45 * hash(vec2(float(k), rup_seed + 1.0)));
		float taper = 1.0 - clamp(abs(along) / max(len, 0.001), 0.0, 1.0);
		// ragged: the tear's centre line steps sideways every few pixels along it
		float js = along * 14.0;
		float jag = (mix(hash(vec2(floor(js), float(k) + rup_seed)), hash(vec2(floor(js) + 1.0, float(k) + rup_seed)), fract(js)) - 0.5) * 0.05;
		float perp = abs(dot(q, vec2(-dir.y, dir.x)) + jag);
		float w = (0.008 + 0.05 * rupture) * sqrt(taper);
		gash = max(gash, 1.0 - smoothstep(w * 0.55, w, perp));
	}
	return vec3(gash, zone, ang);
}

// sRGB -> linear (a cheap fit): the sensor pictures are stored display-encoded.
vec3 decode(vec3 c) {
	return look == 0 ? c : c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 grab(bool from_main, vec2 uv) {
	uv = clamp(uv, vec2(0.002), vec2(0.998));
	return from_main ? texture(main_feed, uv).rgb : texture(feed, uv).rgb;
}

void fragment() {
	vec3 col = vec3(0.02, 0.03, 0.035);
	vec2 uv;
	bool from_main = true;
	bool seen = true;
	int src = 0;
	if (project(main_inv, main_tan_h, main_tan_v, main_tan_c, cp, uv)) {
		from_main = true;
	} else if (use_own && project(sensor_inv, tan_h, tan_v, vec2(0.0), cp, uv)) {
		from_main = false;
		src = 1;
	} else {
		src = 2;
		// Neither sees it: stretch the nearest edge of whichever sensor is closest to seeing it
		// (sky from the main sensor above, ground from the chin below) rather than go dead.
		vec3 v = sensor_inv * cp;
		vec2 ndc = vec2(v.x / max(-v.z, 0.05) / tan_h, v.y / max(-v.z, 0.05) / tan_v);
		vec3 mv = main_inv * cp;
		vec2 mn = vec2((mv.x / max(-mv.z, 0.05) - main_tan_c.x) / main_tan_h, (mv.y / max(-mv.z, 0.05) - main_tan_c.y) / main_tan_v);
		float off_own = (v.z < 0.0 && use_own) ? max(abs(ndc.x), abs(ndc.y)) : 1e6;
		float off_main = mv.z < 0.0 ? max(abs(mn.x), abs(mn.y)) : 1e6;
		if (off_main <= off_own) {
			col = decode(texture(main_feed, clamp(vec2(mn.x * 0.5 + 0.5, 0.5 - mn.y * 0.5), 0.01, 0.99)).rgb) * brightness * tint * 0.85;
		} else {
			col = decode(texture(feed, clamp(vec2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5), 0.01, 0.99)).rgb) * brightness * tint * 0.85;
		}
		seen = false;
	}
	if (seen) {
		float amt = 0.0;
		vec2 dir = vec2(1.0, 0.0);
		if (speed_fx > 0.001) {
			// How far off the main sensor's centre this point is (side screens count as all edge).
			vec3 mv = main_inv * cp;
			vec2 mn = vec2((mv.x / max(-mv.z, 0.05) - main_tan_c.x) / main_tan_h, (mv.y / max(-mv.z, 0.05) - main_tan_c.y) / main_tan_v);
			float edge = mv.z < 0.0 ? smoothstep(0.3, 1.25, length(mn * vec2(1.0, 0.75))) : 1.0;
			amt = speed_fx * edge;
			if (from_main) {
				vec2 rd = uv - 0.5;
				dir = length(rd) > 0.001 ? normalize(rd * vec2(1.0, 0.6)) : vec2(1.0, 0.0);
			}
			// Interlace tear: alternate scanlines slip sideways, jittering frame to frame.
			float row = floor(uv.y * 240.0);
			float slip = (mod(row, 2.0) - 0.5) * (0.5 + hash(vec2(row, floor(TIME * 30.0))));
			uv.x += slip * amt * 0.007 * smear_tear;
		}
		vec3 drop = vec3(0.0);
		if (rain > 0.001) {
			// (this point of the panel as seen from the nominal eye point, across and down in radians: fixed to the panel; the
			// cells as big as the sensor's were at rest, 10 and 22 to its picture's height in COCKPIT VIEW NEW at the default FOV)
			vec2 rq = vec2(atan(cp.x, -cp.z), -atan(cp.y, length(cp.xz)));
			drop = lens_drops(rq, 6.4, 0.0);
			vec3 d2 = lens_drops(rq, 14.0, 31.0);
			drop = drop.z > d2.z ? drop : d2;
			uv += drop.xy;
		}
		vec3 rp = vec3(0.0);
		if (damage > 0.001) {
			// The signal breaking down: rows torn sideways, a rolling sync band.
			float row = floor(UV.y * 90.0);
			float tk = floor(TIME * 18.0);
			float tear = hash(vec2(row, tk));
			if (tear > 1.0 - damage * 0.55) uv.x += (hash(vec2(row + 7.0, tk)) - 0.5) * 0.16 * damage;
			float band = fract(UV.y - TIME * 0.6);
			uv.y += smoothstep(0.0, 0.08, band) * (1.0 - smoothstep(0.08, 0.16, band)) * 0.05 * damage;
		}
		if (rupture > 0.001) {
			rp = splits(UV);
			// Smeared out across the burst: the picture dragged radially from the split.
			uv += vec2(cos(rp.z), -sin(rp.z)) * rp.y * 0.12 * rupture;
		}
		col = grab(from_main, uv);
		if (damage > 0.001) {
			float cs = 0.012 * damage;  // the colour channels pulled apart
			col.r = grab(from_main, uv + vec2(cs, 0.0)).r;
			col.b = grab(from_main, uv - vec2(cs, cs * 0.5)).b;
		}
		if (amt > 0.001) {
			// Ghosting: the picture smeared back along the flow, like a tired analog line.
			// Two extra taps at most: one ghost, and on boost one red tap for the chroma split.
			vec3 ghost = grab(from_main, uv - dir * amt * 0.02);
			col = mix(col, max(col, ghost), 0.45 * amt);
			if (boost_fx > 0.01) {
				col.r = mix(col.r, grab(from_main, uv + dir * boost_fx * amt * 0.006).r, 0.8);
				col.b = mix(col.b, ghost.b, 0.5 * boost_fx * amt);
			}
		}
		col = decode(col);
		if (drop.z > 0.0) {
			float rim = drop.z * (1.0 - drop.z) * 4.0;
			col *= 1.0 - 0.22 * rim;  // the bead's dark rim
			col += vec3(0.05, 0.055, 0.06) * smoothstep(0.004, 0.0, length(drop.xy + vec2(0.003, 0.004))) * drop.z;  // a glint
		}
		if (look == 4) {
			// COOL: a little colour fringe toward the panel's edges (the centre pays nothing).
			vec2 e4 = min(UV, 1.0 - UV);
			float fr = 1.0 - smoothstep(0.0, 0.2, min(e4.x, e4.y));
			if (fr > 0.01) {
				vec2 off = (UV - 0.5) * fr * 0.006;
				col.r = decode(grab(from_main, uv + off)).r;
				col.b = decode(grab(from_main, uv - off)).b;
			}
		}
		col *= brightness * tint;
	}
	vec2 e = min(UV, 1.0 - UV);
	float ed = min(e.x, e.y);
	if (look == 0) {
		col *= mix(0.72, 1.0, smoothstep(0.0, 0.06, ed));  // panel edge falloff, as a backlit display
	} else {
		col *= mix(0.9, 1.0, smoothstep(0.0, 0.015, ed));  // just the bezel's hairline shade
		if (look == 2) {
			col *= 1.0 - 0.08 * mod(floor(FRAGCOORD.y), 2.0);
		} else if (look == 3) {
			// The panel's own pixels (a 480-column grid): dark gaps and RGB stripes, faint unless
			// each pixel is a few screen pixels big (leaning in) or near the edges.
			vec2 tc = UV * vec2(480.0, 300.0);
			vec2 cell = fract(tc);
			float k = clamp(smoothstep(2.0, 5.0, 1.0 / max(fwidth(tc.x), 1e-4)) + 0.6 * (1.0 - smoothstep(0.0, 0.15, ed)), 0.35, 1.0);
			vec3 sub = clamp(1.0 - abs(cell.x * 3.0 - vec3(0.5, 1.5, 2.5)), 0.0, 1.0);
			float gap = smoothstep(0.0, 0.14, cell.y) * (1.0 - smoothstep(0.86, 1.0, cell.y));
			col *= mix(vec3(1.0), (0.6 + 0.8 * sub) * (0.7 + 0.3 * gap), 0.3 * k);
		} else if (look == 4) {
			col *= vec3(0.94, 1.0, 1.06) * mix(0.8, 1.0, smoothstep(0.0, 0.12, ed));
		} else if (look == 5) {
			// A soft diagonal sheen on the glass, sliding as the head moves, and a slow roll.
			float d = UV.x * 0.55 + UV.y + dot(CAMERA_POSITION_WORLD, vec3(1.2, 0.8, 0.0));  // (the head: cockpit space)
			float sh = 1.0 - smoothstep(0.0, 0.1, abs(fract(d * 0.5) - 0.3)) + 0.5 * (1.0 - smoothstep(0.0, 0.03, abs(fract(d * 0.5) - 0.48)));
			float r = abs(fract(UV.y - TIME * 0.045) - 0.5);
			col = col * (1.0 + 0.05 * (1.0 - smoothstep(0.0, 0.04, r))) + vec3(0.7, 0.8, 0.9) * 0.06 * sh;
		}
	}
	float n = hash(floor(UV * vec2(320.0, 180.0)) + floor(TIME * 30.0));
	col = mix(col, vec3(n * 0.8), static_amount);
	vec3 bleed = vec3(0.0);
	if (damage > 0.001 || rupture > 0.001 || dead > 0.001) {
		// Dead and stuck blocks spreading, stuck lines, the whole panel flickering.
		vec2 blk = floor(UV * vec2(28.0, 16.0));
		float hb = hash(blk + rup_seed);
		float spread = damage * (0.25 + 0.75 * (1.0 - smoothstep(0.0, 0.9, distance(UV, rup_uv))));
		if (hb < spread * 0.3) col = hb < spread * 0.12 ? vec3(0.85, 0.1, 0.75) * step(0.5, hash(blk + 3.0)) + vec3(0.05, 0.9, 0.3) * step(0.5, hash(blk + 5.0)) : vec3(0.0);
		float cx = floor(UV.x * 320.0);
		if (hash(vec2(cx, rup_seed)) < damage * 0.025) col = vec3(0.9, 0.95, 1.0) * hash(vec2(cx, 1.0));
		float ry = floor(UV.y * 180.0);
		if (hash(vec2(rup_seed, ry)) < damage * 0.015) col = vec3(1.0, 0.2, 0.9);
		col *= 1.0 - damage * 0.55 * step(0.72, hash(vec2(floor(TIME * 24.0), rup_seed)));
		if (rupture > 0.001) {
			vec3 sp = splits(UV);
			// Liquid-crystal bruising round the burst, black splits, the backlight bleeding through.
			float bruise = (1.0 - smoothstep(0.0, rupture * 0.8, distance(UV * vec2(1.6, 1.0), rup_uv * vec2(1.6, 1.0)))) * rupture;
			col = mix(col, col * vec3(0.4, 0.2, 0.55) + vec3(0.05, 0.0, 0.08), bruise * 0.8);
			col *= 1.0 - max(sp.x, sp.y * 0.6);
			float edge = sp.x * (1.0 - sp.x) * 4.0;  // (the split's lips, either side of its black line)
			float rim = sp.y * (1.0 - sp.y) * 4.0;  // (the burst's ragged rim)
			bleed = vec3(0.75, 0.88, 1.0) * (edge * 1.2 + rim * 0.12) * rupture;
		}
		col = col * (1.0 - dead) + bleed * (1.0 - dead * 0.93);  // (linear: what's left of the bleed still shows)
	}
	col = mix(col, vec3(1.0, 0.3, 0.22), flash);  // the laser's red-out
	if (debug_src != 0) {
		col = mix(col, src == 0 ? vec3(0.1, 0.9, 0.2) : (src == 1 ? vec3(0.15, 0.35, 1.0) : vec3(1.0, 0.1, 0.1)), 0.35);
	}
	ALBEDO = col;
}
