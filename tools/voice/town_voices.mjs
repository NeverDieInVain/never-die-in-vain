// Minato's ambient town voices (data/town_voices.json, REFUGEE EXTRACTION (NEW)): the military police's
// megaphone barks ("mp") and the crowd's cries ("cv"). Like bed_lines.mjs: each voice reads ALL its lines
// (a line's "say", else "ja", led by its v3 tags) as ONE take (eleven_v3, character timestamps), split at
// the quietest frame between lines, trimmed, and checked by speech-to-text (scribe_v1, Japanese: each piece
// against its line's characters, the better of "ja" and "say"). --takes takes per voice; the one with the
// best worst line wins, so a voice keeps one performance. Then:
//   mp: the megaphone (tools/gpt-room/audiofx.mjs horn + hall, as paScene builds its PA: a trigger click, the
//       worn horn, a short open-air tail without paScene's slapback echoes)
//   cv: outdoors, a little way off (tools/voice/outdoors.py), no radio chain
// and each group is levelled to one speech loudness (mp -18, cv -20 dBFS speech RMS, peak <= -1 dBFS)
// and written as mono Ogg Vorbis (ffmpeg) to audio/town/<id>.ogg.
//   node tools/voice/town_voices.mjs [--voices "Town (Genzo),Town MP (Goda)"] [--takes 2] [--seed0 1] [--conc 2] [--reuse <seed>]
//   -> sound-inbox/town_voices/<voice>/take<n>.wav + pieces, sound-inbox/town_voices/qc_<voice>.json

import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RATE, click, hall, horn, mixInto, normalise, readWav, writeWav } from '../gpt-room/audiofx.mjs';
import { voiceId } from './carrier_lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const opt = (f, d) => (argv.includes(f) ? argv[argv.indexOf(f) + 1] : d);
const TAKES = Number(opt('--takes', 2));
const SEED0 = Number(opt('--seed0', 1));
const CONC = Number(opt('--conc', 2));  // (the account allows 4 concurrent requests, shared with other tools)

let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  KEY = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}

const D = JSON.parse(readFileSync(path.join(ROOT, 'data/town_voices.json'), 'utf8'));
const byVoice = new Map();
for (const group of ['mp', 'cv']) for (const l of D[group]) {
  if (!byVoice.has(l.voice)) byVoice.set(l.voice, { el: l.voice, group, lines: [] });
  byVoice.get(l.voice).lines.push(l);
}
let cast = [...byVoice.values()];
if (opt('--voices')) cast = cast.filter((c) => opt('--voices').split(',').includes(c.el));
let calls = { tts: 0, stt: 0 };

const words = (s) => [...s.replace(/\[[^\]]*\]/g, '').replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))]
  .filter((c) => /[぀-ゟ一-鿿々]/.test(c));
function score1(want, got) {  // character-level LCS ratio
  const a = words(want), b = words(got);
  const L = Array.from({ length: a.length + 1 }, () => new Array(b.length + 1).fill(0));
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++) L[i][j] = a[i - 1] === b[j - 1] ? L[i - 1][j - 1] + 1 : Math.max(L[i - 1][j], L[i][j - 1]);
  return (2 * L[a.length][b.length]) / Math.max(1, a.length + b.length);
}
const score = (l, got) => Math.max(score1(l.ja, got), score1(l.say ?? l.ja, got));

async function tts(el, text, seed) {
  const body = { text, model_id: 'eleven_v3', seed, voice_settings: { stability: 0.0, similarity_boost: 0.75 } };
  for (let attempt = 0; ; attempt++) {
    calls.tts++;
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${await voiceId(el)}/with-timestamps?output_format=pcm_24000`, {
      method: 'POST', headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    if (res.ok) {
      const j = await res.json();
      const pcm = Buffer.from(j.audio_base64, 'base64');
      const x = new Float32Array(pcm.length / 2);
      for (let i = 0; i < x.length; i++) x[i] = pcm.readInt16LE(i * 2) / 32768;
      return { x, al: j.alignment };
    }
    if (attempt >= (res.status === 429 ? 20 : 3)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 4000 * Math.min(attempt + 1, 4)));
  }
}

async function stt(x) {
  const form = new FormData();
  form.append('model_id', 'scribe_v1');
  form.append('language_code', 'ja');
  form.append('file', new Blob([writeWav(x)], { type: 'audio/wav' }), 'piece.wav');
  for (let attempt = 0; ; attempt++) {
    calls.stt++;
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (res.ok) return (await res.json()).text ?? '';
    if (attempt >= 5) return '';
    await new Promise((r) => setTimeout(r, 3000 * (attempt + 1)));
  }
}

const FR = Math.round(RATE * 0.01);
const rmsAt = (x, f) => { let s = 0; for (let i = f * FR; i < Math.min(x.length, (f + 1) * FR); i++) s += x[i] * x[i]; return Math.sqrt(s / FR); };

// The whole take's transcript (scribe, per-word times): where each line really is. v3's character
// timestamps drift on a long take (a 12-line take put a cut a whole line late), so the script's characters
// (each line's "ja") are matched to the transcript's (LCS) and each break is bracketed by the START of line
// i's last matched character and the END of line i+1's first (as tools/voice/onetake_split.py does).
async function sttMarks(x, lines) {
  const form = new FormData();
  form.append('model_id', 'scribe_v1');
  form.append('language_code', 'ja');
  form.append('timestamps_granularity', 'character');
  form.append('file', new Blob([writeWav(x)], { type: 'audio/wav' }), 'take.wav');
  let j = null;
  for (let attempt = 0; attempt < 5 && !j; attempt++) {
    calls.stt++;
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (res.ok) j = await res.json(); else await new Promise((r) => setTimeout(r, 3000 * (attempt + 1)));
  }
  if (!j?.words) return null;
  const script = [], owner = [];
  lines.forEach((l, k) => { for (const c of words(l.ja)) (script.push(c), owner.push(k)); });
  const heard = [], times = [];
  for (const w of j.words) if (w.type === 'word') for (const c of words(w.text)) (heard.push(c), times.push([w.start, w.end]));
  const A = script.length, B = heard.length;
  const L = Array.from({ length: A + 1 }, () => new Int16Array(B + 1));
  for (let i = A - 1; i >= 0; i--) for (let k = B - 1; k >= 0; k--) L[i][k] = script[i] === heard[k] ? L[i + 1][k + 1] + 1 : Math.max(L[i + 1][k], L[i][k + 1]);
  const marks = lines.map(() => []);
  for (let i = 0, k = 0; i < A && k < B;) {
    if (script[i] === heard[k]) (marks[owner[i]].push(times[k]), i++, k++);
    else if (L[i + 1][k] >= L[i][k + 1]) i++; else k++;
  }
  return marks.every((m) => m.length >= 2) ? marks : null;
}

// Cut at the middle of the longest quiet run (10 ms frames under -40 dB re the take's peak) in each break's
// bracket (the transcript's, else the TTS alignment's), else its quietest frame; each piece trimmed to its
// sound, -48 dB re its peak, 0.08 s before, 0.3 s after, short fades.
function split(x, al, spans, marks) {
  const t0 = al.character_start_times_seconds, t1 = al.character_end_times_seconds;
  let tp = 0;
  for (const v of x) tp = Math.max(tp, Math.abs(v));
  const quiet = tp * Math.pow(10, -40 / 20);
  const cuts = [0];
  for (let i = 0; i + 1 < spans.length; i++) {
    let a, b;
    if (marks) {
      const e = Math.max(...marks[i].map((t) => t[0])), s = Math.min(...marks[i + 1].map((t) => t[1]));
      a = Math.floor((Math.min(e, s) - 0.05) * 100); b = Math.ceil((Math.max(e, s) + 0.05) * 100);
    } else {
      a = Math.floor(t1[spans[i].end - 1] * 100); b = Math.max(a + 1, Math.ceil(t0[spans[i + 1].start] * 100));
    }
    a = Math.max(0, a);
    let best = a, bv = Infinity, run = 0, runBest = 0, runCut = -1;
    for (let f = a; f <= b; f++) {
      const v = rmsAt(x, f);
      if (v < bv) (bv = v), (best = f);
      run = v < quiet ? run + 1 : 0;
      if (run > runBest) (runBest = run), (runCut = f - Math.floor(run / 2));
    }
    cuts.push((runBest >= 5 ? runCut : best) * FR);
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

// One piece to the group's speech loudness: speech RMS (frames within 30 dB of its peak) to target, peak <= -1 dBFS.
function levelTo(p, targetDb) {
  let peak = 0, s = 0, n = 0;
  for (const v of p) peak = Math.max(peak, Math.abs(v));
  for (let f = 0; f < Math.floor(p.length / FR); f++) { const r = rmsAt(p, f); if (r > peak * 0.0316) (s += r * r), n++; }
  const rms = Math.sqrt(s / Math.max(1, n));
  const g = Math.min(Math.pow(10, targetDb / 20) / Math.max(rms, 1e-6), Math.pow(10, -1 / 20) / Math.max(peak, 1e-6));
  return p.map((v) => v * g);
}

// The megaphone: a trigger click on and off, the worn horn (audiofx horn), then a short diffuse open-air
// tail with NO discrete echoes (paScene's hall slapbacks read as the line stuttering / repeating at the tail).
function megaphone(dry, seed) {
  const n = dry.length + Math.round(RATE * 0.35);
  const feed = new Float32Array(n);
  mixInto(feed, click(0.6, 3), 0);
  mixInto(feed, normalise(dry, 0.95), 0.06);  // (mixInto's offset is in seconds)
  mixInto(feed, click(0.5, 9), dry.length / RATE + 0.12);
  const y = horn(feed, 0.75, seed);
  return normalise(hall(y, { size: 1.0, decay: 0.78, wet: 0.22, echoes: false, tail: 0.9 }), 0.9);
}
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

function finish(group, l, dry, dir) {
  let wet;
  if (group === 'mp') {
    wet = megaphone(dry, seedOf(l.id));
  } else {
    const a = path.join(dir, `${l.id}_dry.wav`), b = path.join(dir, `${l.id}_out.wav`);
    writeFileSync(a, writeWav(dry));
    execFileSync('python', [path.join(ROOT, 'tools/voice/outdoors.py'), a, b], { stdio: 'ignore' });
    wet = readWav(readFileSync(b));
  }
  const out = levelTo(wet, group === 'mp' ? -18 : -20);
  const wav = path.join(dir, `${l.id}.wav`);
  writeFileSync(wav, writeWav(out));
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', wav, '-ac', '1', '-c:a', 'libvorbis', '-q:a', '5', path.join(ROOT, 'audio/town', `${l.id}.ogg`)]);
}

async function voice(c) {
  let text = '';
  const spans = [];
  for (const l of c.lines) {
    if (text) text += '\n\n';
    text += `${l.tags} `;
    const say = l.say ?? l.ja;
    spans.push({ start: text.length, end: text.length + say.length });
    text += say;
  }
  const dir = path.join(ROOT, 'sound-inbox/town_voices', c.el.replace(/[^\w]+/g, '_'));
  mkdirSync(dir, { recursive: true });
  let best = null;
  if (opt('--reuse')) {  // --reuse <seed>: the saved dry pieces of that take, through the chain again (no new TTS / STT)
    const seed = Number(opt('--reuse'));
    const pieces = c.lines.map((_, i) => readWav(readFileSync(path.join(dir, `take${seed}_${i + 1}.wav`))));
    c.lines.forEach((l, i) => finish(c.group, l, pieces[i], dir));
    console.log(`${c.el}: take ${seed} re-processed`);
    return null;
  }
  for (let seed = SEED0; seed < SEED0 + TAKES; seed++) {
    const { x, al } = await tts(c.el, text, seed);
    writeFileSync(path.join(dir, `take${seed}.wav`), writeWav(x));
    const marks = await sttMarks(x, c.lines);
    if (!marks) console.log(`  ${c.el} take ${seed}: transcript matched too little, cutting by the TTS alignment`);
    const pieces = split(x, al, spans, marks);
    const got = [];
    for (const p of pieces) got.push(await stt(p));
    const sc = got.map((g, i) => score(c.lines[i], g));
    const worst = Math.min(...sc);
    pieces.forEach((p, i) => writeFileSync(path.join(dir, `take${seed}_${i + 1}.wav`), writeWav(p)));
    console.log(`  ${c.el} take ${seed}: worst ${worst.toFixed(2)} [${sc.map((s) => s.toFixed(2)).join(' ')}]`);
    if (!best || worst > best.worst) best = { seed, pieces, got, sc, worst };
  }
  c.lines.forEach((l, i) => finish(c.group, l, best.pieces[i], dir));
  const flags = best.sc.map((s, i) => (s < 0.75 ? `  LOW ${c.lines[i].id} (${s.toFixed(2)}): heard "${best.got[i]}"` : '')).filter(Boolean);
  console.log(`${c.el}: take ${best.seed}, worst ${best.worst.toFixed(2)}, ${best.pieces.map((p) => (p.length / RATE).toFixed(1)).join('/')} s${flags.length ? '\n' + flags.join('\n') : ''}`);
  const r = { voice: c.el, seed: best.seed, lines: c.lines.map((l, i) => ({ id: l.id, score: +best.sc[i].toFixed(3), heard: best.got[i] })) };
  writeFileSync(path.join(ROOT, 'sound-inbox/town_voices', `qc_${c.el.replace(/[^\w]+/g, '_')}.json`), JSON.stringify(r, null, 1));
  return r;
}

mkdirSync(path.join(ROOT, 'audio/town'), { recursive: true });
const queue = [...cast];
await Promise.all(Array.from({ length: CONC }, async () => {
  while (queue.length) {
    const c = queue.shift();
    try { await voice(c); } catch (e) { console.log(`${c.el}: FAILED ${e.message}`); }
  }
}));
console.log(`ElevenLabs calls: ${calls.tts} TTS, ${calls.stt} STT`);
