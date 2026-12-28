# The intro, PASSING OUT: what to review (2026-10-25)

You asked for the whole intro built without pauses, for a review afterwards. Everything below plays end to end.

## How to play it

- **Intro.bat**: the whole chapter from the start: home, breakfast, the bus, the base, the tour, the class, the evening, the briefing, then the exercise mission.
- **IntroContinue.bat**: carries on from the last chapter reached (progress saves at the start of every chapter).
- **In a real new game**: after FIREFLIES and the creator, the enlist goes straight into the intro. When the exercise is over, the end card plays, then the lobby. A half-finished intro resumes when the lobby opens.
- **Controls in the rooms:** WASD to walk, Shift to run, E to use things (the line at the top says what), F to sit, Space or a click to move the talk on. Esc pauses (carry on, or quit to the menu).
- **The review sheet:** docs/media/intro/contact_sheet.jpg has one screenshot from every chapter.

## The chapters

1. **The last morning:** you wake in your bedroom at home. The radio plays the Kyushu news. Look at the photo, the model kit and the radio. Get dressed at the mirror, then go downstairs.
2. **Breakfast:** you sit at the table and the family talk plays, with its choices. Then you leave by the front door, where Dad and Mum say goodbye.
3. **The bus north:** four painted frames (the stop, the refugee road, the TSF convoy, the gate), with the driver's talk and one choice.
4. **Reporting in:** Kurenai is waiting in the entry corridor. You hand over the transfer papers, a document showing your name and callsign. She stops Kagari, Tsukikage and Hayabusa (cadets here) and tells them to show you round.
5. **The tour:**
   - the lobby: the mess, the Peepmaster, the board, and Hotaru Flight out on their first patrol;
   - the hangar: your trainer, and whether it pulls to the left;
   - the quarters;
   - your room (04): you unpack, then Tsukikage fetches you for class.
6. **First class:** Yashiro introduces flight 2 (Shirasagi, Kogarashi, Ibuki, Shigure), then asks six review questions with multiple-choice answers. A wrong answer gets a dressing-down, and a class member chips in now and then. There are three endings by score; the worst one has Shigure lend you her colour-coded notes.
7. **The evening:** the lobby after dinner. You can talk to any of five groups, or skip them. Then the quarters, your room and bed.
8. **The last exercise:** in the briefing room, Kagari briefs the bout while Kurenai watches.
9. **The exercise mission:**
   - you board in the hangar, walk out and fly to Minamida;
   - a 4 v 4 paint bout: four hits and a machine is out;
   - Yashiro calls the result;
   - on the way home: the siren, Kurenai's news about Hotaru Flight, live magazines (press R), and Kurenai takes the lead;
   - two packs, east then west (with a few Destroyer-class);
   - you sound off, land, and Kurenai says "welcome to the wing".
   - **Reworked 2026-10-25 (your go-ahead on all suggestions):**
     - the siren cuts Hayabusa off mid-word, then two seconds of silence before CP;
     - Kurenai's voice breaks on "gone", and she snaps "Not now, Hayabusa";
     - live rounds are cockpit steps: 1 arms the hand guns, R swaps the marker magazine for a live one. There is one live magazine a gun (2,000 rounds; two of 1,000 before 0.7.6), and that's all;
     - pack A's Destroyer-class charge through the wing is Yashiro's lesson, with Shigure calling the matador line;
     - pack B isn't at the stream: it ambushes from the trees behind flight 2. Shigure freezes and Kurenai sends you to her;
     - Kogarashi or Shirasagi call back to the bout's result;
     - the cadets carry rifles only (bare pylons). Kurenai has an 87-P on the left pylon and her Type-79 on the right;
     - in the bout, houses block paint shots, your own machine gets splats, and a card lists who painted whom.
10. **The end card:** commissioned, or KIA if you died in the intercept. The intercept is a real sortie on the pilot's record.

## Where things live

- **The scripts:** tools/intro/*.py. They generate data/intro/*.json (every line in English and Japanese) and data/missions/intro_exercise.json. Edit those scripts, not the JSON.
- **The runner:** scripts/intro.gd. The rooms come from room3d.gd's new STAGE mode.
- **The bout:** scripts/prologue.gd (the paint section's new bout mode).
- **The voices:** audio/intro (the scenes) and audio/radio/st_px_* (the exercise). Every take was checked by speech-to-text: tools/voice/intro_qc.mjs, with its results in docs/story/intro_voice_qc*.json.
- **New voices:**

  | Character | Voice |
  |---|---|
  | Shirasagi | Yashiro (Saori) |
  | Kogarashi | Hana (Irohauta) |
  | Ibuki | Morishita (Fumi) |
  | Shigure | Hana (Sumire) |
  | Mum | Yashiro (Popo) |
  | Dad | Kuze (Henry) |
  | Mei / Kenji (one shared voice) | Kenta (Toru) |
  | The radio | Anchor (Chihiro) |

## Known gaps and calls I made

- **The bout's AI is simple.** Each machine picks a spot near the nearest enemy every few seconds and fires bursts. It has no real cover logic. In the tests a bout lasted about a minute and either flight could win. With you playing carefully it should run longer.
- **The packs die fast.** Nine TSFs clear 170 and 210 BETA in well under a minute each. That's the game's current balance. Please playtest: if it's too easy, the next step is more Destroyer-class or a third pack, never fewer of them.
- **The family photo** is in the script but isn't a cockpit item yet.
- **The bus art's child** is a boy seen from behind, even if you picked Mei.
- **The Play copy is not updated.** Per the screenshots-first rule, it waits for your look.
