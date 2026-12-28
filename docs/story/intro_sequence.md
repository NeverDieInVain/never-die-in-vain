# Single-player intro: "PASSING OUT" (draft storyboard, 2026-10-24)

The Developer: "start on the single player post prologue intro sequence. Player wakes in their room, civilian home ... bus
... base ... Kurenai ... first class ... review questions ... socialising ... sleep ... briefing by Kagari ... paintball 4 v 4
... RTB, sirens ... Hotaru flight wiped out ... arm up with live rounds ... follow Kurenai on basic BETA intercepts."

**Where it sits:** after the FIREFLIES prologue (Hotaru Flight, premade pilot) and the character creator. It replaces the
current hand-off into Story Mission 2 (the Minamida Line); the created pilot joins Kurenai's wing at its end. The setting
is 1998, just before Kyoto falls: the BETA are in Kyushu, the schools are rushing classes through.

Pacing target: about 35–50 minutes, playable straight through, with chapter saves between scenes.

---

## The scenes

| # | Scene | Where | Play | Built from |
|---|---|---|---|---|
| 1 | **Waking up** | The pilot's bedroom in the family home (new civilian room) | Walk around; the **mirror** opens the appearance editor (the creator's options plus the casual outfit); look at photos and shelves (small flavour lines); a radio murmurs news from Kyushu | Room kit, new civilian art set, bedroom systems, chibi |
| 2 | **Breakfast** | Downstairs: kitchen and living room (one room) | Short VN-style talk: the **concerned mother**, **proud father**, **younger sibling** (gives you a keepsake: a cockpit photo slot item). A choice or two that only colour the replies. Leave by the front door. | Room kit, VN chat window (scripted, not AI), 3 new portraits and voices |
| 3 | **The bus** | Street outside the house; then on the bus | The bus pulls up (cutscene); get on; a short ride montage (window views: town, then the countryside, a TSF convoy, the base gate) | Cutscene system (JSON), the chibi, a Meshy bus |
| 4 | **Reporting in** | The base's entry corridor / main lobby | Kurenai meets you; you hand over your **transfer papers** (an on-screen document: graduated, posted for passing out, your callsign pending). She stops passing pilots and tells them to show you round and get you into your room. | Lobby, entry corridor, VN chat, an in-world document |
| 5 | **The tour** | Lobby, hangar, washroom, your quarters | The guides walk you round (follow them; each stop has a line or two); your room: you can put your things down, open the wardrobe | The 3D rooms, bedroom, chibi follow |
| 6 | **First class** | The classroom | You sit with the full wing (8 pilots). 1st Lt. Yashiro asks **review questions** (multiple choice, as if from training). Wrong answers get a dressing-down ("Study, or you won't pass out"). A tally gives a mark in your record and a few class reactions. | Classroom, seats, VN chat choices, question bank |
| 7 | **Evening** | Lobby / mess | A little free socialising (talk to the wing; the normal lounge chat); a prompt leads you to your room to sleep | Lobby, existing chat, bedroom bed (lie down, fade) |
| 8 | **Briefing** | Briefing room, next morning | **Kagari** briefs the final training exercise: a 4 v 4 paint-round bout, your flight against the other | Briefing room, briefing system (radio lines + map) |
| 9 | **The paintball bout** | A training ground (open question) | Board your TSF (existing embark), then 4 v 4 team fight with paint rounds: hits mark armour, a "kill" sends the pilot out; banter; win or lose, everyone laughs | Mission system, wingmen AI, a paint-round weapon mode, a new map |
| 10 | **The alert** | Flying back to base | Close to base: sirens, a base-wide alert; Kurenai patches everyone in: Hotaru Flight was lost; live rounds; other TSF units scramble too | Story beats (radio), ambient flights |
| 11 | **First blood** | Near the base | Follow Kurenai: intercept a few BETA packs breaking through (small, survivable but not easy); RTB. The chapter ends; Story Mission 2 follows. | Existing mission and story systems |

---

## What needs building (beyond what exists)

- **Civilian home:** two rooms on the room kit: a teen's bedroom with a mirror, and a kitchen-living room; a new GPT/Meshy prop set in a warm 1990s Japanese domestic style (not the base's military style).
- **Mirror:** in-world access to the existing appearance editor, plus outfits.
- **Family:** three characters (portraits, a chibi look each, voices), about 30 lines.
- **Bus:** a Meshy bus prop and a short JSON cutscene with window-view art.
- **Transfer papers:** an in-world document screen.
- **Follow-the-guide:** a scripted walk with stops (the chibi already walks routes).
- **Class quiz:** a question bank (data), a choice UI, reactions, the record mark.
- **Day/night transitions:** sleep fades, then morning in the rooms (the time-of-day presets exist).
- **Paintball:** a paint-round weapon mode (hits splat, non-lethal "out" state), a 4 v 4 team mode with the AI on both sides, a training-ground map, and a result screen.
- **Alert and intercept:** story beats and voice lines for the RTB alert and Kurenai's intercept.
- **A scene chain:** chapter flow and saves linking it all.

## Decisions (the Developer, 2026-10-24)

1. **Cast:** Kagari, Tsukikage and Hayabusa start as **cadets passing out with the player** ("so we grow together"): a retcon
   of their serving-pilot personas for this chapter (they become Kurenai's wing at its end). Four new cadets join to make
   two flights of four (the wing's flight 2): see docs/story/intro_cast.md.
2. **The class:** taught by **1st Lt. Tokiko Yashiro** (1st Lt., not captain), the base's warm training officer. Tachibana dies with Hotaru Flight in the prologue; the RTB alert is that news.
3. **Paintball ground:** my call (a mock urban training town: concrete shells on a grid, a classic TSF training range).
4. **Quiz:** just for fun: wrong answers bring a dressing-down, never a game over.
5. **The family and the callsign:** the family shares the **surname the player chooses** in the creator; their given names are mine (Yoshiko, Masao, Mei or Kenji). The player also picks their callsign.
6. **Voices:** **fully voiced** (ElevenLabs, as the other story lines; the family's lines avoid the player's chosen names).

## Build status

- **2026-10-25:**
  - The cast portraits are done: assets/portraits/shirasagi, kogarashi, ibuki, shigure, mum, dad, mei, kenji.
  - The home's script has had the human-speech pass (docs/story/intro_script_home.md).
  - **Scene 1 room:** the family home's bedroom in 3D (IntroHomeBedroom.bat), with a mirror that opens a small appearance editor (body, hair, colours, skin, clothes).
  - **Scene 2:** the kitchen-living room with the family placed, playing the breakfast talk (IntroBreakfast.bat; StoryDialogue + data/intro/home_breakfast.json, with choices). The demo is docs/media/home_living/breakfast_demo.mp4.
  - The family wears new civilian outfits (ChibiOutfits civvies_*).
- **2026-10-25 (later): the whole chapter is built and plays end to end.**
  - **The runner:** scripts/intro.gd (intro.tscn; Intro.bat from the start, IntroContinue.bat from the saved chapter). Chapters wake, breakfast, bus, arrival, tour, class, evening, briefing, exercise, end; each saved at its start (user://intro.json). Rooms are room3d in its new STAGE mode (the cast placed and walked, objectives, uses, the lounge's room files for the corridors and bedroom).
  - **Game flow:** a new game's enlist (after FIREFLIES) goes to the intro; the exercise's return comes back for the end card, then the lobby. A half-done intro resumes from the lobby.
  - **Scripts:** every scene in data/intro/*.json, English + Japanese (scripts in tools: the talks are generated from one source; the bus art in assets/intro/). Yashiro's quiz: data/intro/class_quiz.json, six questions, three endings by the score.
  - **The exercise:** data/missions/intro_exercise.json (off the board). Hangar boarding, a 4 v 4 paint bout in Minamida (the paint block's new "bout": four hits and out, the AI flights hunt each other, the result by who's left), then the alert (siren, Hotaru Flight's news, live magazines: R), Kurenai takes the lead, two small packs (east, then west), home. Radio script: data/radio_lines_intro.json (st_px_*).
  - **Voices:** the scenes by tools/voice/intro_vo.mjs (audio/intro/*.ogg); the radio by lines.mjs --prefix st_px_. New voices: Shirasagi = Yashiro (Saori), Kogarashi = Hana (Irohauta), Ibuki = Morishita (Fumi), Shigure = Hana (Sumire); Mum = Yashiro (Popo), Dad = Kuze (Henry), the sibling = Kenta (Toru), the radio = Anchor (Chihiro).
  - **Open:** the bout's AI is simple (posts and bursts, no cover logic); the player's own machine shows no paint splats (the hits count and a toast says so); the family photo keepsake isn't an item yet.
