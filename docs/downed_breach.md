# Downed: the chest armour, then the hatch (the Developer 2026-10-15)

A machine knocked down (crippled, swamped, a pounce pile) used to start a 30 s countdown at once, faster
for every clinger, whatever the paperdoll said. Now the BETA have to get through the chest armour first,
and only the ones at the cockpit count.

## The crew at the cockpit

- At most **2 Tank-class** (`LastResort.TANK_SLOTS`): those clinging to the torso, then any free ones
  crawling over the machine (within `CREW_R` 10 m).
- At most **3 Soldier-class** (`SOLDIER_SLOTS`), any within 10 m. They're small: very slow.
- Nobody at the cockpit: nothing gets through.

## Two stages (`LastResort.breach_work`, the AI wing the same)

1. **CHEST ARMOUR**: the torso's hit points chewed down to 25 % of full (`TORSO_FLOOR`): 3 hp a second per
   Tank-class (`TANK_CHEW`), 0.12 per Soldier-class. A machine in good order: ~19 s with two Tank-class;
   a battered one: little left. (Torso 150 hp: the armour is the 112 hp above the floor.)
2. **HATCH**: `BREACH_TIME` 14 s at one Tank-class's rate (`TANK_PRY` 1, `SOLDIER_PRY` 0.04 each).

Three Soldier-class alone: ~5 minutes of armour and ~2 minutes of hatch. A Grappler-class swipe on the
machine lying there goes into the chest armour (half the blow) while there is any, then wrenches the hatch
(`downed_blow`); its slam still caves the hull in (torso damage, the hatch to 40 %); a Destroyer-class
still crushes it outright.

## The others eat what they hold

Every clinger chews the part it landed on (main.gd `bite_parts`, CLING_BITE a second): legs, arms, jump
units, the head, and the mounts through the upper-hull gnaw share. Down, the chest crew don't bite as
well (`_off_cockpit`).

They move (`Swarm.clingers_move`, host, once a second): with the machine down, one that's chewed its part
for 6-12 s (each its own: `CHEW_STAY`) leaves it for a free chest slot before it's finished; and any whose
part is destroyed moves on: to a free chest slot when down, else to another part still there with room.

## The HUD and tests

The breach box shows CHEST ARMOUR n% (cyan), then HATCH n%, and who's at it ("2 TANKS 3 SOLDIERS", or
NOTHING AT THE HATCH). Debug scene DOWNED: CHEST ARMOUR, THEN THE HATCH (`downed_crew`); `--breachlog`
prints the crew, both stages and every clinger's move. A debug scene's "breach {s}" trigger skips to the
hatch stage at a steady second a second (`test_rate`), as the breach cutscene tests expect.

## The ejected pod (the Developer 2026-10-26)

Ejected and still sat in the landed pod, the pod's armour gives first ("they're getting in", `_pod_breached`), then
`POD_GETIN` s on, only if BETA are at the pod (`pod_eaters`), they're in (`LastResort._pod_eaten`) and the machine
breach's scene plays on the pod:

- **From your seat** (HatchCam `_open_pod`): the corner POD CAM knocked out to snow, the screens dying to the red
  light, the block's front torn away, a Tank-class's (or Soldier-class's) arm in through the hole, the grab, the
  drag into its mouth, black. The open mic as the machine's: `me_breached_drag`, cut by the bite scream.
- **For everyone else** (BreachScene, `pod`): the drag-out anchored on the pod (the BETA on the ground in front of
  it, the front plate torn off, the pilot hauled out of it): the DATALINK inset for those near, the wing's
  `react_breach_*` round the bite. Net "breach" with `POD_BIT` in b.z (NET_PROTOCOL 85). Either kind drags them out
  (no Soldier-class squeezing into the block).
- **The death** at the scene's end (`BreachScene.length_for`), one fate: POD BREACHED. AI wingmates eaten in their
  landed pod get the same (`Wingman._pod_eaten`: their drag line, the inset, the reactions).

Debug scenes `pod_breach_fp` (you) and `pod_breach_wing` (02); the "podgrab" trigger puts Tank-class on a landed
pod, "podcheck" prints PODBREACH PASS / FAIL (qa_sweep `pod_breach_scene`, `pod_breach_scene_wing`).

## The sidearm in the pod (`scripts/pod_pistol.gd`, 2026-12-22)

The player only, landed in the pod with BETA at it. H draws the service pistol, RMB held aims at the hatch, LMB fires: no
damage, no credit, nothing sent. With `Game.pod_own_hand` on (SETTINGS > GAMEPLAY > DEATH, off by default) and the armour at
half or less, C held (1.2 s, then a 1 s pause) and a fresh LMB press end it. Letting go, aiming, holstering, a rescue, a
menu or lost focus cancels. The screen is black before the sound (`CockpitDeath.quiet`), the cause is POD BREACHED like the
death that was coming, and no recorder keeps a clip (`FlightRecorder.no_clip`; Net fx "nofoot" tells the other machines'
recorders, older versions ignore it). `_pod_siege` wakes the node; it sleeps otherwise.

Check: `--debug-scene=pod_pistol --pod-pistol-test=all` (also `plain`, `shots`): PODPISTOL PASS / FAIL.
