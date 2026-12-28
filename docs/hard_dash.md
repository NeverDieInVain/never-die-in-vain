# The HARD DASH (Left Alt + W / A / S / D)

## The Alt set rework (2026-11-11)

The Developer approved it: "M4 can be an ALT key backup / alternative key ... Whilst on the ground: Alt + Space = a big powered jump ... Alt + directionkey dashes like now, but increase the range to 150m. Allow rapid chaining of these moves, its only heat that should stop them. Whilst hovering: Alt + Space = a sudden up thrust to gain altitude ... Alt + directionkey = 150 m dash. Whilst NOE: Alt + Space = Altitude Gain, 50m (may change), ALT + W = forward dash that keeps the excessive speed it produces until air drag bleeds it off rapidly (to stop speed stacking), ALT + S = a HARD burn that throws you back 150m and kills your momentum, should be more punishing on G forces and fuel, ALT + A/D sideways burn 150m", and "alt + C in hovering and NOE, retroburn hard to the ground, say 50 to 100metres". Their aim: "a balance between the anime style movement without totally breaking physics and making it feel gamey and floaty".

Where this section and older text below disagree, this section is right.

| Move | Where | What it does now | Cost |
| --- | --- | --- | --- |
| **M4** (mouse side button, `XBUTTON1`) | everywhere | The same key as Left Alt (the "dodge" action, `Game.setup_inputs`): every Alt move and the latch | |
| Alt + W / A / S / D | legs, jump mode | ~150 m (`BURN` 0.71 s at `V` 120 m/s; measured 153-154 m) | 0.45%, 25 heat |
| Alt + A / D | NOE | ~150 m across the flight (`NOE_BURN` 0.71; measured 151 m) | 0.45%, 25 heat |
| **Alt + Space: THE BIG JUMP** | legs | Powered both ways (the Developer 2026-11-11 on the first cut: "double horizontal distance moved and double the height, it also feels very floaty, I want us to go up fast and go back down fast"). A 0.32 s deep crouch (the tell); a 0.35 s launch (~54 g) to `JUMP_V_UP` 160 m/s up, braked onto the apex by the units swung over (`JUMP_A_TOP` 125 m/s²): ~120 m in 1.48 s; a 0.2 s hang (`JUMP_HANG`); the units swing round and drive it down at `JUMP_A_DOWN` 90 m/s² to 105 m/s; the retro flare (lit when it needs ~16 g, `JUMP_RETRO`) brakes it to ~10 m/s down and the speed along to 20 m/s (`JUMP_FLARE_H`): down in ~2.0-2.1 s, ~3.7-3.8 s in the air, ~300 m along at ~80 m/s (`jump_vh`, flown by `jump_vy` / `jump_h`, the game's own step). On the legs under `LAND_SAFE` (no damage), a hard plant, a short skid, 0.6 s braced. The way WASD held leans it (none: the hull's heading); on the legs Space may come up to `HD_CHORD_LEGS` 0.2 s after Alt with a way held and still be the jump. Committed, in laser sight on purpose. The latch works if it meets a wall. Player only | **1.6%** (`JUMP_PROP`, ~3.5x a dash: the units flat out both ways), 25 heat |
| Alt + Space | jump mode / NOE | Straight up, `VERT_DIST` 75 m / `VERT_DIST_NOE` 50 m (tuning consts: the Developer may try 50-100), braked and held | 0.45%, 25 heat |
| Alt + C | jump mode / NOE | A hard retro-burn down 75 m / 50 m at 120 m/s, braked hard onto the mark, never under 6 m over the ground under and ahead (`_hd_floor`); refused at the floor | 0.45%, 25 heat |
| **Alt + W: the surge** | NOE | +80 m/s on top for 0.83 s (as before), then let go and it **keeps** the overspeed: a drag on the speed over NOE's top for the thrust (`_noe_ref`: cruise ~156 m/s, boosting its own) of `NOE_OVER_K` 0.7 x e + `NOE_OVER_K2` 0.004 x e² m/s² on top of NOE's own bleeds it off (measured +74 at let-go, +20 at 1 s, +6 at 2 s, +2 at 3 s). A surge never takes it past `NOE_OVER_CAP` **100 m/s over** (chained W's stop there: measured peak exactly +100). Pressed while flying backwards it adds as before (2044bcd1d) | 0.45%, 25 heat |
| **Alt + S: THE HARD BURN** | NOE | The units swung right round and flat out against the flight at `HB_A` 115 m/s² (~12 g sustained) till it's flying back at `hb_vb()`, then the same down to a stop: it's thrown `HB_DIST` 150 m back from where the flight would have taken it and ends with nothing along the flight (from 150 m/s: a stop ~100 m on over the ground in ~1.4 s; from a near stop: ~150 m back), then NOE control. A 60 g kick (`HB_G`; a dash's is ~41), the head thrown harder, the grey-out held flat out through it. Not cut short by a chained press until its recovery | **1.35%** (`HB_PROP`, 3x), **40 heat** (`HB_HEAT`) |
| Space Space | flying | Unchanged: the 50 m dash up | 0.45%, 25 heat |

**Chaining.** A fresh press may cut the dash under way short in its BRAKE or RECOVER (`PilotMech._hd_chainable`), never its burn or the wind-up's tell (which still plays). Not the big jump (its landing brace is its price) nor the hard burn till it's recovering. The units **don't cool from a dash's wind-up to the end of its brake** (cooling 25/s otherwise), so heat is the only limit: four chained back to back take the units to 100 and the fifth is refused (`hard_dash_chain4`). A dash every 3 s still never heats past 25 (`hard_dash_chain`). The latch's own window is untouched: while latched there is no dash input at all, only the latch's keys.

**The AI wing** flies the same `HardDash.V` / `BURN`, so its dashes are ~150 m too; its judgement (`_hd_think`) is unchanged (the reserve is per dash, and the AI never flies the big jump or NOE dashes). A lunge from 70-230 m now brakes in reach from further.

**Keys for the big jump.** It's Alt + Space with the legs on the ground. To lean it, hold the way first (running, strafing), then Alt and Space: on the legs Alt pressed with a way held waits `HD_CHORD_LEGS` (0.2 s; 0.09 elsewhere) for Space or a fresh key, and only then dashes the held way. Alt then a fresh way key fires at once as ever.

Tests: `big_jump`, `big_jump_left`, `hard_dash_chain4`, `hd_noe_overspeed`, `hd_noe_overspeed_chain`, `hd_noe_hard_burn`, `hd_m4`, `hd_space_space`, and the older `hard_dash_range` / `_hover` / `_noe` / `_vertical` (now in jump mode) / `_vertical_noe` with the new ranges; the keys are in each scene's "about". `--realkeys` takes `M4` for the side button.

## Before the rework

> **On trial, 2026-11-06:** every dash, Alt + Space and Alt + C included, covered about 100 m (the Developer: "standardise it a bit, dash should move us approx 100 metres"). Older numbers below describe the tuning before that; git tag `dash-before-100m` is the code before the change.
>
> **NOE Alt + W while flying backwards** (turned round; 2026-11-06, "its all about additive momentum"): the 80 m/s push adds to the backward speed and stays, with no brake-back, and it is always at least enough to stop you. From -36 m/s you end at about +44 (slowed first: a zap forward); from -120 you stop dead and the flight's own thrust takes over (turned at speed: momentum killed). Flying forwards, the surge no longer brakes back (2026-11-11: the overspeed drag above).

The Developer, 2026-10-25:

> "make ALT+movement key give a large / HARD / high G dash that covers significant ground (anime/VN style), that
> pilots can use (the more skilled the pilot, the more appropriate the use). It should combine with the swords'
> directional attack system..."

Widened the same day:

> "it's for faster, more dynamic combat and agility. I think the current Alt when in jump flight mode is a slightly
> pathetic boost or dodge."

So the dash is one move in every mode but HAF.

The Developer, 2026-11-05, the vertical one:

> "Add an Alt+Space and Alt+C move, to quickly adjust vertical height, by say 20 m or 25 m - for emergency jumping
> over Destroyer-class and getting under sudden laser ceilings while targeted."

So Alt + Space is the dash UP and Alt + C the dash DOWN (see **The vertical dash** below).

## Where the code lives

| What | Where |
| --- | --- |
| The move's numbers, the profile, the AI's judgement | `scripts/hard_dash.gd` (`HardDash`) |
| The player | `PilotMech._hd_input / _hd_start / _hd_light / _hd_step / _hd_end`: one routine, tuned per mode (`hd_skim` on the legs, the air dash on the units, `hd_noe`) |
| The AI wing | `Wingman._hd_think / _start_hd / _hd_step / _hd_vertical`: the same profile and costs, chosen by skill |
| The sword | `SwordCqb._lunge_keys / _lunge / _hd_cut_tick` (see `docs/cqb_module.md`) |
| The cockpit | `CockpitDress.update`: the left hand slams the throttle to its stop and the right jinks the stick the dash's way; on the brake, the throttle is hauled back. UP: throttle to the stop, the stick hauled back into the lap, both feet stamped down; DOWN: throttle punched forward, the stick shoved hard forward, back on the heels |
| The vertical one | `PilotMech._hd_vert_step / _hd_vert_settle / _hd_floor / _hd_down_ok`, numbers in `HardDash.VERT_*` (`K_UP`, `K_DOWN`, `vert_speed`) |
| The latch | `PilotMech._wl_* / wall_latch`, `MechModel._brace_pose`, `HardDash.LATCH_*` (see **The latch**) |
| Others' screens | the state's `PilotMech.HD_BIT` (65536; NET_PROTOCOL 76): the plant's skid and the kick's roar. The skim, plume and wash come from the speed, throttle and height, which are already sent |

## The move

Phases: WIND, BURN, BRAKE, RECOVER. There is no cooldown: the next can go as soon as it's recovered.

1. **WIND.** On the legs, a 0.14 s crouch. This is the tell, and it shows on the network as the jump crouch bit.
   In the air the hull leans for 0.08 s instead.
2. **BURN.** The units slam to full over 0.3 s (the RAMP), from the speed already going that way up to V. The
   machine holds V for BURN s.
3. **BRAKE.** The units swing round and retro at 150 m/s² (about 15 g), down to 20 m/s.
4. **RECOVER.** The machine is braced: no moving, jumping or dashing. This lasts 0.45 s on the legs and 0.25 s in
   the air or in NOE.

The dash is committed from the wind to the end of the recovery:

- No steering, no Space or C.
- No pivot or spin.
- No Ctrl (NOE on or off).
- No NOE kicks.

Being knocked down, pinned, HAF, the formation lock or losing the units ends it.

| Way | V (m/s) | BURN (s) | Kick G | Distance (design) | Measured in game |
| --- | --- | --- | --- | --- | --- |
| W forward | 140 (~500 km/h) | 1.1 | ~48 g | 239 m | 242 m (legs and units) |
| S back | 100 | 1.1 | ~34 g | 157 m | 160 m |
| A / D aside | 120 | 1.05 | ~41 g | 191 m | 194 m |

- The kick G is the ramp's acceleration. The brake is about 15 g.
- The old Alt jet dash was 72 m/s for 0.5 s, about 85–90 m.
- A whole dash takes about 2.6–2.8 s. Then the next can go at once.

### Per mode

**On the legs (`hd_skim`).**

- The burn skims 2.5 m off the ground and reads the ground 0.12, 0.3 and 0.55 s ahead to lift over rises.
- If it touches a rise, the units lift it straight back off. It never runs along the ground at that speed, so the
  bank-crash rule can't trip on gentle ground.
- In the burn's last 0.2 s it comes down onto its feet, following an upslope the way it's going, not into it.
- The brake is a plant: feet braced, a skid (`skidding`: main.gd's ploughed dirt, `MechModel.sliding`), a stomp
  and a jolt.
- Then the braced recovery.

**In jump mode (hovering, or high on the units).**

- The same profile, flown at its height. The hover's own hold, or a level hold on the lit units, keeps the
  height.
- It retro-brakes in the air.
- Distances are the same as on the legs.

**In NOE (`hd_noe`, `HardDash.NOE_*`).** The same slam, added on top of the flight. The profile is an extra speed
along the way, over what the machine was already doing.

| Keys | Effect |
| --- | --- |
| Alt + A / D | A sideways slam of 120 m/s, braked back out at the end: about 192 m across the flight path, then straight again |
| Alt + S | A retro slam: 100 m/s off the flight speed in the ramp (a third of a second), never past a stop. It stays off |
| Alt + W | A surge: 80 m/s on top for 1.1 s, then let go, and drag takes it back. Measured: 586 to 872 km/h |

NOE keeps its own height and turn throughout.

- The old Alt-held NOE blasts are retired (`PilotMech.NOE_ALT_BLASTS = false`; the code stays for an A/B).
- The tapped A / D / S kicks are unchanged.
- A tap with Alt down was never a tap, so the two don't clash, and no kick fires during a dash.

### Keys

Either key may go down first.

- **A way pressed while Alt is held** fires at once. The fresh key decides: running on W, Alt + D dashes right.
- **Alt pressed while a way is already held** waits `HD_CHORD` (0.09 s) for a fresh way key, then goes the held
  way. W is held to run and to fly NOE, so Alt then D must not fire forward on the Alt.

Mid-dash (wind to the end of the recovery), overheated by Shift, dry, with the units cut or with no legs on the ground, the press is swallowed
(`hd_refused`). The old move does not fire in its place.

### What it replaced

**On the legs:**

- Alt + A / D was the sidestep hop. It duplicated Q / E, which keep the hop.
- So Alt + a way on the legs is the hard dash now.

**On the units:**

- Alt + A / S / D was the jet dash (the "slightly pathetic" one).
- An old autopilot's "jump" + a way still fires the old jet dash (tests written before Alt), and the AI wing's
  quick dashes still fly its numbers.

**In NOE:** Alt held was the blasts.

Q / E stay the hop on the legs and the jet jink in the air.

## The vertical dash (Left Alt + Space / Left Alt + C)

> **Space Space (2026-11-09):** Space twice within `CUT_TAP` (0.35 s) when already flying (NOE, or in the air on the units; not HAF) is this dash up, `SPACE_DIST` 50 m, for hopping an obstacle. The Developer: "alt + space is hard to press". On the legs Space Space still lights the units.

The same move on the vertical: the same phases (wind, burn, brake, recover), the same costs (0.45% propellant, 25
heat, no cooldown), the same jolts, `g_event`, G grey-out and clinger shedding at the kick, and the same `HD_BIT` to
other machines (they see the climb or dive, the units flat out and hear the kick's roar; nothing new on the wire).

| | |
| --- | --- |
| Distance | `VERT_DIST` 25 m up or down |
| Speed | `VERT_V` 50 m/s (180 km/h), reached in `VERT_RAMP` 0.12 s (~42 g kick) |
| Brake | `BRAKE` 150 m/s² (~15 g), read off the height left so it stops on the mark, no overshoot |
| Time | ~0.75 s from the kick to the new height; with the lean ~0.85 s, with the crouch on the legs ~1.0 s |
| Then | the braced moment (0.25 s), then held at the new height |
| Floor | a down dash never goes under `VERT_MIN_AGL` (6 m) over the highest ground under it and ahead along the way it's going (`VERT_LOOK`: up to 1 s ahead; NOE's floor includes the sea). It re-reads the ground every step, so rising ground pushes the floor up. Already at the floor, Alt + C is refused |

Per mode:

- **On the legs.** Alt + Space: the crouch (the tell), then a unit-assisted pop straight up ~25 m. It ends in jump
  mode with the assist off, holding that height (as Space Space would): C brings it down onto the legs, X catches
  it low. Alt + C on the legs does nothing (swallowed).
- **Jump mode (hovering, or on the lit units).** Up or down ~25 m, braked, then held there: with the terrain assist
  on, at that height over the ground; off, at that world height. Lit units without the hover end in jump mode.
- **NOE.** A sharp climb or dive of ~25 m and level again at the new height: the assist's held height (`noe_agl`)
  is set to it. The flight's speed and turn carry on throughout.
- **HAF.** Not there, as the other dashes.

Keys, as the flat dash: either may go down first. Alt held, a fresh Space / C fires at once. Space / C held, then
Alt: after the `HD_CHORD` window, a held Space / C goes vertical even with W held (W is held to run and to fly NOE).
A fresh W / A / S / D in the same step as a fresh Space / C goes the flat way.

With Alt down, Space and C belong to the dash only:

- no leg jump, no climb, no descent, no Space Space (the units lit), no C C (the units cut);
- a C that went down just before the Alt doesn't count toward a C C either;
- Space held on after the dash isn't a fresh press when Alt goes up.

It doesn't change the laser rules: going up still puts you in the Laser-class's sight. It is the emergency move over
a Destroyer-class's charge or under a laser ceiling coming down on you, not a free lift: held there afterwards, the
hover burns its fuel as ever, and every dash costs the same heat (four in quick succession still overheat the units).

The AI wing doesn't fly it (no change to `Wingman`). The sword's lunge ways are the four flat ones only.

## The latch

The Developer, 2026-11-09:

> "if you alt dash into something like a building, you enter a brief latch mode where if you tap a direction key you shoot off in
> another dash at that angle, e.g. if i dash straight at a building in front, latch, then hit A, I jump boost off it vaguely left at
> like a 45 degree angle or something"; "S would just be back the way you came, yes build it and allow for fort class"; "it will need a
> suitable animation where the legs brace against the thing latched to"; "the legs just come off and you either hover or drop to the
> ground".

A level hard dash (any mode that has one; not the vertical one) that meets a surface in its burn or brake, no more than about 53 degrees
off square (`HardDash.LATCH_SQUARE`) and at 18 m/s or more, stops dead instead of crashing, feet on it, for `LATCH_T` (0.6 s): a heavy
jolt, a G event, the impact, sparks, and the cockpit gesture (both hands hauled back). Only a hard dash latches: flying or boosting into
a wall is as it was, and so is a scrape.

| Surface | Route | Notes |
| --- | --- | --- |
| Hard solids (walls, the SEAWALL's faces, landmarks, rocks, the mock city, the Hive's walls) | `main._props_collision` | Any `Props.collide` push; its top found by looking up it (`_latch_top`) |
| Buildings | `main._prop_strikes` | Huts and up (`LATCH_MASS`). A latched-on building isn't broken; a shed, a greenhouse or a fence still bursts |
| Cliffs, terrain faces | `PilotMech._wl_terrain` from `_ground_contact` | Slope steeper than about 40 degrees (`LATCH_SLOPE_NY`) |
| Fort-class | `main._latch_forts`, `FortClass.latch_hit / latch_point` | Legs (foot to knee, knee to body) and hide; not asked unless a dash is under way. It rides with the point it hit |

A **fresh** key press in that time, no Alt needed, kicks off. The keys go by where the hull is facing now: the key pointing most nearly away from the surface (`_wl_away`) goes straight off it, the way it came; the two pointing along it go 45 degrees off it that way; the one pointing into it, or Space, goes up and over. An oblique arrival goes by the nearest of the four. Facing the wall that is S back, A / D 45, W up; backed into it W straight off, A / D 45, S up; left side to it D straight off, W / S 45 forward and back along it, A up. The kick-off is a real hard dash through `_hd_start` (wind, burn, brake, 25 heat, the usual propellant, no cooldown, HD_BIT), and it latches again if it meets another surface.

| Key | Goes |
| --- | --- |
| Along it | 45 degrees off the surface's normal, along it that way |
| Away from it | Straight back the way it came (the reverse of the incoming dash, not the normal) |
| Into it / Space | Up the face and over: a vertical dash to `LATCH_CLEAR` (14 m) over the top, `LATCH_OVER_V` inward once clear of it. Refused on an interior map (no sky in the tunnels) |

Faced with the wall, the view swings round to the way it's leaving as the dash fires: A / D over `LATCH_SWING_T`, S the full half turn over `LATCH_SWING_BACK_T` (0.5 s, a shade quicker than the rotation burn's 0.6), up not at all. It is laid over the heading and the mouse's target alike, so the mouse is never fought. Direction and distance are untouched. Backed or side-on to it there is no swing: the pilot can already see.

The hull's real facing decides the brace: faced with it, the front pose (`_brace_kind` 0); its back to it, a sprinter on the blocks (thighs under it, knees out, shins back to the wall, toes down, heels up; 1); side-on, rolled off it with the feet staggered along the wall under the nose (2). On both of the last two the jump units are swung clear of the wall.

Overheated, dry or with the units cut, the latch happens but a key is refused (`_hd_can`) and the feet let go at once.

**No key.** The legs come off, no push, no fuel. In jump mode with the hover on it holds there hovering; dashed from the legs or on units not holding it, it drops and lands by the usual rules; in NOE it's back to NOE control at that height (its own rule, `_noe_still`, then eases a stopped NOE into a hover).

**In NOE** the kick-off flies the level dash's profile from a stop rather than NOE's additive one: there's nothing to add to at a standstill, and NOE's S is a retro that can't throw it backwards. It's braked at the end like the level dash, then NOE control.

**No immunity.** BETA can reach it; a blow that knocks it down, pins it or throws it ends the latch by the routes they already go by (`_hd_abort`), a shove that only adds speed by `_wl_step`.

**The legs.** `MechModel._brace_pose`, the legs' own IK to an arbitrary surface, from the surface's normal and `LATCH_OFF` alone: the hull leant off, the balls of the feet on it with the heels a little off (the ankle never past `BRACE_ANKLE_MAX`), one foot higher and its knee deeper, the pelvis leant, rolled and yawed to that foot, the chest crunched and counter-turned, the rifles flung forward on the blow then tucked wide, the hips driven in over the first 0.15 s and then held. On kick-off the feet stay put, the lower leg longest, and the legs straighten behind the machine. Facing (the pilot's yaw) doesn't change, nor does the cockpit camera's position.

**Others' screens.** No new data and no `NET_PROTOCOL` bump: the state's HD_BIT with the crouch bit off the ground plus a unit "velocity" means braced, and that velocity is the surface's normal (a braced machine isn't going anywhere), `PilotMech.pack_state`, `RemotePilot`.

Tests (debug scenes, `--hdlog`, keys in the scene's "about"): `latch_a`, `latch_s`, `latch_w`, `latch_none`, `latch_legs`, `latch_chain`, `latch_fort`, `latch_noe`, `latch_noe_none`, `latch_boost`, `latch_glance`, `latch_cliff`. HDTEST at the end of each; LATCH lines through it. `--bracecam=front|side` frames the feet on the surface.

## Costs

Retuned 2026-10-25. The Developer: "I don't want to punish players for high-skill play by guzzling fuel and
resources." The cost is the commitment: a dash can't be steered or cancelled, and it ends braced.

| Cost | Detail |
| --- | --- |
| Propellant | **0.45% of a tank** a dash (the old jet dash's), times the sortie's `burn_scale`. It was 3% for a day. For scale: an NOE kick is 0.6%, the spin 1.5%. Twenty dashes is 9% of the tank |
| Heat | **25 a dash** (of 100; the Developer 2026-10-25, "for now", against spam). The usual cooling (25/s) takes it off in a second, so a dash every second or so stays cool; four in quick succession overheat the units (no dash or boost till they cool). Shift held through a dash adds boost's heat on top. `hd_chain` (a dash every 3 s) checks none is refused and none starts above 30 |
| Cooldown | **None.** The next goes as soon as the last is recovered |
| Recovery | **0.45 s** braced after a plant (0.25 s in the air or NOE): a sitting target, after a committed, unsteerable dash |
| G-strain | Felt in several places, listed below |
| Clingers | A load saps it like any thrust (`thrust_factor`). With 4 on, the dash went 127 m at 84 m/s |

The G-strain is felt as:

- **The jolt:** 1.6 at the kick, 0.9 at the brake, 1.0 at the plant.
- **The head:** thrown against the way it goes (`Cockpit.head_vel`).
- **The HUD grey-out:** `g_move` at 1.0 through the kick and 0.55 through the burn, from the side the pilot is
  thrown to, then a tunnel on the brake.
- **The `g_event(strength)` signal:** about 34–48 at the kick and about 15 at the brake, both in g. This is the
  hook for the passenger G-strain and heartbeat (docs/cockpit_access_eject_rescue.md: "any sudden high G
  manoeuvre adds strain"). Nothing listens yet.

## Clingers

The whip of the kick throws them, as hard as the spin:

- The first one goes with a 0.75 chance, and if it went, a second with 0.4.
- The plant adds 0.35 for another.

Tested: 4 latched, 3 dashes, all thrown (`hd_clingers`). The spin is still the cheaper shake, at 1.5% propellant
and no 2.5 m skim.

## The AI wing

There is one rule for every wingman in every mission: `Wingman._hd_think`, every think (0.3 s), in the shared AI
layer. Missions don't touch it. Skill comes from PILOT CLASS `skill.hd` (data/pilot_ranks.json):

| Class | hd | Chance a think when a moment plainly calls for it | Blunder chance a think (rattled) | Fuel kept back |
| --- | --- | --- | --- | --- |
| ROOKIE | 0.15 | 0.022 (it goes late, if at all) | 0.0072 (about 1 a minute in the thick of it) | 3.8% |
| PILOT | 0.40 | 0.16 | 0.0036 | 8.6% |
| VETERAN | 0.70 | 0.49 | 0.0009 | 14% |
| ACE | 0.92 | 0.85 (practically at once) | 0.0001 | 18.5% |
| KENSEI | 1.0 | (the player's alone) | | |

The moments:

- **destroyer:** a Destroyer-class charge it reads (`_dz_read`). With the chance, the hard dash goes off the line
  instead of the quick jet dash.
- **breakout:** boxed in (three quarters round it crowded, 8 or more close) or Tank-class on the hull. It goes out
  the open quarter. A green pilot waits for three clingers, not two.
- **laser:** a Laser-class charging on it. It dashes across the line, a little away, and down onto the deck.
- **lunge:** its blade's foe 70–230 m off on its feet. It dashes in and brakes in reach (`HardDash.burn_for`),
  and MeleeAI cuts as it arrives.
- **blunder:** green pilots only, rattled (BETA close, stress up). A dash any way, into them or not, burning fuel
  they needed.

With no cooldown on the move, the AI paces itself: after a dash it waits `HardDash.AI_GAP` (2.5 s) before the next
breakout, lunge or blunder. A fresh charge on it or a laser charging on it goes inside that gap. So an ACE dashes
when the moment is there, not nonstop. The fuel kept back is for the way home (`RESERVE_AI` 20% at the top): with
the dash this cheap, a skilled pilot never runs dry on it, and a green one dashes with whatever is left.

Emergencies (the charge, the swarm, the laser) are instant, even while an order is being said. The lunge and the
blunders wait out an order (ORDER PACE: `go_delay`), and scripted story pilots never do them on their own.

The AI's dash is the player's profile in `_dz_step`. It skims 2.5 m under the laser ceiling, or holds its height if
it started above 12 m. It sends HD_BIT and the crouch, so clients draw it the same way.

## Jet sounds (2026-11-11)

The Developer asked for more jet-engine sound on the dash and the big jump. `scripts/jet_audio.gd` (JetAudio, `Game.sfx.jet`)
layers recorded jet takes over the existing kicks (`jet_burst`, `jet_retro`, `whoosh`, `jump_push`, the plant):

- **Dash, all modes:** `jet_spool` in the wind-up; `jet_roar` (afterburner) and `jet_whine` (turbine) held through the
  burn; at the brake they fade out (0.18 s), `jet_retro_blast` and `jet_spooldown` play.
- **Big jump:** `jet_big_spool` in the crouch; `jet_big_launch` and a lower `jet_whine` held through the climb, faded at
  the hang; `jet_big_dive` held while driven down; `jet_big_flare` at the retro flare; a slower `jet_spooldown` at the plant.
- **Heard from:** the seat (`GunAudio.inside`) through a 2.6 kHz low-pass with the low end up, or outside full band.
  Another machine's dash (Wingman, RemotePilot) gets its own voice that follows the machine: distance fade, air
  low-pass, pan, and Doppler from the closing speed. Everything ducks 5 dB under a radio line (`CockpitAudio.radio_duck`).
- **Flight bed (More TSF-Lore sound, 2026-11-11):** see the next section.
- **Sources:** ElevenLabs takes in `sound-inbox/sfx_gen/` (dj_*, bj_*, rv_*, tw_*, ts_*, ab_*), each passed by
  `tools/sfx_qc.mjs`. `python tools/jet_sfx.py` trims them, matches loudness to -14 LUFS and writes `audio/sfx/jet_*.ogg`.
  `--hdlog` prints a JETSFX line for each one played.

## More TSF-Lore sound: the flight bed (2026-11-11)

The Developer: "the other modes e.g. noe need similar SFX, a general re-work". `JetAudio.bed()` (called by CockpitAudio
every frame) plays a jet bed under every mode the units are lit in (NOE, HAF, jump mode, hover, any burn):

- `jet_bed_roar` (torch roar + low rumble): level follows the flame (fast attack, quick cut); pitch rises with throttle,
  boost and airspeed. `jet_bed_whine` (turbine whistle ~3.8 kHz, own bus `JetWhine`): level and pitch follow the RPM,
  which spools up fast and runs down slowly, so a cut leaves the whine trailing off. `jet_bed_seat` (the engines
  through the airframe) from the seat only.
- From the seat the roar goes through the hull (2.6 kHz low-pass), but the whine keeps its top (9 kHz) and is lifted
  over the wind, so the cockpit still hears a turbine. The dash's `jet_whine` uses the same bus.
- The units lighting: `jet_light`; cut out of the air (C C, landing): `jet_cut`. A kick in flight (mode switch, boost,
  climb): a quiet `jet_spool`; a retro kick: `jet_retro_blast` (none of these during a hard dash, which has its own).
- Wingmen and co-op pilots with lit units: the 3 nearest within 1.5 km each get one `jet_bed_far` voice (roar + whine)
  with distance fade, air low-pass, pan and Doppler; pitch and level from their throttle.
- `jet_body` / `jet_hard` (CockpitAudio) stay as the low body, 3-7 dB down. Everything ducks under radio lines.
- Sources: ElevenLabs loops (`SFX_LOOP=1 node tools/sfx_gen.mjs`, takes `fb_*`, `jl_*` in `sound-inbox/sfx_gen/`), each
  passed by `tools/sfx_qc.mjs`; `python tools/jet_sfx.py` builds them. Reel and clips: `sound-inbox/flight_jets/`.
  Tests: `--nosysvoice` silences the onboard computer's callouts for sound captures.

## Tests (tools/qa_sweep.py)

| Job | Checks |
| --- | --- |
| hd_distance | On the legs with real keys: each way's distance and ~0.45% propellant, and one press refused mid-dash (HDTEST four_ways) |
| hd_chain | Ten dashes chained back to back on the legs: none refused, the units never overheated, about 4.5% propellant in all (HDTEST chain) |
| hd_hover | The same in jump mode at 20 m (HDTEST air_four_ways) |
| hd_noe | NOE: the side slams' distance across, the retro's speed cut and the surge's gain (HDTEST noe_slams) |
| hd_clingers | Four Tank-class on the hull: fewer after (HDTEST clingers_shed) |
| (debug scene) hard_dash_vertical | On the legs: Alt + Space twice, Alt + C twice (the second clamped at the floor), one more Alt + C refused at the floor (HDTEST vertical) |
| (debug scene) hard_dash_vertical_noe | NOE at 120 m/s, Space / C first then Alt: up, up, down, down, down to the floor (HDTEST vertical_noe) |
| cqb_hd_lunge | The four boosted attacks by double tap and by hard dash give the same ids (SWORD TEST hdlunge) |
| hd_ai_by_class | A ROOKIE, a VETERAN and an ACE against packs and Destroyer streams (HDAI by_class) |

`hd_ai_by_class` passes when:

- the ACE makes at least one well-judged dash;
- the ACE takes its moments at least as often as the ROOKIE, where both had five or more;
- the rule from the class data rises with the class and the blunders fall.

The by-class counts are stochastic and small per run. The rule check is the deterministic part.

Logs: `--hdlog` (HARDDASH start / end / refused), `--wingdodgelog` (WINGHD), `--gesturelog` (GESTURE hard_dash).

## Open questions for the Developer

- **The bracing.** 0.45 s braced after a plant (0.25 s in the air): the Developer will review it in play.
- **The G figures** (about 34–48 g at the kick) are anime numbers. Is a visible G meter wanted, or the passenger's
  strain only?
- **NOE surge and retro.** These are an interpretation: the retro stays off, and the surge decays with drag.
  Should the retro be able to throw it backwards, or the surge hold longer?
- **AI in NOE.** The wing doesn't hard-dash in NOE (formation flight). Their NOE evasion is the formation's.
- **The AI's breakout and laser moments** are wired and logged, but the debug scene's latch trigger doesn't reach
  wingmen, so the class test sees mostly Destroyer dodges. A sortie run with `--wingdodgelog` shows them all.
- **The cheap sidestep is gone from Alt.** On the legs Q / E is still the hop, but players used to Alt + A / D for a
  small Tank-pounce dodge now get a 190 m dash. Keep it that way, or make a quick tap of Alt a hop?
