// QC for the intro's takes: each one transcribed (ElevenLabs scribe_v1, Japanese) and compared with its script, a
// character-bigram overlap (kana and kanji both count; punctuation and spaces dropped). Under --min (0.45) it's
// listed as SUSPECT: a skipped phrase, a hallucinated tail, the wrong words. Writes docs/story/intro_voice_qc.json.
//   node tools/voice/intro_qc.mjs [--radio] [--min 0.45]     (--radio: the exercise's st_px_* radio takes instead)
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const RADIO = argv.includes('--radio');
const mi = argv.indexOf('--min');
const MIN = mi >= 0 ? Number(argv[mi + 1]) : 0.45;
let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
// the script: vo id -> ja
const script = {};
if (RADIO) {
  for (const [id, l] of Object.entries(JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines_intro.json'), 'utf8')).lines)) script[id] = l.say ?? l.ja;
} else {
  const walk = (lines) => {
    for (const l of lines ?? []) {
      if (l.choice) for (const o of l.choice) walk(o.then);
      if (!l.vo || !l.ja) continue;
      if (l.ja.includes('{onee_ja}')) { script[l.vo + '_onee'] = l.ja.replaceAll('{onee_ja}', 'お姉ちゃん'); script[l.vo + '_onii'] = l.ja.replaceAll('{onee_ja}', 'お兄ちゃん'); } else script[l.vo] = l.ja;
    }
  };
  for (const f of readdirSync(path.join(ROOT, 'data/intro'))) {
    if (!f.endsWith('.json') || f === 'speakers.json') continue;
    const d = JSON.parse(readFileSync(path.join(ROOT, 'data/intro', f), 'utf8'));
    walk(d.lines);
    for (const q of d.questions ?? []) { walk(q.ask); walk(q.right); walk(q.wrong); }
    walk(d.close);
  }
}
const norm = (t) => [...String(t).replace(/[\s、。，．！？!?…「」『』（）()・ー〜～\-.,'"]/g, '')];
const bigrams = (a) => { const m = new Map(); for (let i = 0; i < a.length - 1; i++) { const k = a[i] + a[i + 1]; m.set(k, (m.get(k) ?? 0) + 1); } return m; };
function score(a, b) {
  const A = bigrams(norm(a)), B = bigrams(norm(b));
  let inter = 0, na = 0, nb = 0;
  for (const v of A.values()) na += v;
  for (const v of B.values()) nb += v;
  for (const [k, v] of A) inter += Math.min(v, B.get(k) ?? 0);
  return na + nb ? (2 * inter) / (na + nb) : 1;
}
const out = { min: MIN, suspect: [], scores: {} };
const ids = Object.keys(script);
let i = 0;
async function worker() {
  while (ids.length) {
    const id = ids.shift();
    const file = RADIO ? path.join(ROOT, 'audio/radio', `${id}.wav`) : path.join(ROOT, 'audio/intro', `${id}.ogg`);
    if (!existsSync(file)) continue;
    const form = new FormData();
    form.append('model_id', 'scribe_v1');
    form.append('language_code', 'jpn');
    form.append('tag_audio_events', 'false');
    form.append('file', new Blob([readFileSync(file)]), path.basename(file));
    let j = null;
    for (let a = 0; a < 4 && !j; a++) {
      const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': key }, body: form });
      if (res.ok) j = await res.json();
      else await new Promise((r) => setTimeout(r, 2000 * (a + 1)));
    }
    const heard = j?.text ?? '';
    const s = score(script[id], heard);
    out.scores[id] = { s: Math.round(s * 100) / 100, heard };
    if (s < MIN) out.suspect.push(id);
    console.log(`[${++i}] ${id} ${s.toFixed(2)}${s < MIN ? '  SUSPECT  heard: ' + heard : ''}`);
  }
}
await Promise.all([worker(), worker(), worker(), worker()]);
writeFileSync(path.join(ROOT, `docs/story/intro_voice_qc${RADIO ? '_radio' : ''}.json`), JSON.stringify(out, null, 1));
console.log(`${out.suspect.length} suspect: ${out.suspect.join(' ')}`);
