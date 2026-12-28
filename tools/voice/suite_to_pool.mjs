// A v4 suite (tools/voice/suite.mjs) into a pool voice's pilotgen cache (sound-inbox/pilotgen/<key>/line_<id>.wav),
// with the same radio part chain the recorded lines get (voxPart, wear 0.7) and the onset trim a line asks for
// (trim_onset): then `node tools/voice/pilotgen.mjs bank --voices <key>` packs them. (The Developer 2026-11-19:
// Kaori's suite in the game as the PLAYTESTING page's pinned pilot.)
//   node tools/voice/suite_to_pool.mjs <suite_dir> <voice_key> [--skip id,id]
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readWav, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { seedOf } from './carrier_lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const si = argv.indexOf('--skip');
const SKIP = new Set(si >= 0 ? argv.splice(si, 2)[1].split(',') : []);
const [dir, key] = argv;
const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const meta = JSON.parse(readFileSync(path.join(dir, 'suite.json'), 'utf8'));
const out = path.join(ROOT, 'sound-inbox/pilotgen', key);
mkdirSync(out, { recursive: true });
let n = 0;
for (const id of Object.keys(meta)) {
  const f = path.join(dir, `${id}.wav`);
  const l = P.lines[id];
  if (!l || SKIP.has(id) || !existsSync(f)) continue;
  // NO WORDLESS LINES (the Developer 2026-11-19: "AAAA isnt real voice lines so the voice acting is sub par"):
  // a line with no words, only screams / gurgles (ぎゃああああッ——, ぎゃあ…ごぼっ), stays out: generic SFX
  // cover screams. (Its map alt plays instead, or nothing.) A scream TAIL after words: tools/voice/chomp.py.
  const segs = String(l.ja).split(/[、。！？!?…—―\s]+/).filter(Boolean);
  // (a segment of only scream / gurgle sounds, 3+ of them: ああ "yeah" and いや "no" are words)
  if (segs.every((g) => /^[うぎきひいわあぁぃやゃごぼがッっー〜~]+$/.test(g) && [...g].length >= 3)) { console.log(`  skip ${id}: no words (${l.ja})`); continue; }
  const seed = seedOf(`${key}line_${id}`);
  const o = path.join(out, `line_${id}.wav`);
  writeFileSync(o, writeWav(voxPart(readWav(readFileSync(f)), { wear: 0.7, seed })));
  if (l.trim_onset) execFileSync('python', [path.join(ROOT, 'tools/voice/trim_onset.py'), '--max', String(l.trim_onset), '--level', String(l.trim_level ?? 0.45), o], { stdio: 'ignore' });
  n++;
}
console.log(`${key}: ${n} lines into ${path.relative(ROOT, out)}`);
