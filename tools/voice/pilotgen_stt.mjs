// Speech-to-text check of a generated-pilot voice's cached takes (tools/voice/pilotgen.mjs record ->
// sound-inbox/pilotgen/<voice>/), the check independent of Gemini's ear: ElevenLabs scribe_v1 (Japanese) on every
// clip, scored against what it should say (bed_lines.mjs's character-level LCS: kana and kanji, katakana as
// hiragana): a bark line (line_<cat>.<v>) against its "ja", a callsign (name_ / namec_ / names_) against the
// callsign's "ja"; the wing-slot calls (to_ / from_) are listed with what was heard (no script kept for them here).
//   node tools/voice/pilotgen_stt.mjs <voice> [--conc 8] [--min 0.6] [--out redo.txt] [--only voice:clip,... | @file]
// Prints "LOW score id  want | heard" for each line or name under --min, "SLOT id | heard" for the slot calls,
// and writes the LOW ones as a --redo list for pilotgen.mjs (voice:clip,...).

import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const argv = process.argv.slice(2);
const arg = (f, d) => (argv.includes(f) ? argv[argv.indexOf(f) + 1] : d);
const voice = argv[0];
const CONC = Number(arg('--conc', 8));
const MIN = Number(arg('--min', 0.6));
const OUT = arg('--out');
const onlyArg = arg('--only') && String(arg('--only')).startsWith('@') ? readFileSync(String(arg('--only')).slice(1), 'utf8').trim() : arg('--only');
const ONLY = onlyArg ? new Set(String(onlyArg).split(',').filter(Boolean)) : null;
let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  KEY = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}

const chars = (s) => [...String(s).replace(/\[[^\]]*\]/g, '').replace(/\{[^}]*\}/g, '').replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))]
  .filter((c) => /[぀-ゟ一-鿿々ー]/.test(c));
function score(want, got) {
  const a = chars(want), b = chars(got);
  const L = Array.from({ length: a.length + 1 }, () => new Array(b.length + 1).fill(0));
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++) L[i][j] = a[i - 1] === b[j - 1] ? L[i - 1][j - 1] + 1 : Math.max(L[i - 1][j], L[i][j - 1]);
  return (2 * L[a.length][b.length]) / Math.max(1, a.length + b.length);
}

const cs = Object.fromEntries(POOL.callsigns.map((c) => [String(c.en).toUpperCase(), c.ja]));
function want(id) {
  if (id.startsWith('line_')) return POOL.lines[id.slice(5)]?.ja;
  const m = id.match(/^name[sc]?_(.+)$/);
  if (m) return cs[m[1]];
  return null;
}

async function stt(file) {
  for (let attempt = 0; ; attempt++) {
    const form = new FormData();
    form.append('model_id', 'scribe_v1');
    form.append('language_code', 'jpn');
    form.append('tag_audio_events', 'false');
    form.append('file', new Blob([readFileSync(file)]), 'a.wav');
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (res.ok) return (await res.json()).text ?? '';
    if (attempt >= 3) return `(STT ${res.status})`;
    await new Promise((r) => setTimeout(r, 3000 * (attempt + 1)));
  }
}

const dir = path.join(ROOT, 'sound-inbox/pilotgen', voice);
const ids = readdirSync(dir).filter((f) => f.endsWith('.wav')).map((f) => f.slice(0, -4)).filter((id) => !ONLY || ONLY.has(`${voice}:${id}`));
const low = [];
let ok = 0;
let k = 0;
async function worker() {
  while (k < ids.length) {
    const id = ids[k++];
    const heard = await stt(path.join(dir, id + '.wav'));
    const w = want(id);
    if (w == null) {
      console.log(`SLOT ${id} | ${heard}`);
      continue;
    }
    const s = score(w, heard);
    if (s < MIN) {
      low.push(`${voice}:${id}`);
      console.log(`LOW  ${s.toFixed(2)} ${id}  ${w} | ${heard}`);
    } else ok++;
  }
}
await Promise.all(Array.from({ length: CONC }, worker));
console.log(`STT ${ids.length} clips: ${ok} ok, ${low.length} LOW (under ${MIN})`);
if (OUT) writeFileSync(OUT, low.join(','));
