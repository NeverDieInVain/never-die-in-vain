# Pilot voices (ElevenLabs)

The wing's pilots speak with 16 voices made for this game with ElevenLabs Voice Design. They are nobody's cloned voice. This page lists their IDs, and what you can do with them from another account.

You only need this to record **new** lines. Everything already recorded is in the asset zips (`audio/pilots/`), and the game plays it without an ElevenLabs account.

## The 16 voices

| Key | Name on ElevenLabs | Character | Voice ID | Player can pick it |
|---|---|---|---|---|
| `tsf_m1` | Japanese Male TSF Pilot 1 | Young anime protagonist | `oeW8QXYVFgY9U2pu4281` | Yes |
| `tsf_m2` | Japanese Male TSF Pilot 2 | Older veteran, steady | `uWzoWo6qcYDspZ7IX8Jo` | Yes |
| `tsf_m3` | Japanese Male TSF Pilot 3 | Cocky hotshot | `y4svzClhzUybjr3l9SuK` | |
| `tsf_m4` | Japanese Male TSF Pilot 4 | Moody lone wolf | `enZlUQQpQDaRLXJDkEzr` | Yes |
| `tsf_m5` | Japanese Male TSF Pilot 5 | Old grizzled veteran | `XwefzmnbGUtBfhGSXXzj` | |
| `tsf_m6` | Japanese Male TSF Pilot 6 | Larger-than-life hero | `Sefr2dtrMQiYmgsxtWsu` | Yes |
| `tsf_m7` | Japanese Male TSF Pilot 7 | Shy rookie | `c3Bt1gBAi085ZdlIM0Tg` | |
| `tsf_m8` | Japanese Male TSF Pilot 8 | Cold strategist | `MkVUHq7GCNC5aVPTLmrl` | |
| `tsf_f1` | Japanese Female TSF Pilot 1 | Tomboy ace | `9YsyqQx5zoEFhq83Sban` | Yes |
| `tsf_f2` | Japanese Female TSF Pilot 2 | Ice-queen elite | `YYZhcUmJjYmI2hhmQTWN` | Yes |
| `tsf_f3` | Japanese Female TSF Pilot 3 | Bubbly rookie | `ZDJLhimxzswM9TgqvUqC` | |
| `tsf_f4` | Japanese Female TSF Pilot 4 | Gentle older sister | `qYtm4GxEJzudxdpTYdNv` | |
| `tsf_f5` | Japanese Female TSF Pilot 5 | Commanding senior | `E89SHQWm9XnLbmtsxGAC` | |
| `tsf_f6` | Japanese Female TSF Pilot 6 | Warm big sister | `tNsTzZClNRJASYKTHyjC` | |
| `tsf_f7` | Japanese Female TSF Pilot 7 | Stern senior officer | `YERkhZS0S16O0SCy9q1X` | |
| `tsf_f8` | Japanese Female TSF Pilot 8 | Tsundere rookie | `WaIXrerMbKM4KIad4FSN` | Yes |

All are recorded with the model `eleven_v4`, stability 0.5, similarity 0.75. New pilots draw only from these 16.

Story characters, CP and the army and fleet radio have their own voices: see [voices.md](../voices.md) and `data/voice_sheets.json`.

## Can another account use them?
**Not by ID alone.** The author wants others to be able to use these voices. On 2026-12-28 none of them was shared, and [ElevenLabs' help page](https://elevenlabs.io/docs/help-center/product/voices/my-voices/how-do-i-share-a-voice) said that Voice Design voices can only be shared with members of the same workspace. It said they can't be put in the Voice Library or shared by link. Check that page again, as the rule may change.

| Way | What you get |
|---|---|
| The author adds you to their ElevenLabs workspace and shares the voices with you | The same voices and the same IDs, so nothing in the project changes |
| Design them again on your own account | Similar voices, not identical ones, with new IDs |
| Keep the recorded lines and don't add any | The original voices, as they are now |

### Designing them again
1. Set `ELEVENLABS_API_KEY`.
2. Take the voice's description and preview text from [VOICE_PROMPTING.md](../VOICE_PROMPTING.md), under "Designing a new voice".
3. Run `node tools/voice/design.mjs preview <folder> "<description>" "<preview text>"` and listen to the previews.
4. Save the best one: `node tools/voice/design.mjs save <folder> <n> "<name>" "<description>"`.
5. Replace the old ID with the new one in `data/pilot_pool.json`, `data/voice_sheets.json` and `data/radio_lines.json`.

A redesigned voice won't match lines already recorded with the old one. Either record that pilot's whole set again (`node tools/voice/pilotgen.mjs plan` shows its size, and recording costs credits), or give the new voice its own key.

### If they are ever shared by link or in the library
`node tools/voice/add_shared_voice.mjs <public_owner_id> <voice_id> "<name>"` adds a shared voice to your account. It prints the voice's ID there: if that differs from the table, change it in the three files above.
