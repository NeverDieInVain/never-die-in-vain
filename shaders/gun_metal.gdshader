shader_type spatial;
render_mode vertex_lighting;
// The shoulder pintle autocannon (MechModel.build_pintle; the first-person view's too): the gun-
// metal cousin of shaders/mech.gdshader, sharing its noise texture. ONE material for every gun on
// every machine; each moving part is one vertex-coloured mesh. Per vertex (MechModel._pmesh):
//   COLOR    the paint (sRGB): livery on the bands / caps / cover, gun colours on the rest
//   UV       the point on the surface in metres: a flat face from its top-left as you look at it
//            (u right, v down), a tube's side (u round it, v along it toward the muzzle)
//   UV2.x    how near the muzzle (0-1: heat discolouration, glow; only on the barrel tubes)
//   CUSTOM0  x the finish (integer part, GF_* in mech_model.gd) + the facing (fraction: 0 a tube's
//            side, .2 a flat face looking sideways, .4 fore / aft, .6 up, .75 down, .9 a tube's
//            end cap), y a seed,
//            zw the surface's size (u, v metres)
// Finishes: parkerised (matte phosphate grain), blued barrel steel (polish streaks), machined
// steel (turned rings, bright worn edges), paint (chipped at the edges). Details: bolt rows,
// the receiver's seam and stencils, cooling slots in the shroud, soot round the bore and the
// brake ports, heat tint near the muzzle. Like the armour, it all fades with distance (gone by
// detail_far = MechModel.lod_mid) and with pixel size, so nothing shimmers close to the camera
// and the far LODs cost what they did. fire_state (per barrel mesh, set only when it changes):
// x heat (0-1: the glow and the temper colours), y soot (0-1, builds per round, fades).

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // assets/tsf/armour_noise.png
uniform sampler2D stencil_tex : filter_linear_mipmap;  // assets/tsf/gun_stencils.png, 2 x 2
uniform vec3 tint = vec3(1.0);  // wreck(): darkened
uniform float detail_far = 230.0;
instance uniform vec2 fire_state = vec2(0.0);
instance uniform float wear = 0.0;  // the torso's battle damage

varying vec3 paint;
varying vec4 face;
varying float near_k;
varying float heat_w;
varying vec3 mnorm;

// Machined and blued steel shine a little; the rest is matte.
float rough(float f) {
	return (f == 5.0 || f == 6.0) ? 0.42 : (f == 4.0 ? 0.5 : (f == 11.0 ? 0.2 : 0.75));
}

void vertex() {
	vec3 c = COLOR.rgb;
	paint = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	face = CUSTOM0;
	heat_w = UV2.x;
	mnorm = NORMAL;
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	near_k = clamp(2.0 - 2.0 * d / detail_far, 0.0, 1.0);
	ROUGHNESS = rough(floor(face.x + 0.01));  // (per-vertex lighting takes its roughness here)
}

float stencil(vec2 p, vec2 o, vec2 ss, float cell) {
	vec2 sp = (p - o) / ss;
	if (sp.x <= 0.0 || sp.x >= 1.0 || sp.y <= 0.0 || sp.y >= 1.0) {
		return 0.0;
	}
	return texture(stencil_tex, (vec2(mod(cell, 2.0), floor(cell * 0.5)) + sp) * 0.5).a;
}

// Domed bolt heads in a row along v = y0 (spacing sp, from u0 to u1): + lit top, - shadow below.
float bolts(vec2 p, float y0, float u0, float u1, float sp, float rad, float aa) {
	float bx = (fract((p.x - u0) / sp) - 0.5) * sp;
	vec2 rv = vec2(bx, p.y - y0);
	float inside = step(u0, p.x) * step(p.x, u1);
	float dome = (1.0 - smoothstep(rad - aa, rad + aa, length(rv))) * inside;
	float sh = (1.0 - smoothstep(rad, rad + 0.02 + aa, length(rv - vec2(0.0, rad * 0.6)))) * inside * (1.0 - dome);
	return dome * (rv.y < -rad * 0.2 ? 0.45 : -0.25) - 0.22 * sh;
}

void fragment() {
	vec3 col = paint * (1.0 - 0.3 * wear);
	float f = floor(face.x + 0.01);
	float fac = face.x - f;
	float met = 0.3;
	float hot = clamp(fire_state.x, 0.0, 1.0);
	float k = near_k * step(0.5, f);
	if (k > 0.0) {
		vec2 p = UV;
		vec2 sz = face.zw;
		float seed = face.y;
		bool lateral = fac < 0.1;
		bool xside = abs(fac - 0.2) < 0.1;
		bool top = abs(fac - 0.6) < 0.07;
		bool disc = abs(fac - 0.9) < 0.07;
		float mpp = max(max(fwidth(p.x), fwidth(p.y)), 1e-4);  // metres per pixel
		float aa = mpp * 0.75;
		float lines = clamp(0.06 / mpp, 0.0, 1.0);  // fine detail fades once under a pixel
		vec4 n = texture(noise_tex, p * 0.5 + vec2(seed * 7.13, seed * 3.31));
		vec3 base = col;
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		// Distance to the nearest edge of this surface (a tube's side: its two ends; a cap: its rim).
		float e = lateral ? min(p.y, sz.y - p.y) : min(min(p.x, sz.x - p.x), min(p.y, sz.y - p.y));
		if (disc) {
			e = sz.x * 0.5 - length(p - sz * 0.5);
		}
		float shade = 0.0;

		bool park = f == 1.0 || f == 2.0 || f == 3.0 || f == 9.0;
		bool machined = f == 5.0 || f == 6.0;
		bool painted = f == 7.0 || f == 8.0;
		if (park) {
			// Parkerised: a matte phosphate grain and a little mottling.
			float g = texture(noise_tex, p * 2.3 + seed * 5.0).a;
			col *= 0.9 + 0.16 * (n.r - 0.5) + 0.12 * (g - 0.3) * lines;
			met = 0.22;
		} else if (f == 4.0) {
			// Blued barrel steel: a cold tint, long polish streaks along the tube.
			float st = texture(noise_tex, vec2(p.x * 1.7 + seed * 3.0, p.y * 0.12)).g;
			col = col * vec3(0.86, 0.93, 1.12) * (0.88 + 0.3 * st);
			met = 0.55;
		} else if (machined) {
			// Machined steel: turned rings round a tube, a brushed grain on flats.
			float ring = lateral ? sin(p.y * 6.2832 / 0.035 + n.r * 3.0) : (texture(noise_tex, vec2(p.x * 4.0, p.y * 0.3)).g - 0.5) * 2.0;
			col *= 1.0 + 0.07 * ring * clamp(0.012 / mpp, 0.0, 1.0);
			met = 0.65;
		}

		// Edges: worn bright on the steel, chipped through on the paint, a catch-light elsewhere.
		float edge = 1.0 - smoothstep(0.0, 0.06 + aa, e);
		if (machined) {
			float worn = edge * (0.45 + 0.55 * n.b) + n.a * 0.25 * lines;
			col = mix(col, vec3(0.6, 0.6, 0.58), clamp(worn * 0.75, 0.0, 0.8));
		} else if (painted) {
			float cv = n.b * (0.55 + 0.45 * edge) + edge * 0.3 + wear * 0.35;
			float chip = smoothstep(0.7, 0.75, cv) * clamp(0.04 / mpp, 0.0, 1.0);
			col = mix(col, vec3(0.32, 0.33, 0.35), chip * 0.8);  // (the gun-metal under the paint)
		} else if (park && !lateral) {
			shade += 0.18 * (1.0 - smoothstep(0.0, 0.025 + aa, min(p.y, e * 2.0)));
			col = mix(col, vec3(0.4, 0.41, 0.43), edge * n.b * 0.35);  // rubbed through on the corners
		}

		// Bolt rows: along the top and bottom of a flat side, round both ends of a housing.
		if ((park || f == 8.0) && !top && sz.x > 0.45 && sz.y > 0.28 && seed > 0.15) {
			float r = 0.026;
			float b = bolts(p, 0.07, 0.08, sz.x - 0.08, 0.2, r, aa);
			b += bolts(p, sz.y - 0.07, 0.08, sz.x - 0.08, 0.2, r, aa);
			if (lateral) {
				b *= step(0.5, sz.y);
			}
			shade += b;
		}
		// The receiver: a seam with an access plate, and its stencils (type forward, serial aft).
		float ink = 0.0;
		if (f == 2.0 && xside && sz.x > 1.8) {
			float sx = sz.x * 0.64;
			shade -= 0.5 * (1.0 - smoothstep(0.015 - aa, 0.015 + aa, abs(p.x - sx)));
			vec2 pc = p - vec2(sz.x * 0.82, sz.y * 0.62);
			float plate = max(abs(pc.x) - 0.24, abs(pc.y) - 0.2);
			shade -= 0.4 * (1.0 - smoothstep(0.0, 0.012 + aa, abs(plate)));
			// Which end is forward: u runs forward on the +x face, aft on the -x one.
			bool fwd_right = mnorm.x > 0.0;
			float ux = fwd_right ? sz.x - 0.12 - 0.84 : 0.12;
			ink += stencil(p, vec2(ux, 0.22), vec2(0.84, 0.42), 0.0);
			float sx2 = fwd_right ? 0.18 : sz.x - 0.18 - 0.6;
			ink += stencil(p, vec2(sx2, sz.y - 0.5), vec2(0.6, 0.3), 2.0);
		}
		// The cover's top: forward chevrons and KEEP CLEAR, pointing up the barrel.
		if (f == 8.0 && top && sz.y > 1.5) {
			ink += stencil(p, vec2(sz.x * 0.5 - 0.5, 0.62), vec2(1.0, 0.5), 1.0);
		}
		// The drum: the ammunition band across its rim at the top (reading from above, as the
		// first-person view sees it: across the rim is v, back along it is -u), rivets round its lid.
		if (f == 9.0 && lateral) {
			vec2 q = vec2(p.y, sz.x * 0.2 + 0.225 - p.x);  // (a little aft of the crest)
			ink += stencil(q, vec2(sz.y * 0.5 - 0.45, 0.0), vec2(0.9, 0.45), 3.0);
		}
		if (f == 9.0 && disc) {
			float rr = length(p - sz * 0.5);
			float rv = mod(atan(p.y - sz.y * 0.5, p.x - sz.x * 0.5) * (12.0 / 6.2832), 1.0) - 0.5;
			float dome = 1.0 - smoothstep(0.03 - aa, 0.03 + aa, length(vec2(rv * rr * 6.2832 / 12.0, rr - sz.x * 0.5 + 0.1)));
			shade += 0.4 * dome;
			shade -= 0.35 * (1.0 - smoothstep(0.0, 0.012 + aa, abs(rr - sz.x * 0.5 + 0.2)));  // the lid's seam
		}
		// The shroud: rows of cooling slots on its flanks (clear of the damper housings).
		if (f == 3.0 && lateral) {
			float cols = 10.0;
			float cu = sz.x / cols;
			float lu = (fract(p.x / cu) - 0.5) * cu;
			float flank = 1.0 - smoothstep(0.55, 0.72, abs(mnorm.y));
			float slot = 0.0;
			// two banks: behind the ribs and ahead of the front clamp
			for (int b = 0; b < 2; b++) {
				vec2 zone = b == 0 ? vec2(0.42, 0.62) : vec2(1.98, 2.32);
				float hl = (zone.y - zone.x) * 0.5;
				vec2 q = vec2(lu, p.y - (zone.x + hl));
				float dd = length(vec2(q.x, max(abs(q.y) - hl + 0.035, 0.0))) - 0.035;
				slot = max(slot, 1.0 - smoothstep(-aa, aa, dd));
				shade += 0.2 * flank * (1.0 - smoothstep(0.0, 0.012 + aa, abs(dd - 0.012)));  // the lip round it
			}
			col = mix(col, vec3(0.012), slot * flank * 0.95);
		}
		col = col * (1.0 + shade * lines) + max(shade, 0.0) * lines * 0.04;
		if (ink > 0.0) {
			ink = clamp(ink, 0.0, 1.0) * clamp(0.01 / mpp, 0.0, 1.0);
			col = mix(col, lum > 0.18 ? vec3(0.05, 0.05, 0.055) : vec3(0.74, 0.72, 0.66), ink * 0.85);
		}

		// The brake: soot from the ports (its flanks and baffles) and a ring round the bore.
		if (f == 5.0 || f == 10.0) {
			float s = 0.0;
			if (f == 5.0 && heat_w > 0.5) {
				s = fire_state.y * (lateral ? abs(mnorm.x) : 1.0) * (0.45 + 0.8 * n.r);
				if (disc) {
					float rr = length(p - sz * 0.5);
					s = max(s, (1.0 - smoothstep(0.17, 0.29, rr)) * (0.35 + 0.65 * fire_state.y));  // the bore's lip, always a little dark
				}
			}
			col = mix(col, vec3(0.03, 0.028, 0.026), clamp(s, 0.0, 0.88));
		}
		// Battle damage: the torso's scorch reaches the guns on it.
		float scorch = smoothstep(1.02 - wear * 0.95, 1.12 - wear * 0.95, n.r * 0.65 + n.b * 0.35 + 0.15 * wear);
		col = mix(col, vec3(0.035, 0.03, 0.028), scorch * 0.85);
		col = mix(base, col, k);
		met = mix(0.3, met, k);
	}
	// Heat: temper colours near the muzzle (a faint straw / blue always, stronger while hot)
	// and the glow while firing.
	vec3 emit = vec3(0.0);
	if (heat_w > 0.0) {
		float t = heat_w * heat_w * (0.3 + 0.7 * hot);
		vec3 temper = mix(vec3(0.55, 0.42, 0.2), vec3(0.2, 0.26, 0.5), smoothstep(0.35, 0.8, t));
		col = mix(col, temper * 0.6, clamp(t, 0.0, 1.0) * 0.55 * (0.4 + 0.6 * near_k));
		// (dull red at the breech end of the hot zone to orange at the muzzle; nothing far back)
		float gw = smoothstep(0.12, 1.0, heat_w);
		emit = mix(vec3(0.7, 0.12, 0.02), vec3(1.0, 0.36, 0.08), gw) * hot * hot * 1.25 * gw * gw;
	}
	if (f == 10.0) {
		col = vec3(0.008);  // the bore
		met = 0.0;
	} else if (f == 11.0) {
		col = vec3(0.02, 0.04, 0.06);  // the sight's glass
		emit += vec3(0.05, 0.12, 0.16) * near_k;
		met = 0.0;
	}
	ALBEDO = col * tint;
	METALLIC = met;
	ROUGHNESS = rough(f);
	EMISSION = emit * tint;
}
