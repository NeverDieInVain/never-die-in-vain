// Word check for a suite (tools/voice/suite.mjs): ElevenLabs speech-to-text on every take, compared with the line's
// Japanese (character overlap after dropping punctuation, small kana and long-vowel marks). A take under --min
// (default 0.6) is listed as a misread; wordless screams (a line that's nearly all vowels) are skipped.
//   node tools/voice/suite_stt.mjs <suite_dir> [--min 0.6]      -> <suite_dir>/stt.json, prints the misreads
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
const mi = argv.indexOf('--min');
const MIN = mi >= 0 ? Number(argv.splice(mi, 2)[1]) : 0.6;
const [dir] = argv;
let key = process.env.ELEVENLABS_API_KEY;
if (!key) key = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];
const meta = JSON.parse(readFileSync(path.join(dir, 'suite.json'), 'utf8'));
const store = path.join(dir, 'stt.json');
const done = existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
const norm = (s) => String(s).replace(/\[[^\]]*\]/g, '').replace(/[\s、。，．,.!！?？~〜ー―‐\-…・「」『』（）()ぁぃぅぇぉっゃゅょァィゥェォッャュョ]/g, '');
const sim = (a, b) => {
  const A = [...norm(a)];
  const B = [...norm(b)];
  const used = new Array(B.length).fill(false);
  let hit = 0;
  for (const c of A) { const i = B.findIndex((x, j) => !used[j] && x === c); if (i >= 0) { used[i] = true; hit++; } }
  return hit / Math.max(A.length, B.length, 1);
};
const wordless = (t) => { const s = norm(t); return s.length > 0 && [...s].filter((c) => 'あいうえおアイウエオ'.includes(c)).length / s.length > 0.6; };
const mtime = (k) => (existsSync(path.join(dir, `${k}.wav`)) ? statSync(path.join(dir, `${k}.wav`)).mtimeMs : 0);
const ids = Object.keys(meta).filter((k) => !done[k] || done[k].mtime !== mtime(k));  // (a re-rolled take: its file is newer)
let next = 0;
await Promise.all(Array.from({ length: 4 }, async () => {
  while (next < ids.length) {
    const id = ids[next++];
    const f = path.join(dir, `${id}.wav`);
    if (!existsSync(f)) continue;
    const form = new FormData();
    form.append('model_id', 'scribe_v1');
    form.append('language_code', 'jpn');
    form.append('file', new Blob([readFileSync(f)], { type: 'audio/wav' }), 'take.wav');
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': key }, body: form });
    if (!res.ok) { console.log(`ERR ${id} ${res.status}`); continue; }
    const heard = (await res.json()).text ?? '';
    done[id] = { heard, sim: +sim(meta[id].text, heard).toFixed(2), wordless: wordless(meta[id].text), mtime: mtime(id) };
  }
}));
writeFileSync(store, JSON.stringify(done, null, 1));
const bad = Object.entries(done).filter(([k, v]) => meta[k] && !v.wordless && v.sim < MIN);
console.log(`${Object.keys(done).length} checked, ${bad.length} misreads (< ${MIN})`);
for (const [k, v] of bad) console.log(`  ${k}  ${v.sim}  want ${meta[k].text}  heard ${v.heard}`);
console.log('MISREADS ' + bad.map(([k]) => k).join(','));
