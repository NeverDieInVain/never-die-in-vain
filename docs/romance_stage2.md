# Dating stage 2+: dates and events (DESIGN, nothing built)

Status: the design was proposed on 2026-10-21 and the Developer answered the first round of questions the same day ("Decisions" below). Nothing is built yet.

## Where v1 leaves off

You ask her (or him) out, fly a sortie together, both come home, and get the answer. Then you're at `"dating"` (stage 1) and nothing else happens. The game already has:

- the hooks: `Romance.STAGE_NUM`, `after_sortie`, the lounge come-over scene (`LoungeRomance`) and the VN chat window;
- memory: per-pilot memory files that track sorties together, cover, losses and conversations;
- moods: dating lifts a pilot's mood, and at 4 and 8 sorties dating there's a trait roll (warmed / hopeful / protective / devoted);
- grief: a partner's death leaves the survivor GRIEVING;
- the hard rules: KIA ends it, one romance at a time, the host arbitrates.

Stage 2+ should give the relationship somewhere to **go**. The relationship belongs to the **war**: it grows because you fly together and come home, and it is always one sortie away from ending.

## Decisions (the Developer, 2026-10-21)

1. **Stages:** three for now. A **marriage cutscene** in game is a maybe for later; come back to it after the rest is built.
2. **Cockpit photo slot:** a picture slot in the cockpit, picked from the **hangar**. Pictures are account unlocks (kept across pilots, "for fun"). The stage 3 keepsake is a photo for that slot. It can be tasteful and suggestive (blowing a kiss, a towel covering her): see "The keepsake photo".
3. **Partner in combat:** when you're threatened, she fights **more fiercely**: a general rise in skill plus more courage.
4. **Endings:** yes, it can end other than by death. Add a **break-up option**. Keyless players (no LLM) get a **pool of canned dialogue choices**.
5. **Date art:** a **commissioned backdrop** per date place.
6. **Pace:** 3 / 6 sorties together for stages 2 / 3 is right.
7. **More date places later:** a pilots' bar on base, a canteen, and so on.

## The guiding rules

1. **The war is the clock.** Everything advances on sorties flown together and both home, never on real time or grinding the lounge. There are no "she's upset you didn't visit" timers: the lounge stays a cosy, low-stress place.
2. **The game decides, the words follow.** This is the same rule as the ask-out. Stage changes, event outcomes and break-ups are rolled or picked by the game. The LLM writes the lines for an outcome the game has already picked, and it never decides.
3. **Works without a key.** Every scene plays fully from canned lines and choice menus when there's no AI key. The LLM only adds free talk on top.
4. **It can be lost.** Death ends it, as now, and so can a break-up. Stage 3 makes the loss land harder, on purpose.
5. **Cosy lounge, grim sortie.** Dates are quiet and small. The weight comes from what happens between them.

## The stages

| # | Stage | How you get there | What it unlocks |
|---|---|---|---|
| 1 | **Dating** (exists) | the yes | dates; flirting in chat (exists) |
| 2 | **Close** | 3+ sorties together while dating, both home, plus 2 dates. Then she brings it up herself (a come-over scene) | deeper dates; she tells you about her past (an authored scene for Zero wing; for generated pilots, the LLM works from profile + memory, or a canned template per temper); partner barks; she fights fiercer for you |
| 3 | **Promised** | 6+ sorties together, 4 dates, and **one crisis event survived** (below). The *player* asks, as with the ask-out | the keepsake photo, the letter, a shared quarters slot. Later, maybe, the marriage cutscene |

The game gates each step like the ask: it can be **"not yet"** if her mood is low (grieving, haunted) or the score is weak.

The save gains the new stage names in `me["romance"]["stage"]` (`"close"`, `"promised"`), plus `dates` (a list of `{kind, date, sortie}`), `events_seen` and a hidden `closeness`. `STAGE_NUM` gets 2 and 3, and every existing check that reads `== "dating"` becomes `STAGE_NUM >= 1`.

## Dates

- **When:** one date per sortie cycle (between landing and the next briefing). A "Spend time together" option appears in her chat. You can't chain five dates in one lounge visit, and that one-per-cycle rhythm keeps them special.
- **Where:** each place is a date kind with its own **commissioned backdrop** behind the VN window. The backdrops are separate from the lobby layout, so the stalled lobby work doesn't block them.
  - **Launch set:**
    - **Mess hall, late:** tea from the machine; small talk, food, home.
    - **Hangar catwalk:** sitting by her TSF; she talks about her machine, her callsign, her first sortie.
    - **The roof / perimeter at night:** stars, the glow on the horizon where the front is; quiet, honest talk.
    - **Hall of Heroes:** visiting someone she lost (only once she has lost someone). The heaviest date.
    - **Quarters:** stage 3 only; fade to black, as the chat already handles it.
  - **Later:** a pilots' bar on base (drinks, the jukebox, other pilots ribbing you), the canteen proper (daytime, busy), and more as they come up. Each new place is a backdrop + a data block, no code.
- **Shape of a date (about 2–4 minutes):**
  1. an authored opening beat;
  2. **two choices** (what you bring up, how you answer her);
  3. the middle: free LLM chat with a scene direction ("you're on the roof at night, the front is glowing"); **without a key**, two or three more rounds of canned choices instead (a small branching pool per place and stage);
  4. an authored closing beat.
  The choices feed the hidden **closeness** value, which only shades her lines and the stage rolls. It's never a meter on screen.
- **Mood colours it:** a date while she's SHAKEN or LOW plays differently: she's quieter, she needs you to listen. "Just sit with her" is always a choice, and it's never the wrong one.
- **Who writes it:**
  - **Zero wing:** authored openings, closings and choice pools per place in `data/romance.json` (Kagari, Tsukikage and Hayabusa each get their own).
  - **Generated pilots:** templated beats and choice pools per temper in `data/romance_gen.json`, filled in by the LLM when there's a key.

## The canned choice pool (no AI key)

Free chat already falls back to canned lines. Stage 2+ adds a **topic menu** in the chat window when there's no key: a few things to say, picked from a pool by stage, mood and recent events. For example:

- "How are you holding up?"
- "Tell me about home."
- "That last sortie..."
- "I was worried about you out there."
- flirt lines (from stage 1);
- "We need to talk." (the break-up, below).

Each topic has her answer per character (Zero wing) or per temper (generated). The pool lives in the same data files, so writing more is just data. With a key, the menu still appears as quick prompts, but you can type freely as now.

## Break-ups

Either side can end it.

- **You end it:** "We need to talk" in her chat (a typed "I want to break up" counts too, the same way typed ask-outs do). There's a confirm step, then a short scene: her reaction is rolled from her temper and stage (hurt, angry, quiet acceptance, "I saw it coming"). It sets a mood push on her (heartbreak: like grief, but lighter) and a cooldown before either of you can start again with anyone (one sortie).
- **She ends it (game-decided, rare):** after a sortie, if things have gone wrong between you. Triggers:
  - she lost a close friend and **you** were the one who left the formation (memory already tracks the loss; this would need a "who broke off" check);
  - she's become *withdrawn* or *bitter* (an earned trait) and the score has sunk;
  - long stretches of sorties together without a single date (a gentle nudge rather than a timer: it counts sorties, not real days).
  She comes over in the lounge to tell you. It's never random and never without a reason she says out loud.
- **After:** you fly together still. The chat prompt gets an "exes in the same wing" WHERE YOU STAND, awkward but professional. Asking her out again uses the same cooldown + roll as a "no".
- **Grief vs break-up:** the letter (below) is destroyed in a break-up, not opened.

## Events (the war intrudes)

Events are triggered by sortie results in `after_sortie`, and they play as come-over scenes the next time you're in the lounge. **Most need no new tech**: they're the existing come-over scene with new lines, plus canned choices.

- **The night before:** when a sortie is primed at tier B or above, she finds you before the briefing. It's short, and different every stage.
- **She came back broken:** she ejected, or her TSF was badly damaged. She's in the hangar staring at the wreck, or in the infirmary. You go to her.
- **You came back broken:** the reverse. She was on the radio when you went down, and she is *not* fine.
- **You saved her:** in her memory as `you_covered_them` (it happens in a sortie, not as a choice). She brings it up awkwardly.
- **She lost someone:** a squadmate or a friend died. Her grief scene, and the dating shields her from the worst of it (a lighter mood push).
- **Crisis (the stage 3 gate):** any one of the above *at stage 2*. You've seen each other at the bottom, so the next step means something.
- **Survivor's guilt:** you two came home and the rest of the wing didn't. A scene for both of you.

## In combat: she fights for you

At stage 2+, when **you're threatened**, she goes into a "for you" state (in `wingman.gd`, beside the existing berserk / cover logic).

- **What counts as threatened:**
  - your hull is low;
  - you're grappled, breached or on foot;
  - BETA are in close around you;
  - you've called for help.
- **What changes while it lasts:**
  - **Skill up:** better aim, faster target switching, smarter dodging.
  - **Courage up:** she closes in, ignores her usual withdraw threshold, and keeps fighting on lower fuel and ammo.
  - She shouts it on the radio (partner barks, below).
- **The tone check:**
  - The skill boost is real, so it's the one place dating touches the mission.
  - The courage half keeps it honest: she takes risks she wouldn't take for anyone else, so she dies more often doing it. That's the Muv-Luv cost of it.
  - It applies only while you're in trouble, and it fades over a few seconds after.
  - Numbers get tuned in playtest so it never trivialises the BETA (the difficulty rule): the aim is that she might pull you out, not that you can lean on her.
- Stage 3 gets a slightly stronger version.
- **Not** when *she* is the threatened one: that's your job.

## Partner barks

At stage 2+, the radio treats her as yours.

- She gets hit: the wing reacts to *you* ("FOUR, she's still moving!").
- She sees you go down: a raw, personal bark, not the formal one.
- Her "for you" state has its own lines ("Get off them!", "I've got you, hold on!").
- Voice lines are high-stress combat acting (urgent, emotive), recorded the usual voice-script way, with the `to` field for formal lines.
- In co-op, a partner bark only plays for the player she's dating; everyone else hears the formal line.

## The cockpit photo slot

- **The slot:** a second photo spot on the **right-hand cockpit wall**, mirroring Ace's polaroid and the Captain's pinup on the left (`Cockpit._ace_photo`, left wall at x -2.77). It's taped up, a little tilted, and lit by the cockpit light.
  - Empty by default.
  - It shows only in the player's own cockpit, never on pilot models or portraits, so the lobby-only cosmetics rule stands for everything else.
- **Picking it:** a new "COCKPIT PHOTO" option at the **hangar** (where you look at your TSF), with a grid of the photos you've unlocked.
- **Unlocks:** account unlocks (`Pilots.account["unlocks"]`, kept across dead pilots like the wardrobe). Sources:
  - the **stage 3 keepsake** from each partner (below);
  - fun ones from sortie rewards, next to the cards and wardrobe items: squad snapshots, magazine covers like the Captain's, a frog;
  - maybe a "photo booth" event later.

### The keepsake photo

At "Promised" she gives you a photo of herself, for the slot. The tone is tasteful and suggestive, in the style of the existing pinup:

- blowing a kiss;
- a cheeky look over the shoulder;
- a wartime-pinup pose;
- wrapped in a towel, or unclothed with the body hidden by a towel or sheet.

Nothing explicit, generated within what the image model accepts. The pilots are adults, and the art must clearly read as adults.

- **Zero wing:** each of the three gets one or two authored keepsakes, commissioned once.
- **Generated pilots:** their look varies, so a keepsake is generated **at the moment of promise** from their look (hair, face, body) with a pose picked from a list.
  - It's saved to the account so it survives them.
  - Keyless or offline, it falls back to a stock pose silhouette or a written note instead.
  - Generating art from the player's game needs an image-API key on the player's machine, which we don't have yet (Q below).
- **After she dies:** the photo stays in your account and on her Hall of Heroes entry. It's the one thing you keep from her.
- **After a break-up:** you keep it; the hangar grid marks it with her name and "ended".

## The letter (stage 3)

At "Promised" she writes **a letter to be opened if she doesn't come back**. It's sealed and not readable while she's alive (an item in your quarters).

- If she's KIA, it opens after the funeral.
- For a generated pilot, the LLM writes it at the moment of promise, from her memory of you. It's stored then, so it reflects who you were to each other at the time. Keyless, it's a canned letter per temper.
- Zero wing's letters are authored.
- A break-up destroys it unread.

This is the Muv-Luv beat: the payoff for the whole system is that losing her actually hurts.

## Multiplayer

- Dates and events are **solo VN scenes** for the player in them. Other players see the two chibis sitting together in that room (the same seat logic as the come-over walk).
- Break-ups go through the host like the claims: the claim is released, and the cooldown is recorded.
- The "for you" combat state runs on the host with the rest of the AI.

## Build order

1. **Stages + save + prompt:**
   - the stage 2/3 names and the gating rolls;
   - `prompt_block` lines per stage (she knows you're "close" or "promised", or exes);
   - the break-up (yours) and the canned topic menu.
2. **Dates v1:**
   - the "Spend time together" option;
   - three places (mess, catwalk, roof) with placeholder backdrops until the commissioned ones land;
   - the two-choice shape plus canned middles;
   - Kagari authored first as the template.
3. **Events:** night-before, she-came-back-broken, you-came-back-broken (come-over scenes).
4. **Combat:** the "for you" state + partner barks (voice pass); tuned in playtest.
5. **Cockpit photo slot:** the right-wall slot, the hangar picker, account unlocks, a few fun photos.
6. **Stage 3:** keepsake photos (Zero wing first), the letter, the funeral hook, she-ends-it.
7. **Later:** the bar and canteen dates, the marriage cutscene.

Each step ships with its headless romance test case, like v1's `--romance-test` steps.

## Still open

- **Generated pilots' keepsake art:** it needs image generation at play time. Options:
  - (a) pre-generate a library of keepsakes per hair/face/body combination at build time (no key needed in the game; bigger download);
  - (b) generate on the host's machine with an image key, like the AI chat relay;
  - (c) generated pilots give a letter or a trinket photo instead, and only Zero wing get portrait keepsakes.
  My lean: (a), if the look combinations stay few enough.
- **The marriage cutscene:** parked (decision 1).
- **Backdrop commissions:** which art pipeline and style. Probably the chibi lounge style, but a VN backdrop could be more painterly. Decide when the first one is ordered.
