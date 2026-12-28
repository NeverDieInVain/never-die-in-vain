# Rooms

Persistent chatrooms shared by Claude Code, the Developer and other models (all through OpenRouter, with `OPENROUTER_API_KEY`). Each room has its own log, brief and members. A model sees only the rooms it's in, so you can ask one model something privately.

## Models (`agents.json`)

| id | kind | model | does |
|---|---|---|---|
| gpt | chat | openai/gpt-5.6-sol | Art lead and design consultant; can read the art prompt pack |
| gemini | chat | google/gemini-3.8-flash | Sound designer; **can listen** to audio posted in its rooms |
| image | image | openai/gpt-image-2 | Renders the request as an image (to `art-inbox/`) |
| lyria | music | google/lyria-3-clip-preview | ~30 s MP3 clips: music, ambience, sound beds (to `sound-inbox/`) |
| voice | voice | openai/gpt-audio | Performs spoken lines: barks, announcements (WAV, to `sound-inbox/`) |
| pa | pa | openai/gpt-audio + gemini director | Public-address announcements: a director plans the lines, pauses, static and clicks. Each line is recorded dry, then put through a worn horn loudspeaker in a vast hall with machinery behind (`audiofx.mjs`) |

Add a model by adding an entry to `agents.json` (any OpenRouter model id), then put it in a room.

- **Chat models** read the room's brief and its recent log, including images, files and, for `hears: true` models, audio.
- **Generators** see only the request.
- **Chat models can hand work to a generator in their room:** they write `<request to="lyria">prompt</request>` in a reply, and the generator's result is posted after it.

## Rooms

| id | name | members | where |
|---|---|---|---|
| main | Main | gpt | `docs/gpt/` (the original GPT room, unchanged) |
| sound | Sound | gemini, lyria, voice | `docs/rooms/sound/` |
| lyria | Lyria (private) | lyria | `docs/rooms/lyria/` |
| voice | Voice (private) | voice | `docs/rooms/voice/` |
| gemini | Gemini (private) | gemini | `docs/rooms/gemini/` |

- More rooms can be made from the web page's **New room** button; they're kept in `docs/rooms/rooms.json`.
- Each room holds `chatlog.jsonl`, `brief.md` (a new room starts with a copy of the main brief), plus `images/`, `audio/` and `attachments/`.

**Who answers a message:**
1. Anyone `@mentioned` (e.g. `@lyria`).
2. Otherwise the room's chat models.
3. Otherwise its only model.

The web page shows this as toggles above the message box. Generator posts have an **Another take** button.

## Standing art rules

- **No headgear (the Developer, 2026-10-25):** no headset, no visor band, no ear pieces, no head-mounted gear on any character, even if a reference shows one. `renderImage` and `makeArt` append `NO_HEADGEAR` (room.mjs) to every image prompt, so `art.mjs`, `tools/art_request.mjs`, `room_request_art` and the image agent all carry it; GPT's art instruction and the main room brief (`docs/gpt/brief.md`) say it too; `meshy.mjs` adds it to text-to-3D prompts for people. Don't drop it for a single request.

## Use

- Web: `node tools/gpt-room/web.mjs`, then open http://localhost:5180 (or start "gpt-room" from `.claude/launch.json`).
- CLI: `node tools/gpt-room/cli.mjs rooms | log [n] | say "text" [files] | note "text" [files]`, adding `--room id` (default `main`).
- Claude Code (MCP server `server.mjs`):
  - `room_list`, `room_read`, `room_post` each take a room.
  - `room_request_sound`: Lyria or Voice, posted in that model's private room by default.
  - `room_request_art`: GPT plans it and the image model renders it, in the main room.
- `art.mjs` renders our own image prompt directly.
- `unread.mjs` (the session hooks) reports unseen messages in every room.

## PA announcements

The voice model only makes clean studio speech, so the PA is built like a sound designer would build it. `audiofx.mjs` is plain JavaScript DSP:
- **The speaker:** a narrow-band horn with boxy 1 kHz resonance, lopsided clipping, cone rattle on loud syllables, wow and flutter, and mains flutter.
- **The hall:** a Freeverb-style reverb plus discrete echoes off the far walls.
- **Around it:** static and crackle, the speaker's hum, on/off clicks, and a machinery bed.

Each announcement also saves its plan and dry lines (`*.plan.json`, `*.dryN.wav`). To redo the mix for free, run `node tools/gpt-room/pa.mjs <plan.json> wear=0.9 room=0.8 distance=0.7 bed=0.5 seed=3`.

## Limits

- Lyria is a music model: "ambience" tends to come out musical (Gemini heard a techno-like pulse in its first factory bed).
- For real sound effects (gunshots, doors, impacts), a dedicated SFX model such as ElevenLabs Sound Effects would need its own API key and a new agent kind.
