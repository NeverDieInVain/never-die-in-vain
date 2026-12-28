# A-10 Thunderbolt II: role (design notes)

From the Developer, 2026-11-07. A TSA, not a TSF.

**Role: a big piece of ass, holding positions.** Too much of a slow fat bastard for dynamic assaults. It struggles anywhere it can be surrounded and outflanked. It is good at sitting on a line and killing the fuck out of everything that comes near.

**Toughness:** heavy and sturdier than a TSF. Tank-class can't topple it. Grapplers can eventually bash it in.

**What it can't deal with:**
- Destroyer-class: the bullet-proof crest.
- Fort-class: hide too thick, too resistant to 36 mm.

**Movement:** no HAF, dashes or spins. For a player flying one (2026-12-24): NOE at the F-4's cruise, 600 km/h flat out, slower to get there and with no boost (`PilotMech.TSA_NOE`, test `--a10-noe-test`); no height limit of its own; and a slow hover (110 km/h, 250 with Shift), which is still a lot faster than walking or running (compare the amphibious A-6 TSA).

**Weapons:** the shoulder rotaries (spin up, then an awe-inspiring rate of fire), no guns in its hands for now. Javelin system: spikes fired out to defend the TSA; not built yet, the armour holes are off until it is.

## Gun arcs (the Developer 2026-11-07)
The rotaries swivel 45 degrees either side, and swing down through the bays' undersides to point 180 degrees behind it, level or below; the AI lays them either way (`Allies._lay_mech`) and only turns the body for what's beyond both arcs. Tank-class can't topple it: their ramming and gnawing do nothing to its legs, and gnawing does a fraction to its hit points. Grapplers can. Scenes: `a10_vs_wave`, `a10_arcs`.

## Piles, falls, Destroyers, the Fort (the Developer 2026-11-07)
- Swivel 30 degrees either way, ahead only; swung down past 60 degrees (over to behind) the mounts square up first, so they never swing through the pauldrons. Behind, it fires only dead astern and turns its back on what's behind it rather than its front.
- Tank-class pile on up to the TSF's 17 places (Swarm.CLING_ROOM), drawn on its parts and shootable off it; they never bowl it over, but they chew its hit points and, slowly, its legs. A leg gone: it goes down onto that side for good (MechModel "legs").
- A Destroyer square on at full tilt (75% of its top speed) throws it onto its back, finished: alive, guns silent, never getting up; anything slower or glancing is a heavy blow it takes standing.
- The Fort-class's stinger runs it through in one blow (any allied unit now). Killed standing, it falls ("blow").
- Tests: scenes a10_ram, a10_fort; --a10-ai-log --a10-pile=<n> [--a10-leg=<hp>] in a10_vs_wave.

## Sweeps, chewing, sound (2026-11-07)
- On a group (MECH_THICK in a cell and up) it lays on one end of the group, side to side as it sees it, and walks the stream across to the other end (32 m/s, 18 deg/s at most), trigger held, easing at the ends; then it looks again and comes back across. A formation's mass the same, 90 m wide. Singles and strays still get a short burst (`Allies._mech_sweep`, `_sweep_at`).
- Clinging Tank-class chew twice as fast as before (17 on it: about 12 hp/s, ~90 s to finish it, plus its legs).
- Its roar, wind-up and whine play on buses of their own (AllyMech0-3), levelled, low-passed and panned by distance from the pilot like the allied engines. The old 3D players were in the main world, and the pilot's ear is in the cockpit's world, so they were all but silent.

Ammo: 6,000 rounds, 3,000 per shoulder (the Developer 2026-11-07). The 36 mm round is about 2 L packed and 1.6 kg, so each pod holds about 6 m3 and 5 t of rounds; about 2.3 min of fire.

## Two rotaries, each its own (2026-11-07)

Each rotary is its own weapon (rotary30 left, rotary30r right: 3,000 rounds, 21.5 rounds/s each, the same 43/s between them) with its own aim, sweep and trigger. The left picks as before. The right (`Allies._mech_second`): a big one inside 380 m with its flank to us (Grappler, Destroyer) first; else a group or formation of its own, at least 70 m from the left's line and inside its arc; else it works the left's group with it, the same line the other way round and 16 m deeper (two bands crossing), or the left's mark. Each turns on its own shoulder (`_mech_lay2`, `_muzzle`). Scene: `a10_split`. Co-op: see below.

## Leftovers, dense waves, lying down (2026-11-07)

- Mass sweeps aim at the formation's nearest live ones (a sample of `MECH_MASS_LOOK` = 96), not its geometric edge: once the front was cleared it kept beating empty ground. `a10_dense` (1000 Tank-class in a 150 m circle): 848 down by 56 s, about 2.7 rounds a kill (was 552, 3.9).
- Groups too small to count as a swarm (under `MECH_MASS_MIN`) still in their mass get a short 26 m pass once within `MECH_STRAY_R` (650 m) and in sight (`_stray_aim`). They used to be left alone, sometimes rolling right up to it dormant.
- Down, a Destroyer stood over it takes `A10_DOWN_TRAMPLE` x its trample (60) a contact, every 2 s: about 30 s to finish it (was about 10 s).
- The rotaries fold up along the body on every fall (side and back too, not only face down).

## Co-op (2026-11-07)

The host's ally state carries, for a mech, its left rotary's pitch a degree a step from -185 to +70 (down and over its back; the old byte stopped at -10) and two more bytes: the right rotary's yaw and pitch (`_mech_qg` / `_mech_dg`, `net_t1` / `net_g1`). A client lays both from those, bursts or not. Its rotaries spin up on the host's fire events and down once one has been quiet `MECH_NET_IDLE` (1.6 s); before, a client's guns spun for good after the first burst. Checked with a host and a client on this machine (`--host` / `--join` with the debug scene): `a10_split` (each rotary its own), `a10_arcs` (over its back, about -130), `a10_ram` (down at the same moment). Its health and ammo aren't sent (a client only needs downed / dead).

## Drum changes at a reloading stand (2026-11-08)

From the Developer: "simple animations for it reaching up to the ammo compartment, reaching forward to a reloading area to grab another drum ... chuck it away and grab a new one"; "it wouldn't carry a spare, it's just if it's near a reloading frame".

- **The stand** (`A10Rack`, `tools/blender/a10_drum_rack.py`): a steel stand holding four plain olive drums 16 m up, two each side. The A-10's arms hang under its shoulder housings and never reach below about 13 m, so its spares sit up at its hands' height. Its A-10 stands 6.2 m off the stand's middle, facing it.
- **Placement:** an A-10 group's `"a10_rack": true` puts one in front of each machine at spawn, the same on the host and every client.
- **In THE SEAWALL** (the Developer: "looks good put it in"): the convoy's reloading frame puts a stand beside its bays when it serves an A-10 group (`Resupply._a10_stand`), on the spot where allies used to wait. An A-10 the convoy sends to rearm (under 30% of its load) walks onto the stand, the trucks restock the stand (4 magazines' worth off their stock) and it changes every drum under 95% of its load (`Allies.mech_reload_at`). It goes back to its post once the drums are in, not after the old 25 s wait. Scene `seawall_a10_reload` (with `--ally-rs-test`).
- **The change** (`A10Reload`, driven by `Allies._mech_reload`): standing within 14 m of a stand's spot with a rotary under a quarter of its drum, that side's drum is changed, both one after the other when both are low. About 6 s a side:
  - the hand reaches forward to the stand's near drum on that side and lifts it up over the shoulder, end to end in front of the old one;
  - it slides the new drum back along the cradle: the old one is shoved off the back, tips over and falls behind it (it bounces once and lies there a minute). The Developer: "it reaches up with drum in hand, the old one falls / is pushed backwards off the shoulder and new one goes in its place". It used to pull the old one first and throw it.
  - that rotary is full again as the drum seats.

  Meanwhile it turns to face the stand and stays put; its guns still fire. The new drum stays the stand's plain unpainted one. Without a stand there's no reload.
- **Model:** the drums are now their own parts (`druml` / `drumr` in `a10_torso.py`, on nodes of their own on the shoulders: `MechV3.A10_DRUM`). The arms are posed through `MechModel.arm_ovr` (IK in the torso's frame).
- **Co-op:** the host sends `EV_A10RL` (the unit and the sides as bits) and each client plays the same change at its own copy of the stand. Checked with a host and a client on this machine.
- **Scene:** `a10_reload`. Cameras `--a10-cam=rl|rl2|rl3`: from ahead-left, side-on from its left, and from behind-left above (the best view of the arm).

## The barrels' line (2026-11-12)

From the Developer: "the A10's firing doesnt respect their gun barrels line of sight properly"; "their miniguns should reasonably aim at what they fire", "but not too fast so its unrealistic and flicky".

Each round now leaves along its rotary as drawn, within `MECH_CONE` (1.2 degrees) of the barrel. A round whose mark is more than `MECH_HOLD_OFF` (6 degrees) off the barrel isn't fired at all: held, not spent. That happens when a burst goes on while the gun or the body is still coming round (`Allies._mech_off`; the log's "held").

Before, each round flew straight at its mark wherever the barrels pointed.

The turn rates are unchanged: 60 deg/s swivel, 90 deg/s pitch, 70 deg/s body. In `a10_vs_wave`, 40 s in:

| | BETA alive | Rounds spent |
|---|---|---|
| Before | 807 | about 1,530 |
| Now | 813 | about 1,290 (157 held) |

It's no worse, so nothing needed to turn faster.
