// The fade to black's voiced lines (data/bed_lines.json, scripts/bed_scene.gd): each voice reads its six
// lines, in Japanese (a line's "say"; its "en" is the subtitle), as ONE soft, close take (eleven_v3, character
// timestamps; no radio chain), split at the quietest frame between lines, trimmed, levelled together (one gain
// per take), and checked by speech-to-text (scribe_v1, Japanese: each piece against its line's characters). Two takes per voice; the one with the better worst
// line wins, so a voice keeps one performance.
//   node tools/voice/bed_lines.mjs [--voices kagari,mio,...] [--takes 2] [--conc 4]
//   -> sound-inbox/bed_lines/<voice>/take<n>.wav + pieces; the winners to audio/lounge/bed/<voice>_<n>.wav
// Voices: Zero wing's three (bed_lines.json "cast") and the ACTIVE pool voices (data/pilot_pool.json).

import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RATE, writeWav } from '../gpt-room/audiofx.mjs';
import { voiceId } from './carrier_lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => (argv.includes(f) ? argv[argv.indexOf(f) + 1] : d);
const TAKES = Number(opt('--takes', 2));
const CONC = Number(opt('--conc', 4));

let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  KEY = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}

const D = JSON.parse(readFileSync(path.join(ROOT, 'data/bed_lines.json'), 'utf8'));
const pool = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
let cast = [
  ...Object.entries(D.cast).map(([k, el]) => ({ key: k, el, lines: D.zero[k].map((l) => l.say) })),
  ...pool.voices.filter((v) => v.active !== false).map((v) => ({ key: v.key, el: v.name, lines: D.pool.map((l) => l.say) })),
];
if (opt('--voices')) cast = cast.filter((c) => opt('--voices').split(',').includes(c.key));

// (Japanese: the line's kana and kanji, one per character; the tags, punctuation and spaces out; katakana as hiragana;
// 鍵 as かぎ, the voice text's spelling, so speech-to-text's kanji isn't marked down)
const words = (s) => [...s.replace(/\[[^\]]*\]/g, '').replace(/鍵/g, 'かぎ').replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))]
  .filter((c) => /[぀-ゟ一-鿿々]/.test(c));
function score(want, got) {  // character-level LCS ratio
  const a = words(want), b = words(got);
  const L = Array.from({ length: a.length + 1 }, () => new Array(b.length + 1).fill(0));
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++) L[i][j] = a[i - 1] === b[j - 1] ? L[i - 1][j - 1] + 1 : Math.max(L[i - 1][j], L[i][j - 1]);
  return (2 * L[a.length][b.length]) / Math.max(1, a.length + b.length);
}

async function tts(el, text, seed) {
  const body = { text, model_id: 'eleven_v3', seed, voice_settings: { stability: 0.5, similarity_boost: 0.75 } };
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${await voiceId(el)}/with-timestamps?output_format=pcm_24000`, {
      method: 'POST', headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    if (res.ok) {
      const j = await res.json();
      const pcm = Buffer.from(j.audio_base64, 'base64');
      const x = new Float32Array(pcm.length / 2);
      for (let i = 0; i < x.length; i++) x[i] = pcm.readInt16LE(i * 2) / 32768;
      return { x, al: j.alignment };
    }
    if (attempt >= 3) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 4000 * (attempt + 1)));
  }
}

async function stt(x) {
  const form = new FormData();
  form.append('model_id', 'scribe_v1');
  form.append('language_code', 'ja');
  form.append('file', new Blob([writeWav(x)], { type: 'audio/wav' }), 'piece.wav');
  for (let attempt = 0; ; attempt++) {
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (res.ok) return (await res.json()).text ?? '';
    if (attempt >= 3) return '';
    await new Promise((r) => setTimeout(r, 3000));
  }
}

const FR = Math.round(RATE * 0.01);
const rmsAt = (x, f) => { let s = 0; for (let i = f * FR; i < Math.min(x.length, (f + 1) * FR); i++) s += x[i] * x[i]; return Math.sqrt(s / FR); };

// The take -> one piece per line: cut at the quietest 10 ms frame between line i's last spoken
// character and line i+1's first; trim each piece to its sound (-48 dB re its peak, 0.08 s before,
// 0.3 s after, short fades).
function split(x, al, text, spans) {
  const t0 = al.character_start_times_seconds, t1 = al.character_end_times_seconds;
  const cuts = [0];
  for (let i = 0; i + 1 < spans.length; i++) {
    const a = Math.floor(t1[spans[i].end - 1] * 100), b = Math.max(a + 1, Math.ceil(t0[spans[i + 1].start] * 100));
    let best = a, bv = Infinity;
    for (let f = a; f <= b; f++) { const v = rmsAt(x, f); if (v < bv) (bv = v), (best = f); }
    cuts.push(best * FR);
  }
  cuts.push(x.length);
  return spans.map((_, i) => {
    const p = x.slice(cuts[i], cuts[i + 1]);
    let peak = 0;
    for (const v of p) peak = Math.max(peak, Math.abs(v));
    const th = peak * Math.pow(10, -48 / 20);
    const nf = Math.floor(p.length / FR);
    let first = 0, last = nf - 1;
    while (first < nf && rmsAt(p, first) < th) first++;
    while (last > first && rmsAt(p, last) < th) last--;
    const s = Math.max(0, first * FR - Math.round(RATE * 0.08)), e = Math.min(p.length, (last + 1) * FR + Math.round(RATE * 0.3));
    const out = p.slice(s, e);
    const fi = Math.round(RATE * 0.01), fo = Math.round(RATE * 0.04);
    for (let k = 0; k < fi && k < out.length; k++) out[k] *= k / fi;
    for (let k = 0; k < fo && k < out.length; k++) out[out.length - 1 - k] *= k / fo;
    return out;
  });
}

// One gain for the take's pieces: their speech RMS (frames within 30 dB of the peak) to -21 dBFS, peak <= -1 dBFS.
function level(pieces) {
  let peak = 0, s = 0, n = 0;
  for (const p of pieces) for (const v of p) peak = Math.max(peak, Math.abs(v));
  for (const p of pieces) for (let f = 0; f < Math.floor(p.length / FR); f++) { const r = rmsAt(p, f); if (r > peak * 0.0316) (s += r * r), n++; }
  const rms = Math.sqrt(s / Math.max(1, n));
  const g = Math.min(Math.pow(10, -21 / 20) / Math.max(rms, 1e-6), Math.pow(10, -1 / 20) / Math.max(peak, 1e-6));
  return pieces.map((p) => p.map((v) => v * g));
}

async function voice(c) {
  let text = '';
  const spans = [];
  for (const l of c.lines) {
    if (text) text += '\n\n';
    const m = l.match(/^((?:\[[^\]]*\]\s*)*)(.*)$/);
    text += m[1];
    spans.push({ start: text.length, end: text.length + m[2].length });
    text += m[2];
  }
  const dir = path.join(ROOT, 'sound-inbox/bed_lines', c.key);
  mkdirSync(dir, { recursive: true });
  let best = null;
  for (let seed = 1; seed <= TAKES; seed++) {
    const { x, al } = await tts(c.el, text, seed);
    writeFileSync(path.join(dir, `take${seed}.wav`), writeWav(x));
    const pieces = level(split(x, al, text, spans));
    const got = [];
    for (const p of pieces) got.push(await stt(p));
    const sc = got.map((g, i) => score(c.lines[i], g));
    const worst = Math.min(...sc);
    pieces.forEach((p, i) => writeFileSync(path.join(dir, `take${seed}_${i + 1}.wav`), writeWav(p)));
    if (!best || worst > best.worst) best = { seed, pieces, got, sc, worst };
  }
  best.pieces.forEach((p, i) => writeFileSync(path.join(ROOT, 'audio/lounge/bed', `${c.key}_${i + 1}.wav`), writeWav(p)));
  const flags = best.sc.map((s, i) => (s < 0.75 ? `  LOW ${i + 1} (${s.toFixed(2)}): heard "${best.got[i]}"` : '')).filter(Boolean);
  console.log(`${c.key} (${c.el}): take ${best.seed}, worst ${best.worst.toFixed(2)}, ${best.pieces.map((p) => (p.length / RATE).toFixed(1)).join('/')} s${flags.length ? '\n' + flags.join('\n') : ''}`);
  return { key: c.key, seed: best.seed, sc: best.sc, got: best.got };
}

mkdirSync(path.join(ROOT, 'audio/lounge/bed'), { recursive: true });
const results = [];
const queue = [...cast];
await Promise.all(Array.from({ length: CONC }, async () => {
  while (queue.length) {
    const c = queue.shift();
    try { results.push(await voice(c)); } catch (e) { console.log(`${c.key}: FAILED ${e.message}`); }
  }
}));
writeFileSync(path.join(ROOT, 'sound-inbox/bed_lines/qc.json'), JSON.stringify(results, null, 1));
