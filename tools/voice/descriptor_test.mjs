// Does a sheet's performance descriptor help eleven_v3 hold the character's performance? (docs/voice_consistency.md)
// Records the same lines with and without the descriptor (same seeds), through the character's own chain, and
// scores every take against the sheet's fingerprint: pitch deviation, embedding similarity, pass rate.
//   node tools/voice/descriptor_test.mjs <sheet> "<descriptor tags>" [--lines id,id,...] [--seeds 2] [--n 6]
// Lines default to the sheet's own calm / urgent lines (radio_lines speakers; pool sheets: the pool's bark set).
// Takes go to sound-inbox/descriptor_test/<sheet>/ (not shipped). Prints a summary; a descriptor earns its place
// on the sheet only if it tightens the pitch spread or raises the pass rate without hurting similarity.

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { normalise, pcm16ToFloat, trim, vox, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { closeDriftCheck, driftCheck, modelOf, sheet, tierOf, voiceSettings } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv.splice(i, 2)[1] : d;
};
const LINES = opt('--lines');
const SEEDS = Number(opt('--seeds', 2));
const N = Number(opt('--n', 6));
const [sid, desc] = argv;
const sh = sheet(sid);
if (!sh || !desc) throw new Error('usage: descriptor_test.mjs <sheet> "<descriptor>" [--lines a,b] [--seeds 2] [--n 6]');

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const voice = voices.find((v) => v.name.toLowerCase().startsWith(sh.voice.toLowerCase()));

// the lines: the character's own (calm / urgent: where a slipped register shows plainly)
let lines = [];
if (sid.startsWith('pool:')) {
  const P = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
  lines = Object.entries(P.lines).filter(([, l]) => !l.to && !l.group).map(([id, l]) => ({ id, ...l }));
} else {
  const L = {};
  for (const f of ['radio_lines', 'radio_lines_tutorial', 'radio_lines_story02', 'radio_lines_breach', 'radio_lines_prologue', 'radio_lines_sortie', 'radio_lines_refugee', 'radio_lines_snd', 'radio_lines_captain', 'radio_lines_resupply']) {
    const p = path.join(ROOT, 'data', f + '.json');
    if (existsSync(p)) Object.assign(L, JSON.parse(readFileSync(p, 'utf8')).lines);
  }
  lines = Object.entries(L).filter(([, l]) => (sh.speakers ?? []).includes(l.speaker) && !l.to).map(([id, l]) => ({ id, ...l }));
}
if (LINES) lines = String(LINES).split(',').map((id) => lines.find((l) => l.id === id)).filter(Boolean);
else lines = lines.filter((l) => ['calm', 'urgent'].includes(tierOf(l.tags, l.intensity))).slice(0, N);
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
const dir = path.join(ROOT, 'sound-inbox/descriptor_test', sid.replace(':', '_'));
mkdirSync(dir, { recursive: true });

async function take(l, withDesc, seed) {
  const tier = tierOf(l.tags, l.intensity);
  const text = `${withDesc ? desc + ' ' : ''}${l.tags ?? ''} ${l.say ?? l.ja}`.trim();
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voice.voice_id}?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text, model_id: modelOf(sid), voice_settings: voiceSettings(sid, tier, { ...(l.settings ?? {}) }, ''), seed }),
    });
    if (res.ok) {
      const dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
      const x = sid.startsWith('pool:') ? voxPart(dry, { wear: 0.7, seed }) : normalise(vox(dry, { wear: 0.7, hiss: 0.6, seed }), 0.95);
      const f = path.join(dir, `${l.id}_${withDesc ? 'desc' : 'plain'}_${seed}.wav`);
      writeFileSync(f, writeWav(x));
      return { tier, r: await driftCheck({ sheetId: sid, tier, domain: 'radio', file: f }) };
    }
    if (attempt >= 6 || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 2500 * (attempt + 1)));
  }
}

const rows = { plain: [], desc: [] };
for (const l of lines) {
  for (let k = 0; k < SEEDS; k++) {
    const seed = seedOf(`${l.id}dtest${k}`);
    const [a, b] = await Promise.all([take(l, false, seed), take(l, true, seed)]);
    rows.plain.push(a.r);
    rows.desc.push(b.r);
    console.log(`${l.id.padEnd(28)} seed ${seed}  plain ${a.r.f0 == null ? '-' : Math.round(440 * 2 ** ((a.r.f0 - 69) / 12))} Hz id ${a.r.ident ?? '-'} ${a.r.ok ? 'ok' : 'FAIL'}  |  desc ${b.r.f0 == null ? '-' : Math.round(440 * 2 ** ((b.r.f0 - 69) / 12))} Hz id ${b.r.ident ?? '-'} ${b.r.ok ? 'ok' : 'FAIL'}`);
  }
}
closeDriftCheck();
const stat = (rs) => {
  // pitch vs the sheet's own centre for the tier (band middle), identity = the cohort-normalised score
  const d = rs.filter((r) => r.f0 != null && r.band).map((r) => r.f0 - (r.band[0] + r.band[1]) / 2);
  const s = rs.map((r) => r.ident).filter((v) => v != null);
  const mean = (a) => a.reduce((x, y) => x + y, 0) / Math.max(a.length, 1);
  const m = mean(d);
  return { pass: `${rs.filter((r) => r.ok).length}/${rs.length}`, mean_dev_st: +m.toFixed(2), mean_abs_dev_st: +mean(d.map(Math.abs)).toFixed(2), sd_st: +Math.sqrt(mean(d.map((v) => (v - m) ** 2))).toFixed(2), mean_identity: +mean(s).toFixed(3), slips: rs.filter((r) => r.nearer).length };
};
const out = { sheet: sid, voice: sh.voice, descriptor: desc, lines: lines.map((l) => l.id), seeds: SEEDS, plain: stat(rows.plain), desc: stat(rows.desc) };
console.log(JSON.stringify(out, null, 1));
writeFileSync(path.join(dir, 'result.json'), JSON.stringify(out, null, 1));
