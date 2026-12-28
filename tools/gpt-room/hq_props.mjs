// THE HQ PROPS, STEP 3 (the Developer 2026-11-30: "any asset you replaced needed an equivalent high quality model from
// meshy not just code ... send your code models to GPT for refinement, then to meshy or tripo"): each concept in
// docs/art/iso_style/props_hq/<prop>.png (tools/iso/hq_concepts.py, drawn over the code-built block-out) to a Meshy
// model, models-inbox/hq-<prop>.glb, several at once.
//   node tools/gpt-room/hq_props.mjs [prop ...]   (no props: every concept there without a model yet)
// Then tools/blender/hq_props.py fits each to its block-out's size and facing: assets/iso/props/hq_<prop>.glb.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { makeModel } from './meshy.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = path.join(ROOT, 'docs', 'art', 'iso_style', 'props_hq');
const OUT = path.join(ROOT, 'models-inbox');
let props = process.argv.slice(2);
if (!props.length) {
  props = fs.readdirSync(SRC).filter((f) => f.endsWith('.png') && !f.endsWith('_block.png') && !f.startsWith('_'))
    .map((f) => f.slice(0, -4)).filter((p) => !fs.existsSync(path.join(OUT, `hq-${p}.glb`)));
}
const results = await Promise.allSettled(props.map((p) =>
  makeModel(`hq-${p}`, { image: path.join(SRC, `${p}.png`), outDir: OUT, polycount: 15000 })
    .then((r) => console.log(`made hq-${p}: ${path.relative(ROOT, r.glb)}`))));
results.forEach((r, i) => { if (r.status === 'rejected') console.log(`FAILED ${props[i]}: ${r.reason?.message ?? r.reason}`); });
