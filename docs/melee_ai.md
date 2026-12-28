# Melee AI: AI TSFs with the Type-79 (built 2026-10-18)

The Developer's brief: AI-flown TSFs (wingmates and hostile TSFs) fight with swords / knives against BETA and
against other TSFs (duels). Each picks its approach tactically (an NOE drive-by slash at speed, fighting on foot,
boost jumps to open or close distance) and switches as the fight changes. Skill by pilot class: a rookie is
useless, a PILOT rubbish, a VETERAN competent but no god, an ACE by their own style (some frightening, some
merely competent). The hidden class (KENSEI) has a block in the data for the player's future use only: no AI
ever flies it (an AI given it fights as an ACE).

Code: `scripts/melee_ai.gd` (MeleeAI), one per V3 / Kagerou Wingman (`Wingman.melee`), made at its first tick.
Data: `data/pilot_ranks.json`, each class's `melee` block and `ace_styles`. Scenes: `data/debug_scenes_melee.json`
(the CQB AI page). `--no-melee-ai`: none at all (the before).

## Same blade as yours

Nothing parallel: the AI plays SwordMoves' poses on its model (sword_act / sword_u / sword_seq / sword_cut_r, the
NOE brace and its raised / down holds), uses SwordCqb's numbers (SLASH_DMG, ARC_DMG, BRACE_*, PARRY_WIN, GUARD_TAKE,
PARRY_STUN, LUNGE_V, STEP_IN_V, SCRAPE_*), and its blade's sweep is tested tick by tick the way yours is (forte,
middle, tip against the BETA near it: Swarm.hit with hit_sword, so its kills leave the sword corpses). A cut on
another TSF is tested against its body (DuelPuppet's capsule) and goes through that TSF's own parry / guard. A
hostile's cut on you goes through SwordCqb.defend (your parry stuns it: `parried_by_player`) and the Type-92's
ShieldBlock.defend. Your cuts reach a hostile through the "sword_target" group, as the dummy's.

Its own defence: `Wingman.take_damage` hands every melee blow (SwordCqb.MELEE: Soldier bites, Grappler swipes and
slams, rams, TSF blades) to `MeleeAI.defend` first: a parry in its window stops it whole and stuns the attacker
(Swarm.parry_stun), the guard halves it (a slam still knocks it down, as yours). Tank-class leaping at it meet its
blade in `Swarm._latch_on` (`meet_leap`), as yours do.

## The modes (re-thought every 0.3 s, at least 2.5 s in one unless it's an emergency)

| Mode | What | Good for | Costs |
|---|---|---|---|
| foot | on the legs at the blade's length (its spacing rolled with its error), circling a little, the wind-up (its tell) and one of the four cuts (chop, either diagonal, the thrust) with the step in; parries / blocks / steps out of what it reads; a boosted lunge (the player's 42 m/s thrust) over the last metres; the low spin into a ring of small ones | a lone Grappler-class, a TSF duel, low propellant | slow; the small ones get on it |
| noe | the drive-by: flat out (82 m/s) low over the ground, the blade braced out at the side (raised for the tall, down for the small: the tip cuts what it flies over), lined up to pass close (its line error by class), on 150 m past, round and again | Destroyer-class (never from the front), Laser-class, a crowd of small ones, a TSF far off, hit-and-run when hurt | propellant all the way (the NOE burn) |
| boost | a jump on the units: in over the gap and down into an overhead cut as it lands, or back out of a crowd / away | closing 40-150 m on something big; getting out of a crowd or two clingers | 3.5 % propellant a jump; under the Laser-class ceiling only |

The sensible choice is MeleeAI._sensible (the target's kind and reach, the crowd round it, propellant, its hull,
whether a TSF foe is coming past in NOE); a pilot's `tactics` decides how often it muddles instead (a random mode:
a rookie charging on foot into the pack). The Destroyer-class charge dodge (`_dz_step`) and the laser ceiling stay
on top of all of it.

## When it fights with the blade

- `forced`: a debug scene's `"melee": true`, or the BLADES order (`MeleeAI.order_blades`, the scene trigger
  `{"do": "blades", "on": true}`). Orders go through OrderPace: after the words, a human beat, then the flight one
  by one (`Wingman.order`). GUNS (`on: false`) puts the blades away.
- On its own, with a sword fitted (a pintle load with one: `empty`, `t87sword`, `ac57sword`, `dualsword`): out of
  rifle rounds, or a Grappler-class (or a TSF) within 70 m and its class / style likes the blade (`WANT`, rolled
  once an encounter: a rookie never, a berserker nearly always). Never for a Destroyer-class.
- Taking it up waits a human beat (its read time x2 + 0.3-1 s) and the order pace (`go_delay`).
- Nothing within 420 m for 6 s (and not forced): the blade goes back on its pylon, the guns again.
- WEAPONS HOLD, a panic, a story post, a lost jump unit: no blade fight.
- No sword fitted: the Type-65 knife for what clings to it (out of the forearm into the left fist, a stab in, off
  and dead, back). With two hands on a sword: the scrape (SwordMoves "scrape").

## The classes (data/pilot_ranks.json "melee")

| Key | What | ROOKIE | PILOT | VETERAN | ACE |
|---|---|---|---|---|---|
| read | s before it acts on a blow it's seen | 0.6 | 0.42 | 0.26 | 0.18 |
| read_p | chance it reads a blow at all | 0.3 | 0.5 | 0.72 | 0.84 |
| parry | of those read, the share it parries (else blocks; a slam: steps out) | 0.25 | 0.3 | 0.45 | 0.55 |
| timing | s of error on its parry and its falling cut | 0.3 | 0.17 | 0.09 | 0.065 |
| whiff | chance a cut starts out of reach | 0.45 | 0.25 | 0.1 | 0.06 |
| space | m of error holding the blade's length | 6 | 4 | 2.2 | 1.5 |
| tell | s it holds the wind-up (its tell) | 0.95 | 0.75 | 0.52 | 0.42 |
| vary | chance a cut isn't the overhead chop | 0.15 | 0.35 | 0.7 | 0.9 |
| tempo | s between its attacks | 1.6-3.4 | 1.3-2.7 | 1.0-2.1 | 0.8-1.7 |
| recover | x its recovery (open longer) | 1.7 | 1.35 | 1.05 | 0.95 |
| panic | panics a second under pressure (flailing cuts or bolting) | 0.3 | 0.1 | 0.015 | 0 |
| counter | chance it counters after its parry | 0.05 | 0.25 | 0.55 | 0.75 |
| tactics | chance its mode is the sensible one | 0.3 | 0.55 | 0.82 | 0.92 |
| pass_err | m of error lining up a drive-by | 10 | 6.5 | 3.2 | 2 |
| lunge | how readily it lunges | 0.05 | 0.25 | 0.55 | 0.75 |
| feint | chance a wind-up is a feint | 0 | 0 | 0 | 0.05 |
| draw | x the draw's time | 1.6 | 1.25 | 1.0 | 0.9 |

**Aces** (`ace_styles`, laid over the ACE block, picked once per pilot off their roster id / callsign, weighted;
`cast` fixes a story pilot's: Kurenai is a duelist): BLADE MASTER (kenjutsu: frightening), COUNTER-FIGHTER
(duelist: waits, parries, punishes), BERSERKER (relentless, poor defence), MARKSMAN (gunner: an ace with a rifle,
a merely competent blade, 30 %), SOLID (steady). A debug scene's `"ace"` names one.

**KENSEI** has a `melee` block marked `player_only`: data only. `PilotRanks.melee` never hands it out.

Nothing is tuned toward easy wins: a veteran parries about half of what it reads and an ace's tells are short.
Hostile aces are meant to be hard.

## Hostile TSFs

A debug scene's wing entry `"hostile": true` makes that slot an enemy (`Wingman.hostile`: no radio): its MeleeAI is
the puppet and drives it whole. `"foe"`: "me" | "wing" | "any"; `"spar"`: gets back up after DOWN_T; `"modes"`;
`"hp"` (its own pool, 150: a heavy cut of yours does 28, five or six clean ones). `"duel": true` is the old sparring
partner (DuelPuppet, now a hostile MeleeAI held to its legs, going for you), with `"class"`.

## TSF v TSF flights

A debug scene's `"hostiles": [...]` puts enemy TSFs beyond the four pilot slots (slots 11+, callsigns E1, E2 ...;
each its own class / ace / pylons / foe / modes / hp), driven by their MeleeAI. Each side picks the nearest enemy
(the wing a hostile TSF first), so mismatches and ganging-up happen on their own. Scenes: `cqbai_flight_3v3` (ace
blade master, veteran, rookie v ace berserker, veteran, pilot), `cqbai_flight_vets_v_rookies`, `cqbai_flight_you`
(you and a veteran v three: try it).

## Rank results (2026-10-18, tools/melee_ladder.sh: N headless runs, --melee-test=60)

Against BETA (two Grapplers, ten Tanks; five runs each):

| Class | Kills (avg) | Survived | Hull left (avg) |
|---|---|---|---|
| ROOKIE | 1.0 | 1 / 5 | 67 % |
| PILOT | 1.0 | 2 / 5 | 65 % |
| VETERAN | 3.0 | 4 / 5 | 84 % |
| ACE (blade master) | 6.4 | 5 / 5 | 87 % |

TSF duels and flights (four runs each, damage dealt, wing / enemy): rookie v veteran 30 / 147, pilot v pilot
81 / 105, veteran v veteran 93 / 133, blade master v veteran 147 / 91, marksman ace v blade master 45 / 101,
three veterans v three rookies 413 / 227. In the 3 v 3 the blade master leads every run.

## Tests

- `--melee-test=<s>`: the scene ends s seconds of fight in, a MELEEEND line per pilot (hull, alive, knock-downs,
  kills, hits, cuts, damage dealt / taken); `bash tools/melee_ladder.sh <dir> <runs> <s> <scene>...` runs it N times.
- `--meleelog`: MELEE lines (modes and why, jumps, lunges, cuts, hits, parries, blocks, panics, every 2 s a state
  line). `--melee-stats`: MELEESTATS every 10 s (each pilot's tally).
- `--melee-cam[=slot]`: the chase camera beside the fight, a caption of each fighter's class and tally
  (tools/melee_cam.gd), for review clips.
- Scenes (CQB AI): `cqbai_beta_<rank>` (one wingmate v two Grapplers and ten Tanks), `cqbai_duel_<a>_v_<b>`
  (wingmate v hostile TSF), `cqbai_hostile_you` (an enemy blade master for you), `cqbai_blades_order` (a mixed
  flight takes the BLADES order up one by one).

## Not done yet

- The drawn sword replaces the rifles at once (no holster animation for the AI); one-handed sword + gun, the dual
  cross-guard / scissor cut aren't used by the AI.
- No radio barks for BLADES / GUNS or the melee itself (lines to record).
- Fixed 2026-10-18 (ace v Grapplers barely cut): the gun fight's combat quick-dashes (Wingman._qd_combat, an ace's
  spammed at 72 m/s) were still firing with the blade out and threw it past its target every second; now off while
  engaged (the Destroyer-class charge dash stays). Also: skidding to a stop when shoved (SKID_ACC), the BETA's speed
  measured between looks (the swarm keeps none) and a runaway chased in NOE, OPENINGS punished (_punish: a parried /
  missed-slam / recovering Grappler or a staggered / following-through TSF: a cut in reach, a lunge short of it,
  seen after the pilot's read time if read_p x tactics sees it), skilled pilots (tactics 0.7+) hold just outside a
  Grappler's reach for them (_outside), the counter after a parry only in reach. 80 s headless runs: the ace 6 kills
  (2 Grapplers cut down), the rookie 7 (a flail landed: one heavy cut kills a Grappler, so against BETA any landed
  cut is a kill and single runs are noisy): over five runs a rank the classes separate (Rank results).
- Networking: the AI's sword now rides the wing's pilot state (values 21 / 22, SwordCqb.code's encoding); not yet
  checked on a client.
