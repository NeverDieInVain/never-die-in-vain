// Word-checks CP's recorded call bodies (audio/radio/body/<id>.wav) with speech-to-text (scribe_v1): prints each line's score
// and what was heard, the weak ones (under 0.85) last with their ids, for a fresh take: callsigns.mjs bodies <ids> --force --salt b2
//   node tools/voice_body_check.mjs <lines file.json> <id prefix or ids,...> [--conc 8]
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const [file, want, , conc] = process.argv.slice(2);
const L = JSON.parse(readFileSync(path.join(ROOT, file), 'utf8')).lines;
const asked = want.split(',');
let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) KEY = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];
const norm = (t) => [...t.replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60)).replace(/BETA|β/gi, 'べた').replace(/[\s、。・,.!?！？ー]/g, '')];
function score(a, b) {
  const [x, y] = [norm(a), norm(b)];
  const T = Array.from({ length: x.length + 1 }, () => new Array(y.length + 1).fill(0));
  for (let i = 1; i <= x.length; i++) for (let k = 1; k <= y.length; k++) T[i][k] = x[i - 1] === y[k - 1] ? T[i - 1][k - 1] + 1 : Math.max(T[i - 1][k], T[i][k - 1]);
  return (2 * T[x.length][y.length]) / Math.max(1, x.length + y.length);
}
async function hear(wav) {
  for (let a = 0; ; a++) {
    const form = new FormData();
    for (const [k, v] of Object.entries({ model_id: 'scribe_v1', language_code: 'jpn', tag_audio_events: 'true' })) form.append(k, v);
    form.append('file', new Blob([wav]), 'a.wav');
    const r = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (r.ok) return (await r.json()).text ?? '';
    if (a >= 6) throw new Error(`speech-to-text ${r.status}`);
    await new Promise((z) => setTimeout(z, 2000 * (a + 1)));
  }
}
const ids = Object.keys(L).filter((id) => asked.includes(id) || (asked.length === 1 && id.startsWith(want)));
const weak = [];
let next = 0;
await Promise.all(Array.from({ length: Number(conc ?? 8) }, async () => {
  while (next < ids.length) {
    const id = ids[next++];
    const f = path.join(ROOT, 'audio/radio/body', `${id}.wav`);
    if (!existsSync(f)) { weak.push([id, 'NO FILE', '']); continue; }
    const wav = readFileSync(f);
    const heard = await hear(wav);
    const s = score(L[id].ja, heard.replace(/[([（][^)\]）]*[)\]）]/g, ''));
    const ev = /[([（]/.test(heard);
    if (s < 0.85 || ev) weak.push([id, s.toFixed(2), `${L[id].ja} | ${heard}`]);
  }
}));
console.log(`${ids.length} checked, ${weak.length} weak`);
for (const w of weak) console.log(w.join(' '));
