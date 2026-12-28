# Trailer plan (v6): "Overpowered", the Developer's notes on v5

Shot list with timestamps: `docs/trailer_shotlist_v6.md` (also `deliverables/trailer/shotlist_v6.md`).

## The notes and what v6 does about them

- **The harsh "CHHHK" at 0:29 and 0:48** (the radio chain's squelch at a take's head and tail): `edit.py` cuts ~75 ms
  off every radio take's head and the tail's noise burst (fixed 60 ms, or earlier where the hiss first jumps 6 dB over
  the take's 95th percentile), with soft edges; the captures run with `--mute-radio` (the game's radio bus muted).
  Checked with a >5 kHz scan of the master: v5's bursts at 28.1 s and 47.8 s (-16 dB, +33 dB over the local floor) are
  gone; v6's loudest high-frequency events are gunfire in the montage, about 12 dB lower.
- **The drop** (the v5 bombing run and its sound glitched): a weaving NOE run low over the herd with Kurenai's wing,
  the camera banking with the subject (`--trbank`, `--trsway`), then the run from the seat and from under a TSF.
- **The wider military**: the fleet and the carrier, the refugees' buses and civilians (`--evaccam`, `--evaccam-at`),
  infantry waiting in the trench (`dev_frontline --dcam=ground`), the army's tank and IFV columns, the rocket launcher and
  howitzers firing and a tank firing into the charge (`--allies-test --allycam=...`), the bombers overhead, a battleship
  broadside and the shells landing on the beach.
- **Squads in their own liveries** (trailer_scenes.json tr6_*, the new wing / ally `"livery"` key): Kurenai's wing in
  its own paint (Livery.AI), Shiden Flight in UN BLUE, a Royal Guard flight in purple, the lone ace in RED ACE.
- **No kills or fighting before 1:15**; the fleet's shelling moved after the drop. One lobby shot (1.4 s) at 0:07.
- **Don'ts kept**: no BETA-BASH, no Frog Squad / TV / meme footage, no funeral, no stationary TSF being attacked
  (v5's Grappler and Tank-class shots of a passive 02 are out).

## Structure

| Time | Section |
|---|---|
| 0:00-0:50 | Build-up: the fleet, the briefing, the lounge (1.4 s), the carrier, refugees, the trench, the army, the start-up, the launch, the bombers, NOE over the herd |
| 0:50-1:10 | High-speed flight: Shiden Flight, the Royal Guard, Kurenai's wing; no kills |
| 1:09.8-1:12.6 | The lone ace (RED ACE, a Type-79 in each hand) standing as the herd charges |
| 1:12.6-1:15.4 | Eight pilots on the comms screen, half a beat each (fear, grim, yelling: the talk frames flap) |
| 1:15.39 | THE DROP: the weave through the herd |
| 1:15-1:57 | Montage: the ring, the Fort-class, the army's guns, the line, the blades, the squads, Asagiri |
| 1:57-2:00 | Death: mid-fight from the seat, guns firing, then the Laser-class beam |
| 2:00-2:15 | Black, "...Signal lost.", NEVER / DIE / IN / VAIN, the title on NDIV-2's hit (its 0:16.64 = 2:02.49) |

## Substitutions

- **An ace sword-killing a Fort-class**: the AI never swords a Fort, and the player's knee cuts (the knees are ~30 m
  up) didn't connect in three staged fly-bys (tr6_fort_sword2, tr6_fort_knee_a/b). Instead: the Type-79 drawn from the
  seat under the Fort's legs, the AI ace's blade work against Grappler-class, and the Fort running a TSF through as the
  wing races past.
- **Rockets fired just over a held line**: no capture puts the army's rocket trails over a TSF line (lj_hold is fogged
  under the laser-ceiling hologram, its `--frontcam` is kilometres back; story_02 shows none). Cut instead: the rocket
  launcher ripple-firing, the howitzers, the battleship, then v6's own line (tr6_line: six TSFs on posts as a
  Destroyer-class line arrives).
- **Pilot expressions**: there is no concerned / yelling art. The comms screen fakes the moods with the talk frames,
  shake, a red alarm wash or a cold tint. New expression art could replace them in the same slots.
- **Ace** is in the portraits as asked; his portrait is the frog-headed pilot, so the Developer may want him out
  given the no-meme note (one line in cut_v6.json).

## Tooling added in v6 (trailer-only: tools/trailer/trailer_scenes.json and capture flags; gameplay untouched)

- `debug_scenes.gd`: wing entries take `"livery"` (a Livery.PRESETS name or a dictionary) and `"post"` + `"face"`
  (held on the spot, firing, facing out); `"allies"`: friendly TSFs past the four slots (slots 5+), set up the same.
- `main.gd`: `--trcam=me:<mode>` (the hidden player's spot: the middle of a ring), `--trcam=fort:<mode>`,
  `--trbank=<k>` (roll into the subject's turns), `--trsway=<deg>[,<hz>]`, `--evaccam-at=<orbit>,<up>[,<fov>]`.
- `radio.gd`: `--mute-radio`. `capture_v4.sh`: mutes it by default (`TRAILER_RADIO=" "` keeps it).
- `edit.py`: the radio declick, the `"portraits"` piece, several music sources end to end; `contact.py` knows the
  portraits piece. `scenes_v6.py` regenerates the tr6_* scenes.
- Note: the AI autopilot's strafe key is `"d"` (+1 right, -1 left); tr6_weave's `"a"` entries do nothing, so the
  weave is right-and-back; the banking camera sells it. Fix to `{"d": -1}` for a re-shoot.

## Re-render

    bash tools/trailer/shots_v6.sh <caps_dir> [shot ...]     (copy the v5 shots in cut_v6.json "v5" from shots_v5.sh captures)
    python tools/trailer/edit.py <caps_dir> <work_dir> deliverables/trailer/ndiv_trailer_v6.mp4 --cut tools/trailer/cut_v6.json
    python tools/trailer/contact.py cut deliverables/trailer/ndiv_trailer_v6.mp4 tools/trailer/cut_v6.json deliverables/trailer/contact_sheet_v6.jpg 8

Run the shots one at a time and never edit shots_v6.sh while it runs (bash reads it as it goes: run a copy).
`edit.py` caches pieces by their cut spec, not its own code: delete `work/pNN.key` after changing a renderer.

## Pending for v7 (the Developer, 2026-10-21; DONE 2026-10-23: docs/trailer_plan_v7.md, tools/trailer/cut_v7.json)

Re-edit v6's ending into `cut_v7.json` (no new captures unless one is needed):
- Remove "…Signal lost." (both the text card and the radio line).
- Let "Overpowered" fade out naturally around 2:00, on its own phrase or ending, never cut mid-note.
- The death beat lands just after the fade: the cockpit laser shot mid-fight, from the seat with the guns firing.
  Right after the laser hits, hard cut ALL audio and picture to black.
- Hold silence on black for about 2.5-4 s. It must be truly silent: no loudness-normalisation lift, no noise floor.
- Flare back in with NDIV-2 (`audio/music/neverdieinvain2.mp3`, from about 0:14 as in v6): NEVER / DIE / IN / VAIN
  and the NEW title art (`assets/ui/title_bg.png`, v3 2026-10-21) slam in on the track's hit.
- No music ducking: the music stays loud under radio and dialogue. Remove or greatly reduce `fg_duck` and the
  plan's "duck" windows in `edit.py`'s mix; make lines cut through with voice EQ (presence boost) and a little
  level instead of lowering the music.
- Keep -14 LUFS and no clipping. Output: `ndiv_trailer_v7.mp4` (1080p60, H.264/AAC), `shotlist_v7.md`,
  `contact_sheet_v7.jpg`.
