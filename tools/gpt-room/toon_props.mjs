// THE TOON PROPS (the Developer 2026-10-30: "do a new class of assets via sunburst-->meshy, sliiightly more cartoonish
// and still pixely, the old peepmaster vending machine looked good, I may swap or keep what we have"): each Sunburst
// concept in docs/art/iso_style/props_toon/<prop>.png to a Meshy model, models-inbox/toon-<prop>.glb, all at once.
//   node tools/gpt-room/toon_props.mjs [prop ...]   (no props: every concept there without a model yet)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { makeModel } from './meshy.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = path.join(ROOT, 'docs', 'art', 'iso_style', 'props_toon');
const OUT = path.join(ROOT, 'models-inbox');
let props = process.argv.slice(2);
if (!props.length) {
  props = fs.readdirSync(SRC).filter((f) => f.endsWith('.png')).map((f) => f.slice(0, -4))
    .filter((p) => !fs.existsSync(path.join(OUT, `toon-${p}.glb`)));
}
const results = await Promise.allSettled(props.map((p) =>
  makeModel(`toon-${p}`, { image: path.join(SRC, `${p}.png`), outDir: OUT, polycount: 12000 })
    .then((r) => console.log(`made toon-${p}: ${path.relative(ROOT, r.glb)}`))));
results.forEach((r, i) => { if (r.status === 'rejected') console.log(`FAILED ${props[i]}: ${r.reason?.message ?? r.reason}`); });
