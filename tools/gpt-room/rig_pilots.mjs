// Rig the pilots' Meshy models and fetch Meshy library animations (docs/pilot_meshy_rig.md).
//   node tools/gpt-room/rig_pilots.mjs [female|male ...]   -> models-inbox/meshy_rig/ (git-ignored)
//   node tools/gpt-room/rig_pilots.mjs gel_female gel_male  -> the gel suit's bodies (the default outfit,
//        models-inbox/gel-<sex>-faithful.glb) rigged, with the game's clips (docs/pilot_skinned.md)
//   node tools/gpt-room/rig_pilots.mjs library              -> models-inbox/meshy_rig/animation_library.json
// FEMALE_GLB / MALE_GLB override the source GLBs (default models-inbox/pilot-<sex>-concept.glb).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { rig, animate, animationLibrary } from './meshy.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
// The master folder's models-inbox (a worktree sits under <master>/.claude/worktrees/<name>/).
let root = path.resolve(here, '..', '..');
const wt = root.match(/^(.*)[\\/]\.claude[\\/]worktrees[\\/][^\\/]+$/);
if (wt) root = wt[1];
const inbox = path.join(root, 'models-inbox');
const out = path.join(inbox, 'meshy_rig');
fs.mkdirSync(out, { recursive: true });

// Library action ids: idle, two walks, run, sit (F/M), ladder climb.
const ACTIONS = { idle: 0, idle_1: 11, walk_woman: 1, casual_walk: 30, quick_walk: 115, run: 14, run_fast: 16, sit_f: 32, sit_m: 33, ladder: 438 };
const PICK = {
  female: ['idle', 'walk_woman', 'casual_walk', 'run', 'sit_f', 'ladder'], male: ['idle', 'casual_walk', 'run', 'sit_m', 'ladder'],
  // the game's skinned pilots (PilotFigure, the gel suit): idle, walk, run and sit; the rest is ours
  gel_female: ['idle', 'idle_1', 'casual_walk', 'walk_woman', 'quick_walk', 'run', 'run_fast', 'sit_f'],
  gel_male: ['idle', 'idle_1', 'casual_walk', 'quick_walk', 'run', 'run_fast', 'sit_m'],
};
const SRC = {
  female: { glb: process.env.FEMALE_GLB ?? path.join(inbox, 'pilot-female-concept.glb'), h: 1.61 },
  male: { glb: process.env.MALE_GLB ?? path.join(inbox, 'pilot-male-concept.glb'), h: 1.70 },
  gel_female: { glb: path.join(inbox, 'gel-female-faithful.glb'), h: 1.61 },
  gel_male: { glb: path.join(inbox, 'gel-male-faithful.glb'), h: 1.70 },
};
const log = (s) => console.log(`[${new Date().toISOString().slice(11, 19)}] ${s}`);

const args = process.argv.slice(2);
if (args[0] === 'library') {
  const lib = await animationLibrary();
  fs.writeFileSync(path.join(out, 'animation_library.json'), JSON.stringify(lib, null, 1));
  log(`library: ${Array.isArray(lib) ? lib.length : '?'} entries`);
  process.exit(0);
}

for (const who of args.length ? args : ['female', 'male']) {
  const s = SRC[who];
  log(`${who}: rigging ${path.basename(s.glb)} (${(fs.statSync(s.glb).size / 1e6).toFixed(1)} MB as a data URI)`);
  const r = await rig(who, { glb: s.glb, heightMeters: s.h, outDir: out, onProgress: (p) => log(`${who} rig ${p}%`) });
  log(`${who}: rig ${r.task} done (${r.credits} credits): ${Object.keys(r.files).join(', ')}`);
  const rec = { rig: r.task, credits: r.credits, files: r.files, anims: {} };
  for (const nm of PICK[who]) {
    try {
      const a = await animate(`${who}_anim_${nm}`, { rigTaskId: r.task, actionId: ACTIONS[nm], outDir: out, onProgress: (p) => log(`${who} ${nm} ${p}%`) });
      log(`${who}: ${nm} -> ${path.basename(a.glb ?? 'none')} (${a.credits} credits)`);
      rec.anims[nm] = { task: a.task, glb: a.glb, credits: a.credits };
    } catch (e) {
      log(`${who}: ${nm} FAILED ${e.message}`);
    }
  }
  fs.writeFileSync(path.join(out, `${who}_tasks.json`), JSON.stringify(rec, null, 1));
}
