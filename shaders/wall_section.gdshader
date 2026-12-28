// THE SEAWALL's wall (scripts/seawall_site.gd _multi / _mitres; the Developer's playtest 2026-11-06: "fix seams in the wall from the
// slight curve and give them proper concrete wall textures").
// THE JOINTS: INSTANCE_CUSTOM.x, .y the shear of each end (local x per local z), z the wall's run so far. A vertex slides along the
// piece by its z, by the blend of the two ends' shears: each piece's ends lie on the plane halfway between it and its neighbour.
// THE LOOK: the faces carry one whole height of board-marked formwork concrete (tie holes, rain streaks from the top, salt and grime at
// the foot; assets/seawall/wall_face.png, seamless along the wall), its u running on along the wall; the walkway a slab tile, broken
// up by a large slow variation. Instance colour (COLOR): the segment's damage tint and the mesh's weathering.
// THE DETAIL (the Developer 2026-11-13: "detail for the wall, slight mossy patches, grafiti etc, nothing too major"; and "would the sea
// actually come in that far to the wall": no, the beach is ~500 m wide, so no tide line): all painted here, no meshes. Both faces: moss in
// the seams, on the ledges and at the foot (grey lichen on the sea face), rust weeping from tie holes, lighter patch repairs, hairline
// cracks, each segment's number stencilled (第N区画). The sea face: sand drifted at the foot, a storm-wash stain a few metres up, salt
// bloom, run marks down from the recesses. The land face: sparse faded graffiti at the foot between the pilasters (some half painted
// over; assets/seawall/wall_decals.png, tools/bake_wall_decals.py), a painted height gauge on a pilaster now and then.
// (Heights at the foot are taken over the ground 8 m out from the face (terrain_base): the land side's ground is ~15 m up the wall,
// burying its plinth and door, the sea side's ~2 m.)
// (Local frame, tools/blender/seawall_kit.py: x 0-100 along the piece, the sea face at z -30, the land face at +30 (pilasters to +31.6
// every 25 m from 12.5, the blast door x 46-54), y from -6 at the foot to 66 at the walkway.)
shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/height.gdshaderinc"

uniform sampler2D face_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D decals : source_color, filter_linear_mipmap, repeat_disable;  // (stencil glyphs + graffiti)
uniform bool concrete = true;
uniform vec3 plain : source_color = vec3(0.3);
uniform float face_tile = 72.0; // m of wall per texture width, and of height
uniform float top_tile = 26.0;

varying vec3 v_local;
varying float v_up;
varying float v_run;
varying vec3 v_n;
varying flat int v_id;

void vertex() {
	float shear = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, clamp(VERTEX.x / 100.0, 0.0, 1.0));
	v_local = VERTEX;
	v_run = INSTANCE_CUSTOM.z;
	v_up = NORMAL.y;
	v_n = NORMAL;
	v_id = INSTANCE_ID;
	VERTEX.x += VERTEX.z * shear;
}

float macro(vec2 p) {
	return 0.5 + 0.28 * sin(p.x * 0.031 + 1.7 * sin(p.y * 0.019)) * sin(p.y * 0.027 + 1.3 * sin(p.x * 0.013))
		+ 0.14 * sin(p.x * 0.11 + p.y * 0.07) * sin(p.y * 0.13 - p.x * 0.05);
}

uint hu(uvec2 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	return v.x ^ v.y;
}

float h2(vec2 c) {
	return float(hu(uvec2(ivec2(floor(c)) + 1000000)) & 0xffffffu) / 16777216.0;
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.62 * vn(p) + 0.38 * vn(p * 2.3 + 17.0);
}

// One glyph of the stencil atlas (0-9, 10 第, 11 区, 12 画) at uv 0..1 (y up): its coverage.
float glyph(int g, vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return 0.0;
	return texture(decals, vec2((float(g) + uv.x) / 16.0, (1.0 - uv.y) * 64.0 / 512.0)).a;
}

// "第N区画": the segment number n, stencilled; q in glyph units from its left foot (x along the reading direction).
float stencil(int n, vec2 q) {
	int nd = n < 10 ? 1 : (n < 100 ? 2 : 3);
	int i = int(floor(q.x));
	if (q.y < 0.0 || q.y > 1.0 || i < 0 || i > nd + 2) return 0.0;
	int g = 10;
	if (i > 0 && i <= nd) {
		int d = n;
		for (int k = 0; k < nd - i; k++) {
			d /= 10;
		}
		g = d % 10;
	} else if (i == nd + 1) {
		g = 11;
	} else if (i == nd + 2) {
		g = 12;
	}
	return glyph(g, vec2(fract(q.x), q.y));
}

void fragment() {
	if (!concrete) {
		ALBEDO = plain * 2.0;  // (the joints' plates and lane paint: read as joints in a slab, not black seams)
		ROUGHNESS = 0.7;
	} else if (v_up > 0.7 && v_local.y > 65.0) {
		vec2 p = vec2(v_run + v_local.x, v_local.z);
		vec3 c = texture(top_tex, p / top_tile).rgb;
		// (scuffed, oil and tyre dark down the walk, large patches of newer pour)
		ALBEDO = c * COLOR.rgb * mix(0.5, 0.74, macro(p));
		ROUGHNESS = 0.92;
	} else {
		float u = (v_run + v_local.x + v_local.z * 0.3) / face_tile;
		// (the whole texture is one full height of wall: 66 m up from the foot at -6)
		float v = 1.0 - clamp((v_local.y + 6.0) / 72.0, 0.0, 1.0);
		vec3 c = texture(face_tex, vec2(u, v)).rgb * 1.15;
		float lum = dot(c, vec3(0.33));
		float y = v_local.y;
		float lx = v_local.x;
		float s = v_run + lx;
		bool sea = v_local.z < 0.0;
		bool front = abs(v_n.z) > 0.5;  // (the faces themselves, not the pilasters' or recesses' sides)
		vec2 p = vec2(s, y);
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 outw = normalize((MODEL_MATRIX * vec4(0.0, 0.0, sea ? -1.0 : 1.0, 0.0)).xz);
		float a = wp.y - terrain_base(wp.xz + origin_xz + outw * 8.0);  // (m over the ground at the foot)
		float far = smoothstep(0.03, 0.12, fwidth(s) + fwidth(y));  // (fine detail fades out with distance)
		// Patch repairs: lighter, smoother squares of newer concrete.
		vec2 pc = floor(p / vec2(11.0, 9.0));
		if (h2(pc + 41.0) < 0.11) {
			vec2 cen = (pc + 0.5) * vec2(11.0, 9.0) + (vec2(h2(pc + 7.0), h2(pc + 9.0)) - 0.5) * vec2(5.0, 4.0);
			vec2 hs = vec2(0.8, 0.6) + vec2(h2(pc + 3.0), h2(pc + 5.0)) * vec2(1.6, 1.1);
			vec2 dd = abs(p - cen) - hs;
			float e = max(dd.x, dd.y);
			c = mix(c, mix(c, vec3(lum), 0.5) * vec3(1.1, 1.12, 1.14), (1.0 - smoothstep(-0.03, 0.0, e)) * 0.8);
			c *= 1.0 - 0.25 * (1.0 - far) * (1.0 - smoothstep(0.0, 0.05, abs(e)));  // (its edge)
		}
		// Hairline cracks: a noise contour, in some stretches only.
		float cn = vn(p * vec2(0.28, 0.2) + vn(p * 0.9) * 0.6);
		float crack = (1.0 - smoothstep(0.0, fwidth(cn) * 1.3 + 0.002, abs(cn - 0.5))) * smoothstep(0.6, 0.7, vn(p * 0.05 + 3.0));
		c *= 1.0 - 0.45 * crack * (1.0 - far);
		// Rust weeping from a tie hole now and then: an orange-brown run down the face.
		float rc = floor(s / 7.0);
		if (h2(vec2(rc, sea ? 3.0 : 4.0)) < 0.38) {
			float xs = rc * 7.0 + 1.0 + 5.0 * h2(vec2(rc, 11.0));
			float ys = 6.0 + 46.0 * h2(vec2(rc, 13.0));
			float len = 3.0 + 10.0 * h2(vec2(rc, 17.0));
			float t = clamp((ys - y) / len, 0.0, 1.0);
			float wob = 0.12 * sin(y * 1.7 + rc) + 0.06 * sin(y * 4.1);
			float w = mix(0.22, 0.45, t) * (0.7 + 0.6 * h2(vec2(rc, 19.0)));
			float run = (1.0 - smoothstep(w * 0.3, w, abs(s - xs + wob))) * step(y, ys) * (1.0 - t) * (0.6 + 0.4 * vn(vec2(s * 3.0, y * 0.7)));
			c = mix(c, c * vec3(0.86, 0.6, 0.42), run * 0.75);
			c *= 1.0 - 0.6 * (1.0 - smoothstep(0.08, 0.14, length(vec2(s - xs, y - ys - 0.05))));  // (the hole)
		}
		// Moss in the seams, on the ledges, at the foot (lichen, greyer and sparser, on the salt side).
		float seam = (1.0 - smoothstep(0.0, 4.5, a)) * 0.8;
		seam = max(seam, smoothstep(0.5, 0.8, v_up));
		seam = max(seam, exp(-min(lx, 100.0 - lx) * 0.9));
		if (sea) {
			float kx = mod(lx - 5.0, 25.0);  // (the recesses: 15 m wide, y 38-53, every 25 m)
			float inr = step(0.0, kx) * step(kx, 15.0);
			seam = max(seam, inr * (1.0 - smoothstep(0.0, 1.5, abs(y - 38.5))) * 0.9);
			seam *= 0.75;
		} else {
			float dp = abs(mod(lx, 25.0) - 12.5);  // (to the nearest pilaster's middle)
			seam = max(seam, exp(-abs(dp - 1.75) * 1.4) * (1.0 - smoothstep(4.0, 25.0, a)) * 0.85);
			seam = max(seam, (1.0 - smoothstep(0.0, 1.2, abs(y - 3.8))) * 0.8);  // (the plinth's top)
			seam = max(seam, (1.0 - smoothstep(0.0, 2.0, abs(y - 59.0))) * 0.6);  // (under the cornice)
		}
		float mn = fbm(p * vec2(0.22, 0.3));
		float moss = smoothstep(0.45, 0.7, seam * (0.15 + 1.05 * mn) + 0.2 * vn(p * 1.4) - 0.12);
		vec3 mcol = sea ? vec3(0.62, 0.66, 0.56) : vec3(0.42, 0.48, 0.28);
		c = mix(c, lum * mcol * 1.9, moss * (sea ? 0.55 : 0.7));
		if (sea) {
			// Run marks down from the recesses' sills.
			float kx = mod(lx - 5.0, 25.0);
			float inr = smoothstep(0.0, 1.0, kx) * (1.0 - smoothstep(14.0, 15.0, kx));
			float st = smoothstep(0.5, 0.8, vn(vec2(s * 1.4, y * 0.05))) * inr * step(y, 38.0) * smoothstep(12.0, 38.0, y);
			c *= 1.0 - 0.22 * st;
			if (a < 14.0) {
				// Storm wash: the typhoon waves' stain a few metres up, its top ragged.
				float hw = 2.5 + 3.5 * vn(vec2(s * 0.04, 1.0)) + 1.2 * vn(vec2(s * 0.18, 2.0)) + 0.4 * vn(vec2(s * 0.6, 4.0));
				float wash = (1.0 - smoothstep(hw - 1.5, hw + 0.2, a)) * smoothstep(0.3, 0.6, vn(vec2(s * 0.035, 3.0)) + 0.3 * vn(p * vec2(0.3, 0.5)));  // (in patches, not a band)
				c = mix(c, c * vec3(0.8, 0.77, 0.7), wash * 0.85);
				c *= 1.0 - 0.12 * (1.0 - smoothstep(0.0, 0.25, abs(a - hw))) * (1.0 - far);  // (its line)
				// Salt bloom.
				float salt = (1.0 - smoothstep(0.5, 6.0 + 3.0 * vn(vec2(s * 0.1, 5.0)), a)) * smoothstep(0.6, 0.8, fbm(p * vec2(0.9, 1.6)));
				c = mix(c, max(c * 1.3, vec3(0.6, 0.59, 0.56)), salt * 0.4);
				// Sand drifted against the foot.
				float sh = 0.6 + 3.2 * smoothstep(0.4, 0.9, vn(vec2(s * 0.05, 7.0))) * (0.6 + 0.4 * vn(vec2(s * 0.2, 9.0))) + 0.35 * vn(vec2(s * 0.45, 8.0));  // (drifts in tongues)
				float sand = 1.0 - smoothstep(sh - 0.6, sh + 0.08, a);
				c = mix(c, vec3(0.7, 0.63, 0.5) * (0.9 + 0.2 * vn(p * 3.0)), sand * 0.92);
			}
		} else if (front) {
			// Graffiti, sparse, at the foot of the panels between the pilasters (not the door's): faded, some half painted over.
			float pk = floor((lx + 12.5) / 25.0);  // (0..4: the panel centred on 25 pk)
			if (a < 4.5 && pk > 0.5 && pk < 3.5 && abs(pk - 2.0) > 0.5) {
				vec2 tc = vec2(float(v_id), pk);
				if (h2(tc + 61.0) < 0.3) {
					float tw = 4.0 + 3.0 * h2(tc + 63.0);
					float x0 = pk * 25.0 + (h2(tc + 65.0) - 0.5) * (18.0 - tw) - tw * 0.5;
					float a0 = 0.35 + 0.5 * h2(tc + 67.0);
					vec2 q = vec2((lx - x0) / tw, (a - a0) / (tw * 0.5));
					if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
						float ti = floor(h2(tc + 69.0) * 12.0);
						vec2 auv = vec2((mod(ti, 4.0) + q.x) / 4.0, (128.0 + (floor(ti / 4.0) + 1.0 - q.y) * 128.0) / 512.0);
						vec4 g = texture(decals, auv);
						float fade = (0.55 + 0.3 * h2(tc + 71.0)) * (0.75 + 0.25 * vn(p * 2.0));
						vec3 pnt = mix(g.rgb, vec3(dot(g.rgb, vec3(0.33))), 0.25) * mix(1.0, lum * 1.8, 0.4);
						c = mix(c, pnt, g.a * fade);
						if (h2(tc + 73.0) < 0.3) {  // (painted over: a flat roller-painted grey, not quite the concrete's)
							float bx = 0.2 + 0.4 * h2(tc + 75.0);
							float buff = smoothstep(bx, bx + 0.01, q.x + 0.015 * sin(q.y * 40.0)) * step(0.1, q.y) * step(q.y, 0.92) * step(q.x, 0.97);
							c = mix(c, mix(c * 1.04, vec3(0.5, 0.49, 0.46), 0.55), buff * 0.85);
						}
					}
				}
			}
			// A painted height gauge on one pilaster in four segments.
			if (v_id % 4 == 1 && abs(lx - 87.5) < 0.55 && v_local.z > 31.0 && a > 0.0 && a < 20.0) {
				float tick = step(fract(a), 0.06) * step(abs(lx - 87.5), 0.3);
				float five = step(fract(a / 5.0), 0.012);
				vec3 gc = mix(vec3(0.82, 0.82, 0.78), vec3(0.08), tick);
				gc = mix(gc, vec3(0.7, 0.12, 0.1), five);
				gc = mix(gc, vec3(0.1), step(0.48, abs(lx - 87.5)));  // (its border)
				c = mix(c, gc * mix(1.0, lum * 1.8, 0.35), 0.85);
			}
		}
		// The segment's number, stencilled in faded white: big up the sea face, 8 m up the land face over the (buried) blast door.
		if (front) {
			int n = v_id + 1;
			float nd = n < 10 ? 1.0 : (n < 100 ? 2.0 : 3.0);
			float gs = sea ? 3.0 : 1.2;
			float tl = (nd + 3.0) * gs;
			vec2 q = sea ? vec2((50.0 + tl * 0.5 - lx) / gs, (y - 30.0) / gs) : vec2((lx - 50.0 + tl * 0.5) / gs, (a - 8.0) / gs);
			float sc = stencil(n, q) * (0.55 + 0.35 * vn(p * 1.6));
			c = mix(c, vec3(0.86, 0.86, 0.82) * mix(1.0, lum * 1.8, 0.3), sc * 0.8);
		}
		ALBEDO = c * COLOR.rgb;
		ROUGHNESS = 0.95;
	}
	SPECULAR = 0.2;
}
