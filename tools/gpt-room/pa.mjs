// Redo a PA announcement's mix from its saved plan and dry lines (free: no models called).
//   node tools/gpt-room/pa.mjs <plan.json> [wear=0..1] [room=0..1] [distance=0..1] [bed=0..1] [seed=n]
// Writes <plan>.remix-<stamp>.wav next to the plan and prints its path.

import fs from 'node:fs';
import path from 'node:path';
import { paScene, readWav, writeWav } from './audiofx.mjs';
import { ROOT } from './room.mjs';

const [planFile, ...opts] = process.argv.slice(2);
if (!planFile) {
  console.log('usage: pa.mjs <plan.json> [wear=0..1] [room=0..1] [distance=0..1] [bed=0..1] [seed=n]');
  process.exit(1);
}
const abs = path.isAbsolute(planFile) ? planFile : path.join(ROOT, planFile);
const plan = JSON.parse(fs.readFileSync(abs, 'utf8'));
let seed = 1;
for (const o of opts) {
  const [k, v] = o.split('=');
  if (k === 'seed') seed = Number(v);
  else plan.fx = { ...(plan.fx ?? {}), [k]: Number(v) };
}
const lines = plan.dry.map((d) => readWav(fs.readFileSync(path.join(ROOT, d))));
const out = abs.replace(/\.plan\.json$/, `.remix-${new Date().toISOString().replace(/\D/g, '').slice(0, 14)}.wav`);
fs.writeFileSync(out, writeWav(paScene(plan, lines, seed)));
console.log(out);
