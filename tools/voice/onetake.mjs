// Records a mission's whole briefing as ONE continuous take (the voice actor reads every step in
// order, a paragraph break between steps), with ElevenLabs' character timestamps, so the read stays
// one performance (same pitch, pace and mood) instead of separately generated lines. Split it into
// the per-step files with tools/voice/onetake_split.py.
//   node tools/voice/onetake.mjs <mission | name=id,id,prefix*,...> [takes=3] [first_seed=1]
//   -> sound-inbox/onetake/<mission|name>/take<seed>.wav + take<seed>.json (text, step spans, alignment)
// A list (tools/voice/onetake_set.mjs) records a session of lines that are not one fixed briefing
// (Kuze's modular sortie pieces, Kurenai's welcomes): same idea, one performance, split per id.
// Voice: the steps' briefing_lines speaker (radio_lines speakers -> voice), stability from
// radio_lines "voice_settings" (Tachibana 0.5) or STABILITY. Each step reads its "say" (or "ja"),
// led by its v3 tags.

import { v4Ja, v4Tag } from './v4_text.mjs';
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { writeWav } from '../gpt-room/audiofx.mjs';
import { resolveSet } from './onetake_set.mjs';
import { closeDriftCheck, keepConsistent, modelOf, sheet, sheetIdFor, tierOf, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const [missionId, takesArg, seedArg] = process.argv.slice(2);
if (!missionId) throw new Error('usage: onetake.mjs <mission | name=id,...> [takes] [first_seed]');
const TAKES = Number(takesArg ?? 3);
const SEED0 = Number(seedArg ?? 1);
const radio = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
const set = resolveSet(missionId);
const steps = set.lines;
// SAY_FILE=<json {id: reading}>: a pickup session's fixed readings without touching generated line data.
if (process.env.SAY_FILE) {
  const fix = JSON.parse(readFileSync(process.env.SAY_FILE, 'utf8'));
  for (const l of steps) if (fix[l.id]) l.say = fix[l.id];
}
// The briefer's voice sheet (data/voice_sheets.json): voice, locked settings, descriptor, drift check.
// SPEAKER=<id>: read the set as another speaker (BEACHHEAD's st_hl_cp_* by CF, the fleet's CP officer, 2026-11-04).
const spk = process.env.SPEAKER ?? steps[0].speaker ?? 'KU';
const sheetId = sheetIdFor(spk);
const voiceName = sheet(sheetId)?.voice ?? radio.speakers[spk].voice;
// the session's tier: most of its steps' (a briefing is one read: calm with the odd firm step)
const tierCount = {};
for (const l of steps) tierCount[tierOf(l.tags)] = (tierCount[tierOf(l.tags)] ?? 0) + 1;
const tier = Object.entries(tierCount).sort((a, b) => b[1] - a[1])[0][0];
const stability = voiceSettings(sheetId, tier, { stability: Number(process.env.STABILITY ?? 0.5) }, '').stability;

// The script: one paragraph per step. Spans index the text so the alignment maps back to steps.
let text = '';
const spans = [];
for (const l of steps) {
  if (text) text += '\n\n';
  // a v4 sheet (docs/VOICE_PROMPTING.md): ONE tag per step and the real Japanese, not the kana "say"
  const v4 = modelOf(sheetId) === 'eleven_v4';
  const tag = v4 ? (l.v4_tag ?? v4Tag(l.tags, false)) : l.tags;  // (a line's own v4_tag: GPT's delivery pick, 2026-12-01)
  text += tag ? `${tag} ` : '';
  const words = v4 ? v4Ja(l.v4_say ?? l.ja, false) : l.say ?? l.ja;  // (v4_say: a reading v4 needs, e.g. 紅 = クレナイ)
  spans.push({ id: l.id, start: text.length, end: text.length + words.length });
  text += words;
}
if (sheet(sheetId)?.descriptor) {
  // the sheet's descriptor leads the whole read: shift the step spans by its length
  const lead = withDescriptor(sheetId, '');
  text = lead + text;
  for (const s of spans) (s.start += lead.length), (s.end += lead.length);
}

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const list = await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json();
const voice = /^[A-Za-z0-9]{20}$/.test(voiceName) ? { voice_id: voiceName, name: voiceName } : list.voices.find((v) => v.name.toLowerCase().startsWith(voiceName.toLowerCase()));  // (a raw id: a library voice not saved to the account)
if (!voice) throw new Error(`no voice ${voiceName}`);
const dir = path.join(ROOT, 'sound-inbox/onetake', set.name);
mkdirSync(dir, { recursive: true });
console.log(`${set.name}: ${steps.length} steps, ${text.length} chars, voice ${voice.name}, stability ${stability}`);

for (let seed = SEED0; seed < SEED0 + TAKES; seed++) {
  const out = path.join(dir, `take${seed}.wav`);
  // the drift check: the whole dry take vs the briefer's clean print; a take that slipped out of the
  // character's performance is re-rolled (ElevenLabs seed seed*1000+k), still saved as take<seed>
  const t = await keepConsistent({
    sheetId, tier, domain: 'clean', out, label: `onetake ${set.name} take${seed}`,
    make: async (k) => {
      const elSeed = k ? seed * 1000 + k : seed;
      const body = { text, model_id: modelOf(sheetId), seed: elSeed, voice_settings: { ...voiceSettings(sheetId, tier, {}, ''), stability } };
      const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}/with-timestamps?output_format=pcm_24000`, {
        method: 'POST',
        headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      if (!res.ok) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
      const j = await res.json();
      const pcm = Buffer.from(j.audio_base64, 'base64');
      const x = new Float32Array(pcm.length / 2);
      for (let i = 0; i < x.length; i++) x[i] = pcm.readInt16LE(i * 2) / 32768;
      return { x, j, elSeed };
    },
  });
  const { x, j } = t;
  writeFileSync(out, writeWav(x));
  writeFileSync(path.join(dir, `take${seed}.json`), JSON.stringify({ mission: set.name, voice: voice.name, sheet: sheetId, stability, seed, el_seed: t.elSeed, drift: t.drift ?? null, text, spans, alignment: j.alignment ?? null }, null, 1));
  console.log(`wrote ${out} (${(x.length / 24000).toFixed(2)} s, alignment ${j.alignment ? 'yes' : 'NO'})`);
}
closeDriftCheck();
