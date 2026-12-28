shader_type spatial;
render_mode cull_disabled, vertex_lighting;
// Swarm creatures drawn as MultiMeshes (per formation, kind and chunk). The shader stands each one on the
// ground (same height function as the terrain) and animates its scuttle, so the CPU only
// moves whole formations.
//
// MESH CONVENTIONS (BetaMeshes builds to these; keep them when reworking a mesh):
//   COLOR.rgb  the base colour (sRGB). The new look (beta_look 1) regrades it per kind (skin_kind):
//              a colour's luminance picks its shade on the kind's palette, part of its own hue is
//              kept; very dark colours (linear luminance < ~0.03: gums, seams, gore, hooves,
//              spikes) are left as they are. So paint by VALUE: light = exposed flesh, mid =
//              shaded / folds, near-black = gaps, mouths, wounds.
//   COLOR.a    1 flesh; 0.5 living armour (the Destroyer's crest plates: chitin); 0.2 a corpse's
//              bone and torn tissue (BetaMeshes.CORPSE_WOUND_A).
//   UV.x       the rig part (per kind, see the rigs below; 0 the body).
//   UV.y       the surface (BetaMeshes.SURF_*): 0 chitin, 1 skin, 2 ridged shell, 3 cracked
//              plates / rock, 4 plain (eyes: no detail), and for the human features (the new look
//              shades them as human anatomy; the old look draws them plain):
//                5 TOOTH  yellowed ivory enamel, wet highlight, each tooth its own shade
//                6 GUM    pale wet pink
//                7 LIP    human flesh tone, wet, a little translucent
//                8 HUMAN  the kind's own skin with human pores and creases, strongly
//              (Untagged meshes: teeth are found as plain near-white, lips as skin of _T_LIP's
//              colour, the mouth's inside as skin of a dark gum red.)
//   leg_height / the rig pivots: legs and joints as before (leg_w).
//
// INSTANCE DATA (Swarm writes it; the CPU never touches a vertex). INSTANCE_CUSTOM per state:
//   dead (x > 0.5, every kind):  x 1 + pose, y the corpse's seed (< 0: never mirrored), z 1 + beta_t
//                                when it fell (0 settled). (E, the new look) On the live mesh for
//                                DEATH_T s first: dying() thrashes, collapses and curls it up, then
//                                Swarm swaps in the prebuilt corpse.
//   alive, every kind:           y a leap's height above the ground (0 on it), w its seed (Swarm c.ph)
//                                (its phase / size / skin seed: hash1(w)).
//   alive, on the ground (Tank, Grappler, Soldier, Laser): y < -0.5 a hit reaction's code (Swarm._react,
//                                react_get); the lift is max(y, 0).
//   alive Tank-class (rig 1):    x 0, or an anim_x code (level 4: standing, the idle: Swarm._anim_step,
//                                _mass_pose); z: 0 walking, >= 1 the pounce wind-up (1 + beta_t at its start),
//                                <= -1 in the air (-1 - reach, Swarm._air_pose).
//                                (The v2 mesh plays these from its VAT: TV_RUN / TV_IDLE / TV_CROUCH / TV_AIR,
//                                see the Tank-class v2 block; walk and land are baked, unused yet.)
//   alive Grappler (rig 2):      x 0.1 x the claws shot off, or -1 - knock code - 0.1 x claws when
//                                knocked over (z then 1 + beta_t); z its turn signal (+-1), + 4 braced,
//                                + 8 more pinning a downed machine (E: Swarm.G_PIN_Z).
//   alive Destroyer (bound):     x -(1 + accel + 128 turn + 8192 hit) packed (Swarm._d_gait; hit > 255: the 120 mm's stagger); z -1
//                                standing, 0 drifting with its formation, else speed * 8 + phase;
//                                <= -2 its charge wind-up (E: -2 - beta_t at its start).
//   alive Soldier (rig 0):       (E) x an anim_x code (BetaMeshes.anim_x: reaching 0 / 1; the v2's VAT
//                                also 2 climbing a downed machine, 3 searching), z 1 + beta_t at its
//                                last bite (host), else 0.
//   alive Laser (rig 0):         (the v2, Swarm._laser_write) z -(walking speed) or 0 standing; x 0, or
//                                its irradiation: -(1 + beta_t at its start), -(2000 + beta_t) letting go
//                                (the Laser-class v2 block). Keep x <= 0.5.
// Animation states for new behaviours (a reach, a slam's tell, a death thrash...) should go in the
// FREE channels as "1 + beta_t when it started" (as the pounce wind-up does: the shader works out
// the phase from beta_t, the CPU writes it once) or as negative packed codes in x; and per kind in its
// own rig function (tank_rig, grappler_rig, the bound block, the rig 0 block), each gated by lk
// (step(0.5, beta_look)) where it is part of the new look. The new look's motion so far: the
// lurching clock (lurch_t), snaps (snap_n), size jitter (size_j), and per kind breathing/idle terms
// marked "(the new look)"; the Destroyer's heavier charge (gp, in the bound block).
// The new look (global beta_look, 1; 0 the old look: --beta-look=old) adds per kind: the
// palette, mottling, veins, creases, a wet specular (from the global beta_sun), back-lit
// translucency on thin parts, mud up the legs, blood round the mouth (mouth_at) and claws,
// per-instance colour and size jitter, and an irregular, twitching, breathing motion.

#include "res://shaders/height.gdshaderinc"
#include "res://shaders/material_detail.gdshaderinc"

// ---- VAT: vertex animation textures (generic, any kind; scripts/vat.gd, docs/art/beta/vat_pipeline.md) ----
// A skeletal model animated in Blender with every frame of every cycle baked (tools/blender/vatlib.py ->
// tools/vat_import.gd). Its mesh's UV2 = (the vertex's VAT column, 1); meshes without UV2 read
// (0, 0) and are never VAT-driven (the far boxes, the procedural fallbacks). Vat.apply(material)
// sets: vat_on, the two textures, vat_w / vat_rpf (vertex i of frame f is texel
// (i % vat_w, f * vat_rpf + i / vat_w)) and vat_cyc[c] = (first frame, frames, loop 1/0, 0) per
// cycle in the pack's order. A kind's own branch decides which cycles play and how they blend:
// start from vec3 p = vec3(0), n = vec3(0) and vat_add() each weighted cycle (weights summing to 1),
// then normalize(n). Keep kind-specific logic in the kind's branch, not here.
uniform float vat_on = 0.0;
uniform sampler2D vat_pos : filter_nearest, repeat_disable;  // RGBAH: positions (mesh metres)
uniform sampler2D vat_nrm : filter_nearest, repeat_disable;  // RGBA8: normals * 0.5 + 0.5
uniform int vat_w = 1;
uniform int vat_rpf = 1;
uniform vec4 vat_cyc[20];  // (Vat.MAX_CYCLES: the Tank-class's 17 with its clingers' holds and its feed)

bool vat_vertex(vec2 uv2) {
	return vat_on > 0.5 && uv2.y > 0.5;
}

ivec2 vat_texel(int vi, int f) {
	return ivec2(vi % vat_w, f * vat_rpf + vi / vat_w);
}

// Cycle `cyc` at phase u (a loop wraps 0..1 round its frames; a one-shot clamps 0..1 first to
// last frame), linearly between frames, weight w added into p and n.
void vat_add(int cyc, float u, int vi, float w, inout vec3 p, inout vec3 n) {
	vec4 c = vat_cyc[cyc];
	int fr = max(int(c.y + 0.5), 1);
	float x;
	int f0;
	int f1;
	if (c.z > 0.5) {
		x = fract(u) * c.y;
		f0 = min(int(x), fr - 1);
		f1 = (f0 + 1) % fr;
	} else {
		x = clamp(u, 0.0, 1.0) * (c.y - 1.0);
		f0 = min(int(x), fr - 1);
		f1 = min(f0 + 1, fr - 1);
	}
	float k = x - float(f0);
	int s = int(c.x + 0.5);
	vec3 p0 = texelFetch(vat_pos, vat_texel(vi, s + f0), 0).xyz;
	vec3 p1 = texelFetch(vat_pos, vat_texel(vi, s + f1), 0).xyz;
	vec3 n0 = texelFetch(vat_nrm, vat_texel(vi, s + f0), 0).xyz;
	vec3 n1 = texelFetch(vat_nrm, vat_texel(vi, s + f1), 0).xyz;
	p += w * mix(p0, p1, k);
	n += w * (mix(n0, n1, k) * 2.0 - 1.0);
}
// ---- end of the generic VAT block ----

// ---- The Tank-class v2 (tools/blender/tank_v2*.py; BetaMeshes.tank_setup sets these) ----
// Its mesh (assets/beta/vat/tank_mesh.res) is the VAT pack's: UV2 = (VAT column, 1), CUSTOM0 = (the
// texture's u, v, the shader rig's weight, 1 where the vertex colour is the colour: gore, bone),
// UV / COLOR as the MESH CONVENTIONS above. Its look is a baked texture (tank_tex: the flayed muscle,
// sRGB albedo, a = wetness), not the palette. Its motion: the baked cycles (vat_cyc, in this order:
// TV_*), picked per instance below (tank_vat); or, with the VAT off (--tank-vat=off) and for the
// puppets the caller places (cling, munch 0: BreachScene, HatchCam), the procedural rig (tank_rig /
// tank_munch) on the same mesh, its pivots refitted (tank_hip... set for v2) and its joints
// weighted by CUSTOM0.z (rw: 0 a limb's root .. 1 its tip; the jaw's blend into the face).
// New Tank animations: add a cycle in tank_v2_anim.py's CYCLES (its TV_ index here), bake, and pick
// it in tank_vat's callers from the instance's state.
uniform float tank_v2 = 0.0;
uniform sampler2D tank_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float tank_speed = 14.0;        // m/s (Swarm KINDS): the run cycle plays at speed / stride
uniform float tank_run_stride = 2.98;  // m a run cycle (the pack's cycles.json)
// (the walk, Swarm TL_WALK (the Developer 2026-12-05 #1: "beta here walking sideways very fast animation but not actually
// moving barely at all" - a creeping one, or a mass drifting at a few km/h, played the 80 km/h run): the walk cycle at
// tank_walk_speed, its stride the pack's; anything between a stand and Swarm.TANK_GAIT_RUN_V walks)
uniform float tank_walk_speed = 3.0;  // m/s
uniform float tank_walk_stride = 1.6;  // m a walk cycle (the pack's cycles.json)
uniform vec2 tank_stalk = vec2(1.8, -0.375);  // (y, z) the sensor stalk's root: the bulb nods about it
const int TV_IDLE = 0;
const int TV_WALK = 1;
const int TV_RUN = 2;
const int TV_CROUCH = 3;
const int TV_AIR = 4;
const int TV_LAND = 5;
const int TV_CLING = 6;
const int TV_DEATH = 7;
// The clingers' holds by where they are (tools/blender/tank_v2_anim.py, on cling's clock): cling_pose
// 1 flat (a chest or back plate), 2 limb (round an arm), 3 leg (round a thigh or shin), 4 head
// (astride it, raking the visor), 5 edge (on a wall, hooked over its top); 0 the plain cling.
const int TV_CLING_FLAT = 8;
uniform int cling_pose = 0;
// (2026-10-17) Its other deaths (the Developer: "tank class still falls over to one side when dying"): each
// ends in the pose its corpse mesh lies in (tools/blender/tank_v2_extra.py CORPSES "death"); the dying
// plays the one for its corpse (Swarm._corpse: pose = the corpse variant - 1): dead1 TV_DEATH (over on its
// side), dead2 forward onto its face, dead3 over onto its back, dead4 and the sword's dead5 crumpled flat.
const int TV_DEATH_FWD = 13;
const int TV_DEATH_BACK = 14;
const int TV_DEATH_CRUMPLE = 15;
// THE FEEDING (anim level 5: BetaFeed, scripts/beta_feed.gd): a person grabbed, lifted and fed in over three chomps (one-shot)
const int TV_FEED = 16;
// (2026-11-16, the Developer: "do some more death styles for tank class") three without the thrash, each its corpse's:
// dead6 spun round onto its side, dead7 sits back on its haunches and slumps forward, dead8 dies on a last reaching lunge
const int TV_DEATH_SPIN = 17;
const int TV_DEATH_SIT = 18;
const int TV_DEATH_REACH = 19;
uniform float tank_feed_len = 4.0;  // s (cycles.json feed len)

int tank_death_cyc(float pose) {
	int tp = int(pose + 0.5);
	if (tp >= 5) {
		return tp == 5 ? TV_DEATH_SPIN : (tp == 6 ? TV_DEATH_SIT : TV_DEATH_REACH);
	}
	return tp == 1 ? TV_DEATH_FWD : (tp == 2 ? TV_DEATH_BACK : (tp >= 3 ? TV_DEATH_CRUMPLE : TV_DEATH));
}

// Cycle a at phase ua blended into cycle b at ub by k (0: all a), mirrored left for right (mir).
void tank_vat(int vi, int a, float ua, int b, float ub, float k, float mir, inout vec3 v, inout vec3 n) {
	vec3 p = vec3(0.0);
	vec3 nn = vec3(0.0);
	if (k < 0.999) {
		vat_add(a, ua, vi, 1.0 - k, p, nn);
	}
	if (k > 0.001) {
		vat_add(b, ub, vi, k, p, nn);
	}
	v = p;
	n = normalize(nn);
	if (mir > 0.5) {
		v.x = -v.x;
		n.x = -n.x;
	}
}
// ---- end of the Tank-class v2 block ----

// ---- The Laser-class v2 (tools/blender/laser_v2*.py; BetaMeshes.laser_setup sets these) ----
// Its mesh (assets/beta/vat/laser_mesh.res): UV2 = (VAT column, 1), CUSTOM0 = (texture u, v, 0, 1 where
// the vertex colour is the colour); its look the baked texture (tank_tex: pale mint, red veins, the
// irises; a = wetness), its eyes surface 4 (glassy). Its motion (alive, INSTANCE_CUSTOM, Swarm._laser_write):
// z -(walking speed) riding a moving formation, 0 standing (the idle); x the irradiation: -(1 + beta_t at
// its start) firing (LV_FIRE: braced, rearing back, the eyes fixed up, bulging, lids wide; its last
// frame held, trembling, the eyes flaring over LV_FLARE_T: lglow), -(2000 + beta_t when it let go)
// easing back over LV_EASE s. Dying (the new look): the death cycle over DEATH_T, then Swarm's corpse
// mesh (laser_deadN). --laser-vat=off: no VAT, the plain rig-0 leg swing (leg_height) on the same mesh.
uniform float laser_v2 = 0.0;
uniform float laser_stride = 1.1;  // m a walk cycle (cycles.json)
const int LV_IDLE = 0;
const int LV_WALK = 1;
const int LV_FIRE = 2;
const int LV_DEATH = 3;
const float LV_IDLE_HZ = 1.0 / 3.0;  // (72 frames at 24 fps)
const float LV_FIRE_T = 1.5;        // the brace (its one-shot), then held
const float LV_FLARE_T = 2.5;       // the eyes' flare builds this long (LaserNet.FIRE_LEAD)
const float LV_EASE = 0.6;
const float LV_WALK_MAX = 2.2;      // walk cycles a second at most (a fast formation: the feet slide a little)

// The firing state from INSTANCE_CUSTOM.x: k its weight (0..1), ft its time in, glow the eyes' flare.
void laser_fire(float x, float bt, out float k, out float ft, out float glow) {
	k = 0.0;
	ft = 0.0;
	glow = 0.0;
	if (x < -1500.0) {
		float since = mod(bt - (-x - 2000.0) + 1024.0, 1024.0);
		k = 1.0 - smoothstep(0.0, LV_EASE, since);
		ft = LV_FIRE_T;
		glow = k * 0.8;
	} else if (x < -0.5) {
		ft = mod(bt - (-x - 1.0) + 1024.0, 1024.0);
		k = smoothstep(0.0, 0.25, ft);
		// (the tell, scripts/laser_tell.gd: the eyes light in three clear steps over the charge, each
		// coming on in a snap, the same thirds as its ground ring and glint; not a slow wash)
		float s = clamp(ft / LV_FLARE_T, 0.0, 1.0);
		float sn = min(floor(s * 3.0) + 1.0, 3.0);
		glow = (sn - 1.0 + smoothstep(0.0, 0.12, s * 3.0 - (sn - 1.0))) / 3.0 * (0.92 + 0.08 * sin(bt * 37.0));
	}
}
// ---- end of the Laser-class v2 block ----

// ---- The Soldier-class v2 (tools/blender/soldier_v2*.py; BetaMeshes.soldier_setup sets these) ----
// Its mesh (assets/beta/vat/soldier_mesh.res): UV2 = (VAT column, 1), CUSTOM0 = (texture u, v, 0, 1 where
// the vertex colour is the colour: teeth, the mouth's inside, the eyes); its look the baked texture
// (tank_tex: pale cream-pink, red-pink creases, lavender veins, pores, the ribbed neck and the slit; a =
// wetness). Its motion (alive, rig 0, INSTANCE_CUSTOM as the Soldier-class's: x the anim_x code of
// Swarm._anim_step, z 1 + beta_t at its last bite): level 0 on the move (SV_RUN, the scuttle, at its
// speed; some of them SV_WALK, the shamble), 1 reaching for a machine and biting (SV_STRIKE, timed from
// its bites as the old rig's: W_STRIKE_T), 2 climbing a downed machine (SV_CLIMB), 3 standing about,
// crouched and searching (SV_SEARCH); the change eased over ANIM_EASE. It never leaps (y: a lift, if
// any, just raises it). Dying (the new look): the death cycle over DEATH_T, then Swarm's corpse mesh
// (soldier_deadN). Puppets (w_puppet: BreachScene.make_beta, the cockpit close-ups): SV_GAPE at w_gape.
// --soldier-vat=off: no VAT, the plain rig-0 gait and reach on the same mesh.
uniform float soldier_v2 = 0.0;
uniform float soldier_speed = 13.0;       // m/s (Swarm KINDS x the mission's pace, set_speed_k)
uniform float soldier_walk_stride = 1.2;  // m a cycle (cycles.json)
uniform float soldier_run_stride = 3.0;
uniform float w_puppet = 0.0;
uniform float w_gape = 0.5;
const int SV_WALK = 1;
const int SV_RUN = 2;
const int SV_SEARCH = 3;
const int SV_STRIKE = 4;
const int SV_CLIMB = 5;
const int SV_DEATH = 6;
const int SV_GAPE = 7;
const int SV_FEED = 8;  // (level 5, THE FEEDING: BetaFeed; one-shot over soldier_feed_len from the level's change)
uniform float soldier_feed_len = 4.0;
const float SV_SEARCH_HZ = 1.0 / 3.0;
const float SV_CLIMB_HZ = 1.0 / 1.5;
// (The run plays at soldier_speed / soldier_run_stride cycles a second: its feet keep pace with the
// ground. It was capped at 2.6 a second, 7.8 m/s of stride under a 17 m/s body: the feet slid.)
const float SV_WALK_HZ = 1.4;

// One anim level's cycle (weight w) into p, n: 0 moving (run, or walk for the shamblers: kw), 1 the
// strike at ustr, 2 the climb, 3 the search.
void soldier_level(int lv, float w, int vi, float ur, float uw, float kw, float ustr, float uc, float us, float uf, inout vec3 p, inout vec3 n) {
	if (w < 0.001) {
		return;
	}
	if (lv == 5) {
		vat_add(SV_FEED, uf, vi, w, p, n);
	} else if (lv == 1) {
		vat_add(SV_STRIKE, ustr, vi, w, p, n);
	} else if (lv == 2) {
		vat_add(SV_CLIMB, uc, vi, w, p, n);
	} else if (lv == 3) {
		vat_add(SV_SEARCH, us, vi, w, p, n);
	} else if (lv == 4) {
		vat_add(0, us, vi, w, p, n);  // (the idle: the review tools' standing pose)
	} else if (kw > 0.5) {
		vat_add(SV_WALK, uw, vi, w, p, n);
	} else {
		vat_add(SV_RUN, ur, vi, w, p, n);
	}
}
// ---- end of the Soldier-class v2 block ----

global uniform float beta_look; // 1 the new look (skin + motion), 0 the old (--beta-look=old)
global uniform vec4 beta_sun;   // the direction to the sun (world), w its strength (Weather.apply)
global uniform vec4 clarity;    // BETA CLARITY (scripts/clarity.gd): x 1 on, z the living's albedo (darker silhouettes)
// Which kind's skin (the new look): 1 Tank-class, 2 Soldier-class, 3 Grappler-class, 4 the
// Destroyer, 5 Laser-class (Swarm.SHADER_EXTRA; 1 also for the clingers' own materials).
uniform int skin_kind = 1;
// The mouth in the mesh's own metres (rest pose) and how far round it the blood runs (w 0: none).
uniform vec4 mouth_at = vec4(0.0, 1.225, -0.9, 1.0);

uniform float scuttle_speed = 9.0;
uniform float leg_height = 0.9; // vertices below this are legs
uniform float stride_len = 0.7;
uniform float leg_wave = 0.0; // gait phase per metre along the body: legs in a row ripple front to back
// Corpses (INSTANCE_CUSTOM.x = 1 + pose, y its seed in 0..1, z = 1 + beta_t when it fell, 0 once
// settled; Swarm._corpse): how each kind lies (corpse_kind: 0 Tank / Soldier-class, 1 Grappler,
// 2 Destroyer, 3 Laser-class, 4 a prebuilt corpse mesh: Swarm.CORPSE_MESHES), sized by body_h (KINDS h). All of it worked out here from those
// numbers, written once at death: nothing per corpse per frame on the CPU.
uniform int corpse_kind = 0;
uniform float body_h = 3.0;
const float FALL_T = 0.75; // the topple into the pose (s)
// The Destroyer's bounding gallop (bound = 1): forelegs (UV.x 1) and hind legs (UV.x 2) each
// swing as a pair about their shoulder / hip (y, z), alternating; the body pitches and heaves.
// INSTANCE_CUSTOM.z (alive): -1 standing still; 0 carried along in its formation (drift_speed);
// else q * 8 + phase offset, q its ground speed in whole m/s (Swarm._d_gait), so the stride
// stays continuous when the speed changes. INSTANCE_CUSTOM.x (alive, < 0): its acceleration,
// turn rate and a hit's time, packed (Swarm._d_gait): the lean off the mark, the skid, the bank,
// the flinch. Through the walk and trot (diagonal pairs) the gait blends into the bound.
uniform float bound = 0.0;
uniform float top_speed = 56.0;
uniform float drift_speed = 10.0;
uniform vec2 fore_pivot = vec2(9.2, -6.8);
uniform vec2 hind_pivot = vec2(9.6, 6.0);
uniform vec2 body_pivot = vec2(8.0, 0.0);
// The Destroyer's VAT cycles (Swarm: Vat.cycle of the pack "destroyer"; tools/blender/destroyer_v2.py):
// d_vat_cyc (idle, walk, trot, gallop), d_vat_cyc2 (windup, skid, death, -); d_vat_t: the windup's
// and the death's lengths, the idle and skid loops' periods (s). With vat_on its near mesh (UV2)
// is played from the VAT: the stride clock (z) picks the phase of walk / trot / gallop, blended by
// speed; standing, the idle; braking hard, the skid; INSTANCE_CUSTOM.y = -(1 + beta_t at its
// start): the charge's wind-up (Swarm._d_winding), the launch blending out of it over the next
// 0.3 s. The death is played on its corpse (corpse_kind 4, below). Without the VAT (vat_on 0, the
// far mesh, --destroyer-vat=off) the procedural bound below.
uniform vec4 d_vat_cyc = vec4(0.0, 1.0, 2.0, 3.0);
uniform vec4 d_vat_cyc2 = vec4(4.0, 5.0, 6.0, 0.0);
uniform vec4 d_vat_t = vec4(0.8, 2.5, 4.0, 0.5);
// Rigged kinds (the near mesh tags its parts in UV.x, BetaMeshes): 1 the Tank-class, 2 the
// Grappler-class. 0: the plain leg swing above (the far boxes, the Soldier and Laser-class).
uniform int rig = 0;
// Tank-class (sizes in the mesh's own metres, BetaMeshes.TANK_SCALE applied): legs (UV.x 10 + k)
// hinge at (+-hip.x, hip.y); the sensor bulb on its stalk (UV.x 1); the jaw (UV.x 2) swings open
// about tank_jaw (y, z); the arms (UV.x 4) swing about their shoulders (+-x, y, z), their fingers
// (UV.x 5) close about the knuckle line tank_knuckle (y, z). (BetaMeshes.TANK_SHOULDER / _JAW /
// _KNUCKLE x TANK_SCALE.)
uniform vec2 tank_hip = vec2(1.25, 1.625);
uniform float tank_reach = 2.2; // hip to foot, across
uniform vec3 tank_shoulder = vec3(1.125, 2.0, -0.5);
uniform vec2 tank_jaw = vec2(1.225, -0.4375);
uniform vec2 tank_knuckle = vec2(0.375, -3.04);
// A Tank-class clinging to a TSF (MechModel, FpArms, Allies: BetaMeshes.cling_material): not on
// the ground, legs clutching, hands gripping, the jaw biting hard and fast.
// OWN GROUND (the Hive's tunnels, scripts/tunnel_swarm.gd): 1 stands each instance where its transform puts it, turned
// however its transform turns it (on a bore's wall or ceiling), never on the terrain's height: the tunnels' floors are
// stacked levels no heightmap holds. 0 (every material the surface swarm makes): the terrain, exactly as ever.
uniform float own_ground = 0.0;
uniform float cling = 0.0;
uniform float tooth_glow = 0.0;  // > 0: the ivory teeth glow this much (HatchCam's close-up: they read from inches away)
// Clinging, munch > 0: braced on the hull, hands clamped, eating it (tank_munch): a lunge with the
// jaw gaping, the bite, the head wrenched back tearing a piece off (and worried side to side),
// then chewing it. Each one on its own cycle: cling_ph (0..1, one per clinger: MechModel, FpArms
// set it; a MultiMesh adds INSTANCE_ID) picks the phase and the rate, clocked by beta_t, so the
// CPU (BetaMeshes.chew_s) knows when each tears and flings the scraps. munch 0: a puppet the
// caller places (BreachScene, HatchCam): gripping and biting in place. jaw_set >= 0: the jaw
// held that far open (the caller's bites).
uniform float munch = 1.0;
// Clinging mode, limp > 0: a Tank-class killed in the air, tumbling down (Swarm._tumble): dark
// like a corpse, legs curled in, the jaw slack; nothing moves.
uniform float limp = 0.0;
uniform float cling_ph = 0.0;
uniform float jaw_set = -1.0;
// A placed puppet (munch 0, HatchCam's Tank-class in the torn cockpit): the arm on this side (+-1,
// the rest pose's x) folded away into its shoulder: the caller draws that one reaching in itself.
// 2: both (BreachScene's drag-out: its own two arms hold the pilot to the mouth, BreachScene.pose_hands).
uniform float arm_hide = 0.0;
// The pounce wind-up: INSTANCE_CUSTOM.z = 1 + beta_t when it started (Swarm._wind_up): the body
// drops, the legs splay and the knees rise, then it trembles until it leaps (z back to 0).
global uniform float beta_t;
// A breach's drag-out (BreachScene): the living within 1.7 w of (x, y, z) (render space) are drawn
// held back into the ring between w and 1.7 w of it, so the one at the hatch, the pilot and its
// mouth stay in the clear. Drawn only (every machine works it out from its own drag-out): where
// they really are doesn't change. w 0: off.
global uniform vec4 breach_clear;
const float CLEAR_OUT = 1.7;
const float BETA_WRAP = 1024.0; // (Swarm.BT_WRAP)
uniform float crouch_drop = 0.8;
// Grappler-class (UV.x: 1 the upper body, 2 an arm, 3 its rock club and scythe, 4 the abdomen, 5
// the ovipositor, 10 + k a leg; sizes in the mesh's metres, BetaMeshes.GRAPPLER_SCALE applied:
// BetaMeshes.G_SHOULDER, G_WRIST, G_HIP_*, G_ABD_Z x 1.3): the clubs held up in a guard and
// weaving, the upper body rocking with the stride, a club flexing up at the wrist now and then;
// the abdomen swaying behind, its tip lagging, the ovipositor twitching and swelling.
// INSTANCE_CUSTOM.z: its pivot (signed turn rate: the clubs swing round onto the prey ahead of
// the body, the body leans into the turn, the legs stamp round); + 4 braced: planted against its
// prey, no walk cycle, hunkered down with the clubs up.
uniform vec3 g_shoulder = vec3(4.81, 8.58, -0.78);
uniform vec2 g_waist = vec2(5.98, 0.78); // y, z
uniform vec2 g_wrist = vec2(7.02, -3.9); // y, z
uniform vec2 g_hip = vec2(4.16, 5.98);
uniform vec2 g_abd = vec2(3.38, 18.0); // z where the abdomen leaves the body, its length to the tip
uniform float arm_raise = 0.0; // an attack's standalone mesh (Swarm._do_swing): both clubs up (+), down through (-)
// The lateral swipe (the same standalone mesh): the club on sweep_side (+1 its right, -1 its left)
// cocked back out (arm_sweep -) and swept across its front (+), lowered from the guard by
// sweep_drop; the upper body wound round with it (body_twist, rad, + to its left).
uniform float arm_sweep = 0.0;
uniform float sweep_side = 1.0;
uniform float sweep_drop = 0.0;
uniform float body_twist = 0.0;
uniform float abd_pitch = 0.0; // an attack's standalone mesh: the abdomen held level while the body rears and slams
uniform float gait_on = 1.0;
// Claws shot off (Swarm GRAPPLER CLAWS: bit 1 its left, 2 its right): in INSTANCE_CUSTOM.x (0.1 x
// the bits; knocked over: -1 - code - 0.1 x the bits), or this for an attack's standalone mesh.
uniform float claw_lost = 0.0;
// (E, the new look) The slam's wind-up tell on an attack's standalone mesh (Swarm._do_swing, 0..1):
// the claws spread wide and raised high, the clubs cocked back at the wrist, the upper body arched
// back and rocking, straining. Visual only: the blow's timing is SLAM_WINDUP's as before.
uniform float slam_tell = 0.0;
// (E) The same mesh after a slam onto a downed machine (Swarm._do_swing, 0..1): the clubs left
// hooked into it and dragging it back as it hauls them out (grappler_rig's pin).
uniform float swing_pin = 0.0;
// ---- The Grappler-class v2 (tools/blender/grappler_v2.py; BetaMeshes.grappler_setup sets these) ----
// Its mesh (assets/beta/vat/grappler_mesh.res): UV.x 0 the lower body, 1 the upper body and face, 2
// an arm, 3 its rock club, 4 the stalk rising from the rear and its bulb, 5 the ovipositor under
// the middle, 10 / 11 the front / rear leg each side. g_v2: the rig's v2 pivots (g_shoulder... set
// for it; the stalk sways about g_stalk: its root's y, z and its length; the ovipositor about
// g_ovi: y, z). With g_vat its motion is the baked cycles (grappler_vat): g_vat_cyc (idle, walk,
// charge, pin), g_vat_cyc2 (swipe_r, swipe_l, slam, death), g_vat_t the loops' periods (s); per
// instance from INSTANCE_CUSTOM.z (the turn signal, + 4 braced, + 8 pinning, + 16 hunting: the
// charge, Swarm.G_RUN_Z); an attack's standalone mesh plays g_swing (x its cycle, -1: not one; y
// its phase 0..1; z the pin cycle's weight over it: the clubs hooked into a downed machine). A
// claw shot off: that arm drawn in to a stump on its shoulder vertex (g_anchor: -x, +x), as baked.
// --grappler-vat=off: grappler_rig on the same mesh.
// g_tex (the v3, 2026-10-15: the Developer's Meshy model cut down, tools/blender/grappler_v3.py): its
// baked texture (tank_tex, CUSTOM0 uv as the Tank-class v2's) is the colour, final: no flesh palette,
// no painted teeth / gums / lips over its own (its built grin: the vertex colour, CUSTOM0.w).
uniform float beta_plain = 0.0;  // (--beta-plain, the Developer 2026-11-14: "make sure the variant is a plain one" - every individual as its texture: no wear (vq), mud, blood, blotches, own shade or size)
#ifdef CLASS_TINT
uniform vec4 class_tint : source_color = vec4(1.0);  // a mod's BETA class's own colour (Swarm._cls_shader defines CLASS_TINT; the game's own BETA never do)
#endif
uniform float kind_k = 1.0;  // (each kind drawn at its size against its model: Swarm.SIZE_K; size_j has it, the corpses and the clingers below too)
uniform float g_v2 = 0.0;
uniform float g_tex = 0.0;
// d_tex (the Destroyer v3, 2026-10-17: the Developer's Meshy model cut down, tools/blender/destroyer_v3.py):
// its baked texture (tank_tex, CUSTOM0 uv) is the colour, final, as g_tex: no palette, no painted spots.
uniform float d_tex = 0.0;
uniform vec2 tex_fade = vec2(70.0, 100.0);  // (m: a textured kind's texture fades to its vertex colours over this - the Grappler v3's LODs keep their UVs whole, so far further out: no pop up close)
uniform vec2 g_look_k = vec2(1.0, 1.0);  // (the head's own looking about, g_look: x its nodding, y its turning - the v3: no nod, half the turn)
uniform vec3 g_stalk = vec3(8.7, 4.5, 8.3);
uniform vec2 g_ovi = vec2(4.9, -0.7);
uniform float g_vat = 0.0;
uniform vec4 g_vat_cyc = vec4(0.0, 1.0, 2.0, 3.0);
uniform vec4 g_vat_cyc2 = vec4(4.0, 5.0, 6.0, 7.0);
uniform vec4 g_vat_t = vec4(3.2, 1.1, 0.78, 3.0);
// (2026-10-17) the claw shield (Swarm's guard: its hit reactions' g 1-2 planted, 4 advancing behind it;
// 3 / 5 dropping it): g_vat_cyc3 = (guard, guard_walk, dash, -), their lengths g_vat_t2 (s)
uniform vec4 g_vat_cyc3 = vec4(-1.0);
uniform vec4 g_vat_t2 = vec4(1.6, 1.1, 0.5, 1.0);
uniform vec2 g_anchor = vec2(0.0);
uniform vec4 g_swing = vec4(-1.0, 0.0, 0.0, 0.0);
uniform float g_lift = 0.0;  // m: an attack's leap off the ground (Swarm G_DASH_JUMP / HSWIPE_JUMP; the terrain stand below would undo the mesh's own height)
uniform float g_spread = 0.0;  // m: a herd that falls (BetaDrop): each of them up to this much higher than g_lift by its own id, none under the ground
// (2026-11-16) the v5's deaths by corpse variant (BetaMeshes.G_DEATHS, Swarm._corpse: INSTANCE_CUSTOM.x = 1 + the variant):
// variants 0, 1, 3, 4; 2 is d_vat_cyc2.z (v3's own). -1: every one v3's.
uniform vec4 g_dcyc = vec4(-1.0);
int g_death_cyc(float x) {
	int v = int(x - 0.5);
	if (g_dcyc.x < -0.5 || v == 2) {
		return int(d_vat_cyc2.z);
	}
	return int(v <= 0 ? g_dcyc.x : (v == 1 ? g_dcyc.y : (v == 3 ? g_dcyc.z : g_dcyc.w)));
}
// (E) The Soldier-class's ("warrior") rig (its mesh tags UV.x: 1 the neck and head, 2 an upper
// arm, 3 a forearm and hand; the pivots from BetaMeshes.soldier_rig(), Swarm sets them): the neck's
// base (y, z), a shoulder and an elbow (x mirrored). Reaching for its prey: INSTANCE_CUSTOM.x an
// anim_x code (0 / 1, Swarm._anim_step), z 1 + beta_t at its last bite (host; 0: its strikes timed
// from when it began reaching). Every W_STRIKE_T s (its bite's cooldown) the head rears back,
// coiled, and strikes. (Defaults: the lore body's, BetaMeshes.SOLDIER_*.)
uniform vec2 w_neck = vec2(1.8, -0.05);
uniform vec3 w_shoulder = vec3(0.42, 1.7, -0.05);
uniform vec3 w_elbow = vec3(0.85, 1.2, -0.15);
const float W_STRIKE_T = 1.2;
// (E) The new look's deaths: the live mesh thrashes, collapses and curls up for DEATH_T s from its
// fall (INSTANCE_CUSTOM.z, as the corpse's fall), then Swarm swaps in its prebuilt corpse
// (Swarm._settle_falls: c["mvd"]).
const float DEATH_T = 1.0;
// (E) anim_x codes (BetaMeshes.anim_x): eased over ANIM_EASE s.
const float ANIM_EASE = 0.5;
// (E) The Destroyer's charge wind-up (INSTANCE_CUSTOM.z = -2 - beta_t at its start, Swarm.D_WIND_T).
const float D_WIND_T = 0.7;

// The Grappler v2's cycles: up to three (cycle, phase, weight), summed into p and n.
void g_eval(int vi, ivec3 cy, vec3 cu, vec3 cw, inout vec3 p, inout vec3 n) {
	if (cw.x > 0.002) {
		vat_add(cy.x, cu.x, vi, cw.x, p, n);
	}
	if (cw.y > 0.002) {
		vat_add(cy.y, cu.y, vi, cw.y, p, n);
	}
	if (cw.z > 0.002) {
		vat_add(cy.z, cu.z, vi, cw.z, p, n);
	}
}

// The v2 from its VAT, a claw shot off (lost: the bits, 1 its -x, 2 its +x): that arm drawn in
// onto its shoulder vertex as it moves (the arm a short stump, the club gone).
void g_vat_pose(int vi, ivec3 cy, vec3 cu, vec3 cw, float part, float rest_x, float lost, out vec3 v, out vec3 n) {
	vec3 p = vec3(0.0);
	vec3 nn = vec3(0.0);
	g_eval(vi, cy, cu, cw, p, nn);
	if (lost > 0.5 && part > 1.5 && part < 3.5) {
		float side = rest_x < 0.0 ? -1.0 : 1.0;
		if (mod(floor(lost / (side > 0.0 ? 2.0 : 1.0) + 0.01), 2.0) > 0.5) {
			vec3 ap = vec3(0.0);
			vec3 an = vec3(0.0);
			g_eval(int((side > 0.0 ? g_anchor.y : g_anchor.x) + 0.5), cy, cu, cw, ap, an);
			p = ap + (p - ap) * (part < 2.5 ? 0.3 : 0.03);
		}
	}
	v = p;
	n = normalize(nn);
}

// A claw shot off: that arm's scythe and club drawn in to a stump at the shoulder.
void claw_stump(inout vec3 v, float part, float lost) {
	if (lost < 0.5 || part < 1.5 || part > 3.5) {
		return;
	}
	float side = v.x < 0.0 ? -1.0 : 1.0;
	if (mod(floor(lost / (side > 0.0 ? 2.0 : 1.0) + 0.01), 2.0) < 0.5) {
		return;
	}
	vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
	v = sh + (v - sh) * (part < 2.5 ? 0.3 : 0.03);  // (the upper arm a short stump, the club gone)
}

// ---- Per-creature level of detail (Swarm._new_chunk, MeshLod.with_far) ----
// A chunk's mesh carries the far stand-in (the crude boxes) in its own vertex buffer, marked
// UV2.y = -1, as part of its last LOD. The chunk's low node draws that LOD with lod_band = (the
// edge, the cross-fade's width) and each creature keeps the geometry of its own distance across
// the ground: the lowest LOD nearer than the edge, the far stand-in past it; inside the fade both,
// on complementary pixels (a screen-door dither), so a creature dissolves from one into the other
// and nothing pops. The other geometry collapses to a point (no triangles). Every other draw has
// lod_band 0: the boxes' vertices never show, everything else as it was.
instance uniform vec2 lod_band = vec2(0.0);
// A creature drawn on its own node, not the herd's MultiMesh (a Grappler's swing, a thrown Tank, the clingers on a
// hull): its seed (Swarm c["ph"]) for INSTANCE_CUSTOM.w, which a lone node hasn't got - its traits (vq) and size.
instance uniform float solo_w = 0.0;
varying flat vec2 xfade; // a corpse mesh's swap from its dying body (the v2 Tank-class: tank_v2_extra corpse custom0.z): x 1 leaving (a lost part), -1 arriving (stumps, bone, gore), 0 neither; y the dissolve
const float CORPSE_XF_T = 1.8; // (the Developer 2026-11-16: that swap "very sudden and jarring"): how long it dissolves, from DEATH_T
varying flat vec2 lod_v; // x the fade (0: its LOD, 1: the far stand-in), y 1 on the far stand-in's vertices

varying vec3 vcol;
varying vec3 lit_n;  // the normal the vertex was lit by: longer than 1 in a pixel shaded outside its triangle (EDGE PIXELS, fragment)
varying float eye_red;  // 1 on a pure red vertex (the old eyes that glow): decided per vertex, not off the interpolated colour (EDGE PIXELS, fragment)
varying float dead;
// The dead colour's fade-in (0 alive, 1 fully dead), from the time since the fall (z; settled, z 0:
// done): x the flesh darkening and drying, the blood going brown, the gloss and the light through it
// going; y the eyes filming over, a little later. Swarm settles a corpse (z = 0) only after
// DEAD_FADE_T, and the prebuilt corpse swap and the far LOD carry the same fall time: no pop.
varying flat vec2 dead_k;
const float DEAD_FADE_T = 5.0; // (Swarm.DEAD_FADE_T)
varying float chitin; // vertex alpha 0.5 marks living armour (the Destroyer's plates): an oily sheen
varying float wound; // vertex alpha 0.2 (BetaMeshes.CORPSE_WOUND_A): a corpse's bone and torn tissue, kept pale
// Surface detail (assets/beta/beta_detail.png, tools/bake_beta_detail.py): one texture sample per
// pixel, mapped on the rest pose's object space (so it sticks to the body while the rig moves it)
// from the axis the face mostly looks along. UV.y picks the surface (BetaMeshes.SURF_*): 0 chitin
// (R: grain, pits, worn scuffs), 1 skin (G: mottle, veins, pores), 2 ridged shell (bands across z
// over R), 3 cracked plates (B; the Destroyer's armour, vertex alpha 0.5, too), 4 plain. A: grime.
// A multiplier on the vertex colour round 1, faded out by distance in tiles (nothing at all past
// it: the far herds and far LODs skip the sample).
global uniform sampler2D beta_detail : filter_linear_mipmap, repeat_enable;
global uniform float beta_detail_on; // 0: off (the --detail-ab bench)
uniform float detail_m = 2.0; // metres per tile (bigger on the big kinds: Swarm.SHADER_EXTRA)
const float DETAIL_NEAR = 14.0; // tiles away: full detail inside, gone past DETAIL_FAR
const float DETAIL_FAR = 28.0;
varying vec4 dpos; // rest-pose object position; w: the surface (UV.y)
varying vec3 dnrm;
varying vec3 tv2; // the Tank-class v2: its texture's uv, 1 where the vertex colour is the colour
varying float tex_on; // 1: the Tank-class v2's (or Laser-class v2's) texture is this vertex's colour
varying float lglow; // the Laser-class v2 irradiating: its eyes' flare (0..1)
varying vec4 skn; // the new look: x thin (translucency), y low on the legs (mud), z near the mouth or claws (blood), w the individual (0..1)
// ---- The individual's circumstances (the Developer 2026-10-17: lore-identical units, varied by what they've been
// through; Swarm._traits). Its trait code rides in INSTANCE_CUSTOM.w's fraction (ph = id + (code + 0.5) / 512:
// vq_code); vq: x maturity 0 fresh from the hive .. 1 long in the field, weathered (-1: none, a puppet), y 1 battle
// damaged (bullet holes leaking ichor), z its environment (VQ_*), w its own pattern seed. Up close only (VQ_NEAR).
varying vec4 vq;
const float VQ_NEAR = 300.0;
const int VQ_SCORCHED = 1;
const int VQ_GORE = 2;
const int VQ_MUD = 3;
const int VQ_DUST = 4;
const int VQ_ASH = 5;
const int VQ_SMOULDER = 6;
const int VQ_WET = 7;

// The trait code (0..511) out of INSTANCE_CUSTOM.w, -1 if it has none.
int vq_code(float w) {
	float q = fract(w) * 512.0;
	return q < 0.25 ? -1 : int(floor(q));
}

float vq_h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Value noise (cheap: 8 hashes).
float vq_n3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(vq_h3(i), vq_h3(i + vec3(1, 0, 0)), f.x), mix(vq_h3(i + vec3(0, 1, 0)), vq_h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(vq_h3(i + vec3(0, 0, 1)), vq_h3(i + vec3(1, 0, 1)), f.x), mix(vq_h3(i + vec3(0, 1, 1)), vq_h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// An insect's snap: a value that holds, then jumps to a new one (0..1) in a flick, ~rate a second.
float snap_n(float t, float seed) {
	float n = floor(t);
	return mix(hash1(n + seed * 17.3), hash1(n + 1.0 + seed * 17.3), smoothstep(0.0, 0.1, fract(t)));
}

// A clock that lurches: speeds up and slows, and every ~2.7 s throws in an extra half stride.
float lurch_t(float t, float rate, float ph, float lk) {
	float x = t * 0.37 + ph * 0.61;
	return lk * (0.32 * rate / 1.9 * sin(t * 1.9 + ph) + 1.8 * (floor(x) + smoothstep(0.72, 1.0, fract(x))));
}

// The new look: each one a little bigger or smaller than the next (about its feet).
// Its own proportions (+-3% each way: a little stockier, leaner, longer), from its seed.
vec3 prop_j(float id) {
	if (solo_w != 0.0) {
		id = solo_w;
	}
	float s = floor(id);
	return vec3(1.0) + (vec3(hash1(s * 2.71 + 0.3), hash1(s * 3.91 + 0.7), hash1(s * 5.13 + 0.1)) - 0.5) * 0.06 * step(0.5, beta_look);
}

float size_j(float id) {
	if (beta_plain > 0.5) {
		return kind_k;
	}
	if (solo_w != 0.0) {
		id = solo_w;  // (on its own node: its own seed)
	}
	int qc = vq_code(id);
	float mat = qc < 0 ? 0.5 : float(qc & 7) / 7.0;  // (fresh from the hive a little smaller, the old ones bigger)
	return kind_k * (1.0 + step(0.5, beta_look) * (hash1(id * 1.91 + 0.3) - 0.5) * (body_h > 10.0 ? 0.08 : 0.16)) * mix(0.95, 1.05, mat);
}


// Rotate p (and its normal n) about the x axis through (y, z) = pv by a (positive: the -z end up).
void pitch_about(inout vec3 p, inout vec3 n, vec2 pv, float a) {
	float c = cos(a);
	float s = sin(a);
	vec2 d = p.yz - pv;
	p.yz = pv + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	n.yz = vec2(n.y * c - n.z * s, n.y * s + n.z * c);
}

// About the y axis through (x, z) = pv (positive: turning left, -z toward -x).
void yaw_about(inout vec3 p, inout vec3 n, vec2 pv, float a) {
	float c = cos(a);
	float s = sin(a);
	vec2 d = p.xz - pv;
	p.xz = pv + vec2(d.x * c + d.y * s, -d.x * s + d.y * c);
	n.xz = vec2(n.x * c + n.z * s, -n.x * s + n.z * c);  // (was n.y: a +-z normal came out zero -> NaN light, 'white orbs')
}

// About the z axis through (x, y) = pv (positive: rolling left, +x up).
void roll_about(inout vec3 p, inout vec3 n, vec2 pv, float a) {
	float c = cos(a);
	float s = sin(a);
	vec2 d = p.xy - pv;
	p.xy = pv + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	n.xy = vec2(n.x * c - n.y * s, n.x * s + n.y * c);
}

// A stride's angular rate (rad/s) at a ground speed: long bounds when fast.
float stride_rate(float spd) {
	float k = clamp(spd / top_speed, 0.0, 1.0);
	return 6.2831 * spd / mix(9.0, 46.0, k);
}

// An anim_x code (BetaMeshes.anim_x, x < -0.5): the level it's at now, eased from the old one over
// ANIM_EASE s from the change; since: seconds since the change.
float anim_lv(float x, out float since) {
	float m = floor(-x - 0.5);
	float q = mod(m, 16384.0);
	float lv = floor(m / 16384.0 + 0.0001);
	since = mod(beta_t - q / 16.0 + BETA_WRAP, BETA_WRAP);
	return mix(mod(lv, 8.0), floor(lv / 8.0 + 0.0001), smoothstep(0.0, ANIM_EASE, since));
}

// ---- Hit reactions (Swarm._react, the Developer 2026-10-16: "some kind of reaction to being shot") ----
// Alive and on the ground (the Tank, Grappler, Soldier and Laser-class): INSTANCE_CUSTOM.y < -0.5 is a
// hit's code, -(1 + beta_t at the hit + 1024 k), k = 1 + s + 3 d + 12 g: s its weight (0 a light round, 1
// a heavy one: the 57 mm, an AP slug, a burst; 2 the 120 mm), d where it came from (0 ahead, 1 its right,
// 2 behind, 3 its left), g the Grappler-class's guard (0 none, 1 raising its claws, 2 holding them up, 3
// dropping them and lunging back in). Its lift is then 0 (max(y, 0)). Played on top of the pose, in the
// model's own space (after its mirroring); visual only. (The Destroyer's own: the bound block's hit_a.)
void react_get(float y, out float age, out float s, out vec2 push, out float g) {
	age = 1e6;
	s = 0.0;
	push = vec2(0.0, 1.0);
	g = 0.0;
	if (y < -0.5) {
		float m = -y - 1.0;
		float k = floor(m / 1024.0);
		age = mod(beta_t - (m - k * 1024.0) + BETA_WRAP, BETA_WRAP);
		k -= 1.0;
		g = floor(k / 12.0 + 0.01);
		k -= g * 12.0;
		float d = floor(k / 3.0 + 0.01);
		s = k - d * 3.0;
		// (pushed away from the hit: -z is its front)
		push = d < 0.5 ? vec2(0.0, 1.0) : (d < 1.5 ? vec2(-1.0, 0.0) : (d < 2.5 ? vec2(0.0, -1.0) : vec2(1.0, 0.0)));
	}
}

// A hit's jolt, age s after it: up in ~30 ms, gone by ~0.35 s (a light round) or ~0.6 s (heavier).
float react_e(float age, float s) {
	return exp(-age * (s > 0.5 ? 7.0 : 13.0)) * (1.0 - exp(-age * 70.0));
}

// The cower a hit leaves, age s after it: in at once, held, eased off over ~0.6 s (a light round) or
// ~1 s (heavier). Under sustained fire each hit renews it (Swarm.REACT_AGAIN): it stays hunched, jolted.
float react_c(float age, float s) {
	return (1.0 - exp(-age * 30.0)) * exp(-age * (s > 0.5 ? 1.6 : 2.2));
}

// A heavy hit's stagger back: out over 0.15 s, held a moment, recovered by ~1 s.
float react_step(float age) {
	return smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.35, 1.0, age));
}

// The Tank-class: it winces - the arms snatched in and up to its face, the body hunched down and
// rocked away from the hit, a shudder through it; a heavy round staggers it back a step (the legs left
// behind a little), the 120 mm further.
void react_tank(inout vec3 v, inout vec3 n, float part, float y) {
	float age;
	float s;
	vec2 pu;
	float g;
	react_get(y, age, s, pu, g);
	if (age > 1.2) {
		return;
	}
	float e = react_e(age, s);
	float st = s > 0.5 ? react_step(age) * (s > 1.5 ? 1.7 : 1.0) : 0.0;
	float body = part > 9.5 ? 0.35 : 1.0;  // (the legs: the feet stay nearer where they were)
	float c = react_c(age, s) * (1.0 + 0.4 * s);
	float ca = min(c, 1.2);
	if (part > 3.5 && part < 5.5) {
		pitch_about(v, n, tank_shoulder.yz, 0.8 * ca + 0.25 * e + 0.45 * st);  // (the arms snatched up to its face)
	} else if (part > 1.5 && part < 2.5) {
		pitch_about(v, n, tank_jaw, -0.55 * min(c + e, 1.0) - 0.3 * st);  // (the mouth wrenched open)
	} else if (part > 0.5 && part < 1.5) {
		pitch_about(v, n, tank_stalk, 0.45 * ca + 0.25 * e + 0.3 * st);  // (the sensor bulb flung back)
	}
	v.y -= (0.4 * c + 0.2 * e + 0.35 * st) * body;
	pitch_about(v, n, vec2(tank_hip.y, 0.0), (0.18 * c + 0.16 * e + 0.2 * st) * pu.y * body);
	roll_about(v, n, vec2(0.0, tank_hip.y), -(0.16 * c + 0.14 * e + 0.18 * st) * pu.x * body);
	v.x += 0.12 * e * sin(age * 95.0 + v.y * 2.0);
	v.xz += pu * (0.3 * c + 0.4 * e + 1.3 * st) * mix(0.6, 1.0, body);
}

// The Grappler-class: under sustained fire (g 1-2) its claws come up over its face, crossed in
// front, the upper body hunkered down behind them, trembling; when the fire stops (g 3) they come down
// and it lunges back in. A hit jolts it; a heavy one rears it back. rest_y: the vertex's rest height
// (the legs' weight down to the feet, as the brace's).
void react_grappler(inout vec3 v, inout vec3 n, float part, float rest_x, float rest_y, float y) {
	float age;
	float s;
	vec2 pu;
	float g;
	react_get(y, age, s, pu, g);
	bool drop = (g > 2.5 && g < 3.5) || g > 4.5;  // (3: dropping the guard; 5: the advancing guard's drop)
	if (age > 1.6 && (g < 0.5 || drop)) {
		return;
	}
	float gw = g < 0.5 ? 0.0 : (drop ? 1.0 - smoothstep(0.0, 0.55, age) : (g > 1.5 && g < 2.5 ? 1.0 : smoothstep(0.0, 0.38, age)));
	float lunge = drop ? smoothstep(0.3, 0.6, age) * (1.0 - smoothstep(0.75, 1.4, age)) : 0.0;
	float ha = drop ? 1e6 : age;  // (dropping the guard: no hit then)
	float gproc = g_vat > 0.5 ? 0.0 : 1.0;  // (the VAT model: its guard is its baked cycle)
	float e = ha < 1.2 ? react_e(ha, s) : 0.0;
	float st = (s > 0.5 && ha < 1.2) ? react_step(ha) * (s > 1.5 ? 1.5 : 1.0) : 0.0;
	float legw = part > 9.5 ? clamp((g_hip.y - rest_y) / g_hip.y, 0.0, 1.0) : 0.0;
	float bw = 1.0 - legw;
	if (gproc > 0.5 && gw > 0.001 && part > 1.5 && part < 3.5) {
		float side = rest_x < 0.0 ? -1.0 : 1.0;
		vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
		yaw_about(v, n, sh.xz, side * 0.42 * gw);
		pitch_about(v, n, sh.yz, (1.15 + 0.03 * sin(TIME * 23.0 + side * 2.0)) * gw - 0.25 * e * gw);  // (each hit knocks the guard down a little)
	}
	v.y -= 0.7 * gw * bw * gproc;
	pitch_about(v, n, g_waist, (0.08 * e + 0.2 * st) * pu.y * bw - 0.12 * lunge * bw);
	roll_about(v, n, vec2(0.0, g_waist.x), -(0.08 * e + 0.14 * st) * pu.x * bw);
	v.x += 0.16 * e * sin(age * 80.0 + v.y * 0.7) * bw;
	v.y -= 0.35 * e * bw * smoothstep(4.0, 10.0, rest_y);  // (each hit: the upper body jolted down)
	v.xz += pu * (0.6 * e + 1.4 * st) * bw;
	v.z -= 2.4 * lunge * bw;
}

// The Soldier-class: jolted back, a shudder; a heavy round bowls it back on its heels, the 120 mm
// knocks it off its feet (over on its back, slid away from the hit), and it scrambles up again.
void react_soldier(inout vec3 v, inout vec3 n, float y) {
	float age;
	float s;
	vec2 pu;
	float g;
	react_get(y, age, s, pu, g);
	if (age > 2.2) {
		return;
	}
	float h = body_h;
	float e = react_e(age, s);
	float kd = 0.0;
	if (s > 1.5) {
		kd = 1.45 * smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(1.15, 1.9, age));
	} else if (s > 0.5) {
		kd = 0.7 * smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(0.45, 1.0, age));
	}
	float c = react_c(age, s);
	float a = kd + 0.3 * c + 0.25 * e;
	pitch_about(v, n, vec2(0.0, pu.y * 0.3 * h), a * pu.y);
	roll_about(v, n, vec2(pu.x * 0.3 * h, 0.0), -a * pu.x);
	v.y -= 0.1 * h * c * smoothstep(0.0, h, v.y);
	v.xz += pu * h * (1.5 * kd + 0.12 * c + 0.15 * e);
	v.x += 0.07 * h * (e + 0.3 * c) * sin(age * 80.0 + v.y * 5.0);
}

// The Laser-class: a judder through the body (more up top), rocked away from the hit.
void react_laser(inout vec3 v, inout vec3 n, float y) {
	float age;
	float s;
	vec2 pu;
	float g;
	react_get(y, age, s, pu, g);
	if (age > 1.0) {
		return;
	}
	float e = (1.3 * react_e(age, s) + 0.7 * react_c(age, s)) * (1.0 + 0.6 * s);
	float hw = smoothstep(0.0, body_h, v.y);
	v += vec3(0.1, 0.05, 0.1) * body_h * e * hw * sin(age * vec3(70.0, 53.0, 61.0) + v.y * 6.0);
	v.y -= 0.14 * body_h * e * hw;
	pitch_about(v, n, vec2(0.0), 0.26 * e * pu.y);
	roll_about(v, n, vec2(0.0), -0.26 * e * pu.x);
}
// ---- end of the hit reactions ----

// The Tank-class: a scuttling tripod gait, the arms hauling it along knuckle-first, the body
// bobbing and swaying, the sensor bulb nodding and looking about, the jaw chewing; now and then
// an arm reaches out ahead and the hand closes on nothing; crouched (k) and trembling (trem)
// before a pounce; in the air (air: its lift), a jumping spider's: legs and arms tucked in tight
// off the launch (reach 0), then thrown out forward and splayed to grab as it closes (reach 1:
// Swarm._air_pose), nose up off the ground, nose down onto the prey; clinging (cling): gripping
// and biting.
void tank_rig(inout vec3 v, inout vec3 n, float part, float ph, float k, float trem, float air, float reach, float rw) {
	float tuck = air * (1.0 - reach);
	float fling = air * reach;
	// (the new look, lk: each its own pace, lurching; the mouth never still)
	float lk = step(0.5, beta_look);
	float rr = hash1(ph * 3.7 + 1.1);
	float th = TIME * scuttle_speed * (1.0 + lk * 0.18 * (rr - 0.5)) + ph + lurch_t(TIME, scuttle_speed, ph, lk) * (1.0 - cling);
	float amp = (1.0 - k) * (1.0 - air) * (1.0 - cling);
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float chew = pow(0.5 + 0.5 * sin(TIME * 4.1 * (1.0 + lk * 0.3 * (rr - 0.5)) + ph * 3.1 + lk * 1.3 * sin(TIME * 1.3 + ph)), 3.0) * 0.55 + lk * 0.05 * (0.5 + 0.5 * sin(TIME * 11.0 + ph * 4.0));
	float bite = pow(abs(sin(TIME * 5.5 + ph)), 0.6);
	float open = max(max(mix(chew, bite, cling), k * 0.8), air * (0.25 + 0.75 * reach));
	if (part > 9.5) {
		float leg = part - 10.0;
		float w = tank_v2 > 0.5 ? rw : clamp((abs(v.x) - tank_hip.x) / tank_reach, 0.0, 1.0);
		// Two tripods: front and back legs of one side with the middle leg of the other.
		float grp = mod(leg + (side > 0.0 ? 1.0 : 0.0), 2.0);
		float lp = th + grp * 3.1416 + leg * 0.35 + lk * (hash1(leg * 7.1 + side * 3.3 + ph) - 0.5) * 1.3;  // (out of step)
		v.z += amp * stride_len * sin(lp) * w;
		v.y += amp * stride_len * 0.7 * max(0.0, cos(lp)) * w;
		// An insect's jitter in the feet.
		v.x += lk * amp * w * 0.035 * sin(TIME * 37.0 + leg * 5.0 + ph * 9.0);
		v.z += lk * amp * w * 0.03 * sin(TIME * 29.0 + leg * 3.0 + ph * 4.0 + side);
		// Crouched: the hips go down with the body, the feet stay put, the knees rise and splay.
		v.y -= k * crouch_drop * (1.0 - w);
		v.y += k * crouch_drop * 2.6 * w * (1.0 - w);
		v.x += side * k * 0.45 * w;
		// In the air: tucked up tight under it off the launch (feet drawn in and trailing)...
		v.y += tuck * 1.0 * w;
		v.x -= side * tuck * 0.9 * w;
		v.z += tuck * 0.7 * w;
		// ...then thrown forward and splayed wide, reaching for the prey.
		v.z -= fling * 1.2 * w;
		v.x += side * fling * 0.55 * w;
		v.y += fling * 0.6 * w;
		// Clinging: the hooves drawn up and in round the prey, kicking for a hold.
		v.y += cling * w * (1.1 + 0.25 * sin(TIME * 9.0 + leg * 2.1 + side));
		v.x -= side * cling * w * 0.7;
	} else if (part > 3.5 && part < 5.5) {
		// The arms: knuckle-walking, the hands hauling it along out of step with the legs.
		float w = tank_v2 > 0.5 ? clamp(rw * 1.3, 0.0, 1.0) : clamp((tank_shoulder.y - v.y) / tank_shoulder.y, 0.0, 1.0);
		float lp = th + (side > 0.0 ? 3.1416 : 0.0) + 1.2;
		// The grab: now and then one arm reaches up and out ahead, the hand closing on nothing.
		float grab = pow(max(0.0, sin(TIME * 0.7 + ph * 5.0 + side * 1.9)), 8.0) * (1.0 - k) * (1.0 - cling) * (1.0 - air);
		float grip = max(max(max(smoothstep(0.5, 1.0, grab), cling), k * 0.4), tuck) * (1.0 - fling);
		if (part > 4.5) {
			pitch_about(v, n, tank_knuckle, -grip * 1.3);  // the fingers curl in
		}
		float sa = amp * (1.0 - grab);
		v.z += sa * stride_len * sin(lp) * w;
		v.y += sa * stride_len * 0.8 * max(0.0, cos(lp)) * w;
		pitch_about(v, n, tank_shoulder.yz, grab * 1.25 + fling * 1.35 + tuck * 0.35 + cling * (0.8 + 0.15 * sin(TIME * 5.5 + ph)));
		yaw_about(v, n, vec2(side * tank_shoulder.x, tank_shoulder.z), -side * (grab * 0.3 + cling * 0.35 + tuck * 0.3 - fling * 0.25));
		// Crouched: the hands planted wide, the shoulders down.
		v.y -= k * crouch_drop * (1.0 - w);
		v.x += side * k * 0.3 * w;
		v.y += amp * stride_len * 0.22 * (0.5 + 0.5 * cos(2.0 * th)) * (1.0 - w);
	} else {
		// The body: bobbing twice a stride (each tripod's push), rolling and yawing a little;
		// (the new look) breathing, swelling and sinking.
		v += n * lk * 0.045 * (0.5 + 0.5 * sin(TIME * 2.3 * (0.8 + 0.4 * rr) + ph)) * step(part, 0.5);
		v.y += amp * stride_len * 0.22 * (0.5 + 0.5 * cos(2.0 * th));
		roll_about(v, n, vec2(0.0, 1.45), amp * 0.06 * sin(th));
		yaw_about(v, n, vec2(0.0, 0.0), amp * 0.05 * sin(th + 0.7));
		if (part > 0.5 && part < 1.5) {
			// The sensor bulb on its stalk: a nod and a look about.
			v.y += 0.12 * sin(th * 2.0 + 1.3) * amp - k * 0.15;
			yaw_about(v, n, vec2(0.0, tank_stalk.y), (0.3 * sin(TIME * 1.3 + ph * 5.0) + lk * 0.55 * (snap_n(TIME * 0.8 + ph, ph) - 0.5)) * (1.0 - cling));
			pitch_about(v, n, tank_stalk, lk * 0.3 * (snap_n(TIME * 0.55 + ph * 2.0, ph + 3.0) - 0.5) * (1.0 - cling));  // (the bulb snaps round, twitching)
			pitch_about(v, n, tank_stalk, cling * -0.35);  // clinging: the head down, close in
		} else if (part > 1.5 && part < 2.5) {
			pitch_about(v, n, tank_jaw, -open * 0.6 * (tank_v2 > 0.5 ? rw : 1.0));  // the jaw swings open (v2: blending into the face)
		}
		// Crouched: down low, the rump up, gathering.
		v.y -= k * crouch_drop;
		pitch_about(v, n, vec2(1.45, 0.25), -k * 0.14);
	}
	// The whole body in the air: nose up off the launch, nose down onto the prey.
	pitch_about(v, n, vec2(1.45, 0.25), tuck * 0.3 - fling * 0.3);
	// The tremble of a coiled spring.
	v.x += trem * 0.06 * sin(TIME * 53.0 + ph);
	v.y += trem * 0.05 * sin(TIME * 71.0 + ph * 3.0);
}

// A rigid move of the clinging body: pitched about its rear (+: the head up), swung about it
// (worrying a mouthful), shifted.
void munch_xf(inout vec3 p, inout vec3 n, float pitch, float yaw, vec3 sh) {
	pitch_about(p, n, vec2(1.3, 2.4), pitch);
	yaw_about(p, n, vec2(0.0, 2.4), yaw);
	p += sh;
}

// The Tank-class eating a TSF (cling, munch): s is where it is in its cycle (0..1, BetaMeshes.chew_s).
//   0.00-0.27  the lunge: the head goes down onto the hull, the jaw gaping
//   0.25-0.29  the bite: the jaw slams shut on the plating
//   0.30-0.60  the tear: the head wrenched back and up, worried side to side (the scraps fly, ~0.38)
//   0.60-1.00  chewing the mouthful, the head settling back down
// The hooves splayed and dug in, the knees cocked; the hands clamped on the hull to the sides of
// the mouth (they hold while the body heaves: the arms stretch). Mesh -y is the hull.
void tank_munch(inout vec3 v, inout vec3 n, float part, float ph, float s, float rw) {
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float lunge = smoothstep(0.0, 0.25, s) * (1.0 - smoothstep(0.29, 0.5, s));
	float tear = smoothstep(0.29, 0.4, s) * (1.0 - smoothstep(0.58, 0.95, s));
	float gape = smoothstep(0.03, 0.22, s) * (1.0 - smoothstep(0.25, 0.285, s));
	float chewing = smoothstep(0.6, 0.66, s) * (1.0 - smoothstep(0.93, 1.0, s));
	float open = max(gape * 1.25, chewing * 0.45 * pow(abs(sin((s - 0.6) * 3.1416 * 8.0)), 2.0));
	if (jaw_set >= 0.0) {
		open = jaw_set;
	}
	float worry = tear * smoothstep(0.33, 0.4, s) * sin(TIME * 27.0 + ph * 40.0);
	float pitch = -0.25 * lunge + 0.5 * tear + 0.16 * chewing;
	float yaw = 0.13 * worry;
	vec3 sh = vec3(0.0, -1.15 + 0.2 * tear - 0.08 * lunge, 0.42 * tear - 0.1 * lunge);  // (the belly down on it)
	// The strain: a fine shiver through it all.
	sh.x += 0.025 * sin(TIME * 47.0 + ph * 17.0);
	if (part > 9.5) {
		// The legs: hooves dug in where they are, the hips going with the body; splayed, the
		// knees cocked high, driving as it tears.
		float w = tank_v2 > 0.5 ? rw : clamp((abs(v.x) - tank_hip.x) / tank_reach, 0.0, 1.0);
		v.x += side * 0.55 * w;
		v.y -= 0.8 * w;
		v.y += (0.7 + 0.35 * tear) * w * (1.0 - w) * 2.0;
		vec3 p2 = v;
		vec3 n2 = n;
		munch_xf(p2, n2, pitch, yaw, sh);
		v = mix(p2, v, w);
		n = normalize(mix(n2, n, w));
	} else if (part > 3.5 && part < 5.5) {
		// The arms: out to either side of the mouth, the hands flat on the hull and clamped,
		// squeezing harder on the tear.
		float w = tank_v2 > 0.5 ? clamp(rw * 1.3, 0.0, 1.0) : clamp((tank_shoulder.y - v.y) / tank_shoulder.y, 0.0, 1.0);
		if (part > 4.5) {
			pitch_about(v, n, tank_knuckle, -0.95 - 0.3 * tear);
		}
		yaw_about(v, n, vec2(side * tank_shoulder.x, tank_shoulder.z), side * 0.32);
		pitch_about(v, n, tank_shoulder.yz, -0.3);
		v.y -= 0.7 * w;  // (the hands down flat on the plating)
		vec3 p2 = v;
		vec3 n2 = n;
		munch_xf(p2, n2, pitch, yaw, sh);
		v = mix(p2, v, w * 0.7);
		n = normalize(mix(n2, n, w * 0.7));
	} else {
		if (part > 0.5 && part < 1.5) {
			// The sensor bulb: ducked in over the bite, jerked up with the tear.
			pitch_about(v, n, tank_stalk, -0.3 * lunge + 0.25 * tear);
		} else if (part > 1.5 && part < 2.5) {
			pitch_about(v, n, tank_jaw, -open * 0.62 * (tank_v2 > 0.5 ? rw : 1.0));  // the jaw
		}
		munch_xf(v, n, pitch, yaw, sh);
	}
}

// (E, the new look) The Soldier-class reaching for its prey (r 0..1: the arms thrown up and
// out at it, the forearms straightening, the body leaning in) and striking at it every W_STRIKE_T
// s (st: seconds into the cycle): the head snaps forward and down at 0, then is drawn back
// and up, coiled and trembling, from ~0.55 s until the next.
void warrior_reach(inout vec3 v, inout vec3 n, float part, float r, float st, float ph) {
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float snap = smoothstep(0.0, 0.05, st) * (1.0 - smoothstep(0.12, 0.5, st));
	float rear = max(smoothstep(0.55, 1.05, st), 1.0 - smoothstep(0.0, 0.06, st));
	float coil = rear * 0.03 * sin(TIME * 41.0 + ph);
	float up = smoothstep(w_shoulder.y - 0.55, w_shoulder.y, v.y);
	if (part > 0.5 && part < 1.5) {
		float w = clamp((v.y - w_neck.x + 0.05) / 0.5, 0.0, 1.0);
		pitch_about(v, n, w_neck, r * w * (0.85 * rear - 0.65 * snap + coil));
		v.z -= r * w * 0.32 * snap;
	} else if (part > 1.5 && part < 3.5) {
		vec3 sh = vec3(side * w_shoulder.x, w_shoulder.y, w_shoulder.z);
		if (part > 2.5) {
			vec3 el = vec3(side * w_elbow.x, w_elbow.y, w_elbow.z);
			pitch_about(v, n, el.yz, r * (0.4 + 0.35 * snap - 0.2 * rear));  // (the forearm thrown out straight)
		}
		pitch_about(v, n, sh.yz, r * (0.85 + 0.25 * snap - 0.3 * rear + 0.08 * sin(TIME * 3.3 + ph + side * 2.0)));
		yaw_about(v, n, sh.xz, -side * r * (0.22 - 0.12 * snap));
	}
	// The body leaning in to it, drawn up as it rears, lunging with the strike.
	pitch_about(v, n, vec2(w_shoulder.y - 0.6, w_shoulder.z + 0.3), r * up * (-0.12 + 0.16 * rear - 0.14 * snap));
}

// (the Developer: "a little head twitch, where the head thing at the back moves around looking")
// The v2's stalk head looking about on its own clock (ph: each its own): it holds, then snaps
// round to a new heading in an insect's flick (snap_n), cranes up or down, a shiver through it
// just after each snap, over a slow sway. On the stalk's vertices (part 4) by their rest height
// up it (ry), squared: the root stays put. Whatever the cycle underneath (idle, walk, charge, pin,
// a swing's), on top of it.
void g_look(inout vec3 v, inout vec3 n, float ry, float ph, float amt) {
	float k = clamp((ry - g_stalk.x - 1.2) / (g_stalk.z - 1.2), 0.0, 1.0);
	k *= k * amt;
	if (k <= 0.0) {
		return;
	}
	float tl = TIME * 0.42 + ph * 1.7;
	float yaw = 1.05 * (snap_n(tl, ph + 3.1) - 0.5) + 0.18 * sin(TIME * 0.6 + ph);
	float nod = 0.45 * (snap_n(TIME * 0.31 + ph * 2.3, ph + 7.7) - 0.5);
	float shiver = (1.0 - smoothstep(0.08, 0.35, fract(tl))) * 0.05 * sin(TIME * 47.0 + ph * 5.0);
	pitch_about(v, n, vec2(g_stalk.x + 2.0, g_stalk.y), (nod * g_look_k.x + shiver) * k);
	yaw_about(v, n, vec2(0.0, g_stalk.y), (yaw * g_look_k.y + shiver * 2.0) * k);
}

// The Grappler-class: rock clubs raised like a boxer's fists and weaving, a heavy rolling stride,
// a club flexing; pivoting on the spot (turn) with its clubs locked on the prey. (E, the new look)
// The slam's tell (slam_tell, an attack's standalone mesh): the claws spread wide and raised high,
// the clubs cocked back at the wrist, the upper body arched back and rocking, straining. Pinning a
// downed machine (pin, braced against it: Swarm._anim_step): the claws hooked down onto it and
// hauling back on it, the body leaning back with each heave, the abdomen pressed down.
void grappler_rig(inout vec3 v, inout vec3 n, float part, float ph, float turn, float brace, float pin) {
	float lk = step(0.5, beta_look);
	float tell = lk * slam_tell;
	float pull = pin * smoothstep(-0.3, 1.0, sin(TIME * 2.1 + ph));  // (each heave)
	float rr = hash1(ph * 3.7 + 1.1);
	float th = TIME * scuttle_speed * (1.0 + lk * 0.14 * (rr - 0.5)) + ph + lurch_t(TIME, scuttle_speed, ph, lk) * 0.6;
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float amp = gait_on * (1.0 - brace); // braced (planted against its prey): no walk cycle
	float spin = abs(turn);
	if (part > 9.5) {
		float leg = part - 10.0;
		float w = clamp((abs(v.x) - g_hip.x) / 2.5, 0.0, 1.0);
		float grp = mod(leg + (side > 0.0 ? 1.0 : 0.0), 2.0);
		float lp = th + grp * 3.1416 + lk * (hash1(leg * 7.1 + side * 3.3 + ph) - 0.5) * 0.8;
		float lift = max(0.0, cos(lp));
		v.z += amp * stride_len * sin(lp) * w;
		v.y += amp * stride_len * 0.9 * lift * lift * w;
		// A pivot: the feet stamp round in quick short steps.
		float sp = TIME * 11.0 + leg * 2.1 + grp * 3.1416;
		v.y += spin * 0.9 * max(0.0, sin(sp)) * w;
		v.x += turn * 0.5 * cos(sp) * w * side;
		return;
	}
	// The stride's weight: each step drops the body and rolls it over the planted side.
	float roll = amp * 0.07 * sin(th) - turn * 0.16;  // (and it leans into a pivot)
	v.y -= amp * stride_len * 0.18 * abs(sin(th)) + brace * (0.5 + 0.12 * sin(TIME * 2.3 + ph)); // braced: hunkered down, heaving
	if (part > 3.5 && g_v2 > 0.5) {
		// (v2) The stalk off the rear: swaying with the stride and on its own, lagging up its length,
		// the bulb nodding; the ovipositor under the middle swinging and swelling.
		if (part < 4.5) {
			float k = clamp((v.y - g_stalk.x) / g_stalk.z, 0.0, 1.0);
			float sw = (0.06 * amp + 0.04) * sin(th * 0.5 + ph - k * 1.3) + 0.05 * sin(TIME * 0.9 + ph) - turn * 0.2;
			roll_about(v, n, vec2(0.0, g_stalk.x), sw * k);
			pitch_about(v, n, g_stalk.xy, (0.04 * sin(TIME * 1.3 + ph - k) - 0.03 * amp * cos(th) - 0.08 * pin) * k);
			g_look(v, n, v.y, ph, step(0.5, beta_look));
		} else {
			float k = clamp((g_ovi.x - v.y) / 3.5, 0.0, 1.0);
			pitch_about(v, n, g_ovi, (0.1 * sin(TIME * 1.4 + ph) + 0.08 * amp * cos(th)) * k);
			v += n * 0.08 * max(0.0, sin(TIME * 3.1 + ph * 2.0));
		}
		roll_about(v, n, vec2(0.0, g_waist.x), roll * 0.5);
		return;
	}
	if (part > 3.5) {
		// The abdomen: it swings side to side with the stride and bobs, the further back the more
		// (the tip lagging); the ovipositor twitches and swells, wet.
		pitch_about(v, n, vec2(g_waist.x, g_abd.x), abd_pitch);
		float k = clamp((v.z - g_abd.x) / g_abd.y, 0.0, 1.0);
		float sw = (0.07 * amp + 0.03) * sin(th * 0.5 + ph - k * 1.2) + 0.04 * sin(TIME * 1.1 + ph) - turn * 0.25;
		yaw_about(v, n, vec2(0.0, g_abd.x), sw * k);
		v.y += k * k * (0.35 * sin(TIME * 1.6 + ph) - brace * 0.6 - pin * 0.5);
		v += n * lk * 0.14 * (0.5 + 0.5 * sin(TIME * 1.2 + ph + k * 1.5));  // (the abdomen breathing, a swell running down it)
		if (part > 4.5) {
			v += n * 0.12 * max(0.0, sin(TIME * 3.1 + ph * 2.0));
		}
		roll_about(v, n, vec2(0.0, g_waist.x), roll * 0.4);
		return;
	}
	if (part > 1.5) {
		// The claws: raised in a guard, weaving side to side, aimed at the prey through a pivot.
		vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
		if (part > 2.5) {
			// The club: now and then it flexes up at the wrist, hefted, and drops back; (the tell)
			// cocked right back; (pinning) hooked down over its prey.
			float snap = pow(max(0.0, sin(TIME * 0.9 + ph * 7.0 + side)), 14.0);
			pitch_about(v, n, g_wrist, snap * 0.45 * (1.0 - pin) + tell * 0.45 - pin * (0.55 + 0.2 * pull));
		}
		float strike = step(0.0, side * sweep_side); // 1: the swiping club
		float guard = 0.42 + 0.08 * sin(TIME * 0.8 + ph) + arm_raise - sweep_drop * strike + 0.18 * brace;
		guard += tell * (0.25 + 0.035 * sin(TIME * 31.0 + side * 2.0)) - pin * (0.95 - 0.4 * pull);
		pitch_about(v, n, sh.yz, guard + 0.06 * sin(th * 2.0));
		yaw_about(v, n, vec2(sh.x, sh.z), side * 0.06 + 0.2 * sin(TIME * 0.95 + ph * 3.0) * (1.0 - pin) + turn * 0.7 + side * arm_sweep * strike + lk * 0.14 * (snap_n(TIME * 0.6 + ph + side, ph + side) - 0.5)
			+ side * (tell * 0.34 - pin * 0.12));

	}
	if (part > 0.5) {
		// The upper body rocks over its hips with each step and twists toward the prey; (the tell)
		// arched back, rocking; (pinning) leaning back on it with each heave.
		roll_about(v, n, vec2(0.0, g_waist.x), roll);
		yaw_about(v, n, vec2(0.0, g_waist.y), turn * 0.3 + body_twist);
		pitch_about(v, n, g_waist, 0.05 * amp * cos(th * 2.0) + tell * (0.14 + 0.07 * sin(TIME * 6.5 + ph)) + pin * 0.05 + 0.16 * pull);
		v.z += 0.6 * pull * smoothstep(g_waist.x - 1.0, g_waist.x + 2.0, v.y);
	} else {
		roll_about(v, n, vec2(0.0, g_waist.x), roll * 0.4);
	}
}

// A Grappler-class knocked over by a TSF (Swarm.knock_g; INSTANCE_CUSTOM.x = -1 - code, code =
// tenths of a second down * 4 + which way it went: 0 onto its back, 1 onto its face, 2 / 3 rolled
// over to its left / right; z = 1 + beta_t when it went). It topples over fast, lies there with its
// legs kicking and its clubs flung out, then heaves itself back up over the last G_RISE seconds.
const float G_FALL = 0.45;
const float G_RISE = 1.1;
void g_knocked(inout vec3 v, inout vec3 n, float part, float code, float t) {
	float way = mod(code, 4.0);
	float dur = floor(code * 0.25 + 0.01) * 0.1;
	float f; // 0 standing .. 1 lying
	if (t < G_FALL) {
		f = t / G_FALL;
		f *= f; // faster and faster as it goes
	} else if (t < dur - G_RISE) {
		float s = t - G_FALL;
		f = 1.0 + 0.07 * exp(-s * 6.0) * sin(s * 22.0); // the thud: a bounce as it lands
	} else {
		f = 1.0 - smoothstep(0.0, 1.0, clamp((t - (dur - G_RISE)) / G_RISE, 0.0, 1.0));
	}
	float H = body_h;
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float flail = (t > G_FALL && t < dur - G_RISE * 0.5) ? 1.0 : 0.0;
	if (part > 9.5) {
		// The legs: drawn up off the ground, kicking at the air.
		float w = clamp((g_hip.y - v.y) / g_hip.y, 0.0, 1.0);
		roll_about(v, n, vec2(side * g_hip.x, g_hip.y), -side * 0.75 * f * w);
		pitch_about(v, n, vec2(g_hip.y, 0.0), flail * 0.35 * w * sin(TIME * 9.0 + part * 2.3 + side));
	} else if (part > 1.5 && part < 3.5) {
		// The clubs: flung up and out as it goes over, groping for the ground getting up.
		vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
		pitch_about(v, n, sh.yz, mix(0.42, 1.1, f) + flail * 0.12 * sin(TIME * 5.0 + side));
		roll_about(v, n, sh.xy, side * 0.65 * f);
	}
	if (part > 0.5 && part < 3.5) {
		pitch_about(v, n, g_waist, -0.25 * f);
	} else if (part > 3.5 && part < 9.5) {
		// The abdomen thrashing on the ground.
		yaw_about(v, n, vec2(0.0, g_abd.x), flail * 0.25 * sin(TIME * 4.0) * clamp((v.z - g_abd.x) / g_abd.y, 0.0, 1.0));
	}
	// The whole body over about the edge it falls on.
	if (way < 0.5) {
		pitch_about(v, n, vec2(0.0, H * 0.25), 1.3 * f);
		v.y -= H * 0.08 * f;
	} else if (way < 1.5) {
		pitch_about(v, n, vec2(0.0, -H * 0.3), -1.15 * f);
		v.y -= H * 0.04 * f;
	} else {
		float sg = way < 2.5 ? 1.0 : -1.0; // 2: +x up, over to its left
		roll_about(v, n, vec2(-sg * H * 0.3, 0.0), sg * 1.4 * f);
		v.y -= H * 0.06 * f;
	}
}

// A leg's weight (0 at the hip, 1 at the foot), its hip's height and its hip's x (out from the
// middle); x < 0: not a leg.
vec3 leg_w(vec3 v, float part) {
	if (rig == 1) {
		return part > 9.5 ? vec3(clamp((abs(v.x) - tank_hip.x) / tank_reach, 0.0, 1.0), tank_hip.y, tank_hip.x) : vec3(-1.0);
	} else if (rig == 2) {
		return part > 9.5 ? vec3(clamp((g_hip.y - v.y) / g_hip.y, 0.0, 1.0), g_hip.y, g_hip.x) : vec3(-1.0);
	} else if (bound > 0.5) {
		float py = part < 1.5 ? fore_pivot.x : hind_pivot.x;
		return part > 0.5 ? vec3(clamp((py - v.y) / py, 0.0, 1.0), py, 0.0) : vec3(-1.0);
	}
	return v.y < leg_height ? vec3(clamp((leg_height - v.y) / leg_height, 0.0, 1.0), leg_height, 0.0) : vec3(-1.0);
}

// A corpse: the creature's rest pose bent into one of its kind's death poses (pose), jittered by
// its seed, toppling into it as f runs 0 to 1.
//   curl: legs curled in under the belly (the Destroyer's pillars fold up beside it); splay: legs flung out flat; roll (+x up) and pitch (+ nose up)
//   about the ground under it (pz: the pitch pivot's z); lift: holds it on the ground after.
void corpse(inout vec3 v, inout vec3 n, float part, float pose, float seed, float f) {
	float r1 = hash1(seed * 91.7 + 1.3);
	float r2 = hash1(seed * 53.1 + 7.9);
	float r3 = hash1(seed * 17.3 + 3.1);
	float r4 = hash1(seed * 33.9 + 5.7);
	float sd = r4 < 0.5 ? -1.0 : 1.0; // which side it went over on
	float H = body_h;
	float curl = 0.0;
	float splay = 0.0;
	float roll = 0.0;
	float pitch = 0.0;
	float pz = 0.0;
	float lift = 0.0;
	float arm = 0.0; // Grappler: its arms swung up (+) or down (-) at the shoulder
	float sprawl = 0.0; // Grappler: its arms flung out sideways
	float lean = 0.0; // Grappler: its upper body slumped forward over the hips
	float twist = 0.0; // the body twisted along its length
	if (rig == 1) {
		// The Tank-class's live mesh dead (only its far boxes: its corpses are prebuilt meshes,
		// corpse_kind 4): squashed flat where it fell.
		v.y *= mix(1.0, 0.35, smoothstep(0.0, 1.0, f));
		yaw_about(v, n, vec2(0.0), (r1 - 0.5) * 1.2);
		return;
	}
	if (corpse_kind == 0) {
		if (pose < 0.5) { // flipped on its back, legs curled up
			roll = 3.14 * sd; curl = 1.0; lift = H * 0.78;
		} else if (pose < 1.5) { // slumped forward on its face, legs out
			pitch = -0.4; pz = -0.5 * H; splay = 0.8; lift = -H * 0.32;
		} else if (pose < 2.5) { // on its side
			roll = 1.57 * sd; curl = 0.55; lift = H * 0.55;
		} else if (pose < 3.5) { // twisted, sagged flat, legs splayed
			splay = 1.0; twist = 0.5 * sd; roll = 0.2 * sd; lift = -H * 0.45;
		} else { // half over on its side, propped on its legs
			roll = 0.85 * sd; curl = 0.3; lift = H * 0.12;
		}
		if (rig == 0 && (pose > 0.5 && pose < 1.5 || pose > 2.5 && pose < 3.5)) {
			// The Soldier-class stands tall on its round lower body: it goes over flat on its face,
			// or crumples sideways and twisted.
			pitch = -1.25; pz = 0.0; roll = pose > 2.5 ? 0.9 * sd : 0.0; splay = 0.0;
			lift = H * 0.12;
		}
	} else if (corpse_kind == 1) {
		if (pose < 0.5) { // pitched forward onto its rock clubs
			pitch = -0.85; pz = -0.2 * H; arm = 0.75; lean = 0.25; splay = 0.4; lift = -H * 0.1;
		} else if (pose < 1.5) { // toppled onto its side, clubs sprawled
			roll = 1.5 * sd; sprawl = 0.8; arm = -0.3; curl = 0.4; lift = H * 0.33;
		} else { // sunk to its knees, slumped over
			splay = 0.75; lean = 0.65; arm = -0.75; lift = -H * 0.2;
		}
	} else if (corpse_kind == 2) {
		if (pose < 0.5) { // nose-down, the frill's lip dug in, rump up
			curl = 1.0; pitch = -0.22; pz = -0.6 * H; lift = -H * 0.05;
		} else if (pose < 1.5) { // rolled onto its side, the frill standing up off the ground
			roll = 1.25 * sd; curl = 0.6; lift = H * 0.3;
		} else { // belly-down, legs splayed flat
			splay = 1.0; lift = -H * 0.28; pitch = 0.05;
		}
	} else {
		if (pose < 0.5) { // toppled over
			roll = 1.5 * sd; lift = H * 0.22; pitch = -0.2;
		} else { // collapsed on its legs
			splay = 1.0; lift = -H * 0.2; pitch = 0.15;
		}
	}
	// Every corpse its own way: tilted either way, turned, sunk a little into the ground.
	float jit = corpse_kind == 2 ? 0.2 : 0.3;
	roll += (r1 - 0.5) * 2.0 * jit;
	pitch += (r2 - 0.5) * 2.0 * jit;
	lift -= r3 * 0.07 * H;
	float yaw = (hash1(seed * 7.7 + 2.2) - 0.5) * 1.2;
	// The fall: the legs give, it tips over faster and faster, then the weight settles.
	float e = smoothstep(0.0, 1.0, f);
	float g = f * f;
	vec3 lw = leg_w(v, part);
	float side = v.x < 0.0 ? -1.0 : 1.0;
	if (lw.x >= 0.0) {
		float w = lw.x;
		float hy = lw.y;
		if (bound > 0.5) {
			// Curled: the pillar folds back up past the hip, the foot drawn in.
			v.y = mix(v.y, hy + (hy - v.y) * 0.55, curl * e);
			v.x -= side * curl * e * w * hy * 0.35;
		} else {
			// Curled: bent in under the belly, more at each joint down to the foot.
			roll_about(v, n, vec2(side * lw.z, hy), -side * curl * e * 1.9 * w);
		}
		// Splayed: the leg swings out flat at the hip's height, the foot reaching wide.
		v.y = mix(v.y, hy * (1.0 - 0.15 * w), splay * e * w);
		v.x += side * splay * e * w * hy * 0.7;
	} else if (rig == 2 && part > 0.5) {
		// The Grappler: slumped over its hips, the arms swung down or up and flung out.
		if (part > 1.5 && part < 3.5) {
			vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
			pitch_about(v, n, sh.yz, (0.42 + arm) * e);
			roll_about(v, n, sh.xy, side * sprawl * e);
		}
		if (part < 3.5) {
			pitch_about(v, n, g_waist, -lean * e);
		}
	}
	if (twist != 0.0) {
		yaw_about(v, n, vec2(0.0), twist * e * clamp(-v.z / (H * 0.6), -1.0, 1.0));
	}
	pitch_about(v, n, vec2(0.0, pz), pitch * g);
	roll_about(v, n, vec2(0.0), roll * g);
	yaw_about(v, n, vec2(0.0), yaw);
	v.y += lift * e;
}

// (E, the new look) A death played out on the live mesh before its prebuilt corpse takes over
// (Swarm swaps it in DEATH_T s after the fall: c["mvd"]): t seconds since it fell. A convulsive
// thrash that dies away (legs kicking, arms and claws flailing, the head whipping, the body
// jerking) while the legs give and it collapses into its kind's death pose (corpse()), curling
// up as it goes. All from its fall's time: nothing per frame on the CPU, however many die.
// A Tank-class corpse's own variety (corpse_kind 4, rig 1), w 0..1 of it: the v2's baked death blends
// toward it as it ends, so its corpse mesh takes over where the death left it.
void tank_dead_vary(inout vec3 v, inout vec3 n, float sd, float pose, float part, float w) {
	float r5 = hash1(sd * 13.7 + 9.1);
	float r6 = hash1(sd * 41.3 + 2.7);
	float cl = hash1(sd * 5.9 + 6.3) * 1.8 - 0.5;
	if (part > 9.5) {
		float lw = smoothstep(1.0, 4.0, length(v.xz));
		v.xz *= 1.0 - 0.3 * cl * lw * w;
		v.y += max(cl, 0.0) * lw * lw * 1.6 * w;
	}
	yaw_about(v, n, vec2(0.0), w * (hash1(sd * 19.3 + 1.1) - 0.5) * 1.6);
	if (pose > 3.5 && pose < 4.5) {  // (the sword's)
		yaw_about(v, n, vec2(0.0), w * (hash1(sd * 33.9 + 5.7) < 0.5 ? -0.8 : 0.8));
	}
	v.y *= mix(1.0, mix(0.78, 1.25, r5), w);
	v.xz *= mix(vec2(1.0), vec2(mix(0.92, 1.1, r6), mix(1.08, 0.94, r6)), w);
}

void dying(inout vec3 v, inout vec3 n, float part, float pose, float seed, float t) {
	float thr = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.4, 0.9, t));
	float cu = smoothstep(0.45, 1.0, t);
	float f = smoothstep(0.25, 0.95, t);
	float sp = TIME * 29.0 + seed * 61.0;  // (the spasms' clock)
	float side = v.x < 0.0 ? -1.0 : 1.0;
	float sd = hash1(seed * 33.9 + 5.7) < 0.5 ? -1.0 : 1.0;
	float H = body_h;
	vec3 lw = leg_w(v, part);
	if (rig == 1) {
		// The Tank-class: legs kicking wildly, the arms flailing, the jaw snapping; then it goes
		// down its own way (pose, from its id: TANK_DEATHS below), the stalk flopped.
		float lc = pose > 0.5 && pose < 1.5 ? -0.5 : 1.0;  // (the legs curled in; the belly-flop's flung out flat)
		if (part > 9.5) {
			float w = lw.x;
			float leg = part - 10.0;
			v.y += w * (thr * 0.8 * max(0.0, sin(sp + leg * 2.3 + side * 1.7)) + cu * 1.2 * lc);
			v.x -= side * w * cu * 1.0 * lc;
			v.z += w * thr * 0.55 * sin(sp * 0.8 + leg * 1.9 + side);
		} else if (part > 3.5 && part < 5.5) {
			if (part > 4.5) {
				pitch_about(v, n, tank_knuckle, -1.3 * max(thr, cu));
			}
			pitch_about(v, n, tank_shoulder.yz, thr * 1.0 * sin(sp * 0.7 + side * 2.0) + cu * 0.8);
		} else if (part > 1.5 && part < 2.5) {
			pitch_about(v, n, tank_jaw, -(0.75 * thr * (0.5 + 0.5 * sin(sp * 1.3)) + 0.4 * cu));
		} else if (part > 0.5 && part < 1.5) {
			yaw_about(v, n, vec2(0.0, -0.375), thr * 0.6 * sin(sp * 0.6));
			pitch_about(v, n, vec2(1.8, -0.375), -1.0 * cu);
		}
		roll_about(v, n, vec2(0.0, 1.45), thr * 0.14 * sin(sp * 0.9));
		// TANK_DEATHS (Swarm.CORPSE_POSES tank: 5), each ending low, near its corpse mesh's sprawl:
		float ff = f * f;
		if (pose < 0.5) {  // over on its side, either way
			roll_about(v, n, vec2(sd * 1.6, 0.0), -sd * 1.2 * ff);
			v.y -= 0.35 * f;
		} else if (pose < 1.5) {  // the legs give: a belly-flop, sagging flat where it stood
			v.y *= 1.0 - 0.5 * f;
		} else if (pose < 2.5) {  // pitched forward onto its face, the rump up, a little over
			pitch_about(v, n, vec2(0.0, -2.4), -0.55 * ff);
			roll_about(v, n, vec2(0.0), sd * 0.2 * ff);
			v.y -= 0.45 * f;
		} else if (pose < 3.5) {  // rearing back and slumping over backwards, belly to the sky
			pitch_about(v, n, vec2(0.0, 2.2), 0.5 * ff);
			roll_about(v, n, vec2(0.0), sd * 0.3 * ff);
			v.y -= 0.4 * f;
		} else {  // twisting round as it crumples, half over
			yaw_about(v, n, vec2(0.0), sd * 0.8 * f);
			roll_about(v, n, vec2(sd * 1.6, 0.0), -sd * 0.6 * ff);
			v.y -= 0.5 * f;
		}
		// (turning to the heading its corpse mesh lies at: the corpse's own yaw jitter, below)
		yaw_about(v, n, vec2(0.0), f * ((hash1(seed * 7.7 + 2.2) - 0.5) * 0.9 + (hash1(seed * 19.3 + 1.1) - 0.5) * 1.6));
		v.y *= 1.0 - 0.3 * smoothstep(0.55, 1.0, t);  // (sagging toward its corpse mesh's sprawl, swapped in at DEATH_T)
		return;
	}
	if (lw.x >= 0.0 && !(rig == 0 && part > 0.5)) {
		float w = lw.x;
		if (bound > 0.5) {
			// The Destroyer's pillars paddling at nothing.
			pitch_about(v, n, part < 1.5 ? fore_pivot : hind_pivot, thr * 0.45 * sin(sp * 0.45 + side * 2.0 + part * 1.3));
		} else {
			// Kicking, then curling in under it.
			v.z += w * thr * 0.22 * lw.y * sin(sp + side * 2.1 + v.z * 3.0);
			v.y += w * thr * 0.25 * lw.y * max(0.0, sin(sp * 0.9 + side * 1.3 + v.z * 2.0));
			roll_about(v, n, vec2(side * lw.z, lw.y), -side * cu * 0.9 * w);
		}
	} else if (rig == 2 && part > 1.5 && part < 3.5) {
		// The Grappler-class's claws flailing.
		vec3 sh = vec3(side * g_shoulder.x, g_shoulder.y, g_shoulder.z);
		pitch_about(v, n, sh.yz, thr * 0.7 * sin(sp * 0.45 + side * 2.0));
		yaw_about(v, n, sh.xz, thr * 0.3 * side * sin(sp * 0.5 + 1.0));
	} else if (rig == 2 && part > 3.5) {
		yaw_about(v, n, vec2(0.0, g_abd.x), thr * 0.35 * sin(sp * 0.3) * clamp((v.z - g_abd.x) / g_abd.y, 0.0, 1.0));
	} else if (rig == 0 && skin_kind == 2 && part > 0.5) {
		if (part < 1.5) {
			// The Warrior-class's stalk-head whipping about, then flopped.
			float w = clamp((v.y - w_neck.x + 0.05) / 0.5, 0.0, 1.0);
			pitch_about(v, n, w_neck, w * (thr * 0.7 * sin(sp * 0.8) - cu * 0.9));
			yaw_about(v, n, vec2(0.0, w_neck.y), w * thr * 0.6 * sin(sp * 0.55));
		} else {
			// Its long arms flailing.
			vec3 sh = vec3(side * w_shoulder.x, w_shoulder.y, w_shoulder.z);
			pitch_about(v, n, sh.yz, thr * 1.1 * sin(sp * 0.6 + side * 2.4) + cu * 0.5);
		}
	}
	// The body jerking.
	roll_about(v, n, vec2(0.0, H * 0.4), thr * 0.1 * sin(sp * 0.9));
	pitch_about(v, n, vec2(H * 0.4, 0.0), thr * 0.06 * sin(sp * 0.7 + 1.0));
	corpse(v, n, part, pose, seed, f);
}

void vertex() {
	vq = vec4(-1.0, 0.0, 0.0, 0.0);
	bool lod_box = UV2.y < -0.5;
	lod_v = vec2(0.0, lod_box ? 1.0 : 0.0);
	bool lod_drop = lod_box;
	if (lod_band.x > 0.0) {
		vec3 lo = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		lod_v.x = clamp((length(lo.xz - CAMERA_POSITION_WORLD.xz) - lod_band.x) / lod_band.y + 0.5, 0.0, 1.0);
		lod_drop = lod_box ? lod_v.x <= 0.0 : lod_v.x >= 1.0;
	}
	if (lod_drop) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
	vec3 inst = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 held = vec3(0.0);  // (breach_clear: the shove, in the mesh's own frame, added at the end)
	if (breach_clear.w > 0.0 && INSTANCE_CUSTOM.x < 0.5 && cling < 0.5) {
		vec2 dxz = inst.xz - breach_clear.xz;
		float dl = length(dxz);
		float w2 = breach_clear.w * CLEAR_OUT;
		if (dl < w2) {  // (flat distance only: an instance's own y isn't its height, the terrain gives that)
			vec2 push = (dl > 0.01 ? dxz / dl : vec2(1.0, 0.0)) * (breach_clear.w * (1.0 - dl / w2));
			mat3 mb = mat3(MODEL_MATRIX);
			held = transpose(mb) * vec3(push.x, 0.0, push.y) / dot(mb[0], mb[0]);
			inst.xz += push;
		}
	}
	float h = own_ground > 0.5 ? inst.y : terrain_height(inst.xz + origin_xz);
	// Per-instance variety (BetaMeshes builds them asymmetric): half the living are drawn mirrored,
	// left for right, by their id. Not the Grappler-class (a claw shot off is sided) nor the
	// clingers. (The normal is mirrored with it: lit per vertex, so the flipped winding doesn't matter.)
	float mir = 0.0;
	if (INSTANCE_CUSTOM.x < 0.5 && cling < 0.5 && rig != 2 && hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) {
		VERTEX.x = -VERTEX.x;
		NORMAL.x = -NORMAL.x;
		mir = 1.0;
	}
	tv2 = vec3(CUSTOM0.xy, CUSTOM0.w);
	tex_on = ((tank_v2 > 0.5 || laser_v2 > 0.5 || soldier_v2 > 0.5 || g_tex > 0.5 || d_tex > 0.5) && CUSTOM0.x + CUSTOM0.y > 0.0 && CUSTOM0.w < 0.5) ? 1.0 : 0.0;  // (the far block: no uv; gore: its colour)
	lglow = 0.0;
	float rw = CUSTOM0.z;
	bool tvat = tank_v2 > 0.5 && vat_vertex(UV2);
	vcol = pow(COLOR.rgb, vec3(2.2));
	eye_red = vcol.r > 0.8 && vcol.g < 0.1 ? 1.0 : 0.0;
	chitin = step(COLOR.a, 0.75);
	wound = step(COLOR.a, 0.3);
	dpos = vec4(VERTEX, UV.y);
	dnrm = NORMAL;
	{
		// The new look's per-vertex masks (rest pose): thin parts, mud, blood; the individual.
		float part = UV.x;
		vec3 lw = leg_w(VERTEX, part);
		float thin = lw.x >= 0.0 ? 0.45 + 0.55 * lw.x : 0.0;
		if (rig == 1 && part > 3.5 && part < 5.5) {
			thin = 0.55 + 0.4 * step(4.5, part);  // the arms, the fingers
		} else if (rig == 2 && part > 4.5 && part < 5.5) {
			thin = 1.0;  // the ovipositor
		} else if (skin_kind == 2) {
			thin = max(thin, 0.4);  // the Soldier-class: thin all over
		} else if (skin_kind == 4 || skin_kind == 3) {
			thin *= skin_kind == 4 ? 0.0 : 0.4;  // (the big kinds' legs are pillars: no light through them)
		}

		vec3 md = VERTEX - mouth_at.xyz;
		md.y *= md.y < 0.0 ? 0.45 : 2.6;  // (it runs down the chin)
		float bl = mouth_at.w > 0.0 ? 1.0 - smoothstep(0.3 * mouth_at.w, mouth_at.w, length(md)) : 0.0;
		if (rig == 1 && part > 4.5 && part < 5.5) {
			bl = max(bl, 0.3);  // the fingers
		} else if (rig == 2 && part > 2.5 && part < 3.5) {
			bl = max(bl, 0.3 * smoothstep(-6.0, -14.0, VERTEX.z));  // the club and scythe's ends
		}
		float id = INSTANCE_CUSTOM.x > 0.5 ? INSTANCE_CUSTOM.y * 37.0 : (cling > 0.5 ? float(INSTANCE_ID) + cling_ph * 91.0 : INSTANCE_CUSTOM.w);
		// (mud: only up the Soldier-class's long shins and fingers (BetaMeshes.warrior), less on
		// the Tank-class's human hands)
		float mud = (1.0 - smoothstep(0.0, body_h * (skin_kind == 5 ? 0.16 : (skin_kind == 2 ? 0.14 : 0.24)), VERTEX.y)) * (rig == 1 && part > 3.5 && part < 5.5 ? 0.55 : 1.0) * (skin_kind == 2 ? 0.7 : 1.0);
		skn = beta_plain > 0.5 ? vec4(thin, 0.0, 0.0, 0.5) : vec4(thin, mud, bl, hash1(id * 0.731 + 4.21));
		float wq = solo_w != 0.0 ? solo_w : INSTANCE_CUSTOM.w;
		int qc = (cling > 0.5 && solo_w == 0.0) ? -1 : vq_code(wq);
		if (qc >= 0 && beta_plain < 0.5) {
			vq = vec4(float(qc & 7) / 7.0, float((qc >> 3) & 1), float((qc >> 6) & 7), hash1(floor(wq) * 0.377 + 1.7));
		}

	}
	dead = INSTANCE_CUSTOM.x;
	dead_k = vec2(0.0);
	xfade = vec2(0.0);
	if (dead > 0.5) {
		float da = INSTANCE_CUSTOM.z > 0.5 ? mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP) : 1e6;
		dead_k = vec2(smoothstep(0.15, DEAD_FADE_T * 0.8, da), smoothstep(DEAD_FADE_T * 0.3, DEAD_FADE_T, da));
	}
	if (dead < 0.5 && laser_v2 > 0.5) {
		float lk_;
		float lf_;
		laser_fire(INSTANCE_CUSTOM.x, beta_t, lk_, lf_, lglow);  // (the eyes' flare: every mesh of it, the far block too)
	}
	if (dead > 0.5) {
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		float f = 1.0;
		if (INSTANCE_CUSTOM.z > 0.5) {
			f = clamp(mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP) / FALL_T, 0.0, 1.0);
		}
		if (corpse_kind == 4 && (skin_kind == 4 || (skin_kind == 3 && g_vat > 0.5)) && vat_vertex(UV2)) {
			// The Destroyer's corpse (BetaMeshes.destroyer_dead: the death's last frame, damaged).
			// Normally it's swapped in settled, the death played out on the live mesh (below);
			// laid down still falling (z > 0: no new look's live death) the VAT's death plays on it,
			// each vertex at its anchor's (UV2.x) place in the death plus its offset from it at the
			// end, so the wounds and stumps ride along. Mirrored as the living one was (by its id,
			// w), sized as it was (size_j); draped on the ground.
			float age = INSTANCE_CUSTOM.z > 0.5 ? mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP) : 1e6;
			float pr = clamp(age / d_vat_t.y, 0.0, 1.0);
			if (pr < 1.0) {
				int vi = int(UV2.x + 0.5);
				int dc = skin_kind == 3 ? g_death_cyc(INSTANCE_CUSTOM.x) : int(d_vat_cyc2.z);
				vec3 pa = vec3(0.0);
				vec3 na = vec3(0.0);
				vec3 pf = vec3(0.0);
				vec3 nf = vec3(0.0);
				vat_add(dc, pr, vi, 1.0, pa, na);
				vat_add(dc, 1.0, vi, 1.0, pf, nf);
				v = VERTEX + pa - pf;
				n = normalize(na);
			}
			if (rig != 2 && hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) {
				v.x = -v.x;
				n.x = -n.x;
			}
			v *= size_j(INSTANCE_CUSTOM.w);
			vec3 wv = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
			v.y += ((own_ground > 0.5 ? h : terrain_height(wv.xz + origin_xz)) - h) * smoothstep(0.2, 0.9, pr);
		} else if (corpse_kind == 4 && rig == 1 && tank_v2 > 0.5 && CUSTOM0.z > 1.5 && CUSTOM0.z < 2.5 && INSTANCE_CUSTOM.z < 0.5) {
			v = vec3(0.0);  // (a settled v2 Tank-class corpse's lost parts: dissolved (xfade below), nothing to draw or work out)
		} else if (corpse_kind == 4) {
			// A prebuilt corpse (BetaMeshes.tank_dead...): already lying flat and in pieces. It slumps
			// down into it over the fall, then lies draped over the ground's slope (each vertex on
			// the ground under it). Mirrored or not and turned a little by its seed (each variant
			// comes out as several).
			float sd = abs(INSTANCE_CUSTOM.y);  // (y < 0: never mirrored, Swarm._corpse: an arm shot off stays on its side)
			if (INSTANCE_CUSTOM.y >= 0.0 && hash1(sd * 23.1 + 4.4) < 0.5) {
				v.x = -v.x;
				n.x = -n.x;
			}
			yaw_about(v, n, vec2(0.0), (hash1(sd * 7.7 + 2.2) - 0.5) * 0.9);
			if (rig == 1) {
				// The Tank-class's: each its own (its few meshes, mirrored, come out as many): heaped or
				// flattened, broader or longer, legs curled up like a dead spider's or flung out flat;
				// turned as its death went. The v2's: just swapped in from its baked death (which
				// ends in this pose, already turned this way: tank_dead_vary), nothing left to sink.
				tank_dead_vary(v, n, sd, floor(INSTANCE_CUSTOM.x - 0.5), UV.x, 1.0);
				if (tank_v2 > 0.5) {
					v *= size_j(INSTANCE_CUSTOM.w);  // (sized as its dying body was: without it the corpse came in a fifth smaller, the swap a jolt)
				}
				if (!(tank_v2 > 0.5)) {
					float ag = INSTANCE_CUSTOM.z > 0.5 ? mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP) : 1e6;
					v.y *= 1.0 + 0.5 * beta_look * (1.0 - smoothstep(DEATH_T, DEATH_T + 0.5, ag));
				}
			}
			if (!(rig == 1 && tank_v2 > 0.5)) {
				v.y *= mix(2.0, 1.0, smoothstep(0.0, 1.0, f));
			}
			vec3 wv = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
			v.y += (own_ground > 0.5 ? h : terrain_height(wv.xz + origin_xz)) - h;
			if (rig == 1 && tank_v2 > 0.5 && CUSTOM0.z > 1.5) {
				// (the swap from its dying body: the parts it lost dissolve out, its stumps, bone and gore in, over
				// CORPSE_XF_T from the swap; then the lost parts fold to a point: nothing left to draw)
				float xa = INSTANCE_CUSTOM.z > 0.5 ? mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP) : 1e6;
				float xk = smoothstep(DEATH_T, DEATH_T + CORPSE_XF_T, xa);
				xfade = vec2(CUSTOM0.z > 2.5 ? -1.0 : 1.0, xk);
				if (CUSTOM0.z < 2.5 && xk >= 1.0) {
					v = vec3(0.0);
				}
			}
		} else if ((skin_kind == 4 || (skin_kind == 3 && g_vat > 0.5)) && INSTANCE_CUSTOM.z > 0.5 && vat_vertex(UV2)) {
			// The Blender Destroyer dying on its live mesh: the VAT's baked death (stagger,
			// collapse, thrash) for d_vat_t.y s from its fall, ending in the pose its corpse mesh
			// (BetaMeshes.destroyer_dead: that last frame, damaged) takes over in (Swarm
			// _falling_d). Mirrored and sized as it was alive, draped on the ground as it goes down.
			float ft = mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP);
			float pr = clamp(ft / d_vat_t.y, 0.0, 1.0);
			vec3 pa = vec3(0.0);
			vec3 na = vec3(0.0);
			vat_add(skin_kind == 3 ? g_death_cyc(INSTANCE_CUSTOM.x) : int(d_vat_cyc2.z), pr, int(UV2.x + 0.5), 1.0, pa, na);
			v = pa;
			n = normalize(na);
			if (rig != 2 && hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) {
				v.x = -v.x;
				n.x = -n.x;
			}
			v *= size_j(INSTANCE_CUSTOM.w);
			vec3 wv = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
			v.y += ((own_ground > 0.5 ? h : terrain_height(wv.xz + origin_xz)) - h) * smoothstep(0.2, 0.9, pr);
		} else if (beta_look > 0.5 && INSTANCE_CUSTOM.z > 0.5) {
			// (E) Dying on the live mesh (mirrored and sized as it was alive), DEATH_T s.
			if (rig != 2 && hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) {
				v.x = -v.x;
				n.x = -n.x;
			}
			float ft = mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP);
			if (tank_v2 > 0.5 && rig == 1 && vat_vertex(UV2)) {
				// (the Tank-class v2: the baked death its corpse lies at the end of (tank_death_cyc),
				// mirrored and turned as that corpse lies (corpse_kind 4 above), so it never snaps)
				float pz = floor(INSTANCE_CUSTOM.x - 0.5);
				float u = min(ft, DEATH_T) / DEATH_T;
				int dc = tank_death_cyc(pz);
				tank_vat(int(UV2.x + 0.5), dc, u, dc, u, 0.0, 0.0, v, n);
				float sdv = abs(INSTANCE_CUSTOM.y);
				if (INSTANCE_CUSTOM.y >= 0.0 && hash1(sdv * 23.1 + 4.4) < 0.5) {
					v.x = -v.x;
					n.x = -n.x;
				}
				float wv = smoothstep(0.45, 1.0, u);
				yaw_about(v, n, vec2(0.0), wv * (hash1(sdv * 7.7 + 2.2) - 0.5) * 0.9);
				tank_dead_vary(v, n, sdv, pz, UV.x, wv);
			} else if ((laser_v2 > 0.5 || soldier_v2 > 0.5) && vat_vertex(UV2)) {
				// (the Laser-class v2: its baked death, collapsing onto its back, the eyes going dull;
				// the Soldier-class v2: its spasm, the torso flopping forward over the abdomen, curling)
				vec3 p = vec3(0.0);
				vec3 nn = vec3(0.0);
				vat_add(laser_v2 > 0.5 ? LV_DEATH : SV_DEATH, min(ft, DEATH_T) / DEATH_T, int(UV2.x + 0.5), 1.0, p, nn);
				float mx = (hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) ? -1.0 : 1.0;
				v = p * vec3(mx, 1.0, 1.0);
				n = normalize(nn) * vec3(mx, 1.0, 1.0);
			} else {
				dying(v, n, UV.x, floor(INSTANCE_CUSTOM.x - 0.5), INSTANCE_CUSTOM.y, min(ft, DEATH_T));
			}
			v *= size_j(INSTANCE_CUSTOM.w);
		} else {
			corpse(v, n, UV.x, floor(INSTANCE_CUSTOM.x - 0.5), INSTANCE_CUSTOM.y, f);
			v *= kind_k;
		}
		VERTEX = v;
		NORMAL = n;
	} else if (bound > 0.5) {
		float z = INSTANCE_CUSTOM.z;
		float ph = hash1(INSTANCE_CUSTOM.w) * 6.2831;
		float spd = 0.0;
		float th = 0.0;
		if (z == 0.0) {
			spd = drift_speed;
			th = TIME * stride_rate(spd) + ph;
		} else if (z > 0.0) {
			spd = floor(z / 8.0);
			th = TIME * stride_rate(spd) + (z - spd * 8.0);
		}
		float lk = step(0.5, beta_look);
		float th_v = th;  // (the VAT's stride phase: as Swarm's footfalls count it, no wobble)
		th += lk * 0.3 * sin(TIME * 1.3 + ph);  // (the new look: an uneven, labouring stride)
		// (E, the new look) The charge's wind-up (z = -2 - beta_t at its start, Swarm._d_wind):
		// head down, crest driven forward, sunk low on its haunches, the forefeet pawing and digging
		// in, a shiver through it; it launches into the gallop's push from there (D_WIND_T).
		float wnd = 0.0;
		float wt = 0.0;
		if (z < -1.5) {
			wt = mod(beta_t - (-z - 2.0) + BETA_WRAP, BETA_WRAP);
			wnd = lk * smoothstep(0.0, 0.22, wt) * (1.0 - smoothstep(D_WIND_T + 0.4, D_WIND_T + 0.8, wt));
		}
		// The rest of its motion (Swarm._d_gait: x = -(1 + a + 128 t + 8192 h) while alive): its
		// acceleration (m/s2), turn rate (rad/s, + to its left) and a hit's flinch (age, s).
		float acc = 0.0;
		float trn = 0.0;
		float hit_a = -1.0;
		float hit_big = 0.0;
		if (INSTANCE_CUSTOM.x < -0.5) {
			float m = floor(-INSTANCE_CUSTOM.x - 0.5);
			acc = (mod(m, 128.0) - 48.0) * 0.5;
			trn = (mod(floor(m / 128.0), 64.0) - 32.0) * 0.0174533;
			float hb = floor(m / 8192.0);
			if (hb > 255.5) {
				hit_big = 1.0;  // (the 120 mm: a stagger, its legs buckling, Swarm._d_flinch)
				hb -= 255.0;
			}
			if (hb > 0.5) {
				hit_a = mod(floor(beta_t * 20.0) - (hb - 1.0), 255.0) / 20.0;
			}
		}
		float k = clamp(spd / top_speed, 0.0, 1.0);
		// The stride's size: nothing standing, growing smoothly through the walk (no snap off the
		// mark), the full bound at the top.
		float amp = smoothstep(0.0, 9.0, spd) * mix(0.3, 1.0, pow(k, 0.8));
		float g = smoothstep(12.0, 30.0, spd);  // a trot (diagonal pairs) .. the bounding gallop
		float push = clamp(acc / 16.0, 0.0, 1.0);  // driving off the mark
		float brk = clamp(-acc / 4.5, 0.0, 1.0) * smoothstep(4.0, 20.0, spd);  // bleeding speed off: the skid
		float lat = clamp(spd * trn, -6.0, 6.0);  // its sideways acceleration in a turn (m/s2, + to its left)
		float idle = (1.0 - smoothstep(0.0, 3.0, spd)) * (1.0 - wnd);
		if (vat_vertex(UV2)) {
			// The Blender model's baked cycles (d_vat_*), blended by its state.
			int vi = int(UV2.x + 0.5);
			float u = th_v / 6.2831853;
			float wtr = smoothstep(7.0, 13.0, spd);  // walk .. trot
			float wg = smoothstep(20.0, 30.0, spd);  // trot .. gallop
			float w_idle = 1.0 - smoothstep(0.0, 3.0, spd);
			float w_skid = brk * 0.9 * (1.0 - w_idle);
			// The wind-up (z < -1.5, Swarm._d_wind: wt its age) its baked cycle; off the mark the
			// launch carries on out of its coiled last frame while it gathers its first few m/s
			// (push: the acceleration), so there's no pop into the run.
			float w_wind = 0.0;
			float wa = d_vat_t.x;
			if (z < -1.5) {
				wa = wt;
				w_wind = 1.0 - smoothstep(d_vat_t.x, d_vat_t.x + 0.5, wt);
			} else {
				w_wind = push * (1.0 - smoothstep(0.5, 9.0, spd));
			}
			float rest = 1.0 - w_wind;
			float wl = rest * (1.0 - w_idle) * (1.0 - w_skid);
			vec3 p = vec3(0.0);
			vec3 nn = vec3(0.0);
			float w = rest * w_idle;
			if (w > 0.002) {
				vat_add(int(d_vat_cyc.x), TIME / d_vat_t.z + ph * 0.159, vi, w, p, nn);
			}
			w = wl * (1.0 - wtr);
			if (w > 0.002) {
				vat_add(int(d_vat_cyc.y), u, vi, w, p, nn);
			}
			w = wl * wtr * (1.0 - wg);
			if (w > 0.002) {
				vat_add(int(d_vat_cyc.z), u, vi, w, p, nn);
			}
			w = wl * wg;
			if (w > 0.002) {
				vat_add(int(d_vat_cyc.w), u, vi, w, p, nn);
			}
			w = rest * (1.0 - w_idle) * w_skid;
			if (w > 0.002) {
				vat_add(int(d_vat_cyc2.y), TIME / d_vat_t.w + ph * 0.159, vi, w, p, nn);
			}
			if (w_wind > 0.002) {
				vat_add(int(d_vat_cyc2.x), wa / d_vat_t.x, vi, w_wind, p, nn);
			}
			vec3 v = p;
			vec3 n = normalize(nn);
			if (hash1(INSTANCE_CUSTOM.w * 1.37 + 0.71) < 0.5) {  // (mirrored, as the rest pose above)
				v.x = -v.x;
				n.x = -n.x;
			}
			float body_w = UV.x > 0.5 ? 0.35 : 1.0;
			// (the new look) Stood still, the crest's plates shudder now and then.
			float chit = step(COLOR.a, 0.75);
			float burst = pow(max(0.0, sin(TIME * 0.8 + ph * 2.0)), 6.0);
			// (out from the body's long axis, a function of position alone: every vertex at one
			// point moves as one. Along each vertex's own normal the flat-shaded facets, the inner
			// faces and the rims all moved different ways: the plates cracked open and crossed.)
			vec3 sdir = normalize(vec3(v.x, v.y - 8.0, 0.0) + vec3(0.0, 1e-3, 0.0));
			v += sdir * lk * chit * w_idle * 0.08 * burst * sin(TIME * 41.0 + v.x * 0.7 + v.z * 0.5);
			// A flinch: hit where it hurts, it jerks its head up and hunches, a shudder down its length.
			if (hit_a >= 0.0 && hit_a < 0.8) {
				float e = exp(-hit_a * 6.0) * (1.0 - exp(-hit_a * 40.0));
				pitch_about(v, n, body_pivot, 0.05 * e);
				v.y -= 0.35 * e * body_w;
				v.x += 0.18 * e * sin(hit_a * 45.0 + v.z * 0.35) * body_w;
			}
			// The 120 mm: it staggers, the legs buckling under it (the feet planted: by height), lurching.
			if (hit_big > 0.5 && hit_a >= 0.0 && hit_a < 1.7) {
				float sg = smoothstep(0.0, 0.14, hit_a) * (1.0 - smoothstep(0.45, 1.65, hit_a));
				float up = clamp(v.y / 6.0, 0.0, 1.0);
				v.y -= 1.8 * sg * up;
				v.x += 1.1 * sg * sin(hit_a * 7.0) * up;
			v.z += 1.8 * sg * (0.4 + 0.6 * up);  // (shoved back on its heels)
				roll_about(v, n, vec2(0.0, 2.0), 0.05 * sg * sin(hit_a * 7.0 + 1.0));
			}
			// Banked into a turn, crabbing a little; off the mark it drives low (the push).
			roll_about(v, n, vec2(0.0, 2.0), clamp(lat * 0.022, -0.13, 0.13));
			yaw_about(v, n, vec2(0.0, 0.0), clamp(lat * 0.012, -0.07, 0.07));
			pitch_about(v, n, body_pivot, -0.05 * push * rest);
			v.y -= 0.5 * push * body_w * rest;
			VERTEX = v * size_j(INSTANCE_CUSTOM.w) * prop_j(INSTANCE_CUSTOM.w);
			NORMAL = n;
			VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);
		} else {
		// The new look's charge: the full gallop heavier and more powerful (gp: 0 in the walk and
		// trot, growing into the bound); each one's stride its own size (sj).
		float gp = lk * g * amp;
		float sj = 1.0 + lk * 0.12 * (hash1(ph * 5.3 + 0.7) - 0.5);
		float chit_d = step(COLOR.a, 0.75);
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		float part = UV.x;
		float side = v.x < 0.0 ? -1.0 : 1.0;
		float dw = 0.0;  // a leg's weight down to the foot (0: the body)
		if (part > 0.5) {
			// The legs. A trot's diagonal pairs (left and right half a stride apart, each foreleg
			// with the opposite hind) blend into the bound (hind pair leads, the forelegs follow,
			// each pair together but for a touch of stagger); a foot lifts and the knee folds as it
			// swings forward, and drives back flat on the ground.
			bool fore = part < 1.5;
			vec2 pv = fore ? fore_pivot : hind_pivot;
			float lp = th + side * mix(1.5708, 0.14, g) - (fore ? mix(3.1416, 1.9, g) : 0.0);
			float down = clamp((pv.x - v.y) / pv.x, 0.0, 1.0);
			dw = down;
			float la = amp * (1.0 - 0.55 * brk);  // (skidding: the legs braced stiff, short steps)
			v.y += la * mix(0.8, 1.4, g) * (1.0 + 0.35 * gp) * sj * max(0.0, cos(lp)) * down * down;
			// (the charge: reaching further out and driving further back)
			float sw = la * (fore ? 0.42 : 0.58 * (1.0 + 0.35 * push)) * mix(0.7, 1.0, g) * (1.0 + 0.3 * gp) * sj * sin(lp);
			// The skid: the forelegs thrown out ahead and dug in, juddering; the hind ones under it.
			float brace = brk * (fore ? 0.34 + 0.035 * sin(TIME * 31.0 + ph + side) : 0.12);
			// Stood still: now and then one foot lifted and set down again, shifting its weight.
			float shuffle = idle * pow(max(0.0, sin(TIME * 0.45 + ph + (fore ? 0.0 : 2.1) + side * 1.3)), 24.0);
			v.y += shuffle * 0.9 * down * down;
			// (the wind-up) The forefeet pawing at the ground, lifted and raked back, one then the
			// other; the hind legs set back, braced to drive.
			float paw = fore ? pow(max(0.0, sin(wt * 11.0 + (side > 0.0 ? 0.0 : 3.1416))), 2.0) : 0.0;
			v.y += wnd * paw * 1.1 * down * down;
			pitch_about(v, n, pv, sw + brace + shuffle * 0.1 + wnd * (fore ? 0.22 * paw - 0.1 : -0.16));
		} else {
			// The frill and head: a nod that trails the bound (the weight of the armour), a look
			// about while it stands; the armour plates (vertex alpha 0.5) lag the body's heave.
			float fw = smoothstep(-4.5, -9.0, v.z);
			float nod = amp * (g * 0.06 * sin(th - 0.6) + (1.0 - g) * 0.025 * sin(2.0 * th - 0.5)) + idle * 0.02 * sin(TIME * 0.6 + ph);
			pitch_about(v, n, vec2(9.0, -6.0), (nod + gp * 0.06 * sin(th - 0.6)) * fw);
			// (the charge) The crest driven forward with each bound and dipping as the forelegs land.
			v.z -= fw * gp * 0.7 * (0.5 + 0.5 * sin(th - 0.3));
			v.y -= fw * gp * 0.6 * max(0.0, sin(th - 1.9));
			// (the wind-up) The crest thrust forward and down, the head low behind it, swinging.
			v.z -= fw * wnd * 1.6;
			v.y -= fw * wnd * (1.3 + 0.2 * sin(wt * 7.0));
			yaw_about(v, n, vec2(0.0, -6.0), fw * wnd * 0.04 * sin(wt * 5.0 + ph));
			yaw_about(v, n, vec2(0.0, -6.0), fw * (clamp(trn * 0.4, -0.1, 0.1) + idle * 0.06 * sin(TIME * 0.23 + ph * 2.0)));
			float chit = step(COLOR.a, 0.75);
			v.y += chit * amp * g * 0.28 * (sin(th - 1.75) - sin(th - 1.2));
			// (the new look) Stood still, the crest shudders now and then; the flesh lobes breathe.
			float burst = pow(max(0.0, sin(TIME * 0.8 + ph * 2.0)), 6.0);
			v += n * lk * (chit * idle * 0.08 * burst * sin(TIME * 41.0 + v.x * 0.7 + v.z * 0.5)
				+ (1.0 - chit) * 0.12 * (0.5 + 0.5 * sin(TIME * 1.1 + ph + v.z * 0.15)));
			// The haunches and tail: swaying with the trot's pushes, bobbing a beat behind the bound,
			// swung out wide in a turn.
			float rw = smoothstep(4.0, 15.0, v.z);
			rw *= rw;
			v.x += rw * (amp * (0.55 * (1.0 - g) + 0.25 * g) * sin(th + 0.6) + clamp(lat * 0.22, -1.3, 1.3));
			v.y += rw * amp * g * 0.4 * sin(th - 2.1);
		}
		// A flinch: hit where it hurts, it jerks its head up and hunches, a shudder running
		// down its length and through the plates.
		if (hit_a >= 0.0 && hit_a < 0.8) {
			float e = exp(-hit_a * 6.0) * (1.0 - exp(-hit_a * 40.0));
			pitch_about(v, n, body_pivot, 0.05 * e);
			v.y -= 0.35 * e * (1.0 - dw);
			v.x += 0.18 * e * sin(hit_a * 45.0 + v.z * 0.35) * (1.0 - dw);
		}
		if (hit_big > 0.5 && hit_a >= 0.0 && hit_a < 1.7) {
			float sg = smoothstep(0.0, 0.14, hit_a) * (1.0 - smoothstep(0.45, 1.65, hit_a));
			float up = clamp(v.y / 6.0, 0.0, 1.0);
			v.y -= 1.8 * sg * up;
			v.x += 1.1 * sg * sin(hit_a * 7.0) * up;
			v.z += 1.8 * sg * (0.4 + 0.6 * up);  // (shoved back on its heels)
			roll_about(v, n, vec2(0.0, 2.0), 0.05 * sg * sin(hit_a * 7.0 + 1.0));
		}
		// The body: in the bound nose down as the hind legs drive, up as the forelegs plant and the
		// hind legs swing through under it, then off the ground and rising (the suspension); in the
		// trot a lighter bob each push and a roll onto the planted pair.
		pitch_about(v, n, body_pivot, amp * (g * 0.19 * cos(th + 0.4) + (1.0 - g) * 0.025 * cos(2.0 * th)));
		v.y += amp * g * (2.0 * (0.5 + 0.5 * sin(th - 1.2)) - 0.5) + amp * (1.0 - g) * (0.4 * (0.5 + 0.5 * cos(2.0 * th)) - 0.1);
		roll_about(v, n, vec2(0.0, 2.0), amp * (1.0 - g) * 0.03 * sin(th));
		// The chest takes the forelegs' landing: it sinks as they plant, then rebounds.
		v.y -= amp * g * 0.6 * max(0.0, sin(th - 1.9)) * clamp(-v.z * 0.07, 0.0, 1.0);
		// The charge: a bigger surge and pitch, and the weight coming down hard: the chest and then
		// the haunches compress on each landing, a shiver running through the flesh.
		pitch_about(v, n, body_pivot, gp * 0.07 * cos(th + 0.4));
		v.y += gp * (0.7 * (0.5 + 0.5 * sin(th - 1.2)) - 0.3);
		float land_f = max(0.0, sin(th - 1.9));
		float land_h = max(0.0, cos(th - 1.6));
		v.y -= gp * (0.5 * land_f * land_f * clamp(-v.z * 0.07, 0.0, 1.0) + 0.4 * land_h * land_h * clamp(v.z * 0.07, 0.0, 1.0)) * (1.0 - dw);
		v += n * gp * 0.1 * pow(land_f, 4.0) * sin(TIME * 38.0 + v.z * 0.6) * (1.0 - chit_d) * (1.0 - dw);

		// (the wind-up) Sunk low, nose down, rocking on its haunches, a shiver through the flesh.
		pitch_about(v, n, body_pivot, -wnd * (0.13 + 0.03 * sin(wt * 7.0)));
		v.y -= wnd * 1.5 * (1.0 - dw);
		v.x += wnd * 0.07 * sin(TIME * 43.0 + v.z * 0.5) * (1.0 - dw) * (1.0 - chit_d);
		// Off the mark it drives low and nose down; bleeding speed off it sits back on its
		// haunches, nose up (the forelegs braced out ahead, above). Stood still, it breathes
		// and shifts its weight from side to side.
		pitch_about(v, n, body_pivot, -0.085 * push + 0.07 * brk);
		v.y -= (0.9 * push + 0.4 * brk) * (1.0 - dw);
		v.y += idle * 0.14 * sin(TIME * 0.9 + ph) * (1.0 - dw);
		roll_about(v, n, vec2(0.0, 0.0), idle * 0.022 * sin(TIME * 0.31 + ph));
		// Banked into a turn, crabbing a little (the rear swung out, above).
		roll_about(v, n, vec2(0.0, 2.0), clamp(lat * 0.022, -0.13, 0.13));
		yaw_about(v, n, vec2(0.0, 0.0), clamp(lat * 0.012, -0.07, 0.07));
		VERTEX = v * size_j(INSTANCE_CUSTOM.w) * prop_j(INSTANCE_CUSTOM.w);
		NORMAL = n;
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // (y < 0: the wind-up's code, for the VAT)
		}
	} else if (cling > 0.5) {
		// Clinging to a TSF (a plain MeshInstance3D or the allies' MultiMesh): no ground under it.
		dead = 0.0;
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		if (tvat && (limp > 0.5 || munch > 0.5)) {
			// The v2 Tank-class from its VAT: killed in the air, curled up dead (the death's last
			// frame); eating the hull on its own clock (the same sum as tank_munch / BetaMeshes.chew_s).
			int vi = int(UV2.x + 0.5);
			if (limp > 0.5) {
				dead = 1.0;
				dead_k = vec2(1.0);
				tank_vat(vi, TV_DEATH, 1.0, TV_DEATH, 1.0, 0.0, 0.0, v, n);
			} else {
				float ph = fract(cling_ph + float(INSTANCE_ID) * 0.618);
				float s = fract(mod(beta_t, 128.0) * (75.0 + floor(ph * 25.0)) / 128.0 + ph);
				int cy = cling_pose > 0 ? TV_CLING_FLAT + cling_pose - 1 : TV_CLING;
				tank_vat(vi, cy, s, cy, s, 0.0, 0.0, v, n);
			}
		} else if (limp > 0.5) {
			dead = 1.0;
			dead_k = vec2(1.0);
			if (UV.x > 9.5) {
				float side = v.x < 0.0 ? -1.0 : 1.0;
				float w = tank_v2 > 0.5 ? rw : clamp((abs(v.x) - tank_hip.x) / tank_reach, 0.0, 1.0);
				v.y += w * 1.2;
				v.x -= side * w * 1.0;
				v.z += w * 0.25 * sin(UV.x * 2.3);
			} else if (UV.x > 3.5 && UV.x < 5.5) {
				pitch_about(v, n, tank_shoulder.yz, 0.6);
			} else if (UV.x > 1.5 && UV.x < 2.5) {
				pitch_about(v, n, tank_jaw, -0.45 * (tank_v2 > 0.5 ? rw : 1.0));
			}
		} else if (munch > 0.5) {
			float ph = fract(cling_ph + float(INSTANCE_ID) * 0.618);
			tank_munch(v, n, UV.x, ph, fract(mod(beta_t, 128.0) * (75.0 + floor(ph * 25.0)) / 128.0 + ph), rw);
		} else {
			tank_rig(v, n, UV.x, float(INSTANCE_ID) * 1.7, 0.0, 0.25, 0.0, 1.0, rw);
			if (jaw_set >= 0.0 && UV.x > 1.5 && UV.x < 2.5) {
				v = VERTEX;  // (the caller's bite: undo the rig's own on the jaw, then open it that far)
				n = NORMAL;
				pitch_about(v, n, tank_jaw, -jaw_set * 0.62 * (tank_v2 > 0.5 ? rw : 1.0));
			}
			if (arm_hide != 0.0 && UV.x > 3.5 && UV.x < 5.5 && (abs(arm_hide) > 1.5 || VERTEX.x * arm_hide > 0.0)) {
				v = vec3(sign(VERTEX.x) * tank_shoulder.x, tank_shoulder.y, tank_shoulder.z);  // (degenerate: not drawn)
				n = vec3(0.0, 1.0, 0.0);
			}
		}
		VERTEX = v * kind_k;
		NORMAL = n;
		h = inst.y;
	} else if (rig == 1) {
		float ph = hash1(INSTANCE_CUSTOM.w) * 6.2831;
		float z = INSTANCE_CUSTOM.z;
		float k = 0.0;
		float trem = 0.0;
		if (z >= 1.0) {
			float ct = mod(beta_t - (z - 1.0) + BETA_WRAP, BETA_WRAP);
			k = smoothstep(0.0, 0.3, ct);
			trem = smoothstep(0.15, 0.45, ct);
		}
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		// z < -0.5: in the air, z = -1 - reach (Swarm._air_pose)
		float reach = z < -0.5 ? clamp(-z - 1.0, 0.0, 1.0) : 1.0;
		if (tvat) {
			// The v2 Tank-class from its VAT: the charge (the run cycle at its speed, each its own
			// pace); the pounce's wind-up (the crouch, blended in off the run, then trembling); in
			// the air the leap by its reach (tucked off the launch -> flung wide onto the prey).
			int vi = int(UV2.x + 0.5);
			float rr = hash1(ph * 3.7 + 1.1);
			float ur = TIME * tank_speed / tank_run_stride * (1.0 + 0.16 * (rr - 0.5)) + ph / 6.2831
				+ 0.08 * sin(TIME * 1.9 + ph) * step(0.5, beta_look);  // (lurching: never quite even)
			if (z >= 1.0) {
				float ct = mod(beta_t - (z - 1.0) + BETA_WRAP, BETA_WRAP);
				tank_vat(vi, TV_RUN, ur, TV_CROUCH, ct / 0.4, smoothstep(0.0, 0.16, ct), mir, v, n);
				v.x += trem * 0.06 * sin(TIME * 53.0 + ph);
				v.y += trem * 0.05 * sin(TIME * 71.0 + ph * 3.0);
			} else if (z < -0.5) {
				tank_vat(vi, TV_AIR, reach, TV_AIR, reach, 0.0, mir, v, n);
			} else {
				// (standing: an anim_x code in x, level 4 = TV_IDLE, eased in and out: a stalled one, or its
				// formation at a stand - never the run cycle in place. Swarm._anim_step / _mass_pose.)
				float ia = 0.0;
				float ilv = 0.0;
				float fw = 0.0;
				float fu = 1.0;
				int flo = 0;
				int fln = 0;
				float fk = 1.0;
				if (INSTANCE_CUSTOM.x < -0.5) {
					float isince;
					ilv = anim_lv(INSTANCE_CUSTOM.x, isince);
					ia = clamp(ilv / 4.0, 0.0, 1.0);
					// (level 5, THE FEEDING (BetaFeed; the Developer 2026-11-12: "grab them by the arms and feed them into
					// their mouth chomping away for ~3 chomps"): the feed cycle once from the level's change, eased in
					// from what it was doing; leaving it, eased out from its end pose)
					float fm = floor(-INSTANCE_CUSTOM.x - 0.5);
					float flv = floor(fm / 16384.0 + 0.0001);
					flo = int(mod(flv, 8.0));
					fln = int(floor(flv / 8.0 + 0.0001));
					fk = smoothstep(0.0, ANIM_EASE, isince);
					fw = (fln == 5 ? fk : 0.0) + (flo == 5 ? 1.0 - fk : 0.0);
					fu = fln == 5 ? isince / tank_feed_len : 1.0;
					if (fw > 0.001) {
						ia = 1.0;
					}
				}
				float iu = TIME * 0.33 * (0.9 + 0.2 * rr) + ph / 6.2831;
				if (fw > 0.001) {
					tank_vat(vi, TV_IDLE, iu, TV_FEED, fu, fw, mir, v, n);
				} else if (flo == 2 || fln == 2) {
					// (walking (level 2), or easing into or out of it: from / to the run (0) or the idle (4))
					float uw = TIME * tank_walk_speed / tank_walk_stride * (1.0 + 0.16 * (rr - 0.5)) + ph / 6.2831;
					int oc = flo == 2 ? TV_WALK : (flo == 4 ? TV_IDLE : TV_RUN);
					int nc = fln == 2 ? TV_WALK : (fln == 4 ? TV_IDLE : TV_RUN);
					tank_vat(vi, oc, flo == 2 ? uw : (flo == 4 ? iu : ur), nc, fln == 2 ? uw : (fln == 4 ? iu : ur), fk, mir, v, n);
				} else {
					tank_vat(vi, TV_RUN, ur, TV_IDLE, iu, ia, mir, v, n);
				}
			}
			// (an arm lost before it came: Swarm._traits' limb bit, its side; shrunk away into its shoulder)
			int lqc = vq_code(INSTANCE_CUSTOM.w);
			if (lqc >= 0 && ((lqc >> 4) & 1) == 1 && UV.x > 3.5 && UV.x < 5.5 && (VERTEX.x > 0.0) == (((lqc >> 5) & 1) == 1)) {
				v = vec3(sign(v.x) * tank_shoulder.x, tank_shoulder.y, tank_shoulder.z);
			}
		} else {
			tank_rig(v, n, UV.x, ph, k, trem, clamp(INSTANCE_CUSTOM.y * 0.5, 0.0, 1.0), reach, rw);
		}
		react_tank(v, n, UV.x, INSTANCE_CUSTOM.y);
		VERTEX = v * size_j(INSTANCE_CUSTOM.w) * prop_j(INSTANCE_CUSTOM.w);
		NORMAL = n;
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // (y < 0: a hit reaction's code)
	} else if (rig == 2) {
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		bool gv = g_vat > 0.5 && vat_vertex(UV2);
		float gph = hash1(INSTANCE_CUSTOM.w) * 6.2831;
		int gvi = int(UV2.x + 0.5);
		if (INSTANCE_CUSTOM.x < -0.5) {
			float kc = -INSTANCE_CUSTOM.x - 1.0;  // (the knock's code, + 0.1 x the claws shot off)
			float code = floor(kc + 0.05);
			float lost = max(claw_lost, floor((kc - code) * 10.0 + 0.5));
			if (gv) {
				// (v2) Knocked over: its guard pose (the idle's), toppled by g_knocked.
				g_vat_pose(gvi, ivec3(int(g_vat_cyc.x), 0, 0), vec3(gph * 0.159, 0.0, 0.0), vec3(1.0, 0.0, 0.0), UV.x, VERTEX.x, lost, v, n);
			} else {
				claw_stump(v, UV.x, lost);
			}
			g_knocked(v, n, UV.x, code, mod(beta_t - (INSTANCE_CUSTOM.z - 1.0) + BETA_WRAP, BETA_WRAP));
		} else {
			float lost = max(claw_lost, floor(INSTANCE_CUSTOM.x * 10.0 + 0.5));
			// z: its turn signal, + 4 when braced (Swarm._g_turn, G_BRACE_Z), + 8 more pinning a downed
			// machine (G_PIN_Z, the new look's: Swarm._anim_step), + 16 hunting (G_RUN_Z: the v2's charge)
			float zc = INSTANCE_CUSTOM.z;
			float run = step(15.5, zc);
			zc -= 16.0 * run;
			float gb = step(2.5, zc);
			float gp = step(7.5, zc);
			float turn = clamp(zc - 4.0 * gb - 8.0 * gp, -1.0, 1.0);
			float pin = max(gp, swing_pin) * step(0.5, beta_look);
			if (gv) {
				// (v2) Its baked cycles: an attack's own mesh plays the swing (and the pin over it);
				// the swarm's, braced: the idle's guard (hunkered, below) or, pinning, the pin; else
				// the scuttle, or hunting the charge, each its own pace and phase.
				ivec3 cy;
				vec3 cu;
				vec3 cw;
				if (g_swing.x > -0.5) {
					cy = ivec3(int(g_swing.x + 0.5), int(g_vat_cyc.w), 0);
					cu = vec3(g_swing.y, TIME / g_vat_t.w, 0.0);
					cw = vec3(1.0 - g_swing.z, g_swing.z, 0.0);
				} else {
					float sp = 1.0 + 0.14 * (hash1(gph * 3.7 + 1.1) - 0.5);
					float lk2 = step(0.5, beta_look);
					float uloc = run > 0.5 ? TIME * sp / g_vat_t.z + gph * 0.159 : TIME * sp / g_vat_t.y + gph * 0.159 + 0.05 * sin(TIME * 1.7 + gph) * lk2;
					float wpin = gp * lk2;
					float wloc = (1.0 - gb) * (1.0 - wpin);
					cy = ivec3(int(g_vat_cyc.x), int(run > 0.5 ? g_vat_cyc.z : g_vat_cyc.y), int(g_vat_cyc.w));
					cu = vec3(TIME / g_vat_t.x + gph * 0.159, uloc, TIME / g_vat_t.w + gph * 0.159);
					cw = vec3((1.0 - wloc) * (1.0 - wpin), wloc, wpin);
				}
				g_vat_pose(gvi, cy, cu, cw, UV.x, VERTEX.x, lost, v, n);
				if (g_swing.x < -0.5 && g_vat_cyc3.x > -0.5 && INSTANCE_CUSTOM.y < -0.5) {
					// The claw shield (Swarm's guard: the hit reactions' g): its baked guard, planted or
					// advancing behind it (guard_walk), blended in as it goes up and out as it drops.
					float rage;
					float rs;
					vec2 rpu;
					float rg;
					react_get(INSTANCE_CUSTOM.y, rage, rs, rpu, rg);
					bool rdrop = (rg > 2.5 && rg < 3.5) || rg > 4.5;
					float gwv = rg < 0.5 ? 0.0 : (rdrop ? 1.0 - smoothstep(0.0, 0.55, rage) : (rg > 1.5 && rg < 2.5 ? 1.0 : smoothstep(0.0, 0.38, rage)));
					if (gwv > 0.001) {
						float walkg = rg > 3.5 ? 1.0 : 0.0;
						vec3 v2 = VERTEX;
						vec3 n2 = NORMAL;
						g_vat_pose(gvi, ivec3(int(g_vat_cyc3.x), int(g_vat_cyc3.y), 0), vec3(TIME / g_vat_t2.x + gph * 0.159, TIME / g_vat_t2.y + gph * 0.159, 0.0),
							vec3(1.0 - walkg, walkg, 0.0), UV.x, VERTEX.x, lost, v2, n2);
						v = mix(v, v2, gwv);
						n = normalize(mix(n, n2, gwv));
					}
				}
				if (UV.x > 3.5 && UV.x < 4.5) {
					g_look(v, n, VERTEX.y, gph, step(0.5, beta_look) * (g_swing.x > -0.5 ? 0.4 : 1.0));
				}
				// Braced, hunkered down and heaving (not the legs); leaning into a pivot, its front
				// and clubs swung round onto the prey ahead of the body.
				float legw = UV.x > 9.5 ? clamp((g_hip.y - VERTEX.y) / g_hip.y, 0.0, 1.0) : 0.0;
				v.y -= gb * (1.0 - pin) * (0.45 + 0.12 * sin(TIME * 2.3 + gph)) * (1.0 - legw);
				roll_about(v, n, vec2(0.0, g_waist.x), -turn * 0.1 * (1.0 - legw));
				if (UV.x > 0.5 && UV.x < 3.5) {
					yaw_about(v, n, vec2(0.0, g_waist.y), turn * 0.22);
				}
			} else {
				claw_stump(v, UV.x, lost);
				grappler_rig(v, n, UV.x, gph, turn, gb, pin);
			}
			react_grappler(v, n, UV.x, VERTEX.x, VERTEX.y, INSTANCE_CUSTOM.y);
		}
		VERTEX = v * size_j(INSTANCE_CUSTOM.w) * prop_j(INSTANCE_CUSTOM.w);
		NORMAL = n;
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // (y < 0: a hit reaction's code)
	} else if (soldier_v2 > 0.5 && vat_vertex(UV2)) {
		// The Soldier-class v2 from its VAT (the Soldier-class v2 block): on the move, reaching and
		// biting, climbing a downed machine, searching; a puppet's gape.
		int vi = int(UV2.x + 0.5);
		float id = INSTANCE_CUSTOM.w;
		float ph = hash1(id);
		vec3 p = vec3(0.0);
		vec3 nn = vec3(0.0);
		if (w_puppet > 0.5) {
			vat_add(SV_GAPE, w_gape, vi, 1.0, p, nn);
			p += vec3(0.006, 0.004, 0.006) * sin(TIME * vec3(31.0, 23.0, 27.0) + p.y * 7.0);  // (straining)
			h = inst.y;  // (placed by its caller, often in a world of its own: not stood on the terrain)
		} else {
			int lo = 0;
			int ln = 0;
			float ka = 1.0;
			float ws = 0.0;
			if (INSTANCE_CUSTOM.x < -0.5) {
				float m = floor(-INSTANCE_CUSTOM.x - 0.5);
				float lv = floor(m / 16384.0 + 0.0001);
				ws = mod(beta_t - mod(m, 16384.0) / 16.0 + BETA_WRAP, BETA_WRAP);
				lo = int(mod(lv, 8.0));  // (4: the idle, the tools' only)
				ln = int(floor(lv / 8.0 + 0.0001));
				ka = smoothstep(0.0, ANIM_EASE, ws);
			}
			float kw = step(hash1(id * 7.3 + 1.7), 0.4);  // (some shamble, the rest scuttle)
			float ur = TIME * soldier_speed / soldier_run_stride * (0.97 + 0.06 * hash1(id * 3.1)) + ph;
			float uw = TIME * SV_WALK_HZ * (0.85 + 0.3 * hash1(id * 5.7)) + ph;
			float anchor = INSTANCE_CUSTOM.z >= 1.0 ? INSTANCE_CUSTOM.z - 1.0 : beta_t - ws;
			float ustr = mod(mod(beta_t - anchor + BETA_WRAP, BETA_WRAP), W_STRIKE_T) / W_STRIKE_T;
			float uc = TIME * SV_CLIMB_HZ * (0.9 + 0.2 * hash1(id * 9.1)) + ph;
			float us = TIME * SV_SEARCH_HZ * (0.9 + 0.2 * hash1(id * 2.3)) + ph;
			float uf = ln == 5 ? ws / soldier_feed_len : 1.0;  // (the feed from the level's change; leaving it, its end)
			if (ln == 5 && lo == 0) {
				lo = 4;  // (into the feed from a stand, never the run cycle in place: the Developer 2026-11-12, "jogs in place a bit before eating")
			}
			if (lo == ln) {
				soldier_level(ln, 1.0, vi, ur, uw, kw, ustr, uc, us, uf, p, nn);
			} else {
				soldier_level(lo, 1.0 - ka, vi, ur, uw, kw, ustr, uc, us, uf, p, nn);
				soldier_level(ln, ka, vi, ur, uw, kw, ustr, uc, us, uf, p, nn);
			}
			if (mir > 0.5) {
				p.x = -p.x;
				nn.x = -nn.x;
			}
			react_soldier(p, nn, INSTANCE_CUSTOM.y);
		}
		VERTEX = p * size_j(id);
		NORMAL = normalize(nn);
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // (y < 0: a hit reaction's code)
	} else if (laser_v2 > 0.5 && vat_vertex(UV2)) {
		// The Laser-class v2 from its VAT: standing (the idle: breathing, eyes darting and blinking,
		// tendrils writhing, sacs pulsing) or walking with its formation (the stilted gait at its pace),
		// each on its own clock; irradiating (LV_FIRE: braced, eyes fixed up and bulging, held and
		// trembling) blended over either.
		int vi = int(UV2.x + 0.5);
		float id = INSTANCE_CUSTOM.w;
		float ph = hash1(id);
		float spd = max(-INSTANCE_CUSTOM.z, 0.0);
		float kw = smoothstep(0.3, 1.4, spd);
		float ui = TIME * LV_IDLE_HZ * (0.9 + 0.2 * hash1(id * 3.1)) + ph;
		float uw = TIME * min(spd / laser_stride, LV_WALK_MAX) * (0.94 + 0.12 * hash1(id * 5.7)) + ph;
		float kf;
		float ft;
		float gl;
		laser_fire(INSTANCE_CUSTOM.x, beta_t, kf, ft, gl);
		vec3 p = vec3(0.0);
		vec3 nn = vec3(0.0);
		float wi = (1.0 - kw) * (1.0 - kf);
		float ww = kw * (1.0 - kf);
		if (wi > 0.001) {
			vat_add(LV_IDLE, ui, vi, wi, p, nn);
		}
		if (ww > 0.001) {
			vat_add(LV_WALK, uw, vi, ww, p, nn);
		}
		if (kf > 0.001) {
			vat_add(LV_FIRE, ft / LV_FIRE_T, vi, kf, p, nn);
		}
		// (held at full charge: a tremble running through it)
		float tr = kf * smoothstep(0.8, 1.6, ft);
		p += vec3(0.012, 0.006, 0.012) * tr * sin(TIME * vec3(61.0, 47.0, 53.0) + p.y * 9.0 + ph * 20.0);
		if (mir > 0.5) {
			p.x = -p.x;
			nn.x = -nn.x;
		}
		react_laser(p, nn, INSTANCE_CUSTOM.y);
		VERTEX = p * size_j(id);
		NORMAL = normalize(nn);
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // (y < 0: a hit reaction's code)
	} else {
		float id = INSTANCE_CUSTOM.w;  // the creature's own walk phase (it can change slots)
		float ph = hash1(id) * 6.2831;
		vec3 rest = VERTEX;
		vec3 rest_n = NORMAL;
		// (the new look, lk: each its own pace, lurching, the two sides out of step)
		float lk = step(0.5, beta_look);
		float tt = TIME * scuttle_speed * (1.0 + lk * 0.22 * (hash1(id * 0.37 + 2.9) - 0.5)) + ph + lurch_t(TIME, scuttle_speed, ph, lk) * 0.7;
		float gait = sin(tt);
		// Legs are the vertices below the body: they swing; the body bobs.
		float leg = step(VERTEX.y, leg_height);
		float so = lk * 0.7 * (hash1(id + sign(VERTEX.x) * 1.3) - 0.5);
		float lgait = leg_wave == 0.0 ? sin(tt + so) : sin(tt + so + VERTEX.z * leg_wave);
		VERTEX.z += leg * lgait * stride_len * sign(VERTEX.x);
		VERTEX.y += (1.0 - leg) * abs(gait) * stride_len * 0.4;
		if (lk > 0.5) {
			// Breathing; the Soldier-class's stalk-head swaying and snapping round, the Laser-class's
			// eyes twitching.
			VERTEX += NORMAL * (1.0 - leg) * 0.008 * body_h * sin(TIME * 2.4 + ph);
			if (skin_kind == 2 || skin_kind == 5) {
				float hw = smoothstep(body_h * 0.62, body_h * 0.8, VERTEX.y);
				float big = skin_kind == 2 ? 1.0 : 0.35;
				vec3 v = VERTEX;
				vec3 n = NORMAL;
				yaw_about(v, n, vec2(0.0, -0.1), hw * big * (0.3 * sin(TIME * 0.9 + ph) + 0.7 * (snap_n(TIME * 0.7 + ph, ph) - 0.5)));
				pitch_about(v, n, vec2(body_h * 0.7, -0.1), hw * big * (0.35 * (snap_n(TIME * 0.45 + ph * 1.3, ph + 5.0) - 0.5) + 0.05 * sin(TIME * 7.0 + ph)));
				VERTEX = v;
				NORMAL = n;
			}
			if (skin_kind == 2 && INSTANCE_CUSTOM.x < -0.5) {
				// (E) The Soldier-class reaching for its prey (Swarm._anim_step: an anim_x code in x,
				// 0 / 1) and striking at it: timed from its last bite (z = 1 + beta_t then, the host's)
				// or from when it began reaching.
				float ws;
				float wr = min(anim_lv(INSTANCE_CUSTOM.x, ws), 1.0);
				if (wr > 0.001) {
					float anchor = INSTANCE_CUSTOM.z >= 1.0 ? INSTANCE_CUSTOM.z - 1.0 : beta_t - ws;
					float st = mod(mod(beta_t - anchor + BETA_WRAP, BETA_WRAP), W_STRIKE_T);
					vec3 v = VERTEX;
					vec3 n = NORMAL;
					if (UV.x > 1.5) {
						// (the arms off the walk cycle: from the rest pose, with the body's bob)
						v = mix(v, rest + vec3(0.0, abs(gait) * stride_len * 0.4, 0.0), wr);
						n = normalize(mix(n, rest_n, wr));
					}
					warrior_reach(v, n, UV.x, wr, st, ph);
					VERTEX = v;
					NORMAL = n;
				}
			}
		}
		{
			vec3 v = VERTEX;
			vec3 n = NORMAL;
			if (skin_kind == 2) {
				react_soldier(v, n, INSTANCE_CUSTOM.y);
			} else {
				react_laser(v, n, INSTANCE_CUSTOM.y);
			}
			VERTEX = v;
			NORMAL = n;
		}
		VERTEX *= size_j(id);
		VERTEX.y += max(INSTANCE_CUSTOM.y, 0.0);  // airborne: a leap's height above the ground (y < 0: a hit reaction's code)
	}
	// A Tank-class on THE SEAWALL's face (SeawallSite._lift: its lift + 1000): flat against the wall, nose up, belly on it; the
	// branches above added the whole code as height, so that comes off first.
	if (INSTANCE_CUSTOM.x < 0.5 && INSTANCE_CUSTOM.y >= 999.0) {
		vec3 fv = VERTEX;
		fv.y -= INSTANCE_CUSTOM.y;
		VERTEX = vec3(fv.x, -fv.z, fv.y);
		VERTEX.y += INSTANCE_CUSTOM.y - 1000.0;
		NORMAL = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
	}
	VERTEX += held;
	VERTEX.y += h - inst.y + (g_spread > 0.0 ? max(g_lift + g_spread * fract(floor(INSTANCE_CUSTOM.w) * 0.618034), 0.0) : g_lift);  // (the fraction: BetaDrop.above)
	// A zero (or NaN) normal lights as NaN: a black speck that the glow (SKY / WEATHER FX MEDIUM+,
	// its luminance cap) blooms into a big white orb. Never let one through to the vertex lighting.
	if (!(dot(NORMAL, NORMAL) > 1e-8)) {
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
	}  // (lod_drop)
	lit_n = normalize(NORMAL);
}

// The new look's palette per kind (skin_kind; linear colours): pal the flesh at luminance g.w,
// bruise a multiplier for the mottling's blotches, vein the veins, sss the light through thin parts;
// g: x how much of a flesh colour goes onto the palette (the rest keeps its own hue, desaturated
// to g.y), z how wet.
void skin_pal(int k, out vec3 pal, out vec3 bruise, out vec3 vein, out vec3 sss, out vec4 g) {
	if (k == 2) {  // the Soldier-class: clammy fungal grey-white, faint violet veins
		pal = vec3(0.55, 0.53, 0.5);
		bruise = vec3(0.8, 0.74, 0.88);
		vein = vec3(0.17, 0.12, 0.34);
		sss = vec3(0.3, 0.1, 0.11);
		g = vec4(0.7, 0.35, 0.85, 0.55);
	} else if (k == 3 && g_tex > 0.5) {  // the Grappler-class v3: its own texture's colours (gw 0); pale bone-cream mottling, dark wine veins
		pal = vec3(0.62, 0.57, 0.52);
		bruise = vec3(0.9, 0.84, 0.86);
		vein = vec3(0.2, 0.08, 0.12);
		sss = vec3(0.42, 0.14, 0.12);
		g = vec4(0.0, 1.0, 0.55, 0.6);
	} else if (k == 3 && g_v2 > 0.5) {  // the Grappler-class v2: raw pink-red flayed muscle (its cream bone kept: the fragment)
		pal = vec3(0.4, 0.11, 0.1);
		bruise = vec3(0.78, 0.58, 0.62);
		vein = vec3(0.14, 0.02, 0.04);
		sss = vec3(0.4, 0.05, 0.04);
		g = vec4(0.4, 0.65, 0.75, 0.16);
	} else if (k == 3) {  // the Grappler-class: pale dead flesh, bruised
		pal = vec3(0.47, 0.33, 0.26);
		bruise = vec3(0.7, 0.53, 0.6);
		vein = vec3(0.12, 0.03, 0.07);
		sss = vec3(0.32, 0.07, 0.04);
		g = vec4(0.55, 0.5, 0.75, 0.5);
	} else if (k == 4) {  // the Destroyer: tan-ochre lobes (warmer: the Developer's paintings, 2026-10-13), dark wet red-umber in the gaps
		pal = vec3(0.3, 0.165, 0.065);
		bruise = vec3(0.62, 0.48, 0.4);
		vein = vec3(0.13, 0.008, 0.01);
		sss = vec3(0.26, 0.06, 0.015);
		g = vec4(0.9, 0.25, 0.7, 0.07);
	} else if (k == 5) {  // the Laser-class: pale sickly mint, red veins (the v2 draws its own texture: gw 0)
		pal = vec3(0.36, 0.5, 0.36);
		bruise = vec3(0.86, 0.74, 0.72);
		vein = vec3(0.3, 0.02, 0.02);
		sss = vec3(0.16, 0.2, 0.08);
		g = vec4(0.45, 0.45, 0.7, 0.3);
	} else {  // the Tank-class: lore red, deep crimson, bruised to maroon in the creases (the v2 draws its own texture: gw 0)
		pal = vec3(0.13, 0.009, 0.008);
		bruise = vec3(0.6, 0.3, 0.32);
		vein = vec3(0.07, 0.008, 0.035);
		sss = vec3(0.36, 0.03, 0.02);
		g = vec4(0.8, 0.6, 1.0, 0.115);
	}
}

void fragment() {
	if (lod_v.x > 0.0 || lod_v.y > 0.5) {
		// (the per-creature LOD's cross-fade: the far stand-in on the pixels under the fade's
		// progress, its LOD on the rest; interleaved gradient noise, fixed on the screen)
		float dth = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (lod_v.y > 0.5 ? dth >= lod_v.x : dth < lod_v.x) {
			discard;
		}
	}
	if (xfade.x != 0.0) {
		float dth = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (xfade.x > 0.0 ? dth < xfade.y : dth >= xfade.y) {
			discard;
		}
	}
	if (beta_look < 0.5) {
	// --- The old look (--beta-look=old): kept exactly as it was. ---
	vec3 c = vcol;
	if (dead > 0.5) {
		// (fading in: dead_k)
		vec3 cd = wound > 0.5 ? mix(c * 0.85, vec3(0.3, 0.02, 0.02), 0.15)  // bone and torn tissue: pale, wet
			: mix(c * 0.4, vec3(0.16, 0.012, 0.01), 0.4);  // dark, bloodied: plainly dead
		c = mix(c, cd, dead_k.x);
	}
	float df = (1.0 - smoothstep(DETAIL_NEAR, DETAIL_FAR, -VERTEX.z / detail_m)) * beta_detail_on;
	if (df > 0.0) {
		vec3 an = abs(dnrm);
		vec2 p = an.x > an.y && an.x > an.z ? dpos.zy : (an.y > an.z ? dpos.xz : dpos.xy);
		vec4 t = texture(beta_detail, p / detail_m);
		float sf = dpos.w;
		float m;
		float amp;
		if (chitin > 0.5 || (sf > 2.5 && sf < 3.5)) {
			m = t.b;  // cracked carapace plates
			amp = 1.4;
		} else if (wound > 0.5 || (sf > 0.5 && sf < 1.5)) {
			m = t.g;  // skin (and a corpse's torn tissue)
			amp = 1.5;
		} else if (sf > 1.5 && sf < 2.5) {
			// Ridged shell: bands across z, a groove between each, wobbled by the grime.
			float r = abs(fract(dpos.z / (detail_m * 0.16) + t.a * 0.15) - 0.5) * 2.0;
			m = mix(0.2, 0.68, smoothstep(0.05, 0.5, r)) + (t.r - 0.5) * 0.5;
			amp = 1.3;
		} else if (sf > 3.5) {
			m = 0.5;  // plain: teeth, eyes
			amp = 0.0;
		} else {
			m = t.r;  // chitin grain
			amp = 1.45;
		}
		float d = (m - 0.5) * amp;
		float k = (1.0 + d) * (1.1 - t.a * 0.2 * step(sf, 3.5));
		// (and a touch added, so the near-black scythes, spikes and hooves show it too)
		c = mix(c, c * k + vec3(d * 0.025), df);
	}
	if (chitin > 0.5 && dead_k.x < 1.0) {
		// Oil on beetle chitin: purple face-on, sliding toward green at a glancing angle.
		float f = 1.0 - abs(dot(NORMAL, VIEW));
		c = mix(c, vec3(c.g * 0.7, c.r * 1.25 + 0.03, c.b * 0.8), f * f * 0.85 * (1.0 - dead_k.x));
	}
	// Far off, a herd thins into the dust it raises: past ~half a kilometre the living are tinted
	// toward the herd dust's colour (Swarm's billboards), so the horizon reads as a moving dusty
	// band before individuals do.
	c = mix(c, vec3(0.3, 0.25, 0.19), smoothstep(450.0, 2400.0, -VERTEX.z) * mix(0.6, 0.35, clarity.x) * (1.0 - dead_k.x));
	ALBEDO = c * mix(1.0, clarity.z, clarity.x * (1.0 - dead_k.x));  // (BETA CLARITY: the living darker against the sand and the haze)
	ROUGHNESS = 0.9;
	if (tooth_glow > 0.0 && vcol.r > 0.6 && vcol.g > 0.5 && vcol.b > 0.35 && vcol.r - vcol.g < 0.2) {
		EMISSION = vcol * tooth_glow;  // (the teeth: the only near-white in a Tank-class)
	}
	if (dead_k.y < 1.0 && vcol.r > 0.8 && vcol.g < 0.1) {
		EMISSION = vec3(1.0, 0.1, 0.05) * 2.0 * (1.0 - dead_k.y);
	}
	} else {
	// --- The new look: wet, mottled, veined, translucent, filthy; human mouths. ---
	// EDGE PIXELS (2026-12-13, THE DUSTBOWL FLAT's 5,000 Tank-class from above: glowing white, orange and red spots). With
	// MSAA a pixel only clipped by a triangle is shaded outside it, so what's interpolated runs past the vertices' own values,
	// far past on a far creature's sliver triangles: a colour under 0 (pow of it is NaN, and NaN x 0 is still NaN) or a deep
	// red over 0.8 (read as a glowing eye), and the glow blooms the one pixel into an orb. Held to what a vertex can say.
	vec3 vc = clamp(vcol, vec3(0.0), vec3(1.0));
	float tex_c = clamp(tex_on, 0.0, 1.0);
	vec4 sk4 = clamp(skn, vec4(0.0), vec4(1.0));
	if (!(dot(NORMAL, NORMAL) > 0.25)) {
		NORMAL = VIEW;  // (two normals cancelling out between their vertices: NaN once normalised, and the sky's light with it)
	}
	vec3 c = vc;
	// (the Tank-class v2: its baked flayed-muscle texture is the colour; the palette leaves it be)
	vec4 tx = vec4(0.0);
	float tex_k = tex_c * (1.0 - smoothstep(tex_fade.x, tex_fade.y, -VERTEX.z));  // (past it the LODs: their corners straddle UV islands; the vertex colours are the same, flat)
	if (tex_k > 0.0) {
		tx = texture(tank_tex, tv2.xy);
		c = mix(c, tx.rgb, tex_k);
	}
	float sf = dpos.w;
	float dist = -VERTEX.z;
	float df = (1.0 - smoothstep(DETAIL_NEAR, DETAIL_FAR, dist / detail_m)) * beta_detail_on;
	vec3 an = abs(dnrm);
	vec2 p = an.x > an.y && an.x > an.z ? dpos.zy : (an.y > an.z ? dpos.xz : dpos.xy);
	vec4 t = vec4(0.5);
	float blotch = 0.3;  // (its mean: what the far ones show, so nothing pops)
	if (df > 0.0) {
		t = mix(t, texture(beta_detail, p / detail_m), df);
		blotch = mix(blotch, smoothstep(0.38, 0.72, texture(beta_detail, p / (detail_m * 3.3) + vec2(0.37, 0.71)).a), df);
	}
	const vec3 LUM = vec3(0.2126, 0.7152, 0.0722);
	float lum = dot(c, LUM);
	float skin = (sf > 0.5 && sf < 1.5) ? 1.0 : 0.0;
	float human = (sf > 7.5) ? 1.0 : 0.0;
	float tooth = (sf > 4.5 && sf < 5.5) || (sf > 3.5 && sf < 4.5 && vc.r > 0.6 && vc.g > 0.5 && vc.b > 0.35 && vc.r - vc.g < 0.2 && vc.r > vc.b + 0.12) ? 1.0 : 0.0;
	float gum_t = (sf > 5.5 && sf < 6.5) ? 1.0 : 0.0;
	float gum = max(gum_t, skin * step(0.05, sk4.z) * step(0.02, vc.r) * step(vc.r, 0.07) * step(vc.g, vc.r * 0.12) * (1.0 - dead_k.x));
	float eye = (sf > 3.5 && sf < 4.5 && skin_kind != 4) ? 1.0 - tooth : 0.0;  // (plain: the eyes, glassy; the Destroyer has none: its plain are bristles and flank shards)
	eye *= 1.0 - 0.75 * tank_v2;  // (the Tank-class v2's plain are its sensor pits: a damp membrane, not glass - the full gloss mirrored the sky over their texture, the Developer 2026-11-13)
	float lip = (sf > 6.5 && sf < 7.5) || (skin > 0.5 && abs(vc.g - vc.b) < 0.015 && vc.r > 0.2 && vc.r < 0.4 && vc.g > vc.r * 0.15 && vc.g < vc.r * 0.3) ? 1.0 : 0.0;
	float r = sk4.w;
	vec3 pal;
	vec3 bruise;
	vec3 vein;
	vec3 sss;
	vec4 g;
	skin_pal(skin_kind, pal, bruise, vein, sss, g);
	// The palette: a colour's value picks its shade, part of its own hue kept; the near-blacks
	// (gaps, gums, gore, hooves) left alone.
	float flesh = (sf < 1.5 || human > 0.5) ? 1.0 : 0.0;
	float gw = smoothstep(0.014, 0.032, lum) * (1.0 - tooth) * (1.0 - wound) * (1.0 - max(max(max(tank_v2, laser_v2), soldier_v2), max(g_tex, d_tex)));  // (the v2 Tank-, Laser- and Soldier-class's, the v3 Grappler's and Destroyer's colours are final: texture or vertex)
	if (skin_kind == 4) {
		gw *= 1.0 - smoothstep(0.4, 0.5, lum);  // (the Destroyer's bone claws and skull faces stay bone)
		gw *= 1.0 - step(3.5, sf) * step(sf, 4.5) * (1.0 - tooth);  // (its bristles and dark green flank shards keep their own colour)
	} else if (skin_kind == 3 && g_v2 > 0.5) {
		// (the Grappler v2: its cream bone plates, horns and bulb stay cream (yellowish: green near
		// red), its black rock clubs black with their ochre cracks)
		gw *= (1.0 - smoothstep(0.45, 0.65, c.g / max(c.r, 0.001))) * (1.0 - step(2.5, sf) * step(sf, 3.5));
	}
	vec3 tint = pal / max(dot(pal, LUM), 0.001);
	vec3 cn = mix(mix(vec3(lum), c, g.y) * mix(vec3(1.0), tint, 0.5), pal * clamp(pow(lum / g.w, 0.6), 0.35, 1.5), g.x * flesh);
	float hard = chitin;
	if (chitin > 0.5 && wound < 0.5 && skin_kind == 4 && d_tex < 0.5) {  // (not a corpse's wounds: their alpha (0.2) is under the chitin mark too; painted as the crest they came out bright magenta)
		// The Destroyer's crest (the Developer's paintings, art-inbox/destroyer, 2026-10-13):
		// sea-green, washed magenta-purple toward each leaf's lower edge and front point (the
		// purple in its vertex colours: tools/blender/destroyer_v2.py) and in blotches; big dark
		// purple spots with orange-red centres, haloed magenta; fine streaks across the leaves.
		float pw = smoothstep(0.0, 0.2, 0.5 * (vc.r + vc.b) - vc.g);
		float bl = clamp(pw * 0.9 + (t.a - 0.5) * 1.5 + 0.35 * sin(dpos.x * 0.22 + dpos.z * 0.13 + dpos.y * 0.3) - 0.05, 0.0, 1.0);
		cn = mix(vec3(0.075, 0.17, 0.125), vec3(0.3, 0.03, 0.34), smoothstep(0.3, 0.75, bl)) * clamp(pow(lum / 0.2, 0.6), 0.45, 1.1);
		// (the streaks: thin darker lines, near only)
		float sk = abs(fract(dpos.y * 1.6 - dpos.z * 0.5 + dpos.x * 0.3 + t.r * 1.4) - 0.5);
		cn *= 1.0 - 0.25 * (1.0 - smoothstep(0.04, 0.14, sk)) * df;
		vec2 q = p / (detail_m * 0.9);
		vec2 ci = floor(q);
		vec2 o = (vec2(hash1(ci.x * 7.1 + ci.y * 31.7), hash1(ci.x * 13.3 + ci.y * 5.9)) - 0.5) * 0.3;
		float rr = 0.17 + 0.15 * hash1(ci.x * 3.1 + ci.y * 17.9);
		// (a ragged edge: the detail texture's grain on the distance)
		float sd = length(fract(q) - 0.5 - o) + (t.r - 0.5) * 0.06;
		float on = step(0.45 - 0.3 * bl, hash1(ci.x * 1.7 + ci.y * 9.1)) * (1.0 - smoothstep(150.0, 300.0, dist));
		float core = (1.0 - smoothstep(rr * 0.6, rr * 0.8, sd)) * on;
		float ctr = (1.0 - smoothstep(rr * 0.25, rr * 0.55, sd)) * on;
		float ring = max((1.0 - smoothstep(rr * 0.95, rr * 1.5, sd)) * on - core, 0.0);
		cn = mix(cn, vec3(0.45, 0.03, 0.4), ring * 0.85);
		cn = mix(cn, vec3(0.05, 0.006, 0.06), core);
		cn = mix(cn, vec3(0.55, 0.12, 0.012), ctr * 0.9);
		gw = max(gw, 0.95);
	}
	c = mix(c, cn, gw);
	// No two alike: each its own shade and tint.
	vec3 jit = vec3(1.0) + (vec3(hash1(r * 11.1), hash1(r * 23.7), hash1(r * 5.3)) - 0.5) * vec3(0.14, 0.1, 0.14);
	// (the textured kinds too - the v2 Tank-, Laser- and Soldier-class, the v3 Grappler and Destroyer: gw is 0 on them, their
	// colours final, and with it every one of them came out the same shade, the wear (vq) only inside VQ_NEAR. The Developer
	// 2026-12-05 #7: "All the beta look exactly the same". Three quarters of the strength, on the texture's own colours)
	float tjit = max(max(max(tank_v2, laser_v2), soldier_v2), max(g_tex, d_tex)) * (1.0 - tooth) * (1.0 - wound) * (1.0 - beta_plain) * 0.75;
	c *= mix(vec3(1.0), jit * (0.86 + 0.28 * r), max(gw, tjit));
	// Mottled, bruised blotches; veins. (the v2 Tank-class: lightly, the texture has its own)
	c *= mix(vec3(1.0), bruise, blotch * 0.85 * flesh * max(gw, tex_c * 0.3) * (1.0 - hard) * (1.0 - beta_plain));
	float vn = smoothstep(0.3, 0.15, t.g) * (skin + human) * gw;
	c = mix(c, vein, vn * 0.35);
	if (dead > 0.5) {
		// (fading in from the fall: dead_k; the eyes film over last)
		vec3 cd = wound > 0.5 ? mix(c * 0.85, vec3(0.3, 0.02, 0.02), 0.15) : mix(c * 0.45, vec3(0.15, 0.01, 0.012), 0.38);
		c = mix(c, cd, dead_k.x);
		c = mix(c, vec3(dot(c, LUM)) * 1.3 + vec3(0.03, 0.035, 0.03), eye * 0.65 * dead_k.y);  // (the eyes: dull, filmed over)
	}
	// The surface detail (as the old look), creases like a human's skin on the flesh.
	{
		float m;
		float amp;
		if (chitin > 0.5 || (sf > 2.5 && sf < 3.5)) {
			m = t.b;
			amp = 1.4;
		} else if (wound > 0.5 || skin > 0.5 || human > 0.5 || lip > 0.5) {
			m = t.g;
			amp = 1.5;
		} else if (sf > 1.5 && sf < 2.5) {
			float rg = abs(fract(dpos.z / (detail_m * 0.16) + t.a * 0.15) - 0.5) * 2.0;
			m = mix(0.2, 0.68, smoothstep(0.05, 0.5, rg)) + (t.r - 0.5) * 0.5;
			amp = 1.3;
		} else if (sf > 3.5) {
			m = 0.5;
			amp = 0.0;
		} else {
			m = t.r;
			amp = 1.45;
		}
		float d = (m - 0.5) * amp * (1.0 - 0.6 * tex_c);  // (the v2 Tank-class: its texture has the detail)
		float k = (1.0 + d) * (1.1 - t.a * 0.2 * step(sf, 3.5));
		c = mix(c, c * k + vec3(d * 0.025), df);
		float cf = skin * 0.6 + human + lip * 0.8;
		if (cf > 0.0 && df > 0.0) {
			float cr = abs(fract((lip > 0.5 ? dpos.x / (detail_m * 0.022) : dpos.y / (detail_m * 0.075)) + t.a * 2.0 + t.r * 0.6) - 0.5);
			float crease = (1.0 - smoothstep(0.0, 0.08, cr)) * smoothstep(0.4, 0.6, t.r + lip * 0.3);
			c *= 1.0 - 0.45 * crease * cf * df;
		}
	}
	// The human mouth: yellowed ivory teeth, each its own shade; wet gums; human lips.
	if (tooth > 0.5 && max(max(tank_v2, soldier_v2), g_tex) < 0.5) {
		c = vec3(0.68, 0.57, 0.36) * (0.78 + 0.3 * hash1(floor(dpos.x * 9.0) + r * 7.0)) * mix(1.0, 0.6, smoothstep(0.5, 0.0, t.a) * 0.4);
	}
	c = mix(c, mix(vec3(0.07, 0.01, 0.014), vec3(0.5, 0.2, 0.21), max(gum_t, 0.12)), gum * (1.0 - max(max(tank_v2, soldier_v2), g_tex)));
	c = mix(c, vec3(0.55, 0.21, 0.17) * (0.8 + 0.4 * t.g), lip * 0.85 * (1.0 - max(max(tank_v2, soldier_v2), g_tex)));
	// Filth: mud up the legs, blood round the mouth and the claws (more on some than others).
	float mud = smoothstep(0.3, 0.75, sk4.y + (t.a - 0.5) * 0.45 + (r - 0.5) * 0.3) * (1.0 - tooth) * (1.0 - hard * 0.5) * (1.0 - 0.6 * tank_v2);  // (the Tank-class v2: thinner, its GPT hooves show through)
	c = mix(c, vec3(0.073, 0.051, 0.027) * (0.75 + 0.5 * t.a), mud * 0.75);
	float bl = smoothstep(0.45, 0.75, sk4.z * (0.45 + 0.6 * hash1(r * 3.3)) + (t.r - 0.5) * 1.3 + (t.a - 0.5) * 0.6) * (1.0 - gum);
	c = mix(c, mix(vec3(0.13, 0.006, 0.006), vec3(0.075, 0.016, 0.008), dead_k.x), bl * mix(0.85, 0.35, tooth));  // (the dead's drying brown)
	// Its circumstances (vq): fresh or weathered, battle damage, what it's come through. Up close only.
	float vq_wet = 0.0;
	float vq_matte = 0.0;
	vec3 vq_e = vec3(0.0);
	if (vq.x >= 0.0 && dist < VQ_NEAR) {
		float fade = 1.0 - smoothstep(VQ_NEAR * 0.7, VQ_NEAR, dist);
		vec3 qp = dpos.xyz / max(body_h, 0.5);  // (its own frame, its height 1)
		vec3 sp = qp * 7.0 + vec3(vq.w * 37.0);
		vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		float up = smoothstep(0.25, 0.8, wn.y);  // (facing the sky: where dust and ash settle)
		vec3 c0 = c;
		float lum = dot(c, vec3(0.3, 0.55, 0.15));
		// Fresh from the hive: flushed, pinker, slick; long in the field: tanned and leathery, sun-dulled,
		// grimed, scarred (pale healed seams).
		float fresh = smoothstep(0.32, 0.0, vq.x);
		float old = smoothstep(0.6, 1.0, vq.x);
		c = mix(c, c * vec3(1.18, 0.86, 0.92) + vec3(0.07, 0.01, 0.03), fresh * 0.85);
		vq_wet += fresh * 0.6;
		vec3 tanned = mix(vec3(lum), c, 0.45) * vec3(1.0, 0.8, 0.58) * 0.85;
		c = mix(c, tanned, old * 0.85);
		float grime = smoothstep(0.45, 0.8, vq_n3(sp * 0.9));
		c = mix(c, c * vec3(0.55, 0.48, 0.4), grime * old * 0.75);
		float seam = 1.0 - smoothstep(0.0, 0.045, abs(vq_n3(sp * 1.6 + 3.1) - 0.5));
		c = mix(c, vec3(0.74, 0.6, 0.52), seam * smoothstep(0.55, 0.65, vq_n3(sp * 0.5 + 9.0)) * old * 0.55);
		vq_matte += old * 0.5;
		// Battle damage carried in: big bullet holes, dark pits in torn raw rims, ichor running down out of them.
		if (vq.y > 0.5) {
			// (seeded in a grid through its own frame: wherever its hide passes through one, a round hole; the
			// ichor runs down from the one above)
			vec3 g = qp * (rig == 1 ? 7.5 : 4.5) + vec3(vq.w * 13.0);  // (the Tank-class: half its body_h tall, finer)
			for (int k = 0; k < 2; k++) {
				vec3 cell = floor(g) + vec3(0.0, float(k), 0.0);
				if (vq_h3(cell + 7.1) > 0.36) {
					continue;
				}
				vec3 ctr = cell + 0.5 + (vec3(vq_h3(cell + 1.3), vq_h3(cell + 2.9), vq_h3(cell + 4.7)) - 0.5) * 0.4;
				float hr = mix(0.26, 0.4, vq_h3(cell + 9.9));
				vec3 dv = g - ctr;
				float dd = length(dv);
				float pit = (1.0 - smoothstep(hr * 0.42, hr * 0.58, dd)) * (k == 0 ? 1.0 : 0.0);
				float rim = (1.0 - smoothstep(hr * 0.58, hr, dd)) * (1.0 - pit) * (k == 0 ? 1.0 : 0.0);
				float torn = (1.0 - smoothstep(hr, hr * 1.5, dd)) * (1.0 - pit - rim) * step(0.45, vq_n3(g * 3.0)) * (k == 0 ? 1.0 : 0.0);
				float hx = length(dv.xz);
				float run = (1.0 - smoothstep(hr * 0.22, hr * 0.45, hx)) * smoothstep(-hr * 0.3, -hr * 0.6, dv.y) * (1.0 - smoothstep(-1.2, -2.6, dv.y));
				run *= 0.55 + 0.45 * vq_n3(vec3(hx * 30.0, dv.y * 4.0, cell.x));
				c = mix(c, vec3(0.09, 0.008, 0.01), torn * 0.6);
				c = mix(c, vec3(0.62, 0.42, 0.36), rim * 0.5);  // (the torn edge: pale raw meat, readable on red hide)
				c = mix(c, vec3(0.45, 0.04, 0.05), rim * 0.5);
				c = mix(c, vec3(0.025, 0.0, 0.004), pit);
				c = mix(c, vec3(0.3, 0.015, 0.05), run * 0.95);  // (ichor: dark red, a purple cast)
				vq_wet = max(vq_wet, max(rim, run) * 1.4);
			}
		}
		// Its own marks (the Developer 2026-10-18: "slighter cosmetic differences ... missing teeth, big scars or
		// cuts"): from its seed alone, one or two of them each - nothing bold, a herd of individuals.
		float mk = vq.w;
		// Teeth: some with a few gone (dark gaps), chipped, or stained brown.
		if (tooth > 0.5 && hash1(mk * 3.1) < 0.5) {
			float tid = floor(dpos.x * 9.0) + floor(dpos.y * 3.0) * 17.0;
			float th = hash1(tid * 1.37 + mk * 41.0);
			if (th < 0.22) {
				c = vec3(0.05, 0.008, 0.01);  // (gone: the gum's dark gap)
			} else if (th < 0.4) {
				c *= vec3(0.62, 0.48, 0.3);  // (stained)
			} else if (th < 0.5) {
				c = mix(c, vec3(0.3, 0.06, 0.05), smoothstep(0.4, 0.8, fract(dpos.y * 6.0 + th * 3.0)));  // (snapped: the stub)
			}
		}
		// Long scars across it: pale raised seams, old ones white-ish, newer pink and puckered.
		for (int s = 0; s < 2; s++) {
			float hs = hash1(mk * 7.7 + float(s) * 13.1);
			if (hs > (s == 0 ? 0.55 : 0.25)) {
				continue;
			}
			vec3 o = vec3(hash1(hs * 3.3) - 0.5, 0.25 + 0.55 * hash1(hs * 5.1), hash1(hs * 7.9) - 0.5) * vec3(0.8, 1.0, 0.8);
			vec3 dir = normalize(vec3(hash1(hs * 9.1) - 0.5, (hash1(hs * 11.3) - 0.5) * 1.2, hash1(hs * 13.7) - 0.5));
			vec3 dq = qp - o;
			float along = dot(dq, dir);
			float len = 0.18 + 0.22 * hash1(hs * 15.3);
			float off = length(dq - dir * along) + (vq_n3(vec3(along * 18.0, hs * 9.0, 0.0)) - 0.5) * 0.02;
			float w = 0.012 + 0.008 * hash1(hs * 17.9);
			float seam = (1.0 - smoothstep(w * 0.5, w, off)) * (1.0 - smoothstep(len * 0.8, len, abs(along)));
			float pucker = step(0.5, fract(along * 60.0)) * seam;  // (the stitch-like pull across it)
			vec3 sc = hash1(hs * 19.1) < 0.6 ? vec3(0.78, 0.66, 0.6) : vec3(0.82, 0.42, 0.42);
			c = mix(c, sc, seam * 0.75);
			c = mix(c, c * 0.8, pucker * 0.3);
		}
		// Cuts: short open gashes, raw red, dark in the middle, wet.
		for (int g = 0; g < 3; g++) {
			float hg = hash1(mk * 23.3 + float(g) * 5.9);
			if (hg > 0.3) {
				continue;
			}
			vec3 o = vec3(hash1(hg * 2.3) - 0.5, 0.2 + 0.6 * hash1(hg * 4.7), hash1(hg * 6.1) - 0.5) * vec3(0.8, 1.0, 0.8);
			vec3 dir = normalize(vec3(hash1(hg * 8.3) - 0.5, (hash1(hg * 10.1) - 0.5) * 0.6, hash1(hg * 12.9) - 0.5));
			vec3 dq = qp - o;
			float along = dot(dq, dir);
			float len = 0.05 + 0.06 * hash1(hg * 14.7);
			float off = length(dq - dir * along);
			float taper = 1.0 - smoothstep(0.0, len, abs(along));
			float w = 0.014 * taper;
			float edge = (1.0 - smoothstep(w, w * 1.6, off)) * step(0.001, taper);
			float core = 1.0 - smoothstep(w * 0.25, w * 0.55, off);
			c = mix(c, vec3(0.42, 0.04, 0.05), edge * 0.85);
			c = mix(c, vec3(0.06, 0.005, 0.01), core * taper);
			vq_wet = max(vq_wet, edge * 1.2);
		}
		// A torn lip: a ragged notch, raw.
		if (lip > 0.5 && hash1(mk * 31.7) < 0.3) {
			float nx = hash1(mk * 33.1) - 0.5;
			float notch = 1.0 - smoothstep(0.03, 0.06, abs(qp.x - nx * 0.25) + (vq_n3(qp * 40.0) - 0.5) * 0.02);
			c = mix(c, vec3(0.35, 0.03, 0.04), notch);
		}
		// Chipped shell (claws, crest plates, chitin): pale fractured flakes where pieces broke off.
		if (hard > 0.5 && hash1(mk * 37.3) < 0.3) {
			float chip = smoothstep(0.86, 0.9, vq_n3(sp * 1.6 + 11.0));  // (a few broken-off pieces, not a speckle)
			c = mix(c, mix(vec3(0.78, 0.74, 0.62), c, 0.35), chip);
		}
		// Bruising and blotches: purple-brown patches; and its own shade, a touch lighter or darker, warmer or cooler.
		if (hash1(mk * 43.9) < 0.35) {
			float br = smoothstep(0.62, 0.78, vq_n3(sp * 0.7 + 21.0));
			c = mix(c, c * vec3(0.55, 0.4, 0.55), br * 0.6);
		}
		c *= vec3(1.0) + (vec3(hash1(mk * 47.1), hash1(mk * 49.3), hash1(mk * 51.7)) - 0.5) * vec3(0.12, 0.08, 0.1);
		int env = int(vq.z + 0.5);
		float n1 = vq_n3(sp * 1.1);
		float n2 = vq_n3(sp * 3.3 + 5.0);
		if (env == VQ_SCORCHED || env == VQ_SMOULDER) {
			// Burned (the Developer 2026-10-18: "the fire burned variants dont read"): most of it charred black and
			// cracked, grey-white ash crusted on the char's tops, the flesh left between it cooked dark and blistered.
			float ch = smoothstep(0.68, 0.78, n1 + (n2 - 0.5) * 0.3 + up * 0.08);  // (scorch marks in patches, not a coat: the Developer 2026-10-18)
			float cell = vq_n3(sp * 6.0);
			float blis = smoothstep(0.55, 0.75, cell) * (1.0 - ch);
			float crk = (1.0 - smoothstep(0.0, 0.07, abs(vq_n3(sp * 4.0 + 2.0) - 0.5))) * ch;
			c = mix(c, c * vec3(0.6, 0.42, 0.32), 0.6 * smoothstep(0.52, 0.68, n1));  // (heat-browned round the marks)
			c = mix(c, vec3(0.32, 0.12, 0.07), blis * 0.7);  // (blisters)
			c = mix(c, vec3(0.022, 0.018, 0.016), ch);  // (char)
			c = mix(c, vec3(0.5, 0.48, 0.45), ch * up * smoothstep(0.55, 0.75, n2) * 0.8);  // (ash on its tops)
			c = mix(c, vec3(0.008, 0.006, 0.005), crk * 0.8);
			vq_matte += ch;
			vq_wet *= 1.0 - ch;
			if (env == VQ_SMOULDER) {
				// (still alight: the cracks glowing orange-yellow, breathing, flecks of embers, a heat glow over the char)
				float br = 0.55 + 0.45 * sin(TIME * 2.6 + n2 * 18.0 + vq.w * 50.0);
				float fleck = smoothstep(0.9, 0.95, vq_n3(sp * 14.0 + vec3(0.0, TIME * 0.3, 0.0))) * ch;
				float thin = (1.0 - smoothstep(0.0, 0.03, abs(vq_n3(sp * 4.0 + 2.0) - 0.5))) * ch;  // (only the finest of the cracks)
				vq_e += vec3(1.0, 0.36, 0.05) * thin * br * 2.6;
				vq_e += vec3(1.0, 0.55, 0.12) * fleck * 2.0;
				vq_e += vec3(0.5, 0.1, 0.02) * ch * 0.04 * br;  // (a faint heat in the char)
			}
		} else if (env == VQ_GORE) {
			// Through people: human blood over the front and the claws and mouth, smeared, sprayed, running.
			float front = smoothstep(0.25, -0.45, qp.z) * (1.0 - smoothstep(0.75, 1.1, qp.y)) + sk4.z * 0.8;
			float spl = smoothstep(0.48, 0.66, n1 * 0.6 + n2 * 0.6) + smoothstep(0.75, 0.82, vq_n3(sp * 9.0)) * 0.7;
			float g = clamp(spl * front, 0.0, 1.0);
			c = mix(c, mix(vec3(0.3, 0.012, 0.016), vec3(0.12, 0.012, 0.01), smoothstep(0.4, 0.8, n2)), g * 0.9);
			vq_wet = max(vq_wet, g * 1.3);
		} else if (env == VQ_MUD) {
			// Waded through it: caked to well up the legs, splashed higher, drying pale at the top.
			float lvl = 0.42 + (n1 - 0.5) * 0.2;
			float m2 = 1.0 - smoothstep(lvl - 0.05, lvl + 0.05, qp.y);
			m2 = max(m2, smoothstep(0.7, 0.8, n2) * (1.0 - smoothstep(0.5, 0.9, qp.y)) * 0.8);
			c = mix(c, mix(vec3(0.19, 0.14, 0.09), vec3(0.32, 0.27, 0.2), smoothstep(lvl - 0.25, lvl, qp.y)), m2 * 0.9);
			vq_matte += m2;
			vq_wet *= 1.0 - m2 * 0.8;
		} else if (env == VQ_DUST) {
			// Out of the rubble: pale concrete dust settled on everything facing up, caked in the creases.
			float d = up * smoothstep(0.3, 0.6, n1 + 0.2) + smoothstep(0.62, 0.8, n2) * 0.35;
			c = mix(c, vec3(0.62, 0.6, 0.55) * (0.85 + 0.3 * n2), clamp(d, 0.0, 1.0) * 0.85);
			c = mix(c, c * 0.85 + vec3(0.06), 0.25);
			vq_matte += d;
			vq_wet *= 1.0 - d;
		} else if (env == VQ_ASH) {
			// Wood ash settled out of a burned-out town: grey-black flakes on everything facing up, smudged.
			float a = up * smoothstep(0.35, 0.6, n1) + smoothstep(0.7, 0.85, vq_n3(sp * 6.0)) * 0.4;
			vec3 ac = mix(vec3(0.12, 0.115, 0.11), vec3(0.42, 0.4, 0.38), smoothstep(0.3, 0.8, n2));
			c = mix(c, ac, clamp(a, 0.0, 1.0) * 0.85);
			vq_matte += a;
			vq_wet *= 1.0 - a * 0.8;
		} else if (env == VQ_WET) {
			// Out of the sea or a river: soaked dark, cold-tinged, runnels down it, every surface gleaming.
			float runnel = smoothstep(0.55, 0.75, vq_n3(vec3(qp.x * 22.0, qp.y * 2.5, qp.z * 22.0) + vq.w * 9.0));
			c *= mix(vec3(0.66, 0.68, 0.72), vec3(0.5, 0.53, 0.58), runnel);
			vq_wet = max(vq_wet, 1.4 + 0.4 * runnel);
		}
		c = mix(c0, c, fade);
		vq_wet *= fade;
		vq_matte *= fade;
		vq_e *= fade;
	}
	// MATERIAL DETAIL (shaders/material_detail.gdshaderinc; the Developer 2026-11-11): up close the hide has relief that
	// answers the light. The shared organic tile (pebbled hide, raised veins, folds, pores) on the detail frame (p, the rest
	// pose's object space: it sticks to the body), a fine sample and a broad one rotated, bends the normal: the faked wet
	// sheen and rim below slide over it, and (the lighting being per vertex) the bent normal's own sun term shades the
	// colour; the creases darker and wetter, the tops drier. Chitin and the ridged shell a little flatter, eyes and teeth
	// none. Within MD_FAR tiles of detail_m (whole to MD_NEAR): the far herds take no samples.
	const float MD_NEAR = 9.0;
	const float MD_FAR = 18.0;
	vec3 md_n = NORMAL;
	float md_k = 0.0;
	vec4 md_t = vec4(0.5);
	if (mat_detail > 0.0) {  // (a uniform: the derivatives stay in uniform control flow)
		// (every hide surface, the human ones (gum, lip, human skin: the Grappler v3's whole body) too; never the teeth, nor
		// the untextured kinds' eyes and plain parts. The textured kinds' pale hide passes the untagged-tooth colour test:
		// their tagged teeth only)
		float tt = step(4.5, sf) * step(sf, 5.5);
		float md_on = (1.0 - tt) * (max(g_tex, d_tex) > 0.5 ? 1.0 : (1.0 - max(tooth, eye)) * (1.0 - step(3.5, sf) * step(sf, 4.5)));
		md_k = mat_detail * (1.0 - smoothstep(MD_NEAR, MD_FAR, dist / detail_m)) * md_on;
		vec2 ou = p / (detail_m * 0.45) + vec2(r * 3.7, r * 1.3);
		vec2 bu = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p / (detail_m * 1.6);
		mat3 fr = md_frame(NORMAL, VERTEX, p);
		md_t = texture(mat_detail_organic, ou);
		vec4 tb = texture(mat_detail_organic, bu);
		vec2 bxy = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6)) * md_nxy(tb, 1.0);
		float amp = mix(1.5, 0.9, max(hard, (sf > 1.5 && sf < 3.5) ? 1.0 : 0.0));
		md_n = normalize(mix(NORMAL, md_bend(fr, (md_nxy(md_t, 1.0) + bxy * 0.9) * amp), md_k));
		vec3 Lm = normalize((VIEW_MATRIX * vec4(beta_sun.xyz, 0.0)).xyz);
		float dl = clamp(dot(md_n, Lm) - dot(NORMAL, Lm), -0.45, 0.45);
		c *= (1.0 + dl * 1.5 * clamp(beta_sun.w * 1.6, 0.35, 1.0)) * md_hemi(INV_VIEW_MATRIX, md_n, NORMAL, 1.5);
		c *= mix(1.0, 0.62 + 0.7 * md_t.a, md_k * 0.8);  // (the creases in their own shade)
	}
	// Far off, a herd thins into the dust it raises (as the old look, above).
	c = mix(c, vec3(0.3, 0.25, 0.19), smoothstep(450.0, 2400.0, dist) * mix(0.6, 0.35, clarity.x) * (1.0 - dead_k.x));
	ALBEDO = c * mix(1.0, clarity.z, clarity.x * (1.0 - dead_k.x));  // (BETA CLARITY, as the old look's)
	// Wet: a sliding specular (faked from the sun: vertex lighting) on the flesh, harder on the
	// chitin and the teeth; light through the thin parts when it's behind them.
	float wet = g.z * (0.45 + 0.55 * smoothstep(0.3, 0.7, t.g + t.a * 0.4));
	wet = max(max(wet, bl * 1.2), max(max(tooth, gum) * 1.3, max(lip, eye * 1.4)));
	wet *= (1.0 - mud * 0.8) * ((sf > 1.5 && sf < 3.5 && chitin < 0.5) ? 0.3 : 1.0) * (1.0 - 0.45 * dead_k.x);  // (the ridged shell and rock: dull; the dead drying)
	wet = mix(wet, (0.12 + 0.75 * tx.a) * (1.0 - mud * 0.8) * (1.0 - 0.45 * dead_k.x), tex_c);  // (the v2 Tank-class: wet where its texture says: lips, gums, tendons, the bulb)
	wet *= mix(0.55, 1.0, df);  // (far off: a sparkle, not a sheen)
	wet *= 1.0 - 0.8 * eye * dead_k.y;  // (dead eyes: no gloss)
	wet = clamp(wet * (1.0 - clamp(vq_matte, 0.0, 1.0) * 0.85) + vq_wet * 0.5, 0.0, 1.6);  // (its circumstances: fresh slick, holes and gore wet; char, mud, dust, ash dull)
	wet *= mix(1.0, 0.55 + 0.8 * md_t.b, md_k);  // (MATERIAL DETAIL: wet in the creases and along the veins, the tops drier)
	ROUGHNESS = 0.9;  // (the engine's own per-vertex specular stays dull: the wet sheen is the faked one below)
	vec3 e = vec3(0.0);
	float sh = 1.0 - smoothstep(150.0, 260.0, dist);
	if (sh > 0.0) {
		vec3 L = normalize((VIEW_MATRIX * vec4(beta_sun.xyz, 0.0)).xyz);
		vec3 N = normalize(NORMAL + (vec3(t.a, t.g, t.a) - 0.5) * 0.5 * df);
		N = normalize(mix(N, md_n, md_k));  // (MATERIAL DETAIL: its bent normal where it reaches)

		vec3 H = normalize(L + VIEW);
		float nh = max(dot(N, H), 0.0);
		float hd = max(max(hard, tooth), eye);
		float sp = (pow(nh, mix(16.0, 80.0, hd)) * mix(1.0, 1.8, hd) + pow(nh, 4.0) * 0.05) * smoothstep(-0.05, 0.3, dot(N, L));
		// (in wet streaks and blobs, never a whole facet: a big flat face turned to the sun would
		// otherwise light up white from edge to edge; capped)
		float wm = mix(0.55, smoothstep(0.3, 0.72, t.g * 0.6 + t.a * 0.6 - 0.1), df);
		e = vec3(1.0, 0.95, 0.88) * min(sp * wet * mix(wm, 1.0, max(tooth, eye)) * 0.6, 0.45);


		float back = pow(max(dot(-VIEW, L), 0.0), 2.0);
		float rim = 1.0 - abs(dot(normalize(mix(N, NORMAL, md_k)), VIEW));  // (MATERIAL DETAIL: the rims off the silhouette, not off every bump)
		e += vec3(0.4, 0.4, 0.4) * rim * rim * rim * wet * (0.07 - 0.05 * bl);  // (the sky in the slime at a glancing angle)



		float tr = (sk4.x + lip * 0.8 + gum * 0.3) * (back * (0.3 + 0.7 * rim) + 0.18 * rim * rim);
		e += sss * tr * (1.0 - mud) * (1.0 - dead_k.x * 0.7);
		e += sss * rim * rim * 0.15 * md_k * flesh * (1.0 - hard) * (1.0 - mud) * (1.0 - dead_k.x);  // (MATERIAL DETAIL: a subsurface glow round the flesh's silhouette)
		e *= beta_sun.w * sh;
	}
	if (tooth_glow > 0.0 && tooth > 0.5) {
		e += c * tooth_glow * 0.7;  // (HatchCam's close-up: they read from inches away, ivory not white)
	}
	if (dead_k.y < 1.0 && eye_red > 0.5) {
		e = mix(e, vec3(1.0, 0.1, 0.05) * 2.0, 1.0 - dead_k.y);
	}
	// The Laser-class irradiating: its eyes light in steps (lglow: a third, two thirds, full), red, then
	// orange, then white-hot; only the eyes (the body keeps its own look: the tell, scripts/laser_tell.gd).
	vec3 lcol = lglow < 0.4 ? vec3(1.0, 0.1, 0.03) : (lglow < 0.75 ? vec3(1.0, 0.32, 0.08) : vec3(1.0, 0.62, 0.42));
	e += eye * lglow * lcol * (0.25 + 1.1 * lglow * lglow);
	EMISSION = e + vq_e;
	// (the sun and sky are lit per vertex (vertex_lighting) and run past too, where no shader code can hold them: by about as
	// much as the normals they came from, so the colour they multiply is taken down by that)
#ifdef CLASS_TINT
	ALBEDO = mix(ALBEDO, class_tint.rgb * dot(ALBEDO, vec3(0.3, 0.59, 0.11)) * 2.2, 0.75);  // (its colour, its own light and dark kept)
#endif
	ALBEDO /= max(dot(lit_n, lit_n), 1.0);
	// (the last net: a NaN or a runaway value, e.g. off a zero interpolated normal, never reaches the glow)
	if (!(dot(abs(ALBEDO), vec3(1.0)) < 16.0)) {
		ALBEDO = vc * 0.5;
	}
	if (!(dot(abs(EMISSION), vec3(1.0)) < 64.0)) {
		EMISSION = vec3(0.0);
	}
	}
}
