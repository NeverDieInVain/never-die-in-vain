class_name SwordGround
## THE GROUND SWORD STYLE (the Developer 2026-11-28: "work on sword animations for all styles fighting on the ground, proper human
## analogous animations and reasonably agile, that will be the ground sword style"). On its feet (not NOE, not hovering on the units,
## not in the air) with a blade in hand, the machine fights as a swordsman does: set in a guard stance (the feet apart, one leading,
## the weight breathing over them), its cuts thrown from the hips and the shoulders with the footwork under them, quick steps and
## sidesteps, a lunging thrust, each cut recovered back into the guard. Every style: two hands on the Type-79 (the Gekishin's grip),
## one hand (a rifle or the Type-92 in the other), two swords (one in each hand: the chain's cuts swap hands).
##
## The motion is a human's, all of it out of Blender (tools/ground_sword_build.sh): the cuts motion-captured (Mixamo's Great Sword
## clips two-handed, Quaternius' sword library one-handed), the guards, the steps and the thrusts authored on the same humanoid
## (tools/blender/ground_sword_author.py). SwordMocap plays them onto the machine (the hands from its shoulders scaled to its arms,
## the blade's line, the chest's turn and lean, the feet from its hips); the clips are assets/anim/ground/<name>.json.
##
## The moves (a move's index rides on the sword state as its variant: SwordCqb.code):
##   0..3  the chain: A, B, C, the finisher (the cut button, each click the next; a parry's or a riposte's counter: the finisher)
##   4     the thrust (W W + the cut button: the lunge forward, the blade driven straight out)
##   5..7  THE 360 SLASH (Q+E + the cut button, the Developer 2026-12-15, Codex's clips): 5 the move as authored (wind-up, one
##         full turn, the held finish), 6 one more turn (the keys held on: over and over, SwordCqb), 7 the finish after them
##   8..11 the steps: left, right, back, forward (a double tap of A / D / S / W: the footwork alone; the cut button after it inside
##         SwordCqb.LUNGE_PAIR turns it into that way's boosted lunge as ever)
## and the guard stance, the legs only, whenever it stands still with the blade out (MechModel: every screen, from the state).

const Chain = preload("res://scripts/sword_chain.gd")
const A := 0
const B := 1
const C := 2
const FIN := 3
const THRUST := 4
const SPIN := 5
const SPIN_LOOP := 6
const SPIN_END := 7
const SPIN_PARTS := ["", "_loop", "_end"]
const STEP := 8  # + 0 left, 1 right, 2 back, 3 forward
const CHAIN := 4  # (A, B, C, the finisher)
const CUTS := ["a", "b", "c", "fin", "thrust"]
const STEPS := ["l", "r", "b", "f"]
const DMG := [4.0, 4.0, 5.0, 9.0, 6.0, 9.0, 4.0, 4.0]  # (as the click combo's: Tank / Soldier-class one each, the finisher anything but a Destroyer-class; the 360 slash: the finisher's, each turn held on after it and its finish a cut's)
const NAMES := ["A", "B", "C", "FINISHER", "THRUST", "360 SLASH", "360 TURN", "360 FINISH", "STEP LEFT", "STEP RIGHT", "STEP BACK", "STEP IN"]


## The style a machine fights in: "dual" (a sword in each hand), "1h" (one hand on it), "2h" (both).
static func kind(m: MechModel) -> String:
	if m.sword2_held:
		return "dual"
	return "1h" if m.sword_one_hand else "2h"


## A SWORD AND A GUN (a player 2026-12-15: "sword slash swings the entire TSF's torso, affecting aiming of the gun on the offhand"; the
## Developer: "ask codex to do some new animations that are cool and dynamic but dont throw the torso so much"): the chain's own cuts,
## Codex's 1hg_a / b / c / fin: the power from the arm, the knees and the steps, the hips within 7 degrees of the front (the 1h ones
## turn up to 135) and the chest within 14, so the gun's own arm keeps it on the aim through them (Weapons.swing_gun lets it).
## Same keys, speed, live spans and chain points as the 1h cuts. Two swords and the sword + shield keep those. --gs-gun=old: as it was.
static var gun_cuts := not "--gs-gun=old" in OS.get_cmdline_user_args()


static func with_gun(m: MechModel) -> bool:
	if not gun_cuts or not m.sword_one_hand or m.sword2_held or m.shield_fitted or m.shield_gone:
		return false
	var g := 1 - m.sword_hand
	return g >= 0 and g < m.rifles.size() and not m.holster_arm[g] and not m.gun_dropped[g] and (m.hand_sword & (1 << g)) == 0


const GUN_CLIP := "ground/1hg_"


## Is this cut one linked straight on from the last (begun at its earliest link, where the two clips' poses match)? Kept per machine,
## from what it's shown doing, so another player's reads the same. A later link, out of the recovery, blends as ever.
static func gun_link(m: MechModel, nm: String, u: float) -> bool:
	var last: Array = m.get_meta("gs_link", ["", 1.0, false])  # [clip, u, linked]
	var on := bool(last[2])
	if nm != String(last[0]) or u < float(last[1]) - 0.1:
		var was := String(last[0])
		on = false
		if nm.begins_with(GUN_CLIP) and was.begins_with(GUN_CLIP) and float(last[1]) < 1.0:
			var c := SwordMocap.clip(was)
			var l: Array = c.get("live", [0.1, 0.5])
			var link := minf(float(c.get("chain", 0.6)), float(l[0]) + (float(l[1]) - float(l[0])) * CHAIN_LIVE)
			on = CUTS.find(nm.trim_prefix(GUN_CLIP)) == CUTS.find(was.trim_prefix(GUN_CLIP)) + 1 and absf(float(last[1]) - link) < LINK_NEAR
	m.set_meta("gs_link", [nm, u, on])
	return on


const LINK_NEAR := 0.05  # (of the move: a frame or two past the link at 30 fps)


static func is_gun_cut(m: MechModel, idx: int) -> bool:
	return idx >= A and idx <= FIN and with_gun(m)


## The clip of move `idx` for this machine's style (SwordMocap's name: "ground/<clip>"). Dual swords cut with the one-handed
## clips (each sword its own hand: the left's mirrored); the guard: idx -1.
static func clip_name(m: MechModel, idx: int) -> String:
	var k := kind(m)
	if idx < 0:
		return "ground/guard_" + k
	if idx >= STEP:
		return "ground/step_%s_%s" % [STEPS[clampi(idx - STEP, 0, 3)], k]
	if idx >= SPIN:  # (its own clip per style: two swords their own, not the one-handed one's)
		return "ground/%s_spin%s" % [k, SPIN_PARTS[idx - SPIN]]
	if is_gun_cut(m, idx):
		return GUN_CLIP + String(CUTS[idx])
	return "ground/%s_%s" % ["1h" if k == "dual" else k, CUTS[clampi(idx, 0, CUTS.size() - 1)]]


static func is_step(idx: int) -> bool:
	return idx >= STEP


static func is_spin(idx: int) -> bool:
	return idx >= SPIN and idx < STEP


## (of the 360 slash) where the turn held on takes over from it: SwordMocap.SPIN_B's key.
static func spin_loop_u(m: MechModel) -> float:
	var ks: Array = SwordMocap.clip(clip_name(m, SPIN)).get("keys", [])
	return float(SwordMocap.SPIN_B) / float(ks.size() - 1) if ks.size() > SwordMocap.SPIN_B + 1 else 2.0


## Give the lighter cuts more time to travel through the target. Keep
## the authored link and live fractions, steps and dedicated thrust timing.
const LIGHT_SPEED := 0.86
const CUT_SPEED := {"2h": 1.5, "1h": LIGHT_SPEED, "dual": LIGHT_SPEED}
const CHAIN_LIVE := 0.75
## THE 360 SLASH played this much faster than authored (the Developer 2026-12-15: "I think the spins need speeding up slightly",
## "yes do 20%"): the slash 1.20 -> 1.00 s, a turn held on 0.43 -> 0.36 s.
const SPIN_SPEED := 1.2


static func length(m: MechModel, idx: int) -> float:
	if idx>=0 and idx<=FIN:
		var r:=Chain.row(m,idx)
		return float(r[4]-r[0])/(60.*Chain.rate(m))
	var ln := SwordMocap.length(clip_name(m, idx))
	if is_spin(idx):  # (the 360 slash: its own speed, every style's the same; not the two-handed cuts' 1.5)
		return ln / SPIN_SPEED
	if is_step(idx) or (idx == THRUST and kind(m) != "2h"):
		return ln
	return ln / float(CUT_SPEED.get(kind(m), 1.0))


## (of the move) the cut done: the next of the chain may start from here; after it, the recovery.
static func chain_u(m: MechModel, idx: int) -> float:
	if idx>=0 and idx<=FIN:
		var r:=Chain.row(m,idx)
		return float(r[3]-r[0])/float(r[4]-r[0])
	var ch := float(SwordMocap.clip(clip_name(m, idx)).get("chain", 0.6))
	if is_step(idx) or is_spin(idx):  # (the 360 slash: its own release into the hold, never cut short mid-turn)
		return ch
	var l := live(m, idx)
	return minf(ch, l.x + (l.y - l.x) * CHAIN_LIVE)


## (of the move) the blade cutting.
static func live(m: MechModel, idx: int) -> Vector2:
	if idx>=0 and idx<=FIN:
		var r:=Chain.row(m,idx)
		return Vector2(r[1]-r[0],r[2]-r[0])/float(r[4]-r[0])
	if is_step(idx):
		return Vector2(2.0, 2.0)
	var l: Array = SwordMocap.clip(clip_name(m, idx)).get("live", [0.1, 0.5])
	return Vector2(float(l[0]), float(l[1]))


static func live_now(m: MechModel, idx: int, u: float) -> bool:
	if idx>=0 and idx<=FIN:return Chain.stroke(m,idx,u)!=0
	var l := live(m, idx)
	return u >= l.x and u <= l.y


## The sword's pose for the "ground" act (SwordMoves._target; the second sword's through target2, mirrored there). A step: the
## guard held in the hands, the clip's crouch, lean and a little of its chest turn on it; a cut or the thrust: the clip's.
static func pose(from: Dictionary, rest: Dictionary, m: MechModel, idx: int, u: float) -> Dictionary:
	if idx>=0 and idx<=FIN:return rest.duplicate() # The final rig pass solves the actual hilts.
	var nm := clip_name(m, idx)
	if SwordMocap.clip(nm).is_empty():
		return rest
	if is_step(idx):
		var k := SwordMocap.pose_at(m, nm, u)
		var w := SwordMocap.leg_w(u)
		var r := rest.duplicate()
		r["crouch"] = lerpf(float(rest.get("crouch", 0.0)), maxf(float(rest.get("crouch", 0.0)), float(k["crouch"])), w)
		r["lean"] = float(rest.get("lean", 0.0)) + float(k["lean"]) * 0.5 * w
		r["twist"] = float(rest.get("twist", 0.0)) + float(k["twist"]) * 0.4 * w
		if u < SwordMocap.BLEND_IN * 2.0:
			return SwordMoves.lerp_pose(from, r, SwordMoves.soft(u / (SwordMocap.BLEND_IN * 2.0)))
		return r
	if is_spin(idx):  # (THE 360 SLASH, two swords: the left blade's own keys, not the right's mirrored)
		var second := SwordMoves._second
		return SwordMoves.floor_pose(spin_low(m, SwordMocap.pose(from, rest, m, nm + "_left" if second else nm, u, second)))
	if idx <= FIN and m.gs_move > 0.0:
		var moving := traveling_pose(m, idx, u, from, rest, SwordMoves._second)
		if m.gs_move >= 1.0:
			return moving
		return SwordMoves.lerp_pose(SwordMoves.floor_pose(SwordMocap.pose(from, rest, m, nm, u)), moving, m.gs_walk_weight())
	return SwordMoves.floor_pose(SwordMocap.pose(from, rest, m, nm, u))  # (never past MAX_DOWN below level: a low cut's tip went into the road)


## THE LOW TURN (SwordCqb.SPIN_LOW): the 360 slash's blade tipped down onto the small BETA round it, whichever way it points, the
## fists a little with it, the body as authored. How far: the player's own from SwordCqb, another's off the arms' pitch it sends.
static func spin_low(m: MechModel, p: Dictionary) -> Dictionary:
	var pitch := m.aim.x
	if Game.sword != null and Game.sword.model == m:
		pitch = Game.sword.jump_slash_pitch(pitch)
	var k := clampf(rad_to_deg(pitch) / SwordCqb.SPIN_LOW, 0.0, 1.0)
	var off := minf(SwordCqb.SPIN_LOW - float(p["pitch"]), 0.0) * k
	if off >= 0.0:
		return p
	var q := p.duplicate()
	var side := Basis(Vector3.UP, deg_to_rad(float(p["yaw"]))) * Vector3.RIGHT
	q["pitch"] = float(p["pitch"]) + off
	if p.has("edge"):
		q["edge"] = Basis(side, deg_to_rad(off)) * (p["edge"] as Vector3)
	q["f"] = (p["f"] as Vector3) + Vector3(0.0, off * SwordMoves.AIM_DROP * 0.5, 0.0)
	return q


## Which clip has the legs now, from the model's sword state (every screen): [name, u, mirrored] or [] for none. A move of the
## first sword's; else the second's (dual: the left hand's cut, its footwork mirrored).
static func legs(m: MechModel) -> Array:
	if Chain.active(m):return []
	if m.get_meta("gs_walk", false):  # (THE CHAMBERED BLADE held while it moves, SwordCqb._ch_set / _ground_tick: the legs are the walk's own, not the frozen cut's)
		return []
	if m.sword_act == "ground":
		return [clip_name(m, m.sword_var), m.sword_u, false]
	if m.sword2_held and m.sword2_act == "ground":
		return [clip_name(m, m.sword2_var), m.sword2_u, true]
	return []


## The guard stance's loop at time t (s): its own clip's place, 0..1.
static func guard_u(m: MechModel, t: float) -> float:
	var ln := SwordMocap.length(clip_name(m, -1))
	return fposmod(t, ln) / ln if ln > 0.0 else 0.0


## The attack and the stride have separate clocks. Use the pilot's actual
## velocity, never the rendered hips (they include the planted clip's own step).
## When the pilot stops, finish that combination without suddenly turning
## back into the middle of a captured pivot.
static func gait(m: MechModel, velocity: Vector3, dt: float, on_feet: bool) -> void:
	var moving := on_feet and Vector2(velocity.x, velocity.z).length() > (0.6 if m.gs_move > 0.0 else 1.2)
	var cut := (m.sword_act == "ground" and m.sword_var <= FIN) or (m.sword2_held and m.sword2_act == "ground" and m.sword2_var <= FIN)
	if not on_feet:
		m.gs_move = 0.0
	elif moving or (cut and m.gs_move > 0.0):
		m.gs_move = minf(1.0, m.gs_move + dt / (0.16 if cut else 0.08))
	else:
		m.gs_move = maxf(0.0, m.gs_move - dt / 0.14)


## Four cuts around a forward-facing waist. Keep the hilt to the sword
## side on a one-handed cut. Two hands can carry it further across the body.
## Every pair is a chamber and a follow-through in torso space.
const TRAVEL_CUTS := [
	[Vector3(2.45, 3.65, -3.85), -48.0, 47.0, Vector3(-1.55, 0.65, -4.10), 66.0, -28.0],
	[Vector3(-1.65, 0.65, -3.90), 55.0, -29.0, Vector3(2.35, 3.45, -4.30), -61.0, 38.0],
	[Vector3(2.60, 2.70, -3.80), -67.0, 16.0, Vector3(-1.80, 1.75, -4.30), 74.0, -7.0],
	[Vector3(-1.35, 4.25, -3.95), 47.0, 61.0, Vector3(2.60, 0.40, -4.15), -57.0, -33.0]
]


static func cut_arc(m: MechModel, idx: int, u: float, second: bool) -> Dictionary:
	var win := live(m, idx)
	var dual := m.sword2_held
	var reverse := idx == 1 or idx == FIN
	# The second hand cuts inward. Stagger the two finishing edges vertically.
	var row: Array = TRAVEL_CUTS[0 if dual and idx == 1 else idx]
	if dual and idx == 1:
		reverse = false
	var t := clampf(inverse_lerp(win.x, minf(win.y, chain_u(m, idx)), u), 0.0, 1.0)
	var sweep := smoothstep(0.18, 0.97, t)
	var reach := sin(PI * sweep)
	var h: Vector3 = (row[0] as Vector3).lerp(row[3], sweep)
	var yaw := lerpf(row[1], row[4], sweep)
	var pitch := lerpf(row[2], row[5], sweep)
	var sign_x := -1.0 if reverse else 1.0
	var heavy := not dual and not m.sword_one_hand
	var twist := sign_x * lerpf(-21.0, 28.0, sweep)
	if not heavy:
		h.x = 2.55 + h.x * 0.55
		h.y -= 0.30
		yaw += 13.0
		twist *= 0.76
	if dual and idx == FIN:
		h.y += -0.80 if second else 0.65
		pitch += -9.0 if second else 3.0
	h.z -= reach * (1.6 if heavy else 2.6)
	# Roll the edge into the cut. Never interpolate opposing normals.
	var rising := idx == 1 and not dual
	var edge := Vector3(-sign_x, 0.65 if rising else (-0.12 if idx == 2 else -0.74), -0.55)
	return {"f": h, "yaw": yaw, "pitch": pitch, "edge": edge, "twist": twist,
		"lean": 1.0 + (7.0 if heavy else 4.5) * reach, "crouch": 0.10 + 0.16 * reach}


static func traveling_pose(m: MechModel, idx: int, u: float, from: Dictionary, rest: Dictionary, second: bool) -> Dictionary:
	var q := cut_arc(m, idx, u, second)
	var src := from
	if m.sword2_held:
		# target2 mirrors and spreads after this. Its previous pose was already spread.
		q.f.x -= SwordMoves.DUAL_SPREAD
		q.yaw += SwordMoves.DUAL_SPLAY
		src = from.duplicate()
		src.f.x -= SwordMoves.DUAL_SPREAD
		src.yaw += SwordMoves.DUAL_SPLAY
	elif m.sword_hand == 0:
		q = SwordMoves.mirror(q)
	var win := live(m, idx)
	var ready := lerpf(win.x, minf(win.y, chain_u(m, idx)), 0.22)
	var back := maxf(win.y, chain_u(m, idx))
	if u < ready:
		return SwordMoves.lerp_pose(src, q, smoothstep(0.0, ready, u))
	if u > back:
		return SwordMoves.lerp_pose(q, rest, smoothstep(back, 1.0, u))
	return q
