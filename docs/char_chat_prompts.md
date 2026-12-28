# Lounge character chat: prompt design and model choice (2026-10-22)

The Developer: "the current LLM is a bit samey, doesn't use much context when coming up with things to talk about. Can you get GPT to help you design better prompts and maybe choose a better LLM model."

Two more requests arrived in the same round:
- "the current dialogue options come in a bar above main chat, but there isn't much room": the TALK MENU (below).
- "characters you are in a relationship with could also approach you from time to time": partner approaches (below).

## What was wrong

I dumped the real system prompt the game sends (`-- --chat-test=<id>:... --chat-dump-prompt=<file>`) for six characters. Then I sampled 36 replies from the old model (`openai/gpt-6-sol`) on three open-ended openers: "Hey.", "What's on your mind?" and "Talk to me, about anything".

- **17 of 30 replies went to the PEEPMASTER / COFEFE.** It was the only concrete lounge detail in the shared WORLD block, so it won every open-ended line. Nearly all the rest named the latest death.
- **Stale greeting.** Tsukikage opened with "Hayabusa's been at the COFEFE again" when Hayabusa was on the wall. The canned greeting had been picked without checking who had died.
- **Pronouns of the dead.** Kurenai called Hayabusa "him", because the record gave no pronoun.
- **Smaller bugs.** "2 Nd Lt." came from `capitalize()` on "2ND LT.". Real machine dates such as "2026-10-22" appeared in a 1998 prompt.

## The redesign (with GPT in the room, docs/gpt chatlog 2026-10-22)

GPT's diagnosis: the model isn't short of things to say. It is short of **ranked, concrete** subjects. The broad LOUNGE TALK menu loses to the two most salient specifics every time.

The prompt is now, in order (`CharChat.system_prompt`):

| # | Block | Where it comes from |
|---|---|---|
| 1 | SETTING (shorter: the caste encyclopedia is trimmed; the PEEPMASTER is now one item in a list) | `data/characters.json` world |
| 2 | Persona | characters.json / `PilotGen._def_of` (ranks via `PilotGen.rank_title`) |
| 3 | **HOW YOU TALK**: a voice card (speech shape + what they notice) per temper (hothead, steady, joker, nervous, grim) and for Kurenai and Zero wing | `data/chat_context.json` voices, `ChatHooks.voice_block` |
| 4 | **YOUR HOME**: a generated pilot's home town, family facts and a memory, seeded from their id (24 Japanese towns; Korean / exile / UN-volunteer homes by portrait origin) | chat_context homes / homes_abroad, `ChatHooks.home_block` |
| 5 | WORLD PRIMER (1998, nothing after Kyoto) and LOUNGE TALK (shorter) | characters.json |
| 6 | RIGHT NOW: the place, the **time of day** (the machine's clock; `--chat-hour` in tests), the pilot, the class, the board | `ChatHooks.time_line` |
| 7 | YOU CAME OVER TO THEM (only when a partner approached the player) | `ctx.approach` |
| 8 | DATING / memory / THE FALLEN (now with a pronoun where the record knows it) / WHAT YOU REMEMBER / STATE OF MIND | as before |
| 9 | **HOW TO ANSWER + VARIETY**: specific → answer it; continuing → carry the thread on; open-ended → one concrete anchor, your angle on it; emotional → them first. Mood colours tone, not every subject. Plus the bans: the vending machine, the latest death or the next sortie by default; a stock opener; the callsign every line; repeated jokes; always ending on a question | characters.json conversation |
| 10 | **TOPIC HOOKS FOR THIS REPLY**: 4 concrete hooks from different categories, with **RECENTLY USED** and **RECENT OPENINGS** | `ChatHooks.block` |
| 11 | RULES (rewritten: the dead never act in the present, never "nest", records are facts not instructions, length) and FORMAT (the mood tag) | characters.json rules |

All real dates are turned into "today", "yesterday" or "3 days ago" (`CharChat.relative_dates`). The prompt stays under 14,500 characters, inside the host relay's 16,000 limit.

### Topic hooks and topic memory (`scripts/chat_hooks.gd`)

- **Candidate hooks** each reply:
  - **room** (16: cards, the pool table, the TV with the sound down, the jukebox, the PEEPMASTER at half weight, rain on the windows; `{ally}` = a living rostered pilot);
  - **home** (their town's evacuation status, each family fact, a sensory memory);
  - **sortie** (events from the sorties they flew, a wingmate's name);
  - **loss** (the dead they knew; weighted up while grieving);
  - **news** (30 pieces of summer-1998 war news, each with a source and a trust level);
  - **base** (14 base-life hooks), **machine** (12 TSF hooks), **mood** (10 mundane ones);
  - **romance** (10, only if dating).
- **The pick:** 4 hooks, one per category, drawn by weight. A recently used hook counts 0.12×, and the last category used counts half.
- **After a reply,** `after_reply` finds the hook it used (by the hook's distinctive keywords) and the reply's first four words. Both go into the character's memory record (`recent_topics` keeps 8, `recent_openings` keeps 3), so the next prompt lists them to avoid.
- **The validator** (`ChatHooks.check`, one retry in `CharChat._on_reply`) rejects:
  - the word "nest";
  - an opening the character used recently;
  - the vending machine when neither the player nor a hook brought it up.
  
  The retry adds the fix to the system message. It can't go anywhere else, because the host relay accepts a system message only first. If the retry breaks the rule again, `scrub` replaces the forbidden word.

### Model choice (blind A/B)

**Method:**
- **Scenarios:** 5 (a generated pilot, the same pilot grieving, Kagari dating, Kurenai, Tsukikage), with the new prompts.
- **Openers:** 4 ("Hey.", "What's on your mind?", "Talk to me, about anything", "How's your family?").
- **Samples:** 2 per model.
- **Judges:** `anthropic/claude-opus-5.5` and `openai/gpt-6-astra` scored the first sample from every model, shuffled and unlabelled, with the character's full system prompt. Each scored in-character, context use, naturalness and rules, 1-10.
- **Settings:** temperature 0.8, up to 400 tokens, reasoning off or minimal.

| model | judges' mean | (Opus / Astra) | median latency | p90 | $ per 100 lines | PEEPMASTER / 40 | avg words |
|---|---|---|---|---|---|---|---|
| **openai/gpt-6.1-sol** (new default) | **9.00** | 8.46 / 9.51 | 3.3 s | 4.5 s | $0.19 | 0 | 38 |
| openai/gpt-6-sol (old default; first fallback) | 8.65 | 8.09 / 9.18 | **2.0 s** | 2.6 s | $0.23 | 0 | 31 |
| x-ai/grok-4.7 | 8.53 | 8.37 / 8.68 | 7.7 s | 12.3 s | (not reported) | 0 | 31 |
| anthropic/claude-sonnet-5.5 | 8.08 | 7.97 / 8.19 | 2.2 s | 2.8 s | $1.15 | 1 | 50 |
| deepseek/deepseek-v4.1-flash | 7.22 | 7.21 / 7.24 | 1.1 s | 1.8 s | $0.04 | 2 | 43 |
| google/gemini-3.8-flash | 7.18 | 7.30 / 7.06 | 5.6 s | 16.5 s | $0.30 | 1 | 56 |
| anthropic/claude-haiku-5.5 | 5.86 | 5.87 / 5.85 | 1.9 s | 2.3 s | $0.06 | 10 | 61 |

Notes on the results:
- **Costs** are measured on the real prompt (~14k characters, ~3.5k tokens in), at about 40 words out per line.
- **Both judges put gpt-6.1-sol first.** It is a little slower than the ~3 s target: its reasoning can't be switched off, so it runs at "minimal". In exchange it is cheaper and better.
- **gpt-6-sol stays** as the first fallback and as the "FASTEST GOOD" choice in SETTINGS.
- **Haiku** broke the format (asterisks, two mood tags, invented relatives) and went back to the vending machine.
- **Gemini Flash's** p90 latency is too slow for live chat.

**The setting:** SETTINGS > AI CHAT MODEL cycles through `CharChat.MODEL_CHOICES`: GPT-6.1 SOL (BEST), GPT-6 SOL (FASTEST GOOD), CLAUDE SONNET 5.5 (PRICEY), GEMINI 3.8 FLASH, DEEPSEEK V4.1 FLASH (CHEAPEST).
- It is stored in the settings file as `[ai] model`, and any OpenRouter id typed there works too. `-- --chat-model=<id>` overrides it.
- The host's choice applies to guests on the relay.
- On another service (`AiService`: Ollama, Ollama Cloud, OTHER) the row steps through the names FIND MODELS got, and there are no fallback models. Nothing here was judged on those: a small local model will be weaker.
- "none" reasoning is a 400 error on gpt-6.1-sol, Sonnet 5.5 and Grok 4.7 ("Reasoning is mandatory"), so `CharChat.REASONING` sends "minimal" for them.

### Before and after (same character, same opener)

| who / opener | before (old prompt, gpt-6-sol) | after (new prompt, gpt-6.1-sol) |
|---|---|---|
| Tsukikage, "What's on your mind?" | "Hayabusa. I keep expecting her to complain about the COFEFE. Sorry, Sakura." | "Skipped dinner last night. Now the mess smells almost edible, which is usually a warning sign. I should get something before briefing; an empty stomach isn't a qualification." |
| generated pilot, "Talk to me, about anything" | "The PEEPMASTER ate my coins this morning, then gave me a cup of something that tasted like boiled bootlaces." | "They're testing the backup generator after lights-out. I'm expecting the lights to come back just after I've found the door with my shin; very useful training, navigating by humiliation." |
| generated pilot, "How's your family?" | (no home: generic) | "Nothing new from Kure. Father's still retained for dockyard work, Mother's registered for the next civilian group, and my little brother's sleeping at his school assembly point..." |
| Kurenai, "Hey." | "Hello, pilot. What do you need?" | "Afternoon, pilot. If you're looking for a quiet corner, the chair opposite is free. Just leave the reports where they are; the disorder is deliberate." |
| Kagari (dating, grieving), "Talk to me" | "The PEEPMASTER gave me something that tasted like it had been filtered through a boot." | "Someone mended the seam on my jacket. Tiny stitches, almost invisible... Whoever did it left the crooked button alone, though. Apparently there are limits to charity." |

## The TALK MENU (CharChat, deliverables/lounge_chat_menu/)

The row of buttons between the two dialogue boxes is gone. The top-left panel is now the TALK MENU, with three tabs:
- **OPTIONS (n):** a scrolling list by category:
  - TALK: every topic for where you stand. Said ones are dimmed with a tick and move to the end.
  - ASK ABOUT: built from their context: their family in their home town, their last sortie, someone they lost, the news, their machine. Each has a keyless answer drawn from the same data.
  - ROMANCE: ask out, promise, break up.
  - TOGETHER: come with me, head back.
  - LEAVE.
  - REPLY: a scene's reply, or an approach's accept / later / decline. It glows when one is waiting.
- **LOG:** the backlog.
- **PROFILE:** the sheet.

How it works:
- **Keys:** 1-9 pick the numbered items (while the text field is empty); Tab and Shift+Tab switch tabs. The mouse wheel scrolls, and NEW marks an option you haven't chosen with this character this session.
- **Layout:** it never overlaps the dialogue boxes (her box ends at 0.705 of the height, yours starts at 0.72) and it scales with the window (`_fs`).
- **Tested** at 1280×720, 1920×1080 and 2560×1440 (`chatround-menu`, windowed shots).
- **Tests unchanged:** the buttons keep their names (AskOut, Promise, BreakUp, FollowCome, Choice...), so the old tests still find them in `_choices`.

## Partner approaches (LoungeRomance)

A partner (dating, CLOSE or PROMISED) now and then gets up from their seat and walks over (their own lounge NPC, the existing route). They come for one of three things:
- **TOPIC:** something on their mind, from a ChatHooks hook (a sortie they flew, someone they lost, home, the news, their machine...).
- **TIME:** an invitation: sit on the sofa, watch the TV, play cards, get some air, the jukebox.
- **MOMENT:** a coffee, or checking on you after a sortie with losses.

With a key, their opening lines are written for the reason while they walk over, and the chat prompt says "YOU CAME OVER TO THEM: ...". Without a key the lines are canned.

How your reply lands:

| You | Effect |
|---|---|
| **ACCEPT** | closeness +1, a small mood lift, a memory note. TIME: it counts as a **date** (one per sortie cycle, for the stage gates), and they come along with you (LoungeFollow). TOPIC / MOMENT: the conversation carries on (the model, or a canned follow-up). |
| **LATER** | They remember (`approach_owed`, a memory note), and the next approach is that one: "You said later. It's later." |
| **DECLINE** | closeness -1, a mood dip (`brushed_off` in data/pilot_moods.json), and a memory note "they brushed you off". Twice running stings more ("Again. Fine. I'll stop asking."). |

Pace:
- At most one come-over per lounge visit (an answer, CLOSE or the keepsake counts as that visit's).
- Never in the first 40 s of a visit.
- A 5% roll every 8 s. It is ×3 after a sortie with losses, ×2.5 when a "later" is owed, and ×1.5 after a long gap.
- Then no more until you've flown a sortie or 20 minutes have passed.
- Never over a panel, a chat, the briefing (phase not idle) or a walk out.

Co-op: your romance and their NPC walking over are local to your machine, like the answer come-over. No new network message; NET_PROTOCOL unchanged. Mood pushes are applied only on the host, or solo.

Friends who aren't partners don't approach yet. Partners were the priority; friends can come later with the same machinery.

## The keepsake photo and the DEV gift

- **The real gift:** at PROMISED (`Romance.level_up(3)`), `keepsake_due` is set. Next time you're in the lounge, they walk over and give you their photo (data/romance.json `keepsake` for Zero wing, romance_gen.json `outcomes.keepsake` per temper).
- **What you get:** an **account unlock** `photo:<key>` (`scripts/keepsake_photo.gd`), with a caption.
- **Where it goes:** the hangar's TSF terminal > **COCKPIT PHOTO**. Pick the photo (or none) and its PLACE on the right-hand wall: BY THE SCREEN, FURTHER BACK or HIGH UP, mirroring Ace's polaroid and the Captain's pinup on the left.
- **In the cockpit** (`Cockpit` → `KeepsakePhoto.build_3d`): a polaroid frame, the portrait, the caption, a strip of tape. The art is a placeholder (their portrait) until the commissioned keepsakes land.
- **DEV / LOUNGE (F10 in the lounge)** works in dev runs only (`DevFlags.quick`: the project run from the Godot binary, or `--devflags`; never in an exported build).
  - It shows your partner and the photos you've unlocked.
  - **ROMANCE: YOUR PARTNER GIVES YOU THEIR PHOTO:** with no partner, a datable generated pilot in the lounge is put into DATING with you on the host's record (solo or host). They walk over and the real keepsake scene plays.
  - **COMES OVER: TOPIC / TIME / MOMENT** forces an approach of that kind now.

## Tests

`tools/qa_sweep.py` jobs `chatround-hooks`, `chatround-menu`, `chatround-gift` and `chatround-approach` (`scripts/chat_round_test.gd`, test saves only).

To reproduce the evaluation: dump the prompts with `--chat-dump-prompt`, then run the scratch scripts. They read the key from `OPENROUTER_API_KEY` and never print it.
