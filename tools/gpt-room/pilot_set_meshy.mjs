// Pilot set (set 2, 2026-10-28): node tools/gpt-room/pilot_set_meshy.mjs <name...> (views in docs/art/pilots/set2/meshy_views).
// Set 2 (2026-10-28): Sunburst sheets -> Meshy multi-image 3D at full detail (no remesh) -> Meshy remesh to budgets.
// Set 3 (2026-11-01): --set=set3 --tris=15000 --height=1.65: one budget, then Meshy's Resize to a fixed height (feet at
// the origin), so every figure off the same sheet lands at the same size straight out of Meshy.
import path from 'node:path';
import fs from 'node:fs';
import { makeModelMulti, remesh, resize } from './meshy.mjs';
const opt = (k, d) => process.argv.find((a) => a.startsWith(`--${k}=`))?.split('=')[1] ?? d;
const SET = opt('set', 'set2');
const TRIS = opt('tris', null);
const HEIGHT = opt('height', null);
const V = path.resolve(`docs/art/pilots/${SET}/meshy_views`);
const OUT = path.resolve(`models-inbox/${SET}`);
const names = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const log = {};
await Promise.all(names.map(async (n) => {
  const images = ['front', 'side', 'back'].map((v) => path.join(V, `${n}_${v}.png`));
  const raw = await makeModelMulti(`${n}_raw`, { images, outDir: OUT, remesh: false, onProgress: (p) => p % 25 === 0 && console.log(n, 'gen', p) });
  console.log(n, 'raw', raw.task, raw.credits);
  log[n] = { raw: raw.task };
  for (const tris of TRIS ? [Number(TRIS)] : [30000, 15000]) {
    const r = await remesh(`${n}_${tris / 1000}k`, { taskId: raw.task, polycount: tris, outDir: OUT });
    console.log(n, 'remesh', tris, r.task, r.credits);
    log[n][`r${tris}`] = r.task;
    if (HEIGHT) {
      const s = await resize(`${n}_${tris / 1000}k_${HEIGHT}m`, { taskId: r.task, height: Number(HEIGHT), outDir: OUT });
      console.log(n, 'resize', HEIGHT, s.task, s.credits);
      log[n][`r${tris}_h${HEIGHT}`] = s.task;
    }
  }
}));
fs.writeFileSync(path.join(OUT, `tasks_${Date.now()}.json`), JSON.stringify(log, null, 1));
console.log('done');
