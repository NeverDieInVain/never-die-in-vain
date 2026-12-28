# Voice prompting (ElevenLabs): how and why

**Read this before recording any voice line.** Written 2026-11-19, after the Developer compared our in-game takes with the same voices on the ElevenLabs site: the site was "top quality", ours "total garbage" (slow, hammy, the Troll 2 "they're eating me" read). Re-prompted the new way, their verdict was "so much better now".

## The rules

1. **Model: `eleven_v4`** (or `eleven_v4_turbo`), not `eleven_v3`. v4 is ElevenLabs' newer model ("fastest and most emotive", better at following tags). Everything in the game up to now was recorded on v3, which "requires more prompt engineering".
2. **The real Japanese, as written.** Kanji and kana with the line's own punctuation. Never respell the whole line in kana, and never add commas a native speaker wouldn't: every extra comma is a pause, so the takes came out up to 40% slower. Use kana only for a single word the model misreads (他に → ほかに).
3. **Zero or one tag** (two at most), before the line. Not stacks of five or six, and not tags scattered inside the line.
4. **Stability about 0.5,** not 0. Stability 0 is the most unpredictable setting and pushed the acting into melodrama.
5. **One emotion per line.** Don't ask for hyperventilating, then speaking, then screaming in one take; if a beat needs to escalate, make it two lines.
6. **End clean.** A single ！. No dash tails (——) and no "…" pauses in a shouted line.
7. **Grief:** scream the name, then a sharp reaction: `[screaming] エース！くそっ、てめえら！`.
8. **No drawn-out NOOO.** A line that ends in a long scream (うわあああッ——, "NOOOO—") ends on the words before it: the scream is cut out entirely (`python tools/voice/chomp.py <wav>`). The Developer 2026-11-19: "clip the NOO entirely… the get back is fine". Long screams are generic sound effects, not voice lines.
9. **No wordless lines.** A line that is only screams or noises (ぎゃああああッ——, ぎゃあ…ごぼっ) isn't recorded as voice: the Developer 2026-11-19, "AAAA isnt real voice lines so the voice acting is sub par as a result, everything else id say is pretty good". Generic scream SFX cover them; `tools/voice/suite_to_pool.mjs` skips them (the map's alt plays, or nothing). Short real words stay (ああ "yeah", あーあ "oh man", いや "no").

10. **Restraint: loud only when it's earned.** `[shouting]` / `[screaming]` / `[panicked]` only when someone is dying, being eaten or breached, self-destructing, or a mate was just lost. Orders, contacts, kills, acks and banter get `[tense]` or no tag, with one ！ at most (the Developer 2026-11-19: "you need to be MUCH more conservative with which lines get urgent, because now the v4 REALLY acts it"). The rule is code: `tools/voice/v4_text.mjs` (`LOUD_CATS`, `loudLine`). The loud examples below are for those moments only. **Tag by WHEN the line plays, not by its words:** the mission phase, its trigger, who's in danger. The Developer 2026-11-19, once v4 sounded right: the only issue left is a wrong tag, "we start a mission and 01 is yelling and screaming at everyone". When in doubt, calmer.
11. **No speed-up on v4.** No `pace` / `max_gap` / atempo on a v4 take (the Developer: "your recordings often now sound a little fast"); `lines.mjs` ignores them on a v4 sheet.

## Designing a new voice (ElevenLabs Voice Design)

The ElevenLabs guide (elevenlabs.io/docs/eleven-creative/voices/voice-design, prompting guide) in short:
- **Format:** `Native <Language>, <variant>. <Gender>, <age range>. <Quality>.` then `Persona: <2-5 words>. Emotion: <2-3 adjectives>.` then 1-2 sentences on timbre, pacing and delivery.
- **Language and variant first,** so it doesn't drift. Don't write "accent" when you mean intonation (it shifts the dialect); no FX words ("radio", "echo", "phone": the game adds the radio itself).
- **Preview text** is the performance script: a full sentence or two that matches the description (a calm voice with an angry line comes out inconsistent).
- **Guidance scale** about 30-40%: higher follows the prompt harder but can cost audio quality on a niche voice.
- **Usage policy:** an under-18 age or violent wording (in the prompt or the preview) gets the request refused. Write adults (18-20 for a young voice) and keep the preview non-violent.
- **v4:** designed voices work on v4 but "may be less performative" than on older models: test one on combat lines before casting it.

**Proven (the Developer 2026-11-19, "producing excellent results"): the young anime protagonist,** saved as voice `oeW8QXYVFgY9U2pu4281`:
```
Native Japanese, standard Tokyo Japanese. Male, 18–20. Studio quality.
Persona: passionate, stubborn young hero. Emotion: determined, intense, defiant.
A light, youthful young-adult voice with a slightly husky, rough edge that strains and cracks when he raises his voice. Speaks fast and forceful, with clipped, emphatic phrasing and sharp breaths, full of burning resolve.
```
Preview text: `まだだ…！俺は絶対に諦めない。何度倒れたって、必ず立ち上がってみせる！` Guidance about 35%. (The first try, "Male, 15–17" with a soldier persona and a "wipe them out" preview, was refused.)

**The designed male pilot set (the Developer 2026-11-19), in the order made:**

| # | Archetype | Voice id | Range takes |
|---|---|---|---|
| 1 | Young anime protagonist (passionate, stubborn hero) | `oeW8QXYVFgY9U2pu4281` | `voice/auditions/hero_voice_2026-11-19` |
| 2 | Older veteran (seasoned squadron pilot, steady, dry humour) | `uWzoWo6qcYDspZ7IX8Jo` | `voice/auditions/pilot_range_2026-11-19/uWzoWo6qcYDspZ7IX8Jo` |
| 3 | Cocky hotshot (brash, playful, overconfident) | `y4svzClhzUybjr3l9SuK` | `voice/auditions/pilot_range_2026-11-19/y4svzClhzUybjr3l9SuK` |
| 4 | Moody lone wolf (aloof, brooding, cold) | `enZlUQQpQDaRLXJDkEzr` | `voice/auditions/pilot_range_2026-11-19/enZlUQQpQDaRLXJDkEzr` |
| 5 | Old grizzled veteran (52-60, gruff, weary, iron orders) | `XwefzmnbGUtBfhGSXXzj` | `voice/auditions/pilot_range_2026-11-19/XwefzmnbGUtBfhGSXXzj` |
| 6 | Larger-than-life action hero (booming, triumphant) | `Sefr2dtrMQiYmgsxtWsu` | `voice/auditions/pilot_range_2026-11-19/Sefr2dtrMQiYmgsxtWsu` |
| 7 | Shy rookie (timid, stammering, earnest) | `c3Bt1gBAi085ZdlIM0Tg` | `voice/auditions/pilot_range_2026-11-19/c3Bt1gBAi085ZdlIM0Tg` |
| 8 | Cold, reserved strategist (light, glassy tenor) | `MkVUHq7GCNC5aVPTLmrl` | `voice/auditions/pilot_range_2026-11-19/MkVUHq7GCNC5aVPTLmrl` |

Prompts for 2-5 (same format; guidance 35 / 30 / 35 / 35%):
```
Native Japanese, standard Tokyo Japanese. Male, 28–35. Studio quality.
Persona: seasoned squadron pilot. Emotion: steady, focused, quietly confident.
A mid-low, slightly gravelly voice with a calm, controlled delivery and a dry edge of humour. Speaks at a brisk, natural pace with clear, clipped phrasing, firm and level even under pressure, only rising in volume when it really matters.
```
Preview: `全機、落ち着け。俺の後ろについてこい。焦るな、ひとつずつ片付ければいい。帰ったら一杯おごってやる。`
```
Native Japanese, standard Tokyo Japanese. Male, 20–24. Studio quality.
Persona: cocky hotshot pilot. Emotion: brash, playful, overconfident.
A bright, energetic young-adult voice with a smug, teasing grin in it and a slight nasal edge. Speaks quickly and loosely, with a casual swagger, drawn-out vowels when he's showing off and quick bursts of laughter in his tone.
```
Preview: `へっ、見てたか？今の、完璧だったろ。撃墜数なら俺がトップだ。悔しかったら追いついてみな！`
```
Native Japanese, standard Tokyo Japanese. Male, 22–27. Studio quality.
Persona: aloof lone-wolf pilot. Emotion: brooding, cool, guarded.
A low, smooth voice with a slightly breathy, tired texture and a cold, detached edge. Speaks quietly and unhurriedly, with short, clipped sentences, long pauses and a hint of quiet contempt, but sharp and precise when it counts.
```
Preview: `…別に、お前らに期待なんかしてない。足を引っ張るなよ。俺は俺のやり方でやる。`
```
Native Japanese, standard Tokyo Japanese. Male, 52–60. Studio quality.
Persona: grizzled old veteran pilot. Emotion: weary, gruff, unshakeable.
A deep, rough, gravelly voice worn down by years of smoke and shouting, with a low rumble and a slight rasp. Speaks slowly and deliberately, in few words, with heavy pauses and a dry, world-weary calm, but his voice turns hard as iron when he gives an order.
```
Preview: `…慌てるな、若いの。俺はこの空で二十年飛んできた。生き残りたけりゃ、俺の言うことを聞け。` (guidance 35%)
```
Native Japanese, standard Tokyo Japanese. Male, 35–45. Studio quality.
Persona: legendary larger-than-life hero. Emotion: triumphant, booming, fearless.
A huge, deep, resonant voice with a broad chest and a powerful, ringing tone, full of warmth and unshakeable confidence. Speaks loudly and boldly with grand, theatrical emphasis and big hearty laughter in his tone, every line delivered like a rallying cry that lifts everyone around him.
```
Preview: `はっはっは！もう大丈夫だ、なぜって？私が来た！さあ皆、顔を上げろ。希望はまだここにある！` (guidance 30%)
```
Native Japanese, standard Tokyo Japanese. Male, 18–21. Studio quality.
Persona: shy, timid rookie pilot. Emotion: nervous, hesitant, earnest.
A soft, light, slightly breathy young-adult voice that wavers and goes thin when he's unsure. Speaks quietly and a little too fast, with small stammers, trailing sentences and apologetic phrasing, but with a sincere warmth and a quiet determination underneath.
```
Preview: `あ、あの…すみません、僕なんかで本当に大丈夫でしょうか…。で、でも、足は引っ張りません。精一杯、頑張ります！` (guidance 35%)
```
Native Japanese, standard Tokyo Japanese. Male, 30–38. Studio quality.
Persona: cold, reserved tactical strategist. Emotion: composed, analytical, detached.
A light, high, clean tenor voice, thin and glassy with a crisp, slightly nasal edge and no warmth or rasp at all. Speaks softly, evenly and precisely at a measured pace, every consonant sharp and exact, never raising his voice; even bad news comes out flat and quiet.
```
Preview: `状況を整理する。敵の主力は北東の谷、正面の群れは陽動だ。慌てる必要はない。感情は判断を鈍らせるだけだ。各機、補給と残弾を確認しろ。三十秒後に右へ回り込み、側面から叩く。全機、私の指示通りに動け。それが、最も生存率の高い選択だ。`

(Voice 8's first design, a cool mid-pitched voice `k1I2K0Fgr7NhKkhLBBRf`, sounded "too similar to the others": vary the TIMBRE across a set, not just the persona. Preview 3 of the tenor redesign was picked.)

**The designed female pilot set (2026-11-19, made through the API, preview 1 of 3 saved; collection "TSF Pilots Female"):**

| # | Archetype | Voice id | Range takes |
|---|---|---|---|
| 1 | Tomboy ace (husky, raspy, brash) | `9YsyqQx5zoEFhq83Sban` | `voice/auditions/pilot_range_female_2026-11-19/1_tomboy` |
| 2 | Ice-queen elite (deep velvety low, cold) | `YYZhcUmJjYmI2hhmQTWN` | `voice/auditions/pilot_range_female_2026-11-19/2_icequeen` |
| 3 | Bubbly rookie (bright, high, sparkly) | `ZDJLhimxzswM9TgqvUqC` | `voice/auditions/pilot_range_female_2026-11-19/3_genki` |
| 4 | Gentle older sister (warm, round, breathy mid) | `qYtm4GxEJzudxdpTYdNv` | `voice/auditions/pilot_range_female_2026-11-19/4_gentle` |
| 5 | Commanding mature senior (very low contralto, smoky, slow drawl) | `E89SHQWm9XnLbmtsxGAC` | `voice/auditions/pilot_range_female_2026-11-19/5_mommy_v2` |
| 6 | Warm-hearted big sister (bright warm mid-high, hearty laugh) | `tNsTzZClNRJASYKTHyjC` | `voice/auditions/pilot_range_female_2026-11-19/6_bigsis` |
| 7 | Stern senior officer (crisp, firm, dry mid-low) | `YERkhZS0S16O0SCy9q1X` | `voice/auditions/pilot_range_female_2026-11-19/7_stern` |
| 8 | Tsundere rookie (sharp, slightly high, bratty) | `WaIXrerMbKM4KIad4FSN` | `voice/auditions/pilot_range_female_2026-11-19/8_tsundere` |

```
Native Japanese, standard Tokyo Japanese. Female, 19–23. Studio quality.
Persona: tomboyish ace pilot. Emotion: brash, energetic, confident.
A low, husky, slightly raspy young woman's voice with a rough, boyish edge. Speaks fast and bluntly with casual, punchy phrasing and a cocky grin in her tone, loud and direct.
```
Preview: `へへっ、見た？今の着地、完璧だったでしょ。あたしに任せとけば大丈夫だって。ほら、ぼーっとしてないで、さっさと行くよ！遅れたら置いてくからね。帰ったら、みんなでラーメン食べに行こう！もちろん、一番多く落とした人のおごりだよ！`
```
Native Japanese, standard Tokyo Japanese. Female, 26–32. Studio quality.
Persona: cool, aloof elite pilot. Emotion: composed, cold, self-assured.
A deep, smooth, velvety low female voice, dark and rich with a calm, cool weight. Speaks slowly and deliberately in a quiet, controlled tone, elegant and precise, with a faint note of disdain.
```
Preview: `慌てる必要はないわ。状況は把握している。あなたたちは私の後ろについてきなさい。余計な動きはしないこと。それだけで、全員生きて帰れる。…期待はしていないけれど、せいぜい足を引っ張らないでちょうだい。話は以上よ。各自、持ち場に戻りなさい。`
```
Native Japanese, standard Tokyo Japanese. Female, 18–21. Studio quality.
Persona: bubbly, upbeat rookie pilot. Emotion: cheerful, excitable, sincere.
A bright, high, clear and sparkly young woman's voice, light and bouncy with a sweet, lively tone. Speaks quickly with rising, enthusiastic intonation and lots of energy, warm and friendly.
```
Preview: `おはようございます！今日もよろしくお願いします！わぁ、空がすっごく綺麗ですね！私、まだ新人ですけど、精一杯がんばります！みんなで一緒に帰って、食堂のプリン、絶対に食べましょうね！約束ですよ！えへへ、楽しみだなあ！`
```
Native Japanese, standard Tokyo Japanese. Female, 30–38. Studio quality.
Persona: gentle, caring older-sister pilot. Emotion: warm, soothing, steady.
A soft, warm, rounded mid-pitched voice with a slightly breathy, mellow texture and a kind smile in it. Speaks calmly and unhurriedly, with gentle, reassuring phrasing that makes everyone around her feel safe.
```
Preview: `大丈夫、落ち着いて。ゆっくり息を吸って、吐いて。あなたは一人じゃないわ。私がちゃんと見ているから。怖いのは当たり前よ。それでも飛べるあなたは、とても強い。さあ、一緒に帰りましょう。温かいお茶を淹れてあげる。`

```
Native Japanese, standard Tokyo Japanese. Female, 38–45. Studio quality.
Persona: commanding, self-assured senior pilot. Emotion: languid, teasing, utterly in control.
A very low, deep contralto voice, dark, husky and smoky with a velvety purr at the bottom of her range. Speaks very slowly in a lazy, drawn-out drawl, quiet and intimate, savouring each word with an amused, knowing calm and unhurried authority.
```
Preview: `あらあら、そんなに緊張しなくていいのよ。ほら、こっちを見なさい。あなたたちは、私の言う通りに動けばいいの。いい子ね。ちゃんとできたら、帰ってからたっぷり褒めてあげる。さあ、行きましょうか。私から離れないでね。`
```
Native Japanese, standard Tokyo Japanese. Female, 27–33. Studio quality.
Persona: kind, big-hearted big-sister pilot. Emotion: cheerful, warm, encouraging.
A bright, clear, warm mid-high voice with a lively, open tone and a ready laugh in it. Speaks at a brisk, natural pace with hearty, upbeat phrasing, full of affection and easy confidence that lifts everyone's spirits.
```
Preview: `よーし、みんなお疲れさま！今日もよく頑張ったね！ほら、そんな顔しないの。失敗なんて誰にでもあるんだから。お姉さんがちゃんと見ててあげる。明日はもっと上手くいくよ！さあ、今夜は私がおごるから、みんなで美味しいもの食べに行こう！`
```
Native Japanese, standard Tokyo Japanese. Female, 42–50. Studio quality.
Persona: strict, no-nonsense senior officer. Emotion: stern, firm, disciplined.
A crisp, firm mid-low voice with a hard, dry edge and clear, sharp diction, no softness or breathiness. Speaks in short, clipped sentences at a steady pace, each word exact and final, with an unbending, demanding tone.
```
Preview: `整列。私語は慎め。昨日の訓練は全員不合格だ。言い訳は聞かない。規律を守れない者に、機体を任せるつもりはない。いいか、戦場では一つの判断ミスが仲間を殺す。理解したなら、返事をしろ。声が小さい。もう一度だ。`
```
Native Japanese, standard Tokyo Japanese. Female, 18–21. Studio quality.
Persona: proud, prickly tsundere rookie pilot. Emotion: huffy, flustered, defiant.
A sharp, clear, slightly high young woman's voice with a bratty, pouting edge. Speaks quickly with snappy, indignant phrasing and sudden flustered rushes, sulky and proud, trying hard to hide that she actually cares.
```
Preview: `べ、別にあんたのために援護したわけじゃないんだからね！たまたま近くにいただけよ！…な、何ニヤニヤしてるのよ。勘違いしないでよね。次はちゃんと自分で何とかしなさいよ。…でも、まあ、無事でよかったけど。ふんっ！`

(Female 5's first design, `vCpYSwylWf4Xj7QMVz5z`, came out "almost no different from big sis": pushing the timbre to "very low, deep contralto" and a slow drawl separated them, ~167 Hz vs big sis ~300 Hz. Pick previews by measured pitch when the brief is about range.)

**Designing by API** (voice 8 was made this way): `POST /v1/text-to-voice/design` with `voice_description`, `text` (the preview: **at least 100 characters**) and `model_id` `eleven_ttv_v3` gives 3 previews (`generated_voice_id` + audio); `POST /v1/text-to-voice` with `voice_name`, `voice_description`, `generated_voice_id` saves one. `GET /v1/voices/collections` and `GET /v2/voices?collection_id=` list the Developer's collections (TSF Pilots Male, Dev Approved Voice Actors). `POST /v1/voices/collections/{collection_id}/voice/{voice_id}` adds a voice to one (one call per voice). Voices Claude designs go in **Claude Actors** (`D61pslg2CPVGnWZdokky`), named `Claude Actors - <role> (<timbre>, <age>)` (the Developer 2026-11-21).

## Gotchas found on v4

- **Don't pick takes by low pitch:** it picks flat reads. A deep designed voice sits about an octave higher on v4 than in its design preview; v3 keeps it low but hardly performs (HALBERD-1, 2026-12-13: "so patheticly flat"). For a macho shout: v4, `[shouting]`, key words in CAPITALS, and compare how far the pitch moves (8-16 semitones against 4-6).
- **A stray "null" / ナル / "no" about 0.3 s in, on every take:** not v4, our own `lines.mjs`. Its `--tag` option, when absent, sent the word "null" in front of the line and dropped the line's own tag (in the tool 2026-12-12 to 13, fixed). It was in discarded takes only: all 866 clips committed in that time were word-checked, none has it. A stray syllable at the front of every take means: look at the text being sent, before re-rolling or trimming.
- **`[urgent]` produced an alarm BEEP** at the start of a line: v4 can render tags as sound effects. Use voice-only tags (`[shouting]`, `[tense]`, `[screaming]`).
- **A trailing ッ！！ (e.g. 出ていけッ！！)** made the voice add a "he he / ha ha" after the word. End on a plain ！.
- **`[shouting]` works but is subtle;** `[screaming]` pushes harder. Sound tags (`[sighs]`, `[laughs]`) are where stray yawns and smug chuckles came from: avoid them.
- **Stretched vowels:** v4 handles a short いやああああっ！ far better than v3 did, but a name or real words still act better than a bare "nooo".
- **Speed:** the `speed` setting had no audible effect on v4 in our test. Pace comes from the text and the tag.

## Examples (pasteable)

| Moment | Prompt | English |
|---|---|---|
| Contact | `[shouting] コンタクト！目標、正面！` | Contact! Targets dead ahead! |
| Kill | `[shouting] 一体撃破！次！` | One down! Next! |
| Hit | `[shouting] 被弾した！まだ飛べる！` | I'm hit! I can still fly! |
| Reload | `[tense] リロード！援護頼む！` | Reloading! Cover me! |
| On me | `[panicked] 取り付かれた！誰か撃ち落として！` | They're on me! Someone shoot them off! |
| Fury | `[screaming] この国から出ていけ！` | Get out of our country! |
| Grief | `[screaming] やめろ！てめえら、全員ぶっ殺してやる！` | NO! You bastards, I'll kill every last one of you! |
| Ack | `タカ・ツー、了解！` | Taka-Two, roger! |

## What the old prompts looked like (don't)

`[screaming at the top of their lungs] [hysterical] [terrified] [breathless] [fast] [sobbing] やだやだやだっ！ [hyperventilating] 外に、外にぃっ！ [shrieking] いやぁぁぁっ——` on v3, stability 0: eight tags, three emotions, a stretched ending.

Tests behind this: `voice/auditions/speed_test_2026-11-19`, `model_test_2026-11-19`, `chinyaku_2026-11-19` (the Developer's site pick, Chinyaku `eymz1ANTJnON6eFsgi2l`).

**Status (2026-11-19):** nothing in the game has been re-recorded this way yet; the Developer decides the plan. Gemini acting scores are on hold (it marked normal anime delivery down as "melodrama").
