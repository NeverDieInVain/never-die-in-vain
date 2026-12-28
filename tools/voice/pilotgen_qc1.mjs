// Fresh-context listening QC for generated-pilot takes, ONE clip per message (docs/pilot_gen.md "QC tip":
// a room's history biases its verdicts, so each clip is judged with only itself in view:
// CONFIG.maxMessages = 1, maxAudio = 1). Same brief as pilotgen_qc.mjs.
//   node tools/voice/pilotgen_qc1.mjs --cats humour,relief [--voices a,b] [--only voice:clip,... | @file] [--room gemini]
// Prints PASS / REJECT per clip and "REDO voice:clip,..." at the end (nothing to redo: "REDO -").

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { CONFIG, ask, post } from '../gpt-room/room.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const CACHE = path.join(ROOT, 'sound-inbox/pilotgen');
const argv = process.argv.slice(2);
const arg = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv[i + 1] : d;
};
const CATS = new Set(String(arg('--cats', '')).split(',').filter(Boolean));
const onlyArg = arg('--only') && String(arg('--only')).startsWith('@') ? readFileSync(String(arg('--only')).slice(1), 'utf8').trim() : arg('--only');  // (@file: a long list)
const ONLY = onlyArg ? new Set(String(onlyArg).split(',')) : null;
const VOICES = arg('--voices') ? String(arg('--voices')).split(',') : POOL.voices.filter((v) => v.active !== false).map((v) => v.key);
const ROOM = String(arg('--room', 'gemini'));
CONFIG.maxMessages = 1;
CONFIG.maxAudio = 1;

const clips = [];
for (const key of VOICES) {
  const dir = path.join(CACHE, key);
  if (!existsSync(dir)) continue;
  for (const f of readdirSync(dir).sort()) {
    const id = f.replace(/\.wav$/, '');
    const lid = id.replace(/^line_/, '');
    if (!id.startsWith('line_') || !CATS.has(lid.split('.')[0]) || (ONLY && !ONLY.has(`${key}:${id}`))) continue;
    clips.push({ key, id, lid, file: path.join(dir, f) });
  }
}
const rejects = [];
for (const c of clips) {
  const l = POOL.lines[c.lid];
  const v = POOL.voices.find((x) => x.key === c.key);
  const addr = l.to ? ' (the body after a name: it starts mid-sentence, the name was cut off before it)' : '';
  const prompt = `Voice QC, please listen to the attached clip. Grim Japanese war game: mech pilots on the radio (a radio filter is applied on purpose). ${v?.gender ?? ''} voice.\n\n` +
    `LINE ${l.ja} = "${l.en}" ${l.tags ?? ''}${addr}. Natural native Japanese, the right words, the right emotion for a grim war (tense, human; never sleepy, sing-song or comic unless the line is wry).\n\n` +
    'Answer with exactly one line: "PASS" or "REJECT", then a few words why. REJECT wrong or missing words, mispronunciation, a non-native accent, laughing or giggling where it does not belong, comic, flat, bored, sleepy or sing-song delivery, glitches or a cut-off word.';
  let verdict = 'UNREAD';
  let why = '';
  for (let attempt = 0; attempt < 3 && verdict === 'UNREAD'; attempt++) {
    try {
      post(ROOM, 'user', prompt, { attachments: [c.file] });
      const out = await ask(ROOM, 'gemini');
      const text = out.map((m) => m.text ?? '').join('\n');
      const m = text.match(/\b(PASS|REJECT)\b([^\n]*)/i);
      if (m) {
        verdict = m[1].toUpperCase();
        why = m[2].trim().slice(0, 100);
      }
    } catch (e) {
      why = String(e).slice(0, 100);
    }
  }
  console.log(`${verdict.padEnd(6)} ${c.key}:${c.id}  ${why}`);
  if (verdict !== 'PASS') rejects.push(`${c.key}:${c.id}`);
}
console.log(`REDO ${rejects.length ? rejects.join(',') : '-'}`);
