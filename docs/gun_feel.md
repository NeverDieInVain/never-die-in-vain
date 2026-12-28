# Gun feel and sound pass (2026-10-16)

The Developer's review: "TTK was too high, didn't feel satisfying. There is no 'report' to the player whilst shooting
BETA"; more recoil, spread and oomph ("the 36 mm right now are laser pointers"); gunfire that sounds right, and a
splatter for BETA flesh being hit. The damage retune and the two reverted gun-sound passes (0585e239, 3906f6e2:
.50 cal / rifle cracks pitched down, which sounded like rifles) are not part of this.

## Gun ranges (data/debug_scenes.json, COMBAT)
Five issued pylon loads, each with BETA (`gun_range_<load>_beta`) and without (`gun_range_<load>`; `gun_range` stays the
57 mm one): `ac57` (2 MG + 2 AUTOCANNON), `t87` (2 MG + 2 PINTLE MG), `ac57sword`, `t87sword`, `empty`. The BETA:
held Soldier-class at 90 m, Tank-class lines at 160 / 220 / 270 m, Grapplers at 300 m, and a pack rolling in at
3 m/s from 900 m. Invulnerable.

`--auto=gunfeel` (main.gd) scripts a 13 s review: taps, both hand guns held, release, the pylons alone, everything
(`--gf-view=chase`, `--gf-alt` for the Type 87's 120 mm). `bash tools/gunfeel_clip.sh <dir> <name> <scene> [args]`
records it (Movie Maker, mp4 + AAC); `tools/gunfeel_measure.py` gives loudness and spectrum per phase;
`tools/gunfeel_spread.py` the dispersion numbers (`--spreadlog` SPREAD lines).

## What changed
- **Spread** (Weapons.BLOOM): each round inside a uniform disc round the aim, the gun's own spread for one aimed
  round, opening over a held burst (bloom squared: the first rounds stay tight) and closing 3/s once quiet (a slow
  gun: after a cycle and a half). The old bloom never grew at all: its 0.8/s decay outran 0.04 a round at 18 rds/s.

  | gun | single round (p90) | 18th round held | 36th round held |
  |---|---|---|---|
  | hand 36 mm, old | 4.5 mrad, 1.3 m at 300 m | same | same |
  | hand 36 mm, new | 3.8 mrad, 1.1 m | 9.5 mrad, 2.9 m | 15.2 mrad, 4.6 m |
  | pylon 87-P, old / new | 6.7 / 5.7 mrad | 6.7 / 16.0 | 6.7 / 19.9 (6.0 m) |
  | 57 mm, old / new | 2.8 / 2.4 mrad | 2.8 / 5.9 (from the 6th round) | |
  | 120 mm HE, old / new | 4.4 / 3.8 mrad | 4.4 / 6.8 (from the 3rd) | |

  Short bursts and taps are as accurate as before (slightly tighter); held fire sprays. Intended: trigger discipline.
- **Kick**: Cockpit.recoil (a damped spring on the sensor view, the aim untouched: 0.012 rad a 36 mm round, 0.035
  the 57, 0.07 the 120), heavier seat shake (FIRE_SHAKE 0.4), the first-person guns climb more, the outside model's
  upper arm swings back per round (MechModel.ARM_RECOIL 0.12 rad, back to rest inside a round's cycle), the machine
  leans into a burst and heaves on the big guns (MechModel.impact), the chase camera shudders.
- **Muzzle**: the 36 mm flash x1.35 with the brake's side jets, a lingering puff every 2nd round, the 57 / 120 smoke,
  cases from the pylon guns too (the 57's big ones), the case mesh from Blender (tools/blender/shell_case.py ->
  assets/fx/shell_case.glb), and the blast on the ground when low (RifleFx.ground_blast: a dust ripple ring and
  thrown dust, rate-limited per gun). All pooled MultiMeshes, nothing allocated per round.
- **Sound** (tools/make_autocannon.py): every report THUMP + CRACK + BOOM, the CLANK from the seat. The 36 mm AUTO
  round is a real generated 30 mm autocannon round (pitched down) with a tight 45-95 Hz kick, an 80-120 Hz thump, an
  N-wave snap and a short boom, 0.36 s so a held burst chugs; SEMI singles with a rolling echo; the release tail;
  the 57 mm (Bofors-sourced, slower, a deep boom, its breech and feed clunk from the seat); the 120 mm (a huge blast,
  a supersonic spike, rolling thunder). OwnGun bus: seat 5.5 kHz low-pass, 0 dB, +3 / +2.5 dB at 32 / 100 Hz; outside
  full band +6 dB; left and right guns panned apart; -8 dB under the radio; a 2.5 dB pocket at 3.2 kHz for the hits.
  Other machines' 36 mm (ar_near / ar_far) rebuilt from the same takes. The per-round synth thump in CockpitAudio
  is gone (it read as a second, muffled gun).
- **Flesh** (scripts/flesh_audio.gd): a meaty thwack per landed round (pitched by kind, +-2.5 semitones, never the
  same take twice), thinned to every 2nd round past 10 hits a second with a chewing bed fading in under them;
  squelches on wounds (a Grappler's opening, a slug through); a burst on kills (heavier on the big ones). Each
  thwack dips your guns ~1.4 dB a moment, a kill 3.5 dB, so the report cuts through.

## Measured
Loudness (EBU R128 momentary, mean over the phase; the master limiter holds peaks at -0.5 dBFS in both):

| clip | taps | both hand guns | pylons | crest (hands) |
|---|---|---|---|---|
| cockpit before / after | -20.7 / -17.5 LUFS | -10.0 / -10.2 | -9.8 / -10.9 | 8.7 / 12.1 dB |
| no BETA (chase) before / after | -19.1 / -19.7 | -9.8 / -11.1 | -9.5 / -10.7 | 7.8 / 10.7 dB |

Before, 65-93 % of the guns' energy sat under 60 Hz (inaudible on most speakers) with ~1 % above 2 kHz: a dull
buzz with no crack. After, A-weighted, the 36 mm's energy sits 500 Hz-2 kHz like the generated 30 mm reference
recording, with the crack and the thump on top; crest +3-4 dB (punchier) at the same loudness. With BETA in front the
250 Hz-2 kHz share of the hands phase rises from 6 % (no BETA) to 66 %: the hits are there.

Performance (gun_range_beta, the gunfeel script, windowed, --prof, same PC): the weapons node 0.18-0.76 ms/frame
before, 0.20-0.82 after (~+0.05 ms); physics pass +0.04 ms; draw calls +2..+18 (the new pools). 60 fps throughout.

## Sources and licences
All generated for this project with ElevenLabs sound generation (`node tools/sfx_gen.mjs`, the project's paid account;
output owned by the project), kept in sound-inbox/sfx_gen/: ac36_src_1-4 (35 mm Oerlikon shot), ac36_burst_1-3
(30 mm burst: the rounds of _1 are the 36 mm's body), ac36_mech_1-3 (breech cycling), ac57_src_1-4 (Bofors 57 mm),
ac120_src_1-3 (120 mm tank gun), gun_boom_tail_1-3 (cannon echo), flesh_thwack_1-6, flesh_squelch_1-4,
flesh_burst_1-4, flesh_chew_1-2. No downloads, no small-arms recordings. The rest is synthesis in
tools/make_autocannon.py.

## Gemini (google/gemini-3.8-flash via tools/gpt-room/video_review.mjs, A/B clips, before then after)
Version B better on every question: heaviness "hugely" / "clearly", 57 mm vs 36 mm "clearly", recoil and spray
"clearly", muzzle presence "hugely" / "clearly"; flesh hits only "slightly" better (still masked under four-gun fire
in its hearing). Its standing suggestions: the hits louder under full fire, a longer echo on the 57 mm, more chassis
heave on the 57. Before-pass scores 4-6/10 across the board.

## Clips
docs/media/gunfeel_2026-10-16/: before_ / after_ cockpit, chase, nobeta (sound only), t87 (2 MG + 2 PINTLE MG),
120 (the Type 87's 120 mm HE).

## AP hits, no explosions (the Developer 2026-10-16: "an explosive effect despite being an AP weapon")
Both slugs went through Weapons._slug_wallop on every BETA they hit, which set off Bombing.explosion (a
fireball, smoke, a shock ring and its blast sound) and a white-hot star. Now nothing explodes on an AP hit:
- 57 mm: no wallop at all. Its hit is ac57_hit_1-4 (tools/make_ac57_hit.py: a sharp crack and a short hard
  thud, the wet punch through, shards out of the far side; no boom tail) over FleshAudio's thwacks; gore.punch's
  entry puff and exit spray plus a jet, a clot of meat and a red mist out of the far side when it goes through.
  It keeps a tracer, on through what it went through (the 120's slug still has none). Into trees, buildings and
  the ground: as a big rifle round (no splash, no crater). Off a Destroyer's crest: a smaller spark flash, no star.
  A remote copy of a 57 now spends 0.75 energy as the real one (it was 1.0: it flew on past where the real one stopped).
- 120 mm AP (the pintle cannons'): the same rule. Its kinetic wallop stays (the gore blown out, the crater and
  fountain of earth, trees and buildings knocked down, the seat jolt, ac120_hit) without the fireball, the star or
  the blast sound. The 120 mm HE (ALT_120) is unchanged: it explodes.
- Penetration (pen 0.75, AP_COST per body): --aplog in gun_range_beta shows it through a Tank-class into the next
  (9.0 then 5.4 damage), through Soldier-class with 0.55 left. Damage values unchanged.
Clips: docs/media/ac57_2026-10-16/hits_57mm_before.mp4, hits_57mm_after.mp4 (--auto=gunfeel --gf-pylons=warrior).

## The 120 mm slug: the elephant gun (2026-10-25)
The Developer: "120mm needs some love. It's still making that weird explosion sound effect, but it sounds so out of
sync ... retune it to be an ultra heavy slug (non explosive) that just kills ... anything you shoot. Maybe make it even
kill destroyers front on (your ammo is so limited it should be balanced)"; "basically the elephant gun of TSF weapons.
Needs a matching sound effect, and recoil when firing".

- **What it is** (Weapons.ALT_120, "slug"): an APFSDS dart, no burst, no splash, no explosion. Every BETA it reaches
  with energy left dies (SLUG_DMG 5000: the Destroyer-class's crest passes 5 %, 250 against its 60, so it dies head
  on). It goes through (SLUG_COST of its 1.0 energy, stopped under 0.12): 0.2 a Soldier-class, 0.25 a Tank- or
  Laser-class, 0.5 a Grappler, 0.8 a Destroyer-class: five Soldier-class (or three and two Tank-class) in a line, two
  Grapplers, fully through one Destroyer-class (what's left kills one small one behind; a second big one only takes a
  spent dart's AP_DMG). The formation's mass: 0.25 a body. The Heavy Laser-class: dead (eye or hide). The Fort-class:
  SLUG_FORT_DMG 300, a knee shot off (KNEE_HP 120) or 150 into its hide standing (BODY_HP 1500): never one shot.
  Plywood targets: through, 0.3 each.
- **Ammunition**: unchanged at six a gun (one top magazine, no spares, R can't reload it), a slower breech (0.8 a
  second, was 1.6). Resupply refills it every restock (the player's refill_alt; now the AI wing's too: Resupply
  _apply_wingman tops their `he` up, which never refilled before).
- **The desync** was the HE's explosion: every burst went through ExplosionAudio, which delays a blast by its distance
  at 343 m/s (0.6 s at 200 m, 1.2 s at 400) while the hit itself showed at once (and since 2026-10-19 with no
  fireball at all: HE_BURST_FX off), so a late boom landed on nothing. The slug has no explosion: its hit sound
  (slug120_hit) plays on the very step the tracer strikes (Sfx, no delay), and the report (slug120) on the shot's frame
  with its transient on sample 0 (the generated takes peak-aligned: their pre-roll cut).
- **Sound** (tools/make_slug120.py; sources node tools/sfx_gen.mjs slug120_src / _mech / _hit / _whip, QC'd with
  tools/sfx_qc.mjs: whip_2 rejected, the report re-cut once): the report a 52 -> 20 Hz thump an octave under the old
  120, a 4.5 ms N-wave crack and supersonic spike, the generated tank gun for air, the breech's shove and the case at
  0.16 s, a long rolling tail; +6 dB on your guns' bus (RifleFx.heavy "slug120"). The hit: the dart's whip-crack, the
  kinetic thud, a sub knock, a chitin crunch.
- **Feel**: the view's kick 0.15 rad / 0.95 m (was 0.07 / 0.4; the 57's 0.035), a 0.75 seat jolt, the machine heaves
  0.6 (MechModel.impact), the arm thrown back SLUG_KICK 2.6x a rifle round (fire_rifle's heavy: player and AI), the
  first-person gun's full slam (the cockpit's own gesture unchanged). Muzzle: the big AP blast, a flame jet along the
  line, three sabot petals peeling off (pooled sparks). A bright white streak (SLUG_EXPOSURE 0.016 s, ~18 m; the slug
  had no tracer since 2026-10-15). The hit: the punch-through spray out of the far side, the crest's plating bursting
  on a Destroyer-class.
- **Online** (NET_PROTOCOL 79): shots go out as AP slugs (AP_NET) where the HE went as 12 m bursts; a remote copy flies
  the slug's rules harmlessly; the host settles kills (a client's hit requests carry the slug's damage).
- **Test**: the 120MM: SLUG RANGE debug scene (slug120_range) and qa_sweep's slug120_check (SLUG120 CHECK PASS).
  Clips: deliverables/120mm_slug/slug120_cockpit.mp4, slug120_chase.mp4 (--auto=gunfeel --gf-alt --gf-seq=... --slug-notest).
- **Not changed**: the prologue's voiced line p1_s1_modes ("High explosive, six rounds a gun") still says HE; the
  on-screen key card now says SLUG. Re-voice p1_s1_modes when the prologue's lines are next regenerated.

## The 120 mm's blast (2026-12-15, for 0.7.6)
The Developer: "beef up the 120mm with a better explosion effect and sound effect"; "very small amount of blast damage".
What the round kills and goes through is unchanged; scripts/slug_fx.gd is what it looks and sounds like, and its blast.

- **The strike**: one main burst a round (Weapons._slug_main), where it stops or in the first Grappler- / Destroyer- / Fort-
  or Heavy Laser-class it meets: a white flash, a fireball about 10 m in radius, sparks, a ring over the ground, earth out of the ground, smoke
  for 2-3 s. Off a Destroyer-class's crest: twice the sparks, little smoke. The bodies on the way get a small spit of fire
  (SlugFx.through). Every machine's round, the pilot's, the wing's and other players', on the step it lands.
- **The muzzle**: a bigger star and jets out of the brake, a spray of sparks, and with the muzzle under 26 m a ring and dust
  round the feet.
- **The sound** (tools/make_slug120b.py; the old takes are kept): slug120b the report, its body ~7 dB denser and no longer nearly
  all under 80 Hz; slug120_boom the strike, slug120_clang on armour, both with their crack in the first 5 ms and played by Sfx on
  the step of the strike, never through ExplosionAudio (that delay was the 2026-10 desync); slug120_near / _far other machines'
  reports (GunAudio).
- **The blast's damage** (SlugFx.BLAST_R 4 m, BLAST_DMG 1.05, from the body's edge, straight down to 0): Soldier- and Tank-class
  only. A Soldier-class (1 hp, 0.55-1.4 by its traits) right beside the strike may die; a Tank-class (2 hp, the weakest
  1.1) is wounded, never killed unless it was hurt already. Nothing else: not the Laser-class (its herd screens it from rounds), the big kinds, machines, vehicles, people or
  buildings. Once a round, settled by the machine whose round it is (a client's through Net.request_hit, as its other hits).
- **Cost**: one small DefenceFx (144 streaks, 160 puffs, 96 flashes, GPU-animated), asleep when empty; other machines' big
  bursts capped at 5 in 0.9 s (2 on MINIMAL and below), thinner past 350 m, a flash and a puff past 1200 m, thinned by PARTICLES.
- **Compare**: --slugfx=old plays 0.7.5's looks, sounds and no blast. Debug scenes slug120_looks, slug120_blast (BLAST120 CHECK),
  slug120_storm (six machines firing). --slugfx-log.
