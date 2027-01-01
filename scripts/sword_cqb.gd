class_name SwordCqb
extends RefCounted
## THE CQB MODULE (the Developer 2026-10-15): the Type-79 in both hands, no rifles. main.gd owns one
## for the player's machine (V3 / k89 only: the sword is that model's); SwordMoves holds the poses.
##
##   5 (action "sword")   the pylon draws it into the hands / takes it back (the Developer 2026-10-15:
##                        5 again; T is the gun pintles' only). Into an empty hand; with a gun in the
##                        sword's hand 5 puts that gun on the hip first and brings it back with the
##                        sheathe (_holster_first, list item 71)
##   H + LMB / RMB / both  that hand's rifle (or both) to its hip holster / back in hand (the sword
##                        sheathed first); H with no click: a hint
##   G                    (Weapons.toggle_alt) the hand guns' other barrel: the Type-87's 120 mm
##   LMB                  held: the next cut winds up and waits ("ready"), the mouse aiming it (the blade
##                        cursor: up to 60 degrees round, 60 down / 45 up, the hull still); let go: it
##                        cuts there (the aim latched as it goes), the mouse turning the hull again.
##                        Tapping chains quick cuts (down-left, up-right, level); a pause resets the chain
##   RMB                  the parry: the blade swept up across the front; an attack landing in its
##                        window (PARRY_WIN) is turned aside whole and the attacker thrown back.
##                        Held on: the high guard, every melee blow cut to GUARD_TAKE
##   Q+D / A+E + sword    vault and cut down, landing turned 180 on the legs or in jump mode
##   Q+E + LMB            the spin's 360: the whirlwind
##   NOE                  the blade braced out at the side of the pylon it came from (the right),
##                        trailing ~45 degrees and angled down: fly past them close and it cuts (BRACE_*
##                        by the speed). LMB: to the left side; RMB: back to the right. Pressed again
##                        on the side it's on, held: raised out level with the machine, down again
##                        when let go (the Developer 2026-10-15)
##   LMB, no sword        the left hand empty: grab (HandGrab) what's latched on, else a small BETA
##                        near the cursor; held a second, crushed, dropped
##
## The damage is the blade's: each physics tick the blade's sweep since the last (forte, middle, tip,
## from MechModel.sword_blade) is tested against the BETA near it, and anything it passes through
## takes the cut once per swing (Swarm.hit, the host's on a client as every hit is).

## THE CQB OVERHAUL (the Developer 2026-10-16): the old swings (the cut chain, the pivot / spin chords)
## mothballed behind OLD_SWINGS (false); kept to go back to. Now: each button its hand; LMB DRAGGED gives
## the cut's way (SwordMoves.drag_keys; no drag: the overhead chop), a TAP a quick cut (QUICK_*), HELD and
## let go a heavy one (the wind-up held, SLASH_DMG); RMB the parry (tap) / block (held); MMB the grip
## (one hand / two: GRIP_*); two hands on it and a Tank-class on the hull with nothing pressed for
## SCRAPE_IDLE: the blade scrapes it off (any button stops it).
const OLD_SWINGS := false
const NOE_OUT_DEFAULT := true  # NOE: the blade out to the side unless a button's held (then down); false swaps them
const SLASH_DMG := 6.0  # a heavy cut: anything but a Destroyer-class in one, a Grappler-class (6 hp) too (the Developer 2026-10-16; retune if unbalanced)
const QUICK_DMG := 2.5  # a quick cut: Tank / Soldier-class in one, a Grappler-class in three
static func blade_bits(m: MechModel) -> int:
	return Swarm.HIT_SWORD_BIT if m.sword_one_hand or m.sword2_held else Swarm.HIT_SWORD_BIT | Swarm.HIT_HEAVY_BIT


## THE GRAPPLER-CLASS GOES IN ONE (the Developer 2026-10-28: "it should basically be 1 swing kills in NOE flyby and general
## slashing"): any cut that lands (a slash, a quick cut, the arc, the braced NOE blade) takes a Grappler-class's whole
## hp. Everything else takes the cut's own damage. (Its claws turning a blade aside: maybe later, not now.)
## TWO HANDS ON IT, ALWAYS (the Developer 2026-12-27: "sometimes grapplers have more HP I think and survive a hit, so make 2h variant
## smash em"): they do, an old one or one with a charred crust up to 8.25 of the 6 (Swarm._apply_traits), or a mod's.
static func vs(kind: String, dmg: float, bits := 0) -> float:
	if kind == "grappler" and dmg > 0.0:
		if bits & Swarm.HIT_HEAVY_BIT:
			return maxf(dmg, KILL_DMG)
		return maxf(dmg, float(Swarm.KINDS["grappler"]["hp"]))
	return dmg


## THE HELD BLADE (the Developer 2026-12-27: "can swords have an auto kill against tank class on a modest angle based on where the
## blade is being held when not attacking, kind of like a shields block, but less rigorous but the bonus is it kills a tank if it
## does connect, 2 swords get the effect left and right"): a Tank-class leaping at the hull (or grabbing as it's run into) within
## HELD_COS of the way the blade is held from the hull lands on it and dies (Swarm._fly / _contact, the host's). Each sword in hand
## has its own side; none while it's swung, drawn or put away. Player, guests and AI alike.
const HELD_COS := 0.766  # 40 degrees either side of it
const HELD_ACTS := ["", "ready", "guard"]


static func held_catches(p, at: Vector3) -> bool:
	var mo := ShieldBlock.model_of(p)
	if mo == null or not mo.sword_held or p.get("phase") != "mech" or p.get("downed") == true:
		return false
	var to := Vector2(at.x - p.sim_pos.x, at.z - p.sim_pos.z)
	if to.length() < 0.5:
		return false
	to = to.normalized()
	for i in 2:
		var act: String = mo.sword2_act if i == 1 else mo.sword_act
		if not (act in HELD_ACTS or (act == "ground" and SwordGround.is_step(mo.sword2_var if i == 1 else mo.sword_var))):
			continue
		var b := mo.sword2_blade() if i == 1 else mo.sword_blade()
		if b.size() < 3:
			continue
		var w := b[1] - mo.global_transform * Vector3(0, 7.0, 0)  # (from the hull's middle to the blade's)
		if Vector2(w.x, w.z).normalized().dot(to) >= HELD_COS:
			return true
	return false


const QUICK_LEN := 0.6  # s, the whole quick cut
const TAP_T := 0.22  # s: LMB let go before this, the quick cut; held longer, the heavy one
## The drag's convention (the Developer 2026-10-16): false, Mount & Blade's default: the mouse moved right
## brings the cut in FROM the right (the blade travels right to left; up: an overhead chop down); true, the
## inverted one some prefer: the blade travels the way the mouse went.
const DRAG_INVERT := false
const DRAG_MIN := 14.0
const BACKHAND_R := 870.0  # (the cut's code for a one-handed backhand: + in from the left (the right hand's), - from the right (the left's): SwordMoves.drag_keys)
const SIDE_CUT := 62.0  # degrees the side cuts' plane is tipped (90 would be a level sweep)  # px of drag before it shapes the cut (less: the overhead chop)
const DRAG_PRE_MS := 150  # (the flick just before the press counts too: a tap has no time to drag)
const SCRAPE_IDLE := 0.6  # s with nothing pressed before the blade goes for a clinger
const SCRAPE_LEN := 0.8
const SCRAPE_LEN_1H := 1.3  # (one-handed: slower, the Developer 2026-10-16)
const SCRAPE_KILL := 0.52  # (of SCRAPE_LEN) the blade across it: off, dead
const ARC_DMG := 4.0  # the pivot's and the spin's sweeping cut
const BRACE_DMG := 3.0  # NOE, braced, at BRACE_FULL m/s (scaled by the speed, BRACE_MIN up)
const BRACE_FULL := 60.0
const BRACE_MIN := 22.0  # m/s: slower than this the braced blade only shoves
const BRACE_REHIT := 0.6  # s before the braced blade can cut the same one again
## THE FLOURISH (the Developer 2026-11-08: "that stereotypical sword flourish wrist move thing"): on the legs, the sword
## out and nothing cut, parried or pressed for FLOURISH_IDLE s, the blade's spun a full turn round the wrist and back
## into the guard (SwordMoves "flourish"; one-handed and dual: a wrist twirl, the second sword a beat behind;
## two-handed: a bigger, slower wheel at the side). Looks only: it cuts nothing; any button breaks out of it. Once a
## calm spell, again after FLOURISH_GAP s more of it.
const FLOURISH_IDLE := 4.0
const FLOURISH_GAP := 20.0
const FLOURISH_LEN := 0.8
const FLOURISH_LEN_2H := 1.1
const FLOURISH_LAG := 0.2  # (of its length: the second sword's twirl behind the first's)
var _flourish_t := -100.0
## AFTER A CUT (the Developer 2026-11-08: "can they do it after a move quickly"): a cut that landed (on the legs, not
## chained into another) flows straight into a quicker flourish from its follow-through instead of the plain return
## to the guard. Looks only for now (FLOURISH_AFTER_DMG 0); any button breaks out of it as ever.
const FLOURISH_AFTER := true
const FLOURISH_AFTER_LEN := 0.55
const FLOURISH_AFTER_U := 0.12  # (of the cut past its cutting span: the follow-through done)
var flourishes := 0
## NOE's DRIVE-BY SWEEP (the Developer 2026-11-07: "instead of just having the sword static when we pass an enemy, can it
## play an extended swipe type animation with a generous hitbox that persists"; "scale the damage quite up its got to be
## devastating to make up for the fact its suicidally insane, high skill cap, and takes up gun slots"): braced in NOE and
## under way (BRACE_MIN up), a BETA coming into the blade's reach on its side (SWEEP_LEAD s ahead) sets off a sweep: wound
## back, swung wide forward past it, settled back into the brace (SwordMoves "sweep"). Its blade cuts the whole swing at
## SWEEP_REACH x the reach, each BETA once a swing, for SWEEP_DMG (scaled by the speed as the brace's); SWEEP_GAP s held
## in the brace before the next. The buttons (side, out / down) as ever between sweeps.
## OFF (the Developer 2026-11-16: "remove the flourish from NOE sword mode, its still triggering, make sure its both swords dont
## do it now"): no drive-by sweep on either sword; true puts it back.
const NOE_SWEEP := false
const SWEEP_LEN := 0.7
const SWEEP_GAP := 0.3
const SWEEP_DMG := 10.0  # at BRACE_FULL m/s, x0.6 .. x1.6 by the speed (a Tank-class has 2, a Grappler-class 6)
const SWEEP_BIG := 1.5  # (the Destroyer-class's 60: x this, ~4 sweeps at 60 m/s)
const SWEEP_REACH := 1.5
## m of forgiveness round every BETA the blade's tested against, every cut (the Developer 2026-11-19: "have a slightly larger fake
## htbox so you can actually hit stuff in melee")
const HIT_PAD := 3.0
const SWEEP_LEAD := 0.3  # s ahead it looks for one coming
const SWEEP_LIVE := Vector2(0.08, 0.85)  # (of the sweep) the blade cutting
var _sweep_cd := 0.0
## NOE's TWIN-BLADE SPIN (the Developer 2026-11-08: "for NOE flight mode, with 2 swords ... a spin when you q+E, try to make
## the pose look cool rather than clumsy"): both swords out, the NOE spin's two turns (PilotMech.start_spin) are a
## spinning blade-wheel: the arms swept out wide, both blades level out to the sides like rotor blades (the disc tipped a
## little: one high, one low), their edges leading and the blades trailing the turn, then snapped back into the
## brace. Both blades cut all round it (each BETA once a sword a spin) at the sweep's reach and SPIN_DMG.
const SPIN_DMG := 8.0
## THE NOE BLADE MOVES ONE-SHOT (the Developer 2026-11-08: "I want these moves to one shot basically everything we have in
## game right now as payoff for their insane difficulty and risk, so if you do the buzzsaw for example over the top of a
## fort class, its just shredding it and kills it"): the sweep, the twin-blade spin, the drill and the buzzsaw (KILL_ACTS)
## kill whatever their blades meet: any BETA outright (KILL_DMG: through even the Destroyer-class's crest, 0.02 of it),
## a Fort-class through its hide anywhere (FortClass.sword_cut shred), a Heavy Laser-class anywhere on its body.
const KILL_ACTS := ["sweep", "levi", "drill", "saw", "plunge"]
const KILL_DMG := 100000.0
var _levi_ground := false  # (this spin made on the legs: it cuts as the old whirl, ARC_DMG)
## The hop spin (PilotMech.spin_feet): its time laid onto the spin's keys (the coil while it crouches, the whip at the take-off,
## round and rising in the air, the flick as it lands), and the dust thrown up where it comes down.
const HOP_KEYS := [[0.0, 0.0], [0.2, 0.12], [0.3, 0.24], [0.62, 0.86], [1.0, 1.0]]
var _levi_up := false


static func _hop_pose_u(x: float) -> float:
	for i in HOP_KEYS.size() - 1:
		var a: Array = HOP_KEYS[i]
		var b: Array = HOP_KEYS[i + 1]
		if x <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / (float(b[0]) - float(a[0])))
	return 1.0


const LEVI_HOLD := 0.22  # s the flick's held at the end (on the legs / hover) before the guard
var _levi_hold := -1.0
var _levi_turn := 0


## THE PLUNGE (the Developer 2026-11-19: "if im mid air dash + c + any sword attack button does a downwards thrust that retros the
## TSF down hard and slams its sword into the ground at its feet, like a downwards stabbing attack"): a cut button pressed or held
## through an Alt + C (PilotMech.plunge_ok) makes it the plunge: the units drive it all the way down (PilotMech.hd_plunge), the
## sword up two-handed, point down, over the fall (SwordMoves PLUNGE_UP: u held at PLUNGE_HOLD); at the plant it's driven down
## into the ground at its feet (u on through PLUNGE_IN: the blade one-shots what it goes through, KILL_DMG), the slam's shock
## round it (PLUNGE_SHOCK_DMG in PLUNGE_SHOCK_R: the small ones), held in PLUNGE_STUCK, wrenched out and back to the guard.
const PLUNGE_LEN := 1.5  # s from the press to back at the guard, without the fall
const PLUNGE_HOLD := 0.18  # (of u) raised point down: held there while it falls
const PLUNGE_IN := 0.32  # (of u) driven in by here
const PLUNGE_STUCK := 0.62  # (of u) in the ground till here, then wrenched out
const PLUNGE_SHOCK_R := 14.0  # m round the stab: the slam's shock
const PLUNGE_SHOCK_DMG := 4.0  # (a Soldier-class 1, a Tank-class 2: dead; a Grappler-class 6 hurt)
var _pl_n := 0  # the player's plant count it last stabbed on
var plunges := 0  # (tests) made


## A motion-captured move (SwordMocap, the Developer 2026-11-21: "show our TSF with a 2h sword"): tests start one with
## --mocap=<clip>@<s>[;<clip>@<s>]; the hull turns with the clip's hips, the blade cuts as any move's does.
var _mc_due: Array = []
var _mc_yaw0 := 0.0
var _mc_rt := Vector2.ZERO  # (the clip's travel so far: the machine steps with it, so the feet stay where they're put)


func _mocap_tick(dt: float) -> bool:
	if act != "mocap":
		if _mc_due.is_empty() or _t < float(_mc_due[0][1]) or act == "draw" or act == "sheathe" or model.stance > 0.7:
			return false
		SwordMocap.current = _mc_due[0][0]
		_mc_due.pop_front()
		_mc_yaw0 = player.yaw
		_mc_rt = Vector2.ZERO
		_start("mocap", 0, SwordMocap.length(SwordMocap.current))
		_sfx("sword_swing", 0.0)
		if log_on:
			LogBatch.out("SWORD MOCAP %s at %.2f (%.2f s), at %.0f, %.0f facing %.0f" % [SwordMocap.current, _t, _len, player.pos.x, player.pos.z, rad_to_deg(player.yaw)])
	u = minf(u + dt / _len, 1.0)
	player.yaw = _mc_yaw0 + deg_to_rad(SwordMocap.hull_yaw(SwordMocap.current, u))
	player.yaw_target = player.yaw
	var rt := SwordMocap.root(SwordMocap.current, u)
	var dr := (rt - _mc_rt) * (model._thigh + model._shin)
	_mc_rt = rt
	player.pos += Vector3(cos(_mc_yaw0), 0.0, -sin(_mc_yaw0)) * dr.x + Vector3(-sin(_mc_yaw0), 0.0, -cos(_mc_yaw0)) * dr.y
	_push()
	_cut(dt)
	player.sword_code = code()
	player.sword_u = u
	player.blade_cursor = false
	if u >= 1.0:
		_start("", 0, SwordMoves.RETURN_LEN)
	return true


# --- THE GROUND SWORD STYLE (SwordGround; the Developer 2026-11-28: "work on sword animations for all styles fighting on the
# ground, proper human analogous animations and reasonably agile, that will be the ground sword style") --------------------------
## On its feet with a blade in hand (not NOE, not hovering on the units, not off the ground): each click of the cut button the next
## cut of the style's chain (A, B, C, the finisher; a counter: the finisher), each a human's cut with its footwork (SwordGround's
## clips), thrown from where the last left off and recovered into the guard if nothing follows; W W + the button the thrust; a
## double tap of A / D / S / W the footwork step that way. The hull turns with the clip's hips about the pilot's aim (the mouse
## still steers it), the machine travels with the clip's hips (planted feet stay put), and a cut steps in at what's ahead as the
## click combo's did (_combo_step). Dual swords: the chain's cuts swap hands (A the right, B the left, C the right, the finisher
## both). GROUND_STYLE false: the click combo on the legs as before.
const GROUND_STYLE := true
const GS_TURN_BACK := 0.35  # (of a move) the leftover turn from the last move eased out by here
const GS_THRUST_V := 14.0  # m/s: the thrust's drive forward (the Gekishin's thrust step's)
const GS_STEP_FREE := 0.55  # (of a step) another step or a cut may start from here
var _g_aim := 0.0  # the pilot's aim the move's turn is laid on (the mouse moves it)
var _g_wrote := 0.0  # (the yaw_target last written: the mouse's turn since is the pilot's)
var _g_face := 0.0  # the hull's facing at the move's start (its travel is in this frame)
var _g_off := 0.0  # the hull's turn left over from the last move, eased out
var _g_rt := Vector2.ZERO
var _g_n := 0  # the chain's next cut
var _g_swung := false  # this cut's weight and sound have gone (once a cut)
var _g_was := false  # (the style was on: the guard's gesture when it comes on)
var _g_gest_t := -9.0
## THE 360 SLASH (the Developer 2026-12-15: "ask codex to animate a proper stylistic / cool 360 sword slash", "wire it in";
## "I hold down Q+E and I spin for a few seconds, tapping q+E just does the move as is"): Q+E with the cut button on the feet is
## Codex's authored move (SwordGround.SPIN: two hands, two swords, sword and gun each its own clip), in place of THE PIROUETTE there
## (hovering and in the air the pirouette as before). Q and E still both held as its turn comes round: another turn
## (SwordGround.SPIN_LOOP, steady: no hit-stop in it), and another, each cutting afresh, till a key's let go or SPIN_HOLD_MAX s of them; then the finish
## (SPIN_END). --no-ground-spin: the pirouette on the feet as it was.
static var GROUND_SPIN := not ("--no-ground-spin" in OS.get_cmdline_user_args())
const SPIN_HOLD_MAX := 3.0  # s of turns held on
## THE LOW TURN (a player 2026-12-24: "q+e on ground / walk mode doesnt seem to target tanks very well"): the clips turn the blade at
## chest height, 7 to 15 m up, over a Tank-class (4.6 m). With small BETA by it and no Destroyer-class in reach (its crest and legs
## are cut as ever), the turn is tipped down onto them: SwordGround.spin_low, on other screens by the arms' pitch (jump_slash_pitch).
const SPIN_LOW := -24.0  # degrees: the blade at least this far below level
const SPIN_LOW_RATE := 160.0  # degrees a second, in and out: down by the time it cuts
const SPIN_LOW_UP := 6.0  # m over its feet: one leaping or clinging higher isn't what it's tipped down for
const SPIN_LOW_LEAD := 0.35  # s of its own way ahead it looks
var _gsp_low := 0.0  # degrees now
var _gsp_low_to := 0.0
var _gsp_low_due := 0.0
var ground_spins := 0  # (tests)
var ground_spin_turns := 0  # (tests: the turns held on)
var _gsp_t := 0.0  # s of turns held on this spin
var _gsp_jolted := false  # (this part of the spin has had its one hit jolt)
var ground_moves := 0  # (tests)
var ground_steps := 0
var _gs_due: Array = []  # (tests: --gs=<move>@<s>;...: cut = the chain's next cut, thrust, l, r, b, f = steps)


# --- THE CHAMBERED BLADE (the Developer 2026-12-01: "if we HOLD the LMB, it chambers the blade ready for a swing, but in that mode
# the sword's hitbox will count as slashing damage against BETA. Stationary it won't do much against a Grappler-class, but if we do
# an alt dash, then it can drawcut a bit like the NOE mode") -------------------------------------------------------------------
## On the legs and hovering on the units (never NOE): the cut button HELD keeps the cut at the top of its wind-up, the blade
## chambered; let go and the cut goes as ever (a tap is the cut as before: nothing waits on the hold). While it's chambered the
## edge is live against what it touches: slow (under BRACE_MIN), CHAMBER_STILL_DMG a touch, each one once a hold
## (a Soldier-class dead, a Tank-class in two, a Grappler-class barely marked: no one-cut rule for it, vs() not applied); carried
## fast (a hard dash, a boost), NOE's braced blade's own draw cut, BRACE_DMG by the speed, a Grappler-class cut down as there.
const CHAMBER := true
const CHAMBER_STILL_DMG := 1.0
const CHAMBER_WALK_V := 1.2  # m/s: moving faster than this chambered, the legs are the walk's
const CHAMBER_WALK_WAIT := 0.2  # s chambered before they are (a dash: at once): an ordinary click holds the button ~0.1 s, and in a cut's lunge that gave the legs to the walk for a frame or two and back, the boots jumping 2 to 3 m each way
const CHAMBER_BACK := 0.03  # (of the move) short of the cut's live span it's held at
var chambered := false
var _ch_t := 0.0  # s it's been so
var chambers := 0  # (tests) times it was held chambered
var chamber_hits := 0  # (tests) what the chambered edge touched
var _ch_ok := false  # the button held since the cut's press: it may chamber
var _gsp_auto := 0.0  # (tests: --gs=spinhold<s>@<s>: the 360 slash's keys held this long)
var _ch_auto := 0.0  # (tests: --gs=hold@<s>: the button held this long from the next cut)


# --- THE SOFT LOCK (the Developer 2026-12-15: "a softlock targeting assist feature, for swords when someone chambers the sword but
# doesnt release (gets ready to attack), can the cursor recognise and do soft-lock on to a suitable target e.g. grappler and then
# the dash key dashes them towards the target, needs to be a suitable range so no lock on for distant targets only dash distance") ---
## While the blade's chambered (the cut button held), never in NOE / HAF: the BETA nearest the aim inside LOCK_CONE of it that an
## Alt dash can reach (its gap to the blade's reach no more than HardDash's level distance) is locked: the bigger it is the more
## off the aim it may be (LOCK_SIZE_K: a Grappler-class over the Tank-class beside it), a lock kept a little past the cone
## (LOCK_KEEP) so it doesn't flicker. Soft: the aim's eased onto it (LOCK_PULL; the mouse still wins, and off past the cone it
## lets go), the HUD brackets it. Alt + W with a lock: the hard dash goes at it and stops with it at LOCK_STOP of the blade's
## reach (PilotMech._hd_lock), the hull turned to it; the chambered cut lets itself go as it comes into reach (_slock_auto). Nothing in the dash's
## reach: no lock, the dash as ever. --no-soft-lock: off. The Type-65 held ready locks the same way, at its own distances (CqbKnife.held).
static var SOFT_LOCK := not ("--no-soft-lock" in OS.get_cmdline_user_args())
const LOCK_CONE := 22.0  # degrees off the aim
const LOCK_KEEP := 1.5
const LOCK_PULL := 2.5  # (a second: of what the aim's off it)
const LOCK_SIZE_K := 1.4  # degrees of the cone a metre of its radius is worth
const LOCK_STOP := 0.35  # (of the blade's reach) where the dash stops short of it (0.75 at first: the cut let go there fell short of a Grappler-class)
const LOCK_KNEE_SIZE := 10.0  # m: a Fort-class knee counts as this big for the pick
const LOCK_MIN_GAP := 4.0  # m: closer than this to the reach it's the cut's already, the dash as ever
var slock := {}  # {id, at: its middle, kind, d: m flat, gap: m to close, dir: the flat way}
var slocks := 0  # (tests)
var lock_dashes := 0


## What the lock goes with: the sword chambered, or the knife held ready (CqbKnife.held).
func _lock_held() -> bool:
	return knife.held if _knife_out() else chambered


func _knife_out() -> bool:
	return not drawn and knife != null and knife.hand >= 0


## The knife's own ticks of it (CqbKnife.update: with no sword drawn the rest of update isn't run), and the knife gone.
func knife_lock(dt: float) -> void:
	if not drawn:
		_slock_auto(dt)
		_slock_tick(dt)


func knife_gone() -> void:
	if not drawn:
		_slock_go = {}
		_slock_off("the knife away")


func _slock_off(why: String) -> void:
	if slock.is_empty():
		return
	slock = {}
	if log_on:
		LogBatch.out("SWORD LOCK off (%s) at %.2f" % [why, _t])


## Each tick: the lock found, kept or let go, and the aim eased onto it.
func _slock_tick(dt: float) -> void:
	if not SOFT_LOCK or not Game.sword_lock or not _lock_held() or player.noe or player.haf or player.downed or player.pinned or Game.swarm == null:
		_slock_off("the chamber let go" if not _lock_held() else "no")
		return
	if player.hd_phase != HardDash.PHASE_NONE:
		return  # (dashing: held as it was)
	var aim := -player.basis().z
	if Game.weapons != null:
		aim = Game.weapons.aim_dir()
	aim.y = 0.0
	if aim.length() < 0.05:
		return
	aim = aim.normalized()
	var far: float = HardDash.distance(HardDash.K_FWD)
	var kn := _knife_out()
	var keep := int(slock.get("id", -1))
	# (what may be locked: [id, where it stands, its middle, kind, its radius, the radius it counts as for the pick])
	var cands := []
	for c in _about(player.pos, far + reach() + 14.0):
		if not bool(Swarm.balive(c)):
			continue
		var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(c)), {})
		var r := float(kd.get("r", 3.0))
		cands.append([int(c["id"]), Swarm.bpos(c), Swarm.bpos(c) + Vector3(0, float(kd.get("h", 3.0)) * 0.5, 0), String(Swarm.bkind(c)), r, r])
	# (A FORT-CLASS'S KNEES, the Developer 2026-12-15: "make sure fort class knee joints get a lock on": each leg still on it,
	# its knee's ring (the blade takes the leg off there, FortClass.SWORD_KNEE_R); picked ahead of anything small beside it)
	for fi in FortClass.all.size():
		var ft: FortClass = FortClass.all[fi]
		if kn or ft == null or not is_instance_valid(ft) or ft.dead:  # (the knife can't take a leg off)
			continue
		for li in 8:
			if ft.severed & (1 << li):
				continue
			var kp: Vector3 = ft.knee_at(li)
			cands.append([-(fi * 16 + li + 1), kp, kp, "fort knee", 0.0, LOCK_KNEE_SIZE])
	var best := {}
	var bs := INF
	for cd: Array in cands:
		var to: Vector3 = (cd[1] as Vector3) - player.pos
		to.y = 0.0
		var d := to.length()
		if d < 0.5:
			continue
		var kept := int(cd[0]) == keep
		var ang := rad_to_deg(aim.angle_to(to / d))
		if ang > LOCK_CONE * (LOCK_KEEP if kept else 1.0):
			continue
		var gap := d - (CqbKnife.LOCK_BLADE - CqbKnife.LOCK_IN + CqbKnife.hit_r(String(cd[3])) if kn else float(cd[4]) + reach() * LOCK_STOP)
		if gap > far:
			continue
		var sc := ang - float(cd[5]) * LOCK_SIZE_K + d * 0.03 - (6.0 if kept else 0.0)
		if sc < bs:
			bs = sc
			best = {"id": int(cd[0]), "at": cd[2], "kind": cd[3], "d": d, "gap": maxf(gap, 0.0), "dir": to / d, "r": maxf(float(cd[4]), 4.0)}
	if best.is_empty():
		_slock_off("nothing in the dash's reach")
		return
	if int(best["id"]) != keep:
		slocks += 1
		_sfx("latch", -14.0)
		if log_on:
			LogBatch.out("SWORD LOCK on %s at %.0f m (gap %.0f m) at %.2f" % [best["kind"], best["d"], best["gap"], _t])
	slock = best
	var dir: Vector3 = slock["dir"]
	var err := wrapf(atan2(-dir.x, -dir.z) - player.yaw_target, -PI, PI)
	player.yaw_target += err * minf(LOCK_PULL * dt, 1.0)


## THE LOCK DASH'S CUT (the Developer 2026-12-15: "can the soft lock release its attack automatically at correct distance"; "add
## a toggle option near the soft lock for auto release or let player do it": GAMEPLAY > LOCK DASH CUT, Game.sword_lock_cut): after
## Alt + W at a lock, the attack goes by itself as the locked one comes inside LOCK_CUT_AT of the blade's reach (sooner by
## LOCK_CUT_LEAD s of the dash's speed at it), the button still held or not. On the feet it is the THRUST (level, straight at it,
## the hull turned squarely onto it), not the chambered cut let go: that one swings high and takes a quarter of a second to come
## round, over a Grappler-class whose claws got there first. Hovering: the chambered cut let go. Only off a lock dash: standing chambered, the cut's the
## pilot's to let go as ever. Dropped if the chamber's let go first, the locked one dies, or LOCK_CUT_WAIT s after the dash ends
## with it still out of reach.
const LOCK_CUT_AT := 0.6
const LOCK_CUT_LEAD := 0.15  # s (the thrust takes ~0.25 s to drive out; 0.25 let go too far out at speed)
const LOCK_CUT_WAIT := 0.5
var _slock_go := {}
var lock_cuts := 0  # (tests)


## Where a locked one is now (its id: SwordCqb.slock's); null if it's gone.
func _slock_where(id: int) -> Variant:
	if id < 0:
		var fi := (-id - 1) / 16
		var li := (-id - 1) % 16
		if fi >= FortClass.all.size():
			return null
		var ft: FortClass = FortClass.all[fi]
		if ft == null or not is_instance_valid(ft) or ft.dead or ft.severed & (1 << li):
			return null
		return ft.knee_at(li)
	if Game.swarm == null:
		return null
	for c in _about(player.pos, HardDash.distance(HardDash.K_FWD) + reach() + 30.0):
		if int(c["id"]) == id and bool(Swarm.balive(c)):
			return Swarm.bpos(c)
	return null


func _slock_auto(dt: float) -> void:
	if _slock_go.is_empty():
		return
	var at = _slock_where(int(_slock_go["id"]))
	if not _lock_held() or at == null or not Game.sword_lock_cut:  # (GAMEPLAY > LOCK DASH CUT MANUAL: the pilot's to let go)
		_slock_go = {}
		return
	if player.hd_phase == HardDash.PHASE_NONE:
		_slock_go["t"] = float(_slock_go["t"]) + dt
	var to: Vector3 = (at as Vector3) - player.pos
	to.y = 0.0
	var d := to.length() - float(_slock_go["r"])
	var closing := maxf(Vector3(player.vel.x, 0.0, player.vel.z).dot(to.normalized()), 0.0) if to.length() > 0.5 else 0.0
	if _knife_out():
		d = to.length() - CqbKnife.hit_r(String(_slock_go["kind"])) - CqbKnife.LOCK_BLADE
		if d <= closing * CqbKnife.LOCK_LEAD:
			knife.let_go()
			if to.length() > 0.5:
				player.yaw_target = atan2(-to.x, -to.z)
			lock_cuts += 1
			if log_on:
				LogBatch.out("KNIFE LOCK cut: let go at the %s, %.1f m out of reach, closing %.0f km/h, at %.2f" % [_slock_go["kind"], d, closing * 3.6, _t])
			_slock_go = {}
			return
	elif d <= reach() * LOCK_CUT_AT + closing * LOCK_CUT_LEAD:
		_ch_ok = false  # (the cut goes, as if the button were let go)
		_ch_auto = 0.0
		if _g_driver() != 0 and not player.noe and not player.hover and not player.haf:  # (a ground cut chambered: the dash skims, so not "grounded")
			# (on the feet: the THRUST, level and straight at it. The chambered cut swings high and takes a quarter of a second to
			# come round: it went over a Grappler-class, whose claws got there first)
			_g_start(SwordGround.THRUST, 1)
			_g_n = 0
			_servo(-3.0)
			if to.length() > 0.5:
				player.yaw_target = atan2(-to.x, -to.z)  # (squarely onto it as it goes: it has moved since the dash was aimed)
		lock_cuts += 1
		if log_on:
			LogBatch.out("SWORD LOCK cut: let go at the %s %.1f m off (reach %.0f m, closing %.0f km/h) at %.2f" % [_slock_go["kind"], d, reach(), closing * 3.6, _t])
		_slock_go = {}
		return
	if float(_slock_go["t"]) > LOCK_CUT_WAIT:
		if log_on:
			LogBatch.out("SWORD LOCK cut: not let go, the %s still %.1f m off after the dash, at %.2f" % [_slock_go["kind"], d, _t])
		_slock_go = {}


## Alt + W (PilotMech): the locked one to dash at, {dir: the flat way, want: m to cover}; {} none (the dash as ever).
func lock_dash() -> Dictionary:
	if slock.is_empty() or float(slock["gap"]) < LOCK_MIN_GAP:
		return {}
	lock_dashes += 1
	_slock_go = {"id": int(slock["id"]), "r": float(slock["r"]) if int(slock["id"]) >= 0 else 0.0, "kind": slock["kind"], "t": 0.0}
	if log_on:
		LogBatch.out("SWORD LOCK dash at %s, %.0f m to cover, at %.2f" % [slock["kind"], slock["gap"], _t])
	return {"dir": slock["dir"], "want": float(slock["gap"])}


## The chambered edge's damage now, and whether it's the slow touch (no one-cut rule for a Grappler-class).
func _ch_slow() -> bool:
	return Vector2(player.vel.x, player.vel.z).length() < BRACE_MIN


func _ch_dmg() -> float:
	if _ch_slow():
		return CHAMBER_STILL_DMG
	return BRACE_DMG * clampf(Vector2(player.vel.x, player.vel.z).length() / BRACE_FULL, 0.4, 1.6)


## Each tick of a cut that may chamber: the button still held (and not in NOE / HAF, nor down)? `held`: the cut button.
func _ch_held(held: bool, dt: float) -> bool:
	if _ch_auto > 0.0:
		_ch_auto -= dt
		held = true
	if not CHAMBER or not _ch_ok:
		return false
	if not held or player.noe or player.haf or player.downed or player.pinned:
		_ch_ok = false
		return false
	return true


## Chambered this tick or not: the first tick of it counted, the let-go clearing what the held edge touched (the cut hits afresh).
func _ch_set(on: bool) -> void:
	if on == chambered:
		return
	chambered = on
	player.sword_hold = on
	if on:
		chambers += 1
		_servo(-5.0)
	else:
		_hits.clear()
		_hits2.clear()
		model.set_meta("gs_walk", false)
	if log_on:
		LogBatch.out("SWORD %s at %.2f (%s, %.0f km/h)" % ["CHAMBERED" if on else "chamber let go: the cut", _t, act if act != "" else act2, Vector2(player.vel.x, player.vel.z).length() * 3.6])


## Is the machine fighting on its feet: the ground style's moves.
func ground_style() -> bool:
	return chain_style() and player.grounded and not player.hover


# The upper body keeps the same attack clock across take-off and landing.
func chain_style() -> bool:
	return GROUND_STYLE and drawn and player.phase == "mech" and not player.noe and not player.haf \
		and model.stance < 0.3 and not player.downed and not player.pinned


## A ground move under way (either sword's): the one whose clip has the body. 0 none, 1 the first sword's, 2 the second's.
func _g_driver() -> int:
	if act == "ground":
		return 1
	if model.sword2_held and act2 == "ground":
		return 2
	return 0


## Free for a new move: at rest, or a move past its chain point / a step past GS_STEP_FREE.
func _g_free() -> bool:
	var d := _g_driver()
	if d == 0:
		return (act == "" or act == "guard" or act == "flourish") and (not model.sword2_held or act2 == "" or act2 == "guard" or act2 == "flourish")
	var ix := vari if d == 1 else vari2
	var uu := u if d == 1 else u2
	return uu >= (GS_STEP_FREE if SwordGround.is_step(ix) else SwordGround.chain_u(model, ix))


## Start ground move idx on sword `which` (1 the first, 2 the second, 3 both: the second a beat behind).
func _g_start(idx: int, which: int) -> void:
	var going := _g_driver() != 0 and not SwordGround.Chain.active(model)
	_ch_ok = false
	_ch_set(false)
	if not going:
		_g_aim = player.yaw
		_g_off = 0.0
	else:
		_g_off = wrapf(player.yaw - _g_aim, -PI, PI)  # (where the last move had turned it: eased back onto the aim)
	_g_wrote = player.yaw_target
	_g_face = player.yaw
	_g_rt = Vector2.ZERO
	_g_swung = false
	_gsp_jolted = false
	var ln := SwordGround.length(model, idx)
	if which & 1:
		_start("ground", idx, ln)
	elif act in ["ground", "parry", "guard", "flourish"]:
		_start("", 0, SwordMoves.RETURN_LEN)
	if model.sword2_held:
		if which & 2:
			_start2("ground", idx, ln)
			if which == 3 and not SwordGround.is_spin(idx):  # (the 360 slash: both blades to the one clock)
				u2 = -COMBO_LAG * 0.5
		elif act2 in ["ground", "parry", "guard", "flourish"]:
			_start2("", 0, SwordMoves.RETURN_LEN)
	_queued = false
	_idle_t = 0.0
	ground_moves += 1
	# The hand-loadout test counts a combo cut once, including a two-blade finisher.
	if idx >= SwordGround.A and idx <= SwordGround.FIN:
		_test_slashes += 1
	var ck = main.get("cockpit")
	if ck != null:  # (the cockpit's hands: every new action its gesture, the Developer 2026-10-10)
		if SwordGround.is_step(idx):
			ck.gesture("gs_step")
		elif idx == SwordGround.THRUST:
			ck.gesture("gs_thrust")
		elif idx == SwordGround.FIN or idx == SwordGround.SPIN:
			ck.gesture("gs_fin")
	if log_on:
		LogBatch.out("SWORD GROUND %s (%s, %s) %.2f s at %.2f" % [SwordGround.NAMES[idx], SwordGround.kind(model), ["", "right", "left", "both"][which], ln, _t])


# LMB advances a single alternating chain. RMB owns guard even during a cut.
var _chain_stroke:=0
var _contact_time:=0.
var _impact_done:=false

# Jump-mode aiming is local to the sword pose. Pick again during the wind-up,
# then keep the angle through contact even if the first edge kills the target.
const LOW_CUT_SCAN := 0.08
const LOW_CUT_CONE := 52.0
var _low_cut_due := 0.0
var _low_cut_pitch := INF

func _jump_cut_target() -> float:
	var view := player.blade_aim()
	var forward := -player.basis().z
	forward.y = 0.0
	forward = forward.normalized()
	var aim := forward.rotated(Vector3.UP, view.y)
	var locked := int(slock.get("id", -1))
	if not slock.is_empty() and slock.get("kind") not in ["tank", "warrior", "laser"]:
		return INF
	var reach_m := reach()
	var score := INF
	var pitch := INF
	for c in _about(player.pos, reach_m + 8.0):
		if (locked >= 0 and int(c["id"]) != locked) or Swarm.blatched(c) or Swarm.bair(c):
			continue
		var kind := Swarm.bkind(c)
		var kd: Dictionary = Swarm.KINDS[kind]
		var rel := Swarm.bpos(c) - player.pos
		var height := rel.y
		rel.y = 0.0
		var dist := rel.length()
		if dist < 0.5 or dist > reach_m + float(kd["r"]) or forward.dot(rel) <= 0.0:
			continue
		var angle := rad_to_deg(aim.angle_to(rel))
		if angle > LOW_CUT_CONE:
			continue
		# Favour the pilot's line of attack. A Grappler in the sights
		# should keep its normal slash even with Tanks on either side.
		var rank := angle + dist * 0.65 - minf(8.0, float(kd["r"]))
		if rank >= score:
			continue
		if kind not in ["tank", "warrior", "laser"]:
			score = rank
			pitch = INF
			continue
		# The TSF's origin is at its feet. Use the actual ground at the
		# target and the reach of this blade, including on uneven terrain.
		var drop := 12.0 - height - float(kd["h"]) * 0.5
		if drop < 7.0 or Vector2(dist, drop).length() > reach_m + float(kd["r"]) + 1.0:
			continue
		score = rank
		pitch = clampf(atan2(-drop, dist) - deg_to_rad(11.0), PilotMech.BLADE_PITCH.x, deg_to_rad(-32.0))
	return pitch


func _jump_cut_aim(fresh: bool) -> void:
	if not Game.jump_slash_assist or not player.hover or player.grounded or _return_cut or Game.swarm == null:
		_low_cut_pitch = INF
		_low_cut_due = 0.0
		return
	if fresh:
		_low_cut_due = 0.0
	if _chain_stroke == 0 and _t >= _low_cut_due:
		_low_cut_due = _t + LOW_CUT_SCAN
		_low_cut_pitch = _jump_cut_target()


func low_cut_active() -> bool:
	return _low_cut_pitch != INF and Game.jump_slash_assist and player.hover and not player.grounded and not _return_cut and SwordGround.Chain.active(model)


# Radians. Keep a deeper manual cut, and let the pilot aim up out of the assist.
func jump_slash_pitch(manual: float) -> float:
	var d := _g_driver()
	if d != 0 and SwordGround.is_spin(vari if d == 1 else vari2):
		return deg_to_rad(_gsp_low)  # (THE LOW TURN: the aim has no say in the 360 slash)
	if not low_cut_active():
		return manual
	var up := maxf(manual, player.blade_aim().x)
	return lerpf(minf(manual, _low_cut_pitch), manual, smoothstep(deg_to_rad(4.0), deg_to_rad(15.0), up))


func _ground_cut() -> void:
	var dual_now:=model.sword2_held
	var i:=0
	if SwordGround.Chain.active(model):
		i=(SwordGround.Chain.index(model)+1) % (5 if dual_now else 4)
	_countering=counter_t>0.
	if _countering and not dual_now:i=3
	counter_t=0.
	_chain_stroke=0
	_contact_time=0.
	_impact_done=false
	_stop=0.
	var which:=(3 if i==4 else (2 if i%2==0 else 1)) if dual_now else 1
	_g_start(mini(i,3),which)
	_jump_cut_aim(true)
	if i==4:
		# Shared clock, left-leading scissor in the existing move packet.
		vari2=2
		u2=0.
		_push2()
	var span:=SwordGround.length(model,mini(i,SwordGround.FIN))
	if which&1:_len=span
	if which&2:_len2=span
	_ch_ok=not dual_now
	_servo(-6.)

func _chain_contact():
	if not SwordGround.Chain.active(model):return
	if not model.sword_one_hand and not model.sword2_held:
		_contact_time=[.046,.050,.103,.075][vari]
		_stop=_contact_time
	else:
		_stop=minf(_stop,.026 if model.sword2_held else .05)

func _chain_clear():
	_queued=false
	_ch_set(false)
	if act=="ground":_start("",0,SwordMoves.RETURN_LEN)
	if act2=="ground":_start2("",0,SwordMoves.RETURN_LEN)

func _chain_tick(dt:float,left:bool,right:bool,held:bool,guard:bool)->bool:
	var twin:=model.sword2_held
	var heavy:=not twin and not model.sword_one_hand
	var i:=SwordGround.Chain.index(model)
	var row:=SwordGround.Chain.row(model,i)
	if not chain_style():
		_chain_clear()
		return false
	if _return_cut:
		# One blade counters. Only a fresh press can parry again.
		if right or _ram_id >= 0:
			if _ram_id >= 0:
				_start2("guard", 0, 0.2)
			else:
				_parry()
			return false
		if not guard and act == "guard":
			_start("", 0, SwordMoves.RETURN_LEN)
		u = minf(u + dt / _len, 1.0)
	elif (heavy or twin) and (right or guard):
		_parry()
		return false
	if left and i != 4:
		_queued = true
	var uu:=u if act=="ground" else u2
	var duration:=float(row[4]-row[0])
	var rate:=1.6 if _return_cut else SwordGround.Chain.rate(model)
	if _stop>0.:
		rate=1.-.74*clampf(_stop/_contact_time,0.,1.) if heavy and _contact_time>0. else .45
	uu=minf(1.,uu+dt*60.*rate/duration)
	var ch:=false
	if not twin and _ch_held(held,dt):
		var limit:=maxf(.02,float(row[1]-row[0])/duration-CHAMBER_BACK)
		if uu>=limit:
			uu=limit
			ch=true
	_ch_set(ch)
	_ch_t=_ch_t+dt if ch else 0.
	if act=="ground":u=uu
	if act2=="ground":u2=uu
	var t:=SwordGround.Chain.clock(row,uu)
	_jump_cut_aim(false)
	var stroke:=SwordGround.Chain.stroke(model,i,uu)
	if stroke>0 and stroke!=_chain_stroke:
		_chain_stroke=stroke
		_hits.clear()
		_hits2.clear()
		_prop_hits.clear()
		_sfx("sword_swing",2.0 if heavy or i==4 else 0.)
		_servo(-3.)
		player.jolt.emit(.48 if heavy else .25)
	if heavy and i==3 and t>=248. and not _impact_done and ground_style():
		_impact_done=true
		player.jolt.emit(.85)
		_sfx("ground_hit",-1.)
	# Run both collision sweeps on the same tick, before any link
	# can change which hand owns the swing.
	_push()
	_push2()
	_cut(dt)
	if twin:_cut2()
	if not ch and t>=row[3]:
		var age:=t-float(row[3])
		if _queued:
			if age>(13. if twin else 16.):_chain_clear()
			_ground_cut()
			if not twin:_ch_ok=left and held
		elif uu>=1.:
			if _return_cut and guard:
				_start2("guard", 0, 0.2)
			else:
				_chain_clear()
			_idle_t=0.
	_ring_tick()
	player.sword_code=code()
	player.sword_u=u
	player.sword2_code=code2()
	player.sword2_u=u2
	player.blade_cursor=false
	return true

## Q+E with the cut button on the feet (PilotMech.start_spin): THE 360 SLASH. True if the chord's taken (the spin of the hull
## not made): started, or one already turning.
func ground_spin() -> bool:
	if not chain_style() or not slash_ok() or player.servo.locked():  # (SERVO OVERLOAD: a slash still waiting for the feet is dropped)
		return false
	var d := _g_driver()
	if d != 0 and SwordGround.is_spin(vari if d == 1 else vari2):
		return true
	_g_start(SwordGround.SPIN, 3 if model.sword2_held else 1)
	_g_n = 0
	_gsp_t = 0.0
	_gsp_low = 0.0
	_gsp_low_due = 0.0
	ground_spins += 1
	player.servo.special(player, "slash_360" if player.grounded and not player.hover else "spin", 0.8)  # (in the air it's the jump's spin)
	_hits2.clear()
	_servo(-6.0)
	return true


## THE LOW TURN, each tick of the slash: small BETA in reach and no Destroyer-class, down to SPIN_LOW; the cut done, back up.
func _spin_low_tick(ix: int, uu: float, dt: float) -> void:
	if uu > SwordGround.live(model, ix).y or not ground_style() or Game.swarm == null:
		_gsp_low_to = 0.0
	elif _t >= _gsp_low_due:
		_gsp_low_due = _t + LOW_CUT_SCAN
		_gsp_low_to = 0.0
		var r := reach() + Vector2(player.vel.x, player.vel.z).length() * SPIN_LOW_LEAD
		for c in _about(player.pos, r + 20.0):
			var kind := String(Swarm.bkind(c))
			var rel: Vector3 = Swarm.bpos(c) - player.pos
			if Vector2(rel.x, rel.z).length() > r + float(Swarm.KINDS[kind]["r"]):
				continue
			if kind == "destroyer":
				_gsp_low_to = 0.0
				break
			if kind != "grappler" and rel.y < SPIN_LOW_UP:
				_gsp_low_to = SPIN_LOW
	_gsp_low = move_toward(_gsp_low, _gsp_low_to, SPIN_LOW_RATE * dt)


## THE 360 SLASH could go, but for the feet (PilotMech._slash_spin waits for those).
func slash_ok() -> bool:
	return GROUND_SPIN and GROUND_STYLE and drawn and act != "draw" and act != "sheathe" and act2 != "draw" and act2 != "sheathe" \
		and not SwordMocap.clip(SwordGround.clip_name(model, SwordGround.SPIN)).is_empty()


## Its blade is going round (from the press to the end of the cut, and every turn held on): a Grappler-class it slides into neither
## stops it, hurts it nor floors it (main's _beta_bodies; the Developer 2026-12-17: "at least no collision/knock overs from hitting
## grapplers"). Their claws, slams and pounces land as ever ("grapplers should still be able to damage during q+E though").
func spin_turning() -> bool:
	var d := _g_driver()
	if d == 0:
		return false
	var ix := vari if d == 1 else vari2
	return SwordGround.is_spin(ix) and (u if d == 1 else u2) <= SwordGround.live(model, ix).y


## The spin's keys still held (Q and E; tests: --gs=spinhold<s>).
func _spin_held() -> bool:
	return _gsp_auto > 0.0 or (player.input_enabled and player._q_key and player._e_key)


## Each tick of the 360 slash: its turn come round with the keys still held, another (to SPIN_HOLD_MAX s of them); the last
## turn done, the finish. True if it started the next part.
func _spin_tick(ix: int, uu: float, dt: float) -> bool:
	_gsp_auto = maxf(_gsp_auto - dt, 0.0)
	var which := 3 if model.sword2_held else 1
	var turn := SwordGround.length(model, SwordGround.SPIN_LOOP)
	if ix == SwordGround.SPIN and uu >= SwordGround.spin_loop_u(model) and _spin_held() and chain_style():
		_gsp_t = turn
	elif ix == SwordGround.SPIN_LOOP and uu >= 1.0:
		if _spin_held() and _gsp_t + turn <= SPIN_HOLD_MAX and chain_style():
			_gsp_t += turn
		else:
			_g_start(SwordGround.SPIN_END, which)
			return true
	else:
		return false
	_g_start(SwordGround.SPIN_LOOP, which)
	_g_swung = true  # (its swing heard here, every turn)
	ground_spin_turns += 1
	_sfx("sword_spin", 0.0)
	return true


## A cut biting a BETA: the jolt of it (the cockpit's, and the chase camera's shake off it). THE 360 SLASH (the Developer
## 2026-12-15: "check the camera shake, seems to shake a bit in 3rd person"): one a slash, its first bite's and lighter (each
## thing it cut jolted again on top of the last: five in half a second), none at all in the turns held on (a jolt a turn and
## one a bite kept the camera shaking the whole spin).
func _hit_jolt(big: bool) -> void:
	var d := _g_driver()
	var ix := vari if d == 1 else vari2
	if d != 0 and SwordGround.is_spin(ix):
		if ix == SwordGround.SPIN_LOOP or _gsp_jolted:
			return
		_gsp_jolted = true
		player.jolt.emit(0.45 if big else 0.2)
		return
	player.jolt.emit(0.8 if big else 0.35)


## W W + the button: the thrust, driven forward off the front foot.
func _ground_thrust() -> void:
	_g_start(SwordGround.THRUST, 1)
	_g_n = 0
	var tg := _combo_target()
	var lf := -player.basis().z
	lf = Vector3(lf.x, 0.0, lf.z).normalized()
	var v := GS_THRUST_V
	if not tg.is_empty():
		v = minf(GS_THRUST_V + float(tg["gap"]) * COMBO_STEP_K, COMBO_STEP_CAP)
	var have := Vector3(player.vel.x, 0.0, player.vel.z).dot(lf)
	if have < v:
		player.vel += lf * (v - maxf(have, 0.0))
	player.servo.special(player, "lunge", QUICK_LEN)
	_servo(-3.0)


## A double tap of a way (SwordCqb.LUNGE_KEYS: fwd, back, left, right): that way's footwork step.
func _ground_step(k: int) -> void:
	ground_steps += 1
	_g_start(SwordGround.STEP + [3, 2, 0, 1][k], 1)


## Each tick a ground move is under way: its clock, the hull's turn and the machine's travel off the clip, the chain's next click,
## the recovery back to the guard. True while one is (the rest of update skipped).
func _ground_tick(dt: float, lmb_down: bool, rmb_down: bool, lmb_held := false, rmb_held := false) -> bool:
	if SwordGround.Chain.active(model):
		return _chain_tick(dt,lmb_down,rmb_down,lmb_held,rmb_held)
	var d := _g_driver()
	if d == 0:
		return false
	var rate := 0.2 if _stop > 0.0 else 1.0  # (hit-stop: the cut checks as the blade bites)
	if (act == "ground" and vari == SwordGround.SPIN_LOOP) or (act2 == "ground" and vari2 == SwordGround.SPIN_LOOP):
		rate = 1.0  # (THE 360 SLASH's turns held on: one steady spin, no check at each thing it cuts)
	if act == "ground":
		u = minf(u + dt / _len * rate, 1.0)
	if model.sword2_held and act2 == "ground":
		u2 = minf(u2 + dt / _len2 * rate, 1.0)
	# (THE CHAMBERED BLADE: the button held since the press, the cut stays at the top of its wind-up)
	var ch := false
	if _ch_held(lmb_held, dt):
		var gi := vari if act == "ground" else vari2
		if not SwordGround.is_step(gi) and gi != SwordGround.THRUST and not SwordGround.is_spin(gi):
			var hu := maxf(SwordGround.live(model, gi).x - CHAMBER_BACK, 0.02)
			if act == "ground" and u >= hu:
				u = hu
				ch = true
			if model.sword2_held and act2 == "ground" and u2 >= hu:
				u2 = hu
				ch = true
	_ch_set(ch)
	_ch_t = _ch_t + dt if ch else 0.0
	# (chambered and moving: the legs walk (or ride the dash) as ever, the arms keep the chamber; standing, the cut's own stance)
	var walk := ch and (_ch_t > CHAMBER_WALK_WAIT and Vector2(player.vel.x, player.vel.z).length() > CHAMBER_WALK_V or player.hd_phase != HardDash.PHASE_NONE or not player.grounded)
	if walk != bool(model.get_meta("gs_walk", false)):
		model.set_meta("gs_walk", walk)
	var ix := vari if d == 1 else vari2
	var can_guard := model.sword2_held or not model.sword_one_hand
	if can_guard and rmb_down and not SwordGround.is_spin(ix):
		_block_t = BLOCK_BUFFER
	var blocking := can_guard and (_block_t > 0.0 or rmb_held or rmb_down)
	# Cancel a chamber immediately, including the off-hand cut. A swing
	# already committed to the target must still reach its link point.
	if ch and blocking:
		_parry()
		return false
	var uu := clampf(u if d == 1 else u2, 0.0, 1.0)
	if SwordGround.is_spin(ix) and _spin_tick(ix, uu, dt):  # (THE 360 SLASH: the next turn or its finish begun)
		ix = vari if d == 1 else vari2
		uu = 0.0
	if SwordGround.is_spin(ix):
		_spin_low_tick(ix, uu, dt)
	var nm := SwordGround.clip_name(model, ix)
	var mir := d == 2
	# (the turn: the clip's hips about the aim, the mouse moving the aim, the last move's leftover eased out)
	_g_aim += wrapf(player.yaw_target - _g_wrote, -PI, PI)
	# (the clip's hips turn the model only, SwordMoves.ground_yaw: the hull and the camera stay on the aim, the Developer 2026-12-09:
	# "on foot the camera stays locked behind so it swings wildly following the animation")
	player.yaw = _g_aim
	player.yaw_target = player.yaw
	_g_wrote = player.yaw_target
	# (the travel: the clip's hips, in the move's starting facing; planted feet stay put)
	var rt := SwordMocap.root(nm, uu)
	if mir:
		rt.x = -rt.x
	var dr := (rt - _g_rt) * (model._thigh + model._shin)
	_g_rt = rt
	# Keep sampling the track so a hand-off never replays travel.
	if SwordGround.is_spin(ix) and not ground_style():
		dr = Vector2.ZERO
	elif ix <= SwordGround.FIN:
		dr *= 1.0 - model.gs_walk_weight()
	player.pos += Vector3(cos(_g_face), 0.0, -sin(_g_face)) * dr.x + Vector3(-sin(_g_face), 0.0, -cos(_g_face)) * dr.y
	# (the cut's weight as it starts down; its swing heard)
	var lv := SwordGround.live(model, ix)
	var u0 := uu - dt / maxf(_len if d == 1 else _len2, 0.05) * rate
	# (once a cut, and never while it's chambered: 1h_c is live from 0.019, under the 0.02 it's held at, so holding it gave the
	# jolt, the whoosh and the servo again every frame; a player 2026-12-14: "holding the click after the slash reaches the apex
	# makes it go HAM")
	if uu >= lv.x and not ch and not _g_swung and not SwordGround.is_step(ix):
		_g_swung = true
		player.jolt.emit(0.45 if ix == SwordGround.FIN else 0.3)
		_sfx("sword_swing", 2.0 if ix == SwordGround.FIN else 0.0)
		_servo(-3.0)
	if SwordGround.is_step(ix) and u0 < 0.27 and uu >= 0.27:
		player.jolt.emit(0.25)  # (the lead foot down)
	var free := uu >= (GS_STEP_FREE if SwordGround.is_step(ix) else SwordGround.chain_u(model, ix))
	if lmb_down and (free or not SwordGround.is_spin(ix)):  # (the 360 slash: the press that began it isn't a cut to follow it)
		_queued = true
	if blocking and free and (not SwordGround.is_spin(ix) or rmb_down):
		if rmb_down or _block_t > 0.0:
			_parry()
		else:
			_hold_guard()
	elif _queued and free and chain_style():
		_ground_cut()
	elif (act != "ground" or u >= 1.0) and (act2 != "ground" or u2 >= 1.0 or not model.sword2_held):
		if act == "ground":
			_start("", 0, SwordMoves.RETURN_LEN)
		if model.sword2_held and act2 == "ground":
			_start2("", 0, SwordMoves.RETURN_LEN)
		player.yaw_target = _g_aim  # (the hull turns back onto the aim as ever, the legs stepping it round)
		_idle_t = 0.0
		_queued = false
	_push()
	_cut(dt)
	_ring_tick()
	player.sword_code = code()
	player.sword_u = u
	player.sword2_code = code2()  # (the second sword too: left at its last cut, the others saw the 360 slash with that one still on it)
	player.sword2_u = u2
	player.blade_cursor = false
	return true


## Each tick: the style coming on (the guard's gesture) and the tests' schedule.
func _ground_watch() -> void:
	var on := ground_style() and act != "draw" and act != "sheathe"
	if on and not _g_was and _t - _g_gest_t > 1.5:
		_g_gest_t = _t
		var ck = main.get("cockpit")
		if ck != null:
			ck.gesture("gs_guard")
		if log_on:
			LogBatch.out("SWORD GROUND style on (%s) at %.2f" % [SwordGround.kind(model), _t])
	_g_was = on
	if not _gs_due.is_empty() and _t >= float(_gs_due[0][1]) and String(_gs_due[0][0]) in ["noe", "legs", "click"]:  # (NOE on / off, the cut button: in any mode)
		var k := String(_gs_due.pop_front()[0])
		player.auto["slash" if k == "click" else "noe"] = k != "legs"
		return
	if _gs_due.is_empty() or _t < float(_gs_due[0][1]) or not on:
		return
	var mv := String(_gs_due[0][0])
	_gs_due.pop_front()
	if mv.begins_with("spin"):  # (spin / spinhold<seconds>: the 360 slash, its keys held on that long)
		_gsp_auto = float(mv.substr(8)) if mv.begins_with("spinhold") and mv.length() > 8 else (SPIN_HOLD_MAX + 1.0 if mv == "spinhold" else 0.0)
		ground_spin()
	elif mv.begins_with("hold"):  # (hold / hold<seconds>: a cut with the button held on that long, 3 s unless said)
		_ch_auto = float(mv.substr(4)) if mv.length() > 4 else 3.0
		_ground_cut()
	elif mv == "thrust":
		_ground_thrust()
	elif mv in ["f", "b", "l", "r"]:
		_ground_step(["f", "b", "l", "r"].find(mv))
	elif _g_driver() == 0 or _g_free():
		_ground_cut()
	else:
		_queued = true


## The plunge: started off an Alt + C with a cut pressed, then run here; true while it is (the rest of update skipped).
func _plunge_tick(dt: float, pressed: bool) -> bool:
	if act != "plunge":
		if not pressed or not player.plunge_ok() or act == "draw" or act == "sheathe" or model.stance > 0.7:
			return false
		player.plunge_start()
		_start("plunge", 0, PLUNGE_LEN)
		_pl_n = player.plunge_n
		plunges += 1
		_sfx("sword_swing", 0.0)
		if log_on:
			LogBatch.out("SWORD PLUNGE raised at %.2f, agl %.1f" % [_t, player.agl])
	_tap = false
	if player.plunge_n != _pl_n:
		_pl_n = player.plunge_n
		u = maxf(u, PLUNGE_HOLD + 0.002)  # (past the hold: the stab goes)
		_hits.clear()
		_sfx("sword_swing", 4.0)
		var sw = Game.swarm
		var at := player.plunge_at - player.basis().z * 4.0
		var n0 := _alive_near(at, PLUNGE_SHOCK_R) if log_on else 0
		_plunge_kill(at)
		if sw != null:
			sw.splash_hit(at, PLUNGE_SHOCK_R, PLUNGE_SHOCK_DMG, player.slot)
		if log_on:
			LogBatch.out("SWORD PLUNGE planted at %.2f: the shock left %d of %d BETA in %.0f m alive" % [_t, _alive_near(at, PLUNGE_SHOCK_R), n0, PLUNGE_SHOCK_R])
	elif u < PLUNGE_HOLD + 0.001:
		if not player.hd_plunge:
			_start("", 0, SwordMoves.RETURN_LEN)  # (never got down: the dash ended in the air)
			return false
		u = minf(u + dt / _len, PLUNGE_HOLD)  # (raised, point down, through the fall)
		# (onto a Fort-class's back: the blade driven down into it as it comes down on it, its hide or a leg met on the way: dead,
		# the plunge on to the ground through where it was; looked a little ahead, so it's met before its bulk throws the machine off)
		if not FortClass.all.is_empty():
			var fa := player.pos - player.basis().z * 4.0 + Vector3(0.0, -8.0 + minf(player.vel.y, 0.0) * 0.15, 0.0)
			if FortClass.plunge_kill_all(fa, PLUNGE_KILL_R, 25.0) and log_on:
				LogBatch.out("SWORD PLUNGE into a Fort-class's back at %.2f, agl %.1f" % [_t, player.agl])
	else:
		u = minf(u + dt / _len * (0.2 if _stop > 0.0 else 1.0), 1.0)
	_push()
	_cut(dt)
	player.sword_code = code()
	player.sword_u = u
	player.blade_cursor = false
	if u >= 1.0:
		_start("", 0, SwordMoves.RETURN_LEN)
	return true


## THE KILL ZONE (the Developer 2026-11-19: "an insta kill on anything, maybe including fort class"; "Yes, 8 m kill zone"): at the
## stab, anything with a part inside PLUNGE_KILL_R round the blade, up to PLUNGE_KILL_TOP m over the ground, dies: every BETA kind
## (KILL_DMG, a sword kill), a Fort-class by a leg or its hide (FortClass.plunge_kill_all), a Heavy Laser-class (its body).
const PLUNGE_KILL_R := 8.0
const PLUNGE_KILL_TOP := 25.0


func _plunge_kill(at: Vector3) -> void:
	var n := 0
	var sw = Game.swarm
	if sw != null:
		for c in _about(at, PLUNGE_KILL_R + 20.0):
			if not bool(Swarm.balive(c)):
				continue
			var kind := String(Swarm.bkind(c))
			var kd: Dictionary = Swarm.KINDS.get(kind, {})
			var p: Vector3 = Swarm.bpos(c)
			if Vector2(p.x - at.x, p.z - at.z).length() - float(kd.get("r", 3.0)) > PLUNGE_KILL_R or p.y > at.y + PLUNGE_KILL_TOP:
				continue
			sw.hit_cause = Swarm.CAUSE_AP
			sw.blade_hit(c, KILL_DMG, Vector3.UP, player.slot, p, blade_bits(model))
			n += 1
	var fort := not FortClass.all.is_empty() and FortClass.plunge_kill_all(at, PLUNGE_KILL_R, PLUNGE_KILL_TOP, log_on)
	var hl := not HeavyLaser.all.is_empty() and HeavyLaser.plunge_kill_all(at, PLUNGE_KILL_R, PLUNGE_KILL_TOP)
	kills += n
	if log_on:
		LogBatch.out("SWORD PLUNGE kill zone: %d BETA%s%s" % [n, ", a Fort-class" if fort else "", ", a Heavy Laser-class" if hl else ""])


func _alive_near(at: Vector3, r: float) -> int:
	var n := 0
	if Game.swarm != null:
		for c in _about(at, r):
			n += 1 if bool(Swarm.balive(c)) else 0
	return n


func _kills(a: String) -> bool:
	return (a in KILL_ACTS and not (a == "levi" and _levi_ground)) or (a == "arc" and _noe_arc())


var _noe_cut_n := -1  # (the PilotMech.pivot_count whose cut has started)


## The pivot under way (or just done) is NOE's with the sword's button: PilotMech.noe_cut.
func _noe_arc() -> bool:
	return player.noe and player.noe_cut and player.pivot_turn < 4.0


## THE DRILL (the Developer 2026-11-08: "a variant where it continues but adds a 90 degree roll (so the body would be
## parallel with ground) then another rotation"): Q+E again during the twin-blade spin and, as its turns end, the
## machine tips flat out along its flight, head first, and spins on round its own long axis, both blades still out:
## a corkscrew of blades round the flight path (SwordMoves.drill_rot turns the model; the hull flies on as ever),
## then back upright into the brace. Cuts as the spin (each BETA once more).
const DRILL_LEN := 1.2
## THE BUZZSAW (the Developer 2026-11-08: "also do your buzzsaw"): Q+D or A+E during the twin-blade spin instead and,
## as its turns end, the machine rolls onto its side and cartwheels forward twice, the blades a vertical wheel along
## the flight path (SwordMoves.saw_xf), then rolls back upright into the brace. Cuts as the spin.
const SAW_LEN := 1.2
var drills := 0
var spins_noe := 0
var blenders := 0
var _btn_lead := 0  # dual sword press paired with _btn_gt (+1 left, -1 right)
var _btn_gt := -100.0  # (game time of the last sword button press: THE FLURRY's pairing)


## THE BLENDER WANTS THE SWORD'S BUTTON (the Developer 2026-12-09: "is the move Q+d being done WITH lmb? ... lmb or rmb depending
## which has a sword"): the pivot chord is the blender only with the sword's own button held or pressed within BLEND_PAIR before it
## (the one-handed sword's hand's; two-handed LMB; dual either); pressed just after (BLEND_LATE into the plain pivot) it turns the
## pivot into the blender. Without it Q+D / A+E is the plain pivot. (Tests: "swordbtn" in the autopilot's keys holds it.)
const BLEND_PAIR := 0.25  # s
const BLEND_LATE := 0.12  # s


func blend_btn() -> bool:
	if player.servo.locked():  # (SERVO OVERLOAD: the chord makes its plain move, no blade in it: ServoStrain)
		return false
	if bool(player.auto.get("swordbtn", false)):
		return true
	if not player.input_enabled or chord_held() or pintles_out():
		return false
	var one := model.sword_one_hand and not model.sword2_held
	var button := ("fire_l" if model.sword_hand == 0 else "fire_r") if one else "fire_l"
	var held := Input.is_action_pressed(button) or Input.is_action_just_pressed(button)
	if model.sword2_held:
		held = held or Input.is_action_pressed("fire_r") or Input.is_action_just_pressed("fire_r")
	return held or PilotMech.game_now() - _btn_gt < BLEND_PAIR


## Sample once when the pivot accepts the chord. A tap may already have
## been released, or the sword button may have just converted a plain pivot.
func vault_lead(turn: float) -> int:
	var fallback := 1 if turn > 0.0 else -1
	if not model.sword2_held:
		return fallback
	var left := Input.is_action_pressed("fire_l")
	var right := Input.is_action_pressed("fire_r")
	if left != right:
		return 1 if left else -1
	if left and right:
		# A fresh press wins over an already held button.
		if Input.is_action_just_pressed("fire_l"):
			return 1
		if Input.is_action_just_pressed("fire_r"):
			return -1
	if _btn_lead != 0 and (left or PilotMech.game_now() - _btn_gt < BLEND_PAIR):
		return _btn_lead
	return fallback


## Can a pivot chord now be the blender (PilotMech.start_pivot): a sword drawn and in hand, not putting it away or taking it out.
func blend_ok() -> bool:
	return drawn and act != "draw" and act != "sheathe" and act2 != "draw" and act2 != "sheathe" and act != "plunge" \
		and not player.downed and not player.pinned and not player.haul
var _sweep_cd2 := 0.0  # (dual: the left sword's own, braced out on the left)
var sweeps := 0
const PARRY_WIN := Vector2(0.0, 0.36 / SwordMoves.PARRY_LEN)
## A parry STUNS the attacker for PARRY_STUN s (its next attack held off, the Grappler-class rearing back:
## Swarm.parry_stun; no knock-down) and opens a COUNTER window as long: a cut started in it goes straight
## from the guard and lands heavy even on a tap. Tight on purpose (the Developer 2026-10-16: just enough
## that the other TSF could parry the counter, when TSFs fight).
const PARRY_STUN := 0.7
const PARRY_WIN_DUAL := Vector2(0.0, 0.135 / SwordMoves.PARRY_LEN)
## The Grappler-class: longer (the Developer 2026-10-17: "increase parry stun, too short with grappler"): reeling
## back, held where it is, its next attack held off, and the counter window as long.
const PARRY_STUN_G := 1.8
var counter_t := 0.0  # s left of the counter window (the HUD shows it)
var _countering := false
const GUARD_TAKE := 0.20
const DUAL_GUARD_TAKE := 0.35
const BLOCK_BUFFER := 0.16
var _block_t := 0.0
const CHAIN_RESET := 0.7  # s idle and the next slash starts the chain over
## THE CLICK COMBO (the Developer 2026-11-11: "abandon direction swings with a delay, all swords just have one lmb click now
## ... generic diagonal type swings that combo ... a step into the attacks that advances the tsf forward ... quite fast
## paced"): on the legs, each click of the cut button is the next cut of a fixed chain, at once, no wind-up held and no
## drag: down from the right shoulder, down from the left (one-handed: the backhand), the thrust, then the overhead chop
## as the heavier finisher (COMBO_R). A click during a cut queues the next, which follows from the cut's end; idle
## CHAIN_RESET s and it starts over. Each cut steps the machine in at what's ahead (in COMBO_CONE, the gap to it closed
## by up to COMBO_STEP_MAX m). Dual: both swords every cut, the left mirrored a beat behind (the bonus swing). Gun +
## sword as ever (the sword's button, no parry). The old drag-to-aim wind-up: CLICK_COMBO false (checkpoint tag
## checkpoint-melee-swords-v1-2026-11-11). NOE unchanged.
const CLICK_COMBO := true
const COMBO_N := 4
const COMBO_LEN := 0.55  # s, a cut of the chain (the next can follow from SLASH_CUT.y of it: ~0.33 s a cut)
const COMBO_FIN_LEN := 0.75  # s, the finisher
const COMBO_DMG := [4.0, 4.0, 4.0, 9.0]  # (Tank / Soldier-class one, a Grappler-class one as ever (vs); the finisher: anything but a Destroyer-class)
const COMBO_LAG := 0.12  # (of its length: dual, the left sword's cut behind the right's)
const COMBO_CONE := 40.0  # degrees either side of the nose it looks for what to step in at
const COMBO_STEP_MAX := 16.0  # m of gap a cut's step closes at most (about a body length)
const COMBO_STEP_K := 2.2  # m/s of step per m of gap
const COMBO_STEP_MIN := 4.0  # m/s: the step in with nothing to close
const COMBO_STEP_CAP := 34.0  # m/s
var combo_steps := 0  # (tests)
## THE RIPOSTE (the Developer 2026-11-11: "if you attack as an attack comes in, its a riposte so both attacks are
## deflected away, but its a very tight window"): a melee blow landing within RIPOSTE_WIN s of a cut starting down
## (SLASH_CUT.x) is turned aside, the cut with it: no damage, the attacker staggered as by a parry (its counter
## window open: the next click is the finisher at once). Every loadout, gun + sword too.
const RIPOSTE_WIN := Vector2(-0.07, 0.05)
var ripostes := 0
var deflects := 0
## THE DEFLECT (the Developer 2026-12-09: "LMBing with a sword will deflect incoming grappler attacks in its vague direction"): a
## Grappler-class's swipe or slam landing while a cut of yours is under way (from its start to the end of its live span, or held
## chambered) is knocked aside whole if the Grappler-class is within DEFLECT_ARC of where the blade is, or of the nose (the cut's
## thrown that way); a spinning cut (the spins, the drill, the buzzsaw, the blender, the flurry) turns it from anywhere. It staggers
## as a parry's does (its counter window open); the cut carries on.
const DEFLECT_ARC := 80.0  # degrees either side
const DEFLECT_NOSE := 60.0


func _deflect_open() -> bool:
	var spin_cut := false
	var cutting := chambered
	for p in [[act, u, vari], [act2 if model.sword2_held else "", u2, vari2]]:
		match String(p[0]):
			"levi", "drill", "saw", "arc":
				spin_cut = true
			"ground":
				if not SwordGround.is_step(int(p[2])) and float(p[1]) <= SwordGround.live(model, int(p[2])).y:
					cutting = true
			"slash":
				if float(p[1]) <= SwordMoves.SLASH_CUT.y + 0.06:
					cutting = true
	if spin_cut:
		return true
	if not cutting or Game.swarm == null:
		return false
	var best := {}
	var bd := 40.0
	for c in _about(player.pos, 40.0):
		if String(Swarm.bkind(c)) == "grappler" and bool(Swarm.balive(c)):
			var d := Swarm.bpos(c).distance_to(player.pos)
			if d < bd:
				bd = d
				best = c
	if best.is_empty():
		return false
	var to := Swarm.bpos(best) - player.pos
	var at := atan2(-to.x, -to.z)
	var nose := wrapf(at - player.yaw, -PI, PI)
	if absf(nose) <= deg_to_rad(DEFLECT_NOSE):
		return true
	var b := model.sword_blade()
	if b.size() < 3:
		return false
	var bl: Vector3 = b[2] + Game.origin - player.pos
	if Vector2(bl.x, bl.z).length() < 1.0:
		return false
	return absf(wrapf(at - atan2(-bl.x, -bl.z), -PI, PI)) <= deg_to_rad(DEFLECT_ARC)


## The chain's cut `step` for a sword in the right hand (two hands, or one: `one`, in hand `hand`): SwordMoves.drag_keys' r.
static func combo_r(step: int, one: bool, hand: int) -> float:
	var own := (1.0 if hand == 0 else -1.0) if one else -1.0  # (+ the left side: the cut in from the hand's own side first)
	match step % COMBO_N:
		0:
			return own * SIDE_CUT
		1:
			return -own * BACKHAND_R if one else -own * SIDE_CUT
		2:
			return 180.0
	return 0.0
const ARC_LMB := 0.35  # s: LMB pressed this close before the chord (or held through it) makes it a cut
## The simulator's static dummies (WoodTargets.live): a blade sweeping within reach of a standing board cuts it, once a
## swing (a held brace: again after BRACE_REHIT). `swing`: this is a swing, not a held guard or brace.
func _cut_boards(b: PackedVector3Array, prev: PackedVector3Array, dmg: float, seen: Dictionary, swing: bool) -> void:
	for t in WoodTargets.live.targets:
		if not bool(t["alive"]):
			continue
		var id := int((t["node"] as Node3D).get_instance_id())
		if seen.has(id) and (swing or _t - float(seen[id]) < BRACE_REHIT):
			continue
		var ctr := WoodTargets.aim_point(t)
		var near := _closest(ctr, b, prev)
		if ctr.distance_to(near) > maxf(float(t["w"]), float(t["h"])) * 0.5 + 4.0:
			continue
		seen[id] = _t
		var way: Vector3 = b[2] - prev[2]
		way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
		WoodTargets.live.hit(t, dmg, near, way)
		hits += 1
		kills += 1 if not bool(t["alive"]) else 0
		_sfx("sword_cut", 0.0)
		player.jolt.emit(0.35)
		_stop = 0.07
		model.sword_kick = maxf(model.sword_kick, 0.12)


## The blows a blade can meet (Swarm.player_hit kinds): a Soldier's bite, a Grappler's swipe or slam,
## a ram. (A Destroyer's trample, a blast or a laser: no.)
## m (at sword_scale 1): how far out the blade reaches (the hull's position to what it can cut, along the
## ground), the HUD's BLADE: IN REACH, its reach readout and the ground ring (reach()).
const REACH := 12.2  # (11.0 before the blade went 15% longer, the Developer 2026-10-27: its tip 10.5% further from the hand)
const MELEE := ["warrior", "grappler", "grappler_slam", "ram", "ram_tank", "tsf_sword"]
var duel  # DuelPuppet: a sparring TSF's blade (its cuts come through defend; a parry stuns it)

var main: Node
var player: PilotMech
var model: MechModel
var drawn := false
var act := ""
var vari := 0
var u := 1.0
var seq := 0
var _len := SwordMoves.RETURN_LEN
var _queued := false
var _pending := ""  # what follows the move under way: "draw" (after the holster), "rifles" (after the sheathe)
var _tap := false  # (LMB down and up within one tick: the ready and its release at once)
var grab: HandGrab
var stomp: Stomp  # (footfalls squash the small BETA: Stomp)
var knife: CqbKnife  # (no sword fitted: 5 draws the Type-65 instead)
## NOE: the braced blade (SwordMoves.BRACE_LEFT / BRACE_UP bits): the side it's on, raised while its
## button is held. It starts on the side of the pylon it came from (BRACE_HOME: the right).
const BRACE_HOME := 0
var brace := BRACE_HOME
var _brace_btn := 0  # (1 LMB / 2 RMB: the button holding it raised)
var _noe_was := false
## Things the blade cuts besides the BETA (the Developer 2026-10-15): trees, poles and buildings
## (Props.damage: PROP_DMG a cut, by the brace's speed too), the ground detail's walls, stones, cars and
## the farms' stacks (smashed: GroundDetail / FarmItems.smash_at) and anything in the "sword_target"
## group (a training dummy: sword_test / sword_hit).
const PROP_DMG := 14.0  # (a house 24-32 hp: two cuts; a shed or a tree one; a hall or flats four)
var _prop_hits := {}  # prop id -> the time it was cut (this swing)
var _pending_mask := 3  # (the rifles to draw after the sheathe: 1 left, 2 right)
const HOLSTER_GATHER := 0.15  # s: H + both buttons inside this count as both
var _hk_mask := 0
var _hk_t := 0.0
var _hk_held := false
var _hk_used := false
var _stop := 0.0  # s of hit-stop left
var _next := 0  # the next slash in the chain
var _idle_t := 9.0
var _lmb_t := 9.0  # s since LMB went down
var _hits := {}  # creature id -> the time it was cut (this swing; the brace: BRACE_REHIT)
var _prev := PackedVector3Array()  # the blade last tick (absolute world)
var _t := 0.0
var _press_ms := 0  # (msec: LMB went down, less DRAG_PRE_MS: the drag counts from here)
var _held_t := 0.0  # s LMB held this ready
var _quiet_t := 0.0  # s with no button down (the scrape waits on it)
var _scrape_k := -1  # the clinger being scraped (its index on the hull)
var scrapes := 0
var _lose_arm := ""
var _lose_arm_t := 0.0
var _test_drag := Vector2.INF  # --sword-drag=x,y: every cut dragged so (tests: no mouse)
## --sword-drag-seq=x,y@s;x,y@s...: the drag (px, y up) each cut reads that long after its press (the mouse
## going on after the cut's chosen: tests of the lock, the headless runs have no mouse)
var _test_seq: Array = []
var _presses := 0  # (the cuts pressed so far: --sword-drag-seq's #n)
## TESTS (tools/qa_sweep.py's cqb_* jobs; each prints SWORD TEST <name> PASS / FAIL and why):
##   --sword-test=draw      sword_dual, the realkeys of the job: 5 / 5 + LMB / 5 + RMB / 5 + both, the pylons'
##                          swords out and away per hand (checked at fixed times)
##   --sword-test=lock      every cut's way chosen and kept: with --sword-drag-seq an up-drag and then the view
##                          turned: the cut stays the overhead (and goes down the middle: the overhead check)
##   --sword-test=overhead  the overhead's tip half way through the cut within OVERHEAD_TOL of the centre line
##   --sword-test=backhand  one-handed in the left, dragged right: the tip from the right side to the left
##   --sword-test=hdlunge   the four boosted attacks by the double tap (W W / S S / A A / D D + LMB), then by the HARD
##                          DASH (Alt + W / S / A / D + LMB): the same attack for each way both times (the job's realkeys)
static var TEST := ""
const OVERHEAD_TOL := 1.5  # m
var _test_ok := true
var _test_n := 0
var _test_t := 0.0
## (draw: [time, left out, right out] the pylons' swords should be at, the job's realkeys timed for it)
const DRAW_CHECKS := [[2.5, false, true], [5.0, true, true], [8.5, true, false], [11.5, false, false], [13.8, true, false],
	[16.3, true, true], [19.3, false, true], [22.5, false, false], [25.5, true, true], [28.5, false, false]]
const LOG_ARG := "--swordlog"
static var LOG := LOG_ARG in OS.get_cmdline_user_args()
var log_on := LOG
var hits := 0
var kills := 0
var parries := 0


func _init(m: Node) -> void:
	main = m
	player = m.player
	model = m.player_model
	grab = HandGrab.new(self)
	# (the melee sounds loaded now, not off the disk at the first cut / punch / stab mid-fight: the
	# Developer 2026-10-16, the FPS dipped in melee)
	var sx = m.get("sfx")
	if sx != null and sx.has_method("_takes"):
		for n in ["sword_swing", "sword_spin", "arm_servo", "sword_cut", "sword_clang", "sword_draw", "sword_schwing", "latch", "pintle_servo", "rs_servo", "rs_clamp", "punch_swing", "punch_hit", "grab_clamp",
				"grab_squirm", "grab_crush", "stomp_crush", "knife_draw", "knife_stab", "knife_swing"]:
			sx._takes(n)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lose-arm="):
			_lose_arm = a.get_slice("=", 1).get_slice("@", 0)
			_lose_arm_t = float(a.get_slice("@", 1))
		if a.begins_with("--block-style="):
			SwordMoves.set_block_style(int(a.get_slice("=", 1)))
		if a.begins_with("--sword-drag="):
			var xy := a.get_slice("=", 1).split(",")
			if xy.size() == 2:
				_test_drag = Vector2(float(xy[0]), float(xy[1]))
		if a.begins_with("--sword-drag-seq="):
			for seg in a.get_slice("=", 1).split(";"):
				var xy2 := seg.get_slice("@", 0).split(",")
				var tn := seg.get_slice("@", 1)  # (t, or t#n: only the n-th press's cut)
				_test_seq.append([float(tn.get_slice("#", 0)), Vector2(float(xy2[0]), float(xy2[1])), int(tn.get_slice("#", 1)) if tn.contains("#") else 0])
	stomp = Stomp.new(self)
	knife = CqbKnife.new(self)
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--mocap="):
			for seg in a2.get_slice("=", 1).split(";"):
				_mc_due.append([seg.get_slice("@", 0), float(seg.get_slice("@", 1))])
		if a2.begins_with("--sword-test="):
			TEST = a2.get_slice("=", 1)
		if a2.begins_with("--gs="):  # (tests: the ground style's moves at those seconds, SwordCqb._ground_watch)
			for seg in a2.get_slice("=", 1).split(";"):
				_gs_due.append([seg.get_slice("@", 0), float(seg.get_slice("@", 1))])


var vr: VrSwords  # (in the headset: the player's own hands swing it, scripts/vr_swords.gd; null on a monitor)
## Unarmed (the CQB scenes): no rifles at all, the hands bare; the sword deploys into them.
var unarmed := false


func set_unarmed(on: bool) -> void:
	unarmed = on
	model.set_unarmed(on)
	if on:
		model.holster_arm = [false, false]
		model._holster = [-1.0, -1.0]


## The right hand empty: what the sword needs to come out (the Developer 2026-10-15: holster, then draw;
## 2026-10-16: the left may keep its rifle, the sword one-handed then).
func hands_free() -> bool:
	return hand_empty(sword_side())


## The hand the sword goes into: the right, or the left when the Type-92 is on the right (the Developer
## 2026-10-19: the shield the right's by default, the weapon the left's).
## ANY FREE HAND (the Developer 2026-11-18: "using 5 to draw sword from a pintle should work for any freehand, not be hand
## specific e.g. left pintle left hand only"): one sword, the pylon's side's hand holding its rifle and the other empty, the
## empty one reaches across for it (model.sword_draw_hand). Both full: the pylon's side's (the HAND FULL note names it).
func sword_side() -> int:
	if model.shield_fitted:
		return 0 if model.shield_side == 1 else 1
	if dual_fitted():
		return 1
	var home := MechV3.sword_home(model)  # (the only sword on the left pylon: into the left hand, the Developer 2026-11-16)
	if not hand_empty(home) and hand_empty(1 - home) and _arm_ok(1 - home):
		return 1 - home
	return home


func _arm_ok(i: int) -> bool:
	return player == null or player.part_ratio("r_arm" if i == 1 else "l_arm") > 0.0


## Hand i empty (bare, or its rifle on the hip, not mid-move).
func hand_empty(i: int) -> bool:
	if model._carry[i]:
		return false
	if i == model.shield_side and model.shield_fitted:
		return false  # (the Type-92's hand: the sword comes out one-handed in the other, ShieldBlock)
	if i == model.shield_side and model.shield_gone:
		return true  # (the shield melted or torn off: the hand bare, no rifle came back to it)
	return unarmed or (model.holster_arm[i] and model._holster[i] < 0.0)


## The sword in the right hand alone (MMB, or drawn with a rifle in the left).
func one_hand() -> bool:
	return drawn and model.sword_one_hand


## HAND-CARRIED Type-79s (the livery's "hand_sword", the Developer 2026-10-20): the hands that carry one from the
## launch (MechModel.hand_sword: 1 the left, 2 the right, 3 both), 0 none (or lost with both arms). They're in the
## hand from the start, already drawn (fit_hand), and like the Type-92 they have nowhere to go: no pylon to stow
## them on (5 says so and does nothing to them), H + that hand's button is refused (no rifle to swap in), they
## go only by being dropped (H + that button held: drop_hand). The other hand can carry a rifle or a Type-92. Holstering the rifle
## frees it for the two-handed grip. Out of the machine and back in, they're back in the hands. The pylons' own swords
## (if any) stay on their pylons: spares.
func hand_mask() -> int:
	return 0 if sword_lost or model == null else model.hand_sword


const HAND_NOTE := "TYPE-79 IN HAND: NO PYLON TO STOW IT ON"


## The hand-carried sword(s) in hand at rest, drawn (the launch; again after a forced stow once back in the machine).
func fit_hand() -> void:
	_manual_single = false
	if knife != null and knife.hand >= 0:
		knife.drop()  # (the Type-65 back in its sheath first: with a carried sword in a hand 5 can't put it away, and its hand couldn't let the sword go. A player on 0.7.13, NDIV-8Q)
	MechV3.hold_hand_swords(model)
	drawn = true
	_pending = ""
	_promote = false
	_start("", 0, SwordMoves.RETURN_LEN)
	u = 1.0
	_push()
	if model.sword2_held:
		act2 = ""
		u2 = 1.0
		_push2()
	_set_weapons(true)
	if log_on:
		LogBatch.out("SWORD hand-carried Type-79 fitted at %.2f: %s, %s (one-handed %s)" % [_t, ["", "left", "right", "both"][hand_mask()],
			"two-handed grip" if model.hand_sword_two else "grip as fitted", model.sword_one_hand])


## The sword can come out: a V3 / k89 machine, in it, standing (not downed, pinned or in a pod).
func can_draw() -> bool:
	return not sword_lost and model != null and MechModel.is_v3(model.style) and player.alive and player.phase == "mech" and not player.downed and not player.pinned and not player.haul  # (haul: THE SUPPORT CARRY, the arms are round someone)


## 5 (+ LMB / RMB): the swords off their pylons and back, PER HAND, as H + click is for the rifles (the
## Developer 2026-10-19: "if 2 pintles have swords then 5 should unholster a default handed one (e.g. right
## hand), but 5+L or 5+R should unholster relevant swords, like with guns"). A sword on each pylon:
##   5 alone            nothing out: the right pylon's sword, two-handed; anything out: all of it away
##   5 + LMB            the LEFT pylon's sword: out (two-handed if it's the only one; with the right one out,
##                      into the left hand: dual) or, out, back on its pylon (the other stays in hand)
##   5 + RMB            the RIGHT pylon's sword, the same way
##   5 + both           both: out into a hand each (dual), or both away
## (the buttons may be held before 5 or clicked while it's held: _five_keys gathers them.) One sword fitted,
## the knife, or the Type-92 in a hand: 5 + a click is 5's ordinary toggle.
func toggle(l_held := false, r_held := false) -> void:
	if hand_mask() != 0:  # (a hand-carried sword: no pylon to put it on, the Type-92's way; the pylons' spares stay put)
		_say(HAND_NOTE + "   [MMB] grip" if model.hand_sword != 3 and not model.shield_fitted else HAND_NOTE)
		if log_on:
			LogBatch.out("SWORD 5 at %.2f: hand-carried, nothing to stow" % _t)
		return
	if dual_fitted() and not knife.fitted() and not model.shield_fitted:
		_dual_toggle((1 if l_held else 0) | (2 if r_held else 0))
		return
	if (l_held or r_held) and not dual_fitted() and not knife.fitted():
		_say("ONE TYPE-79 FITTED   [5] DRAW")
	if knife.fitted():  # (no Type-79 on the pylon: 5 is the Type-65 knife's, the Developer 2026-10-16)
		knife.toggle()
		return
	if drawn:
		if act != "sheathe":
			stow()
			_five_gun_back()
	elif _pending == "draw":
		_pending = ""
		_five_undo()
	elif can_draw():
		if _five_holster(_holster_first(0)):
			return
		if not hands_free():
			_say("%s HAND FULL   [H + %s] HOLSTER, THEN [5]" % (["LEFT", "LMB"] if sword_side() == 0 else ["RIGHT", "RMB"]))
			if log_on:
				LogBatch.out("SWORD draw refused: hands full at %.2f" % _t)
			return
		draw()


## Is pylon i's sword (0 the left, 1 the right) out of its pylon (in a hand, or on its way)?
func pylon_out(i: int) -> bool:
	if hand_mask() != 0:
		return false  # (hand-carried: the pylons never gave it up)
	if i == 0:
		return (drawn and model.sword_from == 0 and act != "sheathe") or (model.sword2_held and act2 != "sheathe")
	return drawn and model.sword_from == 1 and act != "sheathe"


## A sword on each pylon: 5 with mask (1 the left pylon's, 2 the right's, 3 both, 0 the default). See toggle.
var draws_l := 0  # (tests: per-hand draws and stows, --swordlog prints them too)
var draws_r := 0
var _promote := false  # (the right sword going back with the left one staying: the left becomes the sword in hand)


func _dual_toggle(mask: int) -> void:
	var l_out := pylon_out(0)
	var r_out := pylon_out(1)
	if act == "draw" or act2 == "draw":
		return  # (one coming out: let it)
	if _pending == "draw":  # (5 again while the gun's going to the hip for it: no draw, the gun back)
		_pending = ""
		_five_undo()
		return
	if mask == 0:
		if l_out or r_out:
			_stow_all()
			_five_gun_back()
			return
		if _five_holster(_holster_first(0)):
			return
		mask = 2  # (nothing out: the default, the right pylon's)
		if not hands_free() and (hand_empty(0) or unarmed) and _arm_ok(0):
			mask = 1  # (the right hand full, the left free: the left pylon's into it, the Developer 2026-11-18 "any freehand")
	if mask == 3:
		if l_out and r_out:
			_stow_all()
			return
		if l_out:
			mask = 2
		elif r_out:
			mask = 1
	var want_l := mask & 1 != 0
	var want_r := mask & 2 != 0
	# (each named hand: out if it's in, in if it's out)
	if want_l and l_out and not want_r:
		_stow_one(0)
		return
	if want_r and r_out and not want_l:
		_stow_one(1)
		return
	if not can_draw() or (drawn and act == "sheathe") or (model.sword2_held and act2 == "sheathe"):
		return  # (one still going back on its pylon: let it get there first)
	if want_r and not hands_free():
		_say("RIGHT HAND FULL   [H + RMB] HOLSTER, THEN [5] + RMB")
		return
	if want_l and not (hand_empty(0) or unarmed):
		_say("LEFT HAND FULL   [H + LMB] HOLSTER, THEN [5] + LMB")
		return
	_gesture(mask)
	if want_l and want_r:  # (both, nothing out: the right first, the left joining it)
		model.sword_from = 1
		draw()
		_draw2()
		draws_l += 1
		draws_r += 1
	elif r_out or l_out:  # (the other one already out: this one joins it, a sword in each hand)
		if act == "sheathe":
			return
		_add_second()
		if want_l:
			draws_l += 1
		else:
			draws_r += 1
	else:  # (just this one: two-handed)
		model.sword_from = 0 if want_l else 1
		draw()
		if want_l:
			draws_l += 1
		else:
			draws_r += 1
	if log_on:
		LogBatch.out("SWORD 5+%s at %.2f: left %s right %s (draws L %d R %d)" % [["", "LMB", "RMB", "both"][mask], _t, pylon_out(0), pylon_out(1), draws_l, draws_r])


## Everything back on its pylons.
func _stow_all() -> void:
	_gesture((1 if pylon_out(0) else 0) | (2 if pylon_out(1) else 0))
	_promote = false
	if act != "sheathe" and drawn:
		stow()
	if model.sword2_held and act2 != "sheathe":
		_start2("sheathe", 0, SwordMoves.SHEATHE_LEN)


## Pylon i's sword back on it, the other staying in hand.
func _stow_one(i: int) -> void:
	_gesture(1 << i)
	if model.sword2_held:
		if i == 0:  # (the left: the second sword's)
			if act2 != "sheathe":
				_start2("sheathe", 0, SwordMoves.SHEATHE_LEN)
		else:  # (the right: the first; the left one becomes the sword in hand when it's away: _sheathed)
			_promote = true
			if act != "sheathe":
				stow()
	elif drawn and act != "sheathe":
		stow()
	if log_on:
		LogBatch.out("SWORD 5+%s at %.2f: the %s sword back on its pylon" % ["LMB" if i == 0 else "RMB", _t, "left" if i == 0 else "right"])


## The right sword's away with the left still in hand: the left one becomes THE sword (two-handed if the right
## hand's free).
func _promote_second() -> void:
	_promote = false
	MechV3.hold_sword2(model, false)
	act2 = ""
	u2 = 1.0
	_push2()
	_prev2 = PackedVector3Array()
	model.sword_from = 0
	drawn = true
	MechV3.hold_sword(model, true, true)
	model.sword_one_hand = not (hand_empty(1) or unarmed) or player.part_ratio("r_arm") <= 0.0
	model._hands_state()
	_set_weapons(true)
	_start("", 0, SwordMoves.RETURN_LEN)
	_say(_grip_help())


## The pilot's hand on the cockpit's release for the pylons that move (the Developer: a cockpit gesture for
## every new action): the right hand on the right pylon's BLADE lever (5), the left hand on the left pylon's (5 L).
func _gesture(mask: int) -> void:
	var ck = main.get("cockpit")
	if ck == null:
		return
	if mask & 2 or mask == 0:
		ck.gesture("blade")
	if mask & 1:
		ck.gesture("blade_l")


## 5 held: the clicks it takes (gathered as H's are: either order, HOLSTER_GATHER for the second button), then
## toggle; let go with no click (or held FIVE_WAIT with none), 5 alone.
const FIVE_WAIT := 0.35
var _fk_held := false
var _fk_mask := 0
var _fk_t := 0.0
var _fk_down := 0.0
var _fk_used := false


func five_held() -> bool:
	return _fk_held


## THE PINTLES OVER MELEE (Weapons.pintles_over_melee, the Developer 2026-10-28 / 29): pintles out with both hands on
## melee, the triggers are the pintles' and the blade and the fists take no clicks till T folds them away. (One hand on
## a gun: both pintles fire with it, Weapons.pintle_hand, and the blade keeps its own button.)
func pintles_out() -> bool:
	return Game.weapons != null and (Game.weapons as Weapons).pintles_over_melee()

## H or 5 held: a click then is the holster's / the pylons', not a cut, a shot, a punch or the shield's block.
func chord_held() -> bool:
	return _fk_held or Input.is_action_pressed("holster")


func _five_keys(dt: float) -> void:
	var f := player.input_enabled and player.phase == "mech" and Input.is_action_pressed("sword") and not RadioWheel.eat_five  # (5 picked on the RADIO WHEEL)
	if f and not _fk_held:
		_fk_held = true
		_fk_used = false
		_fk_t = 0.0
		_fk_down = 0.0
		_fk_mask = (1 if Input.is_action_pressed("fire_l") else 0) | (2 if Input.is_action_pressed("fire_r") else 0)
	if f:
		_fk_down += dt
		if Input.is_action_just_pressed("fire_l"):
			_fk_mask |= 1
		if Input.is_action_just_pressed("fire_r"):
			_fk_mask |= 2
	if _fk_held and not _fk_used:
		if _fk_mask != 0:
			_fk_t += dt
			if _fk_t >= HOLSTER_GATHER or not f:
				_fk_used = true
				_five(_fk_mask)
		elif not f or _fk_down >= FIVE_WAIT:
			_fk_used = true
			_five(0)
	if not f:
		_fk_held = false
		_fk_mask = 0


func _five(mask: int) -> void:
	if hand_mask() != 0:
		toggle(mask & 1 != 0, mask & 2 != 0)  # (says so; no lever pulled: nothing on a pylon moves)
		return
	if not can_draw() and not drawn and knife.hand < 0:
		_say("CQB BLADES UNAVAILABLE")
	if not (dual_fitted() and not knife.fitted() and not model.shield_fitted) and _holster_first(mask) < 0:  # (the gun to the hip first: the lever once it's away)
		_gesture(0)
	toggle(mask & 1 != 0, mask & 2 != 0)


## 5 WITH A GUN IN THE SWORD'S HAND (list item 71, the Developer 2026-12-21): that hand's gun goes to the hip (the holster's own move) and the
## blade comes off its pylon into the hand after it, in one press; 5 again, the blade back on its pylon and that gun back in the hand. The other
## hand keeps its gun (the sword one-handed). Both hands empty: 5 as ever. The other players see the holster and the draw as ever (sword_code).
var _five_back := 0  # (the hand(s) whose gun 5 put on the hip for the draw: 1 left, 2 right; it comes back with the sheathe)


## The hand whose gun 5 holsters before the draw (mask: 5's clicks; -1: none, 5 as ever). Two swords fitted: a tap of 5 alone, the right pylon's
## into the right hand when the left one has no free hand for it either.
func _holster_first(mask: int) -> int:
	if drawn or _pending != "" or hand_mask() != 0 or knife.fitted() or unarmed or not can_draw():
		return -1
	var i := sword_side()
	if dual_fitted() and not model.shield_fitted:
		if mask != 0 or model.sword2_held or act2 == "sheathe" or hands_free() or (hand_empty(0) and _arm_ok(0)):
			return -1
		i = 1
	elif hands_free():
		return -1
	if hand_empty(i) or not _arm_ok(i) or model._carry[i] or model.gun_dropped[i] or model.holster_to[i] >= 0 or model.holster_arm[i]:
		return -1  # (a pod in it, no gun, a rack under way, or already on its way to the hip: 5 says the hand's full, as before)
	if model.shield_fitted and i == model.shield_side:
		return -1
	return i


## Hand i's gun to the hip, the draw to follow it (update: _pending "draw" once the holster's done). False: i < 0, nothing done.
func _five_holster(i: int) -> bool:
	if i < 0:
		return false
	if dual_fitted() and not model.shield_fitted:
		model.sword_from = 1  # (the right pylon's: _dual_toggle's default)
		draws_r += 1
	model.holster_hand(i, true)
	_five_back = 1 << i
	_pending = "draw"
	_say("%s RIFLE HOLSTERED" % ["LEFT", "RIGHT"][i])
	if main.get("cockpit") != null:
		main.cockpit.gesture("holster")
	if log_on:
		LogBatch.out("SWORD 5: the %s rifle to the hip to draw at %.2f" % [["left", "right"][i], _t])
	return true


## 5 again before the draw: the gun 5 put away back in the hand.
func _five_undo() -> void:
	for i in 2:
		if _five_back & (1 << i):
			model.holster_hand(i, false)
	_five_back = 0


## 5 sheathing: the gun 5 put away comes back into its hand once every sword is away (_sheathed / update: _rifles_back).
func _five_gun_back() -> void:
	if _five_back != 0 and act == "sheathe":
		_pending = "rifles"
		_pending_mask = _five_back


## H + LMB / RMB / both: those hands' rifles to their hip holsters, or back in hand (mask: 1 left, 2
## right, 3 both). Any of them out: they're put away; all away: drawn. The sword out: it's sheathed
## first, then those rifles drawn.
func toggle_rifles(mask: int) -> void:
	if not can_draw() or mask == 0:
		return
	if _pending == "draw":
		_five_back = 0  # (5's draw called off by the hands' own choice: no gun to bring back for it)
	if unarmed:
		_say("UNARMED   [5] SWORD   TAP PUNCH   HOLD GRAB")
		return
	if knife.hand >= 0 and mask & (1 << knife.hand):
		_say("KNIFE IN HAND   [5] SHEATHE IT FIRST")
		return
	if model.shield_fitted and mask & (1 << model.shield_side):  # (the Type-92's hand: no rifle there)
		mask &= ~(1 << model.shield_side)
		if mask == 0:
			_say("SHIELD HAND - NOTHING TO HOLSTER")
			return
	if not drawn and hand_mask() == 0:
		mask = _pylon_holster(mask)  # (THE PYLON HOLSTER: a rifle onto an empty pylon, or a pylon's gun into an empty hand)
		if mask == 0:
			return
	if hand_mask() != 0:
		if mask & hand_mask():  # (the hand-carried sword's hand: no rifle there, and it can't be put away)
			mask &= ~hand_mask()
			if mask == 0:
				_say("SWORD IN HAND - NOTHING TO HOLSTER")
				return
		if drawn:  # (the other hand's rifle, the sword staying in its own: the grip one-handed to take it)
			var fi := 0 if mask & 1 else 1
			var hol: bool = not model.holster_arm[fi]
			_manual_single = false
			if not hol and not model.sword_one_hand:
				_set_grip(true)
			model.holster_hand(fi, hol)
			_say("%s RIFLE %s" % [["LEFT", "RIGHT"][fi], "HOLSTERED" if hol else "DRAWN"])
			if main.get("cockpit") != null:
				main.cockpit.gesture("holster")
			if log_on:
				LogBatch.out("SWORD hand-carried: the %s rifle %s at %.2f" % [["left", "right"][fi], "holstered" if hol else "drawn", _t])
			return
	# (the sword drawn across into the left, the Developer 2026-11-18: the right rifle is the one the hand keeps)
	var oh := 1 - _single_side()
	if drawn and not model.sword2_held and mask == 1 << oh:
		_manual_single = false
		if not model.sword_one_hand:
			_set_grip(true)
		var out_l: bool = not model.holster_arm[oh]
		model.holster_hand(oh, out_l)
		_say("%s RIFLE %s" % [["LEFT", "RIGHT"][oh], "HOLSTERED" if out_l else "DRAWN"])
		return
	if drawn or model.sword2_held:
		if drawn and act != "sheathe":
			stow()
		# (a sword in each hand: the left one goes back too, and the rifles come once both are away (_rifles_back). Only the right
		# went: the left stayed in its hand, nothing working it, the rifles drawn round it, and 5 then drew it again over itself.
		# A player on 0.7.8, H + clicks and 5 + clicks back and forth: "the hands tend to get stuck")
		_promote = false
		if model.sword2_held and act2 != "sheathe":
			_start2("sheathe", 0, SwordMoves.SHEATHE_LEN)
		_pending = "rifles"
		_pending_mask = mask
		return
	_pending = ""
	var out := false
	for i in 2:
		if mask & (1 << i) and not model.holster_arm[i]:
			out = true
	for i in 2:
		if mask & (1 << i):
			model.holster_hand(i, out)
	var which: String = ["", "LEFT RIFLE", "RIGHT RIFLE", "RIFLES"][mask]
	_say("%s %s   [H + LMB / RMB] the hands   [5] TYPE-79" % [which, "HOLSTERED" if out else "DRAWN"])
	if main.get("cockpit") != null:
		main.cockpit.gesture("holster")
	if log_on:
		LogBatch.out("SWORD %s %s at %.2f" % [which.to_lower(), "holstered" if out else "drawn", _t])


## THE PYLON HOLSTER (Weapons.rack / take, the Developer 2026-11-16): each hand in mask with its rifle in it and an EMPTY pylon free puts
## it up there; each EMPTY hand with a Type 87 on a pylon takes it down; an empty hand with nothing to take says so. The cockpit's hand on
## that pylon's lever (the BLADE levers: the right pylon's right hand, the left's left). Returns the hands left for the hip holster.
func _pylon_holster(mask: int) -> int:
	var w = Game.weapons
	if w == null or model == null:
		return mask
	for i in 2:
		if mask & (1 << i) == 0:
			continue
		var j := -1
		var up := false
		if not model.holster_arm[i] and not model.gun_dropped[i] and model._holster[i] < 0.0:
			j = w.rack_pylon_for(i)
			up = true
		elif model.gun_dropped[i] and model.holster_to[i] < 0:
			j = w.take_pylon_for(i)
			if j < 0:
				_say("%s HAND EMPTY - NO RIFLE ON PYLONS" % ["LEFT", "RIGHT"][i])
				mask &= ~(1 << i)
				continue
		if j < 0:
			continue
		if up:
			w.rack(i, j)
		else:
			w.take(j, i)
		mask &= ~(1 << i)
		_say("%s RIFLE %s THE %s PYLON   [H + %s] %s" % [["LEFT", "RIGHT"][i], "ONTO" if up else "TAKEN FROM", ["LEFT", "RIGHT"][j], ["LMB", "RMB"][i],
			"take it back" if up else "put it back"])
		if main.get("cockpit") != null:
			main.cockpit.gesture("blade_l" if j == 0 else "blade")
		if log_on:
			LogBatch.out("SWORD pylon holster: the %s hand %s the %s pylon at %.2f" % [["left", "right"][i], "onto" if up else "from", ["left", "right"][j], _t])
	return mask


## H held, then a click: let go again and that hand's rifle is holstered / drawn (toggle_rifles; both buttons inside HOLSTER_GATHER
## count as both). The button kept down DROP_HOLD s: that hand drops what it holds (drop_hand; the Developer 2026-12-22: "we need
## a drop weapons key functionality"). A tap of H with no click: a hint.
const DROP_HOLD := 0.7
const DROP_WARN := 0.25  # s in: the toast that says so
var _hk_down := [0.0, 0.0]  # s each button's been down with H
var _hk_was := [false, false]  # (each button at the last look, H or not: its press is seen even if this tick missed the event's own)

func _holster_keys(dt: float) -> void:
	var h := player.input_enabled and player.phase == "mech" and Input.is_action_pressed("holster")  # (in the pod it's the sidearm's: PodPistol)
	var was: Array = _hk_was
	_hk_was = [Input.is_action_pressed("fire_l"), Input.is_action_pressed("fire_r")]
	if h:
		_hk_held = true
		var any := false
		for i in 2:
			var a: String = ["fire_l", "fire_r"][i]
			if _hk_was[i] and not was[i]:
				_hk_mask |= 1 << i
				_hk_down[i] = 0.0
			if not Input.is_action_pressed(a):
				continue
			any = true
			if _hk_mask & (1 << i) == 0:
				continue
			var t0: float = _hk_down[i]
			_hk_down[i] = t0 + dt
			if t0 < DROP_WARN and t0 + dt >= DROP_WARN:
				if MechV3.hand_item(model, i) in ["rifle", "sword", "shield"]:
					_say("KEEP HOLDING TO DROP YOUR %s" % item_words(MechV3.hand_item(model, i), i))
				else:
					var git := GearGround.reach(main, i)
					if not git.is_empty():
						_say("KEEP HOLDING TO PICK UP THE %s" % GearGround.WORDS[git["k"]])
			if t0 + dt >= DROP_HOLD:
				_hk_mask &= ~(1 << i)  # (never a holster too)
				_hk_used = true
				if not GearGround.take(main, 1 if i == 0 and model.gun_two_hand else i):  # (an empty hand by a weapon on the ground: it takes it)
					drop_hand(i)
		if _hk_mask != 0 and not any:
			_hk_t += dt
			if _hk_t >= HOLSTER_GATHER:
				_hk_tap()
		elif any:
			_hk_t = 0.0
	elif _hk_held:
		if _hk_mask != 0 and player.input_enabled:
			_hk_tap()
		elif not _hk_used and player.input_enabled:
			_say("HOLD H:   CLICK A HAND TO HOLSTER   HOLD THE CLICK TO DROP / PICK UP")
		_hk_mask = 0
		_hk_t = 0.0
		_hk_held = false
		_hk_used = false


func _hk_tap() -> void:
	toggle_rifles(_hk_mask)
	_hk_mask = 0
	_hk_t = 0.0
	_hk_used = true


const ITEM_NAME := {"rifle": "RIFLE", "hip": "RIFLE", "sword": "SWORD", "shield": "SHIELD", "pylon_sword": "SWORD", "gun": "GUN"}


## "LEFT RIFLE", "RIGHT SWORD"; the shield has no side to say.
static func item_words(it: String, i: int) -> String:
	return "SHIELD" if it == "shield" else "%s %s" % [["LEFT", "RIGHT"][i], ITEM_NAME[it]]


## Why hand i can't let go of what it has now ("" it can).
func drop_block(i: int) -> String:
	if model == null or not MechModel.is_v3(model.style) or not player.alive or player.phase != "mech" or unarmed:
		return "NOTHING TO DROP"
	if player.downed or player.pinned or grab.phase != "" or model._carry[i] or model.holstering() or act == "draw" or act == "sheathe":
		return "HANDS BUSY"
	if knife.hand == i:
		return "KNIFE IN HAND   [5] SHEATHE IT"
	match MechV3.hand_item(model, i):
		"":
			return "%s HAND EMPTY" % ["LEFT", "RIGHT"][i]
		"pylon_sword":
			return "PYLON SWORD   [5] PUTS IT BACK"
		"hip":
			return "%s RIFLE ON THE HIP   DRAW IT TO DROP IT" % ["LEFT", "RIGHT"][i]
	return ""


## The drop key: hand i (0 left, 1 right) lets go, everyone sees it.
func drop_hand(i: int) -> void:
	if i == 0 and model != null and model.gun_two_hand and MechV3.hand_item(model, 0) == "":
		i = 1  # (one gun in both hands)
	var why := drop_block(i)
	if why != "":
		_say(why)
		return
	var gn := GearGround.note(main, "h%d" % i)
	var it := let_go_hand(i)
	GearGround.laid(main, gn, i)
	Net.send_fx("drop", Vector3(Net.my_slot, i, 0), Vector3.ZERO)
	_say("%s DROPPED" % item_words(it, i))


const HAND_CODES := ["", "rifle", "sword", "shield", "hip"]  # (the fx "hands": MainCore._on_fx)


## The two hands' things changed about (the rack panel: hand to hand), everyone sees it. `want`: MechV3.set_hands.
func place_hands(want: Array) -> void:
	var was := [MechV3.hand_item(model, 0), MechV3.hand_item(model, 1)]
	var swords := hand_mask() != 0
	MechV3.set_hands(model, want)
	if swords or hand_mask() != 0:
		_promote = false
		act2 = ""
		_pending = ""
		_sheathed()
		if hand_mask() != 0:
			fit_hand()
	var w = main.get("weapons")
	if w != null:
		for i in 2:
			if was[i] == "rifle" and want[i] != "rifle" and want[1 - i] == "rifle" and was[1 - i] != "rifle":
				w.move_rifle(i, 1 - i)
	_sfx("sword_draw", -6.0)
	Net.send_fx("hands", Vector3(Net.my_slot, HAND_CODES.find(want[0]), HAND_CODES.find(want[1])), Vector3.ZERO)
	LogBatch.out("HANDS moved about at %.2f: now L %s, R %s" % [_t, MechV3.hand_item(model, 0), MechV3.hand_item(model, 1)])


## Hand i lets go here (drop_hand, or a swap at a supply container: Resupply._gear_apply): the model, the sword's and the shield's state.
func let_go_hand(i: int) -> String:
	var it := MechV3.let_go(model, i)
	if it == "sword":
		_promote = false
		act2 = ""
		_pending = ""
		_sheathed()
		if hand_mask() != 0:
			fit_hand()  # (the other hand's stays drawn)
	elif it == "shield":
		var sh = main.get("shield")
		if sh != null:
			sh.let_go()
	if it != "":
		_sfx("sword_draw", -6.0)
		if main.get("cockpit") != null:
			main.cockpit.gesture("holster")
		LogBatch.out("DROP %s hand: %s at %.2f (hands now L %s, R %s)" % [["left", "right"][i], it, _t, MechV3.hand_item(model, 0), MechV3.hand_item(model, 1)])
	return it


## 5: the Type-79 off its pylon. The hands must be free: the rifles go to the holsters first.
func draw() -> void:
	_manual_single = false
	if hand_mask() != 0:  # (hand-carried: it's in the hand already, or back into it)
		if not drawn and can_draw():
			fit_hand()
		return
	if not hands_free():
		if not model.holstered:
			model.holster(true)
		_pending = "draw"
		if log_on:
			LogBatch.out("SWORD holstering the rifles to draw at %.2f" % _t)
		return
	_pending = ""
	drawn = true
	model.sword_draw_hand = -1
	if model.shield_fitted:
		model.sword_from = sword_side()  # (the shield's other hand: one-handed there)
	elif not dual_fitted():
		model.sword_from = MechV3.sword_home(model)  # (off the pylon it's on: the left's when it's the only one there)
		var hd := sword_side()
		if hd != model.sword_from:  # (its own side's hand full, the other free: that one reaches across for it, the Developer 2026-11-18)
			model.sword_draw_hand = hd
	var held := model.sword_from if model.sword_draw_hand < 0 else model.sword_draw_hand
	var other := 1 - held  # (the hand not taking it)
	model.sword_one_hand = vr != null or model.shield_fitted or not hand_empty(other) or not _arm_ok(other)  # (a rifle in the other hand: one-handed, the sword and the gun)
	MechV3.hold_sword(model, true, true)
	_start("draw", 0, SwordMoves.DRAW_LEN)
	_next = 0
	_set_weapons(true)
	_say(_grip_help())
	if main.has_method("battle_cry"):
		main.battle_cry()
	if log_on:
		LogBatch.out("SWORD draw at %.2f" % _t)


## Back onto its pylon (SwordMoves "sheathe"): the hands are free after (H + a click takes a rifle).
func stow() -> void:
	# (back from whichever hand holds it, the Developer 2026-11-18: one-handed in the hand that's not the pylon's side's, that
	# hand reaches across to put it back; two hands on it, the pylon's side's as always)
	var across := model.sword_one_hand and not model.shield_fitted and not dual_fitted() and model.sword_hand != model.sword_from
	model.sword_draw_hand = model.sword_hand if across else -1
	_start("sheathe", 0, SwordMoves.SHEATHE_LEN)
	_sfx("sword_draw", -8.0)
	if log_on:
		LogBatch.out("SWORD sheathe at %.2f" % _t)


## The sword gone from the hands (the sheathe done, or at once: dead, out of the machine).
func _sheathed() -> void:
	_manual_single = false
	drawn = false
	model.sword_one_hand = false
	act = ""
	# (the model's own copy of the move: it stayed "sheathe" once the sword was away, as nothing pushes it while no sword
	# is out. The machine kept the sheathe's last pose, its hand up at the pylon and off the gun, and the EXT CAM, up for any
	# sword move, never went: a player 2026-12-15 with the Type 87 Support and a pylon sword, "fiddling around with the sword
	# holster and unholstering and it bugged out")
	model.sword_act = ""
	model.sword_u = 1.0
	MechV3.hold_sword(model, false)
	var old := model.sword_node()
	if old != null:  # (the node off the hand: the next draw may be into the other one)
		old.get_parent().remove_child(old)
		old.queue_free()
	model.sword_from = 1
	model.sword_draw_hand = -1
	_five_back = 0  # (5's gun, if it's coming back, is in _pending_mask now: _five_gun_back)
	_set_weapons(false)
	_prev = PackedVector3Array()
	if log_on:
		LogBatch.out("SWORD sheathed at %.2f (hits %d kills %d parries %d)" % [_t, hits, kills, parries])
	if _promote and model.sword2_held and act2 != "sheathe" and player.alive:  # (5 + RMB with both out: the left one stays, THE sword now; not if 5 + LMB has sent it back too since: it was snatched off its way to the pylon into the hand)
		_promote_second()
		return
	_promote = false
	if _pending == "rifles":
		if not model.sword2_held:  # (the left one still on its way back: the rifles once it's away, update)
			_rifles_back()
	elif hand_mask() != 0:
		if model.sword2_held:
			MechV3.hold_sword2(model, false)  # (the dual hand-carried pair: both out of the hands together)
			act2 = ""
	elif not unarmed:
		_say("TYPE-79 ON PYLON   [H + CLICK] RIFLES   LMB GRAB")


## H + click with the sword out: those rifles back in hand, every sword away now.
func _rifles_back() -> void:
	_pending = ""
	for i in 2:
		if _pending_mask & (1 << i):
			model.holster_hand(i, false)
	_say("%s DRAWN" % ["RIFLES", "LEFT RIFLE", "RIGHT RIFLE", "RIFLES"][_pending_mask & 3])


func _set_weapons(out: bool) -> void:
	if Game.weapons != null:
		Game.weapons.blade_out = out
		var two := not model.sword_one_hand
		Game.weapons.blade_hands = [two or model.sword_hand == 0 or model.sword2_held, two or model.sword_hand == 1]


func _grip_help() -> String:
	if hand_mask() != 0:
		return _grip_help_pylon().replace("   [5] SHEATHE", "")
	return _grip_help_pylon()


func _grip_help_pylon() -> String:
	if model.sword_one_hand and model.sword_hand == 0:
		return "TYPE-79 ONE-HANDED (LEFT)   LMB CUT / COMBO   [5] SHEATHE"
	if model.sword_one_hand:
		return "TYPE-79 ONE-HANDED   RMB CUT / COMBO   LMB LEFT HAND   [MMB] TWO HANDS   [5] SHEATHE"
	if dual_fitted() and not model.shield_fitted:
		return "TYPE-79 TWO-HANDED   LMB CUT / COMBO   RMB PARRY, HOLD BLOCK   [MMB] ONE HAND   [5] SHEATHE   [5 + %s] DRAW SECOND" % ("RMB" if model.sword_from == 0 else "LMB")
	return "TYPE-79 TWO-HANDED   LMB CUT / COMBO   RMB PARRY, HOLD BLOCK   [MMB] ONE HAND   [5] SHEATHE"


## (docs/MP_AUDIT.md 2) The dash's lunge cuts for the other players: a "slash" whose variant is LUNGE_NET[k] (the click combo's own
## steps are 0..3), its way LUNGE_R[k] there as here. Every lunge showed the combo's first cut.
const LUNGE_NET := [-2, -1, 4, 5]
const LUNGE_R := [180.0, 999.0, -950.0, 950.0]  # (A / D: the side sweeps, SwordMoves.SIDE_LUNGE_*)
var _lunge_k := -1


func _start(a: String, v: int, length: float) -> void:
	_return_due = false
	_lunge_k = -1
	if a == "slash":
		_test_slashes += 1
		model.set_meta("cut_aim", Vector2.ZERO)  # (the click combo's aim: _combo sets it after)
	if a != "ground":  # (a ground move: _g_start's own)
		_ch_ok = false
		_ch_set(false)
	act = a
	vari = v
	u = 0.0
	seq = (seq + 1) % 8
	_len = maxf(length, 0.05)
	_hits.clear()
	_prop_hits.clear()
	_push()


## A press while the machine comes out of NOE (its stance takes about a quarter second) is kept this long, and cuts once it's upright.
const NOE_PRESS_KEEP := 0.35
var _noe_press_t := -100.0


## A press of the cut button on the legs: the next cut of the chain. None while the machine folds into NOE or out of it: that gap
## gave the old click combo, which every further click carried on in NOE (a player 2026-12-27: "pressing NOE and melee at the same
## time allows me to access the old attacks"). The old combo and wind-up only with GROUND_STYLE off.
func _attack() -> void:
	if chain_style():
		_ground_cut()
	elif GROUND_STYLE:
		return
	elif CLICK_COMBO:
		_combo()
	else:
		_ready()


## The next cut of the click combo, at once (CLICK_COMBO): a parry's or a riposte's counter window open, the finisher.
func _combo() -> void:
	if act != "slash" and _idle_t > CHAIN_RESET:
		_next = 0
	var step := _next
	_countering = counter_t > 0.0
	if _countering:
		step = COMBO_N - 1
	counter_t = 0.0
	_next = (step + 1) % COMBO_N
	_queued = false
	_idle_t = 0.0
	cut_locked = false
	var one := model.sword_one_hand and not model.sword2_held
	model.sword_cut_r = combo_r(step, one, model.sword_hand)
	var ln := COMBO_FIN_LEN if step == COMBO_N - 1 else COMBO_LEN
	if _countering:
		ln = COMBO_LEN
	if one or model.sword2_held:
		ln /= SwordGround.LIGHT_SPEED
	_start("slash", step, ln)
	if model.sword2_held and act2 != "draw" and act2 != "sheathe":  # (dual: the left one too, mirrored, a beat behind)
		model.sword2_cut_r = -model.sword_cut_r
		_start2("slash", step, ln)
		u2 = -COMBO_LAG
	var tg := _combo_target()
	# (the cut aimed at it (SwordMoves.cut_keys): pitched down onto a small one, level at a big one, turned toward it;
	# the overhead chop as authored, it comes down to the ground anyway; dual: pitched only, the left one's mirrored)
	var aim := Vector2.ZERO
	if not tg.is_empty() and step != COMBO_N - 1:
		var to: Vector3 = tg["at"] - (player.pos + Vector3(0, COMBO_CHEST_H, 0))
		var fl := Vector2(to.x, to.z).length()
		var rel: Vector3 = player.basis().inverse() * to
		aim = Vector2(clampf(rad_to_deg(atan2(to.y, fl)), COMBO_PITCH.x, COMBO_PITCH.y),
			0.0 if model.sword2_held else clampf(rad_to_deg(atan2(-rel.x, -rel.z)), -COMBO_CONE, COMBO_CONE))
	model.set_meta("cut_aim", aim)
	_ch_ok = true  # (hovering on the units: the button held on chambers it, the "slash" tick)
	_combo_step(tg)
	_servo(-6.0)
	if log_on:
		LogBatch.out("SWORD combo %d (%.0f deg)%s at %.2f" % [step, model.sword_cut_r, " COUNTER" if _countering else "", _t])


## What the click combo's cut goes for: the nearest live BETA ahead (in COMBO_CONE of the nose) the step can bring
## into reach: {at: its middle (world), gap: m to close, dir: flat way to it}; {} none.
const COMBO_CHEST_H := 11.0  # m: the cut's aim is taken from here
const COMBO_PITCH := Vector2(-50.0, 25.0)
func _combo_target() -> Dictionary:
	var sw = Game.swarm
	if sw == null:
		return {}
	var fw := -player.basis().z
	fw.y = 0.0
	fw = fw.normalized()
	var best := {}
	var bd := INF
	for c in _about(player.pos, REACH + COMBO_STEP_MAX + 12.0):
		if not bool(Swarm.balive(c)):
			continue
		var to: Vector3 = Swarm.bpos(c) - player.pos
		to.y = 0.0
		var d := to.length()
		if d < 0.5 or rad_to_deg(fw.angle_to(to / d)) > COMBO_CONE:
			continue
		var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(c)), {})
		var g := d - float(kd.get("r", 3.0)) - REACH * 0.75
		if g > COMBO_STEP_MAX or d >= bd:
			continue
		bd = d
		best = {"at": Swarm.bpos(c) + Vector3(0, float(kd.get("h", 3.0)) * 0.5, 0), "gap": maxf(g, 0.0), "dir": to / d}
	return best


## The cut's step in (CLICK_COMBO): at what it goes for (_combo_target), the gap to the blade's reach closed (up to
## COMBO_STEP_MAX m); nothing to close, no step. On the legs only.
func _combo_step(tg: Dictionary) -> void:
	# (only when there's a gap to close: a nudge with nothing to close just shuffled the legs on the spot, the Developer 2026-11-11)
	if not player.grounded or player.noe or tg.is_empty() or float(tg["gap"]) < 1.0:
		return
	var dir: Vector3 = tg["dir"]
	var gap := float(tg["gap"])
	var v := minf(COMBO_STEP_MIN + gap * COMBO_STEP_K, COMBO_STEP_CAP)
	var have := Vector3(player.vel.x, 0.0, player.vel.z).dot(dir)
	if have < v:
		player.vel += dir * (v - maxf(have, 0.0))
	combo_steps += 1
	if log_on:
		LogBatch.out("SWORD combo step %.1f m/s (gap %.1f m) at %.2f" % [v, gap, _t])


## Is a cut (either sword's) just starting down, within RIPOSTE_WIN s of SLASH_CUT.x?
func _riposte_open() -> bool:
	for p in [[act, u, _len, vari], [act2 if model.sword2_held else "", u2, _len2, vari2]]:
		if Reaver.striking != null:  # (THE REAVER's blows: how long ago the cut was started, whatever the cut)
			var ago := float(p[1]) * float(p[2])
			if (String(p[0]) == "slash" or String(p[0]) == "ground" and not SwordGround.is_step(int(p[3]))) and ago >= Reaver.STRIKE.x and ago <= Reaver.STRIKE.y:
				return true
			continue
		if String(p[0]) == "ground" and not SwordGround.is_step(int(p[3])):  # (a ground cut: as it starts down, its live span's start)
			var tg := (float(p[1]) - SwordGround.live(model, int(p[3])).x) * float(p[2])
			if tg >= RIPOSTE_WIN.x and tg <= RIPOSTE_WIN.y:
				return true
		if String(p[0]) == "slash":
			var ts := (float(p[1]) - SwordMoves.SLASH_CUT.x) * float(p[2])
			if ts >= RIPOSTE_WIN.x and ts <= RIPOSTE_WIN.y:
				return true
	return false


## The flourish (FLOURISH_*): the wrist twirl (variant 0) or, both hands on the grip, the wheel (1); dual, the second
## sword's twirl a beat behind.
func _flourish(quick := 0.0) -> void:
	_flourish_t = _t
	flourishes += 1
	var two := not model.sword_one_hand and not model.sword2_held
	var ln := quick * (1.35 if two else 1.0) if quick > 0.0 else (FLOURISH_LEN_2H if two else FLOURISH_LEN)
	_start("flourish", 1 if two else 0, ln)
	if model.sword2_held and (act2 == "" or (quick > 0.0 and act2 == "slash")):
		_start2("flourish", 0, ln)
		u2 = -FLOURISH_LAG * (0.5 if quick > 0.0 else 1.0)
	_sfx("sword_swing", -10.0)
	if log_on:
		LogBatch.out("SWORD flourish (%s%s) at %.2f" % ["wheel" if two else ("dual" if model.sword2_held else "twirl"), ", after a cut" if quick > 0.0 else "", _t])


## Getting in or out, or the start-up (Embark): nobody at the controls yet, or any more. The sword's idle twirl went by itself while the
## pilot was still on the cable (a player 2026-12-24, 0.7.10: "TSF spins sword without pilot inside"), and a cut under way as they
## pressed G played on.
func _boarding() -> bool:
	var e = main.get("embark")
	return e != null and e.busy()


## The swords held at the guard until the pilot has the machine: whatever was under way eased back to it, no new move, no twirl. (One coming
## off its pylon still arrives.) The idle count starts afresh once they do.
func _boarding_rest(dt: float) -> void:
	_queued = false
	_tap = false
	_idle_t = 0.0
	_quiet_t = 0.0
	if not slock.is_empty():
		_slock_go = {}
		_slock_off("getting out")
	if act != "" and act != "draw":
		_start("", 0, SwordMoves.RETURN_LEN)
	if model.sword2_held and act2 != "" and act2 != "draw" and act2 != "sheathe":
		_start2("", 0, SwordMoves.RETURN_LEN)
	u = minf(u + dt / _len, 1.0)
	_push()
	_prev = PackedVector3Array()
	player.blade_cursor = false
	if _ring != null:
		_ring.visible = false
	player.sword_code = code()
	player.sword_u = u


## The model follows the move (it's posed in _process from these).
func _push() -> void:
	model.sword_brace = brace
	model.sword_act = act
	model.sword_var = vari
	model.sword_u = _hop_pose_u(u) if act == "levi" and player.spin_feet else u
	model.sword_seq = seq
	_draw_cues(0, act, u)
	_draw_cues(1, act2, u2)


## THE DRAW'S SOUNDS (the Developer 2026-11-12: "give the sword deployment from holder some sound effects and a schwing blade draw
## effect"), on the draw's own beats (SwordMoves._pylon_move, DRAW_TAKE): [u, sound, dB]. The pylon's lock lets go and its arm
## swings over, the sword slides out forward to the stop, the hand closes on the hilt, the blade comes out of the clamps (the
## schwing), the empty pylon folds back and locks. Each fires once as the draw passes it (the second sword's draw too).
## (the Developer 2026-11-19: "a clunky heavy draw sound and slight schiwwwing stereotype sword sound": sword_clunk as the
## pylon lets go and again as the hand takes the weight; the schwing louder, takes 2-4 the classic movie draw)
const DRAW_CUES := [[0.0, "latch", -9.0], [0.0, "sword_clunk", -2.0], [0.02, "pintle_servo", -7.0], [0.16, "rs_servo", -11.0],
	[0.37, "rs_clamp", -9.0], [0.40, "grab_clamp", -8.0], [0.40, "sword_clunk", -5.0], [0.43, "sword_schwing", 0.0],
	[0.55, "pintle_servo", -12.0], [0.85, "latch", -12.0]]
var _cue_u := [-1.0, -1.0]


func _draw_cues(i: int, a: String, uu: float) -> void:
	if a != "draw":
		_cue_u[i] = -1.0
		return
	var was: float = _cue_u[i]
	_cue_u[i] = uu
	for c: Array in DRAW_CUES:
		if was < float(c[0]) and uu >= float(c[0]):
			_sfx(c[1], c[2])


## Each physics tick, after the player's step (main._physics_process).
func update(dt: float) -> void:
	_t += dt
	_block_t = maxf(_block_t - dt, 0.0)
	if drawn or model.gs_move > 0.0:
		SwordGround.gait(model, player.vel, dt, drawn and player.grounded and not player.noe and not player.hover)
	if _ram_id >= 0:
		_brace_tick(dt)
	if model.half_guard > 0.0 or (drawn and not model.sword_one_hand and act in ["guard", "parry"]):
		_half_guard_tick(dt)
	_stop = maxf(_stop - dt, 0.0)
	if _lose_arm != "" and _t >= _lose_arm_t:  # (tests: --lose-arm=l|r@<s>: that arm shot off then)
		var inv0 := player.invuln
		player.invuln = false
		player.take_damage("l_arm" if _lose_arm == "l" else "r_arm", 99999.0, "TEST")
		player.invuln = inv0
		_lose_arm = ""
	counter_t = maxf(counter_t - dt, 0.0)
	_holster_keys(dt)
	_five_keys(dt)
	if TEST == "draw":
		_test_draw()
	elif TEST == "hand":
		_test_hand()
	if Game.weapons != null:
		var w = Game.weapons
		for i in 2:
			w.holstered_arm[i] = unarmed or model.holster_arm[i] or model._holster[i] >= 0.0 or hand_mask() & (1 << i) != 0  # (a hand-carried sword's hand: no rifle)
		w.holstered = w.holstered_arm[0] and w.holstered_arm[1]
	grab.update(dt)
	if vr == null:
		_lunge_keys(dt)
		_hd_cut_tick(dt)
	_rip_end_check()
	# The off hand checks for hits first. Re-arm both hands together, exactly
	# once as the pivot crosses into the return, even if we skipped the pause.
	if _blending() and u < SwordMoves.VAULT_BACK.x and player.pivot_t / player.pivot_len >= SwordMoves.VAULT_BACK.x:
		_hits.clear()
		_hits2.clear()
		_prop_hits.clear()
		_sfx("sword_swing", 2.0)
	_update2(dt)
	if _return_cut and (not model.sword2_held or player.downed or player.pinned):
		_start2("", 0, SwordMoves.RETURN_LEN)
	player.sword2_code = code2()  # (the second sword, for the other players: NET_PROTOCOL 90)
	player.sword2_u = u2
	knife.update(dt)
	stomp.update()
	if not drawn and hand_mask() != 0 and can_draw():
		fit_hand()  # (the launch, or back in the machine: the hand-carried sword in hand again)
	if not drawn or act == "sheathe" or player.downed or player.pinned:
		player.blade_cursor = false
		if _ring != null:
			_ring.visible = false
	if not drawn:
		if not slock.is_empty() and not _knife_out():  # (put away or lost with the lock on)
			_slock_go = {}
			_slock_off("the blade away")
		if _pending == "draw" and not model.holstering():
			if can_draw() and (_five_back == 0 or hands_free()):
				if _five_back != 0:
					_gesture(0)  # (5's gun on the hip now: the pylon's lever, the blade into that hand)
				draw()
			else:
				_pending = ""
				_five_back = 0
		elif _pending == "rifles" and not model.sword2_held:  # (H + click with a sword in each hand: the left one's away last)
			_rifles_back()
		player.sword_code = code()
		return
	if not player.alive or player.phase != "mech" or not MechModel.is_v3(model.style):
		if log_on:
			LogBatch.out("SWORD forced stow: alive %s phase %s style %s" % [player.alive, player.phase, model.style])
		_sheathed()
		player.sword_code = code()
		return
	_arm_check()
	if vr == null:
		_auto_grip()
	if not drawn:
		player.sword_code = code()
		return
	if act == "sheathe":
		u += dt / _len * (VrSwords.QUICK if vr != null else 1.0)
		_push()
		if u >= 1.0:
			_sheathed()
		player.sword_code = code()
		player.sword_u = u
		return
	if _boarding():
		_boarding_rest(dt)
		return
	if player.downed or player.pinned or player.haul:  # (still in the hands, nothing to swing with: back to rest)
		if act != "" and act != "draw":
			_start("", 0, SwordMoves.RETURN_LEN)
		u = minf(u + dt / _len, 1.0)
		_push()
		_prev = PackedVector3Array()
		player.sword_code = code()
		player.sword_u = u
		return
	if vr != null:  # (the headset: the hand's swing in place of all the buttons below)
		vr.tick(dt)
		return
	var live := player.input_enabled and not chord_held() and not pintles_out() and not player.haul  # (H or 5 held: the clicks are the holster's / the pylons')
	# (each button its hand, the Developer 2026-10-16: two-handed, LMB cuts and RMB parries / blocks;
	# one-handed, the sword's in the right: RMB cuts, LMB is the left hand's (HandGrab / its rifle), no parry)
	var one := model.sword_one_hand and not model.sword2_held  # (dual: both buttons the swords', LMB attacks, RMB guards)
	var cut_btn := ("fire_l" if model.sword_hand == 0 else "fire_r") if one else "fire_l"
	var lmb_down := (live and Input.is_action_just_pressed(cut_btn) or bool(player.auto.get("slash", false))) and not _lunge_ate
	var lmb_held := live and Input.is_action_pressed(cut_btn)
	# A press delivered during physics can be held one tick before
	# just_pressed. Catch its first tick without refreshing a held guard.
	var fire_r := Input.is_action_pressed("fire_r")
	var guard_edge := fire_r and not _rmb_was_down
	_rmb_was_down = fire_r
	var rmb_down := (live and not one and Input.is_action_just_pressed("fire_r")) or bool(player.auto.get("parry", false))
	var rmb_held := (live and not one and fire_r) or bool(player.auto.get("guard", false))
	# (one-handed, the other hand's button, its gun's trigger: not calm, and it ends a twirl; a player 2026-12-17, the twirl had
	# started while they fired the gun and the crosshair went where that barrel pointed, Weapons.swing_gun)
	var gun_held := one and ((live and Input.is_action_pressed("fire_r" if cut_btn == "fire_l" else "fire_l")) or bool(player.auto.get("fire", false)))
	player.auto.erase("slash")
	player.auto.erase("parry")
	_lmb_t = 0.0 if lmb_down else _lmb_t + dt
	if lmb_down and not lmb_held:
		_tap = true  # (down and up again inside one tick, or the autopilot's slash)
	if act == "" or act == "draw":
		_idle_t += dt
	# NOE: the buttons move the brace, not cut (SwordMoves.brace).
	var noe := model.stance > 0.7 and player.phase == "mech"
	# (HOVER, the Developer 2026-11-15: "for hover mode can you add the buzzsaw and drill in same manner as noe, adapted for that flight
	# mode where necessary": dual swords, Q+E the twin-blade spin, then Q+E again the drill / a pivot chord the buzzsaw, as in NOE)
	var hov := player.hover and not noe and player.phase == "mech"
	var air := noe or hov
	if noe != _noe_was:
		_noe_was = noe
		brace = BRACE_HOME
		_brace_btn = 0
		if act == "sweep":
			_start("", 0, SwordMoves.RETURN_LEN)
	_sweep_cd = maxf(_sweep_cd - dt, 0.0)
	_sweep_cd2 = maxf(_sweep_cd2 - dt, 0.0)
	# (EVERY MODE, EVERY LOADOUT, the Developer 2026-11-16: "can you have walk/ground mode and jump mode have proper q+E spinning
	# attacks, levi style, in the vein of NOE, its currently a bit of a weakass girly spin. Want it for all modes, dual swords, single
	# sword, sword + gun etc": the spin (Q+E) is the twin-blade spin's whirl wherever it's made, one blade or two; on the legs it cuts
	# as the old whirl did (ARC_DMG, each turn), in the air (NOE, hover) it shreds (KILL_DMG); everywhere it rolls into the drill / buzzsaw.)
	# THE FLURRY (PilotMech.FLURRY_*): Q Q / E E off NOE and a sword button within FLURRY_PAIR of each other, either first
	var gnow := PilotMech.game_now()
	# (the sword's own buttons only: with a gun in the other hand its button stays the gun's)
	var btn_now := lmb_down or rmb_down or (live and (Input.is_action_just_pressed(cut_btn) or (not one and Input.is_action_just_pressed("fire_r"))))
	if btn_now:
		_btn_gt = gnow
		_btn_lead = (1 if lmb_down or Input.is_action_just_pressed("fire_l") else -1) if model.sword2_held else 0
	# (the button just after the pivot chord: the pivot becomes the blender, BLEND_LATE)
	if btn_now and (one or lmb_down or model.sword2_held) and not noe and player.pivot_t >= 0.0 and player.pivot_t < BLEND_LATE and player.pivot_turn < 4.0 			and not player.blend and not player.flurry and blend_ok() and player.blend_late():
		lmb_down = false  # (the button's the blender's, not a cut of its own)
		rmb_down = false
	if btn_now and noe and player.pivot_t >= 0.0 and player.pivot_t < BLEND_LATE and player.pivot_turn < 4.0 and not player.noe_cut and blend_ok() and blend_btn():
		player.noe_cut_late()  # (NOE's own: the pivot's cut, flying on backwards)
	if not noe and not spin_turning() and player._slash_buf < 0.0 and gnow - player.qq_at < PilotMech.FLURRY_PAIR and gnow - _btn_gt < PilotMech.FLURRY_PAIR and player.start_flurry(player.qq_dir):
		_btn_gt = -100.0
		lmb_down = false  # (the button's press is the flurry's, not a cut of its own)
		rmb_down = false
		if log_on:
			LogBatch.out("SWORD FLURRY %s at %.2f" % ["left" if player.pivot_dir > 0.0 else "right", _t])
	# THE PIROUETTE (PilotMech.PIROUETTE): a new Q+E mid-move (the blender, the pivot's cut, the last pirouette) starts the spin's cuts
	# afresh: whatever the blades were doing is dropped and the block below takes it up
	# (and the pirouette cut short by a pivot chord: its cuts dropped for the pivot's own, the blender's or the arc)
	if PilotMech.PIROUETTE and player.pivot_t >= 0.0 and ((player.pirou and player.spin_count != _seen_spin 			and (act == "levi" or act == "drill" or act == "saw" or act == "arc")) or (not player.pirou and player.pivot_turn < 4.0 and act == "levi" and _noe_cut_n != player.pivot_count)):
		act = ""
		if act2 == "levi" or act2 == "drill" or act2 == "saw" or act2 == "arc":
			act2 = ""
	# The vault shares the drill action for replication. Both blades follow the pivot clock.
	if player.blend and player.pivot_t >= 0.0 and player.pivot_t < player.pivot_len * 0.5 and not (act == "drill" and absi(vari) == SwordMoves.BLEND_VAR) \
			and act != "draw" and act != "sheathe" and act2 != "draw" and act2 != "sheathe":
		# Both sword codes already carry this sign to remote players.
		var bd := SwordMoves.BLEND_VAR * player._blend_lead
		_start("drill", bd, player.pivot_len)
		u = player.pivot_t / player.pivot_len
		if model.sword2_held:
			_start2("drill", bd, player.pivot_len)
		_hits.clear()
		_hits2.clear()
		blenders += 1
		_sfx("sword_swing", 0.0)
		if log_on:
			LogBatch.out("SWORD BLENDER %s (%s) at %.2f" % ["left" if bd > 0 else "right", "hover" if hov else "ground", _t])
	if (act != "levi" or _levi_hold >= 0.0) and act != "drill" and act != "saw" and act != "draw" and act != "sheathe" and act != "scrape" \
			and player.pivot_t >= 0.0 and player.pivot_turn > 4.0 and player.pivot_t < player.pivot_len * 0.5 \
			and act2 != "draw" and act2 != "sheathe" and (not PilotMech.PIROUETTE or player.pirou or player.flurry):  # (Q+E without the sword's button: the plain spin, no cuts)
		var sd := 1 if player.pivot_dir > 0.0 else -1
		player.spin_again = false
		player.spin_saw = false
		_levi_ground = not air or player.flurry  # (the flurry: the ground spin's cuts, not the air's one-shot)
		_levi_hold = -1.0
		_start("levi", sd * (SwordMoves.FLURRY_VAR if player.flurry and PilotMech.PIROUETTE else 1), player.pivot_len)
		_seen_spin = player.spin_count
		if player.pirou:
			model.set_meta("pirou_ctx", _pirou_ctx())
		_levi_up = false
		if model.sword2_held:
			_start2("levi", vari, player.pivot_len)
		_hits.clear()
		_hits2.clear()
		_levi_turn = 0
		spins_noe += 1
		_sfx("sword_spin", 0.0)
		if log_on:
			LogBatch.out("SWORD %s %s spin (%s) at %.2f" % ["NOE" if noe else ("HOVER" if hov else "GROUND"), "twin-blade" if model.sword2_held else "one-blade",
				"left" if sd > 0 else "right", _t])
	# THE NOE PIVOT'S CUT (the Developer 2026-12-16: the Q+D with the sword's button in NOE turned and cut nothing: NOE's own block
	# below returned before the arc): one-shot as NOE's other blade moves, back to the brace at its end. One sword: the pivot's arc. Two:
	# the twin-blade spin's, one held out each side (half a turn of two blades is all the way round; the arc's two arms crossed in front
	# of the cockpit).
	if _noe_arc() and _noe_cut_n != player.pivot_count and player.pivot_t >= 0.0 and player.pivot_t < player.pivot_len * 0.5 \
			and act in ["", "guard", "sweep", "flourish"] and act2 != "draw" and act2 != "sheathe":
		_noe_cut_n = player.pivot_count
		var nd := int(signf(player.pivot_dir))
		if model.sword2_held:
			_levi_ground = false
			_levi_hold = -1.0
			_levi_turn = 0
			model.set_meta("pirou_ctx", _pirou_ctx())
			_start("levi", nd, player.pivot_len)
			_start2("levi", nd, player.pivot_len)
		else:
			_start("arc", nd * (3 if _arc_high() else 1), player.pivot_len)
		u = player.pivot_t / player.pivot_len
		_sfx("sword_swing", 2.0)
		_servo(-2.0)
		if log_on:
			LogBatch.out("SWORD NOE pivot cut (%s) dir %+d at %.2f, %.0f km/h" % ["two blades" if act == "levi" else ("high" if absi(vari) == 3 else "low"), nd, _t, player.vel.length() * 3.6])
	if act == "levi":
		u = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 else 1.0
		if player.spin_feet:  # (the hop spin: the dust where it comes down)
			if not player.grounded:
				_levi_up = true
			elif _levi_up:
				_levi_up = false
				_dust_ring()
		if OS.get_environment("LVDBG") != "":  # (tests: each blade's rise along it, degrees, and its tip out from the hull)
			for bl in [model.sword_blade(), model.sword2_blade()]:
				if bl.size() == 3:
					var d: Vector3 = (bl[2] - bl[0]).normalized()
					var rl: Vector3 = player.basis().inverse() * (bl[2] + Game.origin - player.pos)
					print("LVDBG u %.2f rise %+.0f tip right %+.1f up %.1f ahead %+.1f" % [u, rad_to_deg(asin(d.y)), rl.x, rl.y, -rl.z])
		var lturn := PI if player.flurry else TAU  # (the flurry: afresh every half turn)
		if player.pirou:
			lturn = player.pivot_turn / SwordMoves.PIROU_CUTS  # (THE PIROUETTE: each of its cuts afresh)
		if (_levi_ground or player.pirou) and int(u * player.pivot_turn / lturn) > _levi_turn:  # (on the legs: each turn cuts afresh, as the old whirl's)
			_levi_turn = int(u * player.pivot_turn / lturn)
			_hits.clear()
			_hits2.clear()
			_sfx("sword_swing", 2.0)
		if (player.spin_again or player.spin_saw) and absi(vari) < 2:  # (Q+E again: the drill; a pivot chord: the buzzsaw; the arms stay out at the end)
			vari *= 2 if player.spin_again else 3
			player.spin_again = false
			player.spin_saw = false
			if act2 == "levi":
				vari2 = vari
			if log_on:
				LogBatch.out("SWORD %s follow-up queued at %.2f" % ["NOE" if noe else ("HOVER" if hov else "GROUND"), _t])
		if u >= 1.0:
			if absi(vari) == 2 or absi(vari) == 3:
				var sd := signi(vari)
				var mv := "saw" if absi(vari) == 3 else "drill"
				_start(mv, sd, SAW_LEN if mv == "saw" else DRILL_LEN)
				if model.sword2_held:
					_start2(mv, sd, SAW_LEN if mv == "saw" else DRILL_LEN)
				drills += 1
				player.servo.special(player, "drill", SAW_LEN if mv == "saw" else DRILL_LEN)
				_sfx("sword_spin", 0.0)
				if log_on:
					LogBatch.out("SWORD %s %s at %.2f" % ["NOE" if noe else ("HOVER" if hov else "GROUND"), mv, _t])
			elif noe:
				_start("", brace, 0.2)
			elif _levi_hold < 0.0:
				_levi_hold = LEVI_HOLD  # (the flick held a beat before the guard: the Developer 2026-11-19)
			else:
				_levi_hold -= dt
				if _levi_hold <= 0.0:
					_levi_hold = -1.0
					_start("", 0, SwordMoves.RETURN_LEN)
	_trail_tick()
	if act == "drill" or act == "saw":  # (every mode, one sword or two: the Developer 2026-11-16, "it can still combo into the blender though ideally for all sword modes")
		if absi(vari) == SwordMoves.BLEND_VAR:  # (the blender: in step with the pivot's flight)
			u = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 and player.blend else 1.0
		else:
			u += dt / _len
		if u >= 1.0:
			_start("", brace if noe else 0, 0.2 if noe else SwordMoves.RETURN_LEN)
	if noe and act == "sweep":
		u += dt / _len
		if u >= 1.0:
			_sweep_cd = SWEEP_GAP
			_start("", brace, 0.12)
	elif noe and (act == "" or act == "guard"):
		# (NOE's holds, the Developer 2026-10-16: pointing down; a button held, that arm out with it. One-
		# handed grip (the gun in the left): the right only, RMB. Two hands free: LMB the left, RMB the right.)
		var l_held := live and Input.is_action_pressed("fire_l") and (not one or model.sword_hand == 0)
		var r_held := live and Input.is_action_pressed("fire_r") and (not one or model.sword_hand == 1)
		_noe_holds(l_held, r_held)
		# (not with a button held: the blade's held down to drag along the ground and stays there, the Developer 2026-11-16: "I was
		# tryin to scrape the blade down across the ground (holding LMB) but it kept flourishingly constantly": the drive-by sweep
		# kept firing at every BETA ahead and swung it out of the hold)
		if NOE_SWEEP and act == "" and _sweep_cd <= 0.0 and not (l_held or r_held) and _sweep_due(brace & SwordMoves.BRACE_LEFT != 0):
			_start("sweep", brace, SWEEP_LEN)
			sweeps += 1
			_sfx("sword_swing", -4.0)
			if log_on:
				LogBatch.out("SWORD SWEEP %s %s at %.2f, %.0f m/s" % ["left" if brace & 1 else "right", "out" if brace & 2 else "down", _t, player.vel.length()])
	if _mocap_tick(dt):
		return
	if _plunge_tick(dt, lmb_down or rmb_down or lmb_held or rmb_held):
		return
	_slock_auto(dt)
	_slock_tick(dt)
	_ground_watch()
	if player._slash_buf >= 0.0:
		lmb_down = false
		rmb_down = false
	# Held guard wins over attack. LMB cannot refresh a perfect window.
	if not one and (rmb_down or rmb_held):
		lmb_down = false
	if _return_due and u > PARRY_WIN_DUAL.y:
		_dual_return(rmb_held)
	if player.noe or player.haf:
		_noe_press_t = -100.0
	elif lmb_down and not chain_style():
		_noe_press_t = _t
	elif _t - _noe_press_t < NOE_PRESS_KEEP and chain_style():
		_noe_press_t = -100.0
		lmb_down = true
	if _ground_tick(dt, lmb_down, rmb_down, lmb_held, rmb_held):
		_quiet_t = 0.0 if (lmb_held or rmb_held or lmb_down or rmb_down or gun_held) else _quiet_t + dt
		_tap = false
		return
	if (noe and (act == "" or act == "guard" or act == "sweep")) or act == "levi" or act == "drill" or act == "saw":
		_tap = false
		_push()
		_cut(dt)
		_ring_tick()
		player.sword_code = code()
		player.sword_u = u
		player.blade_cursor = false
		return
	# The chords: a pivot or a spin with LMB on (or just before) is the arc / the whirlwind.
	# THE SPINNING CUTS (the Developer 2026-10-17): with a sword out, the pivot (Q+D / A+E) cuts round its 180
	# and the spin (Q+E) its 360 on their own, no button: the blade out low to the side and the body's turn
	# sweeps it round (SwordMoves "arc"); dual swords both out, the spin two turns at double speed
	# (PilotMech.start_spin). The old swings wanted LMB with it.
	var chord_ok := lmb_held or _lmb_t < ARC_LMB + player.pivot_t or not OLD_SWINGS
	if PilotMech.PIROUETTE and (not blend_btn() or (player.pivot_turn > 4.0 and not noe)):
		chord_ok = false  # (the Developer 2026-12-10: "q+d with sword but no lmb still produces a sword attack (the old type) remove that": a pivot / spin without the sword's button is the turn alone)
	if act != "draw" and act != "sheathe" and act != "scrape" and player.pivot_t >= 0.0 and act != "arc" and player.pivot_t < player.pivot_len * 0.5 and chord_ok:
		var spin := player.pivot_turn > 4.0
		var high := _arc_high()
		_start("arc", int(signf(player.pivot_dir)) * ((2 if spin else 1) + (2 if high else 0)), player.pivot_len)
		u = player.pivot_t / player.pivot_len
		if log_on:
			LogBatch.out("SWORD %s %s dir %+d at %.2f" % ["whirl" if spin else "arc", "HIGH" if high else "low", int(signf(player.pivot_dir)), _t])
		_sfx("sword_spin" if spin else "sword_swing", 2.0)
		_servo(-2.0)
		if spin:
			_hits.clear()
	if act == "arc" and player.pivot_turn > TAU + 0.1 and player.pivot_t >= player.pivot_len * 0.5 and not _arc_second:
		_arc_second = true  # (the double spin's second turn: anything can be cut again)
		_hits.clear()
		_hits2.clear()
		_sfx("sword_swing", 2.0)
	if act != "arc":
		_arc_second = false
	var rate := 0.2 if _stop > 0.0 else 1.0  # (hit-stop: the swing checks as the blade bites)
	match act:
		"arc":
			u = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 else 1.0
			if u >= 1.0:
				_start("", brace if noe else 0, 0.3 if noe else SwordMoves.RETURN_LEN)
		"ready":  # LMB held: wound up, the blade cursor aiming, the drag shaping it; let go and the cut goes
			u = minf(u + dt / _len, 1.0)
			_held_t += dt
			_lock_tick()
			if model.sword2_held and act2 == "ready":
				model.sword2_cut_r = -model.sword_cut_r if absf(model.sword_cut_r) < 179.0 else model.sword_cut_r
			if rmb_down:
				_parry()
			elif not lmb_held or _tap:
				# (press, hold a beat, let go: the heavy cut; a tap (let go before WIND_MIN) only goes back to the
				# guard, the Developer 2026-10-17; in a parry's counter window it cuts at once)
				if _held_t >= WIND_MIN or counter_t > 0.0 or OLD_SWINGS:
					_release()
				else:
					cut_locked = false
					_start("", 0, SwordMoves.RETURN_LEN)
					if model.sword2_held:
						_start2("", 0, SwordMoves.RETURN_LEN)
					if log_on:
						LogBatch.out("SWORD tap: back to the guard at %.2f (held %.2f s)" % [_t, _held_t])
		"slash":
			var u0 := u
			u += dt / _len * rate
			var ch := false  # (THE CHAMBERED BLADE: held at the top of the wind-up while the button is)
			if _ch_held(lmb_held, dt):
				var hu := SwordMoves.SLASH_CUT.x - CHAMBER_BACK - 0.02
				if u >= hu:
					u = hu
					ch = true
				if model.sword2_held and act2 == "slash" and u2 >= hu:
					u2 = hu
			_ch_set(ch)
			if u0 < SwordMoves.SLASH_CUT.x and u >= SwordMoves.SLASH_CUT.x:  # (the cut starts: the weight of it)
				player.jolt.emit(0.32)
				var rr := model.sword_cut_r
				if TsfHands.has(model) and absf(rr) >= 179.0 and absf(rr) < 900.0 and player.grounded and not player.noe:
					# (THE LUNGE'S STEP, the Gekishin's thrust, the Developer 2026-11-13: "improve the lunge by adding a pseudo step
					# forward to give it more range": its two-handed thrust only reaches 2.3 m out; the machine drives forward into it)
					var lf := -player.basis().z
					lf = Vector3(lf.x, 0.0, lf.z).normalized()
					var lh := Vector3(player.vel.x, 0.0, player.vel.z).dot(lf)
					if lh < THRUST_STEP_V:
						player.vel += lf * (THRUST_STEP_V - maxf(lh, 0.0))
					if log_on:
						LogBatch.out("SWORD thrust step %.1f m/s at %.2f" % [THRUST_STEP_V, _t])
				if player.grounded and not player.noe and vari == 0 and not CLICK_COMBO:  # (2026-10-17 audit: a step in behind a heavy cut; the combo's own: _combo_step)
					# (the step follows the cut: straight in for the overhead / thrust, forward and across for a
					# diagonal (the way the blade travels), a step back for the back stab)
					var fw := -player.basis().z
					var rt := player.basis().x
					var r := model.sword_cut_r
					var st := Vector3(fw.x, 0.0, fw.z).normalized()
					if r >= 900.0:
						st = -st * 0.6
					elif absf(r) > 1.0 and absf(r) < 179.0:
						st = (st + Vector3(rt.x, 0.0, rt.z).normalized() * signf(r) * 0.7).normalized()
					player.vel += st * STEP_IN_V
				_sfx("sword_swing", 1.0)
				_servo(-3.0)
			if log_on or TEST != "":
				for q in [0.25, 0.5, 0.75]:
					var uq := lerpf(SwordMoves.SLASH_CUT.x, SwordMoves.SLASH_CUT.y, q)
					if u0 < uq and u >= uq:
						var bl := model.sword_blade()
						if bl.size() == 3:
							var rel: Vector3 = player.basis().inverse() * (bl[2] + Game.origin - player.pos)
							var rf: Vector3 = player.basis().inverse() * (bl[0] + Game.origin - player.pos)
							if log_on:
								LogBatch.out("SWORD cut %.0f%%: tip %+.1f right %.1f up %.1f ahead (bearing %+.0f deg), forte %+.1f right %.1f up" % [q * 100.0, rel.x, rel.y, -rel.z, rad_to_deg(atan2(rel.x, -rel.z)), rf.x, rf.y])
							_test_cut(q, rel)
			if lmb_down and (CLICK_COMBO or u >= SwordMoves.SLASH_CHAIN * SwordMoves.SLASH_CUT.x):
				_queued = true
				_press_ms = Time.get_ticks_msec() - DRAG_PRE_MS
			if rmb_down:
				_block_t = BLOCK_BUFFER
			if (rmb_held or _block_t > 0.0) and u >= SwordMoves.SLASH_CUT.y and not one:
				if _block_t > 0.0:
					_parry()
				else:
					_hold_guard()
			elif _queued and u >= SwordMoves.SLASH_CUT.y and CLICK_COMBO:
				_combo()  # (the click combo: the next cut from this one's end)
			elif _queued and u >= SwordMoves.SLASH_CUT.y and not OLD_SWINGS:
				_queued = false
				_ready(false)  # (the next one: held, it winds up; let go, it's a quick cut)
				_held_t = TAP_T if lmb_held else 0.0
			elif _queued and u >= SwordMoves.SLASH_CUT.y:
				if lmb_held:
					_ready()  # (still held: wind up the next one and aim it)
				else:
					_ready()
					_release()  # (a tap: straight into the next cut)
			elif FLOURISH_AFTER and u >= SwordMoves.SLASH_CUT.y + FLOURISH_AFTER_U and not _hits.is_empty() and model.stance < 0.3 and not lmb_held:
				_flourish(FLOURISH_AFTER_LEN)
				_idle_t = 0.0
			elif u >= 1.0:
				_start("", 0, SwordMoves.RETURN_LEN)
				_idle_t = 0.0
		"parry":
			u += dt / _len
			if lmb_down and _ram_id < 0 and not _return_due:
				_attack()
			elif u >= 1.0:
				_start("guard" if rmb_held else "", 0, 0.2 if rmb_held else SwordMoves.RETURN_LEN)
				if model.sword2_held:
					_start2("guard" if rmb_held else "", 0, 0.2 if rmb_held else SwordMoves.RETURN_LEN)
				if rmb_held:  # (into the block: the machine sets itself, a thud through the seat)
					player.jolt.emit(0.25)
					_sfx("sword_clang", -14.0)
		"guard":
			u = minf(u + dt / _len, 1.0)
			# (held: a strain through the arms, the blade trembling against the weight, not a frozen pose: 2026-10-17 audit)
			model.sword_kick = maxf(model.sword_kick, 0.05 + 0.04 * sin(_t * 23.0) * sin(_t * 7.0))
			if not rmb_held:
				_start("", 0, SwordMoves.RETURN_LEN)
				if model.sword2_held and not _return_cut:
					_start2("", 0, SwordMoves.RETURN_LEN)
				if lmb_down and _ram_id < 0:
					_attack()
		"scrape":  # (two hands, a Tank-class on the hull, nothing pressed: scraped off; any button stops it)
			u += dt / _len
			if u >= SCRAPE_KILL and _scrape_k >= 0:
				_scrape_kill()
			if lmb_down:
				_attack()
			elif rmb_down:
				_parry()
			elif u >= 1.0:
				_start("", 0, SwordMoves.RETURN_LEN)
		"flourish":  # (THE FLOURISH: any button breaks out of it into that move)
			u += dt / _len
			if OS.get_environment("FLDBG") != "":  # (tests: the tip's track, the hull frame)
				var bt := model.sword_blade()
				var rl: Vector3 = player.basis().inverse() * (bt[2] + Game.origin - player.pos) if bt.size() == 3 else Vector3.ZERO
				print("FLDBG u %.2f tip right %.1f up %.1f ahead %.1f" % [u, rl.x, rl.y, -rl.z])
			if rmb_down:
				_parry()
			elif lmb_down:
				_attack()
			elif u >= 1.0 or gun_held:
				_start("", 0, SwordMoves.RETURN_LEN)
		_:  # rest / draw
			u = minf(u + dt / _len, 1.0)
			if act == "draw" and u >= 1.0:
				_start("", 0, SwordMoves.RETURN_LEN)
			if act == "draw" and u < 0.8:
				pass  # (still coming off the pylon)
			elif rmb_down:
				_parry()
			elif lmb_down:
				_attack()
			elif act == "" and rmb_held and not one and guard_edge and live:
				_parry()
			elif act == "" and rmb_held and not one:
				# A held button recovers into guard without granting a
				# fresh perfect parry on every attack.
				_hold_guard()
			elif act == "" and _quiet_t >= SCRAPE_IDLE and int(player.latched) > 0 and grab.phase == "":
				if model.sword2_held:
					_dual_scrape()
				elif not _rip_start():
					# (no free hand to rip it off: the Type-92 in one, the sword in the other, the Developer
					# 2026-10-19: "my swords auto tank scrape wasnt working until I held down LMB": the blade
					# scrapes it off the hull where it clings, one-handed)
					_scrape_start()
			elif act == "" and u >= 1.0 and _idle_t >= FLOURISH_IDLE and _t - _flourish_t > FLOURISH_GAP and _quiet_t >= FLOURISH_IDLE \
					and model.stance < 0.3 and int(player.latched) == 0 and grab.phase == "" and (not model.sword2_held or act2 == ""):
				_flourish()
	_quiet_t = 0.0 if (lmb_held or rmb_held or lmb_down or rmb_down or gun_held) else _quiet_t + dt
	_tap = false
	_push()
	_cut(dt)
	_ring_tick()
	player.sword_code = code()
	player.sword_u = u
	# The blade cursor: on the legs (not in NOE: the brace), the mouse aims the sword before the hull.
	# (the old swings: LMB held on the legs, the mouse aimed the cut; the fixed four cuts aren't aimed, the
	# mouse turns the hull as ever: the Developer 2026-10-16)
	player.blade_cursor = OLD_SWINGS and act == "ready" and model.stance < 0.5


## NOE (the Developer 2026-10-16): the sword out to the side by default (drive-by swipes); a button held,
## it points down (flying over BETA) in that side's hand (LMB the left, RMB the right); NOE_OUT_DEFAULT
## false swaps the two.
func _noe_holds(l_held: bool, r_held: bool) -> void:
	var side := brace & SwordMoves.BRACE_LEFT
	if r_held:
		side = 0
	elif l_held:
		side = SwordMoves.BRACE_LEFT
	if model.sword_one_hand:
		side = SwordMoves.BRACE_LEFT if model.sword_hand == 0 else 0
	# (NOE_OUT_DEFAULT, the Developer 2026-10-16 (later): out to the side by default for drive-by swipes, the
	# button held puts it down for flying over BETA; false: the other way round, as first built)
	var out := SwordMoves.BRACE_UP if NOE_OUT_DEFAULT != (l_held or r_held) else 0
	var want := side | out
	if want != brace or act != "":
		brace = want
		_start("", brace, 0.3)
		if log_on:
			LogBatch.out("SWORD NOE %s %s at %.2f" % ["left" if brace & 1 else "right", "out" if brace & 2 else "down", _t])
	else:
		u = minf(u + get_physics_dt() / _len, 1.0)


## Braced in NOE: a BETA (or a sim's board) coming into the sweep's reach on the blade's side, SWEEP_LEAD s ahead or
## already by it?
func _sweep_due(left: bool) -> bool:
	var sp := player.vel.length()
	if sp < BRACE_MIN:
		return false
	var r := reach() * SWEEP_REACH
	var inv: Basis = player.basis().inverse()
	var side := -1.0 if left else 1.0
	var ahead := sp * SWEEP_LEAD + r
	var pts := []  # [where, radius, height]
	var sw = Game.swarm
	if sw != null:
		for c in _about(player.pos, ahead + 25.0):
			var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(c)), {})
			pts.append([Swarm.bpos(c), float(kd.get("r", 3.0)), float(kd.get("h", 3.0))])
	if WoodTargets.live != null:
		for t in WoodTargets.live.targets:
			if bool(t["alive"]):
				pts.append([WoodTargets.aim_point(t), maxf(float(t["w"]), float(t["h"])) * 0.5, 0.0])
	for n in main.get_tree().get_nodes_in_group("sword_target"):  # (the sims' tall training dummies)
		if n is Node3D and (n as Node3D).is_inside_tree():
			pts.append([(n as Node3D).global_position + Game.origin, 4.0, 0.0])
	for e in pts:
		var rel: Vector3 = inv * ((e[0] as Vector3) - player.pos)
		var cr := float(e[1])
		var x := rel.x * side
		if x < -cr or x > r + cr or -rel.z < -cr or -rel.z > ahead + cr or rel.y > r or rel.y < -r - float(e[2]):
			continue
		return true
	return false


## (the old NOE brace keys, 2026-10-15: LMB to the left side, RMB to the right; the button of the side it's
## already on raised it level while held. Kept, unused.)
func _brace_keys(lmb_down: bool, lmb_held: bool, rmb_down: bool, rmb_held: bool) -> void:
	var side := brace & SwordMoves.BRACE_LEFT
	if lmb_down:
		if side == 0:
			side = SwordMoves.BRACE_LEFT
			_brace_btn = 0
		else:
			_brace_btn = 1
	if rmb_down:
		if side != 0:
			side = 0
			_brace_btn = 0
		else:
			_brace_btn = 2
	if (_brace_btn == 1 and not lmb_held) or (_brace_btn == 2 and not rmb_held):
		_brace_btn = 0
	var want := side | (SwordMoves.BRACE_UP if _brace_btn != 0 else 0)
	if want != brace or act != "":
		brace = want
		_start("", brace, 0.35)  # (the blade swung over / up from where it is: SwordMoves "" from _sword_from)
		if log_on:
			LogBatch.out("SWORD brace %s%s at %.2f" % ["left" if brace & 1 else "right", " raised" if brace & 2 else "", _t])
	else:
		u = minf(u + get_physics_dt() / _len, 1.0)


func get_physics_dt() -> float:
	return Engine.time_scale / float(Engine.physics_ticks_per_second)


## LMB down: wind up the next cut in the chain and hold it there, the blade cursor aiming it (READY_IN to
## get there); LMB up: _release.
func _ready(fresh := true) -> void:
	if _idle_t > CHAIN_RESET:
		_next = 0
	_queued = false
	_idle_t = 0.0
	if fresh:
		_press_ms = Time.get_ticks_msec() - DRAG_PRE_MS
		_presses += 1
	_held_t = 0.0
	_want_cut = false
	cut_locked = false  # (a fresh cut: its way open again till it's chosen)
	model.sword_cut_r = _drag_r()
	_start("ready", _next if OLD_SWINGS else 0, SwordMoves.READY_IN)
	if model.sword2_held:  # (dual: both wind up; the drag at the release picks which cut)
		model.sword2_cut_r = -model.sword_cut_r if absf(model.sword_cut_r) < 179.0 else model.sword_cut_r
		_start2("ready", 0, SwordMoves.READY_IN)
	_servo(-6.0)
	if log_on:
		LogBatch.out("SWORD ready %d at %.2f" % [vari, _t])


## THE CUT'S WAY LOCKED ONCE CHOSEN (the Developer 2026-10-19: "once youve chosen it, changing view should not
## also change the attack direction unless you cancel (either by letting go, or blocking etc)"): the drag shapes
## the cut only until it's chosen: a drag of DRAG_LOCK px (its way then, snapped to the four), or the wind-up
## held WIND_MIN with less than that (what the drag says then: under DRAG_MIN, the overhead). From then on the
## mouse only turns the machine (the cut is the hull's own: it turns with it) and the way stays till the cut's
## let go, a tap returns to the guard, or a parry / block cancels it; the next press opens it again.
const DRAG_LOCK := 40.0  # px
var cut_locked := false
var locks := 0  # (tests: how many cuts were locked)


func _cut_way() -> float:
	var post := _drag_post()
	return _drag_r(post) if post.length() >= DRAG_MIN else _drag_r()


func _lock_tick() -> void:
	if cut_locked:
		return
	# (the way from the drag since the press; under DRAG_MIN of that, the flick just before it counts too: a
	# view being turned as LMB went down doesn't lock a side cut on its own)
	model.sword_cut_r = _cut_way()
	if _drag_post().length() >= DRAG_LOCK or _held_t >= WIND_MIN:
		cut_locked = true
		locks += 1
		if log_on:
			LogBatch.out("SWORD cut locked at %.2f: drag %s -> %.0f deg (held %.2f s)" % [_t, _drag_now(), model.sword_cut_r, _held_t])


## LMB up: the cut goes from wherever the wind-up had got to (its aim latched there: MechModel), the
## mouse turning the hull again.
func _release() -> void:
	var k := clampf(u, 0.0, 1.0)
	var v := vari
	if not OLD_SWINGS:
		# (the drag's way latched; held past TAP_T the heavy cut (variant 0) from as far as the wind-up got,
		# a tap the quick one (1), into its wind-up's end; the way chosen in the wind-up kept: _lock_tick)
		var was_locked := cut_locked
		if not cut_locked:
			model.sword_cut_r = _cut_way()
		cut_locked = false
		if TEST == "lock":
			_test_lock(was_locked)
		var heavy := true  # (no light cuts any more: every cut the heavy one, the Developer 2026-10-17)
		_countering = counter_t > 0.0
		counter_t = 0.0
		_start("slash", 0 if heavy else 1, SwordMoves.SLASH_LEN if heavy else QUICK_LEN)
		u = SwordMoves.SLASH_HOLD * (k if heavy and not _countering else 0.7) if not _countering else SwordMoves.SLASH_HOLD
		if _countering:
			_len = QUICK_LEN  # (the counter: the heavy cut at the quick one's pace)
		if model.sword2_held:
			_dual_release()
		if log_on:
			LogBatch.out("SWORD %s cut at %.2f: drag %s -> %.0f deg (held %.2f s)" % ["heavy" if heavy else "quick", _t,
				_drag_now(), model.sword_cut_r, _held_t])
		return
	_start("slash", v, SwordMoves.SLASH_LEN)
	u = SwordMoves.SLASH_HOLD * k
	_next = (v + 1) % SwordMoves.SLASHES.size()
	if log_on:
		LogBatch.out("SWORD slash %d at %.2f (aim %.0f / %.0f deg, wound %.0f%%)" % [vari, _t, rad_to_deg(player.aim_pitch), rad_to_deg(player.free_yaw), k * 100.0])


func _slash() -> void:
	if _idle_t > CHAIN_RESET:
		_next = 0
	_queued = false
	_idle_t = 0.0
	_start("slash", _next, SwordMoves.SLASH_LEN)
	_next = (_next + 1) % SwordMoves.SLASHES.size()
	_sfx("sword_swing", 0.0)
	if log_on:
		LogBatch.out("SWORD slash %d at %.2f (aim %.0f deg)" % [vari, _t, rad_to_deg(player.aim_pitch)])


func _hold_guard() -> void:
	_queued = false
	_block_t = 0.0
	_start("guard", 0, 0.2)
	if model.sword2_held:
		_start2("guard", 0, 0.2)


# Charge at most one automatic reply per parry. Resolve outside the
# damage callback so simultaneous impacts share the same perfect window.
var _return_due := false
var _return_cut := false
var _rmb_was_down := false

func _queue_return() -> void:
	if not _return_due:
		_return_due = true
		counter_t = 0.0
		_say("PARRIED   COUNTER-SLASH")

func _dual_return(guard: bool) -> void:
	_return_due = false
	if not model.sword2_held or act != "parry" or act2 != "parry" or _ram_id >= 0 or not _arm_ok(0) or not _arm_ok(1):
		return
	_start("guard" if guard else "", 0, 0.2 if guard else SwordMoves.RETURN_LEN)
	_queued = false
	_stop = 0.0
	if chain_style():
		_chain_stroke = 0
		_start2("ground", 0, SwordGround.length(model, 0))
	else:
		model.sword2_cut_r = -combo_r(0, false, 1)
		_start2("slash", 0, COMBO_LEN)
	_return_cut = true
	_servo(-4.0)

func _parry() -> void:
	_block_t = 0.0
	_queued = false
	cut_locked = false  # (a block / parry cancels the chosen cut)
	_servo(-4.0)
	if model.sword2_held:
		_start2("parry", 0, SwordMoves.PARRY_LEN)
	_start("parry", 0, SwordMoves.PARRY_LEN)
	if log_on:
		LogBatch.out("SWORD parry at %.2f" % _t)


## Is the blade cutting now, and how hard: [damage, cause label] (damage 0: not).
func _edge() -> float:
	if vr != null and act == "slash":
		return vr.dmg(vr.hand1())
	if chambered and (act == "ground" or act == "slash"):
		return _ch_dmg()
	match act:
		"slash":
			var dmg := SLASH_DMG if (OLD_SWINGS or vari == 0) else QUICK_DMG
			if CLICK_COMBO:
				dmg = COMBO_DMG[clampi(vari, 0, COMBO_N - 1)]
			return dmg if u >= SwordMoves.SLASH_CUT.x - 0.02 and u <= SwordMoves.SLASH_CUT.y + 0.06 else 0.0
		"arc":
			return (KILL_DMG if _noe_arc() else ARC_DMG) if u >= SwordMoves.ARC_IN * 0.6 else 0.0
		"levi":  # (the twin-blade spin: all round, through the turns; in the air KILL_DMG: one-shot; on the legs the old whirl's)
			return (ARC_DMG if _levi_ground else KILL_DMG) if u >= 0.08 and u <= 0.92 else 0.0
		"drill", "saw":
			return KILL_DMG if SwordMoves.drill_stroke(vari, u, model.sword2_held) != 0 else 0.0
		"plunge":  # (driven down into the ground at its feet: one-shot)
			return KILL_DMG if u > PLUNGE_HOLD + 0.005 and u <= PLUNGE_IN + 0.04 else 0.0
		"ground":  # (THE GROUND SWORD STYLE: the clip's live span; a step cuts nothing)
			if vari<=SwordGround.FIN:return SwordGround.Chain.damage(model,vari,u)
			if SwordGround.is_step(vari):
				return 0.0
			return SwordGround.DMG[clampi(vari, 0, SwordGround.DMG.size() - 1)] if SwordGround.live_now(model, vari, u) else 0.0
		"sweep":  # (NOE's drive-by: one-shot, the whole swing)
			return KILL_DMG if u >= SWEEP_LIVE.x and u <= SWEEP_LIVE.y else 0.0
		"", "guard":
			if model.stance > 0.7:  # braced in NOE: as fast as you go
				var sp := player.vel.length()
				return 0.0 if sp < BRACE_MIN else BRACE_DMG * clampf(sp / BRACE_FULL, 0.4, 1.6)
	return 0.0


## Keep the vault corridor under the hull. On the return the edge can also
## reach back into an enemy the hull has passed. Both hands share one hit per stroke.
const BLEND_HIT_ALONG := 3.0  # m (past half its radius: over its middle, not its nose)
const BLEND_HIT_SIDE := 13.0  # m across the path
const BLEND_HIT_DOWN := 40.0  # m below the hull still cut (the arc's 26 m at most)
var blend_kills := 0  # (tests)


func _blending() -> bool:
	return act == "drill" and absi(vari) == SwordMoves.BLEND_VAR and player.blend and player.pivot_t >= 0.0


## THE PIROUETTE's ring for where it starts (the Developer 2026-12-09: "tilt the ring down when hovering and push the crouch more,
## maybe context dependent e.g. if all tank class nearby"): x the ring's tilt (degrees, - down), y the knees. Off the ground:
## tipped down at the ground PIROU_REACH m out (to PIROU_TILT_MAX). On the legs: everything in PIROU_LOOK m small (under
## PIROU_SMALL_H m tall: Tank / Soldier-class), or nothing there: down low (PIROU_LOW_CTX); something tall about: the waist ring.
const PIROU_REACH := 15.0
const PIROU_TILT_MAX := 40.0
const PIROU_LOOK := 30.0
const PIROU_SMALL_H := 6.0
const PIROU_LOW_CTX := Vector2(-12.0, 1.0)
const PIROU_TALL_CTX := Vector2(2.0, 0.7)
func _pirou_ctx() -> Vector2:
	if not player.grounded:
		var hh := player.pos.y - Terrain.ground(player.pos)
		return Vector2(-clampf(rad_to_deg(atan2(hh + 5.0, PIROU_REACH)), 0.0, PIROU_TILT_MAX), 0.85)
	var sw = Game.swarm
	if sw != null:
		for c in _about(player.pos, PIROU_LOOK):
			if bool(Swarm.balive(c)) and float(Swarm.KINDS.get(String(Swarm.bkind(c)), {}).get("h", 3.0)) > PIROU_SMALL_H:
				return PIROU_TALL_CTX
	return PIROU_LOW_CTX


## The BETA within r of p: the swarm's, and inside a Hive the tunnels' own (TunnelSwarm.bodies).
static func _about(p: Vector3, r: float) -> Array:
	var l: Array = Game.swarm.near(p, r)
	if TunnelSwarm.live != null:
		l.append_array(TunnelSwarm.bodies(p, r))
	return l


func _blend_cut(sw, b: PackedVector3Array, prev: PackedVector3Array, f: float) -> void:
	var returning := f >= SwordMoves.VAULT_BACK.x
	var fw: Vector3 = player._blend_fw
	var sd := Vector3(-fw.z, 0.0, fw.x)
	var at: Vector3 = player.pos
	for c in _about(at, BLEND_HIT_SIDE + 25.0):
		var id := int(c["id"])
		if _hits.has(id) or not bool(Swarm.balive(c)):
			continue
		var kind := String(Swarm.bkind(c))
		var kd: Dictionary = Swarm.KINDS.get(kind, {})
		var r := float(kd.get("r", 3.0))
		var pos: Vector3 = Swarm.bpos(c)
		var to := pos - at
		var under := absf(to.dot(fw)) <= r * 0.5 + BLEND_HIT_ALONG and absf(to.dot(sd)) <= r + BLEND_HIT_SIDE and to.y >= -BLEND_HIT_DOWN and to.y <= 12.0
		if not under and not returning:
			continue
		var half_h := float(kd.get("h", 3.0)) * 0.5
		var ctr := pos + Vector3.UP * half_h
		var contact := ctr if under else _closest(ctr, b, prev)
		if not under and contact.distance_to(ctr) > maxf(r, half_h) + HIT_PAD:
			continue
		_hits[id] = _t
		sw.hit_cause = Swarm.CAUSE_AP
		sw.blade_hit(c, SwordCqb.vs(kind, KILL_DMG, blade_bits(model)), Vector3.UP if returning else Vector3.DOWN, player.slot, contact, blade_bits(model))
		hits += 1
		var killed := not bool(Swarm.balive(c))
		kills += 1 if killed else 0
		blend_kills += 1 if killed else 0
		_sfx("sword_cut", 0.0)
		var big := kind == "destroyer" or kind == "grappler"
		player.jolt.emit(0.8 if big else 0.35)
		_stop = 0.11 if big else 0.07
		if log_on:
			LogBatch.out("SWORD BLENDER HIT %s #%d %s at %.2f (f %.2f): %.1f m along, %.1f m across, %.1f m under" % [kind, id, "KILL" if killed else "", _t, f,
				Vector3(to.x, 0.0, to.z).dot(fw), to.dot(sd), -to.y])


## The blade's sweep since last tick against the BETA by it.
func _cut(_dt: float) -> void:
	var b := model.sword_blade() if vr == null else vr.blade(vr.hand1())
	if b.size() < 3:
		_prev = PackedVector3Array()
		return
	for i in 3:
		b[i] += Game.origin
	var dmg := _edge()
	var sw = Game.swarm
	if dmg > 0.0 and _prev.size() == 3 and not HeavyLaser.all.is_empty() and HeavyLaser.sword_cut_all(b[0], b[2], _prev[0], _prev[2], _kills(act)):
		pass  # (the cut lands in the check; no toast: it's seen)
	if dmg > 0.0 and _prev.size() == 3 and not FortClass.all.is_empty() and FortClass.sword_cut_all(b[0], b[2], _prev[0], _prev[2], _kills(act)):
		pass  # (the cut lands in the check; no toast: it's seen)
	if dmg > 0.0 and _prev.size() == 3 and WoodTargets.live != null:
		_cut_boards(b, _prev, dmg, _hits, act != "" and act != "guard")
	if _blending():
		if dmg > 0.0 and sw != null:
			_blend_cut(sw, b, _prev, u)
	elif dmg > 0.0 and _prev.size() == 3 and sw != null:
		var mid: Vector3 = (b[1] + _prev[1]) * 0.5
		var reach := (b[2] - b[0]).length() + (b[2] - _prev[2]).length() + 16.0
		var wide := reach() * (SWEEP_REACH - 1.0) if act == "sweep" or act == "levi" or act == "drill" or act == "saw" or (act == "arc" and _noe_arc()) else 0.0  # (the sweep's and the spin's generous hitbox)
		reach += wide + HIT_PAD
		for c in _about(mid, reach):
			var id := int(c["id"])
			if _hits.has(id) and (not chambered and act != "" and act != "guard" or _t - float(_hits[id]) < BRACE_REHIT or chambered and _ch_slow()):  # (chambered and slow: one nick each, a held blade is no saw)
				continue
			var kind := String(Swarm.bkind(c))
			var kd: Dictionary = Swarm.KINDS.get(kind, {})
			var h := float(kd.get("h", 3.0))
			var r := float(kd.get("r", 3.0)) * 0.85
			var ctr: Vector3 = Swarm.bpos(c) + Vector3(0, h * 0.5, 0)
			var near := _closest(ctr, b, _prev)
			var reach_r := r + 0.7 + (maxf(h * 0.5 - r, 0.0) if kind != "destroyer" else 4.0) + wide + HIT_PAD
			if ctr.distance_to(near) > reach_r:
				continue
			_hits[id] = _t
			var way := (b[2] - _prev[2])
			way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
			var alive0 := bool(Swarm.balive(c))
			sw.hit_cause = Swarm.CAUSE_AP  # (split open: the blade's cut)
			var d := dmg * (SWEEP_BIG if act == "sweep" and kind == "destroyer" else 1.0)
			sw.blade_hit(c, d if chambered and _ch_slow() else SwordCqb.vs(kind, d, blade_bits(model)), way, player.slot, near, blade_bits(model), -1,
				SwordGround.Chain.STAGGER[vari] if act=="ground" and vari<=3 and not chambered and not model.sword_one_hand and not model.sword2_held else 0.)
			chamber_hits += 1 if chambered else 0
			hits += 1
			var killed := alive0 and not bool(Swarm.balive(c))
			kills += 1 if killed else 0
			_sfx("sword_cut", 0.0)
			var big := kind == "destroyer" or kind == "grappler"
			_hit_jolt(big)
			_stop = 0.11 if big else 0.07
			_chain_contact()
			model.sword_kick = maxf(model.sword_kick, 0.35 if big else 0.12)
			if log_on:
				LogBatch.out("SWORD HIT %s #%d dmg %.1f %s (%s) at %.2f: %.1f m off, the blade's nearest %.1f m from it (tip %.1f m from me)" % [kind, id, dmg, "KILL" if killed else "", act if act != "" else "brace", _t,
					(ctr - player.pos).length(), ctr.distance_to(near), (b[2] - player.pos).length()])
				var rel: Vector3 = player.basis().inverse() * (ctr - player.pos)
				LogBatch.out("   bearing %+.0f deg (+ right of the nose)" % rad_to_deg(atan2(rel.x, -rel.z)))
	if dmg > 0.0 and _prev.size() == 3:
		_cut_world(b, _prev, dmg)
	if VIZ:
		_viz_tick(b, _prev, dmg)
	_prev = b


# --- DUAL SWORDS (the Developer 2026-10-17): a Type-79 on each pylon ("dualsword"). 5: the right sword, two
# hands, as ever; LMB+5: the LEFT one, two hands (the right stays on its pylon, a backup); RMB+5: both, one in
# each hand (or the second one added to the one out). Grounded LMB alternates
# the blades and finishes with a scissor. RMB parries or holds guard.
# A clinger on the hull with nothing pressed: the idle sword on its side scrapes it off (the left one's scrape
# mirrored). NOE: both braced out (a button held: that one down).
var _arc_second := false
var _seen_spin := -1  # (THE PIROUETTE: the PilotMech.spin_count whose cuts these are)
const ARC_HIGH_R := 26.0  # m: a Grappler-class or bigger this near, the pivot / spin cuts high


## The spinning cuts high (a Grappler-class or bigger within ARC_HIGH_R) or low (the default: the small ones).
func _arc_high() -> bool:
	var sw = Game.swarm
	if sw == null:
		return false
	for c in _about(player.pos, ARC_HIGH_R + 10.0):
		var k := String(Swarm.bkind(c))
		if (k == "grappler" or k == "destroyer") and bool(Swarm.balive(c)) and Vector2(Swarm.bpos(c).x - player.pos.x, Swarm.bpos(c).z - player.pos.z).length() < ARC_HIGH_R:
			return true
	return false
## HEAVY CUTS ONLY (the Developer 2026-10-17: "remove light attacks, more power and wind-up"): press and the
## blade winds up; hold at least WIND_MIN and let go: the heavy cut; a tap only goes back to the guard.
const WIND_MIN := 0.42
const STEP_IN_V := 7.0  # m/s: the heavy cut's step in
const THRUST_STEP_V := 14.0  # m/s: the Gekishin's thrust drives forward into it (~4 m with the ground's drag)
var _want_cut := false
var _want_cut2 := false
var act2 := ""
var u2 := 1.0
var vari2 := 0
var seq2 := 0
var _len2 := SwordMoves.RETURN_LEN
var _hits2 := {}
var _prev2 := PackedVector3Array()
var _held_t2 := 0.0
var _press2_ms := 0
var _scrape2_k := -1


## The machine has a sword on each pylon.
func dual_fitted() -> bool:
	return model != null and model.style_state.has("pylon_sword2")


func dual() -> bool:
	return model.sword2_held


func _start2(a: String, v: int, length: float) -> void:
	_return_cut = false
	if a == "slash":
		_test_slashes += 1
	act2 = a
	vari2 = v
	u2 = 0.0
	seq2 = (seq2 + 1) % 8
	_len2 = maxf(length, 0.05)
	_hits2.clear()
	_push2()


func _push2() -> void:
	model.sword2_act = act2
	model.sword2_var = vari2
	model.sword2_u = u2
	model.sword2_seq = seq2


## The second sword off the left pylon into the left hand; the first one-handed in the right.
func _draw2() -> void:
	MechV3.hold_sword2(model, true)
	_start2("draw", 0, SwordMoves.DRAW_LEN)
	model.sword_one_hand = true
	model._hands_state()
	_set_weapons(true)
	_say("DUAL TYPE-79   LMB ALTERNATE   FIFTH CUT BOTH   RMB PARRY / HOLD GUARD   [5 + LMB / RMB] SHEATHE ONE   [5] SHEATHE BOTH")
	if log_on:
		LogBatch.out("SWORD dual: the left sword drawn at %.2f" % _t)


## RMB+5 with one sword out: the other drawn too (dual). The one out came off the left (LMB+5): it's moved to
## be the second sword (in the left hand) and the right one's drawn as the first.
func _add_second() -> void:
	if model.sword_from == 0:
		var old := model.sword_node()
		MechV3.hold_sword2(model, true)
		act2 = ""
		u2 = 1.0
		_push2()
		if old != null:
			old.get_parent().remove_child(old)
			old.queue_free()
		model.sword_from = 1
		model.sword_hand = 1
		drawn = false
		draw()
		model.sword_one_hand = true
		model._hands_state()
		_set_weapons(true)
		_say("DUAL TYPE-79   LMB ALTERNATE   FIFTH CUT BOTH   RMB PARRY / HOLD GUARD   [5 + LMB / RMB] SHEATHE ONE   [5] SHEATHE BOTH")
		return
	_draw2()


# --- BOOSTED SWORD ATTACKS (the Developer 2026-10-17): a sword out, on the legs or in jump mode (hovering too since
# 2026-10-25; not NOE, where the blade is braced, nor HAF), a DOUBLE TAP of W / A / S / D with a tap of LMB (below) fires the units that way
# (LUNGE_V) and cuts as it goes: W a forward thrust, S a stab driven back past the hip, A / D a slash in from
# the far side. Dual: both swords for W / S, the side's sword for A / D (_dual_release). LUNGE_CD between.
const LUNGE_TAP := 0.2
const LUNGE_V := 42.0  # m/s
const LUNGE_PROP := 0.8
const LUNGE_CD := 0.9
const LUNGE_KEYS := ["fwd", "back", "left", "right"]
const LUNGE_SIDE_R := 84.0  # degrees the side lunges' cut is tipped (near level)
var _lk_t := [-1.0, -1.0, -1.0, -1.0]
var _lunge_cd := 0.0
var lunges := 0
# (the Developer 2026-10-17: a single tap fired by accident while walking: now a DOUBLE tap of the way (the
# two inside LUNGE_DOUBLE s) AND a tap of the cut button (LMB; one-handed, the sword's own button), either
# order, inside LUNGE_PAIR s of each other: W W LMB, LMB W W)
const LUNGE_DOUBLE := 0.35
const LUNGE_PAIR := 0.4
var _lk_last := [-9.0, -9.0, -9.0, -9.0]  # (the last tap of each way, _t)
var _dbl_k := -1  # (the way double-tapped, waiting on the button)
var _dbl_at := -9.0
var _btn_at := -9.0  # (the cut button's last press)
var _lunge_ate := false  # (the press that fired a lunge: not also a wind-up)
# THE HARD DASH (PilotMech, HardDash; the Developer 2026-10-25: "Alt+S + sword out with LMB does the same attack as S S
# + LMB"): a hard dash's way counts as that way's double tap, here, in the one path below (either order with the button
# inside LUNGE_PAIR, as ever). The dash is the boost: the lunge adds no shove of its own while the dash carries the
# machine, and the cut is held for the arrival (a BETA coming into reach on the way, or the dash's brake): dash in,
# then cut, the way an anime TSF lunges.
var _hd_seen := 0  # (the player's hard dashes already taken as a double tap)
var _dbl_hd := false  # (the waiting double tap was a hard dash's)
var _hd_cut := -1  # (a lunge's cut held for the dash's arrival: its way)
var _hd_cut_t := 0.0
var _test_lunges: Array = []  # (--sword-test=hdlunge: [way, by the dash])


func _lunge_keys(dt: float) -> void:
	_lunge_cd = maxf(_lunge_cd - dt, 0.0)
	_lunge_ate = false
	var live := player.input_enabled and not chord_held() and not pintles_out() and not player.haul
	var one := model.sword_one_hand and not model.sword2_held
	var btn := ("fire_l" if model.sword_hand == 0 else "fire_r") if one else "fire_l"
	var pressed := live and Input.is_action_just_pressed(btn)
	if pressed:
		_btn_at = _t
	var tapped := -1
	for k in 4:
		var held := live and Input.is_action_pressed(LUNGE_KEYS[k])
		if held:
			_lk_t[k] = (float(_lk_t[k]) + dt) if float(_lk_t[k]) >= 0.0 else 0.0
		elif float(_lk_t[k]) >= 0.0:
			if float(_lk_t[k]) < LUNGE_TAP:
				tapped = k
			_lk_t[k] = -1.0
	if tapped >= 0:
		for k in 4:
			if k != tapped and float(_lk_t[k]) >= 0.0:
				tapped = -1  # (another way held: walking, not a tap)
				break
	if tapped >= 0:
		if _t - float(_lk_last[tapped]) <= LUNGE_DOUBLE:
			_dbl_k = tapped
			_dbl_at = _t
			_dbl_hd = false
			_lk_last[tapped] = -9.0
			if ground_style() and _g_free() and absf(_btn_at - _t) > LUNGE_PAIR:  # (THE GROUND STYLE: the footwork step at once; the
				# button after it inside LUNGE_PAIR makes it that way's attack as ever)
				_ground_step(tapped)
		else:
			_lk_last[tapped] = _t
	if player.hd_count != _hd_seen:
		_hd_seen = player.hd_count
		if player.hd_phase == HardDash.PHASE_WIND and HardDash.is_level(player.hd_k):  # (Alt + Space / C, the big jump: no lunge way)
			_dbl_k = player.hd_k  # (Alt + the way: that way's double tap)
			_dbl_at = _t
			_dbl_hd = true
			_lk_last[player.hd_k] = -9.0
	if _dbl_k < 0 or _t - _dbl_at > LUNGE_PAIR:
		_dbl_k = -1
		return
	if absf(_btn_at - _dbl_at) > LUNGE_PAIR:
		return  # (no button yet: waiting)
	tapped = _dbl_k
	_dbl_k = -1
	if not drawn or _lunge_cd > 0.0:
		return
	if player.servo.locked():  # (SERVO OVERLOAD: no boosted cut; the ground style's footwork step the double tap made stands)
		player.servo.refuse("lunge")
		return
	# (2026-10-25: hovering too, both ways: everywhere the blade swings; in NOE it's braced, no directional cuts)
	var g_step := act == "ground" and SwordGround.is_step(vari)  # (the ground style's step that double tap started: the attack takes over)
	if ground_style() and tapped == 0 and not _dbl_hd and (act == "" or act == "guard" or g_step or _g_free()):
		_lunge_cd = LUNGE_CD
		_lunge_ate = pressed
		_ground_thrust()  # (W W + the button on the feet: the thrust off the front foot, no units)
		return
	if not (act == "" or act == "guard" or act == "ready" or g_step) or player.noe or player.haf or player.downed or player.pinned or player.propellant <= 0.0:
		return
	_lunge_ate = pressed
	_lunge(tapped, _dbl_hd)


## A boosted attack that way (k: LUNGE_KEYS). by_dash: the double tap was a hard dash's (only the log says so: the
## attack is the same). A hard dash carrying the machine is the boost: no shove of the lunge's own, the cut held for
## the arrival (_hd_cut_tick).
func _lunge(k: int, by_dash := false) -> void:
	_lunge_cd = LUNGE_CD
	lunges += 1
	player.servo.special(player, "lunge", QUICK_LEN)
	if TEST == "hdlunge":
		_test_lunges.append([k, by_dash])
		_test_hdlunge()
	if player.hd_phase == HardDash.PHASE_WIND or player.hd_phase == HardDash.PHASE_BURN:
		_hd_cut = k
		_hd_cut_t = 0.0
		if log_on:
			LogBatch.out("SWORD lunge %s (attack %d) via %s: held for the dash's arrival" % [LUNGE_NAMES[k], k, "hard dash" if by_dash else "double tap"])
		return
	var b := player.basis()
	var fwd := -b.z
	var right := b.x
	var d: Vector3 = [fwd, -fwd, -right, right][k]
	d.y = 0.0
	d = d.normalized()
	player.vel += d * (LUNGE_V - Vector3(player.vel.x, 0.0, player.vel.z).dot(d))
	player.vel.y = maxf(player.vel.y, 3.0)  # (off the ground a touch: it skims, the legs don't dig it in)
	player._burn(LUNGE_PROP)
	player.kick(0, 1.0)
	player.jolt.emit(0.8)
	if log_on:
		LogBatch.out("SWORD lunge %s (attack %d) via %s" % [LUNGE_NAMES[k], k, "hard dash" if by_dash else "double tap"])
	_lunge_cut(k)


const LUNGE_NAMES := ["FORWARD thrust", "BACK stab", "LEFT slash", "RIGHT slash"]


## A held cut on a hard dash: let go when a BETA comes into the blade's reach on the way (led by the speed), at the
## dash's brake (it's arrived), or if the dash ends any other way. Each tick while one's held (main's swarm grid).
func _hd_cut_tick(dt: float) -> void:
	if _hd_cut < 0:
		return
	_hd_cut_t += dt
	var go := player.hd_phase != HardDash.PHASE_WIND and player.hd_phase != HardDash.PHASE_BURN
	if not go and player.hd_phase == HardDash.PHASE_BURN and Game.swarm != null:
		var hs := Vector2(player.vel.x, player.vel.z).length()
		var r := reach() + hs * 0.12
		for c in _about(player.pos, r):
			if Swarm.balive(c):
				go = true
				break
	if not go:
		return
	var k := _hd_cut
	_hd_cut = -1
	if not drawn or not (act == "" or act == "guard" or act == "ready"):
		return
	if log_on:
		LogBatch.out("SWORD lunge %s cut at the dash's %s (%.2f s on)" % [LUNGE_NAMES[k], ["end", "wind", "burn", "brake", "end"][player.hd_phase], _hd_cut_t])
	_lunge_cut(k)


func _lunge_cut(k: int) -> void:
	# (A: reared back on the right, then a near-level slash across to the left; D its mirror, the Developer 2026-10-17)
	model.sword_cut_r = LUNGE_R[k]
	_start("slash", 0, SwordMoves.SLASH_LEN * 0.8)
	_lunge_k = k
	u = SwordMoves.SLASH_HOLD * 0.75  # (a quick wind: the boost is the weight)
	if model.sword2_held:
		_dual_release()
	_sfx("sword_swing", 2.0)
	_servo(-3.0)
	if log_on:
		LogBatch.out("SWORD lunge %s at %.2f (vel %s)" % [LUNGE_NAMES[k], _t, player.vel])


func _test_hdlunge() -> void:
	var tap := []
	var hd := []
	for e in _test_lunges:
		(hd if bool(e[1]) else tap).append(int(e[0]))
	LogBatch.out("SWORD TEST hdlunge so far: double tap %s, hard dash %s" % [tap, hd])
	if tap.size() >= 4 and hd.size() >= 4:
		_test_say("hdlunge", tap == [0, 1, 2, 3] and hd == [0, 1, 2, 3], "double tap ways %s, hard dash ways %s (the same attack each way)" % [tap, hd])


## DUAL ATTACKS (the Developer 2026-10-17): LMB attacks, the drag picks the sword: up (or no drag), both
## overhead together; down, both thrust; in from the left, the left sword's cut alone; from the right, the
## right's; the other back to the guard. RMB: the block, both crossed (tap: the weaker parry).
func _dual_release() -> void:
	var r := model.sword_cut_r
	var k2 := clampf(u2, 0.0, 1.0)
	if r >= 940.0 and r <= 960.0:  # (D's side sweep: out to the right, the right sword's; the left back to the guard)
		_start2("", 0, SwordMoves.RETURN_LEN)
	elif r <= -940.0 and r >= -960.0:  # (A's: out to the left, the left sword's, mirrored for it; the right to the guard)
		act = ""
		u = 0.0
		_start("", 0, SwordMoves.RETURN_LEN)
		model.sword2_cut_r = 950.0
		_start2("slash", 0, SwordMoves.SLASH_LEN)
		u2 = SwordMoves.SLASH_HOLD * k2
	elif r > 1.0 and r < 179.0:  # (in from the left: the left sword; the back stab, 999: both)
		act = ""
		u = 0.0
		_start("", 0, SwordMoves.RETURN_LEN)
		model.sword2_cut_r = -r
		_start2("slash", 0, SwordMoves.SLASH_LEN)
		u2 = SwordMoves.SLASH_HOLD * k2
	elif r < -1.0 and r > -179.0:  # (from the right: the right sword alone)
		_start2("", 0, SwordMoves.RETURN_LEN)
	else:  # (both: the overhead, the thrust)
		model.sword2_cut_r = r
		_start2("slash", 0, SwordMoves.SLASH_LEN)
		u2 = SwordMoves.SLASH_HOLD * k2
	if log_on:
		LogBatch.out("SWORD dual cut %.0f deg: %s" % [r, "LEFT" if r > 1.0 and r < 179.0 else ("RIGHT" if r < -1.0 and r > -179.0 else "BOTH")])


## The second sword's tick (before the first's: it runs even while the first is put away).
func _update2(dt: float) -> void:
	if not model.sword2_held:
		return
	if not player.alive or player.phase != "mech" or player.part_ratio("l_arm") <= 0.0:
		MechV3.hold_sword2(model, false)
		act2 = ""
		_push2()
		return
	if vr != null:
		vr.tick2(dt)
		return
	var live := player.input_enabled and not chord_held() and not pintles_out() and not player.haul
	var l_down := false  # (dual: the swords answer LMB / RMB together, through the first's input: _dual_release)
	var l_held := live and Input.is_action_pressed("fire_l")
	if l_down:
		_press2_ms = Time.get_ticks_msec() - DRAG_PRE_MS
	var noe := model.stance > 0.7
	if player.pivot_t >= 0.0 and not noe and (not PilotMech.PIROUETTE or (player.pivot_turn < 4.0 and blend_btn())) and act2 != "arc" and act2 != "levi" and act2 != "drill" and act2 != "saw" and act2 != "draw" and act2 != "sheathe" and act2 != "scrape" and player.pivot_t < player.pivot_len * 0.5:
		var spin2 := player.pivot_turn > 4.0
		_start2("arc", int(signf(player.pivot_dir)) * ((2 if spin2 else 1) + (2 if _arc_high() else 0)), player.pivot_len)  # (mirrored: out on the left)
		u2 = player.pivot_t / player.pivot_len
	match act2:
		"draw":
			u2 += dt / _len2
			if u2 >= 1.0:
				_start2("", 0, SwordMoves.RETURN_LEN)
		"sheathe":
			u2 += dt / _len2
			if u2 >= 1.0:
				MechV3.hold_sword2(model, false)
				act2 = ""
				u2 = 1.0
				# (5 + LMB put the left one away, the right still out: both hands on it again)
				if drawn and act != "sheathe" and model.sword_one_hand and (hand_empty(0) or unarmed) and player.part_ratio("l_arm") > 0.0 and player.part_ratio("r_arm") > 0.0:
					_set_grip(false)
		"ready":
			u2 = minf(u2 + dt / _len2, 1.0)
			_held_t2 += dt
			model.sword2_cut_r = _drag_r2()
			if false:
				pass
			elif false:
				var heavy := true
				model.sword2_cut_r = _drag_r2()
				var k := clampf(u2, 0.0, 1.0)
				_start2("slash", 0 if heavy else 1, SwordMoves.SLASH_LEN if heavy else QUICK_LEN)
				u2 = SwordMoves.SLASH_HOLD * (k if heavy else 0.7)
				if log_on:
					LogBatch.out("SWORD2 %s cut at %.2f: %.0f deg" % ["heavy" if heavy else "quick", _t, model.sword2_cut_r])
		"parry":
			u2 = minf(u2 + dt / _len2, 1.0)
		"guard":
			u2 = minf(u2 + dt / _len2, 1.0)
		"arc":
			u2 = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 else 1.0
			if u2 >= 1.0:
				_start2("", 0, SwordMoves.RETURN_LEN)
		"slash":
			var u0 := u2
			u2 += dt / _len2
			if _ch_ok and CHAMBER:  # (THE CHAMBERED BLADE: the second sword held with the first, the first's tick lets both go)
				u2 = minf(u2, SwordMoves.SLASH_CUT.x - CHAMBER_BACK - 0.02)
			if u0 < SwordMoves.SLASH_CUT.x and u2 >= SwordMoves.SLASH_CUT.x:
				player.jolt.emit(0.32)
				_sfx("sword_swing", 1.0)
				_servo(-3.0)
			if u2 >= 1.0:
				if _return_cut and act == "guard":
					_start2("guard", 0, 0.2)
				else:
					_start2("", 0, SwordMoves.RETURN_LEN)
		"ground":  # (THE GROUND SWORD STYLE: run by _ground_tick with the first)
			pass
		"drill", "saw":  # (the drill / buzzsaw: in step with the first)
			if absi(vari2) == SwordMoves.BLEND_VAR:
				u2 = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 and player.blend else 1.0
			else:
				u2 += dt / _len2
			if u2 >= 1.0:
				_start2("", 0, 0.2 if noe else SwordMoves.RETURN_LEN)
		"levi":  # (the twin-blade spin: in step with the turn, as the first)
			u2 = player.pivot_t / player.pivot_len if player.pivot_t >= 0.0 else 1.0
			if u2 >= 1.0 and act != "levi":  # (held with the first's flick: LEVI_HOLD)
				_start2("", 0, 0.2 if noe else SwordMoves.RETURN_LEN)
		"flourish":  # (the flourish's second twirl, a beat behind: _flourish)
			u2 += dt / _len2
			if u2 >= 1.0:
				_start2("", 0, SwordMoves.RETURN_LEN)
		"sweep":  # (dual, NOE: the left sword's drive-by sweep, as the first's on its own side)
			u2 += dt / _len2
			if u2 >= 1.0 or not noe:
				_sweep_cd2 = SWEEP_GAP
				_start2("", 0, 0.12 if noe else SwordMoves.RETURN_LEN)
		"scrape":
			u2 += dt / _len2
			if u2 >= SCRAPE_KILL and _scrape2_k >= 0:
				_scrape2_kill()
			if u2 >= 1.0:
				_start2("", 0, SwordMoves.RETURN_LEN)
		_:
			u2 = minf(u2 + dt / _len2, 1.0)
			if noe:
				# (braced out on the left in NOE; LMB held: pointing down, NOE_OUT_DEFAULT as the first's)
				l_held = live and Input.is_action_pressed("fire_l")
				var want := SwordMoves.BRACE_UP if NOE_OUT_DEFAULT != l_held else 0
				if want != model.sword2_brace:
					model.sword2_brace = want
					_start2("", 0, 0.3)
				elif NOE_SWEEP and act2 == "" and _sweep_cd2 <= 0.0 and _sweep_due(true):
					_start2("sweep", 0, SWEEP_LEN)
					sweeps += 1
					_sfx("sword_swing", -4.0)
					if log_on:
						LogBatch.out("SWORD SWEEP2 left %s at %.2f, %.0f m/s" % ["out" if model.sword2_brace & 2 else "down", _t, player.vel.length()])
			elif l_down:
				_held_t2 = 0.0
				_want_cut2 = false
				model.sword2_cut_r = _drag_r2()
				_start2("ready", 0, SwordMoves.READY_IN)
				_servo(-6.0)
	_push2()
	if not SwordGround.Chain.active(model):_cut2()


## The left sword's cut's way (SwordMoves.drag_keys' r) from the drag, M&B as the right's; mirrored, since its
## moves are the right hand's turned into the left's.
func _drag_r2() -> float:
	var d := _test_drag if _test_drag.is_finite() else player.mouse_drag(_press2_ms)
	if d.length() < DRAG_MIN:
		return 0.0
	if not DRAG_INVERT:
		d = -d
	var r := snappedf(rad_to_deg(atan2(d.x, -d.y)), 90.0)
	if absf(r) == 90.0:
		r = signf(r) * SIDE_CUT
	return -r if absf(r) < 179.0 else r


func _edge2() -> float:
	if vr != null and act2 == "slash":
		return vr.dmg(0)
	if chambered and (act2 == "ground" or act2 == "slash"):
		return _ch_dmg()
	match act2:
		"levi":
			return (ARC_DMG if _levi_ground else KILL_DMG) if u2 >= 0.08 and u2 <= 0.92 else 0.0
		"drill", "saw":
			return KILL_DMG if SwordMoves.drill_stroke(vari2, u2, true, true) != 0 else 0.0
		"sweep":
			return KILL_DMG if u2 >= SWEEP_LIVE.x and u2 <= SWEEP_LIVE.y else 0.0
		"arc":
			return ARC_DMG if u2 >= SwordMoves.ARC_IN * 0.6 else 0.0
		"ground":
			if vari2<=SwordGround.FIN:return SwordGround.Chain.damage(model,vari2,u2)
			if SwordGround.is_step(vari2):
				return 0.0
			return SwordGround.DMG[clampi(vari2, 0, SwordGround.DMG.size() - 1)] if SwordGround.live_now(model, vari2, u2) else 0.0
		"slash":
			var dmg := SLASH_DMG if vari2 == 0 else QUICK_DMG
			if CLICK_COMBO:
				dmg = COMBO_DMG[clampi(vari2, 0, COMBO_N - 1)]
			return dmg if u2 >= SwordMoves.SLASH_CUT.x - 0.02 and u2 <= SwordMoves.SLASH_CUT.y + 0.06 else 0.0
		"":
			if model.stance > 0.7:
				var sp := player.vel.length()
				return 0.0 if sp < BRACE_MIN else BRACE_DMG * clampf(sp / BRACE_FULL, 0.4, 1.6)
	return 0.0


## Dual: the idle sword on the clinger's side scrapes it off (the left's for one on the left).
func _dual_scrape() -> void:
	var sw = Game.swarm
	if sw == null:
		return
	if act2 == "scrape" or act == "scrape":
		return  # (one sword at a time on the hull)
	var list := _cling_parts()
	var k := -1
	for j in range(list.size() - 1, -1, -1):
		var part := int(list[j])
		if part >= 0 and part < Swarm.CLING_PARTS.size() and String(Swarm.CLING_PARTS[part]).ends_with("_jump"):
			continue
		k = j
		break
	if k < 0:
		return
	var inv := model.torso.global_transform.affine_inverse()
	var spot := Vector3(1.2, 2.6, -1.2)
	if k < model._clingers.size():
		spot = inv * model._clingers[k].global_position
	if spot.x < 0.0 and act2 == "":
		_scrape2_k = k
		model.sword2_scrape = Vector3(-spot.x, spot.y, spot.z)  # (its moves are mirrored: the spot given as the right's)
		_start2("scrape", 0, SCRAPE_LEN_1H)
		_sfx("sword_swing", -2.0)
		if log_on:
			LogBatch.out("SWORD2 scrape #%d at %.2f" % [k, _t])
	elif act == "":
		_scrape_start()


func _scrape2_kill() -> void:
	var sw = Game.swarm
	var k := _scrape2_k
	_scrape2_k = -1
	if sw == null:
		return
	var s := model.sword2_scrape
	var at := model.torso.global_transform * Vector3(-s.x, s.y, s.z) + Game.origin
	if main.has_method("self_cleared"):
		main.self_cleared()
	var land := Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	if not sw.kill_latched(player.slot, k, land):
		return
	scrapes += 1
	if Game.gore != null:
		Game.gore.burst(at, 1.2, Color(0.55, 0.06, 0.05), 14)
		Game.gore.blood(land, 1.4)
	_sfx("sword_cut", 1.0)
	player.jolt.emit(0.45)
	if log_on:
		LogBatch.out("SWORD2 scraped one off at %.2f (latched now %d)" % [_t, int(player.latched)])


## The second sword's sweep against the BETA (dual swords): _cut's, on its own blade, last tick and hits.
func _cut2() -> void:
	var b := model.sword2_blade() if vr == null else vr.blade(0)
	if b.size() < 3:
		_prev2 = PackedVector3Array()
		return
	for i in 3:
		b[i] += Game.origin
	var dmg := _edge2()
	var sw = Game.swarm
	if dmg > 0.0 and _prev2.size() == 3 and not HeavyLaser.all.is_empty() and HeavyLaser.sword_cut_all(b[0], b[2], _prev2[0], _prev2[2], _kills(act2)):
		pass  # (the cut lands in the check; no toast: it's seen)
	if dmg > 0.0 and _prev2.size() == 3 and not FortClass.all.is_empty() and FortClass.sword_cut_all(b[0], b[2], _prev2[0], _prev2[2], _kills(act2)):
		pass  # (the cut lands in the check; no toast: it's seen)
	if dmg > 0.0 and _prev2.size() == 3 and WoodTargets.live != null:
		_cut_boards(b, _prev2, dmg, _hits if _blending() else _hits2, act2 != "")
	if _blending():
		if dmg > 0.0 and sw != null:
			_blend_cut(sw, b, _prev2, u2)
	elif dmg > 0.0 and _prev2.size() == 3 and sw != null:
		var mid: Vector3 = (b[1] + _prev2[1]) * 0.5
		var reach := (b[2] - b[0]).length() + (b[2] - _prev2[2]).length() + 16.0
		var wide := reach() * (SWEEP_REACH - 1.0) if act2 == "sweep" or act2 == "levi" or act2 == "drill" or act2 == "saw" else 0.0  # (the sweep's and the spin's generous hitbox)
		reach += wide + HIT_PAD
		for c in _about(mid, reach):
			var id := int(c["id"])
			if _hits2.has(id) and (not chambered and act2 != "" or _t - float(_hits2[id]) < BRACE_REHIT or chambered and _ch_slow()):
				continue
			var kind := String(Swarm.bkind(c))
			var kd: Dictionary = Swarm.KINDS.get(kind, {})
			var h := float(kd.get("h", 3.0))
			var r := float(kd.get("r", 3.0)) * 0.85
			var ctr: Vector3 = Swarm.bpos(c) + Vector3(0, h * 0.5, 0)
			var near := _closest(ctr, b, _prev2)
			var reach_r := r + 0.7 + (maxf(h * 0.5 - r, 0.0) if kind != "destroyer" else 4.0) + wide + HIT_PAD
			if ctr.distance_to(near) > reach_r:
				continue
			_hits2[id] = _t
			var way := (b[2] - _prev2[2])
			way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
			var alive0 := bool(Swarm.balive(c))
			sw.hit_cause = Swarm.CAUSE_AP  # (split open: the blade's cut)
			var d2 := dmg * (SWEEP_BIG if act2 == "sweep" and kind == "destroyer" else 1.0)
			sw.blade_hit(c, d2 if chambered and _ch_slow() else SwordCqb.vs(kind, d2, blade_bits(model)), way, player.slot, near, blade_bits(model))
			chamber_hits += 1 if chambered else 0
			hits += 1
			var killed := alive0 and not bool(Swarm.balive(c))
			kills += 1 if killed else 0
			_sfx("sword_cut", 0.0)
			var big := kind == "destroyer" or kind == "grappler"
			_hit_jolt(big)
			_stop = 0.11 if big else 0.07
			_chain_contact()
			model.sword_kick = maxf(model.sword_kick, 0.35 if big else 0.12)
			if log_on:
				LogBatch.out("SWORD HIT %s #%d dmg %.1f %s (%s) at %.2f: %.1f m off, the blade's nearest %.1f m from it (tip %.1f m from me)" % [kind, id, dmg, "KILL" if killed else "", act2 if act2 != "" else "brace", _t,
					(ctr - player.pos).length(), ctr.distance_to(near), (b[2] - player.pos).length()])
				var rel: Vector3 = player.basis().inverse() * (ctr - player.pos)
				LogBatch.out("   bearing %+.0f deg (+ right of the nose)" % rad_to_deg(atan2(rel.x, -rel.z)))
	if dmg > 0.0 and _prev2.size() == 3:
		_cut_world(b, _prev2, dmg)
	_prev2 = b




## The point nearest p on the blade's sweep: the blade now, the blade last tick and halfway, and the
## tip's and the forte's paths between.
func _closest(p: Vector3, b: PackedVector3Array, a: PackedVector3Array) -> Vector3:
	var best := b[2]
	var bd := INF
	var segs := []
	if a.size() == 3:
		var m := PackedVector3Array([a[0].lerp(b[0], 0.5), a[1].lerp(b[1], 0.5), a[2].lerp(b[2], 0.5)])
		for line in [b, a, m]:
			segs.append([line[0], line[1]])
			segs.append([line[1], line[2]])
		segs.append([a[2], b[2]])
		segs.append([a[1], b[1]])
		segs.append([a[0], b[0]])
	else:
		segs = [[b[0], b[1]], [b[1], b[2]]]
	for s in segs:
		var q := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## Catch an incoming prow on a high guard. On the ground the legs dig in.
## In jump mode opposing momentum buys an immediate reduction and thrust
## against the charge adds braking for as long as the pilot keeps pushing.
const RAM_FRONT := 0.60
const RAM_PULSE := 0.22
const RAM_THRUST := 1.55
var _ram_id := -1
var ram_by := {}  # the Destroyer-class caught (the surface's own record, or TunnelSwarm.rammers')
var _ram_dir := Vector3.ZERO
var _ram_plan := Vector2.ZERO
var _ram_age := 0.0
var _ram_work := 0.0
var _ram_air := false
var _ram_shield := false
var _ram_plate := false
var _ram_recoil_v := 0.0
var _ram_power := 0.0
var _ram_next := 0.0


static func brake_plan(speed: float, dual: bool, air := false, incoming := 0.0) -> Vector2:
	var v := clampf(speed, 0.0, 70.0)
	if air:
		var carry := v * (0.92 if dual else 0.86)
		carry -= minf(carry * 0.75, clampf(incoming, 0.0, 65.0) * 0.55)
		return Vector2(carry, 0.36 + carry * (0.022 if dual else 0.020))
	return Vector2(v * (0.80 if dual else 0.70), 0.32 + v * (0.013 if dual else 0.011))


func _braced(shielded: bool) -> bool:
	if shielded:
		return player.phase == "mech" and player.alive and not player.downed and not player.pinned \
				and not player.noe and not player.haf and model.shield_fitted and model.shield_block \
				and not model.shield_broken and main.shield != null and main.shield.blocking
	return drawn and player.phase == "mech" and player.alive and not player.downed and not player.pinned \
			and not player.noe and not player.haf and model.stance < 0.3 and not player.legless() \
			and (model.sword2_held or not model.sword_one_hand) and player.part_ratio("l_arm") > 0.0 and player.part_ratio("r_arm") > 0.0 \
			and (act == "guard" or (act == "parry" and u >= SwordMoves.PARRY_RISE)) \
			and ((player.input_enabled and Input.is_action_pressed("fire_r") and not chord_held() and not pintles_out()) or bool(player.auto.get("guard", false)))


## Anticipate the prow by just enough time to move the support hand past
## the guard. This is visual only. Only actual contact starts the brake.
func _half_guard_tick(dt: float) -> void:
	var two := not model.sword_one_hand and not model.sword2_held and model.sword_hand == 1
	var caught := _ram_id >= 0 and not _ram_shield
	var ready := false
	if two and _braced(false):
		if caught:
			ready = model.ram_load > 0.18
		elif Game.swarm != null and player._dimp_t <= 0.0:
			var incoming: Dictionary = Game.swarm.destroyer_charge_on(player.pos, 0.85)
			if not incoming.is_empty() and not incoming.wind:
				var rel: Vector3 = incoming.pos - player.pos
				var along := rel.slide(Vector3.UP)
				var closing := float(incoming.v) + player.vel.dot(along.normalized())
				ready = rel.y > -DestroyerImpact.TOP_Y and absf(rel.y) < 18.0 and closing > 0.0 \
						and along.length() < 20.0 + 0.28 * closing and player.flat_forward().dot(along.normalized()) >= RAM_FRONT
	model.half_guard = move_toward(model.half_guard, 1.0 if ready else 0.0, dt / (0.10 if caught and ready else 0.22))


func _brace_power() -> float:
	# PilotMech.step has already paid for this tick's thrust (fuel and heat).
	# Only the horizontal component directed into the prow counts.
	if not _ram_air:
		return 0.0
	if player.grounded and not player.hover:
		return 0.32  # settling onto the legs while riding a charge
	if player.units_cut or player.propellant <= 0.0 or not (player.hover or player.jets_lit):
		return 0.0
	var burn := player.thrust_local.slide(Vector3.UP).limit_length(1.0).rotated(Vector3.UP, player.yaw)
	var output := player.thrust_factor() * (0.6 if player.overheated else (1.3 if player.boosting else 1.0))
	return snappedf(maxf(0.0, burn.dot(-_ram_dir)) * output, 0.05)


func brace_ram(part: String, shielded := false, plated := false) -> bool:
	var sw = Game.swarm
	if sw == null or player._dimp_t > 0.0 or _ram_id >= 0 or player.iframed() or not _braced(shielded):
		return false
	var token := part.get_slice(",", 4) if part.count(",") >= 4 else ""
	var id := -1
	var c := {}
	if token.is_valid_int():
		id = int(token)
		if id < 0 or id >= sw.creatures.size():
			return false
		c = sw.creatures[id]
	else:  # (the Hive's tunnels': its blow doesn't name it, the nearest one is it)
		for r in TunnelSwarm.rammers(player.pos):
			if c.is_empty() or Swarm.bpos(r).distance_squared_to(player.pos) < Swarm.bpos(c).distance_squared_to(player.pos):
				c = r
		if c.is_empty():
			return false
		id = int(c["tun"])
	var tun := c.has("tun")
	if not Swarm.balive(c) or Swarm.bkind(c) != "destroyer":
		return false
	var to := (Swarm.bpos(c) - player.pos).slide(Vector3.UP)
	var path := Vector3(-sin(Swarm.byaw(c)), 0.0, -cos(Swarm.byaw(c)))
	var face := player.flat_forward()
	if to.length() > 40.0 or face.dot(to.normalized()) < (ShieldBlock.FRONT_COS if shielded else RAM_FRONT) \
			or path.dot(-to.normalized()) < 0.55 or face.dot(-path) < (ShieldBlock.FRONT_COS if shielded else 0.4):
		return false
	if player.pos.y - Swarm.bpos(c).y >= DestroyerImpact.TOP_Y:
		return false
	var speed := float(Swarm.bv_or(c, c.get("pvs", 0.0)))
	var air := player.hover or not player.grounded
	# Body contact may already have bounced the machine. Use its pre-bounce speed.
	var incoming := part.get_slice(",", 5).to_float() if part.count(",") >= 5 else -player.vel.dot(path)
	var dual := not shielded and model.sword2_held
	if speed < DestroyerImpact.STILL_V or (not plated and not tun and not sw.sword_brake(id, player.slot, dual, false, air, incoming)):
		return false
	_ram_id = id
	ram_by = c
	_ram_dir = path
	_ram_air = air
	_ram_power = 0.0
	_ram_shield = shielded
	_ram_plate = plated
	_ram_plan = brake_plan(speed, dual, air, incoming)
	# Body collision starts inside arm's reach. Give the pilot a short
	# recoil relative to the prow so the guard has room to extend.
	_ram_recoil_v = minf(_ram_plan.x * 0.40, maxf(0.0, 23.0 - to.length()) * 5.0)
	if air:
		_ram_recoil_v *= 0.5  # the upper crest recedes from the guard
	if plated:
		_ram_recoil_v = 0.0
		_ram_plan.x *= 0.68  # the destroyed attacker can no longer push
		_ram_plan.y *= 0.8
	_ram_age = 0.0
	_ram_work = 0.0
	_ram_next = 0.0
	player._hd_abort()
	_sfx("sword_clang", 6.0)
	_say("BRACED")
	_brace_tick(0.0)
	return true


func _brace_tick(dt: float) -> void:
	var sw = Game.swarm
	_ram_age += dt
	var free := _ram_plate or ram_by.has("tun")  # (nothing of the surface's to hold back: dead, or stopped by its own blow)
	if sw == null or (not free and _ram_id >= sw.creatures.size()) or not _braced(_ram_shield) or player.hd_phase != HardDash.PHASE_NONE \
			or player.flat_forward().dot(-_ram_dir) < (ShieldBlock.FRONT_COS if _ram_shield else 0.4) \
			or (not free and (not Swarm.balive(sw.creatures[_ram_id]) \
			or player.pos.y - Swarm.bpos(sw.creatures[_ram_id]).y >= DestroyerImpact.TOP_Y)):
		if sw != null and not free:
			sw.sword_brake(_ram_id, player.slot, false, true)
		_ram_id = -1
		model.ram_load = 0.0
		return
	var power := _brace_power()
	if power != _ram_power:
		_ram_power = power
		if not free:
			sw.sword_push(_ram_id, player.slot, power)
	var rate := 1.0 + RAM_THRUST * power
	_ram_work += dt * rate
	var left := maxf(0.0, 1.0 - _ram_work / _ram_plan.y)
	# Animate the impact on both the native and scripted rigs, including the
	# short recoil after a plate has already killed the attacker.
	model.ram_load = left
	model.ram_time = _ram_age
	model.ram_drive = power
	model.ram_shield = _ram_shield
	var recoil := _ram_recoil_v * (1.0 - smoothstep(0.0, 0.40, _ram_age)) * smoothstep(0.0, 0.5, left)
	var push := _ram_dir * (_ram_plan.x * left + recoil)
	player.vel = Vector3(push.x, player.vel.y, push.z)
	player.skidding = player.grounded and not player.hover and push.length_squared() > 4.0
	if player.skidding:
		player.hop_crouch = maxf(player.hop_crouch, 0.85 * left)
	player._dimp_t = maxf(player._dimp_t, 0.15)
	if left <= 0.0:
		_ram_id = -1
		return
	# Fixed pulses, independent of frame rate. Damage falls with momentum.
	while _ram_next <= _ram_age:
		var pulse_work := _ram_work - (_ram_age - _ram_next) * rate
		var force := (_ram_plan.x / (52.0 if _ram_air else 40.0)) * (1.0 - pulse_work / _ram_plan.y)
		_ram_next += RAM_PULSE
		if not _ram_shield:
			for arm in ["l_arm", "r_arm"]:
				player.take_damage(arm, 2.0 * force, "DESTROYER-CLASS")
			_block_sparks(8)
		player.jolt.emit(0.8 * force)


## A blow coming in (main._on_player_hit): what's left of it after the blade. A parry in its window
## turns a melee blow aside whole. Holding guard reduces the damage after the catch.
func defend(kind: String, amount: float) -> float:
	if kind == "destroyer" and TunnelSwarm.live != null and (player._dimp_t > 0.0 or brace_ram("")):
		return 0.0  # (a tunnel Destroyer-class: caught on the guard or the parry as a surface one's ram is, or the collision just caught)
	if not drawn or not (kind in MELEE):
		return amount
	var win := PARRY_WIN_DUAL if model.sword2_held else PARRY_WIN  # (dual: the weaker parry, a tighter window)
	if Reaver.striking != null:  # (THE REAVER's blows: its own windows)
		win.y = (Reaver.PARRY_DUAL if model.sword2_held else Reaver.PARRY_TWO) / SwordMoves.PARRY_LEN
	if act == "parry" and u >= win.x and u <= win.y:
		parries += 1
		_sfx("sword_clang", 4.0)
		player.jolt.emit(0.9)
		model.sword_kick = 1.0  # (the clash: the blade knocked back)
		if kind == "tsf_sword" and duel != null:
			duel.parried_by_player()
		if model.sword2_held:
			_queue_return()
		elif kind == "tsf_sword":
			counter_t = PARRY_STUN
			_say("PARRIED   COUNTER!")
		else:
			_throw_back(kind)
		_block_sparks(18)
		if log_on:
			LogBatch.out("SWORD PARRY %s (%.0f) at %.2f u %.2f" % [kind, amount, _t, u])
		return 0.0
	if act == "guard" or act == "parry":
		var take := DUAL_GUARD_TAKE if model.sword2_held else GUARD_TAKE
		_sfx("sword_clang", -2.0)
		model.sword_kick = maxf(model.sword_kick, 0.6)
		_block_sparks(10)
		player.jolt.emit(0.5)
		if log_on:
			LogBatch.out("SWORD GUARD %s %.0f -> %.0f at %.2f" % [kind, amount, amount * take, _t])
		return amount * take
	if kind.begins_with("grappler") and _deflect_open():
		deflects += 1
		_sfx("sword_clang", 5.0)
		player.jolt.emit(0.8)
		model.sword_kick = maxf(model.sword_kick, 0.7)
		_block_sparks(20)
		_throw_back(kind)  # (staggered, the counter window open: the next cut's the finisher)
		_say("DEFLECTED!")
		if log_on:
			LogBatch.out("SWORD DEFLECT %s (%.0f) at %.2f (%s u %.2f)" % [kind, amount, _t, act, u])
		return 0.0  # (the cut goes on: it isn't knocked away as a riposte's is)
	if CLICK_COMBO and _riposte_open():
		ripostes += 1
		_sfx("sword_clang", 6.0)
		player.jolt.emit(1.0)
		model.sword_kick = 1.0
		_block_sparks(24)
		if kind == "tsf_sword":
			if duel != null:
				duel.parried_by_player()
			counter_t = PARRY_STUN
		else:
			_throw_back(kind)
		_say("RIPOSTE!")
		# (both blows turned aside: the cut knocked away with it, back to the guard)
		_start("", 0, SwordMoves.RETURN_LEN)
		if model.sword2_held and (act2 == "slash" or act2 == "ground"):
			_start2("", 0, SwordMoves.RETURN_LEN)
		_queued = false
		_next = COMBO_N - 1
		_g_n = SwordGround.FIN
		if log_on:
			LogBatch.out("SWORD RIPOSTE %s (%.0f) at %.2f" % [kind, amount, _t])
		return 0.0
	return amount


## A Tank-class leaping onto the machine (Swarm._latch_on, before it takes hold): met by the blade if a
## parry's window is open (turned aside: cut down in the air) or a cut / the arc is going through.
## True: it never lands.
## The host: is that human's blade (a RemotePilot's model, its sword state as sent) parrying or cutting now? (Swarm._latch_on)
static func remote_meets(rp) -> bool:
	var mo = rp.get("model")
	if mo == null or not (mo is MechModel) or not mo.sword_held or rp.get("phase") != "mech" or bool(rp.get("downed")) or bool(rp.get("pinned")):
		return false
	var win := PARRY_WIN_DUAL if mo.sword2_held else PARRY_WIN
	if mo.sword_act == "parry" and mo.sword_u >= win.x and mo.sword_u <= win.y:
		return true
	return mo._cut_live(String(mo.sword_act), float(mo.sword_u))


func meet_leap(c: Dictionary, at: Vector3) -> bool:
	if not drawn or player.downed or player.pinned:
		return false
	var win := PARRY_WIN_DUAL if model.sword2_held else PARRY_WIN
	var parry := act == "parry" and u >= win.x and u <= win.y
	var cutting := _edge() > 0.0 and act != "" and act != "guard"
	if _blending() and model.sword2_held:
		cutting = cutting or _edge2() > 0.0
	if not parry and not cutting:
		return false
	var sw = Game.swarm
	var away := Swarm.bpos(c) - player.pos
	away.y = 0.0
	sw.hit_cause = Swarm.CAUSE_AP
	sw.hit(c, 10.0, -away.normalized() if away.length_squared() > 0.01 else -player.basis().z, player.slot, at)
	hits += 1
	kills += 1 if not bool(Swarm.balive(c)) else 0
	if parry:
		parries += 1
		if model.sword2_held:
			_queue_return()
	_sfx("sword_clang" if parry else "sword_cut", 3.0)
	player.jolt.emit(0.7)
	if log_on:
		LogBatch.out("SWORD MEETS LEAP %s #%d (%s) at %.2f" % [Swarm.bkind(c), int(c["id"]), "parry" if parry else act, _t])
	return true


## THE SPIN'S ARC TRAIL (the Developer 2026-11-19: "make it look a bit cooler"): a bright ribbon left behind each blade
## from the forte to the tip through the spin, the drill and the buzzsaw, fading over TRAIL_KEEP s. Additive, kept dim
## (the glow pass whites out anything brighter).
const TRAIL_KEEP := 0.22
const TRAIL_COL := Color(0.55, 0.85, 1.0)
const TRAIL_BRIGHT := 0.55
var _trail_mi: MeshInstance3D
var _trail_im: ImmediateMesh
var _trail_pts: Array = [[], []]  # per blade: [time, forte, tip] (the model's space, as drawn)


func _trail_tick() -> void:
	var on := act == "levi" or act == "drill" or act == "saw"
	if not on and _trail_pts[0].is_empty() and _trail_pts[1].is_empty():
		return
	if _trail_mi == null:
		_trail_im = ImmediateMesh.new()
		_trail_mi = MeshInstance3D.new()
		_trail_mi.mesh = _trail_im
		_trail_mi.top_level = true
		_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_trail_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_trail_mi.material_override = m
		model.get_parent().add_child(_trail_mi)
	_trail_mi.global_transform = Transform3D.IDENTITY
	var blades := [model.sword_blade(), model.sword2_blade() if model.sword2_held else PackedVector3Array()]
	var dual_vault := _blending() and model.sword2_held
	for i in 2:
		var pts: Array = _trail_pts[i]
		var bl: PackedVector3Array = blades[i]
		var live := on
		if dual_vault:
			live = SwordMoves.drill_stroke(vari, player.pivot_t / player.pivot_len, true, i == 1) != 0
		if live and bl.size() == 3:
			pts.append([_t, bl[0].lerp(bl[2], 0.15), bl[2]])
		while not pts.is_empty() and _t - float(pts[0][0]) > TRAIL_KEEP:
			pts.pop_front()
	_trail_im.clear_surfaces()
	for i in 2:
		var pts: Array = _trail_pts[i]
		if pts.size() < 2:
			continue
		_trail_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p in pts:
			var k := 1.0 - (_t - float(p[0])) / TRAIL_KEEP
			var c := TRAIL_COL * (TRAIL_BRIGHT * k * k)
			_trail_im.surface_set_color(Color(c.r * 0.35, c.g * 0.35, c.b * 0.35, k))  # (dimmer by the forte, bright at the tip)
			_trail_im.surface_add_vertex(p[1])
			_trail_im.surface_set_color(Color(c.r, c.g, c.b, k))
			_trail_im.surface_add_vertex(p[2])
		_trail_im.surface_end()


## The spin on the legs: a ring of dust thrown up round the feet (the Developer 2026-11-19).
func _dust_ring() -> void:
	var g = Game.gore
	if g == null:
		return
	for k in 14:
		var a := TAU * float(k) / 14.0
		var at := player.pos + Vector3(cos(a), 0.0, sin(a)) * randf_range(6.0, 10.0)
		at.y = Terrain.height(at.x, at.z) + 0.5
		g.dust(at, randf_range(3.5, 5.0))


## Sparks off the blade where a blow met it (its middle and the forte), flung out ahead.
func _block_sparks(n: int) -> void:
	var g = Game.gore
	var b := model.sword_blade()
	if g == null or b.size() < 3:
		return
	var fwd := -player.basis().z
	for k in n:
		var at: Vector3 = b[0].lerp(b[2], randf_range(0.2, 0.7)) + Game.origin
		g.spark(at, (fwd + Vector3(randf_range(-0.8, 0.8), randf_range(-0.2, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(8.0, 22.0))


## The parried attacker (the nearest of that kind in front, within reach): stunned, its counter window open.
func _throw_back(kind: String) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var want := "grappler" if kind.begins_with("grappler") else ("tank" if kind == "ram_tank" else ("warrior" if kind == "warrior" else ""))
	var best := {}
	var bd := 40.0
	for c in sw.near(player.pos, 40.0) + TunnelSwarm.bodies(player.pos, 40.0):
		if want != "" and String(Swarm.bkind(c)) != want:
			continue
		var d := Swarm.bpos(c).distance_to(player.pos)
		if d < bd:
			bd = d
			best = c
	if not best.is_empty():
		var away := (Swarm.bpos(best) - player.pos)
		away.y = 0.0
		var st := PARRY_STUN_G if String(Swarm.bkind_or(best, "")) == "grappler" else PARRY_STUN
		sw.parry_stun(best, player.pos, st)
		counter_t = st
		_say("PARRIED   COUNTER!")


## The sword's state for the network (PilotMech.pack_state): drawn, the move, its variant and count
## in one exact small integer (a half holds up to 2048 exactly).
## Sheathed: 2 the left rifle on its hip, 4 the right's. Drawn (bit 1): the move, its variant and count
## (the rifles are both away then). Under 2048: exact in a half.
## (NET_PROTOCOL 61: drawn, +1024 the OTHER hand's rifle is in it: a sword and a gun, one-handed; the others'
## screens put that hand's rifle in hand, the rest on the hips. 2047 at most: still exact in a half.)
func code() -> int:
	if not drawn:
		return (2 if model.holster_arm[0] else 0) + (4 if model.holster_arm[1] else 0)
	if act == "saw":  # (as "parry" with variant -2: decode; its way rides on the second sword's, else left)
		return 1 + 2 * ACTS.find("parry") + 16 * (-2 + 2) + 128 * (seq & 3) + _net_bits()
	if act == "drill" and absi(vari) == SwordMoves.BLEND_VAR:  # (the blender: as "guard" with variant +-1, its own being 0: decode)
		return 1 + 2 * ACTS.find("guard") + 16 * ((1 if vari > 0 else -1) + 2) + 128 * (seq & 3) + _net_bits()
	if act == "drill":  # (as "parry" with variant 1 (a left turn) or 2 (a right one): decode)
		return 1 + 2 * ACTS.find("parry") + 16 * ((1 if vari > 0 else 2) + 2) + 128 * (seq & 3) + _net_bits()
	if act == "levi":  # (as "parry" with variant 5 (a left turn) or -1 (a right one): decode)
		return 1 + 2 * ACTS.find("parry") + 16 * ((5 if vari > 0 else -1) + 2) + 128 * (seq & 3) + _net_bits()
	if act == "flourish":  # (as "parry" with its variant + 3 (the parry's own is 0): decode)
		return 1 + 2 * ACTS.find("parry") + 16 * (vari + 5) + 128 * (seq & 3) + _net_bits()
	if act == "plunge":  # (NET_PROTOCOL 97: as "guard" with variant -2: decode)
		return 1 + 2 * ACTS.find("guard") + 16 * (-2 + 2) + 128 * (seq & 3) + _net_bits()
	if act == "sweep":  # (NOE's sweep: as "guard" with the brace + 2 for its variant (guard's own is 0): decode)
		return 1 + 2 * ACTS.find("guard") + 16 * (vari + 4) + 128 * (seq & 3) + _net_bits()
	if act == "ground":  # (NET_PROTOCOL 100, THE GROUND SWORD STYLE: the cuts and the thrust (SwordGround 0..7) as "ready" (the old
		# wind-up's, never sent since the click combo) with the move for its variant; the steps (8..11) as "scrape" with 1..4: decode)
		if vari < SwordGround.STEP:
			return 1 + 2 * ACTS.find("ready") + 16 * clampi(vari, 0, 7) + 128 * (seq & 3) + _net_bits()
		return 1 + 2 * ACTS.find("scrape") + 16 * (clampi(vari - SwordGround.STEP, 0, 3) + 1 + 2) + 128 * (seq & 3) + _net_bits()
	if act == "slash" and _lunge_k >= 0:  # (a dash's lunge: LUNGE_NET)
		return 1 + 2 * ACTS.find("slash") + 16 * (LUNGE_NET[_lunge_k] + 2) + 128 * (seq & 3) + _net_bits()
	if act == "arc":  # (the pivot / spin cut, variant +-1..4: as "draw" (a left turn) or "sheathe" (a right one) with 1..4, their own
		# variant being 0: decode. It had no code of its own (ACTS has no "arc"): others saw a ground cut, docs/MP_AUDIT.md 2)
		return 1 + 2 * ACTS.find("draw" if vari > 0 else "sheathe") + 16 * (clampi(absi(vari), 1, 4) + 2) + 128 * (seq & 3) + _net_bits()
	return 1 + 2 * ACTS.find(act) + 16 * ((brace if act == "" else vari) + 2) + 128 * (seq & 3) + _net_bits()  # (at rest: the NOE brace)


const GUN_OTHER := 1024
## (NET_PROTOCOL 96, the Developer 2026-11-18: the sword drawn into the free hand across from its pylon, MechModel.sword_draw_hand:
## other players' screens draw it into that hand too. The count's top bit gave up for it: 2 bits, still a fresh move each time.)
const XHAND := 512


func _net_bits() -> int:
	return (GUN_OTHER if gun_other() else 0) + (XHAND if model.sword_draw_hand >= 0 else 0)


## The sword one-handed with a rifle in the other hand (not the Type-92's, not a second sword).
func gun_other() -> bool:
	var o := 1 - model.sword_hand
	return drawn and model.sword_one_hand and not model.sword2_held and not model.holster_arm[o] and not (model.shield_fitted and o == model.shield_side) and not unarmed


## DUAL SWORDS for the other players (NET_PROTOCOL 90, the Developer 2026-11-07 "do multiplayer"): the second (left)
## sword's state on its own: 0 not in hand; else 1 + 2 x its move (ACTS2) + 32 x its NOE brace + 128 x (its variant + 4)
## + 2048 x its count. decode2: [held, act, variant, brace, count]. The count is always sent as 0: the state's values go as
## halves (Net.send_state), exact to 2048 only, so any other count rounded off the "in hand" bit and part of the move, and the
## others saw the left sword put away. A move begun again shows by its progress jumping back (RemotePilot._sword2_in).
const ACTS2 := ["", "draw", "slash", "parry", "guard", "scrape", "sheathe", "ready", "arc", "sweep", "flourish", "levi", "drill", "saw", "ground"]  # ("ground": NET_PROTOCOL 100)


func code2() -> int:
	if not model.sword2_held:
		return 0
	return 1 + 2 * maxi(ACTS2.find(act2), 0) + 32 * (model.sword2_brace & 3) + 128 * (clampi(vari2, -4, 11) + 4)


static func decode2(c: int) -> Array:
	if c & 1 == 0:
		return [false, "", 0, 0, 0]
	return [true, ACTS2[clampi((c >> 1) & 15, 0, ACTS2.size() - 1)], ((c >> 7) & 15) - 4, (c >> 5) & 3, (c >> 11) & 7]


const ACTS := ["", "draw", "slash", "parry", "guard", "scrape", "sheathe", "ready"]  # ("arc" mothballed: its slot the scrape's)


## A remote pilot's model from its state: [drawn, act, variant, seq, [left, right] rifles holstered, a rifle in
## the sword's other hand].
static func decode(c: int) -> Array:
	if c & 1 == 0:
		return [false, "", 0, 0, [(c & 2) != 0, (c & 4) != 0], false]
	var a: String = ACTS[clampi((c >> 1) & 7, 0, ACTS.size() - 1)]
	var v := ((c >> 4) & 7) - 2
	if a == "guard" and v >= 2:
		a = "sweep"
		v -= 2
	elif a == "guard" and v == -2:
		a = "plunge"
		v = 0
	elif a == "guard" and (v == 1 or v == -1):  # (the blender: code)
		a = "drill"
		v *= SwordMoves.BLEND_VAR
	elif a == "parry" and v == -2:
		a = "saw"
		v = 1
	elif a == "parry" and (v == 1 or v == 2):
		a = "drill"
		v = 1 if v == 1 else -1
	elif a == "parry" and (v == 5 or v == -1):
		a = "levi"
		v = 1 if v == 5 else -1
	elif a == "parry" and v >= 3:
		a = "flourish"
		v -= 3
	elif a == "ready":  # (THE GROUND SWORD STYLE's cuts and thrust: code)
		a = "ground"
		v += 2
	elif (a == "draw" or a == "sheathe") and v >= 1:  # (the pivot / spin cut: code)
		v = v if a == "draw" else -v
		a = "arc"
	elif a == "scrape" and v >= 1:  # (its steps)
		a = "ground"
		v = SwordGround.STEP + v - 1
	return [true, a, v, (c >> 7) & 3, [true, true], (c & GUN_OTHER) != 0, (c & XHAND) != 0]


## The drag since the press (px, y up) and the cut's way from it (SwordMoves.drag_keys' r).
func _drag_now() -> Vector2:
	if not _test_seq.is_empty():
		return _seq_drag()
	if _test_drag.is_finite():
		return _test_drag
	return player.mouse_drag(_press_ms)


func _seq_drag() -> Vector2:
	var d := Vector2.ZERO
	for e in _test_seq:
		if _held_t + 0.0001 >= float(e[0]) and (int(e[2]) == 0 or int(e[2]) == _presses):
			d = e[1]
	return d


## --sword-test=hand (the HAND-CARRIED debug scenes, qa_sweep's cqb_hand_* jobs, with their realkeys: 5 at 2 s,
## the cut button held from 3 s, the shield's at 5 s, MMB at 6.5 and 8.5 s): in hand from the launch with no key
## pressed, the right hands; 5 leaves it in hand; it cuts (and lands); the Type-92 blocks beside it; the grip
## switches (two-handed); the wingman (slot 2) with the same hands fights with it and never fires the sword's hand.
const HAND_END := 13.0
var _hand_n := 0
var _test_slashes := 0
var _test_why: Array = []


func _hand_check(ok: bool, what: String) -> void:
	_test_ok = _test_ok and ok
	_test_why.append("%s %s" % [what, "ok" if ok else "WRONG"])
	LogBatch.out("SWORD TEST hand check %.1f s: %s %s" % [_t, what, "ok" if ok else "WRONG"])


func _test_hand() -> void:
	var hm := hand_mask()
	var w = Game.weapons
	if _hand_n == 0 and _t >= 1.0:
		_hand_n = 1
		var ok := hm != 0 and drawn and act != "draw" and not pylon_out(0) and not pylon_out(1) and model.sword_node() != null
		var want_hand := 0 if hm == 1 else 1
		ok = ok and model.sword_hand == want_hand and (hm != 3 or model.sword2_held)
		var gun_i := -1 if hm == 3 or model.hand_sword_two else 1 - want_hand
		if gun_i >= 0 and model.shield_fitted and model.shield_side == gun_i:
			gun_i = -1
		var guns_ok: bool = w == null or (w.holstered_arm[want_hand] and (gun_i < 0 or not w.holstered_arm[gun_i]))
		_hand_check(ok and guns_ok, "in hand at the launch (mask %d, the sword's hand %d, one-handed %s, a gun in hand %d, shield %s)" % [hm, model.sword_hand, model.sword_one_hand, gun_i, model.shield_fitted])
	elif _hand_n == 1 and _t >= 2.8:
		_hand_n = 2
		_hand_check(drawn and hand_mask() != 0 and act != "sheathe" and not pylon_out(0) and not pylon_out(1), "5 left it in hand (no pylon)")
	elif _hand_n == 2 and _t >= 5.6:
		_hand_n = 3
		if model.shield_fitted:
			_hand_check(model.shield_block, "the Type-92 blocks (its button held, the sword in the other hand)")
	elif _hand_n == 3 and _t >= 7.2:
		_hand_n = 4
		if model.hand_sword_two:
			_hand_check(model.sword_one_hand, "MMB: one hand")
	elif _hand_n == 4 and _t >= 9.2:
		_hand_n = 5
		if model.hand_sword_two:
			_hand_check(not model.sword_one_hand, "MMB again: two hands")
	elif _hand_n == 5 and _t >= HAND_END:
		_hand_n = 6
		_hand_check(_test_slashes >= 1 and hits >= 1, "it cut (%d cuts, %d hits, %d kills)" % [_test_slashes, hits, kills])
		var wm = null
		for x in Game.wing:
			if x is Wingman and x.slot == 2:
				wm = x
		if wm != null:
			var mai = wm.melee
			var st: Dictionary = MeleeAI.stats.get(String(wm.callsign), {})
			var mask: int = wm.model.hand_sword
			var bad := 0
			for i in 2:
				if mask & (1 << i):
					bad += int(wm.hand_shots[i])
			var used := int(st.get("engages", 0)) >= 1 and int(st.get("cuts", 0)) + int(st.get("hits", 0)) + int(st.get("kills", 0)) + int(st.get("passes", 0)) >= 1
			_hand_check(mask == hm and mai != null and mai.hand == mask and mai.drawn and used and bad == 0,
				"the wingman: hands %d, engages %d, cuts %d hits %d kills %d passes %d, rounds from the sword's hand %d (from the others L %d R %d)" % [mask,
				int(st.get("engages", 0)), int(st.get("cuts", 0)), int(st.get("hits", 0)), int(st.get("kills", 0)), int(st.get("passes", 0)), bad, int(wm.hand_shots[0]), int(wm.hand_shots[1])])
		_test_say("hand_%s" % ["", "left", "right", "both"][hm] + ("_two" if model.hand_sword_two else "") + ("_shield" if model.shield_fitted else ""),
			_test_ok, "; ".join(_test_why))


func _test_say(name: String, ok: bool, why: String) -> void:
	LogBatch.out("SWORD TEST %s %s   %s" % [name, "PASS" if ok else "FAIL", why])


func _test_draw() -> void:
	if _test_n >= DRAW_CHECKS.size():
		return
	var c: Array = DRAW_CHECKS[_test_n]
	if _t < float(c[0]):
		return
	_test_n += 1
	var got := [pylon_out(0), pylon_out(1)]
	var ok: bool = got[0] == bool(c[1]) and got[1] == bool(c[2])
	_test_ok = _test_ok and ok
	LogBatch.out("SWORD TEST draw check %.1f s: left %s right %s (want %s %s) %s" % [_t, got[0], got[1], c[1], c[2], "ok" if ok else "WRONG"])
	if _test_n == DRAW_CHECKS.size():
		_test_say("draw", _test_ok and draws_l >= 3 and draws_r >= 3, "draws L %d R %d" % [draws_l, draws_r])


func _test_lock(was_locked: bool) -> void:
	var now := _drag_r()  # (what the drag at the release says: the view turned since)
	var ok := was_locked and absf(model.sword_cut_r) < 1.0 and absf(now) > 1.0
	_test_say("lock", ok, "locked %s, the cut %.0f deg, the drag at the release would say %.0f" % [was_locked, model.sword_cut_r, now])


func _test_cut(q: float, rel: Vector3) -> void:
	if TEST == "overhead" or TEST == "lock":
		if q == 0.5 and absf(model.sword_cut_r) < 1.0:
			_test_say("overhead", absf(rel.x) < OVERHEAD_TOL, "the tip %+.1f m off the centre line half way down" % rel.x)
	elif TEST == "backhand" and absf(model.sword_cut_r) > 860.0 and absf(model.sword_cut_r) < 880.0:
		if q == 0.25:
			_test_t = rel.x
		elif q == 0.75:
			var ok: bool = _test_t > 3.0 and rel.x < -3.0 if model.sword_hand == 0 else _test_t < -3.0 and rel.x > 3.0
			_test_say("backhand", ok, "the %s hand's tip %+.1f m right at a quarter, %+.1f m at three quarters" % [["left", "right"][model.sword_hand], _test_t, rel.x])


## The drag since the press itself (not the flick just before it): the deliberate gesture (_lock_tick).
func _drag_post() -> Vector2:
	if not _test_seq.is_empty():
		return _seq_drag()
	if _test_drag.is_finite():
		return _test_drag
	return player.mouse_drag(_press_ms + DRAG_PRE_MS)


func _drag_r(dv := Vector2.INF) -> float:
	var d := _drag_now() if not dv.is_finite() else dv
	if d.length() < DRAG_MIN:
		return 0.0
	if not DRAG_INVERT:
		d = -d  # (M&B: the blade comes from the side the mouse went to)
	# FOUR FIXED CUTS (the Developer 2026-10-16: static slashes, not movable ones): the drag's way snapped to
	# the nearest of four: mouse up, the basic overhead chop (0); left / right, a slight diagonal cut, not a
	# level sweep (+-SIDE_CUT: in from that side, high, down across); mouse down, a thrusting stab (180:
	# SwordMoves.THRUST_*).
	var r := snappedf(rad_to_deg(atan2(d.x, -d.y)), 90.0)
	if absf(r) == 90.0:
		var sc := signf(r) * SIDE_CUT
		# (one-handed, the Developer 2026-10-19: a side cut from the far side made the one arm reach across and
		# the sword came through the body, so it was made to come in from the hand's own side: then "holding
		# shield, there is no swing from the right now with sword, it only does left swings". The far side is a
		# BACKHAND now (SwordMoves.BACKHAND_*): the fist across in front of the other shoulder, the blade laid
		# back over it, cut down and out to the sword's own side. +SIDE_CUT winds up on the left)
		if model.sword_one_hand and not model.sword2_held:
			var own := 1.0 if model.sword_hand == 0 else -1.0
			if signf(sc) != own:
				return signf(sc) * BACKHAND_R
		return sc
	return r


## Both hands on it (the two-handed grip).
func sword_two_hand() -> bool:
	return model.sword_two_hand


## A Tank-class on the hull, the sword out, nothing pressed (the Developer 2026-10-17): the FREE hand rips it
## off and throws it (HandGrab.start_toss: it lands stunned, alive); two-handed, the left lets go of the grip
## for it (the grip one-handed till it's thrown). No free left hand (a rifle in it, the arm gone, the sword in
## it): nothing. (The blade's scrape, _scrape_start, is kept but no longer used.)
var _rip_2h := false


## True: the free hand's gone for it (false: no free left hand, the caller scrapes with the blade).
func _rip_start() -> bool:
	if model.sword_hand != 1 or player.part_ratio("l_arm") <= 0.0:
		return false
	if model.shield_fitted and model.shield_side == 0:
		return false  # (the Type-92 on the left: no free hand)
	var two := not model.sword_one_hand
	if not two and not hand_empty(0):
		return false
	if two:
		model.sword_one_hand = true  # (the left off the grip for it)
		model._hands_state()
	if grab.start_toss():
		_rip_2h = two
		if log_on:
			LogBatch.out("SWORD rip: the left hand for the one on the hull at %.2f (%s)" % [_t, "two-handed" if two else "one-handed"])
		return true
	if two:
		model.sword_one_hand = false
		model._hands_state()
	return false


## Back to both hands once the throw's done.
func _rip_end_check() -> void:
	if _rip_2h and grab.phase == "":
		_rip_2h = false
		model.sword_one_hand = false
		model._hands_state()


## A Tank-class on the hull (not on the jump units: the blade can't get round the back): the last to latch
## of those, scraped off (SwordMoves "scrape").
func _scrape_start() -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var list := _cling_parts()  # (a guest's too: its clingers' places are sent to it; the kill is asked of the host, Swarm.kill_latched)
	_scrape_k = -1
	for k in range(list.size() - 1, -1, -1):
		var part := int(list[k])
		if part >= 0 and part < Swarm.CLING_PARTS.size() and String(Swarm.CLING_PARTS[part]).ends_with("_jump"):
			continue
		_scrape_k = k
		break
	if _scrape_k < 0:
		if log_on and int(_t * 2.0) != int((_t - 0.017) * 2.0):
			LogBatch.out("SWORD scrape: none in reach (on the jump units) at %.2f" % _t)
		return
	var inv := model.torso.global_transform.affine_inverse()
	model.sword_scrape = Vector3(1.2, 2.6, -1.2)
	if _scrape_k < model._clingers.size():
		model.sword_scrape = inv * model._clingers[_scrape_k].global_position
	_start("scrape", 0, SCRAPE_LEN_1H if model.sword_one_hand else SCRAPE_LEN)  # (one hand: clumsier)
	_sfx("sword_swing", -2.0)
	if log_on:
		LogBatch.out("SWORD scrape #%d (%s) at %.2f: %s" % [_scrape_k, Swarm.CLING_PARTS[clampi(int(list[_scrape_k]), 0, Swarm.CLING_PARTS.size() - 1)], _t, model.sword_scrape])


## The clingers on my hull, each one's place (Swarm.CLING_PARTS), in the host's order: main's cling_parts (every machine has its own).
func _cling_parts() -> PackedByteArray:
	var parts = main.get("cling_parts")
	var pa: PackedByteArray = parts if parts is PackedByteArray else PackedByteArray()
	return pa.slice(0, mini(pa.size(), int(player.latched)))


func _scrape_kill() -> void:
	var sw = Game.swarm
	var k := _scrape_k
	_scrape_k = -1
	if sw == null:
		return
	var at := model.torso.global_transform * model.sword_scrape + Game.origin
	if main.has_method("self_cleared"):
		main.self_cleared()
	var land := Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	if not sw.kill_latched(player.slot, k, land):
		return
	scrapes += 1
	if Game.gore != null:
		Game.gore.burst(at, 1.2, Color(0.55, 0.06, 0.05), 14)
		Game.gore.blood(land, 1.4)
	_sfx("sword_cut", 1.0)
	player.jolt.emit(0.45)
	if log_on:
		LogBatch.out("SWORD scraped one off at %.2f (scrapes %d, latched now %d)" % [_t, scrapes, int(player.latched)])


## AN ARM LOST WITH THE SWORD OUT (the Developer 2026-10-17: lost one in the two-handed grip and the machine
## froze in a broken pose, the sword gone outside but still in the cockpit's good hand): the sword stays in the
## hand that's left, one-handed (moved into it if the lost arm held it; that hand's button cuts); both gone,
## it falls and is lost for the sortie (the pylon empty, 5 does nothing).
var sword_lost := false


func _arm_check() -> void:
	var l_ok := player.part_ratio("l_arm") > 0.0
	var r_ok := player.part_ratio("r_arm") > 0.0
	if not l_ok and not r_ok:
		if log_on:
			LogBatch.out("SWORD both arms gone: the Type-79 dropped, lost at %.2f" % _t)
		var was_hand := hand_mask() != 0
		_sheathed()
		sword_lost = true
		var ps = model.style_state.get("pylon_sword")
		if ps != null and not was_hand:
			(ps as Node3D).visible = false
		_say("TYPE-79 LOST")
		return
	var hand_ok := l_ok if model.sword_hand == 0 else r_ok
	if model.shield_fitted and (not l_ok or not r_ok):
		# (an arm lost with the Type-92 fitted, the Developer 2026-10-19: the shield's discarded and the sword
		# carries on in the hand that's left; the shield's own arm gone, it went with it)
		MechV3.set_shield(model, false)
		_say("TYPE-92 DISCARDED")
		if log_on:
			LogBatch.out("SWORD arm lost with the shield: the shield discarded at %.2f" % _t)
	if not hand_ok:
		MechV3.set_sword_hand(model, 0 if model.sword_hand == 1 else 1)
	if (not l_ok or not r_ok) and not model.sword_one_hand:
		_set_grip(true)
		_say("ARM LOST   ONE-HANDED   [%s] CUT" % ["LMB", "RMB"][model.sword_hand])
		if log_on:
			LogBatch.out("SWORD arm lost: one-handed in the %s at %.2f" % [["left", "right"][model.sword_hand], _t])
	elif not hand_ok:
		_set_weapons(true)
		model._hands_state()


## MMB (action "grip"): one hand / two on the sword (the Developer 2026-10-16). Two hands needs the left
## empty (its rifle holstered: H + LMB).
func grip_toggle() -> void:
	if not drawn or act == "draw" or act == "sheathe":
		return
	if player.part_ratio("l_arm") <= 0.0 or player.part_ratio("r_arm") <= 0.0:
		_say("ARM LOST - ONE-HANDED ONLY")
		return
	if model.sword2_held:
		_say("DUAL TYPE-79 IN HAND" if hand_mask() == 3 else "DUAL TYPE-79   [5] SHEATHE BOTH")
		return
	var other := 1 - model.sword_hand
	if model.sword_one_hand and model._carry[other]:
		_say("POD IN HAND   ONE-HANDED ONLY")
		return
	if model.sword_one_hand and not hand_empty(other):
		if model.shield_fitted and other == model.shield_side:
			_say("SHIELD IN OTHER HAND - ONE-HANDED ONLY")
		else:
			_say("%s RIFLE IN HAND   [H + %s] HOLSTER FOR TWO HANDS" % [["LEFT", "RIGHT"][other], ["LMB", "RMB"][other]])
		return
	_manual_single = not model.sword_one_hand
	_set_grip(_manual_single)
	_say(_grip_help())


## The Type-92 lost (melted by a laser, torn off by a Fort-class stinger) with the Type-79 out one-handed (the Developer
## 2026-11-16: "BY DEFAULT when shield is ripped or melted off, if we have a sword go into a 2h sword pose"): two hands
## on it, in the right; MMB back to one hand. Not with dual swords, an arm gone, or a rifle in the other hand.
func shield_lost() -> void:
	if not drawn or not model.sword_one_hand or model.sword2_held or act == "sheathe":
		return
	if player.part_ratio("l_arm") <= 0.0 or player.part_ratio("r_arm") <= 0.0:
		return
	if not hand_empty(1 - model.sword_hand):
		return
	if model.sword_hand != 1:
		MechV3.set_sword_hand(model, 1)
	_set_grip(false)
	_say("SHIELD LOST   [MMB] ONE HAND")
	if log_on:
		LogBatch.out("SWORD shield lost: two hands at %.2f" % _t)


# MMB opts out until the next equipment change. The two-hand pose puts
# even a left-carried sword on the right, so remember its draw side.
var _manual_single := false
var _free_hand := -1

func _single_side() -> int:
	return model.sword_draw_hand if model.sword_draw_hand >= 0 else model.sword_from

func _auto_grip() -> void:
	var previous := _free_hand
	_free_hand = -1
	if not drawn or not model.sword_one_hand or model.sword2_held or model.shield_fitted:
		return
	var other := 1 - model.sword_hand
	if not hand_empty(other):
		_manual_single = false
		return
	if _manual_single or act not in ["", "flourish"] or model.holstering() or player.downed or player.pinned:
		return
	if not _arm_ok(0) or not _arm_ok(1) or _rip_2h or grab.phase != "" or knife.hand >= 0:
		return
	# Pod pickup runs later in the tick that frees the hand. Give it
	# first refusal before committing the spare hand to the grip.
	_free_hand = other
	if previous != other:
		return
	if act == "flourish":
		_start("", 0, SwordMoves.RETURN_LEN)
	_set_grip(false)
	_say(_grip_help())

func _set_grip(one: bool) -> void:
	model.sword_one_hand = one
	if one and model.sword_hand != _single_side() and _arm_ok(0) and _arm_ok(1):
		MechV3.set_sword_hand(model, _single_side())
	_set_weapons(true)
	if one:
		brace &= ~SwordMoves.BRACE_LEFT
	if act == "" or act == "guard" or act == "ready":
		_start("", brace, SwordMoves.RETURN_LEN)
	model._hands_state()
	if main.get("cockpit") != null:
		main.cockpit.gesture("blade")
	if log_on:
		LogBatch.out("SWORD grip %s at %.2f" % ["one-handed" if one else "two-handed", _t])


## The arms' servos and hydraulics heaving the sword about (the Developer 2026-10-17: sell the arms moving):
## arm_servo_N, through the hull, a little pitch spread.
func _servo(db: float) -> void:
	var s = main.get("sfx")
	if s != null:
		s.play_hull("arm_servo", db, 0.1)


func _sfx(name: String, db: float) -> void:
	var s = main.get("sfx")
	if s != null:
		s.play_hull(name, db, 0.06)  # (through the hull: Sfx.play_hull; a missing sound is skipped)


func _say(t: String) -> void:
	var h = main.get("hud")
	if h != null:
		h.toast(t)



# --- What the cut will do (the Developer 2026-10-15: a reticle that shows the slash, and the reach) ---

## The blade's reach now (m): REACH at the sword's size.
func reach() -> float:
	return REACH * MechV3.sword_scale


## A ring on the ground at the blade's reach round the machine (with the sword out, on its legs): how close a
## BETA has to be, which is hard to judge from the seat. A hologram (shaders/sword_ring.gdshader, the Developer
## 2026-11-16: "make it more interesting and holographic"): a band with rims, ticks and creeping dashes and a low
## curtain of rising scanlines on it; amber, the arc toward it flaring, with a BETA under the reticle in reach.
var _ring: MeshInstance3D
var _ring_im: ImmediateMesh
var _ring_key := Vector4(INF, INF, INF, INF)  # (where it was last built: x, z, reach, the origin)
const RING_SEGS := 72
const RING_W := 0.45  # m wide
const RING_UP := 0.5  # m over the ground (0.35 dipped into slopes between its points)
const RING_CURTAIN := 2.2  # m: the curtain standing on it
var _ring_hot := 0.0


static var _ring_m: ShaderMaterial


static func _ring_mat() -> ShaderMaterial:
	if _ring_m == null:
		_ring_m = ShaderMaterial.new()
		_ring_m.shader = load("res://shaders/sword_ring.gdshader")
		_ring_m.render_priority = 2  # (over the ground's own see-through layers: it doesn't trade places with them as the view moves)
	return _ring_m


## For the mission's pipeline warm-up (main._warmup): the reach ring's vertex format and material, so
## the blade's first draw doesn't build its pipeline mid-flight.
static func warm_items() -> Array:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 4:
		im.surface_set_uv(Vector2(float(i % 2), float(i / 2)))
		im.surface_add_vertex(Vector3(float(i % 2), float(i / 2), 0.0))
	im.surface_end()
	return [[im, _ring_mat()]]


func _ring_tick() -> void:
	var on := drawn and act != "sheathe" and model.stance < 0.5 and player.phase == "mech" and model.is_inside_tree()
	if _ring == null:
		if not on:
			return
		_ring = MeshInstance3D.new()
		_ring_im = ImmediateMesh.new()
		_ring.mesh = _ring_im
		_ring.top_level = true
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.material_override = _ring_mat()
		model.get_parent().add_child(_ring)
	_ring.visible = on
	if not on:
		return
	var o: Vector3 = Game.origin
	var c := player.pos  # (absolute)
	var r := reach()
	# a BETA under the reticle within reach (the HUD's IN REACH): amber, the arc toward it flaring
	var wp = Game.weapons
	var ap: Vector3 = wp._aim_point if wp != null else Vector3.ZERO
	var in_reach: bool = ap != Vector3.ZERO and not wp._aim_ground and Vector2(c.x - ap.x, c.z - ap.z).length() <= r
	_ring_hot = move_toward(_ring_hot, 1.0 if in_reach else 0.0, 5.0 * Engine.time_scale / float(Engine.physics_ticks_per_second))
	var mt := _ring_mat()
	mt.set_shader_parameter("hot", _ring_hot)
	if in_reach:
		mt.set_shader_parameter("aim", fposmod(atan2(ap.z - c.z, ap.x - c.x), TAU) / TAU)
	# (rebuilt only when it would show different: 146 terrain heights and a fresh vertex upload every
	# physics tick were ~0.25 ms a tick with the blade out, standing still or not: the 0.6.7 "check
	# performance when sword is out" note)
	# (the Developer 2026-11-16: "swords range hologram a bit buggy and glitchy, flickering, esp in f4 third person": it was built
	# in world space and slid by an offset between rebuilds, then put back to no offset on the rebuild; with physics interpolation
	# the node eased from the offset back to zero over a frame while the new mesh was already there, so it jumped up to a metre and
	# back every metre walked. Now its vertices are about its centre and the node always sits on the machine: a rebuild changes
	# nothing on screen but the heights.)
	var key := Vector4(c.x, c.z, r, o.x + o.z * 1.0e-3)
	var at := Vector3(c.x - o.x, 0.0, c.z - o.z)
	if _ring_key.w == key.w and absf(_ring_key.z - r) < 0.05 and Vector2(_ring_key.x - c.x, _ring_key.y - c.z).length_squared() < 0.36:
		_ring.global_transform = Transform3D(Basis.IDENTITY, at)  # (under 0.6 m: slid along, its heights as they were)
		return
	var moved_origin := _ring_key.w != key.w
	_ring_key = key
	_ring_im.clear_surfaces()
	var hs := PackedFloat32Array()  # (the ground under the ring's line, for the curtain's foot)
	_ring_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in RING_SEGS + 1:
		var ang := TAU * float(i) / float(RING_SEGS)
		var uu := float(i) / float(RING_SEGS)
		var k := 0.0
		for rr in [r - RING_W * 0.5, r + RING_W * 0.5]:
			var dx: float = cos(ang) * rr
			var dz: float = sin(ang) * rr
			var y := Terrain.height(c.x + dx, c.z + dz) + RING_UP - o.y
			_ring_im.surface_set_uv(Vector2(uu, k))
			_ring_im.surface_add_vertex(Vector3(dx, y, dz))
			if k > 0.5:
				hs.append(y)
			k += 1.0
	_ring_im.surface_end()
	_ring_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)  # the curtain, on the band's outer rim
	for i in RING_SEGS + 1:
		var ang := TAU * float(i) / float(RING_SEGS)
		var p := Vector3(cos(ang), 0.0, sin(ang)) * (r + RING_W * 0.5)
		p.y = hs[i]
		_ring_im.surface_set_uv(Vector2(float(i) / float(RING_SEGS), 1.0))
		_ring_im.surface_add_vertex(p)
		_ring_im.surface_set_uv(Vector2(float(i) / float(RING_SEGS), 2.0))
		_ring_im.surface_add_vertex(p + Vector3(0.0, RING_CURTAIN, 0.0))
	_ring_im.surface_end()
	_ring.global_transform = Transform3D(Basis.IDENTITY, at)
	if moved_origin:
		_ring.reset_physics_interpolation()  # (the world moved under it: no easing across)


# --- The blade through the world (the Developer 2026-10-15: chop buildings, trees...) ---

## The blade's sweep this tick (b now, a last tick: forte, middle, tip, absolute) against the props, the
## ground detail and the "sword_target" nodes.
func _cut_world(b: PackedVector3Array, a: PackedVector3Array, dmg: float) -> void:
	var way := b[2] - a[2]
	way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
	var pts: Array[Vector3] = []
	for i in 3:
		pts.append(b[i])
		pts.append(a[i].lerp(b[i], 0.5))
	pts.append(b[0].lerp(b[1], 0.5))
	pts.append(b[1].lerp(b[2], 0.5))
	var props = Game.props
	if props != null:
		for q in pts:
			for id in props.hits(q - Vector3(0, 1.5, 0), 1.0, 3.0):
				if _prop_hits.has(id) and (act != "" and act != "guard" or _t - float(_prop_hits[id]) < BRACE_REHIT):
					continue
				_prop_hits[id] = _t
				var k := dmg / SLASH_DMG
				var down: bool = props.damage(id, PROP_DMG * k, way, q)
				_sfx("sword_cut", -4.0)
				player.jolt.emit(0.25)
				_stop = maxf(_stop, 0.05)
				if log_on:
					LogBatch.out("SWORD CUT prop #%d %s at %.2f" % [id, "DOWN" if down else "hit", _t])
	var vel := way * 30.0
	for layer in [GroundDetail.current, FarmItems.current]:
		if layer != null and layer.is_visible_in_tree():
			for q in pts:
				layer.smash_at(q - Vector3(0, 2.0, 0), 1.5, 4.0, vel, true)
	for n in main.get_tree().get_nodes_in_group("sword_target"):
		var key := "t%d" % n.get_instance_id()
		if _hits.has(key) and (act != "" and act != "guard" or _t - float(_hits[key]) < BRACE_REHIT):
			continue
		var hit: Dictionary = n.sword_test(b, a)
		if hit.is_empty():
			continue
		_hits[key] = _t
		_say(String(n.sword_hit(hit, way, dmg, player)))
		hits += 1
		_sfx("sword_cut", 0.0)
		player.jolt.emit(0.4)
		_stop = 0.09
		model.sword_kick = maxf(model.sword_kick, 0.2)
		if log_on:
			LogBatch.out("SWORD HIT dummy %s at %.2f (%s)" % [hit.get("part", "?"), _t, act if act != "" else "brace"])


# --- (the presented-hilt draw, T then a click, was taken out 2026-10-15: 5 draws again) ---

## Never presented now (5 draws): kept for the callers that leave a click alone while it was.
func presented() -> bool:
	return false


# --- --swordviz: the blade's hit model drawn in the world (the Developer 2026-10-16: show how hits are
# found). Each tick the blade is three points (by the guard, the middle, the tip: MechModel.sword_blade);
# the sweep since the last tick is the nine segments _closest / TrainingDummy.sword_test test: the blade
# now, the blade last tick, the blade halfway, and each point's path. Orange while it cuts (a cut's
# window, or braced in NOE at speed), blue-grey while it doesn't; the last VIZ_KEEP s of sweeps kept.
# Each BETA near it: the ball it's hit in (round its body's middle, reach_r as _cut works it out),
# yellow, red once this swing has hit it.
static var VIZ := "--swordviz" in OS.get_cmdline_user_args()
const VIZ_KEEP := 0.35
var _viz_mi: MeshInstance3D
var _viz_im: ImmediateMesh
var _viz_sweeps: Array = []  # [time, b, a (absolute), cutting]


func _viz_tick(b: PackedVector3Array, a: PackedVector3Array, dmg: float) -> void:
	if _viz_mi == null:
		_viz_im = ImmediateMesh.new()
		_viz_mi = MeshInstance3D.new()
		_viz_mi.mesh = _viz_im
		_viz_mi.top_level = true
		_viz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.no_depth_test = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_viz_mi.material_override = m
		_viz_mi.layers = 1 | 2
		model.get_parent().add_child(_viz_mi)  # (in the world, as the blade trail: main itself is outside its viewport)
	_viz_mi.global_transform = Transform3D.IDENTITY
	if a.size() == 3:
		_viz_sweeps.append([_t, b, a, dmg > 0.0])
	while not _viz_sweeps.is_empty() and _t - float(_viz_sweeps[0][0]) > VIZ_KEEP:
		_viz_sweeps.pop_front()
	_viz_im.clear_surfaces()
	_viz_im.surface_begin(Mesh.PRIMITIVE_LINES)
	var o: Vector3 = Game.origin
	for sw in _viz_sweeps:
		var bb: PackedVector3Array = sw[1]
		var aa: PackedVector3Array = sw[2]
		var fade := 1.0 - (_t - float(sw[0])) / VIZ_KEEP
		var c := Color(1.0, 0.55, 0.1, 0.25 + 0.6 * fade) if sw[3] else Color(0.5, 0.65, 0.85, 0.15 + 0.35 * fade)
		var mm := PackedVector3Array([aa[0].lerp(bb[0], 0.5), aa[1].lerp(bb[1], 0.5), aa[2].lerp(bb[2], 0.5)])
		for line in [bb, aa, mm]:
			_viz_line(line[0] - o, line[1] - o, c)
			_viz_line(line[1] - o, line[2] - o, c)
		for k in 3:
			_viz_line(aa[k] - o, bb[k] - o, c)
	if b.size() == 3:  # (the blade now: bright, the three points marked)
		var cb := Color(0.3, 1.0, 1.0, 1.0)
		_viz_line(b[0] - o, b[1] - o, cb)
		_viz_line(b[1] - o, b[2] - o, cb)
		for k in 3:
			for ax: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
				_viz_line(b[k] - o - ax * 0.6, b[k] - o + ax * 0.6, cb)
		# (the hitbox round the blade, the Developer 2026-11-19: "show me the new hitbox visually overlaid with sword": a BETA's
		# body (its own radius) within this of the blade is cut. Green: now (0.7 + HIT_PAD); grey: before (0.7))
		for rr: float in [0.7, 0.7 + HIT_PAD]:
			var cc := Color(0.3, 1.0, 0.4, 0.9) if rr > 1.0 else Color(0.7, 0.7, 0.7, 0.7)
			var ax := (b[2] - b[0]).normalized()
			var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
			var v := ax.cross(u)
			for j in 7:  # (rings along the blade, guard to tip)
				var q := b[0].lerp(b[1], j / 3.0) if j <= 3 else b[1].lerp(b[2], (j - 3) / 3.0)
				for k in 20:
					var t0 := TAU * k / 20.0
					var t1 := TAU * (k + 1) / 20.0
					_viz_line(q - o + (u * cos(t0) + v * sin(t0)) * rr, q - o + (u * cos(t1) + v * sin(t1)) * rr, cc)
			for k in 8:  # (and lines along it, round the tip's cap)
				var d := u * cos(TAU * k / 8.0) + v * sin(TAU * k / 8.0)
				_viz_line(b[0] - o + d * rr, b[1] - o + d * rr, cc)
				_viz_line(b[1] - o + d * rr, b[2] - o + d * rr, cc)
				_viz_line(b[2] - o + d * rr, b[2] - o + (d + ax).normalized() * rr, cc)
				_viz_line(b[2] - o + (d + ax).normalized() * rr, b[2] - o + ax * rr, cc)
	var sw2 = Game.swarm
	if sw2 != null and b.size() == 3:
		for c2 in sw2.near(b[1], 40.0):
			var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(c2)), {})
			var h := float(kd.get("h", 3.0))
			var r := float(kd.get("r", 3.0)) * 0.85
			var ctr: Vector3 = Swarm.bpos(c2) + Vector3(0, h * 0.5, 0) - o
			var reach_r := r + 0.7 + (maxf(h * 0.5 - r, 0.0) if String(Swarm.bkind(c2)) != "destroyer" else 4.0) + HIT_PAD
			var col := Color(1.0, 0.15, 0.1, 0.9) if _hits.has(int(c2["id"])) else Color(1.0, 0.9, 0.2, 0.55)
			for uv: Array in [[Vector3.UP, Vector3.BACK], [Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.UP]]:
				var u: Vector3 = uv[0]
				var v: Vector3 = uv[1]
				for k in 24:
					var t0 := TAU * k / 24.0
					var t1 := TAU * (k + 1) / 24.0
					_viz_line(ctr + (u * cos(t0) + v * sin(t0)) * reach_r, ctr + (u * cos(t1) + v * sin(t1)) * reach_r, col)
	_viz_im.surface_end()


func _viz_line(p0: Vector3, p1: Vector3, c: Color) -> void:
	_viz_im.surface_set_color(c)
	_viz_im.surface_add_vertex(p0)
	_viz_im.surface_set_color(c)
	_viz_im.surface_add_vertex(p1)

