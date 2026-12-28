# 1st Lt. Tokiko Yashiro (屋代 時子): the base's lecturer

Created 2026-10-24 at the Developer's request ("a new officer of appropriate rank to give lectures in classrooms, female"). The Developer then asked for three revisions:

- warm and teacher-like, with a kind voice;
- her wound is psychological, not physical, and kept vague;
- no glasses, and long blonde hair.

**Where she lives in the project:**

- **Chat id:** `yashiro` in `data/characters.json`, with sheet, persona, knows_flown, greet and canned lines.
- **Portrait:** `assets/portraits/yashiro.png` and `assets/portraits/yashiro_talk.png`.
  - Both are 256 px. The talk frame is the same image with only the mouth pasted in, so it doesn't flicker.
  - `char_chat.gd` finds the `_talk` frame by name, so nothing needs registering.
  - Sources: `docs/gpt/images/portrait-yashiro-blonde-20261024220547.png` and `portrait-yashiro-blonde-talk-20261024220755.png`, cropped to (100, 0, 900, 800) and scaled to 256 px.
  - The earlier short-haired, bespectacled drafts (`portrait-yashiro-2026102421*`) are superseded and unused.
- **Voice sheet:** `YA` in `data/voice_sheets.json`, voice **Yashiro (Kinako)**, exclusive.

## Rank, role and bio

**First Lieutenant (中尉; the Developer 2026-10-24: "bump her down to a 1st Lt though, not captain"), the training and intelligence officer at Kitayama Forward Base.** She is outside the flight chain of command: Captain Kurenai commands the wing and flies with it, and Colonel Kuze at regional HQ is the senior officer. Yashiro runs the classrooms and collates the intelligence the pilots fly on: sightings, seismic reports and BETA routes. She also wrote many of the training notes in the ARCHIVE.

She is 34. She flew the Type-77 Gekishin with the Imperial Army's expeditionary force on the Korean peninsula. In 1996 her company of twelve was lost, and she was the only one who came home. She came back without a wound worth mentioning. She was taken off flying status afterwards and hasn't flown since.

**Keep the reason vague.** There is something about that day she doesn't talk about. She never describes it in detail, and no diagnosis or symptoms are ever named. If a pilot presses, she turns it aside gently.

She taught at the army's TSF school. After the landings in Kyushu she asked to be posted forward, to teach the pilots who are actually going out.

**Personality:** warm, kind and patient, a real teacher who cares openly about every student coming home.
- She remembers names and notices who is struggling.
- She explains things one step at a time, with gentle humour ("Boring is wonderful. Boring pilots come home.").
- She praises real progress.
- She never pretends the war is easy; her warmth is how she carries what she knows.
- On losses she is quietly sincere, never saccharine.
- She speaks in full, natural sentences.

**Habits:**
- A kettle and a tin of genmaicha in her office, and her door open after every lecture.
- A worn notebook with the name of every pilot she has taught.
- She taps the blackboard with the chalk to wake the back row.
- She gently pities anyone who drinks the PEEPMASTER's COFEFE.

**People:**
- She and Kurenai are the same rank and friends. Kurenai sends pilots to her classroom, Yashiro sends them back to the simulator, and Yashiro teases her about never sleeping.
- She lectured Hotaru Flight's rookies and liked every one of them. After FIREFLIES (`knows_flown`) she grieves them quietly and rewrites her laser lecture.
- She speaks of Colonel Kuze correctly and never criticises him in front of a pilot.

## Look

- A Japanese woman of 34 with a soft, feminine, gently rounded face. Warm amber-brown eyes, long lashes and a kind, small smile.
- **Long blonde hair**, honey-gold (anime-style light or dyed blonde), well past the shoulders. It is loose, with soft side bangs and a few strands over the front of the shoulders.
- **No glasses. No scars or visible injury.**
- Uniform: a **dark olive-drab Imperial Army officer's service tunic** with a high stand collar and fine gold piping, brass buttons, **gold first lieutenant's shoulder boards** and a small silver TSF pilot's wing on the left breast.
- No headset, headband or headgear.
- Full figure, not in the portrait: dark olive trousers or skirt and brown officer's shoes. She walks normally, upright and unhurried.

## Voice

- **Voice: `Yashiro (Kinako)`**, added to the account from the ElevenLabs shared library ("Kinako - Warm Japanese Narrator", voice id `t3iNwCjYhE9IEQPVBlys`).
- Settings: eleven_v3, stability 0.5, similarity 0.7. The stability is mirrored in `radio_lines.json` callsigns.voice_settings.
- **Casting:** a blind Gemini audition of four warm Japanese female voices (Kei, Kinako, Popo, Saori). Each read the same lecture opening and "company of twelve" line.
  - Kinako won: mature, warm and credible as a 30s officer-teacher, with restrained grief on line 4.
  - Popo read too young, Kei too flat, and Saori misread a word.
  - The losing three are still on the account as `Yashiro (Kei)`, `Yashiro (Popo)` and `Yashiro (Saori)`. Nothing uses them.
- **Samples:** `audio/lecture/yashiro/`. All five pieces are from ONE continuous take (take 11, re-recorded after the injury change). They were split at the quietest point between pieces, and `lips.json` holds the mouth openness per 1/15 s for lip-flap.
  - `yashiro_l1_laser.ogg` (33.6 s): opening. The Laser-class never misses, so learn never to be seen.
  - `yashiro_l2_noe.ogg` (31.6 s): flying low, "boring pilots come home".
  - `yashiro_l3_tank.ogg` (24.2 s): shoot a Tank-class off your wingmate's machine; a machine's arm can be replaced.
  - `yashiro_l4_company.ogg` (37.3 s): her company of twelve, "I still can't really talk about that day", and "I want to see every one of your faces again next week".
  - `yashiro_l5_close.ogg` (18.7 s): closing. Her door is open, there's tea, and there are no stupid questions.
- **Script:** `docs/characters/yashiro_lecture_samples.json`. It is read in Japanese; the English is the subtitle. Claude drafted it and GPT did the human-speech pass. 避ける is written as よける so the TTS doesn't misread it.
- **To re-record:**
  1. `node tools/voice/news_take.mjs docs/characters/yashiro_lecture_samples.json <seed> sound-inbox/lecture/yashiro`
  2. `python tools/voice/news_split.py sound-inbox/lecture/yashiro/take<seed> --out audio/lecture/yashiro --clean`
- **QC of take 11:** I checked it three ways.
  - ElevenLabs STT (`onetake_stt.mjs`) matched the script apart from kanji homophones.
  - No STT word straddles a cut.
  - Gemini transcribed it verbatim with no slips, and judged the delivery warm and engaged, not sleepy.
  - Earlier takes failed: one had a stumble on 実行しなければ, one had 後ろも列, and one had the previous clip bleeding in at a cut.
- **Not done:** no voiceprint yet (`voiceprint.py build YA` needs these clips added to its inventory). The sheet has no radio `speakers`, since she isn't on the radio.

## Chibi spec (data only; the lobby session owns the chibi code)

Chibi looks are set in code (`scripts/pilot_gen.gd` / `lounge_cast.gd`), not in data, so this spec stays here. In the `look` format that `Chibi` reads:

```json
{"head": "human", "body": "female", "hair_style": 1, "hair": "#d8b45a", "skin": 1, "eyes": "#a0703a", "suit": "#4b4a32", "officer": true}
```

- `hair_style` 1 is "Long". `hair` is honey blonde. `skin` 1 is `#f2c49e`. `eyes` is warm amber-brown. `suit` is the olive-drab tunic.
- Gold shoulder boards would need a new chibi option; everything else maps to existing options.
- No glasses, no scars, no cane.
- No headgear, ever. It's in the style rules too: no headgear on chibi or 3D pilots.

## Lecture topics (openings for the classroom)

Each opening is what she says as the lecture starts. They are in English; record them in Japanese the same way as the samples.

1. **The Laser-class: never be seen.** "Good morning, everyone. Please take your seats. Today it's the Laser-class, and I'll tell you the hard part first: in twenty-five years of this war, no one has ever seen one miss. So we won't spend today learning to dodge. We're going to learn how never to be seen at all, and that, I promise you, is something every one of you can learn."
2. **The laser ceiling and how it falls.** "Here's a picture I want you to keep in your heads. Every Laser-class out there draws an invisible line across the sky, and the closer you get to it, the lower that line comes down. Up near the edge of its sight you have room to breathe. Close in, the ceiling is practically the treetops. So when your altitude warning starts to sound angry, it isn't being dramatic. It's the most honest thing in your cockpit."
3. **Nap-Of-the-Earth: making it a habit.** "When you're frightened, your hands will try to climb. Every pilot I've ever taught has felt it, and so did I. It's a perfectly human instinct, and out there it gets people killed. So this week we're going to fly low until it's boring, and then we're going to keep going until your hands forget they ever wanted anything else."
4. **Tank-class and your wingmate.** "Let's talk about the Tank-class, because it's the one that will test your nerve the most. It's small, it's fast, and it climbs. If one gets onto your wingmate's machine, you shoot it off. I know you're afraid of hitting them. A machine's arm can be replaced in the hangar by tomorrow morning. Your friend can't."
5. **Destroyer-class: the charge and its back.** "The Destroyer-class has armour on its front that our 36 mm simply doesn't care about, so please don't try to argue with it. What it can't do is turn quickly once it's charging. Jump the charge, let it run past underneath you, and put your rounds into its back, where it's soft. It's a little like bullfighting, except the bull weighs as much as a house and nobody's clapping."
6. **Propellant: the budget nobody likes.** "Can I see a show of hands? Who here has come back from the simulator with an empty tank? Don't be shy, I've seen the logs. Propellant is the one thing you can't borrow from anybody once you're out there. There's no resupply in the middle of a fight, so today we're going to do some very boring arithmetic that I promise will save your life."
7. **Reading the ground: seismic warnings.** "The BETA dig. They always have. So when the seismic sensors start talking, please listen to them as if they were a person shouting at you from the next room. Today I'll show you what the readings look like before something comes up out of the ground, and how many seconds that gives you. It's never as many as you'd like, so let's make sure you use every one."
8. **After-action: what the last sortie taught us.** "Before we start, I want to thank the wing for coming back, all of you, and for the flight recorders, which I've been reading half the night. Nothing I'm going to show you today is about blame. It's about the moments where things nearly went wrong, because those are the moments where the next sortie will go wrong if we don't learn from them."
9. **Why they come the way they do.** "People ask me why the BETA go where they go. The honest answer is that we don't fully know, and anyone who tells you they do is selling something. But we do know they usually follow the land, the valleys and the easy ground, and that tells us a lot about where to stand and where not to. Today's map is our valley. Let's walk it together."
10. **Fear, and flying with it.** "This one isn't in the manual, and the Captain may tease me for teaching it. Every one of you is going to be frightened out there. I was, every single time. Being afraid doesn't mean you're a bad pilot. It means you understand the situation. What we're going to practise today is what to do with your hands and your breath while you're afraid, so the fear doesn't get to fly the machine for you."

## For the lobby session

How to place her in the 3D classroom (`Classroom.bat`, the room kit). These are suggestions only. Nothing in this commit touches lobby, lounge, room or chibi code.

- **At the front.** She stands at the blackboard, facing the desks, with chalk in hand. Give her a spot by the lectern or board, the way Kurenai has `kurenai_spot` in the briefing room. A chair at the teacher's desk works for idle beats, and her kettle could be a prop on the desk.
- **The lecture cycle.** A loop of short beats:
  1. She speaks a line, with the portrait or chibi mouth driven by `audio/lecture/yashiro/lips.json`, which has the same shape as the news anchor's (`{id: {secs, lips: [0..9 per 1/15 s]}}`).
  2. She turns to the board and writes or points, or taps the board with the chalk.
  3. She walks a few unhurried steps along the front, then turns back to the class.

  Rotate topics from the list above. Only l1-l5 are voiced so far; the other openings need recording, or can play as subtitles only. Play the English as subtitles. Every new action should get a gesture: chalk tap, pointing at the map, a glance along the rows.
- **Talk with E.** Open `CharChat` with id `yashiro`; its `greet` lines fit a pilot coming up after class. If E is pressed mid-lecture, she should finish her sentence first. That's the project's rule that people react after they finish speaking: wait for the current clip to end, then open the chat. Her persona assumes the player is one of her students, in Kurenai's wing.
- **When she's there.** Daytime in the classroom; evenings in her own office. The C.O.'s office belongs to someone else, so give her a room or a desk in the classroom. She doesn't fly, so she's never in a cockpit seat or on the sortie board. Don't stage her near the hangar's machines either: that belongs to the part of her story she doesn't talk about, and should stay unexplained.
- **Cosmetics rule.** She's a named NPC, so wardrobe items never apply to her.
