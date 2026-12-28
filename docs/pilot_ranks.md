# Pilot class (built 2026-10-11)

The Developer: "grade recruits with a 'rookie, pilot, veteran, ace, ???' status ... They rank up when completing X amount of missions, with a min requirement of alphabet class."

A pilot's CLASS is how good they are. It is not the military rank (2ND LT., 1ST LT., CAPT.), which stays as it was.

**XP since 0.7.11** (the Developer 2026-12-22: "rework so its XP based ... harder missions promote you faster but you can still become an Ace from simpler missions grinding enough"). Before, each class wanted a number of completions at a letter, and an ACE could only come from S missions.

## XP a completed mission gives (`xp`)
| D | C | B | A | S |
|---|---|---|---|---|
| 1 | 2 | 4 | 7 | 10 |

## The classes and what they need (data/pilot_ranks.json)
| Class | Needs (to be promoted into it) |
|---|---|
| ROOKIE | where everyone starts |
| PILOT | 6 XP |
| VETERAN | 30 XP |
| ACE | 100 XP (10 S missions, 25 B or 100 D) |
| ??? | 10 completions at S, 5 of them flawless (VICTORY, nobody lost), and 1500 lifetime kills |

- **A completion** is a mission ending in VICTORY or PYRRHIC VICTORY that the pilot came home from (alive at the debrief; an ejected pilot who was picked up counts). FAILURE - WITHDRAWN, TOTAL LOSS and a KIA don't count.
- **The letter** is the mission's final roll (`sortie_final`: the DIFFICULTY, lifted by what went wrong), else its DIFFICULTY (`sortie_tier`, D-S).
- **XP isn't stored:** it is worked out from the completions per letter (`class_done`), so a pilot from before 0.7.11 has all they ever flew for. Nobody loses a class.
- **Someone who joined above ROOKIE** (a recruit, Zero wing) starts on their class's XP (`class_done.xp0`).
  - Story missions have fixed letters (`story_grades`): prologue_01 D, tutorial_02 D, story_01 (FIREFLIES) C, story_02 B. The prologue and FIREFLIES are flown as a premade pilot, so they never credit the player's own pilot.
  - Any other mission (the untiered sorties, the operations) counts as `default_grade`, C (the same default the WARDROBE rewards use).
- **One promotion per debrief at most.**
- **The hidden class** is KENSEI (剣聖, "sword saint"). It shows as "???", and so do its needs, until anyone on this account or base reaches it (`legend_seen`, in the account and the server record).

## The TSF a class may fly (`tsf`, 0.7.11)
The Developer 2026-12-22: "allow TSF selection for pilots through the mission board somewhere, based on rank". Looks only: an AI's flight and armour don't change with its machine.

| ROOKIE | PILOT | VETERAN, ACE and ??? |
|---|---|---|
| `f4` | `f4`, `f15` | `f4`, `f15`, `t94` |

- **The pick** is a button at the end of each roster pilot's WING row on the MISSION BOARD (`MissionBoard.wing_tsf`). It steps through what the pilot's class may fly. Only the host changes it; guests read it.
- **Stored** as the member's `tsf` in the base's server record, so it is saved, follows the pilot into any slot, and guests have it with the rest of the record. No wire change: an older client ignores it and draws the `f4`.
- **No pick, or one the class no longer allows** (or a machine this PC hasn't got): `f4` (`PilotGen.tsf_of`).
- **In the sortie:** `PilotGen.plan_tsf` (main.gd, before the wing is built) works out each AI slot's machine from the same pilots `begin_sortie` maps, and `MechModel.style_for` asks it (`tsf_at`) for the player's own flight only. data/tsf_models.json still wins over it. Stories, the simulator, mercs, the PLAYTESTING page's fresh pilots and the other flights (generated on the spot, not roster pilots) keep the usual machine.
- **Mods** can change the ladder, with a custom TSF's id too.
- **Check:** tools/wing_tsf_test.tscn; two machines: `SORTIE_EXTRA="--wing-tsf=f15,t94" HEADLESS=1 tools/sortie_test.sh -m together` (both logs' `PILOTGEN TSF flown` lines must agree).

## Who has one
- **The player's pilot:** `Pilots.me["class"]` and `["class_done"]` (completions per letter, plus `S_flawless`).
  - It is credited in `Pilots.finish_mission` (main.gd passes `class_letter()`).
  - A pilot from before this is rebuilt on load from its own grade history (`tier_grades`, and story completions at their letters), with every promotion it would have earned.
- **Roster pilots:** generated pilots and Zero wing, `member["class"]`. They are credited in `PilotGen.finish_sortie`, or on a client's own sortie through the host's `host_report` (the report carries the sortie's `letter`, `ok` and `flawless`).
  - Old generated pilots are given a class by sorties flown: 8 or more VETERAN, 3 or more PILOT, otherwise ROOKIE.
  - Zero wing join as VETERAN (`zero_start`).
- **The story cast** (`cast`): Kurenai is an ACE and an officer. Zero wing VETERAN, Tachibana VETERAN, the Hotaru cadets ROOKIE.

## Recruits come by the player's class
`PilotRanks.recruit_class(seed, k, player)` uses the host's pilot's class, staggered (the Developer: "if you are an ace, you might be able to recruit veterans and rarely another ace; if you are a rookie, there are no veterans or aces, sometimes standard pilots"). The odds are `recruits` in data/pilot_ranks.json:

| Host's class | ROOKIE | PILOT | VETERAN | ACE |
|---|---|---|---|---|
| ROOKIE | 80% | 20% | - | - |
| PILOT | 50% | 45% | 5% | - |
| VETERAN | 15% | 50% | 32% | 3% |
| ACE | - | 30% | 62% | 8% |
| KENSEI | - | 25% | 62% | 13% |

Never the hidden class.

## In the air (scripts/wingman.gd)
Each roster pilot's Wingman flies with their class's `skill` block (`PilotGen._apply_classes`; tests `--wing-class=ACE`). The blocks add moves on top of the old skill keys. A Wingman with no class flies exactly as before.
- `dash`: the chance a Destroyer-class charge it reads gets the dash at all.
- `qd_chain`: QUICK DASHES chained per evasion, QD_GAP (0.15 s) apart before the full cooldown.
- `qd_combat`: combat quick-dashes per second while BETA are within 70 m.
- `jink`: multiplies the chance it reads a Grappler-class slam.
- `chaff_at`: seconds of a Laser-class charge before the chaff goes.
- `flank`: aggressive flanking, its fight spot moved off the line from the lead to its target, out to its side and in a little.
- `shake`: the cadence of the dodges that shake off clinging Tank-class.

What each class does:
- **ROOKIE:** slow, shaky aim; hesitates. Dashes out of only 35% of charges; no combat quick-dashes; late chaff.
- **PILOT:** dashes out of every charge it reads and hops reliably; the odd combat dash.
- **VETERAN:** since 0.7.10 a little sharper than the old default (reaction, aim, steadiness and jinks ~15-20% better), plus chains of 2 quick-dashes, more combat dashes, chaff at 0.5 s and some flanking.
- **ACE:** fast, accurate aim (0.7.10: ~25-30% better again); chains of 3 quick-dashes, spammed in combat; aggressive flanking; chaff at 0.32 s.

0.7.10 rebalance (the Developer: "VETERAN and ACE boosted more, ROOKIE a modest bump"): ROOKIE ~10% better across the board, PILOT unchanged, KENSEI kept a step above ACE; the blade (`melee`) blocks unchanged. Every key: `docs/MODDING.md`, "Pilot skill and AI behaviour".
- **???:** near-perfect.

Dashes cost propellant and keep the cooldown after a chain, so an ace is excellent, not invulnerable.

**Capt. Kurenai** flies as an ACE (`"class": "ACE"` on her flight entry in THE CAPTAIN'S WING and Story Mission 2; Story Mission 2 keeps its calm `fidget` and has no flanking). Her protections are unchanged: tough, the damage share, the recall.

## UI
- **Lounge:** a coloured class tag over every roster pilot's, other human's and Kurenai's name.
  - The WING board and its pick list show it.
  - The dress uniform in your quarters (AWARDS) shows your class and your progress ("NEXT: VETERAN  12/30 XP").
  - The briefing's ready list and the welcome cards show it.
  - The PERSONNEL notice reports promotions and each recruit's class.
- **HUD:** a 3-letter badge on the roster.
- **Debrief:** each row's class under the name.
  - A promotion shows in gold ("PROMOTED: VETERAN"), with a banner for your own and a short fanfare (audio/sfx/promotion_fanfare.wav).
  - Otherwise your own line under the payout: "+4 XP    NEXT: VETERAN  12/30 XP".
  - The notices are a preview (`PilotRanks.preview`). The record is written on the way home.
- **Chat:** the window's sheet shows the class (and a roster pilot's progress). The Hall of Heroes detail shows the fallen's class.
- **Multiplayer:** a human's class rides their lounge hello (`"class"`, `Net.classes`, NET_PROTOCOL 34). The host keeps the roster's.

## The LLM (char_chat.gd system_prompt, PilotRanks.chat_block)
The character is told both classes and how to address the pilot:
- Peers talk as equals and never say "rookie", "kid" or "newbie".
- Juniors are respectful.
- Only someone clearly senior may say "rookie", rarely.
- Kurenai (an officer) keeps her command manner and may call a junior "rookie".

Persona text that called the player "rookie" whatever their class was removed:
- the generated pilots' "or 'rookie'";
- Tachibana's greeting;
- the personality labels "Rookie" and "Veteran", now Nervous and Grim.

## Tests
- `res://tools/ranks_test.tscn -- --ranks-test`: the thresholds, the player's and a roster pilot's debriefs, the migration, the hidden class, the recruit distribution, the skill blocks and the chat blocks.
- `--rank-log` on a mission: WINGRANK lines at the debrief (class, kills, accuracy, damage, hull, dashes, quick-dashes, chains, slam jinks, alive).
