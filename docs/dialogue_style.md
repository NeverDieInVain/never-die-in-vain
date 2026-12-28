# Dialogue style: write it the way people talk

The Developer, 2026-10-23: "script writing often ends up weirdly clipped, notable in the briefing sessions:
'Taka Flight. A laser hunt. Two groups. No refills. Your job.' It's very unnatural and non-human sounding."

That clipped style came from us, the helpers writing the scripts, not from a runtime model. The modular
sortie briefings (Col. Kuze's LASERJAGD, REFUGEE EXTRACTION and SEARCH AND DESTROY pieces) were written as
strings of two- and three-word sentences, in Japanese and English alike, and the speakers' tags asked for
`[curt]` reads. Kurenai's chat persona also told the model she was "clipped". This page sets the rules
for every helper who writes lines from now on. The before/after record is in docs/briefing_rewrite_1023.md.

## The rule

Write full, natural sentences, joined with the connecting words people actually use (and, but, so,
because, which, when, if, though). Keep things short by saying less, not by chopping the grammar out of
what you do say. Read every line aloud in your head as the character: if it sounds like a telegram, a
slide bullet or a machine reading a list, rewrite it.

- **Briefings, lounge talk, debriefs and non-urgent radio must flow.** That covers situation updates,
  orders explained, "you're cleared", the satellite fix, the debrief grade lines and the wing's small talk.
- **Urgent combat barks may be short**: "Break left!", "Tank-class on Two!", "Contact front!" are how
  people really shout under fire. Even then, use real phrases, not keyword strings.
- **Brevity in content.** A line can be short because there's little to say ("That's all. Go." is fine
  as a sign-off). It can't be short because the articles, verbs and connectives have been dropped.
- **One thought per sentence, two or three sentences per line**, joined so the listener hears how the
  facts relate (this, *so* that; this, *but* that). A modular piece has to stand on its own, because the
  sortie generator can put any piece after any other.
- **Keep every fact.** A rewrite must still carry each number, place and order the old line carried.

## Each speaker's voice

| Speaker | Voice | Sounds like |
|---|---|---|
| Col. Kuze (HQ) | formal, cold and grave; never raises his voice | "The Nakamura Line is quiet for now, but the seismic sensors are picking up movement and the army is waiting for what's coming. You go over their heads, and you don't stop." |
| Capt. Kurenai (KU) | measured, dry and protective, with a little teasing | "Here are today's rules: I lead, and if my machine is badly damaged, I'll order a withdrawal. When I do, every one of you comes home with me. No arguments." |
| CP | clipped and professional, but grammatical | "You're cleared to launch. It's thirteen kilometres to the line and NOE all the way, so don't waste your propellant." |
| The SL / the wing in combat | urgent, short and real | "They're on the road, cut them off before the trucks!" |

Clipped-professional for CP means radio economy ("Copy, withdrawal approved."), not keyword strings
("Withdrawal. Approved. Home.").

## Bad and good

| Bad (clipped) | Good (natural) |
|---|---|
| Taka Flight. A Laserjagd. The target: the Laser-class wave up north. You're the ones who kill it. | Taka Flight, your orders are a Laserjagd against the Laser-class wave to the north, and it's yours to destroy. |
| Past the line is their country. One advance wave. Punch through it. Don't stop to fight it. | Past the line, it's their country. There's one advance wave in your way: punch straight through it, and don't stop to fight. |
| No resupply. One tank, one load. When it's gone, you withdraw: your flight leader makes that call. | There's no resupply: you have one tank of propellant and one load of ammunition. When that runs out, you withdraw, and your flight leader makes that call. |
| The BETA come from one direction. In waves, then without stopping. The Destroyer-class will go for the road. | The BETA come from one direction, in waves at first and then without stopping, and the Destroyer-class will go for the road. |
| Two groups got through, each of company strength. | Two groups got through, each of them about company strength. |
| Advance waves ahead. Minimum engagement. Punch through and keep moving. | There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving. |
| Today's rules. I lead. If my machine gets badly hurt... | Here are today's rules: I lead, and if my machine is badly damaged... |
| Seismic has movement to the north. Expect a light probe. Probes are the army's job. | Seismic sensors are picking up movement to the north, so expect a light probe. Probes are the army's job, though. |

Small things that make English sound translated: "the seismic" on its own (say the seismic readings or
sensors), "call the recall" (order a withdrawal), a colon where a person would say "so" or "because",
and a string of noun phrases with no verb.

## Japanese

The Japanese is what's spoken; the English is the subtitle, and both must say the same thing. Japanese
military speech can be terse and noun-ending, which is natural when it's radio traffic ("弾着まで三十秒。"),
but a briefing should still join its sentences with から, が, ので, ～て and so on. Avoid a chain of
bare noun phrases ("ナカムラが落ちてから陸軍が掘った、谷の出口を塞ぐ四キロの塹壕。"); give it a subject
and a verb. Where the Japanese of a radio line already reads naturally, fix only its English (no new
take needed).

## Variety for modular lines

A modular briefing is heard again and again. Each piece now has a second wording (`<id>_v2`, openers
and closes a third, `_v3`) with the same facts in other words; scripts/sortie_gen.gd `_brief_variants`
picks one per step from the roll's seed, and a flight-named opener has a take per flight
(`sj_b_open_v2_hayate`). Add variants the same way: give a new piece at least one `_v2`.

## Process for new scripts

1. Write the whole script first, in the speaker's voice, in full sentences.
2. Run a GPT "human speech" pass on it (OpenRouter, or the gpt-room): ask which lines a native speaker
   would not say, adopt the good suggestions, and edit for accuracy and the setting rules (1998, before
   Kyoto falls; never "nest": a Laser-class group or wave, a Hive; nothing later; an unofficial fan game).
3. Record per docs/voices.md: one continuous take per session where that's the process, then split;
   QC every piece (tools/voice/onetake_pieceqc.mjs, tools/voice/clip_qc.mjs) and re-roll failures.
4. Tags: don't ask for `[curt]` or `[clipped]` on a briefing; `[measured]`, `[stern]`, `[grim]` give a cold
   read without chopping it.
5. Runtime prompts (data/characters.json, scripts/char_chat.gd, romance_gen.gd): never ask a model for
   terse or clipped speech. The shared RULES now ask for natural sentences with connecting words.

## Kana readings ("say") and the two-words-at-a-time delivery

The Developer 2026-10-25 (#8, LASERJAGD): "this 2 word at a time voice acting problem ... 'I TALK, like this, very
stilted, not sure, why'". The script was fine; the TTS text wasn't. 235 "say" readings had a comma after nearly every
word (`こうげきたい、しんにゅう、たにごと、やきはらう！`), put there to show eleven_v3 where the kana words break. v3
treats each comma as a phrase end: it pauses and resets its intonation, and lines.mjs's `max_gap` squeeze then packs
the fragments tight. Two words, a gap, two words, worst on the hurried lines (the ones with `pace` / `max_gap`).

- A "say" keeps the "ja"'s punctuation: at most one comma the script doesn't have (tools/voice/gap_check.py, the QA
  sweep's audit_voice_gaps, fails a line with two or more).
- Prefer kanji where the reading is safe; use kana only for the word that's misread (a name, a number, 着剣). A long
  all-kana sentence with no breaks is misparsed too (`またはいいろ`), and a kana は is read as the particle (げきは ->
  "gekiwa"): keep 撃破 in kanji.
- clip_qc.mjs / pilotgen_qc.mjs now reject "stilted, choppy phrasing"; the audit also fails a radio take with an
  internal silence over 1.5 s (a line that pauses on purpose: "…", "——", or `"gap_ok": true`).
