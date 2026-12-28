shader_type spatial;
render_mode cull_disabled, vertex_lighting;
// Little infantry figures (scripts/infantry.gd): MultiMeshes, one per stretch of front (or per
// cell of it, close up). Every pose and movement is worked out here, so the CPU only writes an
// instance when a soldier's state changes. The mesh (Infantry.soldier_mesh, three LODs over one
// vertex buffer) carries per vertex: UV.x the body part (0 torso, 1 head, 2 left leg, 3 right leg,
// 4 left arm, 5 right arm, 6 muzzle flash, 7 rifle; the arms hang straight down and the rifle
// hangs muzzle-down in front of the right side of the chest: the arms reach for it wherever it's
// swung), UV2.x the kits that wear it (a bit per kit), UV2.y its material for the colour jitter
// (0 cloth, 1 gear, 2 skin, 3 none, 4 helmet, 5 flash). INSTANCE_CUSTOM:
//   x pose + 16 * kit. pose: 0 idle, 1 lean on the parapet, 2 aim, 3 fire, 4 run, 5 dead,
//           6 kneel aim, 7 kneel fire, 8 load (a gun crew), 9 point (an officer), 10 walk (a
//           runner's path at a stroll, rifle slung), 11 salute, 12 panic (cowering, or firing
//           wildly). kit: 0 rifleman, 1 radioman, 2 officer, 3 gun crew
//   y phase 0..1 (each soldier's own timing, and his look: the colour jitter and pose variants)
//   z run: the length of trench (m) a runner runs up and down, along its local -z
//   w height above the ground it stands at (a firing step)
// Each figure stands on the same ground as the terrain (height.gdshaderinc), at its own spot.
// v2 (the Blender figure, tools/blender/infantry_v2.py; v2 set by infantry.gd unless --soldier=v1):
// the same parts, kits and materials packed into UV2 (x part + 8 * material, y kits + 16 * lod), and
// UV the texture: a multiplier on the colour (0.5 none) with the camouflage, webbing, faces. Its
// cloth rows come twice (Type 2 camouflage, then plain olive drab: a soldier in the old fatigues
// reads the second copy), and the face twice (the officer's without the chin strap).

#include "res://shaders/height.gdshaderinc"

uniform float run_speed = 3.6;
uniform bool lod_tint = false;  // tests (--soldierlod): faces only the near LOD has blue, the far cards red
uniform bool v2 = false;
uniform bool placed_squad = false; // squad movement and ground height come from the instance
uniform sampler2D tex : filter_linear_mipmap, repeat_enable, hint_default_white;
const float OD_SHIFT = 96.0 / 256.0;  // (infantry_v2.py: the plain olive drab copy of the cloth rows)
const vec2 FACE_V = vec2(192.0, 212.0) / 256.0;  // the face strip; its strapless twin just below

varying vec3 vcol;
varying float vflash;
varying float vdead;

const vec2 HIP = vec2(0.92, 0.0);
const vec2 SHOULDER = vec2(1.42, 0.0);
const vec2 NECK = vec2(1.47, 0.0);
const float ARM = 0.535;  // shoulder to the middle of the hand
// On the hanging rifle, from the right shoulder (y, z): the pistol grip and the handguard.
const vec2 GRIP = vec2(-0.24, -0.11);
const vec2 FORE = vec2(-0.56, -0.12);
const vec3 L_SHOULDER = vec3(-0.27, 1.42, 0.0);
const vec3 R_SHOULDER = vec3(0.27, 1.42, 0.0);

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Rotate about the x axis through pivot (y, z): positive swings a hanging limb forward (-z)
// and a forward-pointing one up.
void pitch(inout vec3 p, inout vec3 n, vec2 pv, float a) {
	float c = cos(a);
	float s = sin(a);
	vec2 d = p.yz - pv;
	p.yz = pv + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	n.yz = vec2(n.y * c - n.z * s, n.y * s + n.z * c);
}

void yaw(inout vec3 p, inout vec3 n, float a) {
	float c = cos(a);
	float s = sin(a);
	p.xz = vec2(p.x * c + p.z * s, -p.x * s + p.z * c);
	n.xz = vec2(n.x * c + n.z * s, -n.x * s + n.z * c);
}

// Where a point (y, z from the shoulder) of the hanging rifle is once the rifle's swung up by a.
vec2 swung(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Rotate about the z axis through pivot (x, y): positive swings a hanging limb out to +x.
void roll(inout vec3 p, inout vec3 n, vec2 pv, float a) {
	float c = cos(a);
	float s = sin(a);
	vec2 d = p.xy - pv;
	p.xy = pv + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	n.xy = vec2(n.x * c - n.y * s, n.x * s + n.y * c);
}

// An arm (hanging from its shoulder sh) putting its hand on tgt: swung there and shortened or
// stretched to fit (no elbow: a bent arm reads as a short one).
void reach(inout vec3 v, inout vec3 n, vec3 sh, vec3 tgt) {
	vec3 d = tgt - sh;
	float len = length(d);
	vec3 r = v - sh;
	r.y *= clamp(len / ARM, 0.45, 1.2);
	vec3 dir = d / len;
	// The rotation taking straight down onto dir (Rodrigues), about axis down x dir.
	vec3 ax = vec3(-dir.z, 0.0, dir.x);
	float sn = length(ax);
	if (sn > 1e-4) {
		ax /= sn;
		float cs = -dir.y;
		r = r * cs + cross(ax, r) * sn + ax * dot(ax, r) * (1.0 - cs);
		n = n * cs + cross(ax, n) * sn + ax * dot(ax, n) * (1.0 - cs);
	} else if (dir.y > 0.0) {
		r.yz = -r.yz;
		n.yz = -n.yz;
	}
	v = sh + r;
}

// Where a point (y, z from the shoulder) of the hanging rifle is once the rifle's swung up by
// a, for a hand on it: x across the body.
vec3 on_rifle(vec2 p, float a, float x) {
	vec2 q = swung(p, a);
	return vec3(x, SHOULDER.x + q.x, q.y);
}

// Both hands on the rifle swung up by a.
void hold(inout vec3 v, inout vec3 n, bool arm_l, bool arm_r, float a) {
	if (arm_r) {
		reach(v, n, R_SHOULDER, on_rifle(GRIP, a, 0.19));
	} else if (arm_l) {
		reach(v, n, L_SHOULDER, on_rifle(FORE, a, 0.10));
	}
}

void vertex() {
	float kit = floor((INSTANCE_CUSTOM.x + 0.5) / 16.0);
	float pose = floor(INSTANCE_CUSTOM.x - kit * 16.0 + 0.5);
	float ph = INSTANCE_CUSTOM.y;
	float part;
	int kits;
	float mat;
	float lodf;
	if (v2) {
		float px = floor(UV2.x + 0.5);
		float ky = floor(UV2.y + 0.5);
		mat = floor(px / 8.0 + 0.01);
		part = px - mat * 8.0;
		lodf = floor(ky / 16.0 + 0.01);
		kits = int(ky - lodf * 16.0);
	} else {
		part = floor(UV.x + 0.5);
		kits = int(UV2.x + 0.5);
		mat = floor(UV2.y + 0.5);
		lodf = UV.y;
	}
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float t = TIME + ph * 37.0;
	float h1 = hash1(ph * 71.3 + 0.1);
	float h2 = hash1(ph * 113.7 + 0.3);
	float h3 = hash1(ph * 29.1 + 0.7);
	// Nobody's kit is quite the same shade: newer or faded (khaki) cloth, darker or lighter webbing
	// and helmet covers, skin tones.
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (mat == 0.0) {
		c *= 0.84 + 0.3 * h1;
		c = mix(c, c * vec3(1.2, 1.07, 0.76), h2 * 0.75);
	} else if (mat == 1.0) {
		c *= 0.78 + 0.44 * h3;
	} else if (mat == 2.0) {
		c *= mix(vec3(0.74, 0.76, 0.8), vec3(1.1, 1.03, 0.95), h2);
	} else if (mat == 4.0) {
		c *= 0.82 + 0.36 * h3;
		c = mix(c, c * vec3(1.12, 1.06, 0.82), h1 * 0.6);
	}
	if (lod_tint && lodf > 0.5) {
		c = lodf > 1.5 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.2, 1.0);
	}
	if (v2) {
		// About a third still in the old plain olive drab fatigues; the officer's face has no chin strap.
		if ((mat == 0.0 || mat == 4.0) && UV.y < OD_SHIFT && hash1(ph * 53.1 + 0.9) < 0.35) {
			UV.y += OD_SHIFT;
		} else if (kit == 2.0 && UV.y > FACE_V.x && UV.y < FACE_V.y) {
			UV.y += FACE_V.y - FACE_V.x;
		}
	}
	vcol = c;
	vflash = 0.0;
	vdead = 0.0;
	bool upper = part < 1.5 || part > 3.5;  // torso, head, arms, rifle, flash
	bool arm_l = part == 4.0;
	bool arm_r = part == 5.0;
	bool gun = part > 5.5;  // the rifle and its flash
	bool fire = pose == 3.0 || pose == 7.0;
	bool wild = pose == 12.0 && h3 >= 0.5;  // panic: blazing away, swinging about
	bool cower = pose == 12.0 && !wild;  // panic: curled up under his arms
	bool aiming = fire || wild || pose == 2.0 || pose == 6.0;
	// Firing: irregular bursts, a flash at the muzzle on each shot and a little kick.
	float shot = 0.0;
	if (fire || wild) {
		float rate = (wild ? 8.0 : 2.5) + 5.0 * hash1(ph * 91.0);
		bool burst = wild || sin(TIME * (0.6 + ph) + ph * 40.0) > -0.25;
		shot = (burst && fract(TIME * rate + ph * 13.0) < 0.2) ? 1.0 : 0.0;
	}
	if (part == 6.0) {
		// The flash only exists for the instant of a shot.
		vflash = shot;
		v = mix(vec3(0.14, 0.47, -0.17), v, shot);
	}
	float s = 0.0;  // runner: how far along its run
	bool back = false;
	if (pose == 4.0 || pose == 10.0) {
		bool walk = pose == 10.0;
		float L = max(INSTANCE_CUSTOM.z, 1.0);
		float u = fract(TIME * (walk ? 1.4 : run_speed) / (2.0 * L) + ph);
		if (!placed_squad) {
			back = u > 0.5;
			s = L * (back ? 2.0 - 2.0 * u : 2.0 * u);
		}
		float st = TIME * (walk ? 4.6 : 9.0) + ph * 20.0;
		float sw = walk ? 0.38 : 0.65;
		if (part == 2.0) {
			pitch(v, n, HIP, sw * sin(st));
		} else if (part == 3.0) {
			pitch(v, n, HIP, -sw * sin(st));
		}
		if (walk) {
			// The rifle slung, the left arm swinging, the right hand at the sling.
			if (arm_l) {
				pitch(v, n, SHOULDER, -0.8 * sw * sin(st));
			} else if (arm_r) {
				pitch(v, n, SHOULDER, 0.2 + 0.15 * sw * sin(st));
			} else if (gun) {
				pitch(v, n, SHOULDER, 0.12);
			}
		} else {
			// The rifle at the port, both hands on it, leaning into the run.
			float r = 1.0 + 0.1 * sin(st * 2.0);
			if (gun) {
				pitch(v, n, SHOULDER, r);
			} else {
				hold(v, n, arm_l, arm_r, r);
			}
			if (upper) {
				pitch(v, n, HIP, -0.22);
			}
		}
		v.y += (walk ? 0.025 : 0.05) * abs(sin(st));
	} else if (pose == 5.0) {
		vdead = 1.0;
		float side = h1 < 0.5 ? 1.0 : -1.0;
		// Sprawled: arms flung out or up over the head, legs apart, all flat on the ground.
		if (arm_l || arm_r) {
			roll(v, n, vec2(arm_l ? -0.22 : 0.22, SHOULDER.x), (arm_l ? -1.0 : 1.0) * (0.3 + hash1(ph * 3.0 + part) * 2.5));
		} else if (part == 2.0 || part == 3.0) {
			roll(v, n, vec2(part == 2.0 ? -0.06 : 0.06, HIP.x), (part == 2.0 ? -1.0 : 1.0) * (0.05 + 0.35 * hash1(ph * 5.0 + part)));
		} else if (gun) {
			roll(v, n, vec2(0.22, SHOULDER.x), 0.4 + 0.8 * h2);
		}
		pitch(v, n, vec2(0.0, 0.0), 1.5708 * side);
		yaw(v, n, ph * 6.2831);
		v.y += 0.13;
	} else {
		bool kneel = pose == 6.0 || pose == 7.0 || pose == 8.0 || cower;
		if (aiming) {
			// Rifle in the shoulder, cheek on the stock, the left hand under the handguard.
			float r = 1.5708 + 0.03 * sin(t * 1.3);
			if (gun) {
				pitch(v, n, SHOULDER, r);
			} else if (part == 1.0) {
				pitch(v, n, NECK, -0.15);
			} else {
				hold(v, n, arm_l, arm_r, r);
			}
			if (upper) {
				v.z += shot * 0.05;  // recoil
				v.y += 0.01 * sin(t * 1.3);
				if (wild) {
					yaw(v, n, 0.55 * sin(t * 2.3) + 0.2 * sin(t * 5.1));
				}
			}
		} else if (cower) {
			// Curled up under his arms, shaking, the rifle let go of.
			if (arm_l || arm_r) {
				reach(v, n, arm_l ? L_SHOULDER : R_SHOULDER, vec3(arm_l ? 0.06 : -0.06, 1.78, -0.08));
			} else if (gun) {
				pitch(v, n, SHOULDER, 0.35);
			}
			if (upper) {
				pitch(v, n, HIP, -0.55);
				v.x += 0.012 * sin(TIME * 41.0 + ph * 9.0);
			}
		} else if (pose == 1.0) {
			// Leaning on the parapet, watching, the rifle laid on it.
			if (arm_l || arm_r) {
				pitch(v, n, SHOULDER, 1.2);
			} else if (gun) {
				pitch(v, n, SHOULDER, 1.25);
			}
			if (upper) {
				pitch(v, n, HIP, -0.3);
			}
			if (part == 1.0) {
				yaw(v, n, 0.4 * sin(t * 0.4));
			}
		} else if (pose == 8.0) {
			// Loading: both arms working up and down, the rifle slung.
			if (arm_l || arm_r) {
				pitch(v, n, SHOULDER, 1.6 + 0.9 * sin(t * 2.2));
			} else if (gun) {
				pitch(v, n, SHOULDER, 0.15);
			}
		} else if (pose == 11.0) {
			// A salute: the right hand up to the brow, the rifle slung, stood straight.
			if (arm_r) {
				reach(v, n, R_SHOULDER, vec3(0.13, 1.63, -0.13));
			} else if (gun || arm_l) {
				pitch(v, n, SHOULDER, 0.08);
			}
		} else if (pose == 9.0) {
			// Pointing the way, the rifle slung.
			if (arm_r) {
				reach(v, n, R_SHOULDER, vec3(0.33, 1.62, -0.5));
			} else if (gun) {
				pitch(v, n, SHOULDER, 0.12);
			} else if (arm_l) {
				pitch(v, n, SHOULDER, 0.15);
			}
		} else {
			// Standing easy: some with the rifle slung, the rest holding it at the low ready; a
			// look around now and then.
			if (h3 < 0.5) {
				if (arm_l || arm_r || gun) {
					pitch(v, n, SHOULDER, 0.12 + 0.05 * sin(t * 0.7));
				}
			} else {
				float r = 0.85 + 0.05 * sin(t * 0.7);
				if (gun) {
					pitch(v, n, SHOULDER, r);
				} else {
					hold(v, n, arm_l, arm_r, r);
				}
			}
			if (part == 1.0) {
				yaw(v, n, 0.6 * sin(t * 0.27) * step(0.3, sin(t * 0.11)));
			}
			if (upper) {
				v.x += 0.02 * sin(t * 0.5);
			}
		}
		if (kneel) {
			if (part == 2.0) {
				pitch(v, n, HIP, 0.93);  // the front foot planted
				v.y -= 0.42;
			} else if (part == 3.0) {
				pitch(v, n, HIP, -1.1);  // the back knee down
				v.y -= 0.42;
			}
			if (upper) {
				v.y -= 0.42;
			}
		}
	}
	if (back) {
		yaw(v, n, 3.14159);
	}
	v.z -= s;
	// Kit this soldier doesn't wear (another's headgear, pack or radio): collapsed to nothing.
	if (((kits >> int(kit)) & 1) == 0) {
		v = vec3(0.0, 0.8, 0.0);
	}
	// Stand it on the ground under where it is now (a runner's spot moves).
	vec3 inst = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, -s, 1.0)).xyz;
	if (!placed_squad) {
		float h = terrain_height(at.xz + origin_xz);
		v.y += h + INSTANCE_CUSTOM.w - inst.y;
	}
	VERTEX = v;
	NORMAL = n;
}

void fragment() {
	vec3 c = vcol;
	if (v2) {
		c *= texture(tex, UV).rgb * 2.0;
	}
	if (vdead > 0.5) {
		c *= 0.7;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	if (vflash > 0.5) {
		EMISSION = vec3(4.0, 3.0, 1.2);
	}
}
