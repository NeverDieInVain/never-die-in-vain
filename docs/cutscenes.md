# Cutscenes

In-game cutscenes are **data**: `data/cutscenes/<id>.json`. They play in the real game world with the real models (MechModel TSFs, the swarm's BETA meshes and shader, DefenceFx tracers and smoke, Gore). Everything is a function of the scene's clock, so they can be scrubbed and stepped frame by frame.

Every key the game reads, with its default and range, is in [MOD_REFERENCE.md](MOD_REFERENCE.md#cutscenes) (the full table: [MOD_REFERENCE_LARGE.md](MOD_REFERENCE_LARGE.md#cutscenes)). This page is the guide; the reference is the list.

- `scripts/cutscene.gd` loads a file and evaluates it (actor poses and the camera at any time t).
- `scripts/cutscene_stage.gd` is the world. It runs inside its own SubViewport, so a lounge TV or the briefing projector can show the same texture later.
- `scripts/cutscene_viewer.gd` (`cutscene_viewer.tscn`) is the viewer and note tool. Open it from DEVELOPER MENU > **CUTSCENES** on the main menu, from DEVELOPER MENU > DEBUG SCENES > CINEMATIC > CUTSCENE VIEWER, or with `-- --debug-scene=cutscenes`. Players have the developer menu too.
- `scripts/cutscene_notes.gd` handles the notes. They are saved to `data/cutscenes/notes/<id>.json`, with a still of each noted frame in `data/cutscenes/notes/<id>/note_NNN.png`. In an exported build they go to `user://cutscene_notes/` instead.

## The viewer

| Key | Does |
|---|---|
| Space / click the picture | play / pause |
| Left / Right (Shift: x10) | one frame back / on |
| Home / End | start / end |
| [ / ] | slower / faster (x0.1 to x2) |
| **N** | a note on this frame |
| F, or right-drag the picture | free camera (right-drag to look, WASD to fly, Q/E down/up, Shift fast) |
| V | filter: CLEAN / VHS ARCHIVE / GUN CAMERA / TV BROADCAST |
| L | the list of cutscenes |
| H | hide the UI |
| Esc | back to the menu |

On the timeline, the cyan lines are camera cuts, the coloured bars are events, and the triangles are notes (amber = open, green = done). Hover over a triangle to read its note, or click it to jump to its frame. Notes pinned to the current frame also show on the picture. A note made from the free camera also stores that camera position.

**The notes loop:** the Developer leaves notes, then Claude reads `data/cutscenes/notes/<id>.json` and the stills, changes the cutscene, and sets `"status": "done"` with a `"reply"` saying what changed. The reply shows in the viewer.

## Renders (for Claude)

These need a window: run them muted with `--audio-driver Dummy`. Each run takes about 30 s.

```
godot --audio-driver Dummy --path . res://cutscene_viewer.tscn --resolution 1600x900 -- --cutscene=<id> --cs-shots=<dir> [--cs-frames=0,45,90 | --cs-every=0.5] [--cs-ui=off] [--cs-filter=vhs]
```

More flags: `--cs-live=<s>` (each shot played live over the s before it, so flashes, blood and smoke show), `--cs-res=WxH` (the clean picture at that size), `--cs-play` (start playing) and `--cs-movie` (play once with no UI, then quit; with `--write-movie`). A file in a subfolder opens by its folder, as `--cutscene=trailer_stills/<id>`.

## The format

```jsonc
{
 "title": "...", "about": "...",
 "zone": "asagiri",            // data/zones/<zone>.json
 "origin": [x, z],              // world point that scene-local [0, 0] sits on
 "length": 12.0, "fps": 30,
 "filter": "clean",             // clean | vhs | gun_cam | broadcast (the default look; V switches it; any other word is clean)
 "tod": "day",                  // day | dusk | overcast | night
 "stamp": "1993.11.07",         // vhs: the date burnt into the tape; "tape_clock": s offset of its counter
 "gun_cam_label": "TYPE-77 03", // gun_cam: the REC label
 "props": true,                 // the zone's trees and buildings (6 s load; false for a quick test)
 "actors": [ ... ], "events": [ ... ], "camera": [ ... ]
}
```

Defaults: `zone` asagiri, `length` 10, `fps` 30, `tod` day, `origin` [0, 0]. Also read: `heights` (`"world"`: every height in the file is absolute), `tracer_width` (0.5 m), `glow` (bloom strength), `cam_lamp_from` (s: a lamp shines from the camera from then on), and the stage lists `slabs`, `flares`, `fireworks` (kinds `peony`, `ring`, `willow`), `fountains` and `confetti` (scripts/stage_fireworks.gd). Their keys are in the reference.

Positions are scene-local `[x, height above the ground, z]` in metres. The terrain height is added automatically, so a path at height 0 follows the ground. An actor with `"abs": true` uses absolute heights. Yaw is in degrees: 0 faces -Z (north), and positive values turn left.

### Actors

`{"id" (default a0, a1... in order), "kind", "mid": m (where "look at me" aims; default 9), "keys": [...]}`

- `kind` is `tsf` (the default), `grappler`, `tank` (`tank_class`), `warrior` (`soldier`), `destroyer`, `laser`, `heavy_laser`, `herd`, `fort`, `model`, `pilot` or `a6`. An unknown kind is skipped with a warning.
- `herd`: a crowd of BETA: `beta` (class), `count` (60), `area` ([60, 40] radii, one number a circle), `far`, `wander` (4 m), `own_pace`, `attrition` (`[start, end, share]` rows). `fort`: `sink` (m), `die_len` (3.5 s). `pilot`: `look` (a roster look), `scale`, `dance`. `a6`: `scene`, `livery`, `anim_speed`.
- Any actor: `abs` (key heights are world heights), `seabed` (over the sea, heights are above the seabed: wading).

- TSF extras: `"livery"` (a Livery preset name or a whole scheme object; left out, the machine gets the AI markings, an A-10 WARTHOG CAMO), `"number"`, `"style"`, `"rifle"`, `"pintle"`, `"lamps"`, `"lamps_off"` (s), `"unarmed"`, `"stride_k"`, `"dance"` (clips), `"mode"` (its mode until a key sets one).
- Keys: `{"t", "at": [x, h, z]}` plus any of the following. A value holds until the next key that sets it.
  - `"path": "line"` goes straight to this key. The default is a smooth curve through all the keys.
  - `"ease": "smooth" | "in" | "out" | "linear" | "step"` (step holds, then jumps) and `"cut": true` (jump to this key at its time).
  - `"face": "path" | "<actor id>" | "yaw"` (with `"yaw": deg`, `"yaw_off": deg`). `"spin"` turns the long way: it works by being there, so `"spin": false` turns the long way too.
  - `"pitch"`, `"roll"` (degrees: banks, tumbles, a quick-boost turn).
  - TSF: `"mode": "ground" | "jump" | "noe" | "haf" | "auto"` (auto: on the ground when under 1 m), `"throttle"` (0-1, else from speed), `"aim_pitch"`, `"aim_yaw"`, `"arms_up"`.
  - Grappler: `"gait": "auto" | "idle" | "guard" | "walk" | "run"` (other BETA ignore it). A Grappler's walk, scuttle and charge are otherwise chosen from its speed.
  - Any actor: `"show"` (0 hides it, 1 shows it). A6: `"anim"` (`walk`, `idle`, `lie_back`).

### Events

`{"t", "do": ...}`

| do | fields |
|---|---|
| `fire` | `actor`, `target` (a point), `dur`, `rate` (rounds/s), `arms` (both/left/right), `spread` (m), `hit` (gore where they land), `raise` (s the arms come up before) |
| `aim` | `actor`, `target`, `dur`: guns up on a target, no firing |
| `boost` | `actor`, `dur`: full thrust, plumes flared (a QB) |
| `slam` / `swipe` | `actor` (a Grappler), `miss` (claws stuck in the dirt), `side` (+1 / -1) |
| `kill` | `actor` (a BETA): its death and corpse, gore |
| `boom` | `at` (a point), `size` m |
| `sub` | `who`, `text`, `secs`: a subtitle |
| `card` | `text` (lines split by \n), `secs`: a title card |
| `sound` | `name` (audio/sfx/<name>_N), `db`, `at` |
| `beam` | `from`, `to`, `dur` (1.2), `width` (1.6 m); `fine` draws the game's thin Laser-class beam |
| `cull` | `herd`, `at`, `r` (20 m), `bursts` (14), `gore`: kills the herd's BETA round a point |
| `sever` | `actor`, `leg` (0-7): a leg comes off |
| `stab` | `actor`, `at`, `dur` (0.6): a sword thrust held out |
| `charge`, `hl_fire` | `actor` (a Heavy Laser charging, firing: 3 s, 2 s) |
| `salute` | `actor`, `dur`, `raise`, `drop` |
| `draw`, `sheathe`, `ready`, `sweep` | `actor`: the sword moves (`hand` r / l, `len`, `r` for a one-handed cut) |
| `music` | `file`, `from` (s into it), `dur`, `db` (-6), `fade`, `fade_out`, `muffle` (14 dB quieter, as through a wall), `duck` (dB lower under a voice) |
| `voice` | `voice` (an audio file played straight to the ear), `db`, `secs` |

`fire` also takes `from` (rounds leave a point, not the guns), `snd` and `snd_db`, `rotaries` (an A-10), `col`, `speed`, `len`, `flash` and `boom`. `kill` also works on models, forts and Heavy Lasers.

### Stills, effects and dialogue (the anime / light-novel layer: scripts/cutscene_panels.gd)

Drawn inside the cutscene's own picture, so the TV filters take them along with the 3D.

| do | fields |
|---|---|
| `cg` | an illustrated still over the whole frame: `image` (res://, cropped to fill), `dur`, `from` / `to` `[zoom, centre x, centre y]` (a slow pan / push-in), `fade`, `fade_out`, `ease`, `shake` px; no image: a storyboard placeholder frame with `label` written on it |
| `fx` | `kind`: `speedlines` (`at`, `clear`, `alpha`, `col`), `flash` (`col`), `impact` (black/white impact frames), `text` (a big sound effect: `text`, `at`, `size`, `col`, `tilt`, `shake`), `shake` (`size`), `bars` (letterbox, `size`), `fade` (`ramp` s to black; `out` clears from black); `speedlines` also takes `lines`, `flash` takes `alpha`; `dur` |
| `say` | the dialogue panel (the lounge conversation window's look): `who`, `text`, `secs`, `cps`, `accent` (#hex), `side` (left/right), `portrait` / `talk` (the bust and its mouth-open frame), `bust`, `face_crop`, `face_x`, `face_y`, `size`, and `voice` / `db` (a voice line) |
| `face` | a picture of someone in a box: `image`, `secs`, `fade`, `fade_out`, `accent`, `rect`, `shake`, `style` (`flashback`: warm, soft), `zoom`, `focus`, `feather`, `who`, `text`, `size` |

Top-level `"tv_filter": "vhs" | "broadcast"` picks the lounge TV's look (`broadcast`: an off-air show on a CRT). The viewer's V also has TV BROADCAST.

### Sets and models

- `"set": [{"kind": "house1|house2|shed|kura|shop|hall|flats|barn", "at": [x, h, z], "yaw", "size": [w, h, d], "wall": "#hex", "roof": 0-7}]`: the game's own buildings (Props), only those placed. `set` is built only when the zone's own props are not (`props` false, `studio`, or the lounge TV); with props on it is ignored. The default kind is `house2`; an unknown one is skipped. A street without the zone's full build, cheap enough for the lounge TV.
- Actor `"kind": "model"`: any .glb (`"scene"`), `"scale"`, `"toon": true` (toon-shaded materials). Its named parts are posed from key channels `squash`, `jaw`, `arms`, `flail` and events `roar` (`open` rad), `attack`, `flail`, `kill` (flattened, limp, eyes out). The defaults fit the Sigmoid (tools/blender/sigmoid.py: `jaw`, `arm_l/r`, `claw_l/r`, `leg_fl/fr/bl/br`, `eyes`). Other model keys: `vc` (a vertex-colour material kind), `hide` (parts not drawn), `hull` (`[half beam, half length]` kept clear of the sea), `rig` (`{jaw, arm_l, arm_r, claw_l, claw_r: [part, axis, sign], legs, eyes}`); its kill gore aims 2 m up unless `mid` says otherwise. Its origin is at its feet, so keep it upright or lift it when rolled.

### Swords, pintles, walls, lights

- TSF `"sword": "two"` (a Type-79 in both hands from the start), `"pintle": "t87"` (the Type-87-P on both pylons); key channel `pintles` (1: deployed).
- Events `slash` (`var` 0 down across, 1 rising, 2 flat; `hit`: the actor cut, gore at the blow), `parry`, `guard` (the high guard, held: a sword salute), `arc`, each the game's own SwordMoves pose, scrubbable.
- `fire` with `"arms": "pintles"` (or `pintle_l` / `pintle_r`): the shoulder guns.
- Model `"model_yaw"` (degrees, for a model not built facing -Z), `"screens": {"node": "res://picture.png"}` (a glowing picture on a screen surface).
- Event `burst` on a model: its parts named `prefix`* (`wall_chunk_`) fly from `from` (model frame) at `force` (`dir` biases them), tumble and land on `floor`; its `lamp` swings. All from the clock, so it scrubs.
- `"lights": [{"at", "color", "energy", "range", "flicker"}]`: point lights (a closed house keeps the sun out).

### A news programme (Teito News at Seven: data/cutscenes/news_*.json, built by tools/news_segments.py)

- `anchor`: a presenter still (`base`) with `talk` and `blink` frames that differ only at the mouth / eyes; the mouth follows the read's own speech envelope (`lips`, 15 a second from `lip_t`: tools/voice/news_split.py), a blink every few seconds.
- `box`: the over-the-shoulder picture (`image`, `rect`, `label`); `"censored": true` draws it withheld (IMAGE WITHHELD / WARTIME INFORMATION ACT): every picture of the BETA, by lore.
- `lower` (`title`, `sub`): the lower-third headline. `ticker` (`items`, `speed`, `clock`): the scrolling strip and the channel's clock.
- `cg` with `"fit": true`: the whole picture in the frame with bars (a card whose words reach its edges).
- Top-level `"studio": true`: no 3D world (no ground, no BETA meshes): the piece loads at once.
- The script: data/cutscenes/news/script.json (written, then passed by GPT for human-sounding speech), recorded as ONE take (tools/voice/news_take.mjs), split per segment (tools/voice/news_split.py).
- The lounge TV (LoungeAmenities.TvView.CHANNELS) has channels: 1 TEITO NEWS (`news_*`), 2 FROG SQUAD (`frog_squad_ep1_alt`, `frog_squad_ep1`), 3 BASE NET, 4 IBC 4 (a test card), 5 BWS (`worldnews_*`), 6 static. A channel's programmes play in turn, and a new `news_*` or `worldnews_*` file joins its channel.
- BWS World News (the TV's channel 5, data/cutscenes/worldnews_*.json, built by tools/worldnews_segments.py) is the same programme in English with its own look: `col` on `box`, `lower` and `ticker` (the channel's colour; `ticker` `tag` its name), `withheld` on a censored box (its three lines), no `clock`.

### Camera

`[{"t", "name" (labels the shot on the timeline), "at": point, "look": point, "fov", "roll", "shake" (m), "cut": true, "ease"}]`

A **point** can be an actor id (its middle), a local `[x, h, z]`, or `{"actor": id, "offset": [right, up, back]}` in that actor's heading frame (a chase camera); add `"hull": true` and the offset turns with the actor's pitch and roll too. An unknown actor id gives the scene's origin. Two keys at the same time, the second with `"cut": true`, make a hard cut.

## Not yet

- Wingmates on autopilot.
- A briefing screen showing a cutscene: the stage's viewport texture plus `CutsceneViewer.filter_shader()`.
- In-viewer keyframe editing. For now Claude edits the JSON.

## Mods

- `Cutscene.load_id` and `list` read through `Mods.read_json`, so a patch works: `patches/<mod id>/data/cutscenes/<id>.json`. Actors merge by `id`; `events` and `camera` have no ids, so a patch replaces those lists whole.
- A new top-level `data/cutscenes/<id>.json` is listed in DEVELOPER MENU > CUTSCENES. Files in subfolders are not listed (open them with `--cutscene=<folder>/<id>`). An id starting `news_` or `worldnews_` joins the lounge TV's channel.
- They are `data/` files, so they count in the multiplayer key: a mod that changes only a cutscene still has to match.
- More in [MODDING.md](MODDING.md) and [MOD_REFERENCE.md](MOD_REFERENCE.md#cutscenes).
