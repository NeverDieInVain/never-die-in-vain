// Sound design in plain JavaScript (no dependencies): put clean voice
// recordings through an old public-address system in a huge hall, and build
// a scene around them (static, hum, clicks, machinery).
//
// Everything is mono float audio at RATE. The PA chain is what makes a studio
// voice sound diegetic: a horn speaker's narrow band and resonances, an
// overdriven amplifier, a little warble, then a vast concrete-and-steel space
// (dense reverb plus long discrete echoes off far walls).

export const RATE = 24000;

// ---- WAV ----

export function readWav(buf) {
  // Our own PCM16 mono files (and most others): find the data chunk.
  let p = 12;
  let rate = RATE;
  let channels = 1;
  while (p < buf.length - 8) {
    const id = buf.toString('ascii', p, p + 4);
    const size = buf.readUInt32LE(p + 4);
    if (id === 'fmt ') {
      channels = buf.readUInt16LE(p + 10);
      rate = buf.readUInt32LE(p + 12);
    }
    if (id === 'data') {
      const n = Math.floor(size / 2 / channels);
      const out = new Float32Array(n);
      for (let i = 0; i < n; i++) out[i] = buf.readInt16LE(p + 8 + i * 2 * channels) / 32768;
      return rate === RATE ? out : resample(out, rate, RATE);
    }
    p += 8 + size + (size % 2);
  }
  throw new Error('no audio data in WAV');
}

export function pcm16ToFloat(pcm) {
  const out = new Float32Array(pcm.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = pcm.readInt16LE(i * 2) / 32768;
  return out;
}

export function writeWav(samples, rate = RATE) {
  const pcm = Buffer.alloc(samples.length * 2);
  for (let i = 0; i < samples.length; i++) pcm.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), i * 2);
  const h = Buffer.alloc(44);
  h.write('RIFF', 0);
  h.writeUInt32LE(36 + pcm.length, 4);
  h.write('WAVEfmt ', 8);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 2, 28);
  h.writeUInt16LE(2, 32);
  h.writeUInt16LE(16, 34);
  h.write('data', 36);
  h.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([h, pcm]);
}

function resample(x, from, to) {
  const n = Math.floor((x.length * to) / from);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = (i * from) / to;
    const j = Math.floor(t);
    const f = t - j;
    out[i] = (x[j] ?? 0) * (1 - f) + (x[j + 1] ?? 0) * f;
  }
  return out;
}

// ---- building blocks ----

/** Seeded random 0..1 (so a scene re-renders the same). */
export function rng(seed = 1) {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13;
    s ^= s >>> 17;
    s ^= s << 5;
    return (s >>> 0) / 4294967296;
  };
}

/** An RBJ biquad filter over x: lowpass, highpass, bandpass or peak (gain dB). */
export function biquad(x, type, freq, q = 0.707, gainDb = 0) {
  const w = (2 * Math.PI * freq) / RATE;
  const cos = Math.cos(w);
  const alpha = Math.sin(w) / (2 * q);
  const A = Math.pow(10, gainDb / 40);
  let b0, b1, b2, a0, a1, a2;
  if (type === 'lowpass') [b0, b1, b2, a0, a1, a2] = [(1 - cos) / 2, 1 - cos, (1 - cos) / 2, 1 + alpha, -2 * cos, 1 - alpha];
  else if (type === 'highpass') [b0, b1, b2, a0, a1, a2] = [(1 + cos) / 2, -(1 + cos), (1 + cos) / 2, 1 + alpha, -2 * cos, 1 - alpha];
  else if (type === 'bandpass') [b0, b1, b2, a0, a1, a2] = [alpha, 0, -alpha, 1 + alpha, -2 * cos, 1 - alpha];
  else [b0, b1, b2, a0, a1, a2] = [1 + alpha * A, -2 * cos, 1 - alpha * A, 1 + alpha / A, -2 * cos, 1 - alpha / A];
  const out = new Float32Array(x.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) {
    const y = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1;
    x1 = x[i];
    y2 = y1;
    y1 = y;
    out[i] = y;
  }
  return out;
}

const seconds = (s) => Math.max(0, Math.round(s * RATE));
export const silence = (s) => new Float32Array(seconds(s));

export function gain(x, g) {
  const out = new Float32Array(x.length);
  for (let i = 0; i < x.length; i++) out[i] = x[i] * g;
  return out;
}

export function peak(x) {
  let m = 0;
  for (const v of x) m = Math.max(m, Math.abs(v));
  return m;
}

export function normalise(x, to = 0.9) {
  const p = peak(x);
  return p > 0 ? gain(x, to / p) : x;
}

/** Add src into dst at a time (seconds), scaled. */
export function mixInto(dst, src, at = 0, g = 1) {
  const o = seconds(at);
  for (let i = 0; i < src.length && o + i < dst.length; i++) if (o + i >= 0) dst[o + i] += src[i] * g;
  return dst;
}

/**
 * Cut the silence off both ends (leaving a little). The end is found at a quarter of the start's
 * threshold and kept longer: a line's last sound is often its quietest (a Japanese final ん, a
 * devoiced す, a trailing breathy vowel), and the old symmetric cut chopped it, the radio chain's
 * end-of-transmission burst landing on the word (2026-10-09: Tachibana's 「手順」).
 */
export function trim(x, threshold = 0.012, keep = 0.04, tail = threshold * 0.25) {
  let a = 0;
  let b = x.length - 1;
  while (a < b && Math.abs(x[a]) < threshold) a++;
  while (b > a && Math.abs(x[b]) < tail) b--;
  return x.slice(Math.max(0, a - seconds(keep)), Math.min(x.length, b + seconds(keep * 4)));
}

function fade(x, inS, outS) {
  const out = Float32Array.from(x);
  const a = seconds(inS);
  const b = seconds(outS);
  for (let i = 0; i < a && i < out.length; i++) out[i] *= i / a;
  for (let i = 0; i < b && i < out.length; i++) out[out.length - 1 - i] *= i / b;
  return out;
}

// ---- noises ----

function white(n, rand) {
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = rand() * 2 - 1;
  return out;
}

function brown(n, rand) {
  const out = new Float32Array(n);
  let v = 0;
  for (let i = 0; i < n; i++) {
    v = (v + (rand() * 2 - 1) * 0.02) * 0.998;
    out[i] = v * 8;
  }
  return out;
}

/** Mains hum: 50 Hz and its harmonics, with a slow wobble. */
export function hum(s, level = 0.15) {
  const n = seconds(s);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const wob = 1 + 0.15 * Math.sin(2 * Math.PI * 0.3 * t);
    out[i] = level * wob * (Math.sin(2 * Math.PI * 50 * t) * 0.5 + Math.sin(2 * Math.PI * 100 * t) * 0.35 + Math.sin(2 * Math.PI * 150 * t) * 0.25 + Math.sin(2 * Math.PI * 250 * t) * 0.12);
  }
  return out;
}

/** Static: hiss with crackling pops, shaped as a burst (swell, hold, cut). */
export function crackle(s, level = 0.5, density = 60, seed = 7) {
  const rand = rng(seed);
  const n = seconds(s);
  const hiss = white(n, rand);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / n;
    const env = Math.min(1, t * 8) * Math.min(1, (1 - t) * 4);
    // Rough hiss: bursty, not a smooth wash.
    // (Kept low: steady hiss through the horn's resonances rings like a whistle.)
    const grit = rand() < 0.02 ? 3 : 1;
    out[i] = hiss[i] * 0.1 * env * grit;
    if (rand() < density / RATE) {
      // A pop: a short decaying spike.
      const amp = (rand() * 2 - 1) * (0.6 + rand());
      for (let k = 0; k < 40 && i + k < n; k++) out[i + k] += amp * Math.exp(-k / 6) * env;
    }
  }
  return gain(out, level);
}

/** A speaker clicking on or off: a sharp transient and a thump. */
export function click(level = 0.9, seed = 3) {
  const rand = rng(seed);
  const n = seconds(0.12);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    out[i] = level * (Math.exp(-t * 900) * (rand() * 2 - 1) + 0.8 * Math.exp(-t * 40) * Math.sin(2 * Math.PI * 70 * t));
  }
  return out;
}

/** A distant factory: low rumble, droning motors, far-off clanks and hisses. */
export function machinery(s, level = 0.35, seed = 11) {
  const rand = rng(seed);
  const n = seconds(s);
  let bed = biquad(brown(n, rand), 'lowpass', 180);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const lfo = 0.75 + 0.25 * Math.sin(2 * Math.PI * 0.11 * t) * Math.sin(2 * Math.PI * 0.037 * t + 1);
    out[i] = bed[i] * 0.6 * lfo + 0.12 * Math.sin(2 * Math.PI * 41 * t) * lfo + 0.06 * Math.sin(2 * Math.PI * 82.5 * t + Math.sin(t));
  }
  // Far-off clanks and steam, irregular.
  for (let t = 0.5 + rand() * 2; t < s - 1; t += 1.5 + rand() * 4) {
    if (rand() < 0.65) {
      const k = metalHit(0.9, 300 + rand() * 900, rand);
      mixInto(out, k, t, 0.25 + rand() * 0.3);
    } else {
      mixInto(out, biquad(crackle(1 + rand() * 1.5, 0.25, 0, Math.floor(rand() * 1e6)), 'bandpass', 2500, 0.6), t, 0.5);
    }
  }
  bed = hall(out, { size: 1.2, decay: 0.88, wet: 0.5, echoes: false });
  return gain(bed, level);
}

function metalHit(s, freq, rand) {
  const n = seconds(s);
  const out = new Float32Array(n);
  const partials = [1, 2.76, 5.4, 8.9].map((m) => freq * m * (0.97 + rand() * 0.06));
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    let v = 0;
    partials.forEach((f, k) => (v += Math.sin(2 * Math.PI * f * t) * Math.exp(-t * (6 + k * 5)) / (k + 1)));
    out[i] = v + (i < 200 ? (rand() * 2 - 1) * (1 - i / 200) : 0);
  }
  return out;
}

// ---- the PA and the hall ----

/**
 * An old horn loudspeaker on a failing amplifier: narrow band, honky
 * resonances, overdrive and clipped peaks, a little wow and flutter.
 * amount 0..1 is how badly worn it is.
 */
export function horn(x, amount = 0.7, seed = 5) {
  const rand = rng(seed);
  // Wow and flutter: a slowly varying delay.
  const warbled = new Float32Array(x.length);
  const base = 0.004 * RATE;
  let drift = 0;
  for (let i = 0; i < x.length; i++) {
    const t = i / RATE;
    drift = drift * 0.9995 + (rand() - 0.5) * 0.002;
    const d = base + (0.0012 * Math.sin(2 * Math.PI * 4.7 * t) + 0.0008 * Math.sin(2 * Math.PI * 0.9 * t) + drift * 0.002) * RATE * amount;
    const p = i - d;
    const j = Math.floor(p);
    const f = p - j;
    warbled[i] = (x[j] ?? 0) * (1 - f) + (x[j + 1] ?? 0) * f;
  }
  // Amplifier overdrive: soft saturation, then lopsided hard clipping (a tired output stage clips
  // one half of the wave first), and the cone rattling on loud syllables.
  const drive = 2 + 10 * amount;
  const top = 0.8 - 0.4 * amount;
  const bottom = -(0.95 - 0.25 * amount);
  let y = new Float32Array(x.length);
  const norm = Math.tanh(drive);
  let env = 0;
  for (let i = 0; i < x.length; i++) {
    const v = Math.tanh(warbled[i] * drive) / norm;
    env = Math.max(Math.abs(warbled[i]), env * 0.9985);
    const rattle = (rand() * 2 - 1) * Math.max(0, env - 0.3) * 0.9 * amount * Math.abs(v);
    y[i] = Math.max(bottom, Math.min(top, v + 0.15 * v * v + rattle));
  }
  // Horn speaker: no lows or highs, honky resonances.
  const lo = 380 + 250 * amount;
  const hi = 3400 - 900 * amount;
  y = biquad(biquad(y, 'highpass', lo, 0.8), 'highpass', lo, 0.8);
  y = biquad(biquad(y, 'lowpass', hi, 0.9), 'lowpass', hi, 0.9);
  // The thin metal horn: a hard, boxy resonance around 1 kHz, a honk above it.
  y = biquad(y, 'peak', 1150, 3, 10 * amount);
  y = biquad(y, 'peak', 900, 4, 5 * amount);
  y = biquad(y, 'peak', 2300, 2, 3 * amount);
  // Rotten wiring: the whole feed flutters with the mains.
  for (let i = 0; i < y.length; i++) y[i] *= 1 + 0.1 * amount * Math.sin((2 * Math.PI * 100 * i) / RATE + Math.sin(i / 3000));
  // A crushed, cheap-converter grit.
  const levels = 2 ** (10 - 4 * amount);
  for (let i = 0; i < y.length; i++) y[i] = Math.round(y[i] * levels) / levels;
  return y;
}

/**
 * A vast concrete-and-steel interior: a dense, long reverb (Freeverb-style
 * combs and allpasses), pre-delay, and slow discrete echoes off far walls.
 */
export function hall(x, { size = 1.6, decay = 0.92, damp = 0.35, wet = 0.6, predelay = 0.07, echoes = true, tail = 4 } = {}) {
  const n = x.length + seconds(tail);
  const input = new Float32Array(n);
  input.set(x);
  const combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617].map((d) => Math.round((d * RATE * size) / 44100));
  const allpasses = [556, 441, 341, 225].map((d) => Math.round((d * RATE) / 44100));
  const pre = seconds(predelay);
  const wetOut = new Float32Array(n);
  const bufs = combs.map((d) => new Float32Array(d));
  const idx = combs.map(() => 0);
  const lp = combs.map(() => 0);
  for (let i = 0; i < n; i++) {
    const v = (i >= pre ? input[i - pre] : 0) * 0.015;
    let s = 0;
    for (let c = 0; c < combs.length; c++) {
      const b = bufs[c];
      const o = b[idx[c]];
      lp[c] = o * (1 - damp) + lp[c] * damp;
      b[idx[c]] = v + lp[c] * decay;
      idx[c] = (idx[c] + 1) % b.length;
      s += o;
    }
    wetOut[i] = s;
  }
  let w = wetOut;
  for (const d of allpasses) {
    const b = new Float32Array(d);
    let k = 0;
    const out = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      const o = b[k];
      b[k] = w[i] + o * 0.5;
      out[i] = o - w[i] * 0.5;
      k = (k + 1) % d;
    }
    w = out;
  }
  if (echoes) {
    // Slapback off the far walls: each echo later, quieter and duller.
    const taps = [
      [0.31, 0.42],
      [0.67, 0.3],
      [1.12, 0.2],
      [1.7, 0.12],
    ];
    let echo = new Float32Array(n);
    for (const [t, g] of taps) mixInto(echo, x, t, g);
    echo = biquad(echo, 'lowpass', 2200);
    w = Float32Array.from(w, (v, i) => v + echo[i] * 0.9);
  }
  const out = new Float32Array(n);
  const dry = 1 - wet * 0.7;
  for (let i = 0; i < n; i++) out[i] = input[i] * dry + w[i] * wet;
  return out;
}

// ---- a PA announcement scene ----

/**
 * Build a PA announcement from a plan and its recorded lines (float audio, in
 * order). plan: { lines: [{ pause, after: ['crackle' | 'static' | 'hum'] }],
 * intro: [...], outro: [...], fx: { wear, room, distance, bed } }.
 */
export function paScene(plan, recordings, seed = 1) {
  const rand = rng(seed);
  const fx = { wear: 0.7, room: 0.75, distance: 0.6, bed: 0.5, ...(plan.fx ?? {}) };
  // The PA's own feed: everything that goes through the speaker, laid out in time.
  const parts = [];
  let t = 0;
  const intro = plan.intro ?? ['static', 'click'];
  for (const ev of intro) {
    if (ev === 'static') {
      parts.push([t, crackle(0.7, 0.55, 90, Math.floor(rand() * 1e6))]);
      t += 0.55;
    } else if (ev === 'click') {
      parts.push([t, click(0.9, 3)]);
      t += 0.35;
    } else if (ev === 'crackle') {
      parts.push([t, crackle(0.4, 0.35, 120, Math.floor(rand() * 1e6))]);
      t += 0.3;
    }
  }
  const onAt = Math.max(0, t - 0.3);
  recordings.forEach((rec, i) => {
    const line = plan.lines?.[i] ?? {};
    parts.push([t, gain(normalise(rec, 0.95), 1)]);
    t += rec.length / RATE;
    let pause = line.pause ?? 1.6;
    for (const ev of line.after ?? []) {
      if (ev === 'static') parts.push([t + 0.25, crackle(0.5, 0.45, 80, Math.floor(rand() * 1e6))]);
      if (ev === 'crackle') parts.push([t + 0.2, crackle(0.25, 0.3, 160, Math.floor(rand() * 1e6))]);
    }
    if (i === recordings.length - 1) pause = Math.min(Math.max(pause, line.hang ?? 2.2), 2.8);
    t += pause;
  });
  const outro = plan.outro ?? ['crackle', 'click'];
  for (const ev of outro) {
    if (ev === 'crackle' || ev === 'static') {
      parts.push([t, crackle(0.35, 0.4, 140, Math.floor(rand() * 1e6))]);
      t += 0.3;
    } else if (ev === 'click') {
      parts.push([t, click(0.8, 9)]);
      t += 0.1;
    }
  }
  const offAt = t;
  const feed = new Float32Array(seconds(t + 0.2));
  for (const [at, s] of parts) mixInto(feed, s, at);
  // The speaker's hum and hiss while it's on.
  const on = new Float32Array(feed.length);
  mixInto(on, fade(hum(offAt - onAt, 0.05), 0.05, 0.02), onAt);
  mixInto(on, fade(gain(white(seconds(offAt - onAt), rand), 0.02), 0.05, 0.02), onAt);
  for (let i = 0; i < feed.length; i++) feed[i] += on[i];

  const speaker = horn(feed, fx.wear, seed);
  const space = hall(speaker, { size: 1.2 + fx.room * 0.8, decay: 0.86 + fx.room * 0.08, wet: 0.35 + fx.distance * 0.45, tail: 2 + fx.room });
  // After the click off: the hall dies away, then a moment of machinery alone.
  const total = space.length / RATE + 0.8;
  const out = new Float32Array(seconds(total));
  mixInto(out, normalise(space, 0.8));
  if (fx.bed > 0) mixInto(out, fade(normalise(machinery(total, 1, seed + 1), 1), 1.5, 2.5), 0, fx.bed * 0.4);
  return normalise(fade(out, 0.02, 1.2), 0.89);
}

/**
 * A handheld vox / comm-bead: a voice through a cheap military radio. A
 * narrow, nasal band with a piezo bite at 2 kHz, asymmetric clipping that
 * crunches on the loud words, a carrier hiss that ducks under the voice,
 * mains hum, a click in, and a burst of white-noise squelch cut dead at the
 * end. (Numbers from Gemini's review.)
 */
/** low: the radio's low cut in Hz (a speaker's "radio_low": a fuller set for a deep voice). */
export function vox(x, { wear = 0.6, hiss = 0.5, seed = 13, low = 480 } = {}) {
  const rand = rng(seed);
  let y = x;
  for (let k = 0; k < 2; k++) y = biquad(y, 'highpass', low, 0.8);
  for (let k = 0; k < 3; k++) y = biquad(y, 'lowpass', 2750 - wear * 200, 0.8);
  y = biquad(y, 'peak', 2000, 2.7, 5);
  // Driven hard into an asymmetric clipper: odd and even harmonics, flattened peaks.
  const drive = 2 + wear * 4;
  y = normalise(y, 0.9);
  for (let i = 0; i < y.length; i++) {
    const v = y[i] * drive;
    y[i] = v > 0 ? Math.tanh(v) : 0.8 * Math.tanh(v * 1.3);
  }
  y = normalise(y, 0.9);
  // Dropouts: the signal ducks for a few milliseconds now and then.
  for (let i = 0; i < y.length; i++) {
    if (rand() < wear * 0.00004) {
      const len = Math.floor(RATE * (0.02 + rand() * 0.06));
      for (let k = 0; k < len && i + k < y.length; k++) y[i + k] *= 0.15;
      i += len;
    }
  }
  const pre = 0.25;
  const n = y.length + seconds(pre + 0.12);
  const out = new Float32Array(n);
  mixInto(out, click(0.5, seed), 0);
  mixInto(out, y, pre);
  // Carrier hiss, ducked by the voice's envelope (about -4 dB while he speaks).
  const bed = biquad(white(n, rand), 'bandpass', 1800, 0.6);
  let env = 0;
  for (let i = 0; i < n; i++) {
    const j = i - seconds(pre);
    const v = j >= 0 && j < y.length ? Math.abs(y[j]) : 0;
    env = Math.max(v, env * 0.9995);
    out[i] += bed[i] * 0.045 * hiss * (1 - Math.min(0.37, env * 0.6));
  }
  mixInto(out, hum(n / RATE, 0.04), 0);
  // End of transmission: 45 ms of raw white noise, cut on the instant.
  const end = pre + y.length / RATE + 0.02;
  const burst = gain(white(seconds(0.045), rand), 0.5);
  mixInto(out, burst, end);
  const cut = seconds(end + 0.045);
  for (let i = cut; i < n; i++) out[i] = 0;
  return normalise(out.slice(0, cut + 1), 0.89);
}

// ---- modular radio calls (callsign + body clips, glued at runtime) ----
// The same vox chain as vox() but with no click, lead-in or end burst: a part of a call
// ("Zero-One," / "this is Zero-Four." / the body) that the game glues to other parts.
// Every part gets the carrier hiss and hum at one fixed absolute level, so parts from
// different takes join without the bed jumping. pre/post: seconds of bed-only padding.

export const CALL_HISS = 0.045 * 0.6; // the bed level vox() uses at hiss 0.6
const CALL_PEAK = 0.85;

function radioBed(n, rand) {
  return biquad(white(n, rand), 'bandpass', 1800, 0.6);
}

export function voxPart(x, { wear = 0.7, seed = 13, pre = 0.025, post = 0.03 } = {}) {
  const rand = rng(seed);
  let y = x;
  for (let k = 0; k < 2; k++) y = biquad(y, 'highpass', 480, 0.8);
  for (let k = 0; k < 3; k++) y = biquad(y, 'lowpass', 2750 - wear * 200, 0.8);
  y = biquad(y, 'peak', 2000, 2.7, 5);
  const drive = 2 + wear * 4;
  y = normalise(y, 0.9);
  for (let i = 0; i < y.length; i++) {
    const v = y[i] * drive;
    y[i] = v > 0 ? Math.tanh(v) : 0.8 * Math.tanh(v * 1.3);
  }
  y = normalise(y, CALL_PEAK);
  // 4 ms fades on the voice itself so a cut never clicks (the bed carries through).
  const f = seconds(0.004);
  for (let i = 0; i < f && i < y.length; i++) {
    y[i] *= i / f;
    y[y.length - 1 - i] *= i / f;
  }
  const n = y.length + seconds(pre + post);
  const out = new Float32Array(n);
  mixInto(out, y, pre);
  const bed = radioBed(n, rand);
  let env = 0;
  for (let i = 0; i < n; i++) {
    const j = i - seconds(pre);
    const v = j >= 0 && j < y.length ? Math.abs(y[j]) : 0;
    env = Math.max(v, env * 0.9995);
    out[i] += bed[i] * CALL_HISS * (1 - Math.min(0.37, env * 0.6));
  }
  mixInto(out, hum(n / RATE, 0.04 * CALL_PEAK), 0);
  return out;
}

/**
 * The glue between two parts of a call: the carrier bed with a short swell of squelch
 * (a breath of open channel) and a faint key tick, `len` seconds long. Starts and ends at
 * the plain bed level so it crossfades into the parts either side.
 */
export function squelchGlue(len = 0.055, seed = 5, swell = 2.6, tick = 0.05) {
  const rand = rng(seed);
  const n = seconds(len);
  const out = new Float32Array(n);
  const bed = radioBed(n, rand);
  const grit = biquad(biquad(white(n, rand), 'highpass', 900, 0.7), 'lowpass', 3200, 0.7);
  for (let i = 0; i < n; i++) {
    const t = i / n;
    const env = Math.sin(Math.PI * t) ** 1.5; // 0 at both ends
    out[i] = bed[i] * CALL_HISS * (1 + (swell - 1) * env) + grit[i] * CALL_HISS * 0.5 * (swell - 1) * env;
  }
  // The tick: a tiny transient a third of the way in (a relay, not a pop).
  const at = Math.floor(n * 0.3);
  for (let k = 0; k < 48 && at + k < n; k++) out[at + k] += tick * Math.exp(-k / 7) * (rand() * 2 - 1);
  mixInto(out, hum(n / RATE, 0.04 * CALL_PEAK), 0);
  return out;
}

/**
 * A voice in a big stone space with no speaker between (tunnels, a chapel):
 * a long, dense, dark tail (no flutter of distinct echoes), the wet bus
 * low-passed at 2.3 kHz and high-passed at 160 Hz, 55 ms pre-delay, and the
 * dry voice softened so it sits in the room. size 0..1.
 */
export function space(x, size = 0.7) {
  const tail = hall(x, { size: 1.2 + size, decay: 0.9 + size * 0.05, damp: 0.6, wet: 1, predelay: 0.055, echoes: false, tail: 3 + size * 2.5 });
  let wet = biquad(tail, 'lowpass', 2300, 0.7);
  wet = biquad(wet, 'lowpass', 2300, 0.7);
  wet = biquad(wet, 'highpass', 160, 0.7);
  const dry = gain(biquad(x, 'lowpass', 9000, 0.7), 0.78);
  const out = new Float32Array(Math.max(wet.length, dry.length));
  mixInto(out, dry, 0);
  mixInto(out, normalise(wet, 0.9), 0, 0.38 + size * 0.06);
  return normalise(out, 0.89);
}
