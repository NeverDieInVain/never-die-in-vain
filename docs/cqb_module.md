# CQB module: the Type-79 sword (started 2026-10-15)

The Developer's brief: the two-handed hold first. LMB a quick slash, tapping chains; RMB parries (a
deflect window) and, held, guards (less melee damage); NOE with the sword out braces it at one side,
trailing ~45 degrees, to cut what you fly past; Q+D / A+E + LMB a 180 arcing cut, Q+E + LMB a 360
whirlwind; damage by the blade's collision; LMB cuts aimed by the reticle so small things (Tank-class)
can be hit.

## Controls (V3 / k89 only: the sword is that model's)

| Key | What |
| --- | --- |
| H + LMB / RMB / both | that hand's rifle (or both) to its hip holster / back in hand: the arm carries it down to the holster and lets go (0.8 s); H alone: a hint. The H HOLST lever |
| 5 | (the Developer 2026-10-15: back on 5; T is the gun pintles' only) the sword's pylon swings up over the right shoulder, presents the hilt, the hands take it (the draw, 1.5 s), the pylon folds away; 5 again: the sheathe. Both hands must be empty (unarmed, or the rifles holstered: H + click); with a rifle in hand 5 only says so. The HUD's pylon row: L PYLON EMPTY, R PYLON TYPE-79 / EMPTY with it in hand |
| LMB | slash; tap again to chain (down-left, up-right, level right-to-left, round again); a pause over 0.7 s restarts the chain |
| RMB | parry: the blade swept up across the front. A Soldier bite, Grappler swipe / slam or ram landing in its window is turned aside whole and the attacker knocked over; a Tank-class leaping onto you in it is cut down in the air |
| RMB held | the high guard after the parry: melee blows do half (a Grappler slam still knocks you down) |
| Q+D / A+E + LMB | the pivot's 180 with the blade out low at the side: a sweeping cut |
| Q+E + LMB | the spin's 360: the whirlwind (cleared a ring of eight Tank-class at 8 m in the dojo) |
| NOE (Ctrl) | the blade braced on the side of the pylon it came from (the right), out and trailing, angled down: fly past them close to cut (by speed). Tall BETA (Grappler, Destroyer, Laser) on a close pass; Tank-class only right down on the deck |
| NOE: LMB / RMB | LMB swings the brace over to the left side, RMB back to the right; the button of the side it's already on, held, raises it out level with the machine, and it drops again when let go (SwordCqb._brace_keys, SwordMoves.BRACE_RAISED) |
| LMB / RMB tap, hands empty | a straight punch with that fist (HandGrab: wound back, thrown out along the aim, 0.5 s); 1.2 a punch (a Soldier-class in one, a Tank-class in two), knocks back what survives; lands on props (6) and the dummy. From the seat both fists sit up in a guard in the bottom corners. An 18 m machine's fist bottoms out about 6 m up even bowed over (aimed low it crouches and leans 40 degrees in), so Tank / Soldier-class on the ground are under it: punches are for Grappler / Destroyer-class, the dummy, buildings and trees |
| LMB held (past 0.22 s), sword away | the left hand empty (unarmed or its rifle holstered): grab. A BETA latched on is torn off the hull first, else the nearest Tank / Soldier-class within 15 m near the cursor; held up a second, crushed in the fist, dropped dead (HandGrab). Nothing there: the hand closes on air |

LMB / RMB stop firing the rifles while the sword is out (Weapons.blade_out). The HUD shows TYPE-79 CQB
BLADE under the reticle, PARRY / GUARD as they happen, and a slanted blade mark on the reticle that turns
red with BLADE: IN REACH on a BETA within 14 m. F1 lists the keys.

## The blade cursor (2026-10-15)

LMB held readies a cut (the next one in the chain wound up and held, breathing) and only then does the
mouse aim the blade; let go and the cut goes where it was aimed (latched as it begins: the camera swings
back to the hull and the mouse turns the hull again). A tap cuts at once. While LMB is held the mouse swings the aim first: the head, the reticle and the cuts go up
to 60 degrees either side of the hull (and 60 down / 45 up) before the hull turns; only pushing past
the edge turns the machine. The cuts follow it (the chest twists 45 % of the way, the arms and blade the
rest), and so do the guard, the parry and the high guard. Putting the sword away turns the hull to where
it was aimed. (PilotMech.blade_cursor / BLADE_YAW / BLADE_PITCH, SwordMoves.AIM_* / follow; tests:
--rk-yaw=<deg>.)

The cut's shape follows the cursor (SwordMoves.slash_keys): centred an overhead chop straight down; off to
a side the chop's plane tips toward it (80 degrees at the 60 degree edge): from high on the far side
diagonally down through the cursor, near a level sweep at the edge. Chained, every second cut comes back
up the same line. While LMB is held the wind-up shows which way it'll go. (docs/art/tsf/v3_type79_cursor_cuts.png;
grey room --swordcuts.) Next, after review: a lunge step onto a target just out of reach.

## Which way a cut goes (the Developer 2026-10-15)

The cursor off to a side now CHAMBERS the cut on its side: cursor left, the blade winds up high left and
cuts down to the right (and the mirror). `SwordMoves.CHAMBER_AT_CURSOR`: the Developer tried it and asked for it back off (false, the
original: wound up on the far side, cutting down toward the cursor); true chambers on the cursor's side. The slash preview, the dummy and the hit
test all follow it.

## Unarmed (the CQB scenes)

`SwordCqb.set_unarmed`: no rifles at all, bare hands (MechModel.set_unarmed), H does nothing, the HUD says
UNARMED. The sword starts on its pylon; 5 deploys it into the empty hands. A debug scene's player
`"unarmed": true`.

## The blade through the world

Cuts (and the NOE brace) chop trees and telegraph poles and damage buildings (Props.damage, 14 a cut: a
shed or tree one cut, a house two, a hall or flats about four; the network hears what comes down), and
smash the ground detail's walls, stones, cars and the farms' stacks on the way through
(GroundDetail / FarmItems.smash_at). Anything in the "sword_target" group (the training dummy) is tested
too. Not yet: the landmarks' big solids (bridges, works).

## Underfoot (the Developer 2026-10-15)

Only what a foot comes down on dies, not everything near the legs (Soldier-class used to pop on any
contact with a walking TSF). Stomp (scripts/stomp.gd) watches the model's ankles: each footfall walking or
running (up past 2.2 m, back under 1.6 m) crushes the Soldier-class under that foot (Swarm.stomp_under,
1.3 m round the ankle). Tank-class (2.8 m tall in the size reference) stand too tall to be stepped on:
only landing on them from a jump (4 m/s down or harder) crushes them, both feet, 2.6 m round each.
Being walked into keeps the ram rule (a Tank-class rammed at speed may burst, or grab on). Later, maybe:
a deliberate stomp that lifts the leg high for Tank-class.

## From the seat and in the ears (the Developer 2026-10-15)

- The cockpit's own fists (tools/blender/fp_fist.py -> assets/tsf/fp/fp_fist_r/l.glb): a wrist seated in
  the slim forearm's cuff, an armoured back of the hand, curled fingers round a channel, the thumb across
  the front. The empty hands' guard and punches, the grab, and the hands on the Type-79's grip
  (FpArms._fist_place: the forearm always ends at the fist's wrist). The cockpit sword sits further out
  and up (SWORD_FP_OFFSET 0.8, 0.5, -5.0).
- NOE: the brace goes 45 degrees down; from the seat the cockpit's copy holds its own brace low on its
  side, the blade out and down past the view's edge (FpArms.BRACE_GRIP / BRACE_OUT / BRACE_DOWN).
- The ready pose (LMB held) holds dead still: no breathing to rock the view off a held chop.
- Sounds: the swing, cut, clang, draw, the punch swing and hit, the grab's clamp, squirm and crush, the
  stomp, all new takes written as heard from inside, played through Sfx.play_hull (the MeleeHull bus:
  2.6 kHz low-pass, a little low end, a short hard metal room).

## The training dummy

TYPE-79 TRAINING DUMMY (debug, CQB): a pell as tall as an 18 m TSF (tools/blender/training_dummy.py ->
assets/props/training_dummy.glb; scripts/training_dummy.gd) 11 m ahead, inside the reach ring. Each cut
that lands leaves a glowing mark along the cut where it hit (cooling to a dark score), pops up the part and
damage, rocks it, and counts on the board over its head with which way the cut went as seen from the seat.
Parts: HEAD, CHEST, WAIST, HIPS, SHOULDERS, LEFT / RIGHT ARM, LEFT / RIGHT LEG (sides as you see them).
One mark per swing: the first part the blade meets.

## Other keys moved with it (the Developer 2026-10-15)

I: get out / back in, skip a boarding, abort the self-destruct (was G). U: High Altitude Flight (was H).
G: the hand guns' other barrel, the Type-87's 120 mm (AP slugs, 6-round magazines, 18 rounds a gun; R
reloads the barrel in use) and back (Weapons.toggle_alt; not an alt fire).

## Animation

Heavier wind-ups (the Developer 2026-10-15): the chop rears the whole machine up and back (chest back 18
degrees, the blade laid back over the head, the knees straight) and drives down into a deep crouch with
the chest well over (26 degrees, crouch 0.75); off to a side the chest winds away 0.6 degrees per degree
of roll and unwinds through the cut; the ready pose is drawn further back (coiled), and the beat at the
top keeps coiling to the last. The arc and whirlwind first wind the chest 40 degrees the other way, then
unwind leading the turn.

Every move blends keyed poses (SwordMoves): the right fist's place, the blade's direction, the edge's
way, the chest's twist and lean, the knees' crouch, the left hand on or off the grip. Slashes: a wind-up
with a beat held at the top, the cut slow off the top and fastest through the middle, overshooting a
little and settling, then recovering; aimed low, the knees bend and the chest goes over with it. Hits
check the swing for a moment (hit-stop) and knock the blade back a little; a parry's clash knocks it
back hard. A faint trail follows the blade through a cut (SwordTrail). All of it plays while walking
and running (the legs keep their gait; the arms, chest and blade do the move).

## Code

- `scripts/sword_moves.gd` (SwordMoves): the poses. Each move is keyed poses in the torso's frame (the
  right fist's place, the grip's yaw / pitch, the edge's way, the chest's twist), blended over the move's
  progress, every move starting from wherever the sword was. Slashes are turned onto the aim (pitch -55..30,
  yaw +-40: the fists drop and reach as you aim down). All the tuning numbers are constants at the top.
- `MechV3.sword_pose`: both fists on the grip at that pose (two-bone IK per arm), the sword in the right
  rifle node. `MechModel.sword_*`: the move the model plays; `_sword_frame` applies the twist;
  `sword_blade()` gives the blade's forte / middle / tip in the world.
- `scripts/sword_cqb.gd` (SwordCqb, owned by main.gd, `Game.sword`): input, the moves' timing, the
  chain, the chord arcs (read off PilotMech's pivot / spin), parry / guard (`defend`, called from
  `main._on_player_hit`), leaps met by the blade (`meet_leap`, from `Swarm._latch_on`), and the cut: each
  tick the blade's sweep since the last against the BETA near it, each hit once per swing through
  `Swarm.hit` (the host's on a client). Damage: slash 5, arc / whirlwind 4, NOE brace 3 at 60 m/s (scaled).
- Network (NET_PROTOCOL 42): the pilot state carries SwordCqb.code (drawn, move, variant, count) and
  the move's progress; `RemotePilot._sword_in` plays it on the others' screens.
- Cockpit: FpArms.sword_view draws the blade where the (hidden) model holds it, the first-person hands
  on its grip. CockpitDress has the BLADE lever (gesture "blade").
- Sounds: audio/sfx/sword_swing / sword_cut (2 takes each), sword_clang, sword_draw (ElevenLabs).

## Tests

- Debug scenes (all unarmed, the sword on its pylon, empty pintles): TYPE-79 TRAINING DUMMY, TYPE-79 DOJO (held BETA in reach, they ignore you), TYPE-79 BRAWL (a live mixed
  herd), TYPE-79 NOE PASS (a line of held Grapplers and Tanks on your right). `--sword` draws it in any
  mission; `--swordlog` prints every move, hit, parry and guard.
- Grey room: `--shots=x --swordmoves=<dir>` (every move's key poses, three views),
  `--shots=x --swordanim=<dir>` (the whole set played through, 30 fps frames: docs/art/tsf/v3_type79_moves.mp4).

## Not done yet / open

- The left pylon is empty (a second sword, or a gun, later); the old shoulder pintle guns aren't on V3.
- One-handed use (sword + rifle), the wing using swords, BETA reacting to a raised blade.
- The arc's look: it's angled well down (to catch Tank-class), which reads more as a low drag than a
  wide sweep; and a lunge step for the slash.
- The herd's mass (BETA not yet broken off) isn't cut, only individuals.
- The grab: picks up BETA only (not props / wrecks yet); on a client the held one is shown locally and
  the crush is a hit sent to the host (it stays where it was until then).
- Two swords (one per pylon, NOE braced both sides, hold to raise) and the lunge: queued.

## The overhaul (the Developer 2026-10-16)

The old swings (the cut chain, the cursor-shaped cuts, the pivot / spin chords) are mothballed behind
`SwordCqb.OLD_SWINGS` (false); the code stays to go back to. The new rules:

**Each mouse button is its hand** (LMB left, RMB right): a gun fires, an empty hand punches (tap) or
grabs (hold), the knife stabs, a sword cuts.

| Loadout | LMB / its hand | RMB / its hand | Clingers |
|---|---|---|---|
| One sword, two hands (built) | cut: DRAG the mouse while it's down: FOUR FIXED CUTS, not aimed (mouse up / no drag: overhead chop; left / right: a slight diagonal in from that side; down: a thrust); tap = quick cut (`QUICK_DMG` 2.5), hold and let go = heavy (`SLASH_DMG` 6: a Grappler-class in one) | tap: parry (full: blow stopped, attacker thrown back); hold: block (half) | auto-scrape: nothing pressed `SCRAPE_IDLE` 0.6 s, the blade scrapes one off (`SCRAPE_LEN` 0.8 s each); any button stops it |
| Two swords (to build) | each button its sword: alternate taps flurry | both held: cross-guard block; both tapped: the weaker parry (shorter window, no stagger); both let go together: scissor cut | one-handed scrape, slower (~1.3 s) |
| Sword + gun / one-handed (built) | the sword's in the RIGHT: RMB cuts (drag, tap / hold); LMB is the left hand's: its rifle fires, or empty it punches / grabs | no parry | one-handed scrape, slower (`SCRAPE_LEN_1H` 1.3 s) |
| Knife (one only) | that hand stabs (icepick) | the other hand as it is | that hand stabs a latched Tank-class off |

- The drag's convention (`DRAG_INVERT` false, Mount & Blade's default): mouse right brings the cut in from
  the right (the blade travels right to left), mouse up an overhead chop, mouse down a rising cut; true: the
  blade travels the way the mouse went.
- The drag: the mouse's motion from 0.15 s before the press to the release (`PilotMech.mouse_drag`);
  `SwordMoves.drag_keys(r)`: r 0 the overhead chop, 45 high left down to the right, 90 a level sweep
  left to right, 180 a rising cut. The cut is centred on the aim (the blade cursor).
- The scrape never reaches the jump units (the back): those still need a jump / boost to shake off.
- MMB (action `grip`, was a second free-look key: V is that now) switches one hand / two. Two hands needs the
  left empty (H + LMB holsters its rifle). 5 with a rifle still in the left draws it one-handed (the right hand
  must be empty: H + RMB); H + LMB with the sword out takes the left rifle in / out without sheathing (the grip
  goes one-handed). `MechModel.sword_one_hand`: the sword's poses as ever, only the right fist on it, the left
  arm its own. NOE one-handed: braced on the right, RMB raises it. Not yet networked (others see two hands).
- Clearing your own clingers (knife, scrape, grab, shaking them off) is yours: no wingman "got them off!" and
  no thanks to them (`main.self_cleared`).
- Tests: `--sword-drag=x,y` (px, y up) drags every cut so; `--swordlog` prints each cut's drag and the scrapes.

**Later (the Developer 2026-10-16):** special corpse variants for BETA killed by the sword: partly chopped in half along the cut, per kind. Not started.

**2026-10-16 (later):** the cuts are four fixed animations, not moved by the aim (`SwordCqb._drag_r` snaps the
drag; `SIDE_CUT` 62 deg for the diagonals; `SwordMoves.THRUST_W / THRUST_T` the thrust); no blade cursor. The
holographic cut indicator was removed (it also cost a 30+ ms stall on its first draw). FPS audit: the melee
stalls were first-use loads (the indicator, the blade trail's pipeline, the cockpit fists / sword / knife
built mid-fight, the melee sounds read off the disk): now made at the load (`FpArms.prewarm`, the warm-up's
`SwordTrail.warm_items` + sword + knife, the sounds in `SwordCqb._init`). `--prof` / `--cpuprof` time the
module as `sword` and `swordfp`.

**NOE holds (the Developer 2026-10-16):** in NOE the sword is held one-handed. By default it points DOWN at
the ground under the machine (the edge forward: its tip cuts what you fly over); hold a button and that arm
goes OUT SIDEWAYS with the blade level for fly-by cuts (RMB the right; LMB the left, with two hands free:
the sword shifts into the left hand, `MechModel.sword_hand` / `MechV3.set_sword_hand`); let go and it points
down again. One-handed grip (a gun in the left): the right only. `SwordMoves.BRACE` (down) /
`BRACE_RAISED` (out), `SwordCqb._noe_holds`; the cockpit's `FpArms.BRACE_DOWN` / `BRACE_DOWN_UP` /
`BRACE_ARM_OUT`. Damage as the brace's: by the speed.

**Clingers with a sword out (the Developer 2026-10-17):** the blade no longer scrapes them off. Nothing pressed
for SCRAPE_IDLE with one on the hull, the FREE (left) hand rips it off and throws it (HandGrab.start_toss): it
lands ~25 m off stunned 2.5 s, alive (Swarm.toss_land). Two-handed, the left lets go of the grip for it and
takes it back after; one-handed, the left must be empty. **An arm lost** with the sword out: it stays in the
hand that's left, one-handed (that hand's button cuts); both gone, it's lost for the sortie.

**Dual swords (the Developer 2026-10-17, basic):** pylon load `dualsword`, a Type-79 on each pylon. 5: the right
sword two-handed; LMB+5: the left sword two-handed (the right stays on its pylon, a backup); RMB+5: both, one in
each hand, or the second added to the one out; 5 with any out: all away. Dual: RMB cuts with the right sword,
LMB with the left (each the four cuts, tap quick / hold heavy, the drag's way); NOE both braced out (a button
held: that one down). A clinger on the hull, nothing pressed: the sword on its side scrapes it off, one at a
time. The left sword's moves are the right's mirrored (SwordMoves.target2 / mirror; MechModel.sword2_*). Not
yet: the cross-guard (both held), the weaker parry, the scissor cut; networking. Debug scenes TYPE-79 DUAL: A
SWORD ON EACH PYLON and TYPE-79 DUAL: ONE ON THE HULL.

**Spinning cuts (the Developer 2026-10-17):** with a sword out, no button needed: Q+D the pivot turns left 180 with a
270-degree cut on the left (the blade chambered 90 back across the body: `SwordMoves.ARC_PIVOT_WIND`), A+E the same on
the right; Q+E the spin's 360 cut; both swords out, the spin goes round TWICE in its time (`PilotMech.start_spin`:
pivot_turn 2 x TAU), both blades cutting, everything hit again on the second turn. ARC_DMG 4 (a Tank-class in one).
Debug scene TYPE-79 SPIN: A RING OF THEM.

**2026-10-17 (later):** no light cuts: press, hold at least `WIND_MIN` 0.42 s, let go: the heavy cut; a tap only goes
back to the guard (in a parry's counter window it cuts at once). Spins LOW by default (crouched right down, the
blade angled just enough for Tank / Soldier-class) or HIGH with a Grappler-class or bigger within `ARC_HIGH_R` 26 m
(standing, the blade level at their chests: variants 3 / 4); the low pivot starts high, swoops low through the
turn and comes back up. New sounds: sword_swing (three heavy takes), sword_spin, arm_servo (the arms' servos and
hydraulics on every wind-up, cut, parry, spin and draw). Every CQB sword scene carries a sword on each pylon
(5 one, RMB+5 both); RMB+5 with one sword fitted says so.

**2026-10-17 (dual rework, lunges):** DUAL: LMB attacks, the drag picks the sword: up / none both overhead, down both
thrust, in from the left the left sword alone, from the right the right's; RMB the block, both crossed; tap RMB the
weaker parry (`PARRY_WIN_DUAL` 0.1..0.45, the blow stopped, no stagger). The swords held apart (`SwordMoves.spread`,
1.6 m and 10 deg out). NOE: the cockpit shows the second sword braced on the left (`FpArms.sword2_view`).
LUNGES (any sword set, on the legs or in jump mode): a TAP of W / A / S / D (under 0.2 s, nothing else held) boosts
42 m/s that way (~20 m) and cuts: W thrust, S a stab driven back past the hip (`SwordMoves.THRUST_BACK_*`), A / D a
slash in from the far side; 0.9 s between. GLANCING BLOWS: a building hit more than ~32 deg off square on is never
lethal (damage, sparks, skid off: `main.GLANCE_COS`); a glancing ram into a Destroyer-class crest never catastrophic.

**Audit 2026-10-17 (GPT + Gemini, contact sheets of 24 moves; Gemini listened to every melee sound):** fixed the
follow-throughs burying in the road / own legs (CHOP_T out in front, MAX_DOWN -60), a bigger overhead wind-up,
the thrust's chest twist (it read as a sweep), the parry clear of the helmet, the cross block off the chest, a
strain tremor on held blocks, a step in on heavy cuts, the back stab further out. 15 melee sounds regenerated to
mech scale and re-scored 7-9/10 (were 1-7): swings, spin, arm servos, cut, clang, draw, punch, grab, knife, crash
(old takes in sound-inbox/replaced/). Not done (bigger work): proper stepping footwork, passing poses / per-move
easing, separate trail shapes per move.

**2026-10-17 (lunge input, footwork):** the boosted sword attacks need a DOUBLE tap of the way plus a tap of
LMB (one-handed: the sword's own button), either order, inside 0.4 s: W W LMB forward thrust, S S LMB the back
stab, A A / D D LMB the side slashes (`LUNGE_DOUBLE` 0.35 s between the taps, `LUNGE_PAIR` 0.4 s). A single tap
no longer fires one. Footwork: cuts curve through a passing pose (`SwordMoves.passing`); turning on the spot
steps the legs (`PilotMech.TURN_STEP_M`); the heavy cut's step-in follows the cut's direction.

**2026-10-19 (the Developer's playtest notes #4-#8, #10, #11):**

- **Swords per hand, as the rifles are** (`SwordCqb.toggle` / `_five_keys`): a sword on each pylon, 5 alone draws the
  right pylon's two-handed (anything out: all of it away); hold 5 and click (or hold the button and press 5, either
  order, gathered like H + click): 5 + LMB the left pylon's sword, 5 + RMB the right's, 5 + both both. Out on its
  own: two-handed; with the other one out: into its own hand (dual); already out: just that one back on its pylon
  (the other stays: the right going away leaves the left as THE sword, two-handed; the left going away puts both
  hands back on the right). While 5 is held a click is the pylons', not a cut, shot, punch or block
  (`SwordCqb.chord_held`, as H's). Cockpit: the right pylon's lever is 5 R BLADE (the right hand, as before), the
  left pylon's its own lever on the left pod, 5 L BLADE, pulled by the left hand (CockpitDress "blade_l"). F1, the
  HUD's pylon line and the grip toasts say so. One sword fitted, the knife, or the Type-92 fitted: 5 as before.
- **A cut's way is locked once chosen** (`SwordCqb._lock_tick`): a drag of `DRAG_LOCK` (40 px) since the press, or
  the wind-up held `WIND_MIN` with less; from then the mouse only turns the machine (the cut turns with the hull)
  till it's let go, a tap returns to the guard, or a parry / block cancels it. The flick before the press counts only
  when there's no drag after it.
- **The overhead comes down the middle**: `SwordMoves.aimed` re-derived the overhead's laid-back wind-up (pitch 128)
  as yaw 180 / pitch 52, so the cut swung round the right side; an unaimed pose is now left as authored.
- **One-handed backhand** (`SwordMoves.BACKHAND_W / _T`, `SwordCqb.BACKHAND_R` +-870): the far side's cut with a
  sword in one hand (the Type-92 in the other) is a backhand from in front of the other shoulder, down and out to the
  sword's own side; the own side keeps its diagonal. (Was: both drags gave the own side's cut.)
- **Clingers with no free hand** (the shield in one hand, the sword in the other): nothing pressed, the blade scrapes
  it off where it clings, one-handed (`_rip_start` false -> `_scrape_start`); the sword's hand and the shield's never
  grab or punch (`HandGrab.can_grab` / `hand_free`: holding LMB used to pull it off into the sword hand).
- Tests: `--sword-test=draw | lock | overhead | backhand` (SWORD TEST ... PASS), `--sword-drag-seq=x,y@s;...` (the
  drag each cut reads that long after its press), `--rk-pan` takes dx/dy; qa_sweep's cqb_* jobs; debug scene
  TYPE-92 SHIELD + TYPE-79: ONE ON THE HULL. Not networked: the cut's way and the per-hand state ride on the
  existing sword code (others see the sword moves as before; NET_PROTOCOL unchanged).

## Hand-carried Type-79 (the Developer 2026-10-20)

A TSF can carry a Type-79 **in a hand from the launch**, chosen at loadout, the way the Type-92 is simply in its
hand. It is already drawn at the start (no draw, no pylon), and it does not use the pylons: the pintle load is
chosen separately, so a hand sword can go with two pylon guns (57 mm / 87-P), or with a spare sword on a pylon.

**The combinations** (each hand: a gun (the default), the shield or a sword):

| Loadout | Hands | Buttons |
|---|---|---|
| Sword + gun | the sword in one hand, the rifle in the other | the sword's hand cuts (drag: the way); the other fires |
| Shield + sword | the Type-92 in one hand, the sword in the other | the sword's hand cuts (the far side a backhand); the shield's button held: block |
| Sword alone, 2H | one sword in the right, both hands on its grip, the left rifle on its hip | LMB cut, RMB parry / block; MMB one hand / two; H + LMB takes the left rifle out (the grip one-handed) |
| Dual swords | one in each hand | LMB attacks (drag up both, down thrust, left / right that sword), RMB the crossed block |

**Stowing (chosen: as the shield).** A hand-carried sword has no pylon to go back to, so it never goes away:
- 5 does nothing to it (the HUD says TYPE-79 IN HAND: NO PYLON TO STOW IT ON). No lever is pulled, because nothing
  on a pylon moves.
- H + that hand's button is refused (TYPE-79 IN THAT HAND: NO RIFLE, NO PYLON): no gun can be swapped into that
  hand, and it can't be dropped.
- H + the **other** hand's button holsters or draws that hand's rifle with the sword staying in its own hand. The
  grip goes one-handed to take the rifle; with the rifle on the hip, MMB gives two hands.
- Any pylon swords stay on their pylons as spares. 5 doesn't draw them while the hand sword is carried.
- It is lost only as any drawn sword is: with an arm it carries on in the hand that's left; with both arms gone,
  it's lost for the sortie. Out of the machine (pod, on foot) it's out of the hands; back in, it's in them again.

**Where it shows.**
- HUD: the hands line ("L HAND TYPE 87 412   R HAND TYPE-79   (NO PYLON)") in place of "5: back on its pylon".
- F1: TYPE-79 IN HAND.
- The pylon text shows "R PYLON TYPE-79" for a spare.
- The cockpit's BLADE levers stay home (it never came off a pylon).
- The hangar terminal: the TYPE-79 IN HAND row (NONE / RIGHT HAND / LEFT HAND / BOTH (DUAL) / TWO-HANDED; with the
  shield fitted, NONE / OTHER HAND) and a hands summary line (`Livery.hands_text`).
- The bug note's TSF line: the hands and the pylons.
- The model: the Blender Type-79 and the closed fists in the hand from the spawn, the same nodes as a drawn sword
  (`MechV3.fit_hand_swords` at the end of every MechModel's build: the player's, the wing's, other players',
  the hangar's).
- The cockpit: FpArms as for any drawn sword (the pylon's spare is never shown coming over).

**The wing.** A wingman with a hand sword (`MeleeAI.hand`) has it drawn always. It closes with the blade when
something is within `MeleeAI.HAND_R` (60 m), or always when it has no gun hand (2H, dual, shield + sword). With a gun
in the other hand it shoots with that hand while it isn't in a blade fight, and goes back to the gun when the
fight opens past `HAND_OUT` (220 m, not mid drive-by). It never fires the sword's hand: `Wingman._shoot` skips a hand with a
hand-carried sword, the Type-92 or a holstered rifle. The last two are fixed for every wingman.

**The data format** (for story / mission loadouts and the persona's "tsf"). These are livery keys, and
`Livery.normalize` accepts either form:

```
"hand_sword": "none" | "right" | "left" | "both" | "two"
```
- `right` / `left`: a sword in that hand, the other hand's gun (or the shield).
- `both`: dual.
- `two`: the right hand's sword, two-handed, the left rifle on its hip.

or per hand:

```
"hands": {"left": "gun" | "shield" | "sword", "right": "gun" | "shield" | "sword", "grip": "one" | "two"}
```

Examples:
- `{"hands": {"left": "gun", "right": "sword"}}` is sword + gun.
- `{"hands": {"left": "sword", "right": "shield"}}` is shield + sword.
- `{"hands": {"left": "gun", "right": "sword", "grip": "two"}}` is the 2H sword alone.
- `{"hands": {"left": "sword", "right": "sword"}}` is dual.

With "hands", the shield / shield_side follow from it. With the shield fitted, the hand sword is always the
shield's other hand.

- `Livery.apply_loadout(livery, loadout)` lays a loadout over a livery. Its keys: "pylons" or "pintle", "shield",
  "shield_side", "hand_sword", "hands".
- `Wingman.refit_loadout(loadout)` rebuilds a wingman with one.
- A debug scene's "player" or "wing" entry takes the same keys.
- Tests: `--hand-sword=right|left|both|two`.

**The wire (NET_PROTOCOL 61).**
- The livery code's 9th field is the HAND_SWORDS index.
- SwordCqb.code adds +1024 when the sword's other hand holds its rifle (a sword and a gun). The others' screens put
  that rifle in hand and the sword one-handed. Before, it showed on the hip with both hands on the sword.

**Code.**
- `Livery.HAND_SWORDS` / `hand_of` / `hands_text` / `apply_loadout`
- `MechModel.hand_sword` (mask: 1 left, 2 right) / `hand_sword_two`
- `MechV3.fit_hand_swords` / `hold_hand_swords`
- `SwordCqb.hand_mask` / `fit_hand` (the launch, and again once back in the machine)
- `MeleeAI.hand` / `guns_free` / `gun_hand`
- `RemotePilot._sword_in`

**Tests.** Four debug scenes, each with Tsukikage (slot 2) on the same hands beside a held group:
- HAND_SWORD_GUN, TYPE-79 IN HAND + RIFLE
- HAND_SHIELD_SWORD, TYPE-92 SHIELD + TYPE-79 IN HAND
- HAND_SWORD_2H, TYPE-79 IN HAND: TWO-HANDED
- HAND_SWORD_DUAL, TYPE-79 IN BOTH HANDS (DUAL)

`--sword-test=hand` checks:
- it's in the right hand(s) at the launch, the guns as they should be;
- 5 at 2 s leaves it in hand;
- the cut button held from 3 s cuts and lands;
- the Type-92 blocks at 5 s (its button held);
- MMB at 6.5 / 8.5 s switches the 2H grip;
- the wingman has the same hands, cuts with it, and fires no round from the sword's hand.

It prints SWORD TEST hand_<combo> PASS. The qa_sweep jobs are cqb_hand_gun, cqb_hand_shield, cqb_hand_2h and cqb_hand_dual.

Not yet: drawing a pylon's spare into the free hand alongside a hand sword. Others' screens don't see the MMB
grip on an empty-handed sword (as before).

## 2026-10-25: the HARD DASH and the boosted attacks

The Developer: "Alt+S + sword out with LMB does the same attack as S S + LMB." Left Alt + a way is the HARD DASH
(`scripts/hard_dash.gd`, `docs/hard_dash.md`), and its way counts as that way's DOUBLE TAP for the boosted
attacks. There is one path for both, `SwordCqb._lunge_keys`:

- A new `PilotMech.hd_count`, while the dash winds up, sets `_dbl_k` to the dash's way, exactly as a double tap
  does.
- The cut button pairs with it either way round inside `LUNGE_PAIR`.
- Alt + W, S, A or D then LMB gives the forward thrust, the back stab, the left slash or the right slash: the same
  attack id as W W, S S, A A or D D + LMB.

The difference is the shove:

- A double tap shoves the machine `LUNGE_V` (42 m/s) as before.
- A hard dash is the boost. The lunge adds nothing of its own (no shove, no propellant), and the cut is held
  (`_hd_cut`) for the arrival: a live BETA coming into the blade's reach on the way (`reach()` plus a lead for the
  speed), or the dash's brake.
- So it plays as dash in, then cut, the way an anime TSF lunges.

The boosted attacks now also work while hovering, both by the double tap and by the dash. They don't work in NOE
(the blade is braced) or HAF.

Test: `--sword-test=hdlunge` (the qa_sweep job `cqb_hd_lunge`, on sword_dummy with real keys) makes the four
attacks by double tap, then the four by hard dash. It prints SWORD TEST hdlunge PASS when the ways match: [0, 1, 2, 3]
both times.
