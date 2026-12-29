# Generated pilots (built 2026-10-08)

The Developer's idea: the game makes new wingmates to replace the dead. Each one gets a face, a chibi, a voice and a callsign. Their callsign is their name in banter ("Pepe, drinks are on you when we get back!"). In formal radio calls they still use their wing slot ("Watch your fire, Taka-2!").

## Who flies where
- **Story and single-player** (story_01, story_02, tutorial_02, the training sim): the fixed casts, Hotaru Flight, Zero wing and the rest. A story always has its canon cast, whatever happened in sorties.
- **Sorties** (LASERJAGD, the operations, the co-op lobby, any mission without a `story` block): the AI slots (1-3) are flown by the base's **roster**: the generated pilots, and a Zero wing pilot in her own slot only once the host has recruited her (THE CAPTAIN'S WINGMATES, below and docs/two_flight_wing.md).
  - A mission can opt out with `"generated_wing": false`.
  - KIA is permanent: a dead pilot goes onto the Hall of Heroes, and the roster takes on a new recruit, who is announced in the lounge ("PERSONNEL") and welcomed at the next sortie briefing.
  - Every death also goes on the base's **death record** (`scripts/fallen.gd`, 2026-10-11): who died, the mission, the cause and the squad that flew it. The cast remember it (a memory note: "died beside you" if they were there, "you heard" if not), and every character's chat prompt has a short THE FALLEN block (the latest dead, the ones they flew with, the struck from the roll, Hotaru Flight once FIREFLIES is flown).

## Three at a time (2026-10-10; the Developer: "keep the chibi lobby clear")
- **The rules are data:** `data/pilot_roster.json`.
  - `size` (3): living generated pilots on the roster. Zero wing and the story cast aren't counted.
  - `female_share` (0.75): the chance a new recruit is a woman.
  - `per_fallen_zero` (0): extra pilots per fallen Zero pilot. At 0 a Zero death brings no recruit.
- **An older, larger roster is trimmed on load** (`PilotGen._trim`, host / solo). Nobody dies.
  - The surplus are **transferred to other units**: off the roster, not on the Hall of Heroes, their callsigns retired (`roster.transferred`). The lounge says so in one PERSONNEL line.
  - Never transferred: a pilot the player has a romance or memory files with (CharMemory, any pilot on this machine), or one out on a client's sortie. These stay even past the size.
  - Then the most sorties, then kills, then the longest serving.
- **The hub shows only the living generated pilots** (3), plus Zero wing and the story cast.
- **Recruits after a KIA are newcomers** (`"new": true` on the member, synced with the server record):
  - They are not in the hub. They sit in the briefing room ("NEW: name"), waiting.
  - The next **sortie** briefing opens with Kurenai's welcome before its own lines (`PilotGen.welcome_steps`, a pre-step: `BriefingScreen.open(..., pre)`, and the slide briefing plays the same).
    - Her voice can't say generated names, so the takes are generic: `welcome_1a` / `welcome_1b` (one pilot), `welcome_2a` / `welcome_2b` (several), picked from the recruits' numbers so every machine plays the same one.
    - The names are in her subtitle (`ja_tpl` / `en_tpl`, rank in kanji for the Japanese) and on a card on the projector (portrait, callsign, rank, name).
    - That one line only, then the briefing proceeds: no reply from the newcomers, no other lines (the Developer, 2026-10-10).
  - A story's briefing (its own briefer) doesn't welcome them: they wait for the next sortie's.
  - When the briefing ends (or is skipped), the host clears the flag and syncs the record. A client's own sortie launching does the same on the host (`host_note_away`).
  - From then on they're in the hub like everyone else.
- **Recording:** `STABILITY=0.5 node tools/voice/briefing.mjs welcome_1a welcome_1b welcome_2a welcome_2b` (Matilda, Kurenai's voice): one sentence each ("まずは——新しい仲間を紹介するわ。" / "First — welcome to our new pilot: <names>."). Gemini QC: 4/4 KEEP. Tachibana briefs only story missions, so she has no welcome.
- **Gender:** `generate` draws the gender first, from the seeded generator, then a voice of it. 400 test recruits came out 76% women.
  - The pools: the ACTIVE casting, 12 female and 12 male native Japanese voices (the 2026-10 audition, docs/voice_audition_2026-10.md; `voices[].active`); 23 female and 23 male faces. The 30 retired voices keep their banks, and a living pilot who has one keeps it.
  - A recruit avoids voices and faces a living pilot already has, so with 3 on the roster, voices don't repeat.

## The WING: the player picks who flies (2026-10-10)
- **The board.** When the board shows a sortie (a mission that `for_mission`), its WING section lists the three AI slots and who flies each. Click a slot (or Tab + Enter) to open its pick list: portrait, callsign, name, sorties, kills, and a heart if the player is dating her. Pick another pilot or LEAVE EMPTY.
- **The default** is today's flight. Each slot gets its living Zero pilot, then the most experienced available generated pilot (`PilotGen.experienced()`: sorties, then kills, then roster order). Doing nothing flies as before. Slot 01 is the exception: it goes to the most senior pilot (see "The flight lead", 2026-10-22).
- **Slots and voices.** Zero wing fly **only their own slot numbers** (Kagari 01, Tsukikage 02, Hayabusa 03). Their recorded radio lines are that slot's (data/radio_lines.json speakers "01"-"03"), so she can't fly another slot without someone else's voice. Generated pilots fill any slot, because PilotRadio speaks for them in their own bank whatever the slot. In another slot's pick list, a Zero pilot is greyed out as `FLIES 0n ONLY`.
- **Empty slots.** A slot picked empty has no wingman at all: `Game.ai_wing` is the slots with a pilot, so no AI flies it with the canon voice.
- **No fly alone.** With no other human in the lobby, the last wingman can't be taken off (`set_pick` refuses). Priming an empty WING is refused. The leader's launch with no other human aboard and no AI is refused (`_wing_can_launch`). With other humans in the lobby, the AI slots may all be empty.
- **Unavailable.** A pilot out on someone else's sortie is listed but greyed (`OUT WITH <names>`) and is gone from the hub. This comes from the sortie announcement's `wing` in `Net.sorties`, and Zero wing are out with a Zero story too.
  - The refusal hook: `PilotGen.refusal` (unset). Set it to `func(member, slot) -> String` and the board greys pilots out with that reason, and `assign` skips them. The Developer: "for now, no refuse".
- **Leaving the lounge.** Once the sortie is primed, the picked pilots sit in the briefing room as its AI wingmates and leave the hub. An empty slot seats nobody. A change while primed re-seats them.
- **Romance.** No extra mechanic. Her answer needs a sortie flown together (`Romance.after_sortie` reads who flew, `PilotGen.flying`), so the player has to pick her.
- **Who picks.** Before priming, whoever is at the board (whoever primes it leads it). After priming, the leader, until the launch countdown. Everyone else sees the WING read-only.
- **The slots shown are 01-03.** Flying without the host you're 04 and the AI fly 01-03. A human in the lobby who boards takes their own slot first ("[NAME's slot if they board]"), and that slot's pick stays home. A slot of a lobby pilot who doesn't board gets the default fill.
- **Multiplayer sync.** `PilotGen.picks` (slot -> roster id, "" = empty) ride the lounge's `prime` message and a `wing` message for every change. At launch the leader resolves them for the slots the AI really fly (`wing_wire`) and sends them in the **sortie announcement** (`"wing"`, NET_PROTOCOL 14). Every machine in the flight applies that, so they all fly exactly the same pilots. A client's own sortie reports the same ids to the host (`away_begin(wire)`).
- **The TSF each one flies** (0.7.11): a button at the end of the pilot's row, the host's, limited by class. It stays with the pilot: docs/pilot_ranks.md "The TSF a class may fly".
- **Afresh each time.** The picks reset when the lounge loads and when a sortie is stood down.

## The flight lead (2026-10-22; the Developer may change this rule)
The Developer: "it's more fun to just be a random soldier rather than the leader". Slot 01 (the flight lead, the SL) is always an AI pilot of credible seniority, never the player. This is in `scripts/pilot_gen.gd` ("THE FLIGHT LEAD"), tested by `tools/flight_lead_test.tscn` (the QA job `flight_lead`).
- **Who flies 01.** `assign()` resolves 01 first (`resolve_lead`): the most senior available roster pilot. Seniority is military rank (2ND LT. < 1ST LT. < CAPT.: `PilotRanks.rank_index`), then PILOT CLASS, then sorties, then kills. Kagari is a candidate for 01 like anyone else, so a more senior generated pilot can bench her.
- **The board.** A pilot junior to that one in rank or class is greyed for 01 (`JUNIOR: <CS> LEADS`). 01 can't be left empty (`THE FLIGHT NEEDS ITS LEAD`). The lead isn't free for 02 / 03 (`LEADS THE FLIGHT (01)`). Old picks that break the rule are ignored.
- **Credible** (`lead_ok`): at least the player's rank and at least their class (an ACE at most), and never a ROOKIE. The player is the host's pilot; in co-op, the highest class among the humans in the lobby counts too. Kagari is always credible while she lives.
- **The transfer-in veteran.** When the roster recruits and nobody living who can fly 01 is credible (the squad died, rookies left), the first recruit is a **transfer-in veteran** (`make_lead`): a rank above the player's (a captain at most), VETERAN or better (the player's class if higher, an ACE at most), 14-24 sorties (an ACE 26-40) with kills to match, and a `"transfer"` record. That record holds the unit they came from and a line about it, taken from data/pilot_roster.json `lead_transfer`: fictional units shattered when the BETA landed in Kyushu in 1998, their survivors reassigned. The other vacancies get the usual recruits. The briefing room labels them `NEW FLIGHT LEAD`, the welcome's subtitle and card name them the new flight lead, PERSONNEL says "Transferred in from the ...: your new flight lead.", and their chat persona knows why they're here. No transfer is forced while a credible pilot lives, or when there is no vacancy.
  - Sample (seed 4411, the player a 1ST LT. PILOT, everyone else dead): `VETERAN DOGGO CAPT.` Minami "Doggo" Okamoto, 17 sorties, 408 kills: "Came north with what was left of the Western Army 4th TSF Regiment after Kyushu fell apart. Reassigned here to lead a flight."
- **Promotions.** Generated pilots make 1ST LT. at 4 completed sorties (as before) and now CAPT. at 10, as the player's pilot does, so long service can lead. Failed sorties, and one they "died" in under THE CAUSALITY GLITCH, only add to the record's `flown` (the cooldowns' clock: `PilotRanks.count_sortie`, `flown`). Test: `tools/sortie_count_test.tscn`.
- **In the mission** (`StorySortie.sl()`): with 01 down, the acting lead is the most senior living AI pilot. A panicking one never leads. A human leads only when no AI pilot is left. THE CAPTAIN'S WING's Kurenai still leads while she's up. Story missions keep their own casts and leads (Kurenai's wing, FIREFLIES' Hotaru with Tachibana).
- **Co-op.** Humans fly their own slots (04, 03, 02; 01 only with four humans aboard). A more senior human is never put in 01: an AI veteran leads. The roster is the host's, synced in the server record. NET_PROTOCOL 67.
- **`player_leads`** (for later: the player acting as the wing leader). Default false. It is set in data/pilot_roster.json `player_leads`, overridden by a base's server record `player_leads`, or by `--player-leads` for tests. When true, the rule is skipped: the old default fill, no transfer-in leads, and the lowest living slot acts as the lead. Actually putting the player's machine in slot 01 is future work (`Net.PLAYER_SLOT` is 04).

## The two-flight wing and RECRUITMENT (2026-10-22: docs/two_flight_wing.md)
The base keeps up to 7 AI pilots (Zero wing counted): flight 1 (01 the lead, 02, 03 + the player) and flight 2 (four
AI, its own callsign, flying its own sorties by turn, off-screen). `size` (3) above is now command's FLOOR: below it,
command assigns replacements at once (the RECRUITMENT list's first candidate first); a vacancy with nobody credible to
lead brings the transfer-in lead at once; every other vacancy is the player's to fill on the MISSION BOARD's
RECRUITMENT tab. An older, larger roster trims to the wing's strength (7), not to 3.

## Zero wing on the roster (2026-10-09; the current rule, the Developer may change it)
- **Out of the sorties unless recruited.** 2026-11-23 the Developer: "never use single player characters like Kagari etc unless I specifically say so", "Yes, keep them out". 2026-12-21: players want them in the multiplayer sorties, so the host can RECRUIT each on the MISSION BOARD's RECRUITMENT tab (THE CAPTAIN'S WINGMATES: docs/two_flight_wing.md) and send her BACK TO THE BASE. `"flies": true` on her roster member (`PilotGen.zero_flies`); nobody is recruited by default. Not recruited, she's the base's: in no flight, in no sortie slot, not the 01 lead, and off the base's sortie side. Recruited, everything below applies as it did before 2026-11-23. `PilotGen.ZERO_RECRUIT` false puts the 2026-11-23 rule back whole.
- Kagari, Tsukikage and Hayabusa (Captain Kurenai's three; Kurenai herself is the C.O., never a sortie wingmate) are roster members with a `zero` id (`kagari`, `tsukikage`, `hayabusa`).
  - A roster from before this gets them added at the front, once (`zero_fallen` marks a roster that has them).
- In the lounge they sit together on the mess table's north side (LoungeRoster), and E opens their characters.json persona in the conversation window.
- In a sortie each flies **only her own slot**: Kagari 01, Tsukikage 02, Hayabusa 03. Those slots' recorded radio lines are hers, so she keeps her own voice; PilotRadio doesn't cover her.
  - If a human has her slot, she sits that sortie out in the lounge.
  - A slot whose Zero pilot is dead goes to the first generated pilot not flying.
  - While all three live, the generated pilots are the reserve.
- **KIA in a sortie is for good.** She is taken off the roster and out of the lounge, her entry goes on the Hall of Heroes (callsign ZERO-n), and a generated recruit takes her place.
  - Since the 3-pilot rule a Zero death brings no recruit (`per_fallen_zero` is 0). Her slot goes to the first generated pilot.
- **Story missions don't read this.** Story Mission 2 and its replays still fly all three, and the lounge still seats the canon three for it in the briefing room.
- The record is the base's: the host's in multiplayer, synced to clients with the server record.
- **Out with a story:** while a story mission with Zero wing in its cast is out, they aren't in the lounge.
  - Which missions count: `PilotGen.ZERO_STORIES` (story_02), or any mission JSON with `"zero_wing": true`.
  - The ticker and the mission board say "ZERO WING: ON SORTIE WITH <pilots>".
  - They're back at the table when the sortie comes home.

## A client's own sortie (the host not aboard)
Only the host writes the roster, so a client flying alone (Net.begin_local) reports back. This covers generated pilots and Zero wing alike.
1. **At launch:** the client's "sortie" announcement carries a sortie id and the roster ids it flies (`PilotGen.away_begin`). The host keeps them in its server record, `gen_away`.
2. **Back at base:** the client queues a report: per pilot its id, whether it's alive, its kills and the cause of death.
   - The queue is `gen_outbox` in the client's account save, so it survives a host that's gone and a restart.
   - The client sends it every time a server copy arrives from a host (`flush_reports`), until the host acks it.
3. **The host (`host_report`):**
   - It takes only pilots that sortie said it flew and that still live. It caps kills.
   - It records sorties, kills and KIA (the Hall of Heroes, the Zero record) and brings in the recruits.
   - It saves, acks, and sends everyone the record plus a "personnel" message. Every lounge shows the PERSONNEL notice and gets `Pilots.roster_report(dead, recruits)`.
4. **A report the host doesn't know** (another base, or one already taken) is acked as unknown and dropped.
   - The deaths are only ever written by the host. A client never applies them locally, so nothing needs reconciling.
- API (scripts/pilots.gd, for the chat and dating system and anything else):
  - `Pilots.ZERO_WING`: the three ids.
  - `Pilots.zero_alive(id) -> bool`: an unknown id, or no roster yet, counts as alive.
  - `Pilots.zero_fallen(id) -> Dictionary`: her hall entry (`name`, `callsign`, `cause`, `mission`, `date`, `kills`, `sorties`, `zero`), or `{}` if she's alive.
  - `signal Pilots.zero_kia(id, entry)`:
    - The host (or a solo player) emits it at the debrief that records the death.
    - A client emits it when the host's record arrives saying so. The first copy after joining emits nothing.
  - `PilotGen.chat_id(member)`: `kagari` / `gen:<id>`.
  - `PilotGen.flying(slot)`: who of the roster flies a slot this sortie.

## The roster (scripts/pilot_gen.gd)
- It lives in the base's server record, `Pilots.server["pilot_roster"]`, as `{seed, next, members, fallen}`.
  - Only the host (or a solo player) writes it.
  - Clients get it with the rest of the server record, so every machine flies with the same people under the same callsigns and voices.
- The roster keeps `data/pilot_roster.json` `size` living generated pilots (3). The first ones in roster order fill the free AI slots; the rest wait in the lounge.
- `generate(seed, k)` builds recruit number k. It is deterministic: the same save always recruits the same people.
  - The gender is drawn first (`female_share`), then the voice, from voices of that gender that have a bank. The voice sets which personalities fit.
  - Then a personality (hothead / steady / joker / nervous / grim), then a callsign that isn't in use and has never belonged to a fallen pilot.
  - Then a face and a look:
    - Callsigns with a meme head (CHAD, WOJAK, DOOMER; Dog and Frog are the players' only) get that head 60% of the time.
    - Otherwise the pilot gets a portrait of the voice's gender, preferring faces nobody living has: one of nd001-nd104 (0.7.12), finished pictures in the hardsuit and in casual clothes, each with a talking frame. The picture fixes the 3D pilot's hairstyle, hair colour, eyes and skin.
    - The suit colour comes from the pool's palette (a meme head's or a mod's tinted face's hair and eyes too).
    - A living pilot or candidate from before 0.7.12 (faces g00-g35, f0-f4, m0-m4: `PilotGen.OLD_FACES`) gets the closest new face once, on `ensure()`. Nothing else about them changes. The fallen and the players' own pilots keep theirs.
  - Then a full name, Given "Callsign" Family (for example Ludmila "Flare" Horvat).
    - The name comes from the face's origin. Most portraits are Japanese; a few are Korean, South or Southeast Asian, Eastern or Western European, African or Polynesian volunteers. Meme heads use weighted origins, mostly Japanese.
    - The given name matches the gender. The story cast's family names are excluded.
  - Finally a rank.
- The full name appears in the lounge labels, the conversation window, the debrief table, the KIA notice and the Hall of Heroes.
- On the radio, pilots are only ever called by callsign or slot. There are no family-name clips, so "Lieutenant Horvat" lines aren't possible yet.

## Data: data/pilot_pool.json
- `callsigns`: 275 original callsigns. Each has `en`, `ja` (how the voices say it), `style` (meme / food / mil / animal / jp / grim) and an optional `head`.
- `voices`: the pool (54 entries: 24 active, 30 retired with `"active": false`, banks and entries kept). Each has the account voice name (prefix-matched like docs/voices.md), gender, age, accent, the personalities it `fits`, and `kana` (spell Japanese names in hiragana for voices that read katakana in English).
- `personalities`: an LLM persona, lounge greetings and a bio for each.
- `lines`: the bark set every voice records (121 lines).
  - Category = the id before the dot. `pers` limits a variant to some personalities.
  - `to`: `name`, `player`, `leader`, `self` or `slot`. `self_id` adds "this is <my slot>".
  - `en_tpl` is for subtitles where the name isn't first ("Watch your fire, {to}!").
- `map`: the game's radio ids for a wing slot (`hit_0{n}`, `react_sd_0{n}`, `a3`...) → a category and its target. A slot line with no entry is silent for a generated pilot.
- `banter`: lull exchanges. The old pairs `{a, b}` (one generated pilot to the player) and the 2026-10 inventory `{id, a, b, c?, when?, a_pers?, b_pers?, subdued?}` (see "Banter" below).
- `portraits`: body, chibi hair style, matching skin tone and name origin for each face.
- `names`: given and family name pools per origin.
- `palette`: chibi and portrait colours.

## Audio: one bank per voice, loaded per roster member
- `audio/pilots/<voice>.wav` holds every clip of that voice end to end, at 8 kHz 8-bit PCM.
  - The radio chain has nothing much above 3 kHz, and its hiss sits far above 8-bit noise.
  - It is imported with `compress/mode=0`, so the game can slice it.
- `<voice>.json` is the index: clip → [first sample, samples].
- The clips:
  - `line_<id>`: barks, plus the name-free bodies of addressed lines.
  - `to_<zero|taka><1-4>_<calm|urgent|scream>`, `to_cp_*`, `to_all_*`, `from_<wing><n>_*`: the slot callsigns.
  - `name_<CALLSIGN>`: every callsign in the list, called out urgently in this voice.
  - `namec_<CALLSIGN>`: the same, calm, at a comma (banter: "Hotdog, you awake over there?"). `names_<CALLSIGN>`: screamed in anguish (a dead mate). `PilotRadio.name_form` picks the form by the line's intensity (calm / urgent / scream), falling back to `name_`.
  - `to_<flight><1-4>_<intensity>` and `from_<flight><1-3>_urgent` for every other FLIGHT CALLSIGN choice (radio_lines.json `callsigns.flights`, docs/radio_callsigns.md): only what the pool's calls use.
- `bank` carries over every clip already in a voice's bank that the local cache lacks (2026-10-10: a partial cache once shrank every bank to its 7 new clips; the banks were restored). `record` counts banked clips as had, so a fresh machine records only what's new.
- `audio/pilots/_glue.*` holds the squelch and open-channel glue, as in the existing callsign system.
- `PilotGen.begin_sortie` loads only the banks of the pilots flying (about 12-15 MB each since the calm / screamed name forms and the banter bodies), never the whole pool.
- Assembly (scripts/pilot_voice.gd) is byte slices plus a ~100-sample crossfade at each join, which takes well under a millisecond.

### The combinatorics
- A speaker addressing a mate = [the mate's name, in the **speaker's** voice] + [body].
  - That needs every callsign in every voice: 275 × voices short clips.
  - They are recorded six names to a carrier phrase ("ペペ！うしろだ！ドージ！きこえるか！..."), so each request yields six names.
  - A pilot's own name in their own voice comes out of the same set.
- Fallback: when the mate has no name clip in that voice (a human with a custom callsign, or a voice recorded without names), the line uses the mate's wing slot. A human with a LIST callsign is called by name like a recruit (docs/player_callsigns.md). Slot clips are only 4 slots × 2 wings × 3 intensities per voice.
- Formal calls are slot-only, like the rest of the game: "Taka-1, this is Taka-2. I'm hit!"
- The cuts use the same carrier technique as tools/voice/callsigns.mjs (tools/voice/carrier_lib.mjs). Each clip is cut at the real silences of a whole spoken phrase, so names keep their in-call prosody.

## Radio (scripts/pilot_radio.gd)
- `Radio.say` asks `PilotRadio.line_for(id, speaker)` whenever the speaker ("01"-"03") is a generated pilot this sortie.
  - The game's line becomes the generated pilot's own: the mapped category, a variant for their personality, in their voice, aimed by name or by slot.
  - The subtitle is built to match ("Flare, answer me... ANSWER ME!").
- Their own chatter, from a PilotRadio node made per sortie:
  - Banter by callsign in quiet moments (see "Banter" below).
  - A kill call now and then.
  - "Watch your fire, Taka-4!" when you aim through one of them with the trigger down (IFF hold).
  - A friend screams a dead mate's callsign: `names_X` + `n_grief` (a raw anguished scream, STABILITY 0: "HOTDOG! NOOOOOO—"), then their grief a few seconds later (`grief` / `wingdown`).
  - A mate hit (`hit_0n` on the air): another generated pilot, by name, half the time: "Hotdog, you're hit?! Can you still fly?!" (`n_react_hit`).
  - The player's chaff: "Chaff's up! Pushing through while it lasts!" (`chaff_ack`). The lead's weapons free / hold: a wingman acks (`ack_free` / `ack_hold`); a generated lead's hold is `weapons_hold`.
- The HUD shows their callsign in the roster, on the IFF tag ("TAKA-2 FLARE") and on the datalink. Their recoloured portrait talks in the radio box.

## Banter (2026-10-10)
The Developer: *"work up an inventory of banter-barks between them, so HOTDOG can radio bark banter with
POTATO during the quiet part of a mission"*, and *"they can also cover mission stuff"*.
- **The inventory:** 53 exchanges in `data/pilot_pool.json` `banter` (6 of them three lines): A says line `a`
  to B by callsign, B replies `b`, A closes `c`. The lines are `bt_<id>_<a|b|c>.a` in `lines`, gender-neutral
  Japanese, recorded by every active voice. Quiet-transit small talk, nerves, gallows humour, food, home,
  the base, the dead (brief, grim), teasing, personality pairs (`a_pers` / `b_pers`: the joker teasing the
  nervous one, the steady one talking the nervous one down...), and the mission.
- **Mission-aware (`when`)**, only what the flight knows at that moment (`Game.sortie_revealed`, the
  current beat): `sortie` (laserjagd), `stage` (the beat id's prefix: start, front, push, find, arty, kill,
  exit, extra, rtb), `fact` (text in a revealed fact: NO SAT FIX, SAT FIX: VAGUE / EXACT, NO ARTILLERY,
  FIRE MISSION, NO AL ROUNDS, LINE QUIET / ENGAGED, LONG TRANSIT, RIDGE POST, HELP THE LINE, HOLD THE LINE,
  DIVERTED, BOMBING RUN), `hunt_done` (the nest is down), `joker` (called), `lost` (a wingmate died this
  sortie), `kills_a` / `kills_b` (a kill streak). After a loss only `subdued` exchanges or the loss's own.
  The moment's own exchanges are weighted 4x.
- **When:** `PilotRadio.quiet_why` must be "": no crisis, not the player dead, not a story's scripted radio,
  nothing on the radio for 7 s and the net not busy, no kill in the flight for 20 s, no awake formation
  within 1.5 km of the player and no living BETA within 1.2 km. The first chance is 25-45 s in, then every
  55-110 s (a failed try retries in 15 s). No exchange twice in a sortie.
- **On the air:** ids `pg_bt_<id>_0<n>`, radio tier 0 (ambient: radio.gd `AMBIENT_PREFIXES`), so a story line
  or a call cuts it off. B's reply waits for A's line, then for a clear air (6 s at most); a crisis or the
  story's radio drops the rest of the exchange.
- Works wherever generated pilots fly (sorties, operations, co-op); a story mission has its canon cast.
- Tests: `--radiolog` prints `PILOTGEN <t> BANTER <id>: <A> (slot) -> <B> (slot), stage '...'`, and why a due
  exchange waited (`banter due, not quiet: ...`). `--banter-gap=a,b` (seconds) for a test run.

## Lounge (scripts/lounge_roster.gd)
- Roster pilots sit around the mess table under their full names and banter in chat bubbles.
- E talks to one (CharChat, `gen:<id>`): the LLM knows their name, callsign, personality, record and mates.
- When a sortie is primed, the pilots picked in the board's WING sit in the briefing room as its AI wingmates (see "The WING" above).

## Dating (2026-10-19)
The Developer: "extend dating to them (F, M, F, F)"; then "male female, and female female only for now".
- **Who:** any living generated pilot, as for Zero wing (scripts/romance.gd; the generated side is scripts/romance_gen.gd, lines in data/romance_gen.json). The pairing rule lives in one place, data/romance.json `pairings` ([player body, pilot body]: male-female, female-male, female-female). Anything else: no ask-out button, a typed ask-out is just talk, and the pilot answers as a friend and comrade.
- **The game decides, the words follow.** `RomanceGen.roll_ask`: fewer than 2 sorties flown together (both home): "not yet, fly with me more" (the coldest say no). Otherwise decline / not yet / "let me think about it" (the Zero wing mechanic: a sortie together, both home, then the answer) / rarely yes on the spot. The odds come from the pilot's temper and a seeded heart trait (guarded / warm / romantic / dutiful), their memory of you (sorties home together, Tank-class you shot off them, conversations, losses shared), how you suit what they value (the hothead: your kills; the steady one: coming home; the joker: talk; the nervous one: cover; the grim one: survival) and a seeded chemistry. The answer after the sortie (`roll_answer`) is yes or no too. Each attempt's roll is seeded: asking again in the same state changes nothing.
- **Cooldown:** a not yet waits 1 more sortie together, a no 2, a no after the sortie 3 (`COOLDOWN`); the chat says how many.
- **Lines:** with an AI key the chat model writes the pilot's words for the decided outcome (`direction`, `answer_direction`; a reply that contradicts it falls back), without one the canned beats per outcome and temper. The answer scene is written while they walk over.
- **Free text:** typing an ask-out ("will you go out with me", "be my gf", "date me?", 付き合ってください...) runs the button's flow for Zero wing and generated pilots alike (`detect_ask`; "go out on a sortie" isn't one; ambiguous ones are classified by a tiny call when a key is up).
- **The prompt:** every datable character's DATING block says where you stand (none, considering, answer due, dating, said no / not yet, busy with someone else, you with someone else, or comrades only) and that an ask-out is never settled in free conversation.
- **Records:** per pilot (`me["romance_tries"]`), like the romance itself: it dies with your pilot. A generated partner's death ends it (the wall remembers who loved them; their claim goes: `PilotGen.kia` -> `Romance.host_fallen`).
- **Co-op:** the claims are keyed `gen:<id>`; a no after the sortie releases the claim (`romance_state` "none"): NET_PROTOCOL 52.
- **Tests:** `--romance-test=gen:<dir> --chat-mock --chat-nokey --test-cast=MUFFIN:female,BISCUIT:male,MOCHI:female` ("ROMANCE GEN PASS"), `--romance-test=genask:<dir> --romance-answer=yes|no --test-rtb=25 --invuln --tough` (a real sortie together), and the chat hooks `--chat-test=gen-female|gen-male:<q> --chat-ask=consider|yes|decline|not_yet|busy_pending|busy_dating|cooldown --chat-stage=answer_due --chat-answer=yes|no`.

## Sorties flown, moods and earned traits (2026-10-20)
The Developer: pilots should remember who died and what happened, be bummed out for a while when someone they loved died, and maybe come out of it changed; dating the player for a while should show too.
- **SORTIES FLOWN** (scripts/sorties_flown.gd): the base's history, `user://sorties_flown.json` (the host's; tests: the test folder). One compact entry per sortie or story mission, appended once when it comes home (`SortiesFlown.record`, main.gd): number, date, mission, type, zone, tier, seed, flight, grade and outcome, a story's ending, who flew (roster chat id, callsign, name, human, alive, kills, ejected), who died and how, events (the roll's picks in words: the bombers late, a convoy caught, Laser-class killed, Tank-class shot off a hull, an evacuation short...), a one-line summary. The newest 100 kept (`--flown-keep=N`), oldest pruned first; every death also goes to `remembered` (compact, kept for good). A client's own sortie carries its entry in its roster report; the host appends it. Joiners get the record whole (`flown`), everyone each new entry (`flown_add`): NET_PROTOCOL 62.
- **Moods** (scripts/pilot_mood.gd, data/pilot_moods.json), on the roster member in the server record: a partner's death is GRIEVING (holds 3 sorties, then SUBDUED, then themselves), a squadmate / Zero wing sister / friend (3+ sorties together) LOW, the only one back HAUNTED, someone dying beside them or ejecting SHAKEN, a clean VICTORY UP, being dated HAPPY (while it lasts). The strongest one wins. It colours the chat prompt (YOUR STATE OF MIND), the canned lines and their faces, the greetings, the hub's banter (the grieving keep out of it) and a small mood word under the name; a grieving pilot is far less open to being asked out (`RomanceGen.profile`).
- **Earned traits:** when a grief / loss / survivor push has held its time, a seeded roll (roster seed, pilot, cause) may grant SOMBRE, WITHDRAWN, BITTER, NEVER AGAIN, SURVIVOR'S GUILT; 3 losses in 6 sorties may make them RECKLESS or NEVER AGAIN; dating the player 4 (and 8) sorties flown together may make them WARMER, HOPEFUL, PROTECTIVE or DEVOTED. At most 3, recorded with the cause ("SOMBRE: lost KESTREL, sortie 14": the pilot card). They feed the prompt and dating (openness, what they value).
- **Memory in chat:** WHAT YOU REMEMBER (`SortiesFlown.digest_for`): the dead they knew (partner, flew beside them, a sister, a friend) and their last three sorties, under 900 characters. LOUNGE TALK (data/characters.json): base life, rations, home, the war in 1998, TSFs, fear, superstition, gallows humour.
- **Keyless:** `PilotMood.canned_line`: the mood's lines, a death they knew by name, a trait's, a recent event, or their temper's lounge talk (data/pilot_moods.json "lines").
- **Test:** `--lounge-test-moods=<dir> --chat-nokey` (and `--chat-mock`): "MOODS TEST DONE 0 failed".

## Status (2026-10-08, complete)
- **2026-10-10, the active casting (24 voices, docs/voice_audition_2026-10.md):** every bark category for every personality, all 275 callsigns in three forms (urgent / calm / screamed), the slot and flight callsigns and the 112 banter bodies: 1,289-1,307 clips per bank, 14-20 MB. Coverage: `node tools/voice/pilotgen_coverage.mjs` (100 %).
- **All 44 voices are banked:** the full bark set, the slot callsigns (ZERO and TAKA), and all 275 callsign name clips in every voice. That is 19,025 clips, about 190 MB of banks.
- **Mei and Kuon** were re-rolled with `boost` tags in the pool (`[urgent] [fast] [intense]`): their reading time per character fell from about 1.5x Bella's to about 1.3x.
- **g33:** the shaved sides are neutral grey now. `process.py` has a `neutral_olive` option for faces whose shaved hair comes out green.

## Breach plea and bite scream (2026-10-08)
- **New categories:**
  - `breach_plea.a/b/c` is the open mic while a pilot is dragged out of the cockpit, 4-8 s. It is a `group`: each voice records just one of the three (the voice's `group_pick` can force it).
  - `bite_scream.f/m` is a wordless scream, picked by gender. It is cut to its peak with `tools/voice/trim_onset.py` (`trim_onset` 2.5 s, `trim_level` 0.7), so it is loud from the first sample. The game plays 1.7 s of it.
- **Recording settings:** v3, stability 0, style 1.0, speaker boost, with the delivery tags inside the spoken text. A voice's `line_settings` can override them for one category; the stubborn voices were tried at stability 0.3.
- **Map:** `breached_0{n}_drag` → `breach_plea` and `breached_0{n}_bite` → `bite_scream`. Each has an `alt`: if the voice has no take for the category, the line falls back to the older stand-ins (`breached` / `eaten`).
- **QC:** `node tools/voice/pilotgen_qc.mjs --cats breach_plea,bite_scream [--only voice:clip,...] [--room sound]` makes listening sheets, asks Gemini for PASS / REJECT per clip and prints a `--redo` list for `pilotgen.mjs record --redo ... --salt N`.
  - A room that has already rejected a take keeps rejecting its re-rolls (its history biases it), so later rounds were judged in the `sound` room.
- **Result:** 83 of 88 takes passed.
  - Kurea's and Goro's pleas and Bella's, Shohei's and George's bites never passed after 20 rounds. They have no take, so those pilots use the fallback.
  - Plea "b" (frantic, breathless) passed most often. "a" and "c" were rewritten in its shape after the first rounds read sing-song, slow or chuckling.

## Tools
- `node tools/voice/pilotgen.mjs plan` shows what's cached and banked per voice.
- `node tools/voice/pilotgen.mjs record [--voices a,b | --priority N] [--only lines,slots,names] [--conc 5]` records whatever is missing.
  - Clips are cached in `sound-inbox/pilotgen/<voice>/`, which is not in git.
  - The account allows 5 concurrent requests, shared with any other tool running.
- `node tools/voice/pilotgen.mjs bank [--voices a,b]` packs the cache into `audio/pilots/`. Then run `godot --headless --import --path .`.
- `node tools/voice/pilotgen.mjs audition <key>` records three test lines for a voice.
- Adding a callsign: append it to the END of `callsigns` (a `ja` the voices read), then for the 16 designed voices `record --only names,screamnames` (name_ = the urgent call, names_ = the scream; they have no namec_). That also re-records any scream left out on purpose (2026-12-10's 32 unclear ones, kept in sound-inbox/pilotgen/_unclear_screams): move those back out of the cache before banking. Check by ear (GPT listen; pad a short clip with 0.5 s of silence or it refuses), STT on the whole carrier (`_screams.jsonl`), loudness within ±2 dB of the voice's other name clips, then `bank --fresh name_X.,names_X.` (a comma list: only those are packed, every other banked clip stays as it is). Kurenai's welcome: `node tools/voice/ku_names.mjs --only <key>` and `python tools/voice/ku_names_pack.py --only <key>`. Then the Godot import. (2026-12-18: BOBO, RAT, NEMO, KACO, EXCALIBUR; tsf_m5's BOBO scream left out, its STT heard ババア every roll. 2026-12-29: XINBA, with a calm namec_ too. A short name cut from the carrier can blur, シンバ heard as シーマ: four voices' urgent takes are the name alone, `[shouting] シンバ！`, through voxPart.)
- Adding a voice: add it to the account (tools/voice/add_shared_voice.mjs), add it to `voices`, `record --voices <key>`, then `bank`.
- New faces (the old tinted kind; the finished nd ones came as pictures): `python tools/portraits/make_gen_jobs.py neutral gNN > jobs.json`, `node tools/art_request.mjs jobs.json`, then the same with `talk`, then `python tools/portraits/process.py gNN`, then add the face to `portraits`. Always reference the style sheet, never an earlier render.

## Tests
- `godot --path . --resolution 1280x720 res://tools/preview_pilotgen.tscn -- --pilotgen-test <dir> [seeds]`: rosters for several seeds, a determinism check, every category assembled for one roster, sample WAVs and a portrait sheet.
- `godot --path . res://main.tscn -- --shots=<dir> --auto=full --mission=hunt_laser --radiolog --pilot-seed=42 [--panic=2:sd@40 --pilotgen-debrief=75] --quit=90`: a sortie with generated wingmates.
  - `RADIO ... -> <line> (generated, <voice>)` lines show each stand-in.
  - The debrief option runs the back-to-base KIA and replacement and prints the roster and the hall.
- `godot --path . res://lounge.tscn -- --lounge-test-roster=<dir> --pilot-seed=42 --chat-nokey`: the roster in the hub, a chat, the briefing room primed, the board and the hall.
- With Zero wing alive and recruited, they fly their own slots in a solo sortie. Add `--no-zero` to the main.tscn test above to put generated pilots in every AI slot; `--zero-fly=tsukikage,kagari` recruits those as the base loads (any test run).
- `godot --path . --resolution 1280x720 -- --lounge-test-zero=<dir> --auto=cruise --panic=1:sd@20`: Zero wing in the hub, a chat with Kagari, LASERJAGD flown with the three, Kagari's forced self-destruct, then back in the lounge without her, with the recruit and the memorial. Prints `ZERO TEST PASS/FAIL` lines.
- `tools/sortie_test.sh -m lock`: the multiplayer story lock, and Zero wing off the lounge while the host is out on Story Mission 2 (`LOCK TEST PASS/FAIL` lines).
- `tools/sortie_test.sh -m alonekia`: the client's own sortie with Kagari's forced self-destruct, reported to the host. Look for the `PILOTGEN REPORT/KIA/RECRUIT` lines and `SORTIE TEST ... zero:` on both ends.
- `godot --headless --path . res://lounge.tscn -- --lounge-test-wing=<dir> --auto=cruise --pilot-seed=42 --test-rtb=20`: the WING. It checks the pre-fill, 03 left empty, a veteran swapped into 02, no fly alone (taking off the last wingman, launching and priming with none), a story's WING locked, the briefing room and hub, and the sortie flown with exactly the picks. Prints `WING TEST PASS/FAIL` lines. Windowed, it shoots the board (`lounge_wing_*.png`).
- `HEADLESS=1 tools/sortie_test.sh -m together`: the host's WING (01 empty, a generated pilot in 02) flown by both machines. Look for the `SORTIE TEST host2/client2 wing: PASS` lines.
- `godot --path . --resolution 1280x720 -- --lounge-test-roster3=<dir> --auto=cruise --panic=1:sd@20 --no-zero`: the 3-pilot roster. An 8-pilot roster trims to 3 (the memory pilot kept, nobody on the wall); slot 1's KIA brings a recruit who is not in the hub but seated in the briefing room; the briefing opens with the one welcome line, then the mission's own; then they're in the hub. Prints `ROSTER3 TEST PASS/FAIL` lines.
- The `--pilotgen-test` run prints `PILOTGEN gender: n/400 female`.
- Tests only touch the test saves (`--pilotgen`, `--shots` and `--lounge-test*` switch Pilots to user://test_*.json).

## Modular sorties (2026-10-09)
The modular LASERJAGD's SL and wing lines (st_sj_01_* / _02_ / _03_) map to bark categories in `map`
(launch -> intro_lead, the follow calls -> n_slow, contact -> contact ...). New categories every pool voice
records: `sl_gonow` (the laser window), `sl_search` (the sweep), `sl_hold` (hold the line), `sl_joker`,
`sl_bingo`, `sl_winchester`, `sl_recall` (the withdrawal), each with an `alt` fallback in `map`:
`node tools/voice/pilotgen.mjs record --only lines --conc 3 --cats sl_gonow,... && node tools/voice/pilotgen.mjs bank`
(--conc 3: the account allows 5 concurrent requests).

2026-10-10:
- `sl_lzg_3` / `sl_lzg_2` / `sl_lzg_1`: the SL's Laser-class GROUP count ("Group down! Two left!", "...last
  group!"), map `st_sj_0{n}_lzg_<k>` (any slot that can lead: 01, or the acting lead). No `alt`: a voice
  without the take stays silent. The old `st_sj_01_lz_*` -> `kill` mapping is gone (the per-kill count is
  out of play). Say "ゲキハ" in katakana: v3 reads げきは as "gekiwa".
- `lasered.a` / `.b`: no opener (the Developer: the laser scream starts on the first frame). The banked
  takes had the あ—— / やめ—— opener cut off in place (the bank index starts after it and its gap; `bank`
  carries the index over as it is); new takes record the scream alone and `trim_onset` opens them at their
  peak. Gemini (fresh context) hears women's ぐあああ as a man and men's ぎゃああ shriek as a woman, so new
  takes are gendered (`.a` male, `.b` female); every active voice keeps at least one passing take, the
  failing ones were dropped from the banks.
- "Nest" is gone from what pilots say (`gripe.a`, `c_back.a`, `bt_m_ridge_a`, `bt_m_nest_a`: re-recorded for
  the 24 active voices; the retired voices' `gripe.a` / `c_back.a` dropped from their banks).
- QC tip: the gpt-room "gemini" room hears the last three sheets and the history, and its verdicts drift
  (a rejected 撃破 that isn't in the line). Post each sheet with `CONFIG.maxMessages = 1, maxAudio = 1`
  (import tools/gpt-room/room.mjs, set them, then post + ask) for a fresh-context verdict.

## No repeated barks (2026-10-11)
The Developer: "people repeat the same chatter barks: 'when we're back let's get something to eat', someone
else says the exact same thing next bark". Every generated pilot picks from the same pool and many game ids
map onto one category (the wind-down's `st_sj_wd_0N_clean` is `wd_clean` for every slot; `st_sj_03_short`,
`st_cw_02_tease` and `st_cw_amb_03_bigger` are all `humour`, one take), so the same words came out of two or
three cockpits in a row.
- `PilotRadio.pick` tracks each line's TEXT (its `en` body, whoever says it, to whomever) for the sortie
  (`_said`, cleared at every sortie's start) and takes one not said yet. `ONCE` categories (banter `bt_*`,
  humour, the way home `wd_*`, `reply_*`, the moods): each text once a sortie, then nothing (the map's `alt`,
  else silence). `GAP` (kill, contact, ack, proceed...): never the same text within `REPEAT_GAP` (120 s),
  else silence. The rest (procedure, warnings, a pilot's own distress) is always said: an unsaid take first,
  another personality's take next, the stand-in `alt` if it's fresh, the one said longest ago last.
  A story line's stand-in (`st_*` ids, e.g. `st_rf_01_breaking` -> `onme`) is no pilot's own distress: GAP's
  rule (said fresh or not at all), except the SL's own `sl_*` calls.
  Every radio line, anyone's, is marked heard (`PilotRadio.heard`): a pilot never echoes the player's words.
- Banter exchanges only start if every line of them is fresh (`can_cat`); SortieChatter only plans a
  generated pilot's line it can say fresh (`can_line`). The one-generated-pilot lull pairs no longer repeat.
- Elsewhere: evac.gd's throttled groups take the line said longest ago (a routine one said within 120 s
  stays unsaid, an urgent one within 45 s); the escort's stop / go calls wait 120 s for the same words; the player's "Destroyer down!" / kill streak / "Laser-class down!" / "Damn it...! I'll make
  them pay!" wait 120 s for the same words.
- New takes (24 active voices, Gemini fresh-context QC one clip per message, `tools/voice/pilotgen_qc1.mjs`;
  takes that never passed dropped from the banks): `humour.b/c`, `humour_reply.b/c`, `wd_clean.b/c`,
  `relief.c/d`, `proceed.b/c`, `gripe.b`, `quiet.b`, `more.b` (15/24 voices), `shock.b` (10/24); 302 clips.
- `--radiolog` prints `RADIOLOG <t> text <id> (<speaker>): <subtitle>` for every line on the air and
  `PILOTGEN ... nothing fresh for <cat>` for every skip.

## Fewer repeats across sorties, more banter and SHTF barks (2026-10-20)
The Developer: "add some more generic banter barks, and SHTF barks for the general cast, I'm getting a lot of
repeats about sleeping for a week etc".
- **Why it repeated.** `humour` had three takes, every voice the same three, and five of the game's ids ask for
  it (`op_humour_03`, `st_sj_03_short`, `st_cw_02_tease`, `st_cw_amb_03_bigger`, the one-pilot lull pair).
  `_said` forgets everything at each sortie's start, so "When we get back, I'm sleeping for a week" came back
  in 26 of 30 simulated sorties (`--bark-repeat-test=30,old`). Most other chatter categories had one or two takes.
- **The memory** (`PilotRadio.mem`, `user://bark_memory.json`; tests: the test folder): every pool text heard,
  whoever said it (Hayabusa's own take of a pool line too), is remembered by the sortie number it was last
  heard in; also each `theme` and each banter exchange. 60 sorties kept. It is the listener's memory (one per
  machine), across every pilot, so it covers per-pilot repeats as well. Written at the next sortie's start and
  when the radio node leaves the tree.
- **Picking** (`PilotRadio._freshest`, after the old ONCE / GAP rules): a take not heard for `LINE_COOL` (8)
  sorties whose theme isn't said this sortie or in the last `THEME_COOL` (2); else one whose theme isn't said
  this sortie; else the one heard longest ago. Banter exchanges with a theme already said this sortie are
  skipped; one used within `BT_COOL` (4) sorties only when nothing else fits (`bt_fresh`).
- **Themes** (`theme` on a line / exchange): sleep, food, drink, home, family, letters, luck, mechanics,
  rivalry, death, fear, weather, cold, sky, bath, chores... The sleep lines (`humour.a`, `tired.b`,
  `bt_awake`, `bt_sleep`, `bt_m_rtb`) never cluster in one sortie.
- **New takes** (232 lines, every active voice that fits): chatter `humour` 3->19, `humour_reply` 3->9,
  `quiet` 2->8, `lull` 1->7, `gripe` 2->8, `tired` 1->5, `home` 2->7, `relief` 4->10, `more` 2->7, `shock` 2->7,
  `n_food` / `n_drinks` / `n_scared` 2->5, `n_promise` 2->4, `n_alive` 1->3; 26 new banter exchanges (53->79:
  rain, charms, the simulator, jump units, the evacuation trains, the sea, cards, Kyoto, mail, the Americans'
  promises, personality pairs...). SHTF: `onme` 3->9, `panic` 2->6, `downed` 1->5, `c_downed` 1->4, `c_hit`
  1->5, `c_ammo` 1->5, `ammo` 1->4, `n_react_down` / `n_react_dead` 1->5, `n_react_panic` 1->4, `n_react_hit`
  2->5, `grief` 2->6, `wingdown` 1->5, `c_grief` 2->6, `n_grief` 2->5 (the name screamed, then a real
  reaction: no new bare "nooo"), `warning` 1->5, `destroyers` 1->5, `inside` / `through` 1->4, `grappler`
  1->3, `c_exposure` / `c_latched` 1->4, `c_respond` / `c_holdon` 1->3, `thanks` 3->6.
- **Chatter's hard floor** (ONCE categories): a take heard within `ONCE_MIN_GAP` (4) sorties is never said,
  nor a take whose theme was already said this sortie (a banter exchange's own replies excepted): silence
  (the map's `alt`) instead. A pilot whose voice has only the old take of a category stays quiet more often.
  A line's own `min_gap` overrides the floor: `humour.a` (the sleep-for-a-week line) has 8, so it is heard in
  at most 4 of 30 sorties (`--bark-repeat-test=30`, seeds 7 / 11 / 23: 4, 4, 4; before: 26 of 30).
- **Recorded (2026-10-20):** 3,543 new pool takes for 21 of the 23 active voices; the ElevenLabs quota ran
  out at `rei` (113 of 154), so `miki` and `tsuki` have none of the new lines yet (re-run
  `pilotgen.mjs record --only lines --cats ...` when credits are back, then QC and `bank`). Strict Gemini QC
  passed 61 % first time; up to 6 re-roll rounds (cut short by the quota) brought it to 2,569 kept, 974
  dropped from the banks. The drift check re-rolled 138 takes on the first pass (11 kept-but-flagged, counted
  as rejects). Zero wing: 51 variant takes, 45 kept.
- **Completed (2026-10-20, Pro plan):** the 19 active voices after the story-cast reservation (hiromi back in).
  `pilotgen.mjs missing [--voices ..] [--only lines]` lists what a voice should have that neither its cache nor
  its bank holds (never recorded, or dropped by QC). rei / miki / tsuki's 465 missing lines recorded, then up to
  four re-roll rounds: 386 kept, 79 dropped. Every other voice's 922 dropped takes (hiromi's 29 included) re-rolled
  up to four times: 505 now pass, 417 still dropped (`bank --drop`). Per round the pass rate fell (28 % -> 22 % ->
  14 % -> 13 %): what is left is mostly "too calm" on screams and shouts. Rounds 4-5 ran at stability 0.5
  (`STABILITY=0.5`) after Hiromi's test, no better overall than 0.
- **Hiromi's screams:** her takes are judged "too calm / whispered" on almost every scream and shout. The pool
  entry's `boost_tier` (extra v3 tags for one tier: lineJob) with screaming / shouting tags changed nothing
  (2 of 27 vs 2 of 29); stability 0.5 did better (5 of 25, then 2 of 20, 1 of 18). 12 of her 29 passed, 17
  dropped (mostly grief / react_dead / panic screams): this voice cannot scream reliably at v3.
- **New need:** `clean` (nobody in the flight lost this sortie: "Everybody's still here"). `more.*` all need
  `not_done` now.
- **New SHTF triggers** (`PilotRadio._shtf`, once a second, from the pilot's own state, urgent): `x_jump` when
  one jump unit is shot off and the other still works (`shtf_jump`); `x_surround` when 12+ living BETA are
  within the wingman's 60 m crowd radius with none latched on and not knocked down, until under 5
  (`shtf_surround`). Once per spell, 45 s per pilot, 8 s between any two.
- **Zero wing** (`data/radio_lines_variants.json`): other takes of Kagari's, Tsukikage's and Hayabusa's own
  free-form lines (`variant_of`): latched cries, panic, thanks, downed calls, the lead's "Two's down!", the
  warnings, the operation's lull joke with Tsukikage's matching answer (`follow`). `Radio.say` keeps the
  line's id (every rule keyed on it holds) and plays the take heard longest ago (`PilotRadio.pick_variant`).
  Recorded with `tools/voice/lines.mjs` (drift check on).
- **Recording / QC:** `pilotgen.mjs record --only lines --cats ...` (drift check on), then
  `node tools/voice/pilotgen_qcp.mjs --cats ... --conc 6 --out redo.txt`: Gemini, one clip per request,
  several at once, a strict brief; drift flags count as rejects. Re-roll: `record --redo @redo.txt --salt N`.
- **Tests:** `--bark-repeat-test[=N[,old][,seed=S]]` simulates N sorties of one 3-pilot roster and prints the
  worst repeat gap per category, the sleep line's sorties and theme clusters (`BARK REPEAT PASS`).
  `--radio-gating-test` checks the SHTF gates (the x_ triggers' state functions, the needs, what the takes
  claim, Zero wing's variants recorded).
