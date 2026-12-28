# 04 — Missions, the story sequencer, modular sorties and radio

Line numbers are from 2026-11-15.
Deeper docs: **`docs/MISSION_RULES.md` (read this first for any mission work)**, `docs/sortie_modules.md`, `docs/cutscenes.md`.

## 1. Mission data
Each mission is `data/missions/<id>.json`.

### Top-level keys
- **Board and lounge:** `id name difficulty category order description lounge_cast briefer player_wing steps slides briefing params`.
- **World:**
  - `zone start embark weather clearings front_lines front_band`.
  - `formations`: the BETA nests. Their index order is what `story.groups` names.
  - `allies`.
  - `allies_later[wave]`: groups built at load and spawned on a cue (`Allies.prewarm_mechs`).
  - `defences` (otherwise the zone's own are used).
  - `ride_home` (for GroundRide).
  - `evac resupply hunt captain fleet operation`.

### The `story` block (read by `Story.setup`)
- **Identity and start:** title, start, hangar, carrier start.
- **Places:** `points` (name → place) and `groups` (name → nest index).
- **`flight`:** the cast, each with `{slot cs label park offset livery loadout skill tough class}`.
- **Rules:** the radio rules (`alias`, `radio_*`, `react_*`), the laser rules, `follow`, `persona`, `success_endings`, `epilogue`.
- **`beats`:** the sequence itself.

### A beat
`{id objective waypoint pilot lead{} cues[] until{} next …}`

- **`lead`** sets the fake lead pilot the wing follows: `{mode: route|hold|fight|ring|climb|flee|plan, to, via[], speed, agl}`. `plan` is the route authority (`FlightRoute`).
- **A cue** is `[t, "name", args…]`. `t` is beat seconds, or a trigger string: `dead:<cs>+s`, `after:<line>+s`, `when:<cond>+s`, `landed+s`.
- **`until`** holds the exit conditions, checked in `Story._next`:
  - common ones: `t arrive near kills cleared gone lasers_dead timer downed airborne`;
  - plus module-specific ones.

### The two mission families
1. **Scripted story missions**: `story_01` FIREFLIES, `story_02` MINAMIDA LINE, `story_alarm`, `prologue_01`, `tutorial_02`, the intro sims. The whole story block is hand-written, and the cast die on cue.
2. **Modular sorties.**
   - The mission file is a tiny template (`"sortie": "<type>"`, zone weights, wing).
   - The content lives in `data/sorties/<type>/sortie.json` plus per-variant packs.
   - It is compiled into an ordinary story mission (§3).

**Training sims** (`Training.is_sim`) and the legacy `operation` block have their own drivers.

## 2. The story sequencer (`story.gd`, class `Story`)
- **Created by main** if the mission has a story block. main calls `story.update(dt)` every physics tick.
- **`Story.leader_for(wm)`** gives every wingman its lead: a `Story.Lead`, which is a fake pilot point with a `FlightNav`.
- **Each tick:**
  1. Guards and protection, endings.
  2. `beat_t += dt`, then run due cues.
  3. Nags, music, the radio queue, lulls.
  4. Module ticks (`StoryFront`, `ss`, `rs`).
  5. Move the lead, advance groups, the scripted kills.
  6. Follow, HUD.
  7. **Last:** `_next()`, then `_enter(next_beat)` if a condition was met.
- **`_cue`** is one big `match` of about 70 arms: `say`, `wake`, `advance`, `stream`, `ring`, `kill`, `weapons`, `lead`, `park`, `laser_salvo`, `jump_wreck`, `reinforce`, `the_end`, `funeral`…
  - Unknown cues pass on, in order, to `rs.cue` (Resupply), then `ss.cue` (StorySortie, which passes to `hunt` and `evac`), then `StoryFront.cue`, then `Tutorial.cue`.
  - **A cue name defined in Story shadows a module's cue of the same name.**
  - **`_next` / until** delegates the same way.
- **Talking to the rest of the game:**
  - Radio: a story-owned queue in `_queue_line`, `_say`, `_flush_queue` → `radio.event(id)`.
  - Swarm: `nest_blobs wake_nest move_formation clear_spot set_speed_k vaporise_groups`.
  - Wingmen: `m.add_wingman`, plus `story_park` and the other story fields.
  - HUD objectives; `FlightPlan` / `FlightNav`.
- **Plug-ins:**
  - `StoryLulls`, `StoryFront`, `Prologue` / `Tutorial`, `Depot`, `DeathCam`, `Funeral`, `CarrierStart`, `DeckRecovery`.
  - `KillDoctrine` / `KillPressure` (`kd`, `kp`).
- **Modules push a temporary waypoint and objective** with `s.set_detour(dict)`.
- **Co-op.** The host runs the beats. Clients run only the cues listed in `StorySortie.CLIENT_CUES`; the rest arrives through `Net.sortie_ev`.

## 3. Modular sorties
1. **Load.** `SortieGen.load_mission(id)` returns `compiled(m)` for a template.
2. **Roll** (`roll()`, seeded).
   - It picks one variant per stage, weighted by the board grade (D/C/B/A/S), within a threat band, applying `needs` / `excludes`.
   - It also rolls the nest site, strain and hunt layout.
   - The leader's roll travels in the lounge "prime" message, so every machine compiles the same mission.
3. **Compile** (`compile()`).
   - It concatenates the stage beats and merges formations, allies, defences, evac, resupply and briefing.
   - It resolves the placeholders (`@next`, `@stage:`, `role:<path>`, `group:`).
   - It sets the Destroyer budget, the wave director pool (`_director_compile`), convoy ambushes, strains and grade hardship.
   - `validate_all` / `check` are the QA functions.
4. **Run.** `StorySortie` (`story_sortie.gd`) owns the sortie extras at runtime: reveal, barrage, bombers, supply and bingo calls, wind-down, and objective status for the debrief.
   - It creates modules from mission keys:

     | Key | Module |
     |---|---|
     | `evac` | `Evac` |
     | `hunt` | `SortieHunt` |
     | `captain` | `SortieCaptain` |
     | `director` | `WaveDirector` |
     | `other_wing` | `OtherWing` |
     | `relief` | `ReliefFlight` |
     | `front_life` | `FrontLife` |

   - Helpers: `SortieGrade`, `SortieFlow` (board → briefing → launch, shared by both lobbies) and `AfterAction` (simulates the rest when the last human dies).
- **Types** (`data/sorties/`): laserjagd (v2 is the live one), captain, snd, refugee / refugee_v2, seawall (`"base": "refugee"`), hive_landing (BEACHHEAD).

## 4. Radio and voice
- **Data.** `data/radio_lines.json` holds speakers, callsigns and lines (`{t?, speaker, tags, ja, en, to?}`), with themed extra files merged in through `Radio.EXTRA_LINES`. The audio is `audio/radio/<id>.*`.
- **`Radio`.**
  - `say(...)` queues lines without overlapping; urgent lines cut in.
  - `event(id)` resolves aliases and variants.
  - `tier(id)` sets priority.
  - Formal "to" calls are assembled from callsign clips.
  - `death_burst` covers reactions to a downed mate.
- **`PilotRadio`** voices the generated pilots. **`BarkContext`** gates each situational line on a precondition, and the BARK AUDIT at the end of an automated run fails any line that broke its rule.
- **Quiet stretches:** `StoryLulls` for hand-written beats, `SortieChatter` / `PilotRadio` banter for sorties.

## 5. Mission modules and the shared-systems rule
MISSION_RULES §6.1: **one shared system per behaviour, never per-mission copies.** A mission only names data; the shared system does the work.

| Module | How it plugs in |
|---|---|
| `Evac` (+ `EvacPaths` / `EvacCrowd` / `EvacPressure`) | Made by StorySortie when the mission has `evac`. Uses `set_detour` and `Net.sortie_ev "evac"`. |
| `Resupply` | Made by Story if `Resupply.wanted`. Called directly via `rs.cue` / `rs.until`. Static `plan` / `check` / `CUES`. |
| `SeawallSite` | A **map-site feature, not a story module.** `ZoneProps` attaches it on any zone with a `wall` feature (`SeawallSite.current`). Queried by swarm, allies, defences, lasers, props and evac. |
| `HiveSite` / `HiveTunnels` | Attached by ZoneProps; structure only. |
| `CarrierStart` | Made by Story for `fleet.carrier` + `carrier_start`. |
| `GroundRide` | `GroundRide.tick` is called from main and reads `ride_home`. |
| `ReliefFlight` | A StorySortie cue. |

## 6. Cutscenes and intros
- **Data cutscenes** (`data/cutscenes/<id>.json`).
  - `Cutscene` evaluates them; `CutsceneStage` is the 3D world; `cutscene_viewer.gd` is the viewer and note tool.
  - They are standalone playback, not Story cues.
- **Briefing:** `BriefingScreen`, driven by the mission's `briefing` array.
- **Intros are lobby flows, not Story.**
  - `IsoIntro` is current, owned by `chibi_lobby.gd`, saved in `user://intro2.json`.
  - `Intro` is the older "Passing Out" one.
  - `SimBout` runs the 4v4 simulator missions.

## 7. Gotchas
- **Helpers reach into Story's private members:** `s._flat` (88 uses), `_advancing` (50), `_queue` (45), `_say` (40), `_cue` (23), `_march`, `_music_base`, `_trim_to`, `_end_t`. Keep those names.
- **Member declaration order matters.** For example, `nav` is initialised from `lead`.
- **The compile is deterministic.** Anything random must use the sortie seed, or run on the host only.
- **A new client-side cue goes in `CLIENT_CUES`.** Bump `NET_PROTOCOL` when the sync changes.
- **Test flags are woven through `story.gd`.** For example `--beat=`, `--tough` and `--story-down=`.
