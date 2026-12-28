// Records the base PA announcements (data/pa_lines.json) that have no audio yet:
// Kurenai's voice (speakers.KU) or the line's "speaker", same ElevenLabs settings as the radio lines, then the
// PA chain (tools/gpt-room/audiofx.mjs paScene: a click on, the horn speaker, a modest room, a
// click off). Usage: node tools/voice/pa.mjs [--force] [id ...]  ->  audio/lounge/pa/<id>.wav

import { v4Text } from './v4_text.mjs';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { paScene, pcm16ToFloat, trim, writeWav } from '../gpt-room/audiofx.mjs';
import { closeDriftCheck, keepConsistent, modelOf, sheet, sheetIdFor, tierOf, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const FORCE = argv.includes('--force');
const ids = argv.filter((a) => !a.startsWith('--'));
const PA = JSON.parse(readFileSync(path.join(ROOT, 'data/pa_lines.json'), 'utf8'));
const RADIO = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
const OUT = path.join(ROOT, 'audio/lounge/pa');
mkdirSync(OUT, { recursive: true });
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
// Kurenai's voice by default; a line's "speaker" (a radio_lines.json speakers id, e.g. CP) picks
// that speaker's voice and its callsigns.voice_settings.
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
// The speaker's voice sheet (data/voice_sheets.json) is the authority: its voice and locked settings.
const voiceFor = (speaker) => {
  const sheetId = sheetIdFor(speaker ?? 'KU');
  const voiceName = sheet(sheetId)?.voice ?? RADIO.speakers[speaker ?? 'KU'].voice;
  const v = voices.find((x) => x.name.toLowerCase().startsWith(voiceName.toLowerCase()));
  if (!v) throw new Error(`no voice ${voiceName}`);
  const st = (RADIO.callsigns?.voice_settings ?? {})[voiceName] ?? {};
  return { voice: v, stability: st.stability ?? 0.0, sheetId };
};
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
// "Slightly roomy": a lighter horn than the hangar PA, a smaller room, no machinery bed.
const PLAN = { intro: ['click'], outro: ['click'], lines: [{ pause: 0.2, hang: 1.0 }], fx: { wear: 0.4, room: 0.3, distance: 0.3, bed: 0 } };

for (const l of PA.lines) {
  if (ids.length && !ids.includes(l.id)) continue;
  const out = path.join(OUT, `${l.id}.wav`);
  if (!FORCE && existsSync(out)) continue;
  const { voice, stability, sheetId } = voiceFor(l.speaker);
  const tier = tierOf(l.tags);
  // a v4 sheet: the docs/VOICE_PROMPTING.md text (one tag, the real Japanese), like lines.mjs
  const text = sheetId && modelOf(sheetId) === 'eleven_v4' ? v4Text(l.tags, l.ja, false) : withDescriptor(sheetId, `${l.tags ?? ''} ${l.say ?? l.ja}`.trim());
  const settings = sheetId ? voiceSettings(sheetId, tier, {}, '') : { stability, similarity_boost: 0.7 };
  // drift check vs the character's PA print (the take as it ships: through the PA chain); a re-roll: seed ~d<k>
  const t = await keepConsistent({
    sheetId, tier, domain: 'pa', out, label: `pa ${l.id}`,
    make: async (k) => {
      const seed = seedOf(l.id + (k ? `~d${k}` : ''));
      let res;
      for (let attempt = 0; ; attempt++) {
        res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}?output_format=pcm_24000`, {
          method: 'POST',
          headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
          body: JSON.stringify({ text, model_id: modelOf(sheetId), voice_settings: settings, seed }),
        });
        if (res.ok || attempt >= 3 || (res.status !== 429 && res.status < 500)) break;
        await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
      }
      if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
      const dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
      return { x: paScene(PLAN, [dry], seedOf(l.id)) };
    },
  });
  const wet = t.x;
  writeFileSync(out, writeWav(wet));
  console.log(`  ${l.id} (${(wet.length / 24000).toFixed(2)} s, ${voice.name})`);
}
closeDriftCheck();
