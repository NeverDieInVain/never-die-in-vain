// Modular radio calls (docs/radio_callsigns.md): records the callsign clips, the name-free
// body clips and the glue the game strings together into one call:
//   [addressee "Zero-One,"] [squelch] [self-ID "this is Zero-Four."] [squelch] [body]
//
//   node tools/voice/callsigns.mjs plan                 what would be made, and what's missing
//   node tools/voice/callsigns.mjs glue                 the squelch clips (no API)
//   node tools/voice/callsigns.mjs clips [--voice 02] [--intensity scream] [--force | --redo a,b]   callsign clips (ElevenLabs)
//   node tools/voice/callsigns.mjs bodies [id ...] [--force] [--takes N]   generated bodies
//   node tools/voice/callsigns.mjs recut [id ...] [--force]        bodies cut from existing takes
//   node tools/voice/callsigns.mjs namecut [id ...] [--force]      bodies cut from takes that open with "Taka" (data/radio_flight_calls.json)
//
// Everything is driven by data/radio_lines.json (callsigns: wings, names, voices, tags).
// Same ElevenLabs settings as bark.mjs (eleven_v3, stability 0, similarity 0.7) for every
// clip of a speaker, so the parts sound like one person in one session.
//
// Seams: each clip is cut from a CARRIER phrase spoken as a whole call ("ゼロワン、こちら
// ゼロフォー。"), at the low point of the pause found from ElevenLabs' character timestamps,
// so the name has its in-call prosody, not a word read in isolation. Bodies are cut from a
// carrier with their own delivery tags, so they start like the continuation they are. Every
// part goes through voxPart (the radio chain without click/burst, fixed bed level), so parts
// from different takes join on the same hiss. Takes land in sound-inbox/callsigns/ too (the
// whole carrier, for A/B against the assembled call).

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RATE, pcm16ToFloat, readWav, squelchGlue, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { cleanTags, closeDriftCheck, keepConsistent, modelOf, sheetIdFor, tierOf, tierOfIntensity, voiceSettings, withDescriptor } from './voice_sheet.mjs';
import { loudLine, v4Ja, v4Tag } from './v4_text.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const DATA = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
// Extra scripts in the same "lines" format (their own files): Tutorial 2's (data/radio_lines_tutorial.json).
for (const f of ['data/radio_lines_tutorial.json', 'data/radio_lines_story02.json', 'data/radio_lines_breach.json', 'data/radio_lines_prologue.json', 'data/radio_lines_weapons.json', 'data/radio_lines_sortie.json', 'data/radio_lines_flights.json', 'data/radio_lines_refugee.json', 'data/radio_lines_resupply.json', 'data/radio_lines_captain.json', 'data/radio_lines_snd.json', 'data/radio_lines_conduct.json', 'data/radio_lines_otherwing.json', 'data/radio_lines_variants.json', 'data/radio_lines_wheel.json', 'data/radio_lines_operations.json', 'data/radio_lines_landing.json', 'data/radio_lines_horde.json', 'data/radio_lines_incursion.json', 'data/radio_lines_seawall.json', 'data/radio_lines_cull.json']) {
  if (existsSync(path.join(ROOT, f))) Object.assign(DATA.lines, JSON.parse(readFileSync(path.join(ROOT, f), 'utf8')).lines);
}
// CP's lines that name Taka Flight, as calls to any flight (laid over the line of the same id, as Radio._load_lines does).
const FLIGHT_CALLS = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_flight_calls.json'), 'utf8')).lines;
for (const [id, o] of Object.entries(FLIGHT_CALLS)) if (DATA.lines[id]) DATA.lines[id] = { ...DATA.lines[id], ...o, whole: DATA.lines[id].ja };
const CS = DATA.callsigns;
const OUT = path.join(ROOT, 'audio/radio');
const TAKES = path.join(ROOT, 'sound-inbox/callsigns');
const WEAR = 0.7;
const INTENSITIES = ['calm', 'urgent', 'scream'];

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
// --redo a,b,c: re-record just these clips (basenames), with fresh seeds.
const REDO = new Set(String(flag('--redo') ?? '').split(',').filter(Boolean).map((f) => f.replace(/\.wav$/, '')));
const SALT = REDO.size ? String(Date.now() % 100000) : '';
const forced = (f) => FORCE || REDO.has(path.basename(f, '.wav'));
const ONLY_VOICE = flag('--voice');
const NTAKES = Number(flag('--takes') ?? 1);
// bodies --salt S: a fresh take for every body in the run (added to the line's own "salt")
const BODY_SALT = String(flag('--salt') ?? '');
const WING_ARG = String(flag('--wing') ?? CS.player_wing);
const ONLY_INTENSITY = flag('--intensity');
// --needed st_,me_ : record only the callsign clips the calls with these id prefixes can use
// (the player in slot 4; "leader" = every slot in the wing's "leaders", or CP).
const NEEDED = flag('--needed');
// --sortie: every callsign clip the calls a SORTIE can make use (CP, 01-03 and the player's voices; no
// story cast, no story-only lines), with the player in ANY slot 1-4 (co-op: humans take slots 1-3 too),
// for one wing (--wing) or, with --all-flights, for every FLIGHT CALLSIGN choice (callsigns.flights).
const SORTIE = on('--sortie');
const ALL_FLIGHTS = on('--all-flights');
// bodies --prefix st_ : every generated body whose id starts with it.
const PREFIX = flag('--prefix');
const DRY = on('--dry');  // clips: list the carriers, record nothing
const [cmd, ...ids] = argv;

// ---- names ----

let WING = WING_ARG;
let wing = CS.wings[WING];
let WING_SIZE = Number(wing.size ?? 4);
let SLOTS = Array.from({ length: WING_SIZE }, (_, i) => i + 1);
function setWing(w) {
  WING = w;
  wing = CS.wings[WING];
  if (!wing) throw new Error(`no wing ${w} in callsigns.wings`);
  WING_SIZE = Number(wing.size ?? 4);
  SLOTS = Array.from({ length: WING_SIZE }, (_, i) => i + 1);
}
const slotName = (n) => ({ key: `${WING.toLowerCase()}${n}`, say: wing.say + CS.numbers.ja[n - 1] });
const named = (k) => ({ key: k, say: CS.names[k].say });
/** A name key (player/leader/cp/all/slot:N/self) as seen by `speaker` with the player in `mySlot`. */
function resolve(to, speaker, mySlot = 4) {
  const self = CS.self[speaker];
  if (to === 'self') return resolve(self, speaker, mySlot);
  if (to === 'player') return slotName(mySlot);
  // two addressees ("Zero-4, Zero-2, take those Laser-class!": the game joins two to-clips); the carrier says both
  if (to === 'pair') return { key: 'pair', say: slotName(mySlot).say + '、' + slotName(mySlot === 2 ? 3 : 2).say, pair: [slotName(mySlot), slotName(mySlot === 2 ? 3 : 2)] };
  if (to === 'flight') return { key: WING.toLowerCase(), say: wing.say };  // the whole flight by name ("Zero, weapons free!")
  if (to === 'leader') return self === 'slot:1' || (speaker === 'ME' && mySlot === 1) ? named('cp') : slotName(1);
  if (to.startsWith('slot:')) return slotName(Number(to.slice(5)));
  return named(to);
}

/** Voice keys: CP, 01, 02, 03, KU and ME_<id> for each player voice. */
function voices() {
  return Object.keys(CS.voices).filter((v) => !ONLY_VOICE || v === ONLY_VOICE || v.toLowerCase() === String(ONLY_VOICE).toLowerCase());
}
const speakerOf = (v) => (v.startsWith('ME_') ? 'ME' : v);
const fileVoice = (v) => v.toLowerCase();
/** Who this voice can address (a voice never calls itself by the CP/KU name). */
function toNames(v) {
  const sp = speakerOf(v);
  const out = SLOTS.map(slotName);
  if (sp !== 'CP') out.push(named('cp'));
  out.push(named('all'));
  return out;
}
/** The names this voice identifies itself as (the player's pilot can sit in any slot). */
function selfNames(v) {
  const sp = speakerOf(v);
  if (sp === 'ME') return SLOTS.map(slotName);
  return [resolve(CS.self[sp], sp)];
}
const clipPath = (v, name, form, intensity) => path.join(OUT, 'cs', `${fileVoice(v)}_${name.key}_${form}_${intensity}.wav`);

// ---- ElevenLabs ----

let KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) {
  const reg = execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' });
  KEY = reg.match(/ELEVENLABS_API_KEY\s+REG_\w+\s+(\S+)/)[1];
}
let VOICE_IDS = null;
async function voiceId(name) {
  if (/^[A-Za-z0-9]{20}$/.test(String(name))) return name;  // a raw voice id (a library voice not saved to the account: Kurenai's Chihiro)
  if (!VOICE_IDS) VOICE_IDS = (await (await fetch('https://api.elevenlabs.io/v1/voices', { headers: { 'xi-api-key': KEY } })).json()).voices;
  const v = VOICE_IDS.find((x) => x.name.toLowerCase().startsWith(name.toLowerCase()));
  if (!v) throw new Error(`no voice ${name}`);
  return v.voice_id;
}

/** Dry speech plus per-character timings of `text`. */
async function speak(voiceName, text, seed, settings) {
  // settings: the character's sheet (voice_sheet.mjs voiceSettings); else callsigns.voice_settings per voice
  // settings._model: a v4 sheet's takes (docs/VOICE_PROMPTING.md); everything else stays eleven_v3
  const { _model, ...vs } = settings ?? {};
  const body = { text, model_id: _model ?? 'eleven_v3', voice_settings: settings ? vs : { stability: 0.0, similarity_boost: 0.7, ...(CS.voice_settings?.[voiceName] ?? {}) } };
  if (seed !== undefined) body.seed = seed;
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${await voiceId(voiceName)}/with-timestamps?output_format=pcm_24000`, {
      method: 'POST',
      headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (res.ok) {
      const j = await res.json();
      const a = j.alignment;
      return { x: pcm16ToFloat(Buffer.from(j.audio_base64, 'base64')), chars: a.characters, t0: a.character_start_times_seconds, t1: a.character_end_times_seconds };
    }
    if (attempt >= 3 || (res.status !== 429 && res.status < 500)) throw new Error(`ElevenLabs ${res.status}: ${await res.text()}`);
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
  }
}

// ---- cutting ----

const S = (t) => Math.max(0, Math.round(t * RATE));
function rms(x, a, n) {
  let s = 0;
  for (let i = a; i < a + n && i < x.length; i++) s += x[i] * x[i];
  return Math.sqrt(s / n);
}
/** The quietest 10 ms in [t0, t1] (seconds): where a cut can't be heard. */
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
const SILENT = 0.004; // dry TTS output between words is near digital silence
const FRAME = S(0.005);
/** Middle of the longest run (>= 15 ms) of silent 5 ms frames in [t0, t1], or null. */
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
/** The end of the nearest silent run (>= 20 ms) before `t`, looking back up to `span` s. */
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
function tighten(x, lead, tail) {
  let p = 0;
  for (const v of x) p = Math.max(p, Math.abs(v));
  // Low enough to keep a soft シ/ス/ひ onset (a quiet fricative, mostly above the radio band).
  const th = Math.max(0.003, p * 0.012);
  let a = 0;
  let b = x.length - 1;
  while (a < b && Math.abs(x[a]) < th) a++;
  while (b > a && Math.abs(x[b]) < th) b--;
  return x.slice(Math.max(0, a - S(lead)), Math.min(x.length, b + S(tail)));
}

/**
 * Speak a carrier made of segments [{text, say?, kind}] and return each segment's dry audio,
 * cut in the pauses between them. kind 'tag' segments (v3 audio tags) are not returned.
 */
async function carrier(voiceName, segs, seed, settings) {
  const spoken = segs.map((s) => s.say ?? s.text);
  const text = spoken.join('');
  const r = await speak(voiceName, text, seed, settings);
  // Character index ranges of each segment (alignment is per input character).
  let at = 0;
  const ranges = spoken.map((s) => {
    const rg = [at, at + s.length];
    at += s.length;
    return rg;
  });
  const isSpeech = (c) => !/[\s、。！？!?,.…ーッっ\]\[]/.test(c);
  const lastSpeech = (a, b) => {
    for (let i = b - 1; i >= a; i--) if (isSpeech(r.chars[i])) return i;
    return b - 1;
  };
  const firstSpeech = (a, b) => {
    for (let i = a; i < b; i++) if (isSpeech(r.chars[i])) return i;
    return a;
  };
  // The end of a segment's sound includes its long vowels and glottal stops (ゼロスリー).
  const lastSound = (a, b) => {
    for (let i = b - 1; i >= a; i--) if (!/[\s、。！？!?,.…\]\[]/.test(r.chars[i])) return i;
    return b - 1;
  };
  const real = segs.map((s, i) => [s, ranges[i]]).filter(([s]) => s.kind !== 'tag');
  // v3 often opens with a gasp or a wordless scream before the first word: keep a breath of
  // it, not the whole wind-up. Cut at the true silence nearest the first word (timestamps
  // run late on soft consonants: シ, ス), never inside it.
  const first = r.t0[firstSpeech(...real[0][1])];
  const lead = silenceBefore(r.x, first + 0.03, 0.4);
  const cuts = [lead ?? (first > 0.4 ? quietest(r.x, first - 0.4, first - 0.1) : 0)];
  // A voiceless フ is quieter than SILENT: the "silence" found before the first word can be the フ
  // itself. Back off so it stays in (the clip's tighten keeps the lead: see makeClips).
  if (/^[フふ]/.test(real[0][0].say ?? real[0][0].text)) cuts[0] = Math.max(0, cuts[0] - S(0.15));
  for (let k = 0; k + 1 < real.length; k++) {
    const endA = r.t1[lastSound(...real[k][1])];
    const startB = r.t0[firstSpeech(...real[k + 1][1])];
    // Timings are loose by ~50 ms either way: look a little past both, and prefer the middle
    // of the longest real silence in there; with none (a run-on shout), the quietest point.
    cuts.push(silenceIn(r.x, endA - 0.03, Math.max(startB, endA) + 0.06) ?? quietest(r.x, endA - 0.01, startB + 0.01));
  }
  cuts.push(r.x.length);
  const parts = real.map(([s], k) => ({ seg: s, x: r.x.slice(cuts[k], cuts[k + 1]) }));
  return { parts, whole: r.x };
}

/**
 * Write a game clip and make Godot import it as plain 16-bit PCM (compress/mode=0): the game
 * joins call parts sample by sample, which a compressed (QOA) import would not allow.
 */
function writePcm(file, buf) {
  writeFileSync(file, buf);
  const imp = file + '.import';
  if (existsSync(imp)) writeFileSync(imp, readFileSync(imp, 'utf8').replace(/^compress\/mode=\d+/m, 'compress/mode=0'));
  else writeFileSync(imp, '[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\ncompress/mode=0\n');
}

function writeClip(file, x, seed) {
  mkdirSync(path.dirname(file), { recursive: true });
  writePcm(file, writeWav(voxPart(x, { wear: WEAR, seed })));
}
const seedOf = (s) => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7) % 100000;
const punct = { calm: ['、', '。'], urgent: ['！', '！'], scream: ['ッ！', 'ッ！'] };
function tagsFor(v, intensity) {
  const sp = speakerOf(v);
  return `${CS.speaker_tags?.[sp] && intensity === 'calm' ? CS.speaker_tags[sp] + ' ' : ''}${CS.carrier_tags[intensity]} `;
}
/**
 * Callsigns as a voice should be given them. Some voices read katakana loanwords in English
 * ("Zero three"); for those (callsigns.kana_voices) the name is spelt in hiragana instead.
 */
function sayAs(v, s) {
  if (!(CS.kana_voices ?? []).includes(v)) return s;
  return [...s].map((c) => (c >= 'ァ' && c <= 'ヶ' ? String.fromCharCode(c.charCodeAt(0) - 0x60) : c)).join('');
}
const FILLER = { calm: 'りょうかい。', urgent: 'けんざい！', scream: 'ひだん！' };

// ---- commands ----

async function pool(jobs, n = 4) {
  let i = 0;
  const run = async () => {
    while (i < jobs.length) {
      const j = jobs[i++];
      try {
        await j();
      } catch (e) {
        console.error('FAILED:', e.message);
      }
    }
  };
  await Promise.all(Array.from({ length: n }, run));
}

/** Plan the callsign carriers: every to-clip, and every from-clip, of every voice. */
function clipJobs() {
  if (SORTIE && ALL_FLIGHTS) {
    const all = [];
    for (const f of CS.flights.choices) {
      setWing(f);
      all.push(...neededJobs());
    }
    return all;
  }
  if (NEEDED || SORTIE) return neededJobs();
  const jobs = [];
  for (const v of voices()) {
    for (const intensity of INTENSITIES.filter((x) => !ONLY_INTENSITY || x === ONLY_INTENSITY)) {
      const selves = selfNames(v);
      const needFrom = new Set(selves.map((s) => s.key));
      let rot = 0;
      for (const A of toNames(v)) {
        const options = selves.filter((s) => s.key !== A.key);
        const Sx = options.length ? options[rot++ % options.length] : null;
        const toFile = clipPath(v, A, 'to', intensity);
        const fromFile = Sx ? clipPath(v, Sx, 'from', intensity) : null;
        const wantFrom = Sx && needFrom.has(Sx.key) && (forced(fromFile) || !existsSync(fromFile));
        if (Sx) needFrom.delete(Sx.key);
        const writeTo = forced(toFile) || !existsSync(toFile);
        if (!writeTo && !wantFrom) continue;
        jobs.push({ v, intensity, A, Sx, toFile, writeTo, fromFile: wantFrom ? fromFile : null });
      }
    }
  }
  return jobs;
}

/**
 * Only what the calls whose ids start with the --needed prefixes can use: their addressees (the
 * player in slot 4; a "leader" call to every slot in wing.leaders and to CP) and self-IDs, at each
 * call's own intensity. Each self-ID rides in a carrier with one of that voice's addressees.
 */
/** A call a sortie can make: a sortie speaker's, not a story's own (st_ but st_sj_, tu2_) nor the retired op's (lj_). */
const SORTIE_SPEAKERS = ['CP', '01', '02', '03', 'ME'];
const sortieCall = (id, l) => SORTIE_SPEAKERS.includes(l.speaker) && !(id.startsWith('st_') && !id.startsWith('st_sj_')) && !id.startsWith('tu2_') && !id.startsWith('lj_');

function neededJobs() {
  const prefixes = String(NEEDED ?? '').split(',').filter(Boolean);
  const leaders = wing.leaders ?? [1];
  const want = new Map(); // `${v}|${intensity}` -> {v, intensity, to: Map(key -> name), from: Map}
  for (const [id, l] of Object.entries(DATA.lines)) {
    if (!l.to) continue;
    if (SORTIE ? !sortieCall(id, l) : !prefixes.some((p) => id.startsWith(p) || id === p)) continue;
    const sp = l.speaker;
    const intensity = intensityOf(l);
    if (ONLY_INTENSITY && intensity !== ONLY_INTENSITY) continue;
    for (const v of sp === 'ME' ? meVoices() : [sp]) {
      if (ONLY_VOICE && fileVoice(v) !== fileVoice(ONLY_VOICE)) continue;
      const k = `${v}|${intensity}`;
      if (!want.has(k)) want.set(k, { v, intensity, to: new Map(), from: new Map() });
      const w = want.get(k);
      // A sortie: the player can sit in any slot (a slot a human flies has no AI voice: skipped).
      for (const mySlot of SORTIE ? [1, 2, 3, 4] : [4]) {
        if (CS.self[sp] === `slot:${mySlot}`) continue;
        // (a speaker with no callsign of its own: the army's ARMOUR / NAKAMURA LINE calling the flight by name)
        const self = CS.self[sp] ? resolve(CS.self[sp], sp, mySlot) : { key: '-', say: '' };
        const tos = l.to === 'leader' ? (SORTIE ? [resolve('leader', sp, mySlot), named('cp')] : [...leaders.map(slotName), named('cp')]) : l.to === 'pair' ? SLOTS.filter((n) => n !== 1).map(slotName) : [resolve(l.to, sp, mySlot)];
        for (const A of tos) if (A.key !== self.key || l.to === 'self') w.to.set(A.key, A);
        if (l.self_id) w.from.set(self.key, self);
      }
    }
  }
  const jobs = [];
  for (const w of want.values()) {
    const tos = [...w.to.values()];
    const froms = [...w.from.values()].filter((s) => forced(clipPath(w.v, s, 'from', w.intensity)) || !existsSync(clipPath(w.v, s, 'from', w.intensity)));
    const todo = tos.filter((A) => forced(clipPath(w.v, A, 'to', w.intensity)) || !existsSync(clipPath(w.v, A, 'to', w.intensity)));
    for (const A of todo) {
      const Sx = froms.find((s) => s.key !== A.key) ?? null;
      if (Sx) froms.splice(froms.indexOf(Sx), 1);
      jobs.push({ v: w.v, intensity: w.intensity, A, Sx, toFile: clipPath(w.v, A, 'to', w.intensity), writeTo: true, fromFile: Sx ? clipPath(w.v, Sx, 'from', w.intensity) : null });
    }
    for (const Sx of froms) {
      // A self-ID with no new addressee to ride with: carry it after CP (or all units).
      const A = speakerOf(w.v) === 'CP' ? named('all') : named('cp');
      jobs.push({ v: w.v, intensity: w.intensity, A, Sx, toFile: clipPath(w.v, A, 'to', w.intensity), writeTo: false, fromFile: clipPath(w.v, Sx, 'from', w.intensity) });
    }
  }
  return jobs;
}

async function makeClips() {
  const jobs = clipJobs();
  console.log(`${jobs.length} carriers to record`);
  if (DRY) {
    for (const j of jobs) console.log(`  ${j.v} ${j.intensity}: ${j.writeTo ? path.basename(j.toFile) : `(carrier ${j.A.key})`}${j.fromFile ? ' + ' + path.basename(j.fromFile) : ''}`);
    return;
  }
  await pool(
    jobs.map((j) => async () => {
      const [p1, p2] = punct[j.intensity];
      // the character's sheet (data/voice_sheets.json): locked settings, descriptor, drift check
      const sheetId = sheetIdFor(j.v);
      const tier = tierOfIntensity(j.intensity);
      const v4 = sheetId && modelOf(sheetId) === 'eleven_v4';  // (a v4 sheet: one tag, docs/VOICE_PROMPTING.md)
      const segs = [{ kind: 'tag', text: v4 ? (v4Tag(tagsFor(j.v, j.intensity), j.intensity === 'scream') ? v4Tag(tagsFor(j.v, j.intensity), j.intensity === 'scream') + ' ' : '') : withDescriptor(sheetId, tagsFor(j.v, j.intensity)) }, { kind: 'to', text: sayAs(j.v, j.A.say) + p1 }];
      if (j.Sx) segs.push({ kind: 'from', text: `こちら${sayAs(j.v, j.Sx.say)}${p2}` });
      else segs.push({ kind: 'fill', text: FILLER[j.intensity] });
      const voiceName = voiceOf(j.v);
      const settings = sheetId ? { ...voiceSettings(sheetId, tier, {}, ''), ...(v4 ? { _model: 'eleven_v4' } : {}) } : undefined;
      // one carrier take that cuts cleanly (a drift re-roll k > 0: a fresh salt ~d<k>)
      const make = async (k) => {
        for (let attempt = 0; attempt < 3; attempt++) {
          const seed = seedOf(`${j.v}${j.A.key}${j.intensity}${attempt}${SALT}${k ? `~d${k}` : ''}`);
          const { parts, whole } = await carrier(voiceName, segs, seed, settings);
          // A name that opens on a voiceless フ (フクロウ) sits under tighten's threshold for its first
          // ~80 ms: keep more lead or "Fukurou-4" comes out "...kurou-4" (Gemini QC, 2026-10-10).
          const to = tighten(parts[0].x, /^[フふ]/.test(j.A.say) ? 0.14 : 0.03, 0.05);
          const from = j.Sx ? tighten(parts[1].x, 0.02, 0.06) : null;
          const dto = to.length / RATE;
          const dfrom = from ? from.length / RATE : 1;
          // A name is under a second and a half; a self-ID is longer than "こちら".
          if (dto < 0.25 || dto > 1.6 || dfrom < 0.45 || dfrom > 2.2) {
            console.log(`  retry ${j.v} ${j.A.key} ${j.intensity}: to ${dto.toFixed(2)} s, from ${dfrom.toFixed(2)} s`);
            continue;
          }
          return { x: voxPart(whole, { wear: WEAR, seed }), to, from, dto, dfrom, seed };
        }
        return null;
      };
      // the drift check judges the whole carrier (both clips come from it; a lone name is too short to judge)
      const t = await keepConsistent({ sheetId, tier, domain: 'radio', short: true, out: j.writeTo ? j.toFile : j.fromFile, label: `cs ${j.v} ${j.A.key} ${j.intensity}`, make });
      if (!t) {
        console.error(`  GAVE UP ${j.v} ${j.A.key} ${j.intensity}`);
        return;
      }
      if (j.writeTo) writeClip(j.toFile, t.to, t.seed);
      if (j.fromFile) writeClip(j.fromFile, t.from, t.seed + 1);
      mkdirSync(TAKES, { recursive: true });
      writeFileSync(path.join(TAKES, `${fileVoice(j.v)}_${j.A.key}_${j.intensity}.wav`), writeWav(t.x));
      console.log(`  ${path.basename(j.toFile)} ${t.dto.toFixed(2)} s${j.fromFile ? `  ${path.basename(j.fromFile)} ${t.dfrom.toFixed(2)} s` : ''}`);
    }),
  );
}

function intensityOf(line) {
  if (line.intensity) return line.intensity;
  const tags = String(line.tags ?? '').toLowerCase();
  for (const lvl of ['scream', 'urgent']) if (CS.intensity_tags[lvl].some((w) => tags.includes(w))) return lvl;
  return 'calm';
}
const meVoices = () => Object.keys(CS.voices).filter((v) => v.startsWith('ME_'));
// A voice key's ElevenLabs voice: callsigns.voices, else the speaker's own (the army's: speakers.<id>.voice).
const voiceOf = (v) => CS.voices[v] ?? DATA.speakers?.[v]?.voice;
const callLines = (kind) => Object.entries(DATA.lines).filter(([id, l]) => (l.to || FLIGHT_CALLS[id]) && l.body === kind && (!ids.length || ids.includes(id)) && (!PREFIX || id.startsWith(PREFIX)));

async function makeBodies() {
  const jobs = [];
  for (const [id, l] of callLines('gen')) {
    for (const v of l.speaker === 'ME' ? meVoices() : [l.speaker]) {
      if (ONLY_VOICE && fileVoice(v) !== fileVoice(ONLY_VOICE)) continue;
      const suffix = v.startsWith('ME_') ? '_' + v.slice(3) : '';
      const file = path.join(OUT, 'body', `${id}${suffix}.wav`);
      if (!FORCE && existsSync(file)) continue;
      jobs.push({ id, l, v, file, suffix });
    }
  }
  console.log(`${jobs.length} bodies to record (${NTAKES} take(s) each)`);
  await pool(
    jobs.map((j) => async () => {
      const intensity = intensityOf(j.l);
      const [p1, p2] = punct[intensity];
      const sp = j.l.speaker;
      const sheetId = sheetIdFor(j.v);
      const tier = tierOf(j.l.tags, j.l.intensity);
      const v4 = sheetId && modelOf(sheetId) === 'eleven_v4';  // (a v4 sheet: one tag, the real Japanese, docs/VOICE_PROMPTING.md)
      const settings = sheetId ? { ...voiceSettings(sheetId, tier, {}, ''), ...(v4 ? { _model: 'eleven_v4' } : {}) } : undefined;
      const tg = sheetId ? cleanTags(sheetId, j.l.tags) : j.l.tags;
      const vt = j.l.v4_tag !== undefined ? j.l.v4_tag : v4Tag(tg, loudLine(j.id, j.l));  // (a line's own "v4_tag" wins, as in lines.mjs)
      const segs = [{ kind: 'tag', text: v4 ? (vt ? vt + ' ' : '') : withDescriptor(sheetId, `${tg} `) }];  // (the sheet's tag_ban: CP never panics)
      if (j.l.to) segs.push({ kind: 'to', text: sayAs(j.v, resolve(j.l.to, sp).say) + p1 });  // (none: said to all units)
      if (j.l.self_id) segs.push({ kind: 'from', text: `こちら${sayAs(j.v, resolve(CS.self[sp], sp).say)}${p2}` });
      segs.push(v4 ? { kind: 'body', text: v4Ja(j.l.v4_say ?? j.l.ja, loudLine(j.id, j.l)) } : { kind: 'body', text: j.l.ja, say: j.l.say ?? j.l.ja });
      for (let take = 1; take <= NTAKES; take++) {
        // (a line's "salt": a re-roll after QC; a drift re-roll k > 0 adds ~d<k>)
        const t = await keepConsistent({
          sheetId, tier, domain: 'radio', out: take === 1 ? j.file : null, label: `body ${j.id}${j.suffix}`,
          make: async (k) => {
            const seed = seedOf(`${j.id}${j.v}${take}${(j.suffix ? j.l.salts?.[j.suffix.slice(1)] : undefined) ?? j.l.salt ?? ""}${BODY_SALT}${k ? `~d${k}` : ''}`);
            const { parts, whole } = await carrier(voiceOf(j.v), segs, seed, settings);
            return { x: voxPart(whole, { wear: WEAR, seed }), parts, whole, seed };
          },
        });
        const { parts, whole, seed } = t;
        const body = tighten(parts[parts.length - 1].x, 0.03, 0.12);
        const name = `${j.id}${j.suffix}${NTAKES > 1 ? `_take${take}` : ''}`;
        mkdirSync(TAKES, { recursive: true });
        writeFileSync(path.join(TAKES, `${name}_whole.wav`), writeWav(voxPart(whole, { wear: WEAR, seed })));
        if (NTAKES > 1) {
          writeFileSync(path.join(TAKES, `${name}_body.wav`), writeWav(voxPart(body, { wear: WEAR, seed })));
          if (take === 1) writeClip(j.file, body, seed);
        } else writeClip(j.file, body, seed);
        console.log(`  ${name} body ${(body.length / RATE).toFixed(2)} s`);
      }
    }),
  );
}

/**
 * An existing full take is [click][0.25 s of bed][voice][20 ms bed][45 ms burst] (vox()).
 * Its voice already has no names in it, so the body is the take minus the lead-in and burst:
 * the performance the Developer already approved, no re-record.
 */
function makeRecuts() {
  let n = 0;
  for (const [id, l] of callLines('recut')) {
    const variants = l.speaker === 'ME' ? meVoices().map((v) => '_' + v.slice(3)) : [''];
    for (const suffix of variants) {
      const src = path.join(OUT, `${id}${suffix}.wav`);
      const file = path.join(OUT, 'body', `${id}${suffix}.wav`);
      if (!existsSync(src)) {
        console.error(`  no take ${src}`);
        continue;
      }
      if (!FORCE && existsSync(file)) continue;
      const x = readWav(readFileSync(src));
      const a = S(0.25 - 0.025);
      const b = x.length - S(0.045) - 2;
      // Sanity: the lead-in must be bed only (else this take isn't from vox()).
      if (rms(x, S(0.15), S(0.07)) > 0.08) console.error(`  ${id}${suffix}: lead-in is not quiet; check the cut`);
      const out = x.slice(a, b);
      // Bring it to the parts' level (voxPart peaks at 0.85).
      let p = 0;
      for (const v of out) p = Math.max(p, Math.abs(v));
      for (let i = 0; i < out.length; i++) out[i] *= 0.72 / p;
      mkdirSync(path.dirname(file), { recursive: true });
      writePcm(file, writeWav(out));
      n++;
      console.log(`  ${path.basename(file)} ${(out.length / RATE).toFixed(2)} s`);
    }
  }
  console.log(`${n} bodies re-cut`);
}

/**
 * A full take that opens with the flight's name (data/radio_flight_calls.json, body "namecut"): everything after the
 * name (and "this is CP"), cut at the quietest point of the pause speech-to-text puts there. Prints the gap's level
 * against the voice's: a high one means the words run together (listen to it).
 */
const NO_MARK = { st_sw_cp_moveup: 'カタパルト' };
async function makeNamecuts() {
  await pool(callLines('namecut').map(([id, l]) => async () => {
    const file = path.join(OUT, 'body', `${id}.wav`);
    if (!FORCE && existsSync(file)) return;
    const raw = readFileSync(path.join(OUT, `${id}.wav`));
    const form = new FormData();
    form.append('model_id', 'scribe_v1');
    form.append('language_code', 'jpn');
    form.append('timestamps_granularity', 'character');
    form.append('file', new Blob([raw], { type: 'audio/wav' }), 'take.wav');
    const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
    if (!res.ok) throw new Error(`${id}: speech-to-text ${res.status}`);
    const j = await res.json();
    const chars = j.words.flatMap((w) => w.characters ?? [{ text: w.text, start: w.start, end: w.end }]).filter((c) => c.text.trim());
    // the punctuation mark that ends the opening: the first, or the second when "this is CP" goes too
    const marks = chars.map((c, i) => [c, i]).filter(([c]) => /[、。！!,.]/.test(c.text)).map(([, i]) => i);
    // (NO_MARK: the body's first words, for a take where speech-to-text hears no pause mark after the name)
    const first = NO_MARK[id];
    const opens = first ? chars.findIndex((_, i) => chars.slice(i, i + first.length).map((c) => c.text).join('') === first) : -1;
    const k = opens > 0 ? opens - 1 : marks[/^タカ、こちらCP/.test(l.whole) ? 1 : 0];
    const x = readWav(raw);
    const t0 = /[、。！!,.]/.test(chars[k].text) ? chars[k - 1].end : chars[k].end;
    const t1 = chars[k + 1].start;
    let cut = quietest(x, t0 - 0.06, t1 + 0.06);
    // no more than 0.12 s of open channel before the first word (the call's own join makes the pause)
    const bed = rms(x, cut - S(0.01), S(0.02));
    let on = cut;
    while (on < x.length && rms(x, on, S(0.01)) < bed * 2.5) on += S(0.005);
    cut = Math.max(cut, on - S(0.12));
    const out = x.slice(cut, x.length - S(0.045) - 2);
    let p = 0;
    for (const v of out) p = Math.max(p, Math.abs(v));
    for (let i = 0; i < out.length; i++) out[i] *= 0.72 / p;
    mkdirSync(path.dirname(file), { recursive: true });
    writePcm(file, writeWav(out));
    const gap = rms(x, cut - S(0.01), S(0.02)) / rms(x, cut, x.length - cut);
    const said = (a) => a.map((c) => c.text).join('');
    console.log(`  ${id} cut ${(cut / RATE).toFixed(2)} (${t0.toFixed(2)}-${t1.toFixed(2)}) gap ${gap.toFixed(2)} | ${said(chars.slice(0, k + 1))} || ${said(chars.slice(k + 1))}`);
  }));
}

/**
 * CP's NATO alphabet and numbers (data/radio_lines_operations.json "grid"): one whole call per letter
 * ("ウェイポイントへ向かえ。ブラボー、ナイン。"), cut at its pauses into cp_grid_head, cp_nato_<letter> and
 * cp_num_<n>, so every word has its in-call prosody and any letter joins any number.
 *   pieces [bravo 9 head ...] [--force] [--salt S]     (none named: all that are missing)
 */
async function makePieces() {
  const G = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines_operations.json'), 'utf8')).grid;
  const letters = Object.keys(G.letters);
  const nums = Object.keys(G.numbers);
  const fileOf = (k) => path.join(OUT, 'body', k === 'head' ? 'cp_grid_head.wav' : G.letters[k] ? `cp_nato_${k}.wav` : `cp_num_${k}.wav`);
  const want = new Set((ids.length ? ids : ['head', ...letters, ...nums]).filter((k) => FORCE || !existsSync(fileOf(k))));
  const jobs = [];
  const rest = nums.filter((n) => want.has(n));
  let head = want.has('head');
  const add = (l, n, keep) => jobs.push({ l, n, keep });
  letters.filter((l) => want.has(l)).forEach((l, i) => {
    const n = rest.shift();
    add(l, n ?? nums[i % nums.length], [l, ...(n ? [n] : []), ...(head ? ['head'] : [])]);
    head = false;
  });
  for (const n of rest) add('bravo', n, [n]);
  if (head) add('bravo', '9', ['head']);
  console.log(`${want.size} pieces from ${jobs.length} takes`);
  const sheetId = sheetIdFor(G.speaker);
  const settings = { ...voiceSettings(sheetId, 'calm', {}, ''), _model: 'eleven_v4' };
  await pool(jobs.map((j) => async () => {
    const segs = [{ kind: 'tag', text: `${G.v4_tag} ` }, { kind: 'head', text: G.head.ja }, { kind: 'l', text: `${G.letters[j.l].ja}、` }, { kind: 'n', text: `${G.numbers[j.n].ja}。` }];
    for (let k = 0; k < 4; k++) {
      const seed = seedOf(`grid${j.l}${j.n}${BODY_SALT}${k}`);
      const { parts, whole } = await carrier(voiceOf(G.speaker), segs, seed, settings);
      const cut = parts.map((p) => tighten(p.x, 0.03, 0.06));
      const secs = cut.map((x) => x.length / RATE);
      if (secs[0] < 0.8 || secs[0] > 3 || secs[1] < 0.25 || secs[1] > 1.6 || secs[2] < 0.25 || secs[2] > 1.4) {
        console.log(`  retry ${j.l}-${j.n}: ${secs.map((s) => s.toFixed(2)).join(' / ')} s`);
        continue;
      }
      mkdirSync(TAKES, { recursive: true });
      writeFileSync(path.join(TAKES, `grid_${j.l}_${j.n}_whole.wav`), writeWav(voxPart(whole, { wear: WEAR, seed })));
      for (const key of j.keep) writeClip(fileOf(key), key === 'head' ? cut[0] : key === j.l ? cut[1] : cut[2], seed);
      console.log(`  ${j.l}-${j.n} kept ${j.keep.join(', ')}  ${secs.map((s) => s.toFixed(2)).join(' / ')} s`);
      return;
    }
    console.error(`  GAVE UP ${j.l}-${j.n}`);
  }));
  // One word peaks as high as a whole sentence, so it sounds louder: bring each to her other calls' speech level.
  for (const k of ['head', ...letters, ...nums]) {
    if (!existsSync(fileOf(k))) continue;
    const x = readWav(readFileSync(fileOf(k)));
    const n = S(0.02);
    let r = [];
    for (let i = 0; i + n <= x.length; i += n) r.push(rms(x, i, n));
    const top = Math.max(...r);
    r = r.filter((v) => v > top * 0.25);
    const g = 10 ** (-8.3 / 20) / Math.sqrt(r.reduce((a, v) => a + v * v, 0) / r.length);
    if (Math.abs(g - 1) > 0.02) writePcm(fileOf(k), writeWav(x.map((v) => Math.max(-0.98, Math.min(0.98, v * g)))));
  }
}

/**
 * CP's waypoint calls, one whole take each ("ウェイポイントへ向かえ。ブラボースリー。" -> body/cp_op_wp_bravo_3.wav): every
 * "grid" letter x "waypoint_numbers". Each take is word-checked (speech-to-text) and re-rolled till it reads right, up
 * to 5 times; the best is kept and a weak one listed.
 *   waypoints [bravo_3 ...] [--force] [--salt S]     (none named: all that are missing)
 */
async function makeWaypoints() {
  const G = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines_operations.json'), 'utf8')).grid;
  const settings = { ...voiceSettings(sheetIdFor(G.speaker), 'calm', {}, ''), _model: 'eleven_v4' };
  const norm = (t) => [...t.replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60)).replace(/ゔぃ/g, 'び').replace(/うぃ/g, 'うい').replace(/[\s、。・,.!?！？ー]/g, '')];
  const score = (want, got) => {
    const [x, y] = [norm(want), norm(got)];
    const L = Array.from({ length: x.length + 1 }, () => new Array(y.length + 1).fill(0));
    for (let i = 1; i <= x.length; i++) for (let k = 1; k <= y.length; k++) L[i][k] = x[i - 1] === y[k - 1] ? L[i - 1][k - 1] + 1 : Math.max(L[i - 1][k], L[i][k - 1]);
    return (2 * L[x.length][y.length]) / (x.length + y.length);
  };
  const hear = async (wav) => {
    for (let a = 0; a < 4; a++) {
      const form = new FormData();
      for (const [k, v] of Object.entries({ model_id: 'scribe_v1', language_code: 'jpn', tag_audio_events: 'false' })) form.append(k, v);
      form.append('file', new Blob([wav]), 'a.wav');
      const res = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': KEY }, body: form });
      if (res.ok) return (await res.json()).text ?? '';
      await new Promise((r) => setTimeout(r, 2000 * (a + 1)));
    }
    throw new Error('speech-to-text failed');
  };
  const jobs = [];
  for (const l of Object.keys(G.letters)) for (const n of G.waypoint_numbers) {
    const file = path.join(OUT, 'body', `cp_op_wp_${l}_${n}.wav`);
    if ((!ids.length || ids.includes(`${l}_${n}`)) && (FORCE || !existsSync(file))) jobs.push({ l, n, file });
  }
  console.log(`${jobs.length} waypoint calls`);
  await pool(jobs.map((j) => async () => {
    const say = `${G.head.ja}${G.letters[j.l].ja}${G.numbers[j.n].ja}。`;
    let best = null;
    for (let k = 0; k < 5 && !(best?.s >= 0.99); k++) {
      const seed = seedOf(`wp${j.l}${j.n}${BODY_SALT}${k}`);
      const { parts } = await carrier(voiceOf(G.speaker), [{ kind: 'tag', text: `${G.v4_tag} ` }, { kind: 'body', text: say }], seed, settings);
      const x = tighten(parts[0].x, 0.03, 0.12);
      const heard = await hear(writeWav(voxPart(x, { wear: WEAR, seed })));
      const s = score(say, heard);
      if (!best || s > best.s) best = { x, seed, s, heard, k };
    }
    writeClip(j.file, best.x, best.seed);
    console.log(`  ${best.s >= 0.9 ? 'ok  ' : 'WEAK'} ${j.l}_${j.n} ${best.s.toFixed(2)} take ${best.k + 1} ${(best.x.length / RATE).toFixed(2)} s | ${best.heard}`);
  }), 8);
}

function makeGlue() {
  const dir = path.join(OUT, 'glue');
  mkdirSync(dir, { recursive: true });
  // sq: a soft squelch breath at the comma of a calm call ("Zero-One, [tsh] this is Zero-Four.");
  // bed: open channel only, the pause at a calm call's full stop. Urgent and screamed calls
  // get no glue at all (the parts' bed pads overlap): one held key, one lungful of air.
  // (Gemini QC: a squelch anywhere else in one transmission reads as the key being dropped.)
  const specs = { sq_short: [0.05, 1.7, 0.025], bed_long: [0.045, 1, 0] };
  for (const [kind, [len, swell, tick]] of Object.entries(specs)) {
    for (let k = 1; k <= 3; k++) {
      writePcm(path.join(dir, `${kind}_${k}.wav`), writeWav(squelchGlue(len + (k - 2) * 0.008, 40 + k, swell, tick)));
    }
  }
  console.log('wrote 6 glue clips to audio/radio/glue');
}

function plan() {
  let have = 0;
  let want = 0;
  for (const v of Object.keys(CS.voices)) {
    for (const intensity of INTENSITIES) {
      for (const A of toNames(v)) (existsSync(clipPath(v, A, 'to', intensity)) ? have++ : 0, want++);
      for (const s of selfNames(v)) (existsSync(clipPath(v, s, 'from', intensity)) ? have++ : 0, want++);
    }
  }
  console.log(`callsign clips (wing ${WING}): ${have}/${want}`);
  let bh = 0;
  let bw = 0;
  for (const [id, l] of Object.entries(DATA.lines).filter(([, l]) => l.to)) {
    for (const suffix of l.speaker === 'ME' ? meVoices().map((v) => '_' + v.slice(3)) : ['']) {
      bw++;
      if (existsSync(path.join(OUT, 'body', `${id}${suffix}.wav`))) bh++;
      else console.log(`  missing body ${id}${suffix} (${l.body})`);
    }
  }
  console.log(`body clips: ${bh}/${bw}`);
}

if (cmd === 'plan') plan();
else if (cmd === 'glue') makeGlue();
else if (cmd === 'clips') await makeClips();
else if (cmd === 'bodies') await makeBodies();
else if (cmd === 'recut') makeRecuts();
else if (cmd === 'namecut') await makeNamecuts();
else if (cmd === 'pieces') await makePieces();
else if (cmd === 'waypoints') await makeWaypoints();
else console.log('usage: plan | glue | clips [--voice V] [--force] | bodies [id...] [--takes N] | recut [id...]   (--wing NAME)');
closeDriftCheck();
