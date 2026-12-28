shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled, skip_vertex_transform;

// A round's streak: one instance per round in a pooled MultiMesh (scripts/weapons.gd). The
// instance transform carries the round, not a shape:
//   origin    = the round itself (the streak's hot head),
//   basis z   = head -> tail: the round's motion relative to the camera over a short exposure,
//   |basis x| = glow half-width (m),  |basis y| = brightness (0: an unused slot, not drawn),
//   colour    = glow colour, alpha = the white core's width (fraction of the glow).
// The quad is laid out in screen space between the projected head and tail, so the streak lies
// exactly along the round's path on screen in every view (main sensor, side/chin feeds, the zoom
// inset), and seen end-on it closes up into a round spark instead of a sideways slab.

uniform float min_px = 2.5;    // half-width floor in pixels: a far round is still a thin line
// ...out to here; past it the floor thins to far_px (the army's rounds kilometres off: at the
// 854x480 RETRO world resolution a 2.5 px floor round each one, seen end-on (fired away from or
// toward the camera), is a fat glowing square: 'giant cubes'). A far round is a pixel-thin streak.
global uniform float px_floor_k;  // the width floor's scale: 1 flat; VR thinner (VrRig.PX_FLOOR_K: its wide view's pixels fill the eye)
uniform float far_from = 450.0;
uniform float far_to = 1600.0;
uniform float far_px = 0.6;
// The glow's true width shrinks to this fraction of the near one over the same band: the near
// glow is drawn big on purpose (the Developer: rounds "WAY too small"), but magnified through a
// narrow field of view (the zoom inset, the sensor zoom) a 2-5 m glow kilometres off is a fat
// block of pixels: a far round keeps a believable few tens of centimetres.
uniform float far_wk = 0.25;
uniform float near_w = 0.4;    // (m) clip the streak to this far in front of the camera
uniform float core_hot = 1.3;
// PARTICLES FULL (Weapons._rich_tick; the Developer 2026-11-11 battle effects, pass 2): a thinner, hotter core in a glow
// that falls off softer, with a faint wide halo (the burning compound's light in the air); the same width floor, the same
// length (the exposure, by speed): as readable far off. 0: the old streak.
uniform float rich = 0.0;

varying vec2 v_q;              // x: across (-1..1 of the glow), y: along (px from the head)
varying flat vec4 v_seg;       // length px, head half-width px, tail half-width px, brightness
varying flat vec4 v_col;

void vertex() {
	float k = length(MODEL_MATRIX[1].xyz);
	vec3 head = MODEL_MATRIX[3].xyz;
	vec4 ch = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(head, 1.0));
	vec4 ct = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(head + MODEL_MATRIX[2].xyz, 1.0));
	if (k < 0.002 || (ch.w < near_w && ct.w < near_w)) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);  // outside the clip volume: nothing drawn
	} else {
		// Clip the segment to the near side (a round passing the camera).
		if (ch.w < near_w) {
			ch = mix(ch, ct, (near_w - ch.w) / (ct.w - ch.w));
		} else if (ct.w < near_w) {
			ct = mix(ct, ch, (near_w - ct.w) / (ch.w - ct.w));
		}
		vec2 half_px = VIEWPORT_SIZE * 0.5;
		vec2 sh = ch.xy / ch.w * half_px;
		vec2 st = ct.xy / ct.w * half_px;
		vec2 dv = st - sh;
		float len = length(dv);
		vec2 dir = len > 0.001 ? dv / len : vec2(1.0, 0.0);
		vec2 perp = vec2(-dir.y, dir.x);
		float px_m = length(MODEL_MATRIX[0].xyz) * PROJECTION_MATRIX[1][1] * half_px.y;  // half-width (px) x depth
		float fk = smoothstep(far_from, far_to, min(ch.w, ct.w));
		px_m *= mix(1.0, far_wk, fk);
		float hwh_true = px_m / ch.w;
		float floor_px = max(mix(min_px, far_px, fk) * px_floor_k, min(far_px, 0.5));
		float hwh = max(hwh_true, floor_px);
		float hwt = max(px_m / ct.w, floor_px);
		// Thinner than the floor: dimmer instead (but a tracer is meant to be seen far off).
		float energy = clamp(hwh_true / hwh, mix(0.6, 0.4, fk), 1.0);
		// Brightness flicker: per round, stepped (a burning trace compound, not a smooth glow).
		float fl = 0.78 + 0.4 * fract(sin(float(INSTANCE_ID) * 12.9898 + floor(TIME * 24.0) * 78.233) * 43758.5453);
		float e = UV.y;  // 0 head, 1 tail
		float along = mix(-hwh, len + hwt, e);  // (caps past both ends: end-on it's a round dot)
		vec2 p = sh + dir * along + perp * UV.x * mix(hwh, hwt, e);
		POSITION = vec4(p / half_px, mix(ch.z / ch.w, ct.z / ct.w, e), 1.0);
		v_q = vec2(UV.x, along);
		v_seg = vec4(len, hwh, hwt, k * fl * energy);
		v_col = COLOR;
	}
}

void fragment() {
	float a = v_q.y;
	float len = max(v_seg.x, 0.001);
	float t = clamp(a / len, 0.0, 1.0);
	float tw = mix(1.0, 0.3, t);  // tapers from the head to the tail
	float dx = abs(v_q.x) / tw;
	float dh = a < 0.0 ? -a / v_seg.y : (a > len ? (a - len) / (v_seg.z * 0.3) : 0.0);
	float d2 = dx * dx + dh * dh;
	float glow = exp(-d2 * 2.2) * (1.0 - 0.6 * t);
	float core = clamp(1.0 - sqrt(d2) / max(v_col.a * mix(1.0, 0.6, rich), 0.05), 0.0, 1.0);
	core = core * core * (1.0 - 0.55 * t) * mix(1.0, 1.45, rich);
	if (rich > 0.5) {
		glow = exp(-d2 * 3.2) * 0.85 * (1.0 - 0.7 * t) + max(exp(-d2 * 1.6) - 0.2, 0.0) * 0.2 * (1.0 - t);
	}
	// Premultiplied: the glow covers what's behind it a little (it stays orange against a bright
	// sky or dry grass), the hot core (the glow colour burned toward white) adds on top of that.
	float b = v_seg.w;
	vec3 hot = mix(v_col.rgb, vec3(1.0, 0.96, 0.85), 0.6) * core_hot;
	ALBEDO = (v_col.rgb * glow * 1.3 + hot * core) * b;
	ALPHA = clamp((glow + core) * b, 0.0, 0.95);
}
