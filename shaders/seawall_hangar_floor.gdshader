// THE SEAWALL's BOX HANGAR: its floor, ONE surface (scripts/seawall_hangar.gd). Everything painted or burnt on it is drawn
// here, not laid over it as more faces (the Developer 2026-12-06: "check for Z fighting"): the lanes' yellow lines, the two
// foot-track beds a lane with their edge lines, the spot's box, the second row's dashed hold line, the lane's number (the
// tubes' sign sheet, as a stencil), the local pilot's chevrons, the scorch down each lane from the deflector to the mouth,
// oil and wear; and after a launch the lane's heat glow (`blast`, set by the script only while one's on).
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://shaders/seawall_hangar.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : source_color, filter_linear_mipmap;
uniform float tile_m = 16.0;
uniform sampler2D tex2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // (another pour, in patches: hg_patch)
uniform float tile2_m = 13.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float spot_d = 95.0;
uniform float row2_d = 140.0;
uniform float defl_d = 111.0;
uniform float defl_len = 11.0;
uniform float track_in = 0.3;
uniform float track_out = 4.9;
uniform float lip_z = -10.0;
uniform int my_lane = -1;  // the local pilot's lane (0..3, x = 45 - 30 k), -1: none
uniform vec4 blast = vec4(0.0);
uniform float alarm = 0.0;
uniform int tiling = 2;
uniform float sheen = 1.0;  // the floor's mirrored lamps and day: 0 with LIGHT SHAFTS off (POTATO, LOW) (SeawallHangar._look_tick)  // 2: hex tiling (hg_hex); 1: the earlier two-fetch blend, for comparison (--hangar-tiling=1)

varying vec3 lp;
varying flat vec3 cam_l;

void vertex() {
	lp = VERTEX;
	cam_l = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float box_line(vec2 q, vec2 half, float w) {
	vec2 d = abs(q) - half;
	float outside = max(d.x, d.y);
	return step(-w, outside) * step(outside, 0.0);
}

void fragment() {
	vec2 uv = lp.xz;
	vec2 fw = fwidth(uv);
	// (hex-tiled, each cell turned and shifted, the tile's own blotches softened: its grain only. The stains are hg_grime's,
	// in world space, and the wear in the lanes below. The Developer 2026-12-09: the floor "still looks tiled and repeating")
	vec3 c;
	float avg = dot(textureLod(tex, vec2(0.5), 10.0).rgb, vec3(0.333));
	float m = avg * (0.8 + 0.4 * hg_noise(uv / 6.0));
	float slab_id = 0.0;
	if (tiling >= 2) {
		// A SEALED DECK (the Developer 2026-12-09: "the floor of the hangar is still ugly"; the anime frame: a clean blue-grey
		// floor with a sheen): one designed tone, the tile's grain only faintly in it (hex-tiled: no repeat), each slab a
		// shade of its own, the slabs' sawn joints crisp. Wear only where machines go: below.
		float g = dot(hg_hex(tex, uv / tile_m, 1.0), vec3(0.333)) / max(avg, 0.05);
		vec2 sid = floor(vec2(lp.x / 30.0, lp.z / 12.5));
		slab_id = hg_hash(sid + 7.3);
		c = vec3(0.215, 0.25, 0.3) * (1.0 + 0.16 * clamp(g - 1.0, -1.0, 1.0)) * (0.965 + 0.07 * slab_id) * (0.94 + 0.1 * hg_fbm(uv / 34.0));
	} else {
		c = hg_patch(hg_iq(tex, uv / tile_m), tex2, uv, tile2_m, 0.8, 0.0);
		m = dot(texture(tex, uv.yx / (tile_m * 4.37) + vec2(0.31, 0.67)).rgb, vec3(0.333));
		c *= clamp(0.55 + 0.45 * m / max(avg, 0.05), 0.6, 1.3) * (0.78 + 0.44 * hg_fbm(uv / 27.0));
	}
	// the slab's joints: sawn, crisp, dark
	float joint;
	if (tiling >= 2) {
		// (slabs a lane wide, 12.5 m long: the joints along the lanes' edges and across every 12.5 m, faded with distance)
		vec2 jd = vec2(abs(fract(lp.x / 30.0 + 0.5) - 0.5) * 30.0, abs(fract(lp.z / 12.5 + 0.5) - 0.5) * 12.5);
		vec2 jw = max(fw * 1.2, vec2(0.012));
		joint = max(1.0 - smoothstep(0.035, 0.035 + jw.x, jd.x), 1.0 - smoothstep(0.035, 0.035 + jw.y, jd.y));
		joint *= 1.0 - smoothstep(0.05, 0.25, max(fw.x, fw.y));
		c *= 1.0 - 0.45 * joint;
		c *= 1.0 + 0.06 * (smoothstep(0.035 + jw.x * 3.0, 0.035, jd.x) + smoothstep(0.035 + jw.y * 3.0, 0.035, jd.y)) * (1.0 - joint);  // (the arris catching the light)
	} else {
		vec2 jq = vec2(abs(fract((lp.x + 15.0) / 30.0) - 0.5) * 30.0, abs(fract(lp.z / 12.5) - 0.5) * 12.5);
		joint = max(smoothstep(0.09, 0.03, jq.x), smoothstep(0.09, 0.03, jq.y)) * (0.6 + 0.4 * hg_noise(uv / 0.8));
		c *= 1.0 - 0.45 * joint;
	}
	c *= tint;
	// the lane this point is in: k 0..3, its middle at x = 45 - 30 k (SeawallHangar: local x = -l)
	float kf = clamp(floor((60.0 - lp.x) / 30.0), 0.0, 3.0);
	float cx = 45.0 - 30.0 * kf;
	float dx = lp.x - cx;
	float adx = abs(dx);
	float z = lp.z;
	float wear = smoothstep(0.3, 0.62, hg_noise(uv / 0.7) * 0.5 + hg_noise(uv / 3.1) * 0.5 + hg_noise(uv / 17.0) * 0.3);
	// the foot tracks' beds: darker, worn steel, a bright edge either side
	float in_track = step(track_in, adx) * step(adx, track_out) * step(lip_z + 1.0, z) * step(z, spot_d + 5.0);
	c = mix(c, c * vec3(0.5, 0.52, 0.56) + 0.012, in_track);
	float edge = (smoothstep(0.16, 0.08, abs(adx - track_in)) + smoothstep(0.16, 0.08, abs(adx - track_out))) * step(lip_z + 1.0, z) * step(z, spot_d + 5.0);
	c = mix(c, vec3(0.2, 0.21, 0.23), clamp(edge, 0.0, 1.0) * 0.8);
	// oil and tyre grime, patchy; scuffed dark down the middle of each lane (feet, tow tugs, the plates' sleds) and along the
	// track beds' rails, in streaks along the lane
	float clean = tiling >= 2 ? 0.35 : 1.0;  // (the deck kept: a third of the grime)
	c *= 1.0 - 0.35 * clean * smoothstep(0.55, 0.8, hg_fbm(uv / 9.0 + 31.0));
	float lane_k = step(lip_z, z) * step(z, HG_LEN - 6.0);
	float scuff = smoothstep(7.0, 1.5, adx) * (0.4 + 0.6 * hg_noise(vec2(lp.x / 0.9, z / 14.0) + 3.0));
	float rails = (smoothstep(1.1, 0.2, abs(adx - track_in)) + smoothstep(1.1, 0.2, abs(adx - track_out))) * step(z, spot_d + 5.0);
	c *= 1.0 - lane_k * clean * (0.38 * scuff + 0.25 * clamp(rails, 0.0, 1.0)) * (0.45 + 0.55 * hg_noise(vec2(lp.x / 2.0, z / 7.0) + 11.0));
	// the scorch: from the deflector's foot to the mouth, in streaks along the lane, heaviest behind the spot
	float across = smoothstep(7.5, 2.0, adx);
	float streak = 0.45 + 0.55 * hg_noise(vec2(lp.x / 0.55, z / 26.0));
	float sc_behind = smoothstep(spot_d - 4.0, spot_d + 4.0, z) * smoothstep(defl_d + 1.0, defl_d - 2.0, z);
	float sc_ahead = smoothstep(lip_z, lip_z + 14.0, z) * smoothstep(spot_d + 2.0, spot_d - 8.0, z) * (0.35 + 0.3 * smoothstep(40.0, 0.0, z));
	float scorch = across * streak * clamp(0.85 * sc_behind + sc_ahead, 0.0, 1.0);
	c *= 1.0 - (tiling >= 2 ? 0.6 : 0.78) * scorch * (tiling >= 2 ? (0.4 + 0.6 * sc_behind) : 1.0);
	// PAINT (yellow, worn): lane lines, the spot's box, the hold line's dashes, the chevrons, the number
	float paint = 0.0;
	paint += smoothstep(0.26, 0.2, abs(adx - 9.0)) * step(lip_z, z) * step(z, HG_LEN - 8.0);
	paint += box_line(vec2(dx, z - spot_d), vec2(6.6, 5.2), 0.4);
	float hz = z - (row2_d - 9.0);
	paint += step(0.0, hz) * step(hz, 0.5) * step(adx, 12.0) * step(fract((dx + 12.0) / 3.6), 0.61);
	if (int(kf) == my_lane) {
		// (the local pilot's own: chevrons up the lane to the spot, a bar at its back edge)
		float t = z - (spot_d + 9.0) - adx * 0.52;
		paint += step(0.0, t) * step(t, 24.0) * step(fract(t / 5.0), 0.19) * step(adx, 5.0);
		paint += step(spot_d + 5.6, z) * step(z, spot_d + 6.3) * step(adx, 5.9);
	}
	// (the number: read from the second row, looking out; the sign sheet's cells 01..04)
	vec2 nq = vec2((dx + 3.4) / 6.8, (z - (defl_d + defl_len + 2.2)) / 6.4);
	if (nq.x > 0.0 && nq.x < 1.0 && nq.y > 0.0 && nq.y < 1.0) {
		float cell = 3.0 - kf;
		vec2 c0 = vec2(mix(40.0, 1145.0, cell / 3.0), 86.0) / 1536.0;
		if (cell > 0.5 && cell < 1.5) { c0.x = 418.0 / 1536.0; }
		if (cell > 1.5 && cell < 2.5) { c0.x = 781.0 / 1536.0; }
		vec2 suv = c0 + vec2(0.06 + nq.x * 0.88, 0.08 + nq.y * 0.84) * vec2(345.0, 406.0) / 1536.0;
		// (its mip chosen by hand: inside a branch the sampler's own choice is undefined, and it took the smallest: no number)
		paint += smoothstep(0.16, 0.3, dot(textureLod(signs, suv, log2(max(max(fw.x, fw.y) * 63.0, 1.0))).rgb, vec3(0.333)));
	}
	// (hard used: scuffed thin in patches, burnt off under the scorch, a dull ochre not a fresh yellow)
	if (tiling >= 2) {
		// (kept up: bold and clean, worn a little only where the feet go, burnt only in the blast)
		paint = clamp(paint, 0.0, 1.0) * mix(0.8, 1.0, wear) * (1.0 - 0.5 * scorch);
		c = mix(c, vec3(0.6, 0.45, 0.07), paint);
	} else {
		paint = clamp(paint, 0.0, 1.0) * mix(0.22, 0.95, wear) * (1.0 - 0.8 * scorch);
		c = mix(c, vec3(0.46, 0.33, 0.04) * (0.75 + 0.25 * m / max(avg, 0.05)), paint);
	}
	vec3 outc = c * hall_light(lp, vec3(0.0, 1.0, 0.0), alarm, TIME);
	if (tiling >= 2 && sheen > 0.5) {
		// THE SHEEN: the sealed deck mirrors, softly, what's over it: the roof's strip lights (their rows 6 m either side of
		// each lane's middle, 11.3 m fittings every 15 m) and the day through the mouth. The eye's ray mirrored in the floor,
		// carried up to the lamps or out to the mouth; blurred the further it goes; stronger at a grazing look.
		vec3 cm = vec3(cam_l.x, -cam_l.y, cam_l.z);
		vec3 d = lp - cm;
		float dl = length(d);
		float fres = 0.03 + 0.4 * pow(1.0 - clamp(d.y / dl, 0.0, 1.0), 5.0);
		float t = (HG_H - 0.62 - lp.y) / max(d.y, 0.05);
		vec3 q = lp + d * t;
		float w = 0.22 + 0.02 * dl * t;
		float zz = mod(q.z - 3.2, 15.0);
		float wz = max(w * 2.0, 1.2);  // (blurred more along the ray than across it: streaks, as on a polished floor)
		float strip = exp(-pow(hg_strip_dx(q.x) / w, 2.0)) * mix(0.55, 1.0, smoothstep(-wz, wz, zz) * smoothstep(11.3 + wz, 11.3 - wz, zz)) * smoothstep(0.0, 4.0, q.z) * smoothstep(HG_LEN - 4.0, HG_LEN - 10.0, q.z);
		vec3 refl = vec3(1.0, 0.93, 0.8) * 0.4 * strip;
		if (d.z < -0.01) {
			float sm = -lp.z / d.z;  // (to the mouth's line)
			vec3 m0 = lp + d * sm;
			float bl = 0.5 + 0.03 * dl * sm;
			refl += vec3(0.62, 0.74, 0.86) * 0.5 * smoothstep(HG_MOUTH_H + bl, HG_MOUTH_H - bl, m0.y) * smoothstep(61.0 + bl, 61.0 - bl, abs(m0.x));
		}
		outc += refl * fres * (1.0 - 0.7 * scorch) * (0.85 + 0.15 * slab_id) * (1.0 - 0.5 * joint);
	}
	// a launch's heat on the lane (behind the spot to the deflector, and a wash ahead)
	float b = kf < 0.5 ? blast.x : (kf < 1.5 ? blast.y : (kf < 2.5 ? blast.z : blast.w));
	if (b > 0.001) {
		float hot = across * (smoothstep(spot_d - 12.0, spot_d + 2.0, z) * smoothstep(defl_d + 2.0, defl_d - 4.0, z));
		outc += vec3(1.0, 0.42, 0.1) * b * hot * (0.3 + 0.5 * hg_fbm(uv / 1.7 + vec2(0.0, TIME * 2.0)));
	}
	ALBEDO = hall_haze(outc, cam_l, lp);
}
