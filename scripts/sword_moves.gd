class_name SwordMoves
## The Type-79's moves (the Developer 2026-10-15: the CQB module, the two-handed hold first): where the
## sword is held at each moment of each move, in the torso's frame, as keyed poses blended over the move's
## progress u (0..1). MechV3.sword_pose puts both fists on the grip there (two-bone IK); SwordCqb runs
## the moves (input, timing, the blade's hits, parry and guard); a remote pilot's model plays them from
## the synced act / variant / progress (MechModel.sword_*).
##
## A pose: {"f": the right fist's middle (torso frame, m), "yaw" / "pitch": the grip's axis (degrees: yaw
## + to the left, pitch + up; 0 / 0 straight ahead, level), "edge": the way the edge faces (torso frame,
## any length: made square to the blade), "twist": the chest's turn on the hips (degrees, + to the left),
## "lean": the chest pitched over (degrees, + forward), "crouch": the knees bent into it (0..1, the jump
## crouch's), "left": the left hand on the grip (1) or free at the side (0)}. Every move starts from the
## pose the sword was in when it began (MechModel._sword_from): a chain flows from the last cut's end, a
## parry from wherever the blade was.
##
## Moves (MechModel.sword_act):
##   ""        at rest: the middle guard on the legs, braced out at the side and trailing in NOE
##             (blended by the stance); u eases from the last move's end in RETURN_LEN
##   "draw"    from its pylon (the right one): the pylon swings up over the shoulder and runs the hilt
##             forward, the right hand takes it, pulls it off forward, brings it up over and down into
##             the guard, the left hand joining (DRAW_LEN; the hand-over at DRAW_TAKE)
##   "sheathe" the same back: up, onto the slide, let go, the pylon takes it down (SHEATHE_LEN)
##   "ready"   variant 0..2: LMB held, the slash's wind-up reached (READY_IN) and held still, aimed live at the
##             blade cursor; let go and it's the slash from there (its aim latched: MechModel._sword_lock)
##   "slash"   variant 0..2 (SLASHES): wind up (a beat held at the top), the cut (fast through the
##             middle, overshooting a little), settle, recover (SLASH_LEN); aimed: the wind-up and the cut
##             turned onto the aim (AIM_PITCH / AIM_YAW at most); the body leans and crouches into it
##   "parry"   the blade driven out across the body (PARRY_LEN), then into the held block
##   "guard"   the high guard, held (RMB held after a parry)
##   "arc"     the blade out low to the side the hull is turning to, for a pivot (variant +-1) or a spin
##             (+-2), crouched into it: the body's turn sweeps it round (u: the turn's progress)

const SLASH_LEN := 0.95  # s, the whole quick slash (wind-up, cut, recover)
const SLASH_CUT := Vector2(0.37, 0.6)  # the cut: from the wind-up's end to the follow-through (fractions of SLASH_LEN)
const SLASH_HOLD := 0.27  # the wind-up reaches the top here, then holds a beat (to SLASH_CUT.x)
const SLASH_OVER := 1.08  # the cut runs this far past the follow-through key, then settles back (to SLASH_SETTLE)
const SLASH_SETTLE := 0.76
const READY_IN := 0.4  # s: LMB down, wound up (the ready pose held while LMB is)
const SLASH_CHAIN := 0.5  # a tap from this far into a slash queues the next one, which starts at the cut's end
const PARRY_LEN := 0.45
const PARRY_RISE := 0.38  # fraction of PARRY_LEN before a Destroyer brace is ready
const DRAW_LEN := 2.0  # (1.5 played fast and jumpy, the Developer 2026-11-11: "smoothe it out")
const DRAW_TAKE := 0.4  # (fraction of DRAW_LEN: the hand closes on the hilt; the sword leaves the pylon)
const SHEATHE_LEN := 1.4
const SHEATHE_LET := 0.6  # (fraction: the hand lets go on the slide)
const RETURN_LEN := 0.3
## The sword's pylon carrying it stowed: this far up its deploy (0 folded flat down the back, 1 over the
## shoulder), so the blade rides a little off the back.
const STOW_RAISE := 0.25
const ARC_COIL := 40.0  # degrees the chest winds the other way before the arc (the blade with it)
const ARC_LEAD := 18.0  # and leads the turn by, once it's going
const ARC_PIVOT_WIND := 90.0  # degrees the pivot's blade starts chambered back across the body (its cut: 270)
const ARC_IN := 0.15  # (fraction of the turn: the blade swung out to the side)
const ARC_FOLLOW := 32.0  # degrees the spin's blade carries on round past the turn's end (its follow-through)
const PIVOT_END_K := 0.45  # (the low pivot's finish: from the low arc (0) toward the high one (1): chest height)
const AIM_PITCH := Vector2(-60.0, 45.0)  # degrees: how far a cut turns down / up onto the aim (PilotMech.BLADE_PITCH)
const AIM_YAW := 60.0  # (either side: the blade cursor's reach, PilotMech.BLADE_YAW)
const AIM_TWIST := 0.45  # of the aim's yaw the chest turns with it (the arms do the rest)
const GUARD_FOLLOW := 0.8  # of the aim's yaw the guard, the parry and the high guard turn toward it
const GUARD_PITCH := 0.5  # and of its pitch: the guard lowered / raised with the aim
## The blade cursor's height (the Developer 2026-10-15): aimed low the whole machine sinks into it (the
## knees: CROUCH_LOW of the jump crouch at AIM_PITCH.x), the chest over; aimed up it stands right up
## (no crouch at all by AIM_PITCH.y), the chest back. On the legs, in every move but the draw / sheathe.
const CROUCH_LOW := 0.95
const LEAN_LOW := 10.0  # degrees of extra lean at the lowest aim
const LEAN_HIGH := -6.0  # (the chest back, aimed right up)
const AIM_PIVOT := Vector3(0.0, 2.6, -0.6)  # (torso frame: the aimed cut turns about the chest for the yaw)
const AIM_DROP := 0.06  # m the fists drop per degree of aim down (rise per degree up)
const AIM_REACH := 0.025  # m they reach out per degree off level
const BLADE := 9.0  # m from the fist to the tip, near enough (the Type-79's blade along the grip's line)
## The left palm hanging free (torso frame) while the right hand alone has the sword (draw / sheathe).
const LEFT_FREE := Vector3(-2.75, -1.3, -1.3)

## The middle guard (centred and well out in front: the left arm clear of the chest; from the seat the
## blade is kept off the reticle by FpArms.SWORD_FP_OFFSET) and the high guard (RMB held: the blade up in front of the head, edge out).
const GUARD := {"f": Vector3(0.2, 0.9, -5.0), "yaw": -4.0, "pitch": 58.0,  # (pitch 58, was 34: more upright, the Developer 2026-10-16)
	 "edge": Vector3(0, -1, -0.3), "twist": 0.0, "crouch": 0.12}
## The guard with the sword in ONE hand, a gun or the shield in the other (the Developer 2026-11-06: "sword held to the
## right, down and to the right a bit rather than perfectly central"): the fist low at the hip, out to its own side, the
## blade forward, up a little and out: clear of the middle of the view from the seat. Written for the right; mirrored
## for the left (a shield on the right).
## A COMBAT READY guard (the Developer 2026-11-11: "a good combat ready pose for gun + 1h sword"): the knees bent, the sword
## shoulder brought forward, the fist ahead of the right hip and the blade driven forward and up at the enemy on a diagonal, the
## tip in toward the line ahead but right of it (the view from the seat clear); the edge down and out. Was the blade hanging out
## to the side (f 3.1, -0.2, -3.5, yaw -26, pitch 26, crouch 0.08).
const GUARD_ONE := {"f": Vector3(2.7, 0.5, -4.4), "yaw": -16.0, "pitch": 30.0, "edge": Vector3(0.35, -1, -0.2), "twist": 8.0, "lean": 5.0, "crouch": 0.26}
## THE STANCES (the Developer 2026-11-11: "more interesting poses, your best judgement"; the old centred upright guard read as
## "boringly holding it straight out in front"). Two hands: HASSO, the hands up by the right shoulder, the blade up and back
## over it, the edge to the front, the right shoulder drawn back and the knees bent: coiled to cut, the middle of the view clear.
## Dual swords: high and low (two-sword school), the right blade up and back by the shoulder as the hasso, the left low and
## forward on the line, its point at the enemy (DUAL_LO is written for the right and mirrored into the left, as the second's are).
const HASSO := {"f": Vector3(0.9, 2.6, -1.8), "yaw": -120.0, "pitch": 70.0, "edge": Vector3(0, 0.2, -1), "twist": -12.0, "lean": 4.0, "crouch": 0.25}
## The Gekishin's own (finger hands, the F-4: the Developer's Pose Lab guard, docs/poses/2026-11-13_14-58-28 "swordguard2 - done",
## the sword read off it in the torso's frame by pose_lab --pl-dump): the blade near upright in front of the chest's middle, the edge out;
## the body as the hasso's.
const HASSO_FH := {"f": Vector3(0.06, 2.77, -4.13), "yaw": -114.8, "pitch": 82.5, "edge": Vector3(-0.06, 0.06, -1), "twist": -12.0, "lean": 4.0, "crouch": 0.25,
	"pads": [Quaternion(0.4921, 0.0418, -0.1553, 0.8556), Quaternion(0.3005, 0.1919, 0.0517, 0.9328)]}  # (the shoulder blocks as the Developer posed them, torso frame: pose_lab --pl-dump "pads")
const DUAL_HI := {"f": Vector3(1.4, 3.0, -3.4), "yaw": -170.0, "pitch": 75.0, "edge": Vector3(0, 0.2, -1), "twist": -8.0, "lean": 5.0, "crouch": 0.25}
const DUAL_LO := {"f": Vector3(1.0, 1.0, -3.0), "yaw": -12.0, "pitch": 12.0, "edge": Vector3(0.3, -1, 0), "twist": -8.0, "lean": 5.0, "crouch": 0.25}
## The Gekishin's own dual stance (finger hands, the F-4: the Developer's Pose Lab save docs/poses/2026-11-15_14-55-18, "my attempt at a
## cool dual wield pose - equal grip both sides"; the swords read off it in the torso's frame by pose_lab --pl-dump, the left mirrored
## into the right as the second's are): the arms down at the sides, each blade held low and swept out and down, like wings. The body
## as the old dual's. Each fist where the posed hand is (the swords had been slid ~0.8 m along the hands: the game's own grip, --pl-dump
## "sword_by_hand"), the blades at the posed angles. Written less the dual spread (spread() adds DUAL_SPREAD / DUAL_SPLAY back);
## "posed" 1: in reach as posed (MechV3.sword_reach leaves it; the arms near straight).
const DUAL_HI_FH := {"posed": 1.0, "f": Vector3(3.95, -1.63, -0.2), "yaw": -41.5, "pitch": -12.5, "edge": Vector3(-0.12, -0.97, 0.2), "twist": -8.0, "lean": 5.0, "crouch": 0.25,
	"pads": [Quaternion(-0.0251, -0.0013, -0.0508, 0.9984), Quaternion(0.009, -0.0004, 0.046, 0.9989)]}  # (the shoulder blocks as posed: --pl-dump "pads")
const DUAL_LO_FH := {"posed": 1.0, "f": Vector3(4.44, -1.77, 0.05), "yaw": -55.7, "pitch": -19.0, "edge": Vector3(-0.41, -0.89, -0.17), "twist": -8.0, "lean": 5.0, "crouch": 0.25}
const HIGH_OLD := {"f": Vector3(0.2, 2.5, -4.6), "yaw": 8.0, "pitch": 62.0, "edge": Vector3(0, -0.2, -1), "twist": -6.0, "lean": -4.0}
## THE HELD BLOCK, candidates (the Developer 2026-10-16: it must read as blocking, not the ready guard;
## --block-style=N for the comparison shots): 0 the old high guard; 1 the HANGING GUARD, the blade level
## across above the head, edge up and out (a roof: the classic block silhouette); 2 the CROSS BLOCK, the
## blade slanted across the waist with the tip to the left; 3 the WALL, the blade near
## upright square in front of the body's middle, the flat to the enemy, crouched behind it.
const BLOCKS := [
	{"f": Vector3(0.2, 2.5, -4.6), "yaw": 8.0, "pitch": 62.0, "edge": Vector3(0, -0.2, -1), "twist": -6.0, "lean": -4.0},
	{"f": Vector3(1.6, 4.2, -3.2), "yaw": 88.0, "pitch": 6.0, "edge": Vector3(0, 1, -0.4), "twist": -10.0, "lean": -6.0, "crouch": 0.35},
	{"f": Vector3(0.85, -0.4, -4.65), "yaw": 52.0, "pitch": 23.0, "edge": Vector3(0, 0.35, -1), "twist": -6.0, "lean": 10.0, "crouch": 0.45},
	{"f": Vector3(0.0, 1.0, -4.4), "yaw": 0.0, "pitch": 80.0, "edge": Vector3(1, 0, 0), "twist": 0.0, "lean": 10.0, "crouch": 0.65},
]
static var BLOCK_STYLE := 2  # (the cross block: the Developer 2026-10-16 "try cross block", may go back to 0, the old high guard)
static var HIGH: Dictionary = BLOCKS[2]


## The prow is below eye level. Catch it across the strong part of the
## blade, give at the elbows, then drive the shoulder into the grip. The
## off-hand blade sits behind the main edge instead of cutting through it.
static func ram_guard(m: MechModel, from: Dictionary, second: bool) -> Dictionary:
	var air := not m.grounded
	var recoil := m._ram_recoil
	var drive := m._ram_burn
	var lean := (22.0 if air else 16.0) + 11.0 * drive - 15.0 * recoil
	var q := {"edge": Vector3(0.0, 0.18, -1.0), "lean": lean, "twist": -3.0, "crouch": 0.74}
	var w := soft(m._ram_w)
	if m.sword2_held:
		q.f = Vector3(-3.25 if second else 3.05, 1.2 if second else 1.5, -4.45 if second else -5.32)
		q.yaw = -72.0 if second else 72.0
		q.pitch = 40.0 if second else 36.0
		if air:
			q.f.y -= 0.6
			q.pitch -= 12.0
		q.f += Vector3(0.0, 0.32 * recoil, 0.98 * recoil - 0.32 * drive)
		q.pitch += 6.0 * recoil
	else:
		# Split the hands across the crest. The hilt comes over the right
		# hip and the off hand catches the spine near the middle of the blade.
		# In the air reach down first. As the torso pitches into thrust,
		# pull the guard up to keep the blade on the sloping carapace.
		q.f = Vector3(3.55, 2.90, -3.75)
		if air:
			q.f.y = lerpf(-0.40, 2.15, w) + 0.80 * drive - 1.15 * recoil
			q.f.z = lerpf(-4.95, -3.75, w)
		q.f += Vector3(0.0, 0.22, 0.63) * recoil
		q.yaw = 78.0 if air else 87.0
		q.pitch = (-9.0 if air else 13.0) + 4.0 * recoil
		q.twist = -4.0
		q.lean = lerpf(33.0, lean - 3.0 * drive + 11.0 * recoil, w) if air else lerpf(8.0, lean, w)
		q.crouch = lerpf(0.57, 0.74, w)
		w = maxf(w, soft(m.half_guard))
	var pose := lerp_pose(from, q, w)
	if not m.sword2_held and w > 0.0:
		pose["half"] = w
	return MechV3.sword_reach(m, pose, (0 if second else 1) if m.sword2_held else -1)


static func set_block_style(n: int) -> void:
	BLOCK_STYLE = clampi(n, 0, BLOCKS.size() - 1)
	HIGH = BLOCKS[BLOCK_STYLE]
## The parry's sweep: the blade thrown up across the front, level and to the left, the edge up and out.
## Intercept at Grappler height, then take the weight back into bent elbows.
## The dual keys precede spread() and mirror(). Keep the right blade farther
## forward so the two edges cross in silhouette without occupying the same plane.
const PARRY := {"f": Vector3(1.0, -0.3, -5.35), "yaw": 59.0, "pitch": 16.0, "edge": Vector3(0, 0.5, -1), "twist": -4.0, "lean": 14.0, "crouch": 0.54}
const DUAL_PARRY := {"f": Vector3(1.25, -0.45, -5.3), "yaw": 79.0, "pitch": 37.0, "edge": Vector3(0, 0.4, -1), "lean": 10.0, "crouch": 0.48}
const DUAL_BLOCK := {"f": Vector3(1.0, -0.55, -4.65), "yaw": 75.0, "pitch": 41.0, "edge": Vector3(0, 0.3, -1), "lean": 7.0, "crouch": 0.40}


static func block_pose(m: MechModel, tb: Basis, intercept: bool) -> Dictionary:
	var pose := PARRY if intercept else HIGH
	if m.sword2_held and BLOCK_STYLE == 2:
		pose = DUAL_PARRY if intercept else DUAL_BLOCK
		if _second:
			pose = pose.duplicate()
			pose["f"] += Vector3(0.0, -0.15, 1.35)
			pose["pitch"] += 2.0
	# target2 mirrors this pose afterwards. Both blades need to track the same bearing.
	return follow(pose, m, tb, _second)
## NOE: braced at the right hip, the blade out to the side and trailing ~45 degrees behind, angled
## down to reach the ground's BETA; the edge leading (forward). Its yaw / pitch / edge are the HULL's
## (the machine's own frame: level, nose ahead), turned into the torso's (pitched far over in the
## glide) by brace(); the fist's place is the torso's.
## NOE's NEW HOLDS (the Developer 2026-10-16), one-handed ("left" 0: the other hand free): by default the
## sword POINTING DOWN at the ground under the machine, the edge forward: its tip cuts what you fly over;
## that side's button HELD, the ARM OUT SIDEWAYS with the blade out level to that side, a little trailing:
## fly-by draw cuts. (Were: 45 degrees down and trailing at the hip, raised level when held.)
const BRACE := {"f": Vector3(1.9, -1.0, -0.6), "yaw": -10.0, "pitch": -84.0, "edge": Vector3(0, 0, -1), "twist": -6.0, "left": 0.0}
## Held out (the side's button held).
const BRACE_RAISED := {"f": Vector3(3.4, 0.5, -0.4), "yaw": -98.0, "pitch": -12.0, "edge": Vector3(0, 0, -1), "twist": -14.0, "left": 0.0}
## NOE's drive-by sweep (SwordCqb "sweep", the Developer 2026-11-07), in the hull's frame as BRACE (the right side;
## brace() mirrors it): wound back, the blade trailing out behind, then swung wide forward round the side past the BETA
## to out ahead, then back into the brace. A RISING diagonal (2026-11-07, the Developer: a level sweep read as a line
## from the chase camera): low behind the hip, high ahead past the shoulder. SWEEP_IN / SWEEP_OUT: the swing's start and end (of the sweep).
const SWEEP_BACK := {"f": Vector3(3.0, -0.9, 1.4), "yaw": -150.0, "pitch": -50.0, "edge": Vector3(0, 0, -1), "twist": -16.0, "left": 0.0, "lean": 4.0}
const SWEEP_FWD := {"f": Vector3(3.3, 1.8, -2.6), "yaw": -32.0, "pitch": 30.0, "edge": Vector3(-1, 0, -0.3), "twist": -8.0, "left": 0.0, "lean": -6.0}
const SWEEP_IN := 0.24
const SWEEP_OUT := 0.56
const BRACE_LEFT := 1  # (MechModel.sword_brace bits)
const BRACE_UP := 2
## The draw from the right pylon (deployed: flat over the shoulder, its slide run forward): the hilt
## where the slide presents it (MechV3.PYLON_SWORD on the presented slide, torso frame), the blade
## lying back along the plate, edge up; pulled forward off it; up over the head; and the right arm
## hanging free once it's back on the pylon.
const TAKE := {"f": Vector3(2.15, 5.96, 0.7), "yaw": 180.0, "pitch": 0.0, "edge": Vector3(0, 1, 0), "twist": -8.0, "left": 0.0}
const PULL := {"f": Vector3(2.0, 5.1, -2.7), "yaw": 180.0, "pitch": 6.0, "edge": Vector3(0, 1, 0), "twist": -14.0, "left": 0.0}
const OVER := {"f": Vector3(1.1, 4.1, -2.9), "yaw": 175.0, "pitch": 82.0, "edge": Vector3(0, 0, -1), "twist": -6.0, "left": 0.2}
## (2026-10-18, the Developer: "check the sword deployment and holstering ... the arm doesn't go too far back and clip
## into its body": straight from the guard to the hilt on the shoulder, and back down from it, the hand went through the
## side of the head. It swings round outside it, by REACH: out past the shoulder, in front of it, at the hilt's height.)
const REACH := {"f": Vector3(3.5, 5.3, -1.6), "yaw": 180.0, "pitch": 0.0, "edge": Vector3(0, 1, 0), "twist": -8.0, "left": 0.0}
const FREE := {"f": Vector3(2.7, -1.5, -1.3), "yaw": -175.0, "pitch": -82.0, "edge": Vector3(0, 0, -1), "twist": 0.0, "left": 0.0}
## The arc (pivot / spin): out to one side (x mirrored by the turn's way), low and angled down so the
## sweep goes through a Tank-class's height round you (and further down / up with the aim), the knees
## bent and the chest over into it.
## (2026-10-17, the Developer: pointing at the ground looked silly; low or high by what's near, SwordCqb):
## LOW, the default, the machine crouched right down and leaning in, the blade angled just enough to sweep
## through Tank / Soldier-class height; HIGH (a Grappler-class or bigger in reach), standing, the blade level
## at its chest's height.
const ARC := {"f": Vector3(2.6, -1.4, -3.2), "yaw": -82.0, "pitch": -28.0, "edge": Vector3(0, 0, -1), "twist": 0.0, "crouch": 1.0, "lean": 16.0}
const ARC_HIGH := {"f": Vector3(2.8, 2.4, -3.4), "yaw": -84.0, "pitch": 2.0, "edge": Vector3(0, 0, -1), "twist": 0.0, "crouch": 0.15, "lean": 2.0}
## The chain: [wind-up, follow-through] per variant. 0: down from high right to low left (kesa), rearing
## back then driving down into a crouch; 1: up from low left to high right, rising out of it; 2: level,
## right to left at the chest.
const SLASHES := [
	[{"f": Vector3(2.2, 3.7, -2.2), "yaw": -35.0, "pitch": 76.0, "twist": -24.0, "lean": -7.0},
		{"f": Vector3(-1.4, -1.3, -3.9), "yaw": 50.0, "pitch": -50.0, "twist": 28.0, "lean": 14.0, "crouch": 0.55}],
	[{"f": Vector3(-1.6, -1.1, -3.5), "yaw": 58.0, "pitch": -44.0, "twist": 24.0, "lean": 10.0, "crouch": 0.45},
		{"f": Vector3(2.1, 3.5, -3.0), "yaw": -48.0, "pitch": 52.0, "twist": -28.0, "lean": -6.0}],
	[{"f": Vector3(2.6, 1.7, -1.9), "yaw": -100.0, "pitch": 6.0, "twist": -38.0, "crouch": 0.25},
		{"f": Vector3(-2.1, 1.5, -3.3), "yaw": 92.0, "pitch": -2.0, "twist": 38.0, "lean": 6.0, "crouch": 0.3}],
]


static func dir_of(p: Dictionary) -> Vector3:
	var y := deg_to_rad(float(p["yaw"]))
	var pt := deg_to_rad(float(p["pitch"]))
	return Vector3(-sin(y) * cos(pt), sin(pt), -cos(y) * cos(pt))


## a .. b at t (t may run past 1: an overshoot along the same path).
static func lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var ea: Vector3 = a.get("edge", Vector3(0, -1, 0))
	var eb: Vector3 = b.get("edge", Vector3(0, -1, 0))
	var q := {"f": (a["f"] as Vector3).lerp(b["f"], t), "yaw": lerpf(a["yaw"], b["yaw"], t), "pitch": lerpf(a["pitch"], b["pitch"], t),
		"edge": ea.normalized().lerp(eb.normalized(), clampf(t, 0.0, 1.0)), "twist": lerpf(a.get("twist", 0.0), b.get("twist", 0.0), t),
		"lean": lerpf(a.get("lean", 0.0), b.get("lean", 0.0), t), "crouch": clampf(lerpf(a.get("crouch", 0.0), b.get("crouch", 0.0), t), 0.0, 1.0),
		"left": clampf(lerpf(a.get("left", 1.0), b.get("left", 1.0), t), 0.0, 1.0)}
	# Let the left hand travel back around the guard on an early release.
	if a.has("half") and t < 1.0:
		q["half"] = float(a.half) * (1.0 - maxf(0.0, t))
	if a.has("posed") or b.has("posed"):  # (a Developer-posed stance: kept as posed by MechV3.sword_reach, eased in and out)
		q["posed"] = lerpf(float(a.get("posed", 0.0)), float(b.get("posed", 0.0)), clampf(t, 0.0, 1.0))
	if a.has("pads") or b.has("pads"):  # (the shoulder blocks as posed, where a key has them: PADS_*; eased in and out by "pad_w")
		var pa: Array = a.get("pads", b.get("pads"))
		var pb: Array = b.get("pads", pa)
		var tc := clampf(t, 0.0, 1.0)
		q["pads"] = [(pa[0] as Quaternion).slerp(pb[0], tc), (pa[1] as Quaternion).slerp(pb[1], tc)]
		q["pad_w"] = lerpf(1.0 if a.has("pads") else 0.0, 1.0 if b.has("pads") else 0.0, tc) if not (a.has("pad_w") or b.has("pad_w")) else lerpf(float(a.get("pad_w", 1.0 if a.has("pads") else 0.0)), float(b.get("pad_w", 1.0 if b.has("pads") else 0.0)), tc)
	return q


static func soft(t: float) -> float:
	return smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))


## t's share of the span a .. b, eased.
static func span(t: float, a: float, b: float) -> float:
	if is_equal_approx(a, b):
		return 1.0 if t >= b else 0.0  # (no span at all: never 0 / 0)
	return soft((t - a) / (b - a))


## The pose at rest: the middle guard on the legs, the brace in NOE (by the stance). tb: the torso's
## basis in the model's frame (the brace is laid out in the hull's).
static func rest(m: MechModel, tb := Basis.IDENTITY) -> Dictionary:
	var s := smoothstep(0.25, 0.85, m.stance)
	var stance: Dictionary = HASSO_FH if TsfHands.has(m) else HASSO
	if m.sword2_held:
		if TsfHands.has(m):
			stance = DUAL_LO_FH if _second else DUAL_HI_FH
		else:
			stance = DUAL_LO if _second else DUAL_HI
	var g := follow(stance, m, tb)
	if m._one_k > 0.0:  # (one-handed: down and out to its own side, eased across as the other hand lets go or takes it)
		g = lerp_pose(g, follow(GUARD_ONE if m.sword_hand == 1 else mirror(GUARD_ONE), m, tb), soft(m._one_k))
	if s <= 0.0:
		return g
	var b := brace(tb, m.sword_brace)
	return b if s >= 1.0 else lerp_pose(g, b, s)


## A guard (or the parry) turned toward the aim's yaw (GUARD_FOLLOW of it): the blade cursor.
static func follow(p: Dictionary, m: MechModel, tb: Basis, mirrored := false) -> Dictionary:
	var off := aim_offset(m, tb)
	var o := Vector2(off.x * GUARD_PITCH, (-off.y if mirrored else off.y) * GUARD_FOLLOW)
	return p if o.length() < 0.5 else aimed(p, o)


## BRACE with its blade and edge turned from the hull's frame into the torso's. mode (MechModel.sword_brace):
## + BRACE_LEFT the left side (mirrored), + BRACE_UP raised out level with the machine (BRACE_RAISED).
static func brace(tb: Basis, mode := 0) -> Dictionary:
	return braced(tb, BRACE_RAISED if mode & BRACE_UP else BRACE, mode)


## THE FLOURISH at u (SwordCqb "flourish", the Developer 2026-11-08): from the guard the fist lifts a little out to its
## side and the blade's spun a full turn round the wrist (tip forward and down, under, back and up over), the edge
## leading, then back into the guard. Variant 1 (both hands on the grip): the bigger wheel, out at the right side.
const FLOURISH_LIFT := Vector3(1.5, 1.4, -0.9)  # m the fist comes up, out and forward for the twirl (the blade clears the ground and its own thigh: GPT's check)
const FLOURISH_WHEEL := {"f": Vector3(3.6, 0.9, -2.6), "yaw": 0.0, "pitch": 30.0, "edge": Vector3(0, -1, -0.3), "twist": -12.0, "left": 1.0, "lean": 2.0}
const FLOURISH_SPIN := Vector2(0.14, 0.82)  # (of the move: the turn's start and end)


static func flourish(m: MechModel, tb: Basis, u: float) -> Dictionary:
	var base := rest(m, tb)
	var p := base.duplicate()
	var env := sin(PI * u)
	if m.sword_var == 1:
		p = lerp_pose(base, FLOURISH_WHEEL_FH if TsfHands.has(m) else FLOURISH_WHEEL, soft(minf(u / FLOURISH_SPIN.x, (1.0 - u) / (1.0 - FLOURISH_SPIN.y))))
	else:
		var lift := FLOURISH_LIFT * Vector3(signf((base["f"] as Vector3).x) if absf((base["f"] as Vector3).x) > 0.3 else 1.0, 1, 1)
		p["f"] = (base["f"] as Vector3) + lift * env
	var a := -360.0 * span(u, FLOURISH_SPIN.x, FLOURISH_SPIN.y)
	p["pitch"] = float(p["pitch"]) + a
	# (the turn in a straight fore-and-aft plane beside the body: a plane turned out to the side brings the blade back in
	# across the legs as it passes under and behind)
	var w0 := clampf(minf(u / FLOURISH_SPIN.x, (1.0 - u) / (1.0 - FLOURISH_SPIN.y)), 0.0, 1.0)
	p["yaw"] = lerpf(float(p["yaw"]), 0.0, soft(w0))
	# (the edge leading the turn: the blade's own way of travel, square to it, so it never runs along the blade)
	var y := deg_to_rad(float(p["yaw"]))
	var pt := deg_to_rad(float(p["pitch"]))
	var lead := -Vector3(sin(y) * sin(pt), cos(pt), cos(y) * sin(pt))
	var w := clampf(minf(u / FLOURISH_SPIN.x, (1.0 - u) / (1.0 - FLOURISH_SPIN.y)), 0.0, 1.0)
	var e0: Vector3 = (base.get("edge", Vector3(0, -1, 0)) as Vector3).normalized()
	p["edge"] = lead if w >= 1.0 else (e0.lerp(lead, soft(w)) if e0.dot(lead) > -0.9 else (lead if w > 0.5 else e0))
	# (out of a cut's follow-through, SwordCqb FLOURISH_AFTER: eased out of where the cut left the blade, not the guard)
	if not m._sword_from.is_empty() and u < FLOURISH_SPIN.x:
		p = lerp_pose(m._sword_from, p, soft(u / FLOURISH_SPIN.x))
	return p


## NOE's TWIN-BLADE SPIN at u (SwordCqb "levi", the Developer 2026-11-08), the right sword's (the left's: this mirrored by
## the model), laid out in the hull's frame like the brace: from the brace the arm sweeps out wide and the blade swings
## level out to the side, trailing the turn a little with its edge leading (sword_var: the turn's way, + left); the
## disc tipped (the right blade a touch high, the left low: _second); a slight pulse in its tilt through the turns; at
## the end it whips back into the brace.
const LEVI_OUT := {"f": Vector3(5.2, 0.8, -0.2), "yaw": -90.0, "pitch": -2.0, "edge": Vector3(0, 0, 1), "twist": -18.0, "left": 0.0}
const LEVI_TRAIL := 24.0  # degrees the blades trail the turn
const LEVI_TILT := -7.0  # degrees the disc is tipped in the hull (the hull rolls ~13 into the spin: the right blade up ~8 in the world, the left down ~4)
const LEVI_IN := 0.12  # (of the spin: out to the wheel)
const LEVI_OUT_U := 0.86  # (and back in from here)
## (on the legs / hover: the coil, the rising cut, the flick, the Developer 2026-11-19: "the q+E spin move could be made to look a bit cooler")
const LEVI_COIL_U := 0.12  # (of the spin: drawn back in the coil till here (PilotMech.SPIN_WIND: the hull twisting back meanwhile))
const LEVI_WHIP_U := 0.24  # (whipped out into the wheel, low, by here)
const LEVI_FLICK_U := 0.86  # (risen to high by here; then flicked out past the side and held)
const LEVI_COIL_YAW := 75.0  # degrees: the blade swung back behind (trailing the turn to come)
const LEVI_COIL_PITCH := -35.0
const LEVI_COIL_F := Vector3(-1.6, -1.0, 1.4)  # (the hand in, low and back)
const LEVI_RISE := Vector2(-26.0, 28.0)  # degrees: the wheel's pitch, from low to high round the turn
const LEVI_FLICK_YAW := -28.0  # (past square: leading the turn, flicked through)
const LEVI_FLICK_PITCH := 12.0
const LEVI_TWIST := Vector4(-45.0, 38.0, 24.0, 50.0)  # degrees the chest's turned on the hips (+ into the turn): the coil, the whip, risen, the flick
const LEVI_LEAN := Vector4(8.0, 20.0, -6.0, 6.0)  # degrees the chest's pitched over, the same four
const LEVI_CROUCH := 0.55  # the knees bent into the coil and the low half


## THE PIROUETTE at u (SwordCqb "levi" while PilotMech.PIROUETTE, every sword, every mode; the Developer 2026-12-09: "a proper
## piroetteing 360 spinning attack with numerous turning cuts", "a sped up multiple spin piroette type move"; then "still kind
## looks odd": the blade flicked to a new plane every cut, the body stood straight). Now: out to the side by PIROU_IN, held out
## level at the waist as one flat ring (trailing the turn PIROU_TRAIL, the edge leading, a gentle swell PIROU_SWELL degrees a
## turn), crouched and leant into it, the chest leading the hips; from PIROU_RISE the last turn's cut rises from low to high
## (the knees straightening), held up there from PIROU_HOLD. Dual: the second blade the ring's other side, one PIROU_HILO high
## and one low, two rotor blades. PIROU_CUTS: the hits afresh this many times over the whole (SwordCqb).
const PIROU_CUTS := 8
const FLURRY_VAR := 7  # (SwordCqb "levi" with this variant (+- the turn's way) is the flurry's, not the pirouette)
const PIROU_IN := 0.12
const PIROU_RISE := 0.66
const PIROU_HOLD := 0.9
const PIROU_TRAIL := 18.0  # degrees
const PIROU_SWELL := 7.0  # degrees up / down round each turn
const PIROU_HILO := 9.0  # degrees (dual: the right above, the left below)
const PIROU_LOW := -22.0  # the rising cut's start
const PIROU_HIGH := 68.0  # ...and its end
const PIROU_CROUCH := 0.85  # (SwordCqb._pirou_ctx sets it by what is about)
const PIROU_LEAN := 10.0  # (+ 8 more at the deepest crouch)
const PIROU_TWIST := 22.0  # the chest on the hips, leading the turn
const PIROU_TURNS := 3.0  # (PilotMech.PIROU_TURNS: the swell's period)


static func pirouette(m: MechModel, tb: Basis, u: float) -> Dictionary:
	var sd := 1.0 if m.sword_var >= 0 else -1.0
	var right_side := not _second
	var mv := sd if right_side else -sd
	var hilo := 0.0
	if m.sword2_held:
		hilo = PIROU_HILO if right_side else -PIROU_HILO
	var ctx: Vector2 = m.get_meta("pirou_ctx", Vector2(0.0, PIROU_CROUCH))  # (SwordCqb._pirou_ctx: the ring's tilt, the knees)
	var ring := _pirou_ring(mv, sd, hilo, ctx.x + sin(TAU * PIROU_TURNS * u) * PIROU_SWELL, ctx.y)
	if u < PIROU_IN:
		var e := soft(u / PIROU_IN)
		if not m._sword_from.is_empty():
			return lerp_pose(m._sword_from, braced(tb, ring, 0), e)
		return braced(tb, ring, 0)
	if u < PIROU_RISE:
		return braced(tb, ring, 0)
	var low := _pirou_ring(mv, sd, hilo, minf(PIROU_LOW, ctx.x - 10.0), ctx.y)
	var high := _pirou_ring(mv, sd, hilo * 0.5, PIROU_HIGH, 0.0)
	high["edge"] = Vector3(0.0, 0.75, mv).normalized()
	high["crouch"] = 0.0
	high["lean"] = -6.0
	high["twist"] = PIROU_TWIST * 1.6 * sd
	high["yaw"] = -90.0 - PIROU_TRAIL * 0.8 * mv  # (followed through past the side)
	high["f"] = (LEVI_OUT["f"] as Vector3) + Vector3(-0.6, 2.4, -0.8)
	var r := span(u, PIROU_RISE, PIROU_HOLD)
	var src: Dictionary
	if r < 0.3:  # (dipped low into it)
		src = lerp_pose(ring, low, soft(r / 0.3))
	else:
		src = lerp_pose(low, high, soft((r - 0.3) / 0.7))
	return braced(tb, src, 0)


## The pirouette's blade out at the side at pitch (+ up) plus hilo, trailing the turn, the edge leading round; the body crouched
## and leant into it.
static func _pirou_ring(mv: float, sd: float, hilo: float, pitch: float, crouch: float) -> Dictionary:
	var o := LEVI_OUT.duplicate()
	o["yaw"] = -90.0 + PIROU_TRAIL * mv
	o["pitch"] = pitch + hilo
	o["edge"] = Vector3(0.0, 0.0, mv)
	o["f"] = (LEVI_OUT["f"] as Vector3) + Vector3(0.0, clampf((pitch + hilo) * 0.03, -1.0, 1.6) - 0.3, 0.0)
	o["crouch"] = crouch
	o["lean"] = PIROU_LEAN + 8.0 * crouch
	o["twist"] = PIROU_TWIST * sd
	return o


static func levi(m: MechModel, tb: Basis, u: float) -> Dictionary:
	if PilotMech.PIROUETTE and absi(m.sword_var) != FLURRY_VAR:  # (another player's: always, the code has no room for the flurry's mark)
		return pirouette(m, tb, u)
	var sd := 1.0 if m.sword_var >= 0 else -1.0
	var right_side := not _second
	var o := LEVI_OUT.duplicate()
	# (the right blade moves back as the hull turns left: its edge faces back and the blade trails forward; the left's
	# (laid out as a right one, mirrored after) the other way)
	var mv := sd if right_side else -sd
	o["edge"] = Vector3(0, 0, mv)
	o["yaw"] = -90.0 + LEVI_TRAIL * mv
	o["pitch"] = float(LEVI_OUT["pitch"]) + (LEVI_TILT if right_side else -LEVI_TILT)
	# (the hands a little apart in the disc, the right high and forward, the left low and back, so neither blade's root
	# hides behind the torso through the turn: GPT's check)
	o["f"] = (LEVI_OUT["f"] as Vector3) + (Vector3(0, 0.45, -0.7) if right_side else Vector3(0, -0.45, 0.7))
	if m.stance <= 0.7:  # (off NOE, the Developer 2026-11-16: from wherever the blade was; 2026-11-19 "make it look a bit cooler":
		# THE COIL (drawn back low behind as the hull twists back, the knees bent), THE RISING CUT (round low to high as the knees
		# straighten: a spiral, not a flat wheel), THE FLICK (out past the side, a little high, held a beat: SwordCqb.LEVI_HOLD))
		var coil := o.duplicate()
		coil["yaw"] = -90.0 + LEVI_COIL_YAW * mv
		coil["pitch"] = LEVI_COIL_PITCH
		coil["f"] = (o["f"] as Vector3) + LEVI_COIL_F
		coil["crouch"] = LEVI_CROUCH
		coil["twist"] = LEVI_TWIST.x * sd  # (the torso: wound back against the turn, then leading the hips round, leaning into the
		coil["lean"] = LEVI_LEAN.x          # cut, rising out of it and over-turned into the flick: the Developer 2026-11-19 "moves its torso more")
		var lo := o.duplicate()
		lo["pitch"] = LEVI_RISE.x
		lo["crouch"] = LEVI_CROUCH
		lo["twist"] = LEVI_TWIST.y * sd
		lo["lean"] = LEVI_LEAN.y
		var hi := o.duplicate()
		hi["pitch"] = LEVI_RISE.y
		hi["crouch"] = 0.0
		hi["twist"] = LEVI_TWIST.z * sd
		hi["lean"] = LEVI_LEAN.z
		var fl := o.duplicate()
		fl["yaw"] = -90.0 + LEVI_FLICK_YAW * mv
		fl["pitch"] = LEVI_FLICK_PITCH
		fl["crouch"] = 0.0
		fl["twist"] = LEVI_TWIST.w * sd
		fl["lean"] = LEVI_LEAN.w
		var src: Dictionary
		if u < LEVI_COIL_U:
			src = coil if m._sword_from.is_empty() else lerp_pose(m._sword_from, braced(tb, coil, 0), soft(span(u, 0.0, LEVI_COIL_U * 0.7)))
			if not m._sword_from.is_empty():
				return src
		elif u < LEVI_WHIP_U:
			src = lerp_pose(coil, lo, soft(span(u, LEVI_COIL_U, LEVI_WHIP_U)))
		elif u < LEVI_FLICK_U:
			src = lerp_pose(lo, hi, soft(span(u, LEVI_WHIP_U, LEVI_FLICK_U)))
		else:
			src = lerp_pose(hi, fl, soft(span(u, LEVI_FLICK_U, 1.0)))
		return braced(tb, src, 0)
	var home: Dictionary = BRACE_RAISED if m.sword_brace & BRACE_UP else BRACE
	var src: Dictionary
	if u < LEVI_IN:
		src = lerp_pose(home, o, span(u, 0.0, LEVI_IN))
	elif u < LEVI_OUT_U or absi(m.sword_var) == 2 or absi(m.sword_var) == 3:  # (into the drill / buzzsaw next: the arms stay out)
		src = o
	else:
		src = lerp_pose(o, home, span(u, LEVI_OUT_U, 1.0))
	return braced(tb, src, 0)


## THE DRILL at u (SwordCqb "drill"): the arms out as the spin's, the blades straight out to the sides with their edges
## leading the roll; the whole model's turned by drill_rot (tipped flat, then rolled round its long axis).
const DRILL_IN := 0.18  # (of the drill: tipped flat by here, the roll starts)
const DRILL_OUT := 0.84  # (the roll done; back upright by the end)
const DRILL_TILT := 50.0  # degrees the body's tipped further forward (NOE's glide already leans it ~40): flat
const DRILL_TURNS := 2.0
const DRILL_HOVER_TILT := 40.0  # (hovering the body's upright, not leaning ~40 into NOE's glide: tipped this much further, flat all the same)
## Q+D / A+E with the sword button. The hull supplies the whole 180.
## Cut across the crest, then sweep back up as the knees unfold.
const BLEND_VAR := 4
const VAULT_BANK := 28.0
const VAULT_FIRST := Vector2(PilotMech.BLEND_LAUNCH, 0.52)
const VAULT_BACK := Vector2(0.62, 0.88)

## The sign selects the low shoulder and opening sword. The hull turns independently.
static func vault_leads(v: int, second: bool) -> bool:
	return second == (v > 0)


## Zero while this hand is resting, winding up or recovering.
static func drill_stroke(v: int, u: float, dual := false, second := false) -> int:
	if absi(v) != BLEND_VAR:
		return 1 if u >= DRILL_IN and u <= DRILL_OUT else 0
	if u >= VAULT_FIRST.x and u <= VAULT_FIRST.y:
		return 1 if not dual or vault_leads(v, second) else 0
	if u >= VAULT_BACK.x and u <= VAULT_BACK.y:
		return 2 if not dual or not vault_leads(v, second) else 0
	return 0


# In hand space, before the offhand mirror. Keys are time, fist, yaw, pitch.
# Each cut has a separate load, passing pose, and extension.
const VAULT_TRACKS := [ # C. Hook. The first sword scoops up from low, the second sweeps across.
	[
		[.14, Vector3(5.1,-0.7,0.8), -138., -9.],
		[.225, Vector3(5.6,-0.8,-1.9), -78., -24.],
		[.298, Vector3(3.5,-0.9,-4.5), -8., -29.],
		[.405, Vector3(1.1,1.1,-4.8), 49., 19.],
		[.495, Vector3(0.3,3.4,-3.4), 84., 54.],
		[.59, Vector3(0.4,3.6,-3.1), 85., 59.],
		[.735, Vector3(4.1,1.2,-2.1), -36., 45.],
		[.91, Vector3(4.6,-0.6,0.8), -132., -10.]
	],
	[
		[.14, Vector3(0.2,2.0,-3.9), 62., 34.],
		[.32, Vector3(1.3,3.2,-3.8), 19., 55.],
		[.54, Vector3(5.0,1.6,0.3), -104., 3.],
		[.62, Vector3(5.4,0.9,-0.6), -101., -7.],
		[.71, Vector3(2.8,-1.6,-5.1), 4., -26.],
		[.817, Vector3(-0.3,-1.7,-4.7), 81., -18.],
		[.89, Vector3(-0.8,-0.8,-4.1), 98., -9.]
	],
	[36.,-36.,31.,18.,26.,13.],
]


static func _vault_pose(track: Array, u: float, swing: float) -> Dictionary:
	var i := 0
	while i < track.size()-2 and u > track[i+1][0]:
		i += 1
	var a: Array = track[maxi(i-1,0)]
	var b: Array = track[i]
	var c: Array = track[i+1]
	var d: Array = track[mini(i+2,track.size()-1)]
	var t := clampf(inverse_lerp(float(b[0]),float(c[0]),u),0.,1.)
	var grip := (b[1] as Vector3).cubic_interpolate(c[1],a[1],d[1],t)
	var yaw := cubic_interpolate(b[2],c[2],a[2],d[2],t)
	var pitch := cubic_interpolate(b[3],c[3],a[3],d[3],t)
	var lift := lerpf(clampf((c[3]-a[3])/60.,-1.,1.),clampf((d[3]-b[3])/60.,-1.,1.),t)
	var edge := Vector3(-cos(deg_to_rad(yaw))*swing,lift,sin(deg_to_rad(yaw))*swing).normalized()
	return {"f":grip, "yaw":yaw, "pitch":pitch, "edge":edge}


## One-handed draw, point back beside the hip. The gun stays in its own hand.
## The second sweep follows the first over the same shoulder in reverse.
const HOOK_SINGLE := [
	[.137, Vector3(5.0,-0.55,0.2), -119., -12.],
	[.225, Vector3(5.45,-1.0,-2.2), -67., -25.],
	[.30, Vector3(2.5,-1.3,-5.25), 5., -32.],
	[.408, Vector3(0.3,1.25,-5.15), 58., 24.],
	[.51, Vector3(-0.8,3.4,-3.5), 87., 56.],
	[.61, Vector3(-2.35,1.3,-4.1), 99., 3.],
	[.715, Vector3(-0.7,-1.8,-5.3), 1., -22.],
	[.815, Vector3(4.2,-1.2,-3.9), -69., -15.],
	[.89, Vector3(5.0,-0.4,-1.0), -107., -7.]
]

## Both hands stay on the hilt. Turn the chest into a short low scoop,
## brace across the high shoulder, then unwind into a level return.
const HOOK_TWO := [
	[.14, Vector3(2.55,-0.6,-3.0), -104., -14.],
	[.217, Vector3(2.8,-1.4,-3.7), -75., -26.],
	[.304, Vector3(1.3,-1.95,-5.05), -8., -34.],
	[.414, Vector3(-1.35,1.1,-4.4), 53., 22.],
	[.515, Vector3(-2.2,3.0,-3.2), 87., 48.],
	[.604, Vector3(-2.6,1.8,-3.1), 91., 15.],
	[.712, Vector3(-0.6,-1.35,-5.1), 6., -22.],
	[.81, Vector3(2.2,-1.1,-4.4), -64., -16.],
	[.89, Vector3(2.65,0.15,-3.1), -101., -3.]
]

static func _hook_side(m: MechModel) -> float:
	if m.sword2_held or not m.sword_one_hand:
		return signf(m.sword_var) if m.sword2_held else -signf(m.sword_var)
	return 1.0 if m.sword_hand == 0 else -1.0


static func vault(m: MechModel, tb: Basis, u: float, from: Dictionary) -> Dictionary:
	var sd := _hook_side(m)
	var dual := m.sword2_held
	var heavy := not dual and not m.sword_one_hand
	var p: Dictionary
	if dual:
		var lead := vault_leads(m.sword_var, _second)
		p = unspread(_vault_pose(VAULT_TRACKS[0 if lead else 1], u, 1.0))
	else:
		p = _vault_pose(HOOK_TWO if heavy else HOOK_SINGLE, u, 1.0)
		# Follow the edge around the shoulder without snapping the wrist.
		var flip := span(u, 0.455, 0.602)
		var dir := dir_of(p)
		var edge: Vector3 = p["edge"]
		p["edge"] = edge.rotated(dir, flip * PI)
		if sd > 0.0:
			p = mirror(p)
	var body: Array = VAULT_TRACKS[2]
	var one := span(u, 0.16 if heavy else 0.18, 0.45 if heavy else 0.435)
	var two := span(u, 0.59 if heavy else 0.617, 0.85)
	var twist := lerpf(lerpf(body[0], body[1], one), body[2], two)
	p["twist"] = sd * twist * (1.17 if heavy else (1.0 if dual else 0.88))
	p["lean"] = lerpf(lerpf(body[3], body[4], span(u, 0.17, 0.31)), 4.0, span(u, 0.32, 0.5)) + body[5] * span(u, 0.56, 0.72)
	p["crouch"] = (0.63 if heavy else 0.55) - 0.26 * one + 0.19 * two
	if u < 0.14:
		return lerp_pose(unspread(from) if dual else from, p, span(u, 0.0, 0.14))
	return lerp_pose(p, rest(m,tb), 0.38 * span(u, 0.89, 1.0)) if u > 0.89 else p


## Both leg solvers feed the same final pose. Lead with one knee, let the
## other foot trail, then release both to the normal landing or hover.
static func vault_legs(m: MechModel, hip_deg: float) -> void:
	var u := m.sword_u
	var w := span(u, 0.06, 0.31) * (1.0 - span(u, 0.7, 0.93))
	# Bank the rig toward the low shoulder, keeping the camera level.
	var bank := span(u, 0.09, 0.39) * (1.0 - span(u, 0.44, 0.79))
	var sd := _hook_side(m)
	m.hips.basis = Basis(Vector3.BACK, deg_to_rad(VAULT_BANK) * sd * bank) * m.hips.basis
	m.hips.position.y -= 0.75 * span(u, 0.12, 0.32) * (1.0 - span(u, 0.44, 0.65))
	var lead := 0 if sd > 0.0 else 1
	var sweep := span(u, 0.46, 0.7)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var thigh := lerpf(82.0, 29.0, sweep) if i == lead else lerpf(49.0, 18.0, sweep)
		var knee := -120.0 if i == lead else -111.0
		var toe := lerpf(-19.0, -53.0, sweep) if i == lead else -55.0
		var lateral := side * 0.07 + sd * 0.24 * bank
		m.legs[i].rotation = m.legs[i].rotation.lerp(Vector3(deg_to_rad(thigh - hip_deg), 0.0, lateral), w)
		m.shins[i].rotation.x = lerpf(m.shins[i].rotation.x, deg_to_rad(knee), w)
		m.feet[i].rotation.x = lerpf(m.feet[i].rotation.x, deg_to_rad(toe - thigh - knee), w)


static func drill(m: MechModel, tb: Basis, u: float) -> Dictionary:
	var sd := 1.0 if m.sword_var >= 0 else -1.0
	var right_side := not _second
	var o := LEVI_OUT.duplicate()
	o["yaw"] = -90.0
	o["pitch"] = 0.0
	o["edge"] = Vector3(0, sd if right_side else -sd, 0)
	o["f"] = (LEVI_OUT["f"] as Vector3) + (Vector3(0, 0.45, -0.7) if right_side else Vector3(0, -0.45, 0.7))
	var home: Dictionary = BRACE_RAISED if m.sword_brace & BRACE_UP else BRACE
	var src: Dictionary = o if u < DRILL_OUT else lerp_pose(o, home, span(u, DRILL_OUT, 1.0))
	return braced(tb, src, 0)


## The drill's turn of the whole model (its root, in the hull's frame): tipped forward flat, then rolled DRILL_TURNS
## times round the flight's axis (sword_var: the way, + left), then back upright.
static func drill_rot(m: MechModel) -> Basis:
	var u := clampf(m.sword_u, 0.0, 1.0)
	var sd := 1.0 if m.sword_var >= 0 else -1.0
	if absi(m.sword_var) == BLEND_VAR:
		return Basis.IDENTITY
	var tilt := deg_to_rad(DRILL_TILT + DRILL_HOVER_TILT * (1.0 - smoothstep(0.25, 0.85, m.stance))) * (span(u, 0.0, DRILL_IN) if u < DRILL_OUT else 1.0 - span(u, DRILL_OUT, 1.0))
	var roll := sd * TAU * DRILL_TURNS * span(u, DRILL_IN, DRILL_OUT)
	return Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, -tilt)


## drill_rot as the model's local transform, turned about the middle of the body (DRILL_PIVOT m up), not its feet (rolled
## about the feet, it swung down into the ground upside down).
const DRILL_PIVOT := 9.0


static func drill_xf(m: MechModel) -> Transform3D:
	var r := drill_rot(m)
	var c := Vector3(0.0, DRILL_PIVOT, 0.0)
	return Transform3D(r, c - r * c)


## THE BUZZSAW at u (SwordCqb "saw"): the arms out as the spin's, the blades trailing the cartwheel with their edges
## leading; the whole model's turned by saw_xf (rolled onto its side, then turned over and over round its own up axis:
## a wheel rolling forward along the flight).
static func saw(m: MechModel, tb: Basis, u: float) -> Dictionary:
	var right_side := not _second
	var o := LEVI_OUT.duplicate()
	# (the cartwheel turns the body's top forward: in the body's frame the right blade (up, rolled) moves back)
	var mv := 1.0 if right_side else -1.0
	o["edge"] = Vector3(0, 0, mv)
	o["yaw"] = -90.0 + LEVI_TRAIL * mv
	o["pitch"] = 0.0
	o["f"] = (LEVI_OUT["f"] as Vector3) + (Vector3(0, 0.45, -0.7) if right_side else Vector3(0, -0.45, 0.7))
	var home: Dictionary = BRACE_RAISED if m.sword_brace & BRACE_UP else BRACE
	var src: Dictionary = o if u < DRILL_OUT else lerp_pose(o, home, span(u, DRILL_OUT, 1.0))
	return braced(tb, src, 0)


## The buzzsaw's turn of the whole model about the middle of its body: rolled 90 onto its (right) side, then turned
## DRILL_TURNS times round its own up axis (now level, across the flight: the top going forward), then rolled back.
static func saw_xf(m: MechModel) -> Transform3D:
	var u := clampf(m.sword_u, 0.0, 1.0)
	var side := deg_to_rad(90.0) * (span(u, 0.0, DRILL_IN) if u < DRILL_OUT else 1.0 - span(u, DRILL_OUT, 1.0))
	var turn := TAU * DRILL_TURNS * span(u, DRILL_IN, DRILL_OUT)
	var r := Basis(Vector3.BACK, -side) * Basis(Vector3.UP, -turn)
	var c := Vector3(0.0, DRILL_PIVOT, 0.0)
	return Transform3D(r, c - r * c)


## The whole model's transform under the hull (main.gd for yours, RemotePilot for the others'): the drill's / buzzsaw's
## (spin_xf), or a ground sword move's turn of the hips (ground_yaw). The cockpit's view takes spin_xf only: the hips' turn
## is the model's, never the hull's or the camera's.
static func model_xf(m: MechModel) -> Transform3D:
	if m.sword_act == "drill" or m.sword_act == "saw":
		return spin_xf(m)
	var gy := ground_yaw(m)
	return Transform3D.IDENTITY if absf(gy) < 0.0001 else Transform3D(Basis(Vector3.UP, gy), Vector3.ZERO)


## THE STEADY CAMERA ON FOOT (the Developer 2026-12-09: "on foot the camera stays locked behind so it swings wildly following the
## animation. We want tight, smooth combat"): a ground move's clip turns the hips (SwordMocap.hull_yaw); that turn's the model's
## alone now (the hull and the camera stay on the aim). Radians, + left. A new move eases the last one's leftover out over
## GROUND_TURN_BACK of it; none under way, it eases back to the hull.
const GROUND_TURN_BACK := 0.35
static func ground_yaw(m: MechModel) -> float:
	if SwordGround.Chain.active(m):
		m.set_meta("gs_yaw",0.)
		return 0.
	var nm := ""
	var u := 0.0
	var mir := false
	if m.sword_act == "ground":
		nm = SwordGround.clip_name(m, m.sword_var)
		u = m.sword_u
	elif m.sword2_held and m.sword2_act == "ground":
		nm = SwordGround.clip_name(m, m.sword2_var)
		u = m.sword2_u
		mir = true
	var last := float(m.get_meta("gs_yaw", 0.0))
	var out := 0.0
	if nm == "":
		last = wrapf(last, -PI, PI)  # (THE 360 SLASH ends a whole turn round: that's facing ahead, nothing to unwind)
		out = last * exp(-m.get_process_delta_time() * 8.0) if absf(last) > 0.001 else 0.0
		m.set_meta("gs_key", "")
	else:
		u = clampf(u, 0.0, 1.0)
		var tgt := deg_to_rad(SwordMocap.hull_yaw(nm, u)) * (-1.0 if mir else 1.0)
		if (m.sword2_var if mir else m.sword_var) <= SwordGround.FIN:
			tgt *= 1.0 - m.gs_walk_weight()
		var key := "%s|%d" % [nm, int(mir)]
		if key != String(m.get_meta("gs_key", "")) or u < float(m.get_meta("gs_u", 0.0)) - 0.05:
			m.set_meta("gs_off", wrapf(last - tgt, -PI, PI))  # (a new move: where the last left the hips)
			m.set_meta("gs_key", key)
		m.set_meta("gs_u", u)
		out = tgt + float(m.get_meta("gs_off", 0.0)) * (1.0 - smoothstep(0.0, GROUND_TURN_BACK, u))
	m.set_meta("gs_yaw", out)
	return out


## The model's turn for NOE's drill or buzzsaw (identity otherwise).
static func spin_xf(m: MechModel) -> Transform3D:
	match m.sword_act:
		"drill":
			return drill_xf(m)
		"saw":
			return saw_xf(m)
	return Transform3D.IDENTITY


## NOE's sweep at u (SwordCqb "sweep"): from the brace (mode), laid out in the hull's frame and turned as the brace.
static func sweep(tb: Basis, mode: int, u: float) -> Dictionary:
	var home: Dictionary = BRACE_RAISED if mode & BRACE_UP else BRACE
	var p: Dictionary
	if u < SWEEP_IN:
		p = lerp_pose(home, SWEEP_BACK, span(u, 0.0, SWEEP_IN))
	elif u < SWEEP_OUT:
		p = lerp_pose(SWEEP_BACK, SWEEP_FWD, span(u, SWEEP_IN, SWEEP_OUT))
	else:
		p = lerp_pose(SWEEP_FWD, home, span(u, SWEEP_OUT, 1.0))
	return braced(tb, p, mode)


## A pose laid out in the hull's frame (the right side), turned into the torso's; mode's BRACE_LEFT: mirrored.
static func braced(tb: Basis, src: Dictionary, mode := 0) -> Dictionary:
	var inv := tb.orthonormalized().transposed()
	if mode & BRACE_LEFT:
		src = src.duplicate()
		var f: Vector3 = src["f"]
		src["f"] = Vector3(-f.x, f.y, f.z)
		src["yaw"] = -float(src["yaw"])
		src["twist"] = -float(src.get("twist", 0.0))
	var d := inv * dir_of(src)
	var q := src.duplicate()
	q["yaw"] = rad_to_deg(atan2(-d.x, -d.z))
	q["pitch"] = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
	q["edge"] = inv * (src["edge"] as Vector3)
	return q


## The aim as an offset for a cut: [pitch, yaw] degrees in the torso's frame, clamped.
static func aim_offset(m: MechModel, tb: Basis) -> Vector2:
	var ab := Basis(Vector3.UP, m.aim.y) * Basis(Vector3.RIGHT, m.aim.x)
	var f := (tb.transposed() * (ab * Vector3.FORWARD)).normalized()
	var p := clampf(rad_to_deg(asin(clampf(f.y, -1.0, 1.0))), AIM_PITCH.x, AIM_PITCH.y)
	var y := clampf(rad_to_deg(atan2(-f.x, -f.z)), -AIM_YAW, AIM_YAW)
	return Vector2(p, y)


## A pose turned onto the aim: the blade pitched down / up by it, the fists lowered (raised) and
## reaching out with it (AIM_DROP per degree, AIM_REACH), the whole turned about the chest for the yaw;
## aimed low, the knees bend and the chest goes over with it.
static func aimed(p: Dictionary, off: Vector2) -> Dictionary:
	if off.length_squared() < 0.000001:
		# (not aimed: the pose as authored. Re-deriving its yaw / pitch from its direction turned the overhead's
		# wind-up (pitch 128: laid back over the head) into yaw 180 / pitch 52, so the cut, blended from there to
		# the follow-through's yaw 0, swung round the RIGHT side instead of over the top: the Developer 2026-10-19,
		# "overhead attacks dont actually attack overhead, they seem to cut down a side left or right")
		return p.duplicate()
	var ry := Basis(Vector3.UP, deg_to_rad(off.y))
	var d := ry * (Basis(Vector3.RIGHT, deg_to_rad(off.x)) * dir_of(p))
	var q := p.duplicate()
	var f: Vector3 = (p["f"] as Vector3) + Vector3(0.0, off.x * AIM_DROP, -absf(off.x) * AIM_REACH)
	q["f"] = AIM_PIVOT + ry * (f - AIM_PIVOT)
	q["yaw"] = rad_to_deg(atan2(-d.x, -d.z))
	q["pitch"] = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
	# (aimed up, a blade already near upright would go over the top and point back the other way (a high
	# chop turning into a sweep): it stops just short of upright instead, facing the way it was)
	var h0 := ry * dir_of(p)
	var flipped := Vector2(d.x, d.z).dot(Vector2(h0.x, h0.z)) < 0.0 and Vector2(h0.x, h0.z).length() > 0.05
	if absf(d.y) > 0.97 or flipped:
		q["yaw"] = float(p["yaw"]) + off.y
		q["pitch"] = clampf(float(p["pitch"]) + off.x, -88.0, 88.0)
	if p.has("edge"):
		q["edge"] = ry * (Basis(Vector3.RIGHT, deg_to_rad(off.x)) * (p["edge"] as Vector3))
	q["twist"] = float(p.get("twist", 0.0)) + off.y * AIM_TWIST  # (the chest turns toward it)
	if off.x < 0.0:
		q["crouch"] = clampf(float(p.get("crouch", 0.0)) - off.x / 70.0, 0.0, 1.0)
		q["lean"] = float(p.get("lean", 0.0)) - off.x * 0.2
	return q


## The cut shaped by where the cursor sits (the Developer 2026-10-15): centred, an overhead chop straight
## down the middle (CHOP_W -> CHOP_T); off to a side, the chop's plane tips over toward it (CUT_ROLL at
## the AIM_YAW edge): from high on the far side diagonally down through the cursor and out low past it,
## nearly a level sweep at the edge. The whole cut also turns CUT_YAW of the way toward the cursor and
## pitches with it (aimed: low, the knees and chest go down with it). Every cut goes down toward the cursor
## (the Developer: easy to tell which way it went); each key's edge faces along the cut.
## (the wind-up: the whole machine rears up and back, the blade up over the head and laid back; the cut
## drives it down and over into a deep crouch, the chest well forward: the weight of it (the Developer
## 2026-10-15: more wind-up with the body to sell a heavy chop))
## (2026-10-18, the Developer: "overhead normal strike needs to be held a bit more over the head in a more traditional sword
## style, it's currently very tucked in": jodan, the hands up over the forehead, the blade angled back behind the head)
const CHOP_W := {"f": Vector3(0.4, 7.2, -1.3), "yaw": 0.0, "pitch": 128.0, "twist": 0.0, "lean": -18.0, "crouch": 0.0}  # (2026-10-17 audit: a bigger wind-up, higher)  # (2026-10-16: the hands in front of the head, the blade short of upright: held back further it went past and the arms twisted)
const CHOP_T := {"f": Vector3(0.0, -0.3, -5.6), "yaw": 0.0, "pitch": -40.0, "twist": 0.0, "lean": 24.0, "crouch": 0.7}  # (2026-10-17 audit: the follow-through ends out in front, clear of the ground and the legs)
## The cursor off to a side: true (the Developer 2026-10-15) the blade chambers on the cursor's side and
## swings across to the other (cursor left: wound up high left, the cut down to the right); false (as it
## was before) it chambers on the far side and cuts down toward the cursor.
const CHAMBER_AT_CURSOR := false  # (the Developer 2026-10-15: back to cutting toward the cursor; true chambers on its side)
const CUT_ROLL := 80.0  # degrees the cut's plane tips over with the cursor at the AIM_YAW edge
const CUT_PAST := 40.0  # degrees past the cursor's bearing the cut may end
const CUT_YAW := 0.3  # of the cursor's yaw the whole cut turns toward it (the roll does the rest)
const CUT_TWIST := 0.6  # degrees of chest turn per degree of roll (wound away from the cut, through it)
const ROLL_PIVOT := Vector3(0.0, 1.6, -3.0)  # (torso frame: the plane tips about the line ahead through here)


## The cut's keys for model m: shaped by the drag (drag_keys, the Developer 2026-10-16) or, the old
## swings (SwordCqb.OLD_SWINGS), by where the cursor sits (slash_keys).
static func cut_keys(m: MechModel, off: Vector2) -> Array:
	if SwordCqb.OLD_SWINGS:
		return slash_keys(m.sword_var, off)
	if SwordCqb.CLICK_COMBO and m.sword_act == "slash" and absf(m.sword_cut_r) < 200.0:  # (the click combo: aimed at what it goes for, SwordCqb._combo)
		return drag_keys(m.sword_cut_r, m.get_meta("cut_aim", Vector2.ZERO), TsfHands.has(m))
	return drag_keys(m.sword_cut_r, Vector2.ZERO, TsfHands.has(m))  # (fixed: straight ahead, never aimed, the Developer 2026-10-16)


## DRAG TO AIM (the Developer 2026-10-16): the cut's way from the drag (SwordCqb._drag_r, four fixed ones).
## r: degrees round from straight down (0, the overhead chop, the same with no drag), + clockwise as seen:
## +-SwordCqb.SIDE_CUT the side cuts (in from that side, high, down across), 180 the thrust (THRUST_*).
## The chop's plane tipped over r (rolled); a rising cut swaps the body's load (crouched into the wind-up,
## standing up out of the cut); the chest turned away from the cut and through it; centred on the aim.
static func drag_keys(r: float, off: Vector2, fh := false) -> Array:
	if absf(r) >= 940.0 and absf(r) <= 960.0:  # (A / D lunge: the sweep out to the side you're boosting to, SIDE_LUNGE_*)
		var sw: Dictionary = SIDE_LUNGE_W if r < 0.0 else mirror(SIDE_LUNGE_W)
		var st: Dictionary = SIDE_LUNGE_T if r < 0.0 else mirror(SIDE_LUNGE_T)
		var cut: Vector3 = ((st["f"] as Vector3) + dir_of(st) * BLADE) - ((sw["f"] as Vector3) + dir_of(sw) * BLADE)
		sw = sw.duplicate()
		st = st.duplicate()
		sw["edge"] = cut
		st["edge"] = cut
		return [sw, st]
	if absf(r) >= 860.0 and absf(r) <= 880.0:  # (one-handed, the far side: the backhand, SwordCqb.BACKHAND_R)
		var bw: Dictionary = BACKHAND_W if r > 0.0 else mirror(BACKHAND_W)
		var bt: Dictionary = BACKHAND_T if r > 0.0 else mirror(BACKHAND_T)
		var bcut: Vector3 = ((bt["f"] as Vector3) + dir_of(bt) * BLADE) - ((bw["f"] as Vector3) + dir_of(bw) * BLADE)
		bw = bw.duplicate()
		bt = bt.duplicate()
		bw["edge"] = bcut
		bt["edge"] = bcut
		return [bw, bt]
	if r >= 900.0:  # (S tapped: the backward boosted stab, the blade driven back past the hip)
		return [aimed(THRUST_BACK_W, off), aimed(THRUST_BACK_T, off)]
	if absf(r) >= 179.0:  # (mouse down: the thrust)
		var tw0 := aimed(THRUST_W_FH if fh else THRUST_W, off)
		var tt0 := aimed(THRUST_T_FH if fh else THRUST_T, off)
		return [tw0, tt0]
	var w := rolled(CHOP_W, r)
	var t := rolled(CHOP_T, r)
	if fh:  # (the Gekishin's own places for the four cuts' ends: FH_CUTS)
		for e: Array in FH_CUTS:
			if absf(r - float(e[0])) < 1.0:
				w = _fh_key(w, e[1])
				t = _fh_key(t, e[2])
	var up := (1.0 - cos(deg_to_rad(r))) * 0.5
	for k in ["lean", "crouch"]:
		var wv := float(CHOP_W.get(k, 0.0))
		var tv := float(CHOP_T.get(k, 0.0))
		w[k] = lerpf(wv, tv, up)
		t[k] = lerpf(tv, wv, up)
	var tw := sin(deg_to_rad(r)) * DRAG_TWIST
	w["twist"] = tw
	t["twist"] = -tw
	w = aimed(w, Vector2(off.x, off.y * DRAG_YAW))
	t = floor_pose(aimed(t, Vector2(off.x, off.y * DRAG_YAW)))
	if absf(r) > 1.0:
		t = lerp_pose(w, t, SIDE_END)
	var cut: Vector3 = ((t["f"] as Vector3) + dir_of(t) * BLADE) - ((w["f"] as Vector3) + dir_of(w) * BLADE)
	w["edge"] = cut
	t["edge"] = cut
	return [w, t]


## THE GEKISHIN'S TWO-HANDED KEYS (finger-hand models, the Developer 2026-11-13: "do it yourself, the 2h moves at least, using my
## guard as a basis ... make sure it doesnt clip or look weird"): where each key's sword goes on the F-4 (its shoulders rolled forward,
## MechModel.sh_roll), found by MechV3.sword_fit_search / sword_fit_angles (pose_lab --pl-swordfit): the nearest place to the
## Kagerou's key where both hands reach the grip and neither forearm is through the chest or the head; the blade tipped a little where
## it had to be. FH_CUTS: per cut (r), the wind-up's and the follow-through's {"f", and "yaw" / "pitch" where changed}.
const FH_CUTS := [
	[0.0, {"f": Vector3(0.15, 6.4, -2.4)}, {"f": Vector3(0.68, 2.48, -4.71)}],
	[62.0, {"f": Vector3(-0.8, 4.2, -3.4), "yaw": 131.5, "pitch": 21.7}, {"f": Vector3(1.42, 1.03, -4.97)}],
	[-62.0, {"f": Vector3(0.99, 5.0, -3.4), "yaw": -131.5, "pitch": 21.7}, {"f": Vector3(-0.31, 1.73, -4.16), "yaw": -3.5, "pitch": -17.6}],
]
static func _fh_key(p: Dictionary, e: Dictionary) -> Dictionary:
	var q := p.duplicate()
	for k in e:
		q[k] = e[k]
	return q
## The thrust: the Developer's Pose Lab saves (2026-11-13, docs/poses/2026-11-13_16-06-10 "2hsword lunge windup" and _16-03-59
## "2hsword lunge"), the sword read off them in the torso's frame (pose_lab --pl-dump): drawn back low by the right hip, level, then
## driven 2.3 m out and a little up, both hands on it.
const THRUST_W_FH := {"f": Vector3(0.66, 0.34, -1.6), "yaw": 7.3, "pitch": 0.5, "edge": Vector3(0.67, -0.74, -0.09), "twist": -8.0, "lean": -6.0, "crouch": 0.2,
	"pads": [Quaternion(0.0202, -0.0006, 0.0302, 0.9993), Quaternion(-0.0409, -0.0018, -0.0438, 0.9982)]}
const THRUST_T_FH := {"f": Vector3(0.71, 3.31, -3.92), "yaw": 7.5, "pitch": 12.9, "edge": Vector3(-0.02, -0.97, -0.22), "twist": 6.0, "lean": 16.0, "crouch": 0.45,
	"pads": [Quaternion(0.4409, -0.0017, 0.0188, 0.8974), Quaternion(0.5218, -0.0601, 0.1283, 0.8412)]}
const FLOURISH_WHEEL_FH := {"f": Vector3(3.6, 0.9, -2.6), "yaw": 0.0, "pitch": 30.0, "edge": Vector3(0, -1, -0.3), "twist": -12.0, "left": 0.0, "lean": 2.0}  # (out at the side, one-handed: in front, the spinning blade went through the chest)
## The thrust (the Developer 2026-10-16: mouse down is a thrusting stab): the sword drawn back by the right
## hip, level and pointing ahead, the edge down, the right shoulder back; then driven straight out, the body
## lunging into it (the chest over and turned through, the knees bent).
const THRUST_W := {"f": Vector3(1.0, 1.2, -1.4), "yaw": 2.0, "pitch": 0.0, "edge": Vector3(0, -1, 0), "twist": -8.0, "lean": -6.0, "crouch": 0.2}
const THRUST_T := {"f": Vector3(0.4, 1.8, -6.4), "yaw": 0.0, "pitch": -2.0, "edge": Vector3(0, -1, 0), "twist": 6.0, "lean": 16.0, "crouch": 0.45}  # (2026-10-17 audit: little chest twist, so it drives straight, not a sweep)
## The backward stab (S tapped with a sword out, the Developer 2026-10-17: samurai style, behind): the sword
## turned in the hands to point back (the edge up), carried down the right side clear of the body (x out past the
## hip and the arm), then driven straight back, the chest turned with it, looking ahead the whole time.
static var THRUST_BACK_W := {"f": Vector3(3.6, 2.4, -3.6), "yaw": 172.0, "pitch": 16.0, "edge": Vector3(0, 1, 0), "twist": 10.0, "lean": -2.0, "crouch": 0.25}
static var THRUST_BACK_T := {"f": Vector3(4.6, 2.0, -0.4), "yaw": 166.0, "pitch": 10.0, "edge": Vector3(0, 1, 0), "twist": -14.0, "lean": -6.0, "crouch": 0.4}
## The side lunges (A / D tapped twice + LMB, the Developer 2026-10-18: "the left and right don't actually do left and right
## side attacks, they just attack forward whilst moving left or right"; 2026-10-17: "the side A attack should rear the
## sword to the right and then slash left"): A, the sword reared back over the right shoulder, the chest wound right;
## swept round across the front and out to the LEFT, level, ending pointing out the left side a little behind, the chest
## turned through. D: the mirror image (SwordCqb's r -950 / +950).
const SIDE_LUNGE_W := {"f": Vector3(2.6, 3.0, -0.4), "yaw": -125.0, "pitch": 18.0, "twist": -28.0, "lean": -4.0, "crouch": 0.15}
const SIDE_LUNGE_T := {"f": Vector3(-3.3, 2.0, -1.2), "yaw": 105.0, "pitch": -4.0, "twist": 32.0, "lean": 8.0, "crouch": 0.35}
## THE ONE-HANDED BACKHAND (the Developer 2026-10-19, the Type-92 in the other hand: "there is no swing from the
## right now with sword, it only does left swings"): the far side's cut for a sword in one hand, authored for the
## RIGHT hand cutting in from the LEFT (SwordCqb's r +BACKHAND_R; the left hand's from the right is its mirror).
## The fist brought across in front of the left shoulder and high, clear of the chest and the head, the blade
## laid back up over the left shoulder, the chest wound left (the right shoulder forward); then down across the
## front and out low to the right, the chest turned through, the knees into it.
const BACKHAND_W := {"f": Vector3(-1.3, 4.3, -3.0), "yaw": 150.0, "pitch": 55.0, "twist": 30.0, "lean": -6.0, "crouch": 0.05, "left": 0.0}
const BACKHAND_T := {"f": Vector3(3.0, 0.6, -4.4), "yaw": -70.0, "pitch": -35.0, "twist": -24.0, "lean": 14.0, "crouch": 0.45, "left": 0.0}
const OVER_MAX := 140.0  # degrees: the overhead's wind-up may lay the blade back this far (jodan); the other cuts stop at 84
const DRAG_TWIST := 26.0  # degrees the chest winds away from a level cut (and turns through it: 46 turned it side-on, 2026-10-16)
const SIDE_END := 0.8  # (the side cuts stop this far along to their old end: they swung round into the body, 2026-10-16)
const DRAG_YAW := 0.8  # of the aim's yaw the drag cut turns toward it


## THE SCRAPE (the Developer 2026-10-16: two hands on one sword, a Tank-class on the hull: it's scraped
## off like scratching with a stick): the blade laid back across the body over the clinger (m.sword_scrape,
## torso frame), then dragged out and off it. Never the jump units (the back: SwordCqb leaves those).
static func scrape_keys(s: Vector3) -> Array:
	var side := signf(s.x) if absf(s.x) > 0.3 else 1.0
	var f0 := Vector3(s.x * 0.4 + side * 1.8, clampf(s.y + 2.4, -2.5, 4.6), -4.4)
	var f1 := f0 + Vector3(side * 1.4, -0.9, -2.0)
	return [_pose_at(f0, s - Vector3(0, 0, 0.4), side), _pose_at(f1, s + Vector3(side * 3.0, -1.0, -3.5), side)]


static func _pose_at(f: Vector3, at: Vector3, side: float) -> Dictionary:
	var d := (at - f).normalized()
	return {"f": f, "yaw": rad_to_deg(atan2(-d.x, -d.z)), "pitch": rad_to_deg(asin(clampf(d.y, -1.0, 1.0))),
		"edge": Vector3(side, -0.3, -0.4), "twist": -side * 14.0, "lean": 6.0, "crouch": 0.2}


static func slash_keys(variant: int, off: Vector2) -> Array:
	# (r > 0: from high left down to the right. Chambered at the cursor: the cursor left (off.y > 0) gives
	# r > 0; the old way, toward the cursor: the cursor right does)
	var r := (1.0 if CHAMBER_AT_CURSOR else -1.0) * clampf(off.y / AIM_YAW, -1.0, 1.0) * CUT_ROLL
	var w := rolled(CHOP_W, r)
	var t := rolled(CHOP_T, r)
	w["twist"] = float(w.get("twist", 0.0)) + r * CUT_TWIST
	t["twist"] = float(t.get("twist", 0.0)) - r * CUT_TWIST
	w = aimed(w, Vector2(off.x, off.y * CUT_YAW))
	t = floor_pose(aimed(t, Vector2(off.x, off.y * CUT_YAW)))
	# (the follow-through ends no more than CUT_PAST beyond the cursor's bearing: a cut to the right
	# doesn't carry on round behind)
	# (in the hull's frame: the chest's own turn into the cut counts too)
	# (chambered at the cursor the cut ends on the other side: the mirror of the cursor's bearing)
	var tw := float(t.get("twist", 0.0))
	var end_at := -off.y if CHAMBER_AT_CURSOR else off.y
	if r > 1.0:
		t["yaw"] = maxf(float(t["yaw"]), end_at - CUT_PAST - tw)
	elif r < -1.0:
		t["yaw"] = minf(float(t["yaw"]), end_at + CUT_PAST - tw)
	var tip_w: Vector3 = (w["f"] as Vector3) + dir_of(w) * BLADE
	var tip_t: Vector3 = (t["f"] as Vector3) + dir_of(t) * BLADE
	var cut := tip_t - tip_w
	w["edge"] = cut
	t["edge"] = cut
	return [w, t]


## A pose with the cut's plane tipped over r degrees about the line straight ahead (through ROLL_PIVOT):
## + r swings its top to the left and its bottom to the right (a cursor on the right: from high left down
## to the right).
static func rolled(p: Dictionary, r: float) -> Dictionary:
	if absf(r) < 0.01:
		return p.duplicate()
	var rb := Basis(Vector3(0, 0, 1), deg_to_rad(r))  # (about +z by r: the top goes to -x, the left, for r > 0)
	var q := p.duplicate()
	q["f"] = ROLL_PIVOT + rb * ((p["f"] as Vector3) - ROLL_PIVOT)
	var d := rb * dir_of(p)
	q["yaw"] = rad_to_deg(atan2(-d.x, -d.z)) if Vector2(d.x, d.z).length() > 0.05 else float(p["yaw"])
	q["pitch"] = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
	return q


## The arc's pose: ARC mirrored to the way the hull turns (dir + left), the edge leading the turn.
static func arc_pose(dir: float, fh := false) -> Dictionary:
	var src: Dictionary = ARC_HIGH if absi(int(dir)) >= 3 else ARC  # (variant 3 / 4: the high pivot / spin)
	var p := src.duplicate()
	if fh:  # (the Gekishin: out at its side the other hand can't reach the grip; the spins one-handed, the left let go)
		p["left"] = 0.0
	var s := signf(dir) if dir != 0.0 else 1.0
	p["f"] = Vector3(-s * src["f"].x, src["f"].y, src["f"].z)
	p["yaw"] = s * -float(src["yaw"])
	var d := dir_of(p)
	p["edge"] = s * Vector3(d.z, 0.0, -d.x)  # (UP x d: the way a point on the blade moves as the hull turns left)
	return p


## Dual swords (the Developer 2026-10-17: the overheads clipped together): a right-hand pose taken out to its
## side and the blade angled out (the left's is this mirrored).
const DUAL_SPREAD := 1.6  # m
const DUAL_SPLAY := 10.0  # degrees
static func spread(p: Dictionary) -> Dictionary:
	if p.is_empty():
		return p
	var q := p.duplicate()
	q["f"] = (p["f"] as Vector3) + Vector3(DUAL_SPREAD, 0.0, 0.0)
	q["yaw"] = float(p["yaw"]) - DUAL_SPLAY
	return q


## spread() taken back off (a pose keyed for its own hand as it is: SwordMocap.pose's left_raw).
static func unspread(p: Dictionary) -> Dictionary:
	if p.is_empty():
		return p
	var q := p.duplicate()
	q["f"] = (p["f"] as Vector3) - Vector3(DUAL_SPREAD, 0.0, 0.0)
	q["yaw"] = float(p["yaw"]) + DUAL_SPLAY
	return q


## THE PASSING POSE (the Developer 2026-10-17, from the GPT / Gemini audit: the cut jumped from the wind-up to
## the end): the cut runs through a pose halfway, the hands driven PASS_REACH m further out in front, the
## chest over and the knees down into it, a curve (a quadratic of the poses), not a straight line between the
## wind-up and the follow-through.
const PASS_REACH := 1.8
const PASS_LEAN := 10.0
const PASS_CROUCH := 0.2
static func passing(w: Dictionary, t: Dictionary, q: float) -> Dictionary:
	var mid := lerp_pose(w, t, 0.5)
	mid["f"] = (mid["f"] as Vector3) + Vector3(0.0, 0.3, -PASS_REACH)
	mid["lean"] = float(mid.get("lean", 0.0)) + PASS_LEAN
	mid["crouch"] = clampf(float(mid.get("crouch", 0.0)) + PASS_CROUCH, 0.0, 1.0)
	return lerp_pose(lerp_pose(w, mid, q), lerp_pose(mid, t, q), q)


## A pose mirrored left for right (the left-handed version of a move authored for the right hand).
static func mirror(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	q.erase("pads")  # (posed for the right-hand hold: not mirrored)
	q.erase("pad_w")
	var f: Vector3 = p["f"]
	q["f"] = Vector3(-f.x, f.y, f.z)
	q["yaw"] = -float(p["yaw"])
	q["twist"] = -float(p.get("twist", 0.0))
	if p.has("edge"):
		var e: Vector3 = p["edge"]
		q["edge"] = Vector3(-e.x, e.y, e.z)
	return q


## The SECOND sword's pose (dual swords, the Developer 2026-10-17): the same moves from its own state
## (MechModel.sword2_*), worked out for the right hand and mirrored into the left.
## DUAL SWORDS' SPIN AND PIVOT AT TWO HEIGHTS (the Developer 2026-11-08, from the review: both blades swept at one
## height and read as one arc): the right sword up toward the shoulder, the left one low, eased in and out over the
## turn, so it shows two rings (and takes tall and small ones in the one turn). [pitch degrees, fist m up].
const DUAL_ARC_HI := Vector2(14.0, 1.1)
const DUAL_ARC_LO := Vector2(-16.0, -0.9)
static var _second := false


static func _dual_arc(m: MechModel, p: Dictionary, second: bool) -> Dictionary:
	if p.is_empty() or not m.sword2_held:
		return p
	var k := sin(PI * clampf(m.sword_u, 0.0, 1.0))
	var o: Vector2 = DUAL_ARC_LO if second else DUAL_ARC_HI
	var q := p.duplicate()
	q["pitch"] = float(p["pitch"]) + o.x * k
	q["f"] = (p["f"] as Vector3) + Vector3(0.0, o.y * k, 0.0)
	return q


static func target2(m: MechModel, tb: Basis) -> Dictionary:
	var keep := [m.sword_act, m.sword_var, m.sword_u, m.sword_seq, m.sword_cut_r, m._sword_from, m._sword_lock, m.sword_brace, m.sword_scrape, m.sword_from]
	m.sword_act = m.sword2_act
	m.sword_var = m.sword2_var
	m.sword_u = m.sword2_u
	m.sword_seq = m.sword2_seq
	m.sword_cut_r = m.sword2_cut_r
	m._sword_from = m._sword2_from
	m._sword_lock = Vector2.INF
	m.sword_brace = m.sword2_brace
	m.sword_scrape = m.sword2_scrape
	m.sword_from = 1
	_second = true
	var p := target(m, tb)
	_second = false
	m.sword_act = keep[0]
	m.sword_var = keep[1]
	m.sword_u = keep[2]
	m.sword_seq = keep[3]
	m.sword_cut_r = keep[4]
	m._sword_from = keep[5]
	m._sword_lock = keep[6]
	m.sword_brace = keep[7]
	m.sword_scrape = keep[8]
	m.sword_from = keep[9]
	return p


## This frame's pose for model m (tb: the torso's basis in the model's frame, for the aim).
static func target(m: MechModel, tb: Basis) -> Dictionary:
	var p := _target(m, tb)
	if m.sword_act == "arc":
		p = _dual_arc(m, p, _second)
	if m.sword_from == 0 and (m.sword_act == "draw" or m.sword_act == "sheathe"):
		p = mirror(p)  # (the left pylon's sword: drawn / put back over the left shoulder)
	if m.stance > 0.5 or m.sword_act == "draw" or m.sword_act == "sheathe":
		return p
	if m.sword_act == "levi" or m.sword_act == "drill" or m.sword_act == "saw" or m.sword_act == "plunge" or m.sword_act == "ground":
		return p  # (the spin's wheel is level, whatever the aim; the plunge goes in at its feet; a ground move is its clip's)
	if not SwordCqb.OLD_SWINGS and (m.sword_act == "ready" or m.sword_act == "slash"):
		return p  # (the four fixed cuts: no sinking into a low aim / standing up for a high one)
	return height(p, aim_offset(m, tb).x)


## The pose sunk into a low aim / stood up for a high one (pitch: degrees, + up).
static func height(p: Dictionary, pitch: float) -> Dictionary:
	var q := p.duplicate()
	var c := float(p.get("crouch", 0.0))
	var ln := float(p.get("lean", 0.0))
	if pitch < 0.0:
		var k := clampf(pitch / AIM_PITCH.x, 0.0, 1.0)
		q["crouch"] = maxf(c, CROUCH_LOW * k)
		q["lean"] = ln + LEAN_LOW * k
	else:
		var k := clampf(pitch / AIM_PITCH.y, 0.0, 1.0)
		q["crouch"] = c * (1.0 - k)
		q["lean"] = ln + LEAN_HIGH * k
	return q


## The F-4's draw keys (MechV3 build_jian: its sword pylon lays the Type-79 edge-up over the shoulder, as the Jian's own (the
## Developer 2026-11-11, "the sword is mounted on backwards"), the hilt further in and forward than the Kagerou's): REACH, TAKE and
## PULL moved with the hilt (MechV3.jian_take), their edges up. Once.
## The F-4's draw reach (the Developer 2026-11-11: "all the arm needs to do is be straight in front, curl like its lifting a
## dumbell ... to grab the sword handle"): the arm out straight ahead, then curled up and back onto the hilt as the pylon slides it
## forward, the hand's path bowed up through JIAN_CURL_MID (all from the hilt, torso frame).
const JIAN_REACH_UP := Vector3(2.1, -2.4, -3.3)  # (the arm straight out in front, a little down: the hand ~5.7 m from the shoulder)
const JIAN_CURL_MID := Vector3(1.3, 1.0, -2.6)  # (the curl's bow: up in front of the shoulder)
const JIAN_OUT_SHARE := 0.35  # (of the reach's eased run: out straight ahead; the rest the curl)


## Through keys at s 0..1, each leg's share of s by how far the hand goes on it (so an even speed through the keys, no stop at
## each): the draw's smooth runs.
static func chain(keys: Array, s: float) -> Dictionary:
	var ln := PackedFloat32Array()
	var tot := 0.0
	for i in keys.size() - 1:
		var d := maxf(((keys[i + 1]["f"] as Vector3) - (keys[i]["f"] as Vector3)).length(), 0.5)
		ln.append(d)
		tot += d
	var at := clampf(s, 0.0, 1.0) * tot
	for i in ln.size():
		if at <= ln[i] or i == ln.size() - 1:
			return lerp_pose(keys[i], keys[i + 1], clampf(at / ln[i], 0.0, 1.0))
		at -= ln[i]
	return keys[keys.size() - 1]
const JIAN_PULL_OUT := Vector3(0.2, 1.1, -3.2)  # (from the hilt: the draw's pull, up and forward along the blade)
static var _jk := {}  # (per style: the F-16's pylons sit elsewhere on its back, RIG_F16 "jian_shift")
static func _jian_keys(m: MechModel) -> Array:
	if not _jk.has(m.shape_key()):
		var tf := MechV3.jian_take(m)
		var ks := []
		for p: Dictionary in [REACH, TAKE, PULL]:
			var q := p.duplicate()
			q["f"] = tf + ((p["f"] as Vector3) - (TAKE["f"] as Vector3))
			if p == REACH:  # (the hand up above the shoulder and over, then down onto the hilt: it went through the shoulder, the Developer 2026-11-11)
				q["f"] = tf + JIAN_REACH_UP
			elif p == PULL:  # (drawn up and out forward, clear of the clamps: it pushed the blade down through them, the Developer 2026-11-11)
				q["f"] = tf + JIAN_PULL_OUT
			q["edge"] = Vector3(0, 1, 0)
			ks.append(q)
		_jk[m.shape_key()] = ks
	return _jk[m.shape_key()]


static func _target(m: MechModel, tb: Basis) -> Dictionary:
	var u := clampf(m.sword_u, 0.0, 1.0)
	var from: Dictionary = m._sword_from if not m._sword_from.is_empty() else rest(m, tb)
	var rch := REACH
	var tk := TAKE
	var pul := PULL
	if (m.sword_act == "draw" or m.sword_act == "sheathe") and MechV3.jian(m):
		var jk := _jian_keys(m)  # (the F-4's sword pylon: its own hilt place, the blade edge-up over the shoulder)
		rch = jk[0]
		tk = jk[1]
		pul = jk[2]
	match m.sword_act:
		"draw":
			var t0 := DRAW_TAKE
			if MechV3.jian(m):
				if u < t0:  # (the F-4: out straight ahead, then the curl up onto the hilt as it slides forward; one
					# motion eased once, start to grab, never stopping at the arm's straight-out point)
					var s := soft(u / t0)
					if s < JIAN_OUT_SHARE:
						return lerp_pose(from, rch, s / JIAN_OUT_SHARE)
					var cq := (s - JIAN_OUT_SHARE) / (1.0 - JIAN_OUT_SHARE)
					var mid := lerp_pose(rch, tk, 0.5)
					mid["f"] = (tk["f"] as Vector3) + JIAN_CURL_MID
					return lerp_pose(lerp_pose(rch, mid, cq), lerp_pose(mid, tk, cq), cq)
				# (out of the clamps, up overhead and down to the guard: one motion eased once, no stop at each key)
				return chain([tk, pul, OVER, rest(m, tb)], soft((u - t0) / (1.0 - t0)))
			return _pylon_pose(m, tb, true, u, [from, rch, tk, pul])
		"sheathe":
			return _pylon_pose(m, tb, false, u, [from, rch, tk, pul])
		"ready":  # (the wind-up held, drawn right back, the body coiled, the blade on the cursor; dead still:
			# the Developer 2026-10-15, its breathing rocked the chest and the view with it off a held chop)
			var kr := cut_keys(m, aim_offset(m, tb))
			var held := lerp_pose(kr[0], kr[1], -0.15 if SwordCqb.OLD_SWINGS else -0.05)
			held["pitch"] = minf(float(held["pitch"]), OVER_MAX if absf(m.sword_cut_r) < 1.0 else 84.0)  # (never past upright, the overhead's jodan aside: the arms went over the head and twisted)
			return lerp_pose(from, held, soft(u))
		"slash":
			var k := cut_keys(m, m._sword_lock if m._sword_lock.is_finite() else aim_offset(m, tb))
			var a := SLASH_CUT.x
			var b := SLASH_CUT.y
			var sn := swing_n(k)
			if u < SLASH_HOLD:
				return lerp_pose(from, leading(k[0], sn), soft(u / SLASH_HOLD))
			if u < a:  # (a beat at the top: drawn back a touch further, the weight loading)
				var coil := lerp_pose(k[0], k[1], -0.13 * sin(PI * 0.5 * (u - SLASH_HOLD) / (a - SLASH_HOLD)))  # (coiling further back to the very last)
				coil["pitch"] = minf(float(coil["pitch"]), OVER_MAX if absf(m.sword_cut_r) < 1.0 else 84.0)  # (but never past upright, the jodan aside)
				return leading(coil, sn)
			if u < b:
				var s := (u - a) / (b - a)
				var e := s * s * s * (s * (6.0 * s - 15.0) + 10.0)  # (smootherstep: slow off the top, fastest through the middle)
				var q := lerpf(s, e, 0.6) * SLASH_OVER
				if q <= 1.0 and not SwordCqb.OLD_SWINGS:
					return floor_pose(leading(passing(k[0], k[1], q), sn))
				return floor_pose(leading(lerp_pose(k[0], k[1], q), sn))
			if u < SLASH_SETTLE:
				return floor_pose(leading(lerp_pose(k[0], k[1], lerpf(SLASH_OVER, 1.0, span(u, b, SLASH_SETTLE))), sn))
			return lerp_pose(leading(k[1], sn), rest(m, tb), span(u, SLASH_SETTLE, 1.0))
		"parry", "guard":
			# The last rendered pose already includes the dual spacing. Add it only once.
			var entry := unspread(from) if m.sword2_held else from
			var held := block_pose(m, tb, false)
			if m.sword_act == "guard":
				return lerp_pose(entry, held, soft(u))
			# Cross the blades inside the shorter dual parry window. Timing is cosmetic.
			var peak := 0.20 if m.sword2_held else 0.31
			var meet := block_pose(m, tb, true)
			if u < peak:
				return lerp_pose(entry, meet, soft(u / peak))
			return lerp_pose(meet, held, span(u, peak, 1.0))
		"flourish":
			return flourish(m, tb, clampf(m.sword_u, 0.0, 1.0))
		"levi":
			return levi(m, tb, clampf(m.sword_u, 0.0, 1.0))
		"drill":
			return vault(m, tb, u, from) if absi(m.sword_var) == BLEND_VAR else drill(m, tb, u)
		"plunge":
			return plunge(from, m, tb, u)
		"mocap":
			return SwordMocap.pose(from, rest(m, tb), m, SwordMocap.current, clampf(m.sword_u, 0.0, 1.0))
		"ground":  # (THE GROUND SWORD STYLE: the move's clip, SwordGround)
			return SwordGround.pose(from, rest(m, tb), m, m.sword_var, clampf(m.sword_u, 0.0, 1.0))
		"saw":
			return saw(m, tb, clampf(m.sword_u, 0.0, 1.0))
		"sweep":
			return sweep(tb, m.sword_brace, u)
		"scrape":
			var spot := m.sword_scrape
			if not spot.is_finite():  # (a remote pilot's: the last clinger the model shows)
				spot = Vector3(1.2, 2.6, -1.2)
				if not m._clingers.is_empty():
					spot = m.torso.global_transform.affine_inverse() * m._clingers.back().global_position
			var sk := scrape_keys(spot)
			if u < 0.35:
				return lerp_pose(from, sk[0], soft(u / 0.35))
			if u < 0.7:
				return lerp_pose(sk[0], sk[1], span(u, 0.35, 0.7))
			return lerp_pose(sk[1], rest(m, tb), span(u, 0.7, 1.0))
		"arc":
			var p := arc_pose(float(m.sword_var), TsfHands.has(m))  # (not aimed: low or high is the move's own)
			var sd := signf(float(m.sword_var)) if m.sword_var != 0 else 1.0
			# (the wind-up: the chest wound hard the other way and the blade drawn back, the knees loading;
			# then the body unwinds through the turn, leading it)
			var wound := p.duplicate()
			wound["twist"] = float(p.get("twist", 0.0)) - sd * ARC_COIL
			# (the pivot's: the blade chambered a further 90 degrees back across the body, so its cut sweeps 270
			# with the hull's 180, the Developer 2026-10-17; the spin's: just drawn back)
			var piv := absi(m.sword_var) % 2 == 1
			wound["yaw"] = float(p["yaw"]) - sd * (ARC_PIVOT_WIND if piv else ARC_COIL * 0.6)
			wound["lean"] = float(p.get("lean", 0.0)) - 8.0
			p["twist"] = float(p.get("twist", 0.0)) + sd * ARC_LEAD
			if piv and absi(m.sword_var) < 3:
				# (the low pivot, the Developer 2026-10-17: it starts with the blade high, chambered back; swoops low
				# through the middle of the turn; comes back up at the end)
				var hi := arc_pose(sd * 3.0, TsfHands.has(m))
				hi["twist"] = float(hi.get("twist", 0.0)) - sd * ARC_COIL
				hi["yaw"] = float(hi["yaw"]) - sd * ARC_PIVOT_WIND
				var up := lerp_pose(arc_pose(sd, TsfHands.has(m)), arc_pose(sd * 3.0, TsfHands.has(m)), PIVOT_END_K)  # (the Developer 2026-11-08: finishes at chest height, was overhead)
				up["twist"] = float(up.get("twist", 0.0)) + sd * ARC_LEAD
				if u < ARC_IN:
					return lerp_pose(from, hi, soft(u / ARC_IN))
				if u < 0.3:
					return lerp_pose(hi, p, span(u, ARC_IN, 0.3))
				if u < 0.66:
					return p  # (low through the middle of the turn: what it's for, the small ones round you)
				if u < 0.86:
					return lerp_pose(p, up, span(u, 0.66, 0.86))
				return lerp_pose(up, rest(m, tb), span(u, 0.85, 1.0) * 0.6)
			if u > 0.8:  # (the follow-through, the Developer 2026-11-08: carried on round past the turn, the body after it;
				# the return to the guard comes after, from here)
				var ft := p.duplicate()
				ft["yaw"] = float(p["yaw"]) + sd * ARC_FOLLOW
				ft["twist"] = float(p.get("twist", 0.0)) + sd * ARC_FOLLOW * 0.5
				ft["lean"] = float(p.get("lean", 0.0)) + 4.0
				return lerp_pose(p, ft, span(u, 0.8, 1.0))
			if u < ARC_IN:
				return lerp_pose(from, wound, soft(u / ARC_IN))
			return lerp_pose(wound, p, span(u, ARC_IN, ARC_IN + (0.35 if piv else 0.2)))  # (the pivot's 90 swept, not snapped)
	return lerp_pose(from, rest(m, tb), soft(u))


## A cut's blade never past MAX_DOWN below level: aimed low, the follow-through's overshoot would carry
## it on under the feet and round behind (it cut what stood behind).
const MAX_DOWN := -60.0  # (2026-10-17 audit: -78 buried the follow-throughs in the road)


static func floor_pose(p: Dictionary) -> Dictionary:
	if float(p["pitch"]) < MAX_DOWN:
		p["pitch"] = MAX_DOWN
	return p


## Is the sword in the hand now (not on its pylon): held, and past the draw's hand-over / before the
## sheathe's let-go.
static func in_hand(m: MechModel) -> bool:
	if not m.sword_held:
		return false
	match m.sword_act:
		"draw":
			return m.sword_u >= DRAW_TAKE
		"sheathe":
			return m.sword_u < SHEATHE_LET
	return true


## Pylon i's sword as the swords move (the right: pylon(); the left, with dual swords: its sword's own,
## the primary drawn from it or the second sword): [deploy, present]; x -1 not a sword pylon's to say.
static func pylon_of(m: MechModel, i: int) -> Vector2:
	if MechV3.pylon_sword_key(m, i) == "":  # (the right's, the left's second; or the only one on the left: MechV3.sword_home)
		return Vector2(-1.0, 0.0)
	if m.sword_held and m.sword_from == i:
		return _pylon_move(m.sword_act, m.sword_u)
	if i == 0 and m.sword2_held:
		return _pylon_move(m.sword2_act, m.sword2_u)
	return Vector2(STOW_RAISE, 0.0)


## The sword's pylon (the right one) as the sword moves: [deploy 0..1, the slide's present 0..1]; x -1:
## not the sword's to say (it follows the pintle servo).
static func pylon(m: MechModel) -> Vector2:
	return pylon_of(m, 1)


## THE PYLON DRAW / SHEATHE's hand, shared (the Type-79's, and THE PYLON HOLSTER's Type 87, MechModel.rack_hand: the Developer
## 2026-11-16, "over the shoulder, the same way the pylon sword draw works"): the leg of the hand's way at u, [key a, key b, t] through
## the keys [0 from, 1 REACH, 2 TAKE, 3 PULL, 4 OVER, 5 rest, 6 FREE]. take: the draw (up round the head to REACH, onto the hilt
## at TAKE as the pylon presents it (DRAW_TAKE), pulled forward off it, up over and down to the guard); else the sheathe (the
## same back, let go on the slide at SHEATHE_LET, out round the head and down free).
static func pylon_leg(take: bool, u: float) -> Array:
	if take:
		if u < 0.26:
			return [0, 1, span(u, 0.06, 0.26)]
		if u < DRAW_TAKE:
			return [1, 2, span(u, 0.26, DRAW_TAKE)]
		if u < 0.58:
			return [2, 3, span(u, DRAW_TAKE, 0.58)]
		if u < 0.76:
			return [3, 4, span(u, 0.58, 0.76)]
		return [4, 5, span(u, 0.76, 1.0)]
	if u < 0.24:
		return [0, 4, span(u, 0.0, 0.24)]
	if u < 0.44:
		return [4, 3, span(u, 0.24, 0.44)]
	if u < SHEATHE_LET:
		return [3, 2, span(u, 0.44, SHEATHE_LET)]
	if u < 0.8:  # (off the hilt and out round the head, then down)
		return [2, 1, span(u, SHEATHE_LET + 0.04, 0.8)]
	return [1, 6, span(u, 0.8, 1.0)]


## Where the hand changes over on the pylon (the hilt / the gun taken, or let go): of the move.
static func pylon_swap_u(take: bool) -> float:
	return DRAW_TAKE if take else SHEATHE_LET


## The pylon's swing up over the shoulder as the move has it (_pylon_move's deploy, STOW_RAISE .. 1 as 0 .. 1): THE PYLON
## HOLSTER's pylon arm carrying the Type 87 up to the hand and back down on the sword's own beats.
static func pylon_up(take: bool, u: float) -> float:
	return clampf((_pylon_move("draw" if take else "sheathe", u).x - STOW_RAISE) / (1.0 - STOW_RAISE), 0.0, 1.0)


static func _pylon_pose(m: MechModel, tb: Basis, take: bool, u: float, k: Array) -> Dictionary:
	var lg := pylon_leg(take, u)
	var ks := [k[0], k[1], k[2], k[3], OVER, null, FREE]
	if lg[0] == 5 or lg[1] == 5:
		ks[5] = rest(m, tb)
	return lerp_pose(ks[lg[0]], ks[lg[1]], lg[2])


static func _pylon_move(act: String, su: float) -> Vector2:
	var u := clampf(su, 0.0, 1.0)
	match act:
		"draw":
			if u < DRAW_TAKE:
				return Vector2(lerpf(STOW_RAISE, 1.0, span(u, 0.0, 0.22)), span(u, 0.16, DRAW_TAKE - 0.02))  # (turned over, then slid forward, the two run together a little: no stop between)
			return Vector2(1.0 - span(u, 0.55, 0.85), 1.0 - span(u, 0.46, 0.56))
		"sheathe":
			if u < SHEATHE_LET:
				return Vector2(span(u, 0.0, 0.3), span(u, 0.3, SHEATHE_LET - 0.04))
			return Vector2(lerpf(1.0, STOW_RAISE, span(u, 0.74, 1.0)), 1.0 - span(u, 0.64, 0.74))
	return Vector2(0.0, 0.0)  # (in the hand: the empty pylon folded away)


## The cut's swing plane (k: its wind-up and end keys): the axis the blade turns about from the one to the other, through
## the middle (so a near half-turn over the top still has a sure way round); ZERO for a thrust (the blade barely turns).
static func swing_n(k: Array) -> Vector3:
	var yw := dir_of(k[0])
	var ym := dir_of(lerp_pose(k[0], k[1], 0.5))
	var yt := dir_of(k[1])
	var n := yw.cross(ym) + ym.cross(yt)
	return n.normalized() if n.length() > 0.3 else Vector3.ZERO


## p with its edge leading the swing about n (square to the blade, the way the tip travels). The cut's own edge, the
## end tip minus the wind-up's, lies almost ALONG the blade in the wind-up (the blade's drawn back down the cut's line),
## so the edge there came out either way round: backwards in the wind-up now and then (the Developer 2026-11-11).
static func leading(p: Dictionary, n: Vector3) -> Dictionary:
	if n == Vector3.ZERO:
		return p
	var q := p.duplicate()
	q["edge"] = n.cross(dir_of(p))
	return q


## The sword's frame (torso frame) for a pose: y along the grip (dir), z away from the edge.
static func basis_of(p: Dictionary) -> Basis:
	var y := dir_of(p)
	var e: Vector3 = p.get("edge", Vector3(0, -1, 0))
	e = e - y * e.dot(y)
	if e.length_squared() < 0.0001:  # (the edge along the blade: any square to it)
		e = Vector3(0, 0, -1) - y * (-y.z)
	var z := -e.normalized()
	return Basis(y.cross(z).normalized(), y, z)


## THE PLUNGE (SwordCqb "plunge", the Developer 2026-11-19: a downward stab into the ground at its feet off an Alt + C): both
## hands up high before the chest, the blade hanging point down (PLUNGE_UP) through the fall (u held at PLUNGE_HOLD); at the
## plant driven straight down, the body crouched deep and pitched over it (PLUNGE_IN) into the ground just before its feet;
## held in, then wrenched up out (PLUNGE_OUT) and back to the guard.
## PLUNGE_UP: the Developer's Pose Lab save (docs/poses/2026-11-19_15-39-26 "plunge pose 1": the hands corrected), the sword read off it in
## the torso's frame (pose_lab --pl-dump), its shoulder blocks as posed; kept as posed ("posed"). PLUNGE_IN / PLUNGE_OUT built from it:
## the same grip and blade line, driven down / drawn back up.
const PLUNGE_UP := {"f": Vector3(-0.2, 5.12, -3.67), "yaw": 0.0, "pitch": -71.0, "edge": Vector3(0, 0.3254, -0.9456), "twist": 0.0, "lean": -6.0, "crouch": 0.1, "left": 1.0, "posed": 1.0,
	"pads": [Quaternion(0.6459, 0.0679, -0.0795, 0.7562), Quaternion(0.3988, -0.0419, 0.0958, 0.9111)]}
const PLUNGE_IN := {"f": Vector3(-0.2, -1.8, -4.6), "yaw": 0.0, "pitch": -74.0, "edge": Vector3(0, 0.2756, -0.9613), "twist": 0.0, "lean": 22.0, "crouch": 0.85, "left": 1.0}
const PLUNGE_OUT := {"f": Vector3(-0.2, 0.8, -4.0), "yaw": 0.0, "pitch": -62.0, "edge": Vector3(0, 0.4695, -0.8829), "twist": 0.0, "lean": 10.0, "crouch": 0.5, "left": 1.0}


static func plunge(from: Dictionary, m: MechModel, tb: Basis, u: float) -> Dictionary:
	var h := SwordCqb.PLUNGE_HOLD
	var i := SwordCqb.PLUNGE_IN
	var s := SwordCqb.PLUNGE_STUCK
	if u <= h:
		return lerp_pose(from, PLUNGE_UP, soft(u / h))
	if u <= i:
		var k := (u - h) / (i - h)
		return lerp_pose(PLUNGE_UP, PLUNGE_IN, k * k)  # (accelerating down: driven in)
	if u <= s:
		var deep := PLUNGE_IN.duplicate()
		deep["f"] = (PLUNGE_IN["f"] as Vector3) + Vector3(0.0, -0.25, 0.0) * sin(PI * (u - i) / (s - i))  # (leant on, a shove deeper)
		return deep
	var o := s + (1.0 - s) * 0.4
	if u <= o:
		return lerp_pose(PLUNGE_IN, PLUNGE_OUT, soft((u - s) / (o - s)))  # (wrenched out)
	return lerp_pose(PLUNGE_OUT, rest(m, tb), soft((u - o) / (1.0 - o)))


## How long a move runs (s), for a remote model playing it between state packets.
static func length_of(act: String) -> float:
	return {"ready": READY_IN, "slash": SLASH_LEN, "parry": PARRY_LEN, "draw": DRAW_LEN, "sheathe": SHEATHE_LEN, "guard": 0.2, "arc": 0.5, "scrape": 0.8, "sweep": SwordCqb.SWEEP_LEN, "flourish": SwordCqb.FLOURISH_LEN, "levi": PilotMech.SPIN_T_TWIN, "drill": SwordCqb.DRILL_LEN, "saw": SwordCqb.SAW_LEN, "plunge": SwordCqb.PLUNGE_LEN, "mocap": SwordMocap.length(SwordMocap.current)}.get(act, RETURN_LEN)
