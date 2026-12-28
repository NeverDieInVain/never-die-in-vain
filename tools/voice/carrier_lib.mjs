// Shared ElevenLabs + carrier-cutting helpers for the generated-pilot voice tool (tools/voice/pilotgen.mjs).
// The same technique as callsigns.mjs (which keeps its own copy): speak a whole phrase with character
// timestamps, then cut it into parts at the real silences between segments, so a name keeps the prosody
// it has inside a sentence. Settings: eleven_v3, stability 0, similarity 0.7 (bark.mjs).

import { execFileSync } from 'node:child_process';
import { RATE, pcm16ToFloat } from '../gpt-room/audiofx.mjs';

let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  KEY = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}

let VOICES = null;
export async function voiceId(name) {
  if (/^[A-Za-z0-9]{20}$/.test(name)) return name;  // (a raw ElevenLabs voice id: a library voice not in My Voices, e.g. pool voice kaori)
  if (!VOICES) VOICES = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': KEY } })).json()).voices;
  const v = VOICES.find((x) => x.name.toLowerCase().startsWith(name.toLowerCase()));
  if (!v) throw new Error(`no voice ${name}`);
  return v.voice_id;
}

/** Dry speech plus per-character timings of `text`. */
export async function speak(voiceName, text, seed, settings = {}) {
  const { model = 'eleven_v3', ...vs } = settings;  // (settings.model: another model, e.g. eleven_v4)
  const body = { text, model_id: model, voice_settings: { stability: 0.0, similarity_boost: 0.7, ...vs } };
  if (seed !== undefined) body.seed = seed;
  for (let attempt = 0; ; attempt++) {
    let res;
    try {
      res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${await voiceId(voiceName)}/with-timestamps?output_format=pcm_24000`, {
        method: 'POST',
        headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
    } catch (e) {
      if (attempt >= 4) throw e;
      await new Promise((r) => setTimeout(r, 3000 * (attempt + 1)));
      continue;
    }
    if (res.ok) {
      const j = await res.json();
      const a = j.alignment;
      return { x: pcm16ToFloat(Buffer.from(j.audio_base64, 'base64')), chars: a.characters, t0: a.character_start_times_seconds, t1: a.character_end_times_seconds };
    }
    // (429: the account's 5 concurrent requests are shared with any other tool running: keep waiting)
    if (attempt >= (res.status === 429 ? 20 : 4) || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, Math.min(3000 * (attempt + 1), 15000) + Math.random() * 2000));
  }
}

const S = (t) => Math.max(0, Math.round(t * RATE));
function rms(x, a, n) {
  let s = 0;
  for (let i = a; i < a + n && i < x.length; i++) s += x[i] * x[i];
  return Math.sqrt(s / n);
}
function quietest(x, t0, t1) {
  if (t1 - t0 < 0.04) {
    const m = (t0 + t1) / 2;
    t0 = m - 0.03;
    t1 = m + 0.03;
  }
  const n = S(0.01);
  let best = S(t0);
  let bv = Infinity;
  for (let i = S(t0); i + n <= Math.min(S(t1), x.length); i += S(0.0025)) {
    const v = rms(x, i, n);
    if (v < bv) {
      bv = v;
      best = i + (n >> 1);
    }
  }
  return Math.min(best, x.length);
}
const SILENT = 0.004;
const FRAME = S(0.005);
function silenceIn(x, t0, t1) {
  let best = null;
  let bestLen = S(0.015) - 1;
  let runStart = -1;
  const end = Math.min(S(t1), x.length - FRAME);
  for (let i = Math.max(0, S(t0)); i <= end; i += FRAME) {
    const quiet = rms(x, i, FRAME) < SILENT;
    if (quiet && runStart < 0) runStart = i;
    if ((!quiet || i + FRAME > end) && runStart >= 0) {
      const len = (quiet ? i + FRAME : i) - runStart;
      if (len > bestLen) {
        bestLen = len;
        best = runStart + (len >> 1);
      }
      runStart = -1;
    }
  }
  return best;
}
function silenceBefore(x, t, span) {
  let run = 0;
  for (let i = Math.min(S(t), x.length - FRAME); i >= Math.max(0, S(t - span)); i -= FRAME) {
    if (rms(x, i, FRAME) < SILENT) {
      run += FRAME;
      if (run >= S(0.02)) return i + run;
    } else run = 0;
  }
  return null;
}

/** Tighten a part's silent ends: keep `lead`/`tail` seconds around the speech. */
export function tighten(x, lead, tail) {
  let p = 0;
  for (const v of x) p = Math.max(p, Math.abs(v));
  const th = Math.max(0.003, p * 0.012);
  let a = 0;
  let b = x.length - 1;
  while (a < b && Math.abs(x[a]) < th) a++;
  while (b > a && Math.abs(x[b]) < th) b--;
  return x.slice(Math.max(0, a - S(lead)), Math.min(x.length, b + S(tail)));
}

/**
 * Speak a carrier made of segments [{text, say?, kind}] and return each segment's dry audio, cut in the
 * pauses between them. kind 'tag' segments (v3 audio tags) are not returned.
 */
export async function carrier(voiceName, segs, seed, settings = {}) {
  const spoken = segs.map((s) => s.say ?? s.text);
  const r = await speak(voiceName, spoken.join(''), seed, settings);
  let at = 0;
  const ranges = spoken.map((s) => {
    const rg = [at, at + s.length];
    at += s.length;
    return rg;
  });
  const isSpeech = (c) => !/[\s、。！？!?,.…ーッっ\]\[—]/.test(c);
  const firstSpeech = (a, b) => {
    for (let i = a; i < b; i++) if (isSpeech(r.chars[i])) return i;
    return a;
  };
  const lastSound = (a, b) => {
    for (let i = b - 1; i >= a; i--) if (!/[\s、。！？!?,.…\]\[]/.test(r.chars[i])) return i;
    return b - 1;
  };
  const real = segs.map((s, i) => [s, ranges[i]]).filter(([s]) => s.kind !== 'tag');
  const first = r.t0[firstSpeech(...real[0][1])] ?? 0;
  const lead = silenceBefore(r.x, first + 0.03, 0.4);
  // A voiceless フ (フクロウ) is quieter than SILENT: a "silence" next to it can be the フ itself, so a
  // segment that opens on one is cut early (just after what's before it), never inside it (Gemini QC).
  const soft = (s) => /^[フふシしスすヒひウうンん…]/.test(String(s.say ?? s.text).replace(/^[\s、。！？!?]+/, ''));
  const cuts = [lead ?? (first > 0.4 ? quietest(r.x, first - 0.4, first - 0.1) : 0)];
  if (soft(real[0][0])) cuts[0] = Math.max(0, cuts[0] - Math.round(0.15 * RATE));
  for (let k = 0; k + 1 < real.length; k++) {
    const endA = r.t1[lastSound(...real[k][1])];
    const startB = r.t0[firstSpeech(...real[k + 1][1])];
    if (soft(real[k + 1][0])) cuts.push(quietest(r.x, endA - 0.01, endA + 0.05));
    else cuts.push(silenceIn(r.x, endA - 0.03, Math.max(startB, endA) + 0.06) ?? quietest(r.x, endA - 0.01, startB + 0.01));
  }
  cuts.push(r.x.length);
  const parts = real.map(([s], k) => ({ seg: s, x: r.x.slice(cuts[k], cuts[k + 1]) }));
  return { parts, whole: r.x };
}

export const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

/** Katakana -> hiragana (voices that read katakana loanwords in English get Japanese names this way). */
export function hira(s) {
  return [...s].map((c) => (c >= 'ァ' && c <= 'ヶ' ? String.fromCharCode(c.charCodeAt(0) - 0x60) : c)).join('');
}

export async function pool(jobs, n = 4) {
  let i = 0;
  let done = 0;
  const run = async () => {
    while (i < jobs.length) {
      const j = jobs[i++];
      try {
        await j();
      } catch (e) {
        console.error('FAILED:', e.message);
      }
      done++;
      if (done % 25 === 0) console.log(`  ... ${done}/${jobs.length}`);
    }
  };
  await Promise.all(Array.from({ length: n }, run));
}
