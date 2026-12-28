// Trailer v4 voice recorder (trailer-only assets: never the game's bark system).
//   node tools/trailer/record.mjs <lines.json> <out_dir> [--force] [--takes N] [--salt S] [id ...]
// lines.json: {"voices": {speaker: ElevenLabs voice name}, "settings": {speaker: voice_settings},
//   "pace": {speaker: [tempo, max_gap]}, "lines": [{id, sp | voice, ja, say?, tags, chain, bed, settings?, lang?}]}
// "model": another TTS model for a line (default eleven_v3; v3 audio tags only work on v3).
// chain: radio (the game's radio chain, audiofx vox: the same as tools/voice/lines.mjs), far (radio, then
// further off: narrower band, more wear, quieter: the army net), pa (the carrier deck's loudspeaker:
// audiofx paScene with a machinery bed), clean (trimmed and levelled only).
// --takes N: N takes per line (<id>_t<k>.wav, seeds from the id + k): the auditions. Without it one take,
// <id>.wav (the seed from the id + the line's "salt"). eleven_v3, stability 0 unless the speaker's settings
// say otherwise, similarity 0.7. The key comes from ELEVENLABS_API_KEY (else the saved Windows value),
// never printed.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { biquad, gain, mixInto, normalise, paScene, pcm16ToFloat, readWav, rng, trim, vox, writeWav } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const argv = process.argv.slice(2);
const take = (f) => { const i = argv.indexOf(f); if (i < 0) return null; const v = argv[i + 1]; argv.splice(i, 2); return v; };
const on = (f) => { const i = argv.indexOf(f); if (i >= 0) argv.splice(i, 1); return i >= 0; };
const FORCE = on('--force');
const TAKES = Number(take('--takes') ?? 0);
const SALT = String(take('--salt') ?? '');
const [file, outDir, ...ids] = argv;
const DATA = JSON.parse(readFileSync(file, 'utf8'));
mkdirSync(outDir, { recursive: true });

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const voiceId = (name) => {
  const v = voices.find((x) => x.name.toLowerCase().startsWith(String(name).toLowerCase()));
  if (!v) throw new Error(`no voice ${name}`);
  return v.voice_id;
};
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

const SFX = ['ally_hmg_1', 'ally_cannon_1', 'ar_shot_1', 'ar_shot_2', 'ar_shot_3'].map((f) => readWav(readFileSync(path.join(ROOT, 'audio/sfx', `${f}.wav`))));
function gunfire(dry, seed) {
  const r = rng(seed);
  const lead = Math.round(24000 * 0.35);
  const out = new Float32Array(dry.length + lead + Math.round(24000 * 0.4));
  mixInto(out, dry, lead / 24000, 1.0);
  for (let t = 0; t < out.length; t += Math.round(24000 * (0.25 + r() * 0.7))) {
    const k = Math.floor(r() * SFX.length);
    mixInto(out, SFX[k], t / 24000, (k < 2 ? 0.28 : 0.18) * (0.5 + r() * 0.5));
  }
  return out;
}
function squeezeGaps(x, maxGap) {
  const f = 240;
  const n = Math.floor(x.length / f);
  const rms = new Float32Array(n);
  let top = 0;
  for (let i = 0; i < n; i++) {
    let e = 0;
    for (let k = 0; k < f; k++) e += x[i * f + k] ** 2;
    rms[i] = Math.sqrt(e / f);
    top = Math.max(top, rms[i]);
  }
  const keep = Math.max(2, Math.round(maxGap * 100));
  const parts = [];
  let from = 0;
  for (let i = 0; i < n;) {
    if (rms[i] >= top * 0.06) { i++; continue; }
    let j = i;
    while (j < n && rms[j] < top * 0.06) j++;
    if (j - i > keep && i > 0 && j < n) {
      parts.push(x.subarray(from, (i + (keep >> 1)) * f));
      from = (j - (keep >> 1)) * f;
    }
    i = j;
  }
  parts.push(x.subarray(from));
  const y = new Float32Array(parts.reduce((s, p) => s + p.length, 0));
  let o = 0;
  for (const p of parts) { y.set(p, o); o += p.length; }
  return y;
}
function tempo(x, factor) {
  const dir = mkdtempSync(path.join(os.tmpdir(), 'pace-'));
  const a = path.join(dir, 'in.f32');
  const b = path.join(dir, 'out.f32');
  writeFileSync(a, Buffer.from(x.buffer, x.byteOffset, x.byteLength));
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'f32le', '-ar', '24000', '-ac', '1', '-i', a, '-af', `atempo=${factor}`, '-f', 'f32le', b]);
  const buf = readFileSync(b);
  rmSync(dir, { recursive: true, force: true });
  return new Float32Array(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength));
}
const PA_PLAN = { intro: ['click'], outro: ['click'], lines: [{ pause: 0.15, hang: 1.2 }], fx: { wear: 0.6, room: 0.8, distance: 0.55, bed: 0.25 } };

function chain(dry, l, seed) {
  const ch = l.chain ?? 'radio';
  if (ch === 'clean') return normalise(dry, 0.9);
  if (ch === 'pa') return normalise(paScene(PA_PLAN, [dry], seed), 0.9);
  const src = l.bed === 'gunfire' ? gunfire(dry, seed) : dry;
  let wet = vox(src, { wear: ch === 'far' ? 0.95 : 0.7, hiss: ch === 'far' ? 0.9 : 0.6, seed });
  if (ch === 'far') {
    wet = biquad(biquad(wet, 'highpass', 650, 0.8), 'lowpass', 2300, 0.8);
    wet = biquad(wet, 'lowpass', 2600, 0.7);
    return gain(normalise(wet, 0.9), 0.75);
  }
  return normalise(wet, 0.95);
}

const jobs = [];
for (const l of DATA.lines) {
  if (ids.length && !ids.includes(l.id)) continue;
  const n = TAKES || 1;
  for (let k = 1; k <= n; k++) {
    const name = TAKES ? `${l.id}_t${k}` : l.id;
    const out = path.join(outDir, `${name}.wav`);
    if (!FORCE && existsSync(out)) continue;
    // (a line's "take": k is the picked audition take: its single recording reuses that take's seed)
    const seedName = !TAKES && l.take ? `${l.id}_t${l.take}` : name;
    jobs.push({ l, name, out, seed: seedOf(seedName + SALT + String(l.salt ?? '')) });
  }
}
console.log(`${jobs.length} takes to record`);

async function record(j) {
  const l = j.l;
  const voice = l.voice ?? DATA.voices[l.sp];
  const settings = { stability: 0.0, similarity_boost: 0.7, ...(DATA.settings?.[l.sp] ?? {}), ...(l.settings ?? {}) };
  if (process.env.STABILITY) settings.stability = Number(process.env.STABILITY);
  const body = { text: `${l.tags ?? ''} ${l.say ?? l.ja}`.trim(), model_id: l.model ?? 'eleven_v3', voice_settings: settings, seed: j.seed };
  if (l.lang) body.language_code = l.lang;
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId(voice)}?output_format=pcm_24000`, {
      method: 'POST', headers: { 'xi-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    });
    if (res.ok) {
      let dry = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
      const pc = l.pace ?? DATA.pace?.[l.sp];
      if (pc) {
        if (pc[1]) dry = squeezeGaps(dry, pc[1]);
        if (pc[0] && pc[0] !== 1) dry = tempo(dry, pc[0]);
      }
      const wet = chain(dry, l, j.seed);
      writeFileSync(j.out, writeWav(wet));
      console.log(`  ${j.name} (${(wet.length / 24000).toFixed(2)} s, ${voice})`);
      return;
    }
    if (attempt >= (res.status === 429 ? 10 : 3) || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${(await res.text()).slice(0, 300)}`);
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
  }
}
let next = 0;
await Promise.all(Array.from({ length: Number(process.env.VOICE_JOBS ?? 4) }, async () => {
  while (next < jobs.length) {
    const j = jobs[next++];
    try { await record(j); } catch (e) { console.error(`FAILED ${j.name}: ${e.message}`); }
  }
}));
