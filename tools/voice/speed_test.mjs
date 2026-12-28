// Speed test (the Developer 2026-11-19: "your takes produce a lot of EXTREMELY slow dialogue takes"): pool lines
// recorded three ways per voice, clean (no radio), so they compare with the ElevenLabs site:
//   A  the pipeline's prompt: the line's tags + its kana "say" (with its extra commas)
//   B  the tags + the natural Japanese (kanji, the line's own punctuation)
//   C  the natural Japanese alone, no tags
//   node tools/voice/speed_test.mjs <out_dir> <voice key,...> <line id,...>
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { speak } from './carrier_lib.mjs';
import { writeWav, trim } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const [out, vs, ls] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
for (const key of vs.split(',')) {
  const v = P.voices.find((x) => x.key === key);
  for (const id of ls.split(',')) {
    const l = P.lines[id];
    const tags = String(l.tags).replace('their lungs', v.gender === 'male' ? 'his lungs' : 'her lungs');
    const ways = { A: `${tags} ${l.say ?? l.ja}`, B: `${tags} ${l.ja}`, C: l.ja };
    for (const [w, text] of Object.entries(ways)) {
      const r = await speak(v.name, text, 1119, l.settings ?? {});
      const x = trim(r.x);
      writeFileSync(path.join(out, `${key}_${id}_${w}.wav`), writeWav(x));
      console.log(`${key} ${id} ${w} ${(x.length / 24000).toFixed(2)} s  ${text}`);
    }
  }
}
