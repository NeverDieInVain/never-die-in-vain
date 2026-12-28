// Records the free-form radio lines (no "to" field: screams, chatter, grief) straight from
// data/radio_lines.json, with the same settings and radio treatment as bark.mjs. Lines with a
// "to" are calls: their bodies come from callsigns.mjs instead.
//   node tools/voice/lines.mjs [--prefix st_] [--force] [--wear 0.7] [id ...]
// Writes audio/radio/<id>.wav (the player's own lines: <id>_<voice>.wav for every player voice; an ME line's
// "salts": {"deep": "N"} is one player voice's picked take, over the line's "salt").
// Skips files that exist unless --force. A line's "settings" add to its voice_settings (style, speaker boost). The voice is the speaker's "voice" in the speakers table
// (callsigns.voices for the player's voices).

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pcm16ToFloat, trim, vox, writeWav, normalise, readWav, rng, mixInto } from '../gpt-room/audiofx.mjs';
import { loudLine, v4Ja, v4Text } from './v4_text.mjs';
// A line's own "v4_tag" (e.g. "[commanding]", "" for none) wins over the one picked from its old tag stack.
// --tag "[x]": try another delivery tag on these lines (auditions; the line's own stays in the data)
const v4Line = (id, l0, tags) => { const l = TAG_OVERRIDE !== undefined ? { ...l0, v4_tag: TAG_OVERRIDE } : l0; return l.v4_tag !== undefined ? `${l.v4_tag} ${v4Ja(l.v4_say ?? l.ja, loudLine(id, l))}`.trim() : v4Text(tags, l.v4_say ?? l.ja, loudLine(id, l)); };
import { cleanTags, closeDriftCheck, keepConsistent, modelOf, sheetIdFor, tierOf, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const DATA = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
// Extra scripts in the same "lines" format (their own files): Tutorial 2's (data/radio_lines_tutorial.json).
for (const f of ['data/radio_lines_intro2.json', 'data/radio_lines_tutorial.json', 'data/radio_lines_story02.json', 'data/radio_lines_breach.json', 'data/radio_lines_prologue.json', 'data/radio_lines_weapons.json', 'data/radio_lines_sortie.json', 'data/radio_lines_flights.json', 'data/radio_lines_refugee.json', 'data/radio_lines_seawall.json', 'data/radio_lines_landing.json', 'data/radio_lines_horde.json', 'data/radio_lines_resupply.json', 'data/radio_lines_captain.json', 'data/radio_lines_snd.json', 'data/radio_lines_conduct.json', 'data/radio_lines_otherwing.json', 'data/radio_lines_variants.json', 'data/radio_lines_wheel.json', 'data/radio_lines_intro.json', 'data/radio_lines_sim.json', 'data/radio_lines_armynet.json', 'data/radio_lines_strike.json', 'data/radio_lines_orbital.json', 'data/radio_lines_marrow.json', 'data/radio_lines_operations.json', 'data/radio_lines_intercept.json', 'data/radio_lines_cull.json', 'data/radio_lines_incursion.json']) {
  if (existsSync(path.join(ROOT, f))) Object.assign(DATA.lines, JSON.parse(readFileSync(path.join(ROOT, f), 'utf8')).lines);
}
const argv = process.argv.slice(2);
const flag = (f) => {
  const i = argv.indexOf(f);
  if (i < 0) return null;
  const v = argv[i + 1];
  argv.splice(i, v && !v.startsWith('--') ? 2 : 1);
  return v && !v.startsWith('--') ? v : true;
};
// A switch (takes no value: never eats the id after it).
const on = (f) => {
  const i = argv.indexOf(f);
  if (i >= 0) argv.splice(i, 1);
  return i >= 0;
};
const FORCE = on('--force');
// --clean: the same take (same seed and settings) with no radio chain, trimmed and levelled only:
// a line heard in the pilot's own seat rather than over the radio (the Soldier-class in your own
// cockpit: audio/radio/seat/). Use with --outdir.
const CLEAN = on('--clean');
const TAG_OVERRIDE = flag('--tag') ?? undefined;  // --tag "[x]": audition another delivery tag (the data keeps the line's own). undefined when absent: flag()'s null went out as a spoken "null" in front of every v4 line, and lost the line's own tag (2026-12-12 to 13)
const PREFIX = flag('--prefix');
const WEAR = Number(flag('--wear') ?? 0.7);
const SALT = String(flag('--salt') ?? '');  // --salt N: a fresh take (the seed comes from the file name); a line's own "salt" keeps its picked take
// STABILITY=0.4 overrides every take's stability (a commander's measured lines; panicked combat lines stay at 0).
const ME_VOICE = flag('--me');  // --me cool: only that player voice's take of ME lines
// --persona <key>: the player's (ME) lines for a story's premade pilot only (FIREFLIES' Hotaru-4:
// callsigns.persona_voices), as <id>_<key>.wav full takes (calls too: a persona has no callsign
// clips, radio.gd plays the full take). A line with "persona": "<key>" is only ever recorded for it.
// --voice <name> / --outdir <dir>: auditions (another voice, written somewhere else).
const PERSONA = flag('--persona');
const VOICE = flag('--voice');
const OUTDIR = flag('--outdir');
const KEEP_SHEET = argv.includes('--keep-sheet') && (argv.splice(argv.indexOf('--keep-sheet'), 1), true);  // --voice audition on the character's own sheet (v4 text, settings): a recast test
const ids = argv;
if (OUTDIR) mkdirSync(path.resolve(OUTDIR), { recursive: true });

let key = process.env.ELEVENLABS_API_KEY;
if (!key) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  key = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
const voices = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': key } })).json()).voices;
const voiceId = (name) => {
  if (/^[A-Za-z0-9]{20}$/.test(String(name))) return name;  // a raw voice id (a library voice not saved to the account: the army net's Samurai / Tonatsu)
  const v = voices.find((x) => x.name.toLowerCase().startsWith(String(name).toLowerCase()));
  if (!v) throw new Error(`no voice ${name}`);
  return v.voice_id;
};
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;

const jobs = [];
const PERSONAS = DATA.callsigns.persona_voices ?? {};
for (const [id, l] of Object.entries(DATA.lines)) {
  if (l.to && !(PERSONA && l.speaker === 'ME')) continue;
  if (ids.length && !ids.includes(id)) continue;
  if (PREFIX && !ids.length && !id.startsWith(PREFIX) && !/_S\d[ab]?$/.test(id)) continue;
  if (PERSONA && l.speaker !== 'ME') continue;
  if (l.persona && PERSONA && l.persona !== PERSONA) continue;
  const pk = PERSONA ?? l.persona;
  const takes = l.speaker === 'ME' && pk
    ? [[`${id}_${pk}`, PERSONAS[pk]]]
    : l.speaker === 'ME'
    ? Object.entries(DATA.callsigns.voices).filter(([k]) => k.startsWith('ME_')).map(([k, v]) => [`${id}_${k.slice(3)}`, v])
    : [[id, DATA.speakers[l.speaker]?.voice]];
  for (const [file, voice0] of takes) {
    if (ME_VOICE && l.speaker === 'ME' && !pk && !file.endsWith('_' + ME_VOICE)) continue;
    // one player voice's own v4 delivery on a shared ME line, like its "salts": "v4_tags" / "v4_says" / "v4_louds"
    // {"h4": ...} (Kirishima's re-record 2026-12-19 left the other voices' picks alone)
    const vk = l.speaker === 'ME' ? file.slice(id.length + 1) : null;
    const lv = vk ? { ...l, ...(l.v4_tags?.[vk] !== undefined ? { v4_tag: l.v4_tags[vk] } : {}), ...(l.v4_says?.[vk] !== undefined ? { v4_say: l.v4_says[vk] } : {}), ...(l.v4_louds?.[vk] !== undefined ? { v4_loud: l.v4_louds[vk] } : {}) } : l;
    const voice = VOICE ?? voice0;
    const out = path.join(OUTDIR ? path.resolve(OUTDIR) : path.join(ROOT, 'audio/radio'), `${file}.wav`);
    if (!FORCE && existsSync(out)) continue;
    // the character's voice sheet (data/voice_sheets.json): settings, descriptor, drift check (none for an audition voice)
    const sheetId = VOICE && !KEEP_SHEET ? null : l.speaker === 'ME' ? (pk ? `ME_${pk}` : `ME_${file.slice(id.length + 1)}`) : sheetIdFor(l.speaker);
    const tags = sheetId ? cleanTags(sheetId, l.tags) : l.tags;  // (the sheet's tag_ban: CP alarmed, never panicked)
    // a v4 sheet: the docs/VOICE_PROMPTING.md text (one tag, the real Japanese); a line with no words isn't recorded
    const v4 = sheetId && modelOf(sheetId) === 'eleven_v4';
    if (v4 && !v4Line(id, lv, tags)) { console.log(`  skip ${file}: no words`); continue; }
    jobs.push({ id, file, voice, out, sheetId, tier: tierOf(tags, l.intensity), bed: l.bed, low: DATA.speakers[l.speaker]?.radio_low, settings: l.settings, dry: l.dry, pace: v4 ? undefined : l.pace ?? DATA.speakers[l.speaker]?.pace, gap: v4 ? undefined : l.max_gap ?? DATA.speakers[l.speaker]?.max_gap,  // (v4 doesn't drawl: no speed-up, the Developer 2026-11-19: 'your recordings often now sound a little fast')
      salt: SALT || String((l.speaker === 'ME' ? l.salts?.[file.slice(id.length + 1)] : undefined) ?? l.salt ?? ''), text: v4 ? v4Line(id, lv, tags) : `${tags ?? ''} ${l.say ?? l.ja}`.trim() });
  }
}
console.log(`${jobs.length} takes to record`);

// "bed": "gunfire" (a line shouted from inside a fight, e.g. the army's open-channel calls):
// bursts of machine-gun and cannon fire under the voice, before the radio chain, so the
// gunfire comes through the same mic and wear as the voice.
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

// "pace" (a line's, or its speaker's): the dry take is played faster by that factor (ffmpeg atempo:
// pitch kept) before the radio chain; "max_gap" (seconds) shortens the take's inner pauses to at most
// that. v3 ignores speed settings and drawls even when tagged [fast]: the army (2026-10-09) talks
// faster and more panicked this way.
function squeezeGaps(x, maxGap) {
  const f = 240;  // 10 ms frames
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
  // Silent runs longer than keep frames: cut out their middle (keep/2 frames stay at each side).
  const cuts = [];
  for (let i = 0; i < n;) {
    if (rms[i] >= top * 0.06) { i++; continue; }
    let j = i;
    while (j < n && rms[j] < top * 0.06) j++;
    if (j - i > keep && i > 0 && j < n) cuts.push([(i + (keep >> 1)) * f, (j - (keep >> 1)) * f]);
    i = j;
  }
  if (!cuts.length) return x;
  const xf = 120;  // 5 ms crossfade across each cut
  const removed = cuts.reduce((s, [a, b]) => s + (b - a), 0);
  const y = new Float32Array(x.length - removed);
  let o = 0;
  let from = 0;
  for (const [a, b] of [...cuts, [x.length, x.length]]) {
    const seg = x.subarray(from, a + (a < x.length ? xf : 0));
    for (let k = 0; k < seg.length; k++) {
      const fin = from > 0 && k < xf ? k / xf : 1;
      const fout = a < x.length && k >= seg.length - xf ? (seg.length - k) / xf : 1;
      y[o + k] += seg[k] * fin * fout;
    }
    o += seg.length - (a < x.length ? xf : 0);
    from = b;
  }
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
function pace(x, j) {
  let y = x;
  if (j.gap) y = squeezeGaps(y, j.gap);
  if (j.pace && j.pace !== 1) y = tempo(y, j.pace);
  return y;
}

// One take. salt: the line's (its picked take); a drift re-roll appends ~d<k> (deterministic: a re-record
// with --force walks the same re-rolls to the same kept take).
async function take(j, salt) {
  // the sheet's locked settings (eleven_v3, similarity, stability clamped to the tier's band); with no
  // sheet (an audition voice) the old defaults
  const settings = j.sheetId ? voiceSettings(j.sheetId, j.tier, { ...(j.settings ?? {}) }) : { stability: 0.0, similarity_boost: 0.7, ...(DATA.callsigns.voice_settings?.[j.voice] ?? {}), ...(j.settings ?? {}), ...(process.env.STABILITY ? { stability: Number(process.env.STABILITY) } : {}) };
  const text = j.sheetId ? withDescriptor(j.sheetId, j.text) : j.text;
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId(j.voice)}?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text, model_id: j.sheetId ? modelOf(j.sheetId) : 'eleven_v3', voice_settings: settings, seed: seedOf(j.file + salt) }),
    });
    if (res.ok) {
      const raw = trim(pcm16ToFloat(Buffer.from(await res.arrayBuffer())));
      const dry = pace(raw, j);
      // "dry": true: a live voice, not a radio call (FIREFLIES' funeral): no radio chain, just trimmed and levelled.
      const wet = j.dry || CLEAN ? normalise(dry, 0.9) : normalise(vox(j.bed === 'gunfire' ? gunfire(dry, seedOf(j.file + salt)) : dry, { wear: WEAR, hiss: 0.6, seed: seedOf(j.file + salt), low: j.low }), 0.95);
      return { x: wet, raw, dry };
    }
    if (attempt >= (res.status === 429 ? 10 : 3) || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));  // (429: the account's concurrency is shared with other jobs)
  }
}

async function record(j) {
  // the drift check (tools/voice/voice_sheet.mjs): the take as it ships vs the character's fingerprint
  const t = await keepConsistent({
    sheetId: j.sheetId, tier: j.tier, domain: j.dry || CLEAN ? 'clean' : 'radio', out: j.out, label: j.file,
    make: (a) => take(j, j.salt + (a ? `~d${a}` : '')),
  });
  writeFileSync(j.out, writeWav(t.x));
  console.log(`  ${j.file} (${(t.x.length / 24000).toFixed(2)} s, voice ${(t.raw.length / 24000).toFixed(2)} -> ${(t.dry.length / 24000).toFixed(2)} s, ${j.voice})`);
}

let next = 0;
await Promise.all(Array.from({ length: Number(process.env.VOICE_JOBS ?? 4) }, async () => {
  while (next < jobs.length) {
    const j = jobs[next++];
    try {
      await record(j);
    } catch (e) {
      console.error(`FAILED ${j.file}: ${e.message}`);
    }
  }
}));
closeDriftCheck();
