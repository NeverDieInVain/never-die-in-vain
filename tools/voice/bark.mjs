// Records a radio bark with ElevenLabs v3 at its most expressive, then puts it through the
// radio (vox) treatment. Usage:
//   node tools/voice/bark.mjs <out.wav> <voice name> "<text with v3 tags>" [wear 0..1] [seed]
// v3 only takes direction from audio tags inside the text ([shouting], [panicked]...);
// stability 0 ("creative") stops it reading lines calmly.
// The character's voice sheet (data/voice_sheets.json, docs/voice_consistency.md): VOICE_SHEET=<id>, else the
// one sheet that uses this voice. With a sheet: its locked settings and descriptor, and the drift check (a take
// that slipped out of the character's performance is re-rolled with a fresh ElevenLabs seed).

import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { pcm16ToFloat, trim, vox, writeWav, normalise } from '../gpt-room/audiofx.mjs';
import { closeDriftCheck, keepConsistent, modelOf, sheetIdForVoice, tierOf, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const [out, voiceName, text, wearArg, seedArg] = process.argv.slice(2);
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
  sheetId, tier, domain: 'radio', out, label: `bark ${out}`,
  make: async (k) => {
    const body = { text: sheetId ? withDescriptor(sheetId, text) : text, model_id: sheetId ? modelOf(sheetId) : 'eleven_v3', voice_settings: sheetId ? voiceSettings(sheetId, tier, {}, '') : { stability: 0.0, similarity_boost: 0.7 } };
    if (k) body.seed = seedOf(`${text}~d${k}`);  // (a drift re-roll: a fresh seed)
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    const dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
    return { x: normalise(vox(dry, { wear: Number(wearArg ?? 0.7), hiss: 0.6, seed: Number(seedArg ?? 7) }), 0.95) };
  },
});
closeDriftCheck();
writeFileSync(out, writeWav(t.x));
console.log(`wrote ${out} (${(t.x.length / 24000).toFixed(2)} s, voice ${voice.name}${sheetId ? `, sheet ${sheetId}` : ''})`);
