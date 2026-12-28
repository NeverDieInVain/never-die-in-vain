# BETA attention budget

The Developer, 2026-10-13: *"Destroyer behaviour: when they are charging they should basically
ignore the player, since they have an objective elsewhere. One or two can break off and target the
player if they are grounded etc. Same with all BETA in fact: don't have an entire herd all mob a
player; some should carry on, a few nearby maybe try to attack, so you don't get 500 all mobbing
one TSF."*

Code: `scripts/swarm.gd`, section **THE ATTENTION BUDGET** (`_attend`, `_attn_tier`, `_herd_move`,
`_rejoin`), plus the hooks in `_behave` (target choice), `_charge` (a Destroyer keeping with its
herd), `_sep_prey` (Grapplers' attack slots) and `_activate` (forgetting). Host only.

## Before

Every individual that broke off a formation (everything within `ACTIVE_R` = 340 m of a pilot, up
to `MAX_ACTIVE` = 320) hunted the nearest pilot (or allied unit). A herd rolling past a wing turned
into a 300-strong mob on whoever was nearest; every Destroyer in reach charged the player.

## The rules now

* **The herd's objective is every creature's default.** A creature with no claim on a pilot keeps
  with its herd (`_herd_move`): it heads for its own place in its formation's mass (the formation
  position + its offset, led by the formation's measured travel), at its own speed, and moves on
  with it. The objective is wherever the mission drives the formation: Defences' assaults on the
  line, the story's marches and streams, a sortie's waves, a free formation's drift; or the ground a
  formation holds (a nest, a halted mass).
* **Allied units are anyone's.** Trenches, guns, convoys, vehicles (slot >= `Allies.SLOT_BASE`) are
  the objective: no budget on them (they only enter the target list when a formation is in contact).
* **A pilot (player, wingman, remote player) is hunted only by its claimants.** Every 0.25 s
  (`ATTN_EVERY`) each pilot gets a cap per kind, by how exposed it is:

  | tier | when | Tank | Soldier | Grappler | Destroyer |
  |---|---|---|---|---|---|
  | EXPOSED | out of the machine (pod, on foot) or downed | 30 | 12 | 6 | 1 (downed only; never a pilot on foot) |
  | GROUND | on its legs (< 4 m AGL) under 15 m/s | 28 | 12 | 6 | 2 |
  | LOW | running on its legs, or < 30 m AGL under 25 m/s (hover, jumps) | 28 | 8 | 6 | 2 |
  | FAST | < 30 m AGL at 25 m/s or more (NOE) | 14 | 3 | 4 | 0 |
  | HIGH | 30 m AGL or more (HAF) | 6 | 0 | 0 | 0 |

  (2026-10-14, the Developer: "you can boost the numbers if you feel it's unrealistic": the
  Tank-class are small and swarm in huge numbers. The coordinator's boosted table was 30/12/6/1,
  28/12/6/2, 18/6/4/1, 8/3/2/0, 6/0/0/0; LOW and FAST were raised further against the A/B below:
  a wing on the move drew too little. Speed still decides who can catch a machine: a Tank-class
  runs 11.5 m/s at most, so at NOE speed few of the claimed ever reach it.)

  A kind that can't reach the pilot's height gets 0 (`ATTN_REACH`: Tank-class leap 35 m, Soldier
  bite 9 m, Grappler swing 20 m, Destroyer trample 18 m). A formation **at rest** (moving < 1.5 m/s:
  a nest, a halted mass) is guarding its ground: its caps x3 (Tank, Soldier, Grappler) / x1.5
  (Destroyer), rounded up (so a grounded TSF in a nest draws 84 / 36 / 18 / 3, within MAX_ACTIVE). Budgets are **per
  pilot**: a wing of four draws at most four budgets.
* **Picking:** room under a cap goes to the nearest unclaimed creatures of that kind within
  `ATTN_PICK_R` (Tank 340 m, Soldier 300, Grappler 340: the break-off radius, so a small group in
  reach all comes and only a big one is held back; Destroyer 450) whose nearest pilot it is: the nearest it may hunt (a cap for its kind), by the target weights (a pod or a pilot on foot counts nearer to the small ones, a downed machine too; a Destroyer never picks one out of the machine, and takes the TSF behind it instead: 2026-10-19, dimpact_pod_*).
  A Destroyer on the move only takes a pilot **ahead of it within 70 m of its path** (it can barely
  turn); a standing one any way it faces.
* **The refresh (2026-12-13)** (the Developer, THE DUSTBOWL FLAT: *"it needs to recheck and refresh the list periodically
  based on where I am, and what beta are near me"*). Both lists follow the pilots, their totals unchanged:
  - **Who breaks off** (`_activate`, every 0.2 s): the nearest first. With the swarm full and some still in the mass within
    170 m of a human, the ones standing at their places with no claim, 90 m further off or more (`REFRESH_GAIN`; less for one right by you, 45 m at the least, `REFRESH_NEAR`), go back into
    the mass, farthest first, at most 32 a pass, and the near ones break off in their stead (`_refresh_active`).
  - **Who hunts** (`_attend`, THE SWAP): a pilot's cap full, a claimant gives its place to a fresh one 90 m nearer or more
    (`ATTN_SWAP_GAIN`; not the Destroyer-class).
  - **The put-back (2026-12-14)** (the Developer, the same map: *"if they are no longer in the awake slot, they disappear"*).
    One going back into the mass goes in **where it stands**: that's its place in the formation (`_set_place`, the rounds' index
    and the formation's extent with it) till it breaks off again, then its own place is (`_home`). It was put on its own place at
    once, up to 60 m away, in plain sight. In a herd at rest it keeps the way it faced, till the herd sets off. Destroyer- and
    Laser-class still go to their own. Co-op: the host sends the place and the facing (`EV_BETA_REJOIN`, NET_PROTOCOL 106).
    `--no-put-back`: the A/B. The check: `--debug-scene=dustbowl_flat_5000 --warp-herd=3,28,40,2 --herd-pop` (a POP line for each
    one drawn over 2 m from where it was a tick before): 894 put back with a jump in 35 s before (the worst 60 m), 0 after. The
    price: ~50 pairs of the 5,000 stand partly inside each other, where they bunched up on the way home.
  - `--no-refresh`: off. The check: `--debug-scene=dustbowl_flat_5000 --warp-herd=3,28,40,1` (HERDFLY lines: how many within
    100 m are hunting). Over the middle of the 5,000: 0 of 84 hunters within 100 m before, 58-82 after.
* **Sticky:** otherwise a claim is kept. It's let go when the pilot gets away
  (`ATTN_LOSE_R`: Tank 850 m, Soldier 650, Grappler 850, Destroyer 900: claimants hound a machine
  that runs, and aren't forgotten into dormancy before that), dies, or climbs out of the
  kind's reach. When a cap drops (the pilot climbs or speeds up, the herd sets off) the farthest
  claimants go first, only ones held 4 s (`ATTN_HOLD`) and never one mid-leap, coiled, mid-swing or
  knocked down.
* **The few that come, come with intent** (`keen` in `_behave`, only for claimants): Tank and
  Soldier-class rush (x1.35 / x1.3 their run speed) and close from their own bearing round the pilot
  (`_attn_flank`: they surround it and come from every side at once, not in a line you can back away
  from); Tank-class coil for a leap from 82 m (others 70) at over twice the rate; Grapplers swing at a
  machine going past under 26 m/s (others wait for one under 15); a Destroyer that broke off turns
  x1.6 harder after its prey. A claimant that dies runs the next pass at once: the next nearest takes
  its place on the next tick.
* **Released creatures rejoin the herd.** One with no claim that falls far behind every pilot
  (the old dormancy distance) near its place (60 m) goes back into its formation's mass and moves
  on with it (`_rejoin`), instead of lying dormant where it stood.
* **The herd is still dangerous in passing.** A herd-keeper still runs into what's in its way: the
  small ones' ram contact (`_contact`), a Destroyer's trample, knock-down and crush (`_charge`'s
  contact with the nearest pilot), and the under-foot crush of a pod / pilot on foot.
* **Unchanged:** Laser-class targeting and fire (their own rules), story prey (`story_prey`: the
  scripted killers go for whom the story says), the latch / leap / swing / bite mechanics, the
  formation-level movement (who drives a formation where), detachment (`_activate`), separation.

## Network and cost

Server-authoritative: only the host runs `_attend`; clients see the hunting in the existing BETA
snapshots. One small event: when the host puts one back into its mass (`_rejoin`, at most 24 a pass)
it tells everyone (Net `EV_BETA_REJOIN`: u16 id + u32 host ms, in the batched reliable events); the
client's puppet goes and it's drawn in its formation's mass at its own place, as on the host
(`remote_rejoin`); a snapshot from before then arriving late doesn't bring the puppet back. A
formation the host has awake is awake on the clients too (`_client_wake`: it moves in the host's
blob positions, or one went back into it): a story's "wake" cue runs on the host only, and before
this a woken wave stayed asleep on the clients, its mass frozen where it was and invisible if it
wasn't a "shown" one.

After-action (`after_action.gd`): the density round each wingman when the player dies now counts
every living BETA within reach, the herd's mass as well as the hunters (`Swarm.near_all`). With the
budget most of a herd round a machine isn't hunting it, and counting only the hunters let a wing
left in the middle of a herd get out far too easily.

Cost: one pass over the active individuals (<= 320) x the pilots every 0.25 s, plus a sort of each
pick list; no per-frame O(N x M), the formation mass is never touched. See the numbers below.

## Debugging

* `--noattn`: the budget off (every creature that breaks off hunts, as before): the A/B.
* `--attnlog`: an `ATTN` line every 2 s: pass cost, how many hunt a pilot / keep with their herd,
  per pilot its tier and per kind `held/cap(cap at rest)`, and per pilot how many BETA are within
  50 m / 150 m / closing on it, and its damage taken so far (`Game.stats` dmg). `--prof` prints it too.
* Captures: `tools/trailer/beta_attention_scenes.json` (`attn_destroyer_pass`, `attn_herd_wing`, `attn_herd_noe`),
  filmed with `--betacam=ptop:<height>` (main.gd: straight down over you from that height).
  Debug scenes' streams take `"aim": [right, ahead]` to pass you by instead of heading at you.

## Results (2026-10-14, final)

**Captures** (`builds/trailer/beta_attention/`, top-down `--betacam=ptop`, before = `--noattn`;
`*_compare_before_left_after_right.mp4`, `*_strip.png` top row before / bottom row after). Peak
living BETA within 50 m / 150 m of each pilot (headless runs of the same scenes):

| scene | before | after |
|---|---|---|
| `attn_destroyer_pass`: 36 Destroyers stream past a grounded TSF | 7 / 22 (the stream veers onto you) | 2 / 8 (2 break off, the rest run on) |
| `attn_herd_wing`: 444-strong mixed herd past you hovering and 01 / 02 on their legs | you 85 / 183, 01 98 / 229, 02 44 / 228 | you 16 / 116, 01 20 / 120, 02 41 / 126 |
| `attn_herd_noe`: the same herd under you in NOE (60 m/s) | 28 / 87 | 5 / 67 |

**A/B, final code** (one build, `--noattn` = before; 14 missions x 3 repeats = 42 pairs: LASERJAGD
kitayama 11/22/33/44 and coast 55/66/77, captain_wing 101/202/303, refugee_evac 101/202/303,
story_02; outcome score 4 victory, 3 pyrrhic, 2 failure, 1 total loss):

| | with the budget | without |
|---|---|---|
| player killed | 32 of 42 (76%) | 33 of 42 (79%) |
| of them by the BETA (Grappler, breached, Destroyer) | 28 | 30 |
| wingmen lost | 54 (1.29 a run) | 53 (1.26) |
| outcome score, mean | 2.19 | 2.17 |
| player damage taken, mean | 171 | 323 |

Run-to-run noise on this set is about +-3 deaths in 28 runs. The earlier rounds that led here
(each 28-42 pairs): first caps 8 vs 11 deaths in 14, wing 12 vs 17 (too easy); boosted caps + claimants
with intent 29 vs 28 deaths, wing 46 vs 54; + after-action density 18 vs 18, wing 27 vs 32; + hounding,
LOW raised 19 vs 18, wing 29 vs 32; on the next master 21 vs 23, wing 31 vs 36; + more Tank-class on a
machine on the move (final) as above. The deaths now come differently: fewer breaches (Tank-class
on the hull: 5 vs 10), more Grapplers (19 vs 16), and earlier in the mission.

**QA** (the set above, 52 jobs): 0 script errors, 0 engine errors. Story 02 victories; LASERJAGD
kitayama FAIL 1/4, 3/4, 3/4, TOTAL LOSS; coast PYRRHIC no survivors, TOTAL LOSS, FAIL 2/4; graded
runs (you invulnerable) wingmen lost 3/2/3/3/2 (13; 13 before the change); captain_wing V/V/V/FAIL
3 of 4 (as before); refugee FAIL 2/4, FAIL 3/4, PYRRHIC 51% 2 lost, PYRRHIC 3 lost. Two total losses
(two before).

**Co-op** (`tools/sortie_test.sh -m together`, a 7 minute LASERJAGD, host + client headless):
every rejoin the host made reached the client (74 / 74; 105 / 105 in another run), each drawn in its
mass at its own place (0.00 m), none left as a puppet, no formation asleep on the client that the
host had awake; both wing checks PASS, 0 script errors.

**Cost** (`--prof`, headless, swarm step a tick): `lj_line_engaged` 0.32 ms vs 0.32 without (worst
4.0 vs 3.2); the herd past the wing 0.78 vs 0.75; the herd under a NOE wing 0.38 vs 0.64; the
Destroyer pass 0.24 vs 0.34. The pass itself 0.05-0.24 ms (worst 0.46) every 0.25 s. At most 24
rejoins a pass (a whole herd let go at once is no hitch).

## Known limits

* Formation movement itself is unchanged: a free formation still halts when the wing comes within
  `ENGAGE_R` (its herd-keepers then stand at their places, guarding: the x3 caps); the story,
  Defences and sortie drivers keep moving theirs.
* The after-action roll after the player dies is gentler on a wing the herd has passed by (fewer
  BETA round it): that's the design (the herd went on), the reason in-fight pressure was raised.
