# The support carry

A player's suggestion, passed on by the Developer 2026-12-22. After a withdrawal is called, one or two AI wingmen take your TSF
between them and haul it home. Code: `scripts/support_carry.gd` (its header has the rules). Numbers are the constants at its top.

## How it goes

1. A withdrawal first: called on the wheel (6 > 9 CP), ordered, or your own order home.
2. With propellant at joker, or critical damage (a jump unit gone, both legs gone, torso under 30%), CP's ring has SUPPORT CARRY (9).
3. The nearest one or two wingmen who can, come (within 2.5 km; not one that's resupplying, rescuing, hauling a pod, panicking or
   damaged in the units; one on its firing position on a defended line, THE SEAWALL's wall, does come). Get low and slow (under 160 km/h, 20 m) and out of NOE, and they take hold.
4. The first with hold starts hauling, the second closes up on the way. The mouse swings your head and guns.
5. Home: set down on your feet. I lets go at any time (or waves them off while they're coming).
6. Can't get there: crawling (under 18 km/h) within 150 m of home for 4 s counts as home, and you're set down where you are. Hanging
   still for 10 s further out, or 25 s without getting anywhere, sets you down there too: CARRY OVER - NO WAY THROUGH.

A guest gone home alone isn't settled as clear of the fight while a carry is coming or on (`SupportCarry.busy`, `StorySortie`).
A flight lead's order (FOLLOW ME, DEFEND) gives way to the carry; the carriers take it up again after.

| | speed |
|---|---|
| two carriers | 270 km/h |
| one carrier | 170 km/h |
| flamed out (tanks dry) | x 0.6: 162 / 102 km/h |

A Destroyer-class runs about 170 to 200 km/h. The carriers don't fire. The arm you have over a carrier has its gun on the hip; the
other hand and the pintles still fire. It ends at once, for both carriers, when one is lost, down, cracked, has 2 BETA on the hull,
is dry or loses a unit; when you have 4 on yours; when your second jump unit goes (that machine blows in seconds); or when
your self-destruct starts (they get clear of the blast). EJECT is as without a carry: crippled, or the self-destruct running. No new carry for 20 s.

## Laser rules

The anchor's height is always clamped to the wing's laser ceiling (`Wingman._laser_cap`), here and a second ahead. Things in the way are
hopped only under that ceiling; otherwise it goes round (`_look`), or slowly.

## How it plugs in

- The carriers are driven through `Wingman.puppet` (`SupportCarry.Hauler`), so the wing AI, the melee AI, rescues and the pod carry
  leave them alone; the resupply and the bingo order home ask `puppet is SupportCarry.Hauler`.
- `PilotMech.haul`: the player's step is `SupportCarry.ride`.
- `RemotePilot`: `SupportCarry.place` (where it's drawn) and `arm_busy` (its gun on the hip).
- `TsfBodies`: `paired`. The I key: `PodPickup.press`. The tick: main.gd, after the wing has moved.
- Net: fx `scar` (host to all, on a change) and `scag` (a guest's I). Nothing per frame. Older clients ignore both.
- Tests: `tools/support_carry/scenes.json` (`--debug-scenes-file=res://tools/support_carry/scenes.json --debug-scene=support_carry_two`).
  From the cockpit: `support_carry_fp_two`, `_fp_one` with `--ck-layout=classic|lore|body` (CARRYVIEW logs the view's tilt).
- From the wheel in a real sortie: `--mission=hunt_laser_horde --auto=full --gen-wing --carry-wheel-test --carry-goal=700` (home that
  near), `--carry-end=S` (the sortie over at S s). Not with `--invuln`: the jump unit never breaks.
- Co-op, a guest from their own wheel: `tools/mp_test.sh -t 95 -a none`, host `--mission=hunt_laser_horde --carry-net-test
  --carry-goal-net`, guest the same mission with `--carry-net-test --carry-wheel-test --carry-beside`.

## The pose

**Approved by the Developer 2026-12-23, as committed in 91e9bf40d. Locked: don't change the clips, the spacing or the sag unless the
Developer asks.**

Two soldiers running a wounded comrade out between them (the Developer 2026-12-22). The clips are made in Blender on the shared
skeleton: `tools/blender/carry_poses.py` -> `assets/anim/carry/carry.json` (+ `src/carry_poses.blend`). Edit the script's CLIPS /
HANDS / PLACE and run it again; the .blend is written by it, for looking at.

- Clips: `carrier_r`, `carrier_l` (not mirror copies), `carrier_slow_r/_l` (hovering), `carried_two`, `carried_one`,
  `carried_down` (its feet under it near the ground). A slow loop of 4 s.
- `scripts/carry_pose.gd` (CarryPose, one per machine in a carry, `MechModel.carry_pose`) lays them on, eased in and out. Only the
  hands are solved in the game (`arm_ovr`), onto the other machine's chest as it's posed, with places per TSF style.
- Placement stays in code: `SupportCarry.GAP` (9.5 m) and `_sag` (the carried machine about 1.2 m lower, lagging behind a change of
  speed). It never touches the pilot's view; in TSF BODY view only the arms are posed.
- Set down: slowly, the feet under it first; let down up to 4 m further onto lower ground; then the carriers step out to their own
  sides for 1.5 s before they're the wing's again.
- `--carry-pose=old`: the pose, gap and height from before, to compare.
- Looking at it: the scenes `support_carry_shots_two` / `_one` (`--shot-dir=<absolute dir>`; quote a path with spaces). With no
  window: `support_carry_look2`, `look1`, `look_hurt`, `look_down` write the posed machines to `$CARRY_GLB`, and
  `tools/blender/carry_look.py` renders them and prints which parts go into each other. `--carry-cost` also prints the most any
  joint turned in a tick (twitching).
- Known: the near shoulder blocks of carrier and carried go into each other (up to 3 m on the F-4 and F-15).

## Humans carrying humans (the second round)

`held` and the drawing don't care who carries. Missing: the offer and its answer (a call the other human accepts), a human anchor
whose own machine is slowed and barred from NOE, dashes and firing (its own client's flight model; the anchor's position then
comes from that client, not the host), I for the carrier, and the same ending rules judged on the host from their states. That
would need a NET_PROTOCOL bump: an older client couldn't be slowed.
