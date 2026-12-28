// THE FUNERAL GROUND'S PROPS (the Developer 2026-11-06: "funeral scene ported over to our new lobby style"): each
// Sunburst concept in docs/art/funeral/<prop>.png to a Meshy model, as tools/gpt-room/toon_props.mjs; the hats go to
// models-inbox/hats/hat_<id>.glb for tools/blender/hat_prep.py, the rest to models-inbox/funeral-<prop>.glb.
//   node tools/gpt-room/funeral_props.mjs [prop ...]
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { makeModel } from './meshy.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = path.join(ROOT, 'docs', 'art', 'funeral');
const ALL = { hangar: 12000, tower: 12000, coffin: 6000, tree: 5000, lamp: 2500, peakcap: 4000 };
const HATS = ['peakcap'];
const props = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(ALL);
const results = await Promise.allSettled(props.map((p) => {
  const hat = HATS.includes(p);
  return makeModel(hat ? `hat_${p}` : `funeral-${p}`, { image: path.join(SRC, `${p}.png`),
    outDir: path.join(ROOT, 'models-inbox', ...(hat ? ['hats'] : [])), polycount: ALL[p] })
    .then((r) => console.log(`made ${p}: ${path.relative(ROOT, r.glb)}`));
}));
results.forEach((r, i) => { if (r.status === 'rejected') console.log(`FAILED ${props[i]}: ${r.reason?.message ?? r.reason}`); });
