shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// The Fort-class's stinger tentacle (assets/beta/fort/fort_tentacle.glb, tools/blender/fort_v1.py tentacle):
// authored straight along Blender's +Y (TENT_LEN m, the stinger beyond; -Z in the imported mesh), bent here along a curve of 15 joints
// (scripts/fort_class.gd sets them, in the mesh node's space: world). Each vertex at its height y sits on the
// curve at y / seg joints in, its x / z out along that point's side / up; past the cord's end (the
// stinger) it carries on straight along the last joint's tangent, unstretched.

uniform vec3 jp[15];  // joint positions
uniform vec3 jt[15];  // tangents (unit)
uniform vec3 ju[15];  // up (unit, across the tangent)
uniform float seg = 2.857143;
uniform float rest_len = 40.0;
uniform float girth = 1.0;
uniform float sting_from = 39.0;  // y where the stinger begins
uniform bool hive = false;  // (the hive's own tails, HiveDefences: dark red-purple conduit, a bone stinger; the Fort-class's keep their colours)

varying vec3 vcol;
varying float vy;
varying float vbarb;  // 1 on the barb (the mesh's UV u: fort_v1.py's mask), 0 on the cord
varying vec3 vlp;  // the vertex in the straight cord's own frame (m): the skin below sticks to it as it bends

// The skin (the Developer 2026-11-11: "make sure the BETA's tail stinger has some kind of texture to match"): the
// body's hide (fort_albedo) is a pale, finely grained flesh in blotches with dark creases, its spike a deep red in
// fibrous streaks; the cord's mesh has no atlas UVs (its u is the barb's mask), so the same look is made here.
float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float n3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	// (the glTF's frame: Blender's +Y, the length, is -Z here; its +Z, up, is +Y)
	vec3 lv = vec3(VERTEX.x, -VERTEX.z, VERTEX.y);
	vec3 ln = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
	float y = lv.y;
	vec3 c;
	vec3 t;
	vec3 u;
	if (y <= rest_len) {
		float s = clamp(y / seg, 0.0, 14.0);
		int i = min(int(s), 13);
		float f = s - float(i);
		c = mix(jp[i], jp[i + 1], f);
		t = normalize(mix(jt[i], jt[i + 1], f));
		u = mix(ju[i], ju[i + 1], f);
	} else {
		t = jt[14];
		c = jp[14] + t * (y - rest_len);
		u = ju[14];
	}
	u = normalize(u - t * dot(u, t));
	vec3 sd = cross(t, u);
	vbarb = step(0.5, UV.x);
	float g = (y < sting_from && vbarb < 0.5) ? girth : 1.0;  // (the barb never thins: it's the body's spike)
	if (hive) {
		g = girth * ((y < sting_from && vbarb < 0.5) ? mix(1.8, 0.55, clamp(y / sting_from, 0.0, 1.0)) * (1.0 + 0.16 * step(0.72, fract(y / 4.0))) : 1.0);  // (tapering, its collars standing proud)
	}
	VERTEX = c + sd * lv.x * g + u * lv.z * g;
	NORMAL = normalize(sd * ln.x + t * ln.y + u * ln.z);
	vcol = COLOR.rgb;
	vy = y;
	vlp = lv;
}

void fragment() {
	// The barb (2026-10-24): shaded exactly as the body's resting spike (fort.gdshader: roughness 0.55,
	// specular 0.35, rim 0.12) so it reads the same deep red; the cord keeps its wet look and rim. (The barb's
	// old red lock-warning glow is gone with it: the warning is the HUD's STRIKE IMMINENT and its tone.)
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (hive) {
		float collar = step(0.72, fract(vy / 4.0));
		float seam = (1.0 - smoothstep(0.0, 0.05, abs(fract(vy / 4.0) - 0.7)));
		ALBEDO = vbarb > 0.5 ? vec3(0.62, 0.57, 0.47) : mix(vec3(0.2, 0.09, 0.14) * (0.7 + 0.6 * dot(vcol, vec3(0.4))), vec3(0.55, 0.5, 0.41), collar);
		ROUGHNESS = 0.55;
		SPECULAR = 0.35;
		EMISSION = vec3(0.08, 0.2, 0.6) * rim * 0.6 + (vbarb > 0.5 ? vec3(0.0) : vec3(0.14, 0.38, 1.0) * seam * 1.6);
	} else {
	vec3 c = vcol;
	if (vbarb > 0.5) {
		// (the spike's fibres: streaks run its length, darker toward the point)
		float f = n3(vlp * vec3(5.0, 0.35, 5.0)) * 0.6 + n3(vlp * vec3(14.0, 1.2, 14.0)) * 0.4;
		c *= mix(0.4, 1.2, f) * mix(1.0, 0.65, smoothstep(sting_from + 2.0, sting_from + 8.0, vlp.y));
		ROUGHNESS = 0.55;
		SPECULAR = 0.35;
	} else {
		// (the hide: blotches, a fine grain, and dark creases in the folds)
		float b = n3(vlp * 0.9) * 0.65 + n3(vlp * 2.3) * 0.35;
		float g = n3(vlp * 9.0) * 0.6 + n3(vlp * 4.5) * 0.4;
		float r = 1.0 - abs(2.0 * n3(vlp * vec3(2.2, 1.1, 2.2) + 7.3) - 1.0);
		c *= mix(0.72, 1.14, b) * mix(0.8, 1.1, g);
		c = mix(c, c * vec3(0.42, 0.24, 0.2), smoothstep(0.86, 0.97, r) * 0.75);
		ROUGHNESS = 0.5;
		SPECULAR = 0.4;
	}
	ALBEDO = c;
	EMISSION = c * rim * (vbarb > 0.5 ? 0.12 : 0.15);
	}
}
