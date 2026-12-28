# THE NEW INTRO: first day to the simulator, design draft

Status: APPROVED, being built (the Developer 2026-11-06: "start it all").
Read docs/MISSION_RULES.md first. It replaces PASSING OUT (docs/story/intro_sequence.md, scripts/intro.gd) as what plays
after the character creator. Tone: jovial, light-hearted and a bit competitive. The prologue has just been grim; this is
the relief.

## The flow

| # | Where | What happens | Ends when |
|---|---|---|---|
| 1 | Main entrance to the lobby | The new pilot walks in, straight from the creator. | They reach Kurenai. |
| 2 | Lobby | Kurenai checks the transfer papers. A quick recap talk. She sends them to claim a room, with a classmate to show the way. | The talk ends. |
| 3 | Bedroom hall | The classmate walks them there, chatting. The player claims a room at the desk (the existing claim). | They lie down: fade, "sleep". |
| 4 | Classroom | Wake at a desk mid-lecture. Yashiro has spotted the nap. The class laughs and ribs them, each in character. | Yashiro starts asking. |
| 5 | Classroom | The quiz: multiple choice, picked to flummox. Wrong answers get laughs, never a game over. | She dismisses the class: simulator lesson with Kurenai soon. |
| 6 | The whole base | Free roam, a few minutes: walk, talk to the class, try things. | The PA calls everyone to the briefing room. |
| 7 | Briefing room | Kurenai on the simulator lesson: a quick recap of the basics and the rules of the bout. | Everyone goes to the pods. |
| 8 | Simulator: mock city | 4 v 4, round 1. | One side all out. |
| 9 | Simulator: mock city | 4 v 4, round 2, with the player's loadout swapped. | One side all out. |
| 10 | Back at the pods | Banter about the score. Kurenai addresses everyone: graduation soon. Dismissed. | MISSION COMPLETE. |

After that the board is open and Mission 2 (not built yet) starts from it when the player chooses.

## The class
The eight of the old intro, which fills 4 v 4 exactly:
- **Player's team:** Kagari, Tsukikage, Hayabusa, the player.
- **The other team:** Shirasagi, Kogarashi, Ibuki, Shigure.

Everyone is a cadet, and the AI flies at rookie skill.

Who does what in the talks (my call, easy to change):
- **Ibuki shows the player to their room.** She's the class's warm big sister and always hungry.
- **The nap:** Kogarashi laughs loudest, Shirasagi makes a polite remark with a needle in it, Hayabusa teases, Tsukikage chides, Shigure whispers the answer too late, and Kagari tells them off.

## The quiz
Yashiro asks about history and basics, the kind of thing a napper wouldn't know. It's for laughs, as the old one was.
- "Where did the first BETA landing unit come down on Earth?" Answer: **Kashgar, 1973** (China's Xinjiang).
- The rest to be drafted with the same flavour (BETA classes by name are fine in a classroom, only the sims keep them out).
- About 4 or 5 questions. The score only changes the banter.

## The simulator bout

### The map: a mock city
A new, plain block city on the simulator's terrain-model look (SimDeck look 6): streets of matte building blocks for
cover, with no BETA and nothing alive. Modelled in Blender as a small modular set. It must read as "obviously a sim".

### Teams and loadouts
Each team is **2 shield + gun x 2** and **2 sword + gun x 2**.
- The player flies **shield in one round and sword in the other**.
- One team-mate swaps the other way, so the team stays 2 and 2.

### The rules
A machine is out when it's "destroyed" or disabled. A side with nobody left loses that round. Two rounds, so a 1-1 is
possible and left as a draw for the banter. Nothing is really damaged: the simulator says what would have happened.

### Damage (first numbers, to tune by playing)
AI rookies' cuts glance 55 % of the time (35 % damage, not out) so rounds aren't over in 20 s; the player's clean cuts always finish a machine. The AI starts spread over 9 s.
The TSF is tough at range and vulnerable close up, and the sword ends arguments.

| Attack | Effect |
|---|---|
| Rifle, over 400 m | No damage: the rounds arrive slow and visibly ricochet |
| Rifle, 400 m down to 100 m | Damage climbs from almost nothing to full, ricochets thinning out |
| Rifle, under 100 m | Full damage |
| Sword, clean hit | That machine is out, one blow |
| Sword into a raised shield | The shield takes it and is knocked away (no second block) |
| Shield up against rifle fire | Blocks everything from the front |

### What's already there, and what's new
- **Reused:**
  - Prologue's "bout" (teams, start lines, out handling, score card).
  - MeleeAI, which already fights hostile TSFs with swords.
  - ShieldBlock, SwordCqb and the loadout code.
  - SimDeck.
- **New:**
  - Range-based TSF-on-TSF damage and the ricochet effect.
  - Two rounds and the loadout swap.
  - AI that plays each loadout: shield-carriers advance behind the shield, sword-carriers close in using cover.
  - AI that moves through streets of solid blocks. This is the riskiest part.
  - The block city.

## The base scenes
All of it runs in **the current iso base (ChibiLobby) on Set 4 models**, not the old intro's room3d stage and classic
chibis. The base already has the entrance, lobby, bedrooms with claiming, classroom with Yashiro and seats, the briefing
room, the sim pods, the PA and free walking. IsoMuster already walks a crew to the briefing room.

New for the base:
- A small scene director: walk the cast about, hold the player, run a talk with choices, gate each step.
- The quiz on screen (the old intro's quiz logic, new home).
- Free roam with the rest of the base's terminals left working or politely shut (see the question list).
- The save point at each step, so a quit picks up there, as the old one does.

## The cast's models
Only Kurenai and Yashiro have their own Set 4 models today. **BUILT:** the seven classmates are the Set 4 body with stock hair, tinted (IsoIntro.CLASS), casual for the morning and hardsuit for the
simulator. Bespoke models can replace them later. Their portraits exist.

## Voice
Fully voiced in the established voices, by the voice script process: full script, GPT human-speech pass, one continuous
take then split, Gemini QC, loudness match. Natural speech throughout, and this time the acting can be playful: the
high-stress rule is for combat, and this is a laugh.

## What goes away
Retired with the old intro, kept in the repo unless told otherwise:
- **Home, breakfast, the family, the bus.** The player's family and sibling no longer appear on screen.
- **The evening with the wing, Kagari's briefing.**
- **The paint bout at Minamida, its RTB alert and the first live intercepts.** The Hotaru news went with that alert, so nothing tells the class about Hotaru now.

The old exercise's "bout" code stays and becomes the new bout's base.

## Build order (show after each step)
1. The bout on its own, from a debug scene: city blocks, teams, rules, damage, AI, two rounds. It's the riskiest part and the heart of it.
2. The base director and the first scenes: entrance to bed.
3. The classroom and quiz.
4. Free roam, the PA, the briefing, the pods, the ending, joined up end to end.
5. Classmates' Set 4 looks (can start alongside step 2).
6. Script, human-speech pass and voices, last, once the scenes are settled.

## Decided (the Developer 2026-11-06)
- **Singleplayer, AI only for now.**
- **Rank:** the class are **cadets**. The graduation Kurenai announces at the end makes them full (rookie) pilots.
