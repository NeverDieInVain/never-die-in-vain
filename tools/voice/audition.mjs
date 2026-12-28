// The generated-pilot voice audition (docs/voice_audition_2026-10.md): the same four lines in every voice,
// so the pool can be ranked (intensity, panic, emotion, acting, scream, native Japanese).
//   node tools/voice/audition.mjs [--voices a,b] [--extra "Pilot (Mio)=mio:female,..."] [--conc 4] [--force]
// Writes deliverables/voice_audition_2026-10/<key>_<n>.wav (radio chain, as the game plays it),
// <key>_<n>_dry.wav (dry, for the level checks) and <key>_sheet.wav (the four with a beep between),
// then prints per-clip stats (duration, peak, clipped samples, longest silence).
//   node tools/voice/audition.mjs stats      only the stats of what's there

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RATE, readWav, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { carrier, pool, seedOf, tighten } from './carrier_lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const OUT = path.join(ROOT, 'deliverables/voice_audition_2026-10');

// The script: the same text for every voice (gender-neutral grammar).
export const SCRIPT = [
  { n: 1, kind: 'status', stability: 0.5, tags: '[calm] [focused] [professional]',
    ja: 'こちら二番。推進剤、残り四割。異常なし、編隊を維持する。',
    en: 'Two here. Propellant at forty percent. All normal, holding formation.' },
  { n: 2, kind: 'panic', stability: 0.5, tags: '[panicked] [shouting] [frantic] [terrified]',
    ja: '取りつかれた！背中に何かいる！誰か撃ってくれ、早く、早くッ！',
    en: "They're on me! Something's on my back! Somebody shoot it, hurry, HURRY!" },
  { n: 3, kind: 'grief', stability: 0.5, tags: '[crying] [devastated] [voice breaking]',
    ja: '返事して…お願い、返事してよ…！一緒に帰るって、約束したのに…',
    en: 'Answer me... please, answer me...! You promised we\'d go home together...' },
  { n: 4, kind: 'scream', stability: 0.0, tags: '[screaming in agony] [terrified] [screaming at the top of their lungs]',
    ja: 'いやだ——ぎゃあああああああッ——',
    en: 'No— AAAAAAAAGH—' },
];

const argv = process.argv.slice(2);
const arg = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv[i + 1] : d;
};
const FORCE = argv.includes('--force');
const voices = [...POOL.voices.map((v) => ({ key: v.key, name: v.name, gender: v.gender }))];
for (const e of String(arg('--extra', '')).split(',').filter(Boolean)) {
  const [name, rest] = e.split('=');
  const [key, gender] = rest.split(':');
  voices.push({ key, name, gender });
}
const pick = arg('--voices') ? String(arg('--voices')).split(',').map((k) => voices.find((v) => v.key === k)) : voices;

function stats(x) {
  let pk = 0;
  let clip = 0;
  for (const v of x) {
    const a = Math.abs(v);
    if (a > pk) pk = a;
    if (a >= 0.999) clip++;
  }
  // longest run of < -45 dBFS 10 ms frames inside the take
  const fr = Math.round(RATE * 0.01);
  let run = 0;
  let best = 0;
  for (let i = 0; i + fr <= x.length; i += fr) {
    let s = 0;
    for (let k = i; k < i + fr; k++) s += x[k] * x[k];
    if (Math.sqrt(s / fr) < 0.0056) best = Math.max(best, ++run);
    else run = 0;
  }
  return { dur: x.length / RATE, peak: pk, clip, sil: (best * fr) / RATE };
}

function sheet(key) {
  const gap = Math.round(RATE * 0.6);
  const beep = Math.round(RATE * 0.06);
  const parts = [];
  SCRIPT.forEach((s, i) => {
    const f = path.join(OUT, `${key}_${s.n}.wav`);
    if (!existsSync(f)) return;
    if (i > 0) {
      const b = new Float32Array(gap);
      for (let k = 0; k < beep; k++) b[k + (gap >> 1)] = 0.08 * Math.sin((2 * Math.PI * 1000 * k) / RATE) * Math.sin((Math.PI * k) / beep);
      parts.push(b);
    }
    parts.push(readWav(readFileSync(f)));
  });
  const all = new Float32Array(parts.reduce((a, p) => a + p.length, 0));
  let o = 0;
  for (const p of parts) {
    all.set(p, o);
    o += p.length;
  }
  writeFileSync(path.join(OUT, `${key}_sheet.wav`), writeWav(all));
}

function report() {
  for (const v of pick) {
    const row = SCRIPT.map((s) => {
      const f = path.join(OUT, `${v.key}_${s.n}_dry.wav`);
      if (!existsSync(f)) return `${s.kind}:-`;
      const st = stats(readWav(readFileSync(f)));
      return `${s.kind}:${st.dur.toFixed(1)}s pk${st.peak.toFixed(2)} clip${st.clip} sil${st.sil.toFixed(2)}`;
    });
    console.log(`STAT ${v.key.padEnd(10)} ${v.gender.padEnd(6)} ${row.join('  ')}`);
  }
}

if (argv[0] === 'stats') {
  report();
} else {
  mkdirSync(OUT, { recursive: true });
  const jobs = [];
  for (const v of pick) {
    for (const s of SCRIPT) {
      if (!FORCE && existsSync(path.join(OUT, `${v.key}_${s.n}.wav`))) continue;
      jobs.push(async () => {
        const seed = seedOf(`aud${v.key}${s.n}`);
        const { parts } = await carrier(v.name, [{ kind: 'tag', text: `${s.tags} ` }, { kind: 'body', text: s.ja }], seed, { stability: s.stability, style: s.stability === 0 ? 1.0 : 0.6, use_speaker_boost: true });
        const dry = tighten(parts[0].x, 0.03, 0.12);
        writeFileSync(path.join(OUT, `${v.key}_${s.n}_dry.wav`), writeWav(dry));
        writeFileSync(path.join(OUT, `${v.key}_${s.n}.wav`), writeWav(voxPart(dry, { wear: 0.7, seed })));
        console.log(`  ${v.key} ${s.kind} ${(dry.length / RATE).toFixed(2)} s`);
      });
    }
  }
  console.log(`${jobs.length} takes`);
  await pool(jobs, Number(arg('--conc', 4)));
  for (const v of pick) sheet(v.key);
  report();
}
