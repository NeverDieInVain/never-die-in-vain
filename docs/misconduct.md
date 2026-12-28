# Misconduct: the warnings, the remote lockout, the firing squad

The Developer, 2026-10-11: a pilot who keeps flying out of the fight against orders, or keeps
firing on their own side, has their TSF locked out by command, is court-martialled, and is shot.
The pilot dies (permadeath) and is struck from the roll. They are not entered in the Hall of
Heroes.

Code:
- `scripts/misconduct.gd` runs the tracker and the lockout.
- `scripts/firing_squad.gd` and `scripts/firing_squad_scene.gd` (`firing_squad.tscn`) run the scene.
- `Pilots.strike_from_roll`, `Pilots.record_execution` and `main.gd _court_martial` handle the record.
- `lounge.gd _show_executed` shows the result in the lounge.

Lines live in `data/radio_lines_conduct.json`. The art is `assets/lounge/execution_yard.png`
(`docs/art/execution_yard_job.json`).

## The ladders (host-authoritative, per human pilot)

### Out of bounds

You are **out** when you are more than **3.5 km** from every place the mission is about:
- the start;
- every named point of the story or sortie (`story.points`, which includes home and extract);
- the lead;
- the current objective;
- every awake BETA formation.

| Step | What happens |
|---|---|
| out 4 s (grace) | CP: order 1, "Leaving the AO, return immediately". A visible **30 s** countdown and an arrow back. A reminder at 45 % of the countdown. No strike. |
| countdown ignored | **Strike 1.** CP: order 2, "That's an order... any further and it's desertion". **25 s**. |
| ignored | **Strike 2.** CP: **final warning**, naming you: "This is your final warning. Turn back, or command takes your machine." **20 s**. |
| ignored | **REMOTE LOCKOUT** |

- Back inside at any point, the countdown stops and CP says "Don't leave your post again". Your strikes stay.
- Every **180 s** back inside forgives one strike.
- Leaving **3 times within 300 s** is a strike by itself. It can never skip the final warning.
- The fastest possible lockout is **79 s** straight outside while ignoring four calls. A single excursion that you correct never triggers it.

**An A-10 is never out of bounds** (2026-12-22): with no boost in NOE the flight can leave it kilometres behind, so it gets no orders, strikes or lockout for it. Friendly fire counts as ever.

### Friendly fire (non-TSF)

**What counts:**
- This machine's own damaging rounds and bursts that strike the allied registry: army vehicles and the convoy, trench sections and emplacements, refugee crowds and buses.
- Buildings that those rounds bring down.

**How it is applied:**
- Hits are traced on the shooter's machine and sent to the host every 0.2 s.
- The host applies the damage (kind `"tsf"`, at **3x** a round's BETA damage).

**Scoring:**

| Hit | Points |
|---|---|
| civilians, per round | 0.3 |
| civilians, per person killed | 1 |
| army, per round | 0.15 |
| army, per casualty | 0.5 |
| vehicle destroyed | 3 |
| emplacement destroyed | 3 |
| building brought down | 0.5 |

**Collateral:** if a BETA is within **500 m** of the hit, it scores **x0.02** and never moves the ladder. This covers the splash from fighting the BETA where they are.

**In combat** (the 0.6.3 playtest: "need a bit more headroom as a TSF pilot, some FF is inevitable"): if BETA are within **1.5 km** of the shooter but not at the hit (a stray round, a truck driving into your stream, rounds through a unit at range on their way to the herd), the hit scores **x0.3**. It still moves the ladder, so sustained fire on our own side in the middle of a fight still escalates.

The army and evac control only yell on the net once the score is past **2**, or on a casualty.

| Step | Needs | What happens |
|---|---|---|
| 1 | score >= 4 | A sharp warning from a wingmate, Kurenai, or CP: "Watch your fire, watch your fire! Civilians are in the way!". The army or evac control yells on the net. **No strike.** |
| 2 | score >= 9, a new hit >= 6 s after step 1 | **Strike 1.** CP: "Cease fire immediately! That is an order!" |
| 3 | score >= 14, the same rule | **Strike 2.** CP: "Check fire! Check fire!" |
| 4 | score >= 19, the same rule | **Strike 3.** The **final warning**, naming you: "One more and command takes your machine." |
| lockout | any hit >= 6 s after the final warning | **REMOTE LOCKOUT** |

- A few stray rounds in a fight get nothing. One wild burst gets you shouted at, and nothing more.
- A lockout takes about 24 s of sustained fire on your own side away from any fight (longer in one), through four warnings.
- The score bleeds away at 0.25 per second once you have gone 8 s without a hit.
- Every **60 s** clean forgives a stage. Back at stage 0 the HUD says FRIENDLY-FIRE WARNING LIFTED.
- The warning banner itself shows for 4.5 s (the final warning 7 s).

TSF-on-TSF fire is out of scope. The IFF fire inhibit already holds fire on friendly TSFs.

**Off for:**
- the simulator;
- a story's premade pilot (FIREFLIES);
- the debug flight and debug scenes;
- the showcase;
- tutorials;
- `--no-conduct`.

## The lockout

The machine powers down where it stands:
- The screens go to standby and then dark.
- REMOTE LOCKOUT / COMMAND AUTHORITY / 遠隔停止 is shown.
- The controls and the autopilots are cut, and the machine is invulnerable.
- CP: "By command authority, your machine is being shut down remotely."

After 9 s the pilot is **RELIEVED OF COMMAND** (`player.kill(Misconduct.CAUSE)`). There is no grief call and no SIGNAL LOST.

**Solo:**
- The debrief's status is **RELIEVED OF COMMAND - ARRESTED**.
- The pilot's row reads **ARRESTED**.

**Multiplayer:**
- Only the offender is removed.
- The others get a toast and CP: "One machine has been locked out. The MPs are on their way. Continue the mission."
- The offender's TSF stands powered down on their screens. It is never wrecked (state flag bit 32768).
- The debrief row reads ARRESTED.
- Only the offender sees the court-martial.

## The court-martial and the firing squad

**The setting:** the north wall at dawn.

**The reading:**
- Col. Kuze reads the findings outdoors (Japanese, with English subtitles), charge by charge, from the record.
- While he reads, a typed **charge sheet** shows: the accused's rank, name and callsign, the mission and date, and each charge with its specification and count.
- The finding and the sentence are stamped on the sheet.

**The charges:**
- Out of bounds: DESERTION IN THE FACE OF THE ENEMY; WILFUL DISOBEDIENCE OF A LAWFUL COMMAND (orders); ABANDONING POST (exits).
- Civilians: WILFUL KILLING OF NON-COMBATANTS (killed), or UNLAWFUL ATTACK ON CIVILIANS (rounds).
- Army: WILFUL ATTACK ON ALLIED FORCES (casualties).
- Property: WANTON DESTRUCTION OF MILITARY PROPERTY (destroyed).
- Friendly fire after two or more warnings: WILFUL DISOBEDIENCE (cease-fire orders).
- Always: CONDUCT PREJUDICIAL TO GOOD ORDER AND DISCIPLINE.
- Then: GUILTY ON ALL CHARGES, and the sentence: DEATH BY FIRING SQUAD, TO BE CARRIED OUT IMMEDIATELY.

**The execution:**
1. The MPs step away. A muffled drum.
2. The sergeant gives the commands: 構えっ, 狙えっ, 撃てっ. The volley.
3. The accused falls.
4. Kuze: "Strike this name from the roll."

**The ending:** a card, then the lounge. The lounge shows the **EXECUTED** card and the enlist.

**Skipping:** the scene can be skipped only after it has been seen once (`account.seen_firing_squad`).

**The record:**
- `finish_mission` keeps the death bookkeeping (pilots_lost).
- There is no Hall of Heroes entry.
- `server.struck` records the execution and locks the identity against re-enlisting.
- `account.struck_from_roll` keeps the terse note.

**The cast remembers:**
- Everyone on the base heard.
- Whoever flew that sortie heard the lockout.
- The pilot's romance partner gets a note of their own.
- These notes go into the next pilot's character memory (`account.memory_pending`).

## Tests

**Forcing each path:**
- `--conduct-test=oob`: from 20 s, flies flat out away from the mission.
- `--conduct-test=oob_far`: the same, put 500 m outside the AO at 5 s (an A-10 takes minutes to get there).
- `--conduct-test=ff_civ`, `ff_army`: real rounds from your guns at a friendly unit with no BETA near.
- `--conduct-test=collateral`: the same at a unit with BETA on it. This must never lock out.
- `--conduct-test=ff_incidental`: once BETA are within 1.5 km, two short strays and one wild 4.5 s burst into a friendly unit. At most one warning, lifted after 60 s; never a strike.
- `--conduct-test=ff_burst`: the army fired on until the first warning shows, then never again. The WATCH YOUR FIRE banner must leave the screen when its time runs out (0.6.7 report #3: it stayed drawn for good), and the warning lift; `MISCONDUCT TEST ff_burst PASS / FAIL`. Under any conduct test the banner is checked 1 s after its time (`MISCONDUCT TEST banner cleared / FAIL`).

**Logging:**
- `--conduct-log` prints every event.
- A `MISCONDUCT SUMMARY` line is printed at the debrief and on exit.

**The scene:**
- Debug scene `firing_squad` (`--fs-kind=ob|ff`).
- `--fs-time-scale=N` runs it faster.
