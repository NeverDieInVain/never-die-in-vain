// Records a clean (non-radio) voice line with ElevenLabs v3: trims and normalises only.
// For in-room dialogue such as the briefing. Usage:
//   node tools/voice/line.mjs <out.wav> <voice name> "<text with v3 tags>" [seed]
// v3 only takes direction from audio tags inside the text; stability 0 ("creative").
// The character's voice sheet (data/voice_sheets.json, docs/voice_consistency.md): VOICE_SHEET=<id>, else the one
// sheet that uses this voice. With a sheet: its locked settings (STABILITY still overrides, clamped to the
// tier's band) and descriptor, and the drift check vs its clean print (a take that slipped is re-rolled).

import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { pcm16ToFloat, trim, writeWav, normalise } from '../gpt-room/audiofx.mjs';
import { closeDriftCheck, keepConsistent, modelOf, sheetIdForVoice, tierOf, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const [out, voiceName, text, seedArg] = process.argv.slice(2);
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const list = await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json();
const voice = list.voices.find((v) => v.name.toLowerCase().startsWith(voiceName.toLowerCase()));
if (!voice) throw new Error(`no voice ${voiceName}`);
const sheetId = process.env.VOICE_SHEET ?? sheetIdForVoice(voice.name);
const tier = tierOf(text);
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
const t = await keepConsistent({
  sheetId, tier, domain: 'clean', out, label: `line ${out}`,
  make: async (k) => {
    // STABILITY=0.5: a steadier read
    const settings = sheetId ? voiceSettings(sheetId, tier, {}) : { stability: Number(process.env.STABILITY ?? 0.0), similarity_boost: 0.7 };
    const body = { text: sheetId ? withDescriptor(sheetId, text) : text, model_id: sheetId ? modelOf(sheetId) : 'eleven_v3', voice_settings: settings };
    if (seedArg !== undefined) body.seed = Number(seedArg);
    if (k) body.seed = seedOf(`${seedArg ?? text}~d${k}`);  // (a drift re-roll: a fresh seed)
    if (process.env.VOICE_LANG) body.language_code = process.env.VOICE_LANG;  // VOICE_LANG=ja: katakana Engrish read as Japanese, not anglicised
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    return { x: normalise(trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer()))), 0.9) };
  },
});
closeDriftCheck();
writeFileSync(out, writeWav(t.x));
console.log(`wrote ${out} (${(t.x.length / 24000).toFixed(2)} s, voice ${voice.name}${sheetId ? `, sheet ${sheetId}` : ''})`);
