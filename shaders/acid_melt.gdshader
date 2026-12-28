shader_type canvas_item;
// The Fort-class's impale, from the seat (CockpitDeath.impale): corrosive acid welling out of the stinger
// where it's run into the pilot (src: its place on the screen) and running down from the torn roof,
// bubbling and smoking, eating the picture under it: the view smeared downward as it melts, charred at
// the acid's edge. melt 0..1 its spread; tsec the time.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float melt = 0.0;
uniform float tsec = 0.0;
uniform vec2 src = vec2(0.5, 1.08);  // (the chest, just under the bottom of the view: it wells up from there)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	// The pool round the wound: ragged, spreading, sagging downward.
	vec2 d2 = vec2((uv.x - src.x) * asp, (uv.y - src.y) * (uv.y > src.y ? 0.55 : 1.15));
	float f = fbm(uv * vec2(7.0, 5.0) + vec2(0.0, -tsec * 0.25));
	float r = melt * 0.62;
	float pool = length(d2) - r + (f - 0.5) * 0.45;
	// (and creeping in from the frame's edges, eating the view inward)
	float rim = min(min(uv.x, 1.0 - uv.x) * asp * 0.6, uv.y * 0.8) - melt * 0.16 - (fbm(uv * 9.0 + tsec * 0.1) - 0.5) * 0.12;
	pool = min(pool, rim);
	// Runs from the roof: columns, each its own length, creeping down.
	float wx = uv.x * 36.0 + (noise(vec2(uv.y * 9.0, floor(uv.x * 36.0))) - 0.5) * 0.5;  // (wandering as they run)
	float col = floor(wx);
	float h = hash(vec2(col, 3.1));
	float w = 0.08 + 0.14 * hash(vec2(col, 7.7));
	float cx = abs(fract(wx) - 0.5);
	float run_len = melt * (0.1 + 0.6 * h) * step(0.62, h) * smoothstep(0.0, 0.3, melt + h * 0.2 - 0.1);
	float run = max(uv.y - run_len, 0.0) * 4.0 + max(cx - w * 0.5, 0.0) * 1.2 - 0.001;
	// (a drop swelling at each run's end)
	float drop = length(vec2((fract(wx) - 0.5) / 36.0 * asp, uv.y - run_len)) - w * 0.03 * step(0.62, h) * step(0.05, melt);
	float edge = min(pool, min(run, drop * 6.0));
	float cover = 1.0 - smoothstep(-0.01, 0.01, edge);
	float burn = (1.0 - smoothstep(0.0, 0.05, abs(edge))) * step(0.02, melt);
	// The picture melting: pulled down from above, more near the acid.
	float pull = melt * (0.03 + 0.08 * smoothstep(0.25, 0.0, edge)) * (0.5 + f);
	vec3 scr = texture(screen_tex, uv - vec2((noise(uv * 30.0 + tsec) - 0.5) * 0.01 * melt, pull)).rgb;
	scr *= 1.0 - 0.35 * melt;
	// The acid: glowing yellow-green, churning, bubbles rising and bursting.
	vec2 bp = uv * vec2(28.0 * asp, 28.0) + vec2(0.0, tsec * 1.6);
	vec2 bc = floor(bp);
	float bh = hash(bc);
	float life = fract(tsec * (0.7 + bh) + bh * 7.0);
	float br = (0.15 + 0.3 * hash(bc + 2.0)) * life;
	float bd = length(fract(bp) - 0.5 - (vec2(hash(bc + 5.0), hash(bc + 9.0)) - 0.5) * 0.4);
	float ring = smoothstep(br, br - 0.06, bd) - smoothstep(br - 0.06, br - 0.14, bd);
	float inside = smoothstep(br - 0.05, br - 0.12, bd);
	vec3 acid = mix(vec3(0.32, 0.55, 0.03), vec3(0.78, 1.0, 0.2), fbm(uv * 14.0 + vec2(tsec * 0.6, -tsec * 0.9)));
	acid = mix(acid, vec3(0.12, 0.22, 0.02), inside * 0.6 * step(0.5, bh));
	acid += vec3(0.85, 1.0, 0.6) * ring * step(0.5, bh) * 0.8;
	acid *= 0.85 + 0.3 * sin(tsec * 9.0 + f * 12.0);
	vec3 c = mix(scr, acid, cover * 0.93);
	// Charred and smoking where it eats in.
	c = mix(c, vec3(0.12, 0.06, 0.02), burn * 0.75);
	c += vec3(1.0, 0.45, 0.05) * burn * 0.25 * (0.5 + 0.5 * sin(tsec * 23.0 + uv.x * 40.0));
	c = mix(c, c * vec3(0.7, 1.0, 0.55), melt * 0.4);
	COLOR = vec4(c, 1.0);
}
