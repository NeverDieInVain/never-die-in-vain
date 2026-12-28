// Strings clips into one "contact sheet" WAV for listening QC (a gap and a soft beep between
// items), and prints the numbered list. Usage:
//   node tools/voice/clipsheet.mjs <out.wav> <clip.wav> [clip.wav ...]
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { RATE, readWav, writeWav } from '../gpt-room/audiofx.mjs';

const [out, ...clips] = process.argv.slice(2);
const gap = Math.round(RATE * 0.6);
const beep = Math.round(RATE * 0.06);
const parts = [];
clips.forEach((c, i) => {
  const b = new Float32Array(gap);
  for (let k = 0; k < beep; k++) b[k + (gap >> 1)] = 0.08 * Math.sin((2 * Math.PI * 1000 * k) / RATE) * Math.sin((Math.PI * k) / beep);
  if (i > 0) parts.push(b);
  parts.push(readWav(readFileSync(c)));
  console.log(`${i + 1}. ${path.basename(c)}`);
});
const n = parts.reduce((s, p) => s + p.length, 0);
const all = new Float32Array(n);
let at = 0;
for (const p of parts) {
  all.set(p, at);
  at += p.length;
}
writeFileSync(out, writeWav(all));
console.log(`wrote ${out} (${(n / RATE).toFixed(1)} s, ${clips.length} clips)`);
