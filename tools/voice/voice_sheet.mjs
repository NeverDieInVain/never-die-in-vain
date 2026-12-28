// Voice sheets (data/voice_sheets.json, docs/voice_consistency.md) for the generation tools: which sheet a
// take belongs to, its intensity tier, the locked ElevenLabs settings, the performance descriptor, and the
// DRIFT CHECK: every new take is compared to its character's fingerprint (tools/voice/voiceprint.py serve)
// before it is kept; a take that slipped into another performance is re-rolled with a fresh salt, up to
// tiers.max_attempts, then kept but FLAGGED (sound-inbox/voice_drift/flags.json, read by the QC tools).
// Every check is logged: sound-inbox/voice_drift/log.jsonl.
//
// VOICE_DRIFT=off skips the check; VOICE_DRIFT=strict fails when the checker can't run.
// VOICEPRINT_PY: the venv python (default %LOCALAPPDATA%/ndiv_voiceprint/venv/Scripts/python.exe).

import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { writeWav } from '../gpt-room/audiofx.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
export const SHEETS = JSON.parse(readFileSync(path.join(ROOT, 'data/voice_sheets.json'), 'utf8'));
const DRIFT_DIR = path.join(ROOT, 'sound-inbox/voice_drift');
const FLAGS = path.join(DRIFT_DIR, 'flags.json');

/** The sheet id for a radio speaker id ('KU', '02', 'ME_deep', 'ME_h4'), or for a pool voice key ('pool:kurea'). */
export function sheetIdFor(speakerOrKey) {
  if (SHEETS.sheets[speakerOrKey]) return speakerOrKey;
  for (const [id, s] of Object.entries(SHEETS.sheets)) if ((s.speakers ?? []).includes(speakerOrKey)) return id;
  return null;
}
/** The one sheet that uses this ElevenLabs voice name (null when none or several: then the caller must say which). */
export function sheetIdForVoice(voiceName) {
  const ids = Object.entries(SHEETS.sheets).filter(([id, s]) => s.voice.toLowerCase() === String(voiceName).toLowerCase() && !id.startsWith('pool:'));
  if (ids.length === 1) return ids[0][0];
  const pool = Object.entries(SHEETS.sheets).filter(([id, s]) => s.voice.toLowerCase() === String(voiceName).toLowerCase());
  return ids.length === 0 && pool.length === 1 ? pool[0][0] : null;
}
export const sheet = (id) => SHEETS.sheets[id];

/** calm < urgent < shout < scream from v3 tags (voice_sheets.json tiers.words); intensity 'scream' / 'urgent' as a floor. */
export function tierOf(tags, intensity) {
  if (intensity === 'scream') return 'scream';
  const t = String(tags ?? '').toLowerCase();
  for (const tier of ['scream', 'shout', 'urgent']) if (SHEETS.tiers.words[tier].some((w) => t.includes(w))) return tier;
  return intensity === 'urgent' ? 'urgent' : 'calm';
}
/** A callsign carrier's intensity (calm / urgent / scream) as a tier: its urgent tags shout. */
export const tierOfIntensity = (i) => ({ calm: 'calm', urgent: 'shout', scream: 'scream' })[i] ?? 'calm';

/**
 * The locked voice_settings for a take: eleven_v3's similarity from the sheet, stability = the line's own
 * (or STABILITY, or the sheet's default) clamped into the sheet's band for the tier; style etc. pass through.
 */
export function voiceSettings(id, tier, lineSettings = {}, envStability = process.env.STABILITY) {
  const s = sheet(id);
  if (!s) return { stability: 0.0, similarity_boost: 0.7, ...lineSettings, ...(envStability ? { stability: Number(envStability) } : {}) };
  const st = s.settings;
  // a v4 sheet (docs/VOICE_PROMPTING.md): its fixed stability (~0.5) and similarity, nothing else (no style / boost)
  if (st.model === 'eleven_v4') return { stability: st.stability_default ?? 0.5, similarity_boost: st.similarity_boost ?? 0.75 };
  let stability = envStability ? Number(envStability) : lineSettings.stability ?? st.stability_default ?? 0;
  const [lo, hi] = st.stability?.[tier] ?? [0, 1];
  if (stability < lo || stability > hi) {
    console.log(`  (sheet ${id}: stability ${stability} outside its ${tier} band ${lo}-${hi}: clamped)`);
    stability = Math.min(hi, Math.max(lo, stability));
  }
  const out = { ...lineSettings, stability, similarity_boost: st.similarity_boost ?? 0.7 };
  if (st.style !== undefined && lineSettings.style === undefined) out.style = st.style;
  if (st.style_max !== undefined && out.style !== undefined) out.style = Math.min(Number(out.style), st.style_max);  // (CP: never past it)
  return out;
}
/**
 * A line's v3 tags with the sheet's tag_ban applied ({tag: stand-in}; the Developer 2026-10-20, THE CAPTAIN'S
 * WING report #6: CP alarmed, never panicked): a banned delivery becomes its stand-in (dropped if that's there).
 */
export function cleanTags(id, tags) {
  const ban = sheet(id)?.tag_ban;
  if (!ban) return tags ?? '';
  const seen = new Set();
  const out = [];
  for (const m of String(tags ?? '').matchAll(/\[([^\]]+)\]/g)) {
    let t = m[1].trim().toLowerCase();
    if (ban[t] !== undefined) t = ban[t];
    if (!t || seen.has(t)) continue;
    seen.add(t);
    out.push(`[${t}]`);
  }
  return out.join(' ');
}
export const modelOf = (id) => sheet(id)?.settings?.model ?? 'eleven_v3';
/** The sheet's performance descriptor (v3 tags) in front of the line's own tags. */
export function withDescriptor(id, text) {
  const d = sheet(id)?.descriptor;
  return d ? `${d} ${text}` : text;
}

// ---- the drift check ----

function pythonPath() {
  if (process.env.VOICEPRINT_PY) return process.env.VOICEPRINT_PY;
  const la = process.env.LOCALAPPDATA ?? path.join(os.homedir(), 'AppData/Local');
  return path.join(la, 'ndiv_voiceprint/venv/Scripts/python.exe');
}

let SERVER = null;
let warned = false;
function server() {
  if (SERVER) return SERVER;
  const py = pythonPath();
  if (process.env.VOICE_DRIFT === 'off' || !existsSync(py)) {
    if (process.env.VOICE_DRIFT === 'strict') throw new Error(`voice drift check: no python at ${py} (docs/voice_consistency.md)`);
    if (!warned && process.env.VOICE_DRIFT !== 'off') console.log(`  (voice drift check OFF: no ${py}; docs/voice_consistency.md)`);
    warned = true;
    SERVER = { off: true };
    return SERVER;
  }
  const p = spawn(py, ['-I', path.join(ROOT, 'tools/voice/voiceprint.py'), 'serve'], { stdio: ['pipe', 'pipe', 'inherit'] });
  const waiting = new Map();
  let ready;
  const readyP = new Promise((r) => (ready = r));
  createInterface({ input: p.stdout }).on('line', (line) => {
    let j;
    try {
      j = JSON.parse(line);
    } catch {
      return;
    }
    if (j.ready) return ready();
    const w = waiting.get(j.id);
    if (w) {
      waiting.delete(j.id);
      w(j);
    }
  });
  p.on('exit', () => {
    for (const w of waiting.values()) w({ ok: null, why: ['checker exited'] });
    waiting.clear();
  });
  let n = 0;
  SERVER = {
    proc: p,
    async ask(q) {
      await readyP;
      const id = ++n;
      return new Promise((res) => {
        waiting.set(id, res);
        p.stdin.write(JSON.stringify({ ...q, id }) + '\n');
      });
    },
  };
  return SERVER;
}
/** Close the checker (call once at the end of a tool run, or the process stays alive). */
export function closeDriftCheck() {
  if (SERVER?.proc) SERVER.proc.stdin.end();
  SERVER = null;
}

let TMP = null;
/**
 * Check one take. x: Float32Array at 24 kHz (the take as it will ship: the same chain as the sheet's refs)
 * or file: a wav path. domain: 'radio' (vox / voxPart / bank), 'clean' (dry, briefings), 'pa'.
 * -> {ok: true|false|null, f0, d_st, sim, why: [...]}; ok null = no check possible (no print, no python).
 */
export async function driftCheck({ sheetId, tier, domain = 'radio', x, file, short = false }) {
  const s = server();
  if (s.off || !sheetId || !sheet(sheetId)?.fingerprint) return { ok: null, why: [s.off ? 'checker off' : `no fingerprint for ${sheetId}`] };
  let f = file;
  if (!f) {
    TMP ??= mkdtempSync(path.join(os.tmpdir(), 'drift-'));
    f = path.join(TMP, `t${Date.now()}_${Math.random().toString(36).slice(2)}.wav`);
    writeFileSync(f, writeWav(x));
  }
  const r = await s.ask({ sheet: sheetId, tier, domain, file: f, short });
  if (!file) rmSync(f, { force: true });
  return r;
}

function log(entry) {
  mkdirSync(DRIFT_DIR, { recursive: true });
  appendFileSync(path.join(DRIFT_DIR, 'log.jsonl'), JSON.stringify({ t: new Date().toISOString(), ...entry }) + '\n');
}
function setFlag(out, entry) {
  mkdirSync(DRIFT_DIR, { recursive: true });
  const rel = path.relative(ROOT, out).replace(/\\/g, '/');
  let flags = {};
  try {
    flags = JSON.parse(readFileSync(FLAGS, 'utf8'));
  } catch {}
  if (entry) flags[rel] = { t: new Date().toISOString(), ...entry };
  else delete flags[rel];
  writeFileSync(FLAGS, JSON.stringify(flags, null, 1));
}
/** The drift flag on a shipped file (QC tools: list it with the rejects), or null. */
export function driftFlag(file) {
  try {
    return JSON.parse(readFileSync(FLAGS, 'utf8'))[path.relative(ROOT, file).replace(/\\/g, '/')] ?? null;
  } catch {
    return null;
  }
}
const fmt = (r) => `f0 ${r.f0 == null ? '-' : (440 * 2 ** ((r.f0 - 69) / 12)).toFixed(0) + ' Hz'} ${r.d_st == null ? '' : (r.d_st >= 0 ? '+' : '') + r.d_st + ' st'} identity ${r.ident ?? '-'}`;

/**
 * Generate, check, re-roll. make(attempt) records one take and returns {x (as shipped), ...anything};
 * attempt 0 is the take's normal seed, attempt k > 0 must use a fresh salt (e.g. salt + '~d' + k).
 * Returns make's result for the take to keep: the first that passes, else the best-scoring one, flagged.
 * out: the file it will be written to (the flag's key); label: for the log.
 */
export async function keepConsistent({ sheetId, tier, domain = 'radio', short = false, out, label, make, attempts }) {
  const max = attempts ?? Number(process.env.VOICE_DRIFT_ATTEMPTS ?? SHEETS.tiers.max_attempts ?? 4);
  const tried = [];
  for (let a = 0; a < max; a++) {
    const take = await make(a);
    if (!take) return null;
    const r = await driftCheck({ sheetId, tier, domain, x: take.x, short });
    log({ label, out: out && path.relative(ROOT, out), sheet: sheetId, tier, domain, attempt: a, ok: r.ok, f0: r.f0, d_st: r.d_st, sim: r.sim, ident: r.ident, band: r.band, why: r.why });
    if (r.ok !== false) {
      if (a > 0) console.log(`  drift: ${label} re-rolled ${a}x, kept attempt ${a} (${fmt(r)})`);
      if (out) setFlag(out, null);
      return take;
    }
    console.log(`  drift: ${label} attempt ${a} REJECTED vs ${sheetId}/${tier}: ${r.why.join('; ')}`);
    tried.push({ take, r, a });
  }
  // none passed: keep the least-bad one and flag it for the QC report
  const sev = (r) => Math.max(0, r.band ? Math.max(r.band[0] - r.f0, r.f0 - r.band[1]) : 0) + Math.max(0, (r.floor ?? 0) - (r.ident ?? 1)) * 20;
  tried.sort((p, q) => sev(p.r) - sev(q.r));
  const best = tried[0];
  console.log(`  drift: ${label} FLAGGED after ${max} attempts (kept attempt ${best.a}: ${best.r.why.join('; ')})`);
  if (out) setFlag(out, { label, sheet: sheetId, tier, attempt: best.a, f0: best.r.f0, d_st: best.r.d_st, ident: best.r.ident, why: best.r.why });
  best.take.drift = best.r;
  return best.take;
}
