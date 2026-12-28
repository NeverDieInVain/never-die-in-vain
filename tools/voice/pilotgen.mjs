// Voices for the GENERATED pilots (scripts/pilot_gen.gd, data/pilot_pool.json, docs/pilot_gen.md).
//
// Every pool voice records the same kit, so any generated pilot can say anything to anyone:
//   lines   the bark set (pool "lines"): free chatter, screams, and name-free BODIES of the lines that
//           start with an addressee ("{name}, drinks are on you!" / "{slot}, you're hit!")
//   slots   wing-slot callsigns in this voice: to-forms ("Taka-2,") for slots 1-4, CP and all units, and
//           from-forms ("this is Taka-3.") for slots 1-4, at calm / urgent / scream, for every pool wing
//   names   every callsign in the pool's list as an addressee ("Pepe!"), in this voice
// A speaker's line to a mate = [mate's NAME clip in the speaker's voice] + [body]; with no name clip
// (a human pilot, a voice without names yet) the game falls back to the mate's wing slot.
//
//   node tools/voice/pilotgen.mjs plan                               what exists, what's missing
//   node tools/voice/pilotgen.mjs missing [--voices a,b] [--only lines] [--cats a,b]   the missing clips as voice:clip,...
//   node tools/voice/pilotgen.mjs record [--voices a,b | --priority N] [--only lines,slots,names] [--conc 6] [--force]
//   node tools/voice/pilotgen.mjs bank [--voices a,b] [--drop voice:clip,...]   pack cached clips into the game banks
//                                     (merged into the bank's existing clips; --drop: takes that failed QC)
// Voices: the ACTIVE casting (pool voices[].active) unless --voices or --all.
//   node tools/voice/pilotgen.mjs audition <key> [<key>...]           three test lines per voice (sound-inbox/pilotgen/audition)
//
// Clips are cut from carrier phrases (tools/voice/carrier_lib.mjs, the callsigns.mjs technique) and get the
// radio part chain (voxPart), cached as 24 kHz 16-bit in sound-inbox/pilotgen/<voice>/ (not in git).
// "bank" packs a voice into ONE file the game loads lazily per roster member: audio/pilots/<voice>.wav
// (8 kHz, 8-bit: the radio chain tops out under 3 kHz and its hiss sits far above 8-bit noise) and
// audio/pilots/<voice>.json (clip -> [first sample, samples]). Godot imports it as QOA (compress 2; PilotVoice decodes the clips).

import { execFileSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { RATE, biquad, readWav, squelchGlue, voxPart, writeWav } from '../gpt-room/audiofx.mjs';
import { carrier, hira, pool, seedOf, tighten } from './carrier_lib.mjs';
import { closeDriftCheck, keepConsistent, tierOf, tierOfIntensity, voiceSettings, withDescriptor } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const CS = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8')).callsigns;
const CACHE = path.join(ROOT, 'sound-inbox/pilotgen');
const OUT = path.join(ROOT, 'audio/pilots');
const BANK_RATE = 8000;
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
const on = (f) => {
  const i = argv.indexOf(f);
  if (i >= 0) argv.splice(i, 1);
  return i >= 0;
};
const FORCE = on('--force');
// --cats a,b: only the bark lines of these categories (e.g. breach_plea,bite_scream)
const CATS_ARG = flag('--cats');
const CATS = CATS_ARG ? new Set(String(CATS_ARG).split(',')) : null;
// --redo voice:clip,voice:clip: re-roll just these takes (a fresh seed: --salt N, default the time)
const REDO_ARG = ((r) => (String(r ?? '').startsWith('@') ? readFileSync(String(r).slice(1), 'utf8').trim() : r))(flag('--redo'));  // (@file: a long list)
const REDO = new Set(String(REDO_ARG ?? '').split(',').filter(Boolean));
const SALT = String(flag('--salt') ?? (REDO.size ? Date.now() % 100000 : ''));
// clip kinds: lines, slots, names (the urgent callsign calls, name_X), calmnames (namec_X: banter's calm
// address), screamnames (names_X: a dead mate's name screamed in anguish)
const ONLY = new Set(String(flag('--only') ?? 'lines,slots,names,calmnames,screamnames').split(','));
const ALL = on('--all');  // every pool voice, retired ones too (default: the ACTIVE casting, voices[].active)
const FRESH = flag('--fresh');  // bank --fresh names_: only the cached clips whose id starts so are packed anew, the rest carried over from the bank as they are (a comma list: any of them, e.g. --fresh name_BOBO.,names_BOBO. for one new callsign: the dot ends the id)
const DROP = new Set(String(flag('--drop') ?? '').split(',').filter(Boolean));
const CONC = Number(flag('--conc') ?? 6);
const PRIORITY = flag('--priority');
const VOICE_ARG = flag('--voices');
const [cmd, ...rest] = argv;

function pickVoices() {
  if (VOICE_ARG) return String(VOICE_ARG).split(',').map((k) => POOL.voices.find((v) => v.key === k) ?? (() => { throw new Error(`no pool voice ${k}`); })());
  const pool = ALL ? POOL.voices : POOL.voices.filter((v) => v.active !== false);
  if (PRIORITY) return pool.slice(0, Number(PRIORITY));
  return pool;
}

// ---- what a voice records ----

function intensityOf(l) {
  if (l.intensity) return l.intensity;
  const tags = String(l.tags ?? '').toLowerCase();
  for (const lvl of ['scream', 'urgent']) if (CS.intensity_tags[lvl].some((w) => tags.includes(w))) return lvl;
  return 'calm';
}
const punct = { calm: ['、', '。'], urgent: ['！', '！'], scream: ['ッ！', 'ッ！'] };
const carrierTags = { calm: '[calm] [focused]', urgent: '[alarmed] [shouting] [urgent]', scream: '[screaming] [panicked] [frantic]' };
const sayFor = (v, s) => (v.kana ? hira(s) : s);
const fits = (v, l) => !l.pers || l.pers.some((p) => v.fits.includes(p));

const wingSay = (w) => CS.wings[w]?.say ?? w;
const slotName = (w, n) => ({ key: `${w.toLowerCase()}${n}`, say: wingSay(w) + CS.numbers.ja[n - 1] });
const named = (k) => ({ key: k, say: CS.names[k].say });

/** Every clip a voice needs: [{id, kind, ...}] */
function clipsFor(v) {
  const out = [];
  if (ONLY.has('lines')) {
    for (const [id, l] of Object.entries(POOL.lines)) {
      if (!fits(v, l) || (CATS && !CATS.has(id.split('.')[0])) || (l.gender && l.gender !== v.gender) || (l.voice && l.voice !== v.key)) continue;  // (voice: one voice's own words)
      // a "group" (the breach pleas): each voice records just one of the group's lines
      if (l.group) {
        const grp = Object.keys(POOL.lines).filter((k) => POOL.lines[k].group === l.group && (!POOL.lines[k].gender || POOL.lines[k].gender === v.gender));
        if ((v.group_pick?.[l.group] ?? grp[seedOf(v.key + l.group) % grp.length]) !== id) continue;
      }
      out.push({ id: `line_${id}`, kind: 'line', lid: id, l });
    }
  }
  if (ONLY.has('slots')) {
    for (const inten of INTENSITIES) {
      const wings = POOL.wings;
      for (const w of wings) {
        for (let n = 1; n <= 4; n++) {
          out.push({ id: `to_${w.toLowerCase()}${n}_${inten}`, kind: 'to', name: slotName(w, n), inten });
          out.push({ id: `from_${w.toLowerCase()}${n}_${inten}`, kind: 'from', name: slotName(w, n), inten });
        }
      }
      out.push({ id: `to_cp_${inten}`, kind: 'to', name: named('cp'), inten });
      out.push({ id: `to_all_${inten}`, kind: 'to', name: named('all'), inten });
      // Every other FLIGHT CALLSIGN a sortie can pick (radio_lines.json callsigns.flights): only what the
      // pool's calls use (docs/radio_callsigns.md): to-forms for slots 1-4 at every intensity (the player,
      // a mate by slot, the leader, their own), from-forms for the AI slots 1-3, urgent only (the leader
      // calls with a self-ID are urgent).
      for (const w of (CS.flights?.choices ?? []).filter((f) => !POOL.wings.includes(f))) {
        for (let n = 1; n <= 4; n++) {
          out.push({ id: `to_${w.toLowerCase()}${n}_${inten}`, kind: 'to', name: slotName(w, n), inten });
          if (n <= 3 && inten === 'urgent') out.push({ id: `from_${w.toLowerCase()}${n}_${inten}`, kind: 'from', name: slotName(w, n), inten });
        }
      }
    }
  }
  if (ONLY.has('names')) {
    for (const c of POOL.callsigns) out.push({ id: `name_${c.en.replace(/ /g, '_')}`, kind: 'name', c });
  }
  if (ONLY.has('calmnames')) {
    for (const c of POOL.callsigns) out.push({ id: `namec_${c.en.replace(/ /g, '_')}`, kind: 'namec', c: c.ja_casual ? { ...c, ja: c.ja_casual } : c });  // ("Mav": a callsign's short form, banter only)
  }
  if (ONLY.has('screamnames')) {
    for (const c of POOL.callsigns) out.push({ id: `names_${c.en.replace(/ /g, '_')}`, kind: 'names', c });
  }
  return out;
}
const cachePath = (v, id) => path.join(CACHE, v.key, `${id}.wav`);
// Had: in the cache, or already in the voice's bank (a machine or worktree without the old cache records
// only what's new; "bank" carries the rest over).
const _banked = new Map();
const inBank = (v, id) => {
  if (!_banked.has(v.key)) {
    const f = path.join(OUT, `${v.key}.json`);
    _banked.set(v.key, new Set(existsSync(f) ? Object.keys(JSON.parse(readFileSync(f, 'utf8')).clips) : []));
  }
  return _banked.get(v.key).has(id);
};
const have = (v, id) => existsSync(cachePath(v, id)) || inBank(v, id);

function save(v, id, x, seed) {
  mkdirSync(path.join(CACHE, v.key), { recursive: true });
  writeFileSync(cachePath(v, id), writeWav(voxPart(v.tempo ? atempo(x, v.tempo) : x, { wear: WEAR, seed })));
}

// A pool voice's "tempo" (e.g. 1.12): its takes sped up by that much, pitch kept (ffmpeg atempo). For a voice whose
// delivery runs slow (Sawaro, the Developer 2026-11-18: "far too slow"); his bank and cache were stretched once to match.
function atempo(x, f) {
  const dir = path.join(CACHE, '_tmp');
  mkdirSync(dir, { recursive: true });
  const i = path.join(dir, `t${process.pid}_in.wav`);
  const o = path.join(dir, `t${process.pid}_out.wav`);
  writeFileSync(i, writeWav(x));
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', i, '-af', `atempo=${f}`, '-ar', String(RATE), '-ac', '1', o]);
  return readWav(readFileSync(o));
}
const secs = (x) => x.length / RATE;

// ---- the voice sheet (data/voice_sheets.json "pool:<key>"): one pool entry = one voice + ONE performance ----
// Every generated pilot with this voice speaks from its bank, so every request is held to the sheet: the locked
// settings (stability clamped to the tier's band), the descriptor in front of the tags, and the drift check on
// the whole carrier (voxPart, as the bank's clips ship); a take that slipped is re-rolled (seed ~d<k>).
const sheetOf = (v) => `pool:${v.key}`;
const settingsFor = (v, tier, extra = {}) => voiceSettings(sheetOf(v), tier, { ...(v.settings ?? {}), ...extra }, '');
async function checkedCarrier(v, segs, seed, settings, tier, ids, short = true) {
  const segs2 = segs.map((s, k) => (k === 0 && s.kind === 'tag' ? { ...s, text: withDescriptor(sheetOf(v), s.text) } : s));
  return keepConsistent({
    sheetId: sheetOf(v), tier, domain: 'radio', short, out: cachePath(v, ids[0]), label: `${v.key} ${ids.join(',')}`.slice(0, 120),
    make: async (k) => {
      const sd = k ? seedOf(`${seed}~d${k}`) : seed;
      const r = await carrier(v.voice_id ?? v.name, segs2, sd, settings);  // (voice_id: a library voice by id)
      return { ...r, x: voxPart(r.whole, { wear: WEAR, seed: sd }) };
    },
  });
}

// ---- recording jobs ----

/** A line: free-form = the whole take; addressed = the body after a sample addressee (and self-ID). */
function lineJob(v, c) {
  return async () => {
    const l = c.l;
    const inten = intensityOf(l);
    const [p1, p2] = punct[inten];
    // v.boost: extra delivery tags for a voice that reads slow (Mei, Kuon: never sleepy)
    const tags = String(l.tags).replace('their lungs', v.gender === 'male' ? 'his lungs' : 'her lungs');  // (v3 acts the pronoun)
    // v.boost_tier {scream: "...", shout: "..."}: extra tags for that tier only (Hiromi's screams read too calm, 2026-10-20)
    const tierBoost = v.boost_tier?.[tierOf(l.tags, inten === 'scream' ? 'scream' : l.intensity)];
    // v.boost_combat: extra tags on a combat call only (a line with "combat": THE RESCUE's, 2026-11-08: a voice that read
    // them like a calm briefing twice), the voice's other lines untouched
    const combatBoost = l.combat && v.boost_combat ? v.boost_combat + ' ' : '';
    const segs = [{ kind: 'tag', text: `${v.boost ? v.boost + ' ' : ''}${tierBoost ? tierBoost + ' ' : ''}${combatBoost}${tags} ` }];
    if (l.to) {
      const addr = l.to === 'name' ? 'ペペ' : l.to === 'player' ? 'ゼロフォー' : l.to === 'leader' ? 'ゼロワン' : l.to === 'self' ? 'ゼロスリー' : l.to === 'pair' ? 'ゼロフォー、ゼロツー' : 'ゼロツー';
      segs.push({ kind: 'to', text: sayFor(v, addr) + p1 });
      if (l.self_id) segs.push({ kind: 'from', text: `こちら${sayFor(v, 'ゼロスリー')}${p2}` });
    }
    segs.push({ kind: 'body', text: l.ja, say: l.say });  // (say: the spoken text, v3 tags inside it)
    const salt = REDO.has(`${v.key}:${c.id}`) ? SALT : '';
    for (let attempt = 0; attempt < 4; attempt++) {
      const seed = seedOf(`${v.key}${c.id}${attempt}${salt}`);
      const tier = tierOf(l.tags, inten === 'scream' ? 'scream' : l.intensity);
      const { parts, whole } = await checkedCarrier(v, segs, seed, settingsFor(v, tier, { ...(l.settings ?? {}), ...(v.line_settings?.[c.lid.split('.')[0]] ?? {}) }), tier, [c.id], false);
      // a free line is the whole take (a lead cut can take a soft first mora: うん, し...); an addressed one, its body
      const body = tighten(l.to ? parts[parts.length - 1].x : whole, 0.03, 0.12);
      const d = secs(body);
      const chars = [...l.ja].length;
      const [lo, hi] = [l.min_s ?? 0.25, l.max_s ?? 2.5 + chars * 0.35];
      if (d < lo || d > hi) {
        console.log(`  retry ${v.key} ${c.id}: ${d.toFixed(2)} s (want ${lo}-${hi})`);
        continue;
      }
      save(v, c.id, body, seed);
      if (l.trim_onset) {
        // a scream the game cuts off a second or two in: it must open AT its peak (trim_onset.py)
        execFileSync('python', [path.join(ROOT, 'tools/voice/trim_onset.py'), '--max', String(l.trim_onset), '--level', String(l.trim_level ?? 0.45), cachePath(v, c.id)], { stdio: 'ignore' });
        const kept = readWav(readFileSync(cachePath(v, c.id))).length / RATE;
        if (kept < (l.min_s ?? 0)) {
          console.log(`  retry ${v.key} ${c.id}: ${kept.toFixed(2)} s after the onset trim`);
          continue;
        }
      }
      console.log(`  ${v.key} ${c.id} ${d.toFixed(2)} s`);
      return;
    }
    console.error(`  GAVE UP ${v.key} ${c.id}`);
  };
}

/** Slot callsigns: [to A][from S] pairs, two pairs per carrier, one intensity per carrier. */
function slotJobs(v, todo) {
  const jobs = [];
  for (const inten of INTENSITIES) {
    const tos = todo.filter((c) => c.kind === 'to' && c.inten === inten);
    const froms = todo.filter((c) => c.kind === 'from' && c.inten === inten);
    const pairs = [];
    while (tos.length || froms.length) {
      const A = tos.shift() ?? null;
      // a from-form never rides after its own slot's to-form (nobody says "Zero-2, this is Zero-2")
      let k = froms.findIndex((f) => !A || f.name.key !== A.name.key);
      const F = k >= 0 ? froms.splice(k, 1)[0] : null;
      pairs.push([A, F]);
    }
    for (let i = 0; i < pairs.length; i += 2) {
      const chunk = pairs.slice(i, i + 2);
      jobs.push(async () => {
        const [p1, p2] = punct[inten];
        const segs = [{ kind: 'tag', text: `${carrierTags[inten]} ` }];
        const want = [];
        for (const [A, F] of chunk) {
          const a = A ?? { name: slotName('ZERO', 1) };
          segs.push({ kind: 'to', text: sayFor(v, a.name.say) + p1 });
          want.push(A);
          if (F) {
            segs.push({ kind: 'from', text: `こちら${sayFor(v, F.name.say)}${p2}` });
            want.push(F);
          } else {
            segs.push({ kind: 'fill', text: { calm: 'りょうかい。', urgent: 'けんざい！', scream: 'ひだん！' }[inten] });
            want.push(null);
          }
        }
        for (let attempt = 0; attempt < 3; attempt++) {
          const seed = seedOf(`${v.key}slots${inten}${i}${attempt}${SALT}`);
          const { parts } = await checkedCarrier(v, segs, seed, settingsFor(v, tierOfIntensity(inten)), tierOfIntensity(inten), want.filter(Boolean).map((w) => w.id));
          const cut = parts.map((p, k) => tighten(p.x, k % 2 ? 0.02 : (/^[フふ]/.test(want[k]?.name?.say ?? '') ? 0.14 : 0.03), k % 2 ? 0.06 : 0.05));
          const ok = cut.every((x, k) => !want[k] || (want[k].kind === 'to' ? secs(x) >= 0.25 && secs(x) <= (inten === 'scream' ? 2.2 : 1.9) : secs(x) >= 0.45 && secs(x) <= (inten === 'scream' ? 3.3 : 3.0)));
          if (!ok) {
            console.log(`  retry ${v.key} slots ${inten} #${i}: ${cut.map((x) => secs(x).toFixed(2)).join(' ')}`);
            continue;
          }
          cut.forEach((x, k) => want[k] && save(v, want[k].id, x, seed + k));
          return;
        }
        console.error(`  GAVE UP ${v.key} slots ${inten} #${i}`);
      });
    }
  }
  return jobs;
}

const NAME_FILL = ['うしろだ！', 'きこえるか！', 'えんごする！'];
/** Names: six callsigns per carrier, each called out in a short urgent phrase ("Pepe! Behind you!"). */
function nameJobs(v, todo) {
  const jobs = [];
  for (let i = 0; i < todo.length; i += 6) {
    const chunk = todo.slice(i, i + 6);
    jobs.push(async () => {
      const segs = [{ kind: 'tag', text: '[shouting] [urgent] ' }];
      chunk.forEach((c, k) => {
        segs.push({ kind: 'name', text: sayFor(v, c.c.ja) + '！' });
        segs.push({ kind: 'fill', text: NAME_FILL[k % 3] });
      });
      for (let attempt = 0; attempt < 3; attempt++) {
        const seed = seedOf(`${v.key}names${i}${attempt}`);
        const { parts } = await checkedCarrier(v, segs, seed, settingsFor(v, 'shout'), 'shout', chunk.map((c) => c.id));
        const names = parts.filter((_, k) => k % 2 === 0).map((p) => tighten(p.x, 0.03, 0.05));
        const bad = names.findIndex((x, k) => secs(x) < 0.18 || secs(x) > 0.35 + [...chunk[k].c.ja].length * 0.22);
        if (bad >= 0) {
          console.log(`  retry ${v.key} names #${i}: ${chunk[bad].c.en} ${secs(names[bad]).toFixed(2)} s`);
          continue;
        }
        names.forEach((x, k) => save(v, chunk[k].id, x, seed + k));
        return;
      }
      // a carrier that won't cut cleanly: record its names one at a time
      for (const c of chunk) {
        const segs1 = [{ kind: 'tag', text: '[shouting] [urgent] ' }, { kind: 'name', text: sayFor(v, c.c.ja) + '！' }, { kind: 'fill', text: NAME_FILL[0] }];
        const seed = seedOf(`${v.key}${c.id}solo`);
        const { parts } = await checkedCarrier(v, segs1, seed, settingsFor(v, 'shout'), 'shout', [c.id]);
        save(v, c.id, tighten(parts[0].x, 0.03, 0.05), seed);
      }
    });
  }
  return jobs;
}

// The other two forms of a callsign: calm (banter: "Pepe, ..." at a comma, STABILITY 0.5, six to a carrier)
// and screamed (a dead mate: "PEPEEEE!" in anguish, STABILITY 0, three to a carrier). Each fill ends in
// "……": a real pause before the next name, so the cut never takes the next name's first mora.
const FORM = {
  namec: { tag: '[calm] [quiet] [tense] ', per: 6, suffix: '、', fill: ['聞こえる？……', '起きてる？……', '大丈夫？……'], settings: { stability: 0.5 }, lo: 0.18, hi: (n) => 0.45 + n * 0.22 },
  names: { tag: '[screaming in anguish] [devastated] [screaming at the top of their lungs] ', per: 3, suffix: 'ーーッ！……', fill: ['いやああッ！……', 'うそだッ！……', 'へんじしてッ！……'], settings: { stability: 0.0, style: 1.0, use_speaker_boost: true }, lo: 0.3, hi: (n) => 1.6 + n * 0.4 },
};
function formJobs(v, todo, kind) {
  // (a man's anguish from the chest: "screaming at the top of their lungs" sent the male voices up into a
  // 330-380 Hz falsetto that reads as a woman's scream: Gemini QC)
  const F = kind === 'names' && v.gender === 'male' ? { ...FORM.names, tag: '[screaming in anguish] [devastated] [voice breaking] [raw] [man screaming] ' } : FORM[kind];
  const jobs = [];
  for (let i = 0; i < todo.length; i += F.per) {
    const chunk = todo.slice(i, i + F.per);
    jobs.push(async () => {
      const segs = [{ kind: 'tag', text: F.tag }];
      chunk.forEach((c, k) => {
        segs.push({ kind: 'name', text: sayFor(v, c.c.ja) + F.suffix });
        segs.push({ kind: 'fill', text: F.fill[k % F.fill.length] });
      });
      for (let attempt = 0; attempt < 3; attempt++) {
        const seed = seedOf(`${v.key}${kind}${i}${attempt}`);
        const ftier = kind === 'names' ? 'scream' : 'calm';
        const { parts } = await checkedCarrier(v, segs, seed, settingsFor(v, ftier, F.settings), ftier, chunk.map((c) => c.id));
        const names = parts.filter((_, k) => k % 2 === 0).map((p) => tighten(p.x, 0.03, kind === 'names' ? 0.1 : 0.08));  // (a soft final ン needs the tail)
        const bad = names.findIndex((x, k) => secs(x) < F.lo || secs(x) > F.hi([...chunk[k].c.ja].length));
        if (bad >= 0) {
          console.log(`  retry ${v.key} ${kind} #${i}: ${chunk[bad].c.en} ${secs(names[bad]).toFixed(2)} s`);
          continue;
        }
        names.forEach((x, k) => save(v, chunk[k].id, x, seed + k));
        return;
      }
      for (const c of chunk) {
        // one at a time: a carrier that won't cut cleanly
        const segs1 = [{ kind: 'tag', text: F.tag }, { kind: 'name', text: sayFor(v, c.c.ja) + F.suffix }, { kind: 'fill', text: F.fill[0] }];
        const seed = seedOf(`${v.key}${c.id}solo`);
        const ftier = kind === 'names' ? 'scream' : 'calm';
        const { parts } = await checkedCarrier(v, segs1, seed, settingsFor(v, ftier, F.settings), ftier, [c.id]);
        save(v, c.id, tighten(parts[0].x, 0.03, 0.06), seed);
      }
    });
  }
  return jobs;
}

// The screamed form for the DESIGNED v4 voices (tsf_*): "HOTDOOOG!!" as a mate dies (the Developer 2026-12-10). One name to a
// carrier: [screaming], the name with its last vowel held, a real pause ("……"), then a plea that's cut off (never one opening on
// a soft う / ふ / し: carrier_lib cuts those early). Each take's words are checked by STT; the best of up to 3 rolls is kept.
// What was kept: sound-inbox/pilotgen/_screams.jsonl. It stops recording under SCREAM_FLOOR of the account's characters.
const isV4 = (v) => v.key.startsWith('tsf_');
const SCREAM_FLOOR = 40000;
const SCREAM_LOG = path.join(CACHE, '_screams.jsonl');
const EL_KEY = () => process.env.ELEVENLABS_API_KEY || execFileSync('reg', ['query', 'HKCU' + String.fromCharCode(92) + 'Environment', '/v', 'ELEVENLABS_API_KEY'], { encoding: 'utf8' }).match(/REG_\w+\s+(\S+)/)[1];
let elKey = null;
let screamsStopped = false;
let screamN = 0;
async function charsLeft() {
  const j = await (await fetch('https://api.elevenlabs.io/v1/user/subscription', { headers: { 'xi-api-key': elKey ??= EL_KEY() } })).json();
  return j.character_limit - j.character_count;
}
async function stt(x) {
  for (let k = 0; k < 8; k++) {
    const f = new FormData();
    f.append('model_id', 'scribe_v1');
    f.append('language_code', 'ja');
    f.append('file', new Blob([writeWav(x)]), 'a.wav');
    const r = await fetch('https://api.elevenlabs.io/v1/speech-to-text', { method: 'POST', headers: { 'xi-api-key': elKey ??= EL_KEY() }, body: f }).catch(() => null);
    if (r?.ok) return (await r.json()).text ?? '';
    if (r && r.status !== 429 && r.status < 500) throw new Error(`STT ${r.status}: ${(await r.text()).slice(0, 200)}`);
    await new Promise((z) => setTimeout(z, 2000 * (k + 1)));
  }
  throw new Error('STT: no answer');
}
const kata = (s) => [...s].map((c) => (c >= 'ぁ' && c <= 'ゖ' ? String.fromCharCode(c.charCodeAt(0) + 0x60) : c)).join('').replace(/[^ァ-ヶ]/g, '');
function likeness(a, b) {
  const d = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let p = d[0];
    d[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const t = d[j];
      d[j] = Math.min(d[j] + 1, d[j - 1] + 1, p + (a[i - 1] === b[j - 1] ? 0 : 1));
      p = t;
    }
  }
  return 1 - d[b.length] / Math.max(1, a.length, b.length);
}
function screamV4Jobs(v, todo) {
  return todo.map((c) => async () => {
    if (screamsStopped) return;
    if (screamN++ % 100 === 0) {
      const left = await charsLeft();
      console.log(`  (${screamN} screams, ${left} characters left)`);
      if (left < SCREAM_FLOOR) {
        screamsStopped = true;
        console.log(`STOPPED: only ${left} characters left`);
        return;
      }
    }
    const name = `${c.c.ja.replace(/ー*$/, '').replace(/(ン?)$/, 'ーー$1')}！！……`;
    const fill = v.gender === 'male' ? 'おい、返事しろ！' : 'ねえ、返事して！';
    const segs = [{ kind: 'tag', text: '[screaming] ' }, { kind: 'name', text: name }, { kind: 'fill', text: fill }];
    let best = null;
    for (let k = 0; k < 3; k++) {
      const seed = seedOf(`${v.key}${c.id}v4${k}${REDO.size ? SALT : ''}`);
      const { parts, whole } = await carrier(v.voice_id, segs, seed, { model: 'eleven_v4', stability: 0.5, similarity_boost: 0.75 });
      const x = tighten(parts[0].x, 0.03, 0.1);
      const heard = await stt(whole);
      const at = heard.search(/[！!。、？?…,]/);
      const head = at > 0 ? heard.slice(0, at) : heard;
      const plea = /返事|へんじ/.test(heard);
      const n = [...c.c.ja].length;
      const d = secs(x);
      let pk = 0;
      for (const a of x) pk = Math.max(pk, Math.abs(a));
      const tail = x.slice(-Math.round(RATE * 0.03));
      const end = 20 * Math.log10(Math.sqrt(tail.reduce((q, a) => q + a * a, 0) / Math.max(1, tail.length)) / Math.max(pk, 1e-6) + 1e-6);
      // (kanji or Latin in what it heard can't be compared by sound: "?" — neither a pass nor a fail)
      const like = /[一-龯a-zA-Z]/.test(head) ? null : likeness(kata(head), kata(c.c.ja));
      const why = [];
      if (!plea) why.push('plea');
      if (d < 0.45 || d > 1.7 + n * 0.22) why.push('length');
      if (end > -30) why.push('end');
      if (like !== null && like < 0.5) why.push('name');
      const score = (plea ? 2 : 0) + (like ?? 0.6) * 2 - (why.includes('length') ? 2 : 0) - (why.includes('end') ? 1 : 0);
      if (!best || score > best.score) best = { x, seed, score, why, heard, d, roll: k };
      if (!why.length) break;
    }
    save(v, c.id, best.x, best.seed);
    appendFileSync(SCREAM_LOG, JSON.stringify({ voice: v.key, id: c.id, ja: c.c.ja, heard: best.heard, secs: +best.d.toFixed(2), roll: best.roll, bad: best.why }) + '\n');
  });
}

async function record() {
  const all = [];
  for (const v of pickVoices()) {
    const todo = clipsFor(v).filter((c) => FORCE || REDO.has(`${v.key}:${c.id}`) || (!REDO.size && !have(v, c.id)));
    if (!todo.length) continue;
    const lines = todo.filter((c) => c.kind === 'line').map((c) => lineJob(v, c));
    const slots = slotJobs(v, todo.filter((c) => c.kind === 'to' || c.kind === 'from'));
    const names = nameJobs(v, todo.filter((c) => c.kind === 'name'));
    const forms = [...formJobs(v, todo.filter((c) => c.kind === 'namec'), 'namec'), ...(isV4(v) ? screamV4Jobs(v, todo.filter((c) => c.kind === 'names')) : formJobs(v, todo.filter((c) => c.kind === 'names'), 'names'))];
    console.log(`${v.key} (${v.name}): ${todo.length} clips -> ${lines.length + slots.length + names.length + forms.length} requests`);
    all.push(...lines, ...slots, ...names, ...forms);
  }
  console.log(`${all.length} requests, ${CONC} at a time`);
  await pool(all, CONC);
  closeDriftCheck();
}

// ---- banks ----

function toBank(x) {
  // 24 kHz -> BANK_RATE: anti-alias just under the new Nyquist (the radio chain has little above 3 kHz), decimate.
  const k = RATE / BANK_RATE;
  let y = x;
  for (let n = 0; n < 3; n++) y = biquad(y, 'lowpass', BANK_RATE * 0.43, 0.7);
  const out = new Float32Array(Math.floor(y.length / k));
  for (let i = 0; i < out.length; i++) out[i] = y[Math.round(i * k)];
  return out;
}

function writeWav8(samples, rate) {
  const pcm = Buffer.alloc(samples.length);
  let r = 12345;
  for (let i = 0; i < samples.length; i++) {
    r = (r * 1103515245 + 12345) >>> 0;
    const d = ((r >>> 16) / 65536 - 0.5) * 0.9; // a whisper of dither
    pcm[i] = Math.max(0, Math.min(255, Math.round(128 + Math.max(-1, Math.min(1, samples[i])) * 127 + d)));
  }
  const h = Buffer.alloc(44);
  h.write('RIFF', 0);
  h.writeUInt32LE(36 + pcm.length, 4);
  h.write('WAVEfmt ', 8);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate, 28);
  h.writeUInt16LE(1, 32);
  h.writeUInt16LE(8, 34);
  h.write('data', 36);
  h.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([h, pcm]);
}

function writeImport(file) {
  const imp = file + '.import';
  const txt = existsSync(imp) ? readFileSync(imp, 'utf8') : '[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\ncompress/mode=2\n';
  writeFileSync(imp, txt.replace(/^compress\/mode=\d+/m, 'compress/mode=2'));
}

function bankOne(key, clips) {
  const pad = Math.round(BANK_RATE * 0.004);
  const parts = [];
  const index = {};
  let at = 0;
  for (const [id, x, banked] of clips) {
    const y = banked ? x : toBank(x);  // (banked: carried over from the bank as it was, already at BANK_RATE)
    index[id] = [at, y.length];
    parts.push(y, new Float32Array(pad));
    at += y.length + pad;
  }
  const all = new Float32Array(at);
  let o = 0;
  for (const p of parts) {
    all.set(p, o);
    o += p.length;
  }
  mkdirSync(OUT, { recursive: true });
  const file = path.join(OUT, `${key}.wav`);
  writeFileSync(file, writeWav8(all, BANK_RATE));
  writeImport(file);
  writeFileSync(path.join(OUT, `${key}.json`), JSON.stringify({ rate: BANK_RATE, bits: 8, clips: index }));
  return { n: clips.length, secs: at / BANK_RATE, bytes: all.length };
}

/** The clips of an existing bank, as [id, samples at BANK_RATE, true] (8-bit: (b - 128) / 127 round-trips exactly). */
function readBank(key) {
  const wav = path.join(OUT, `${key}.wav`);
  const idx = path.join(OUT, `${key}.json`);
  if (!existsSync(wav) || !existsSync(idx)) return [];
  const buf = readFileSync(wav);
  let at = 12;
  let data = null;
  while (at + 8 <= buf.length) {
    const id = buf.toString('ascii', at, at + 4);
    const n = buf.readUInt32LE(at + 4);
    if (id === 'data') data = buf.subarray(at + 8, at + 8 + n);
    at += 8 + n + (n & 1);
  }
  const j = JSON.parse(readFileSync(idx, 'utf8'));
  if (!data || j.bits !== 8 || j.rate !== BANK_RATE) throw new Error(`bank ${key}: not 8-bit ${BANK_RATE} Hz; refusing to rebank over it`);
  return Object.entries(j.clips).map(([id, [a, n]]) => {
    const x = new Float32Array(n);
    for (let i = 0; i < n; i++) x[i] = (data[a + i] - 128) / 127;
    return [id, x, true];
  });
}

function bank() {
  for (const v of pickVoices()) {
    const dir = path.join(CACHE, v.key);
    if (!existsSync(dir)) continue;
    const fresh = readdirSync(dir).filter((f) => f.endsWith('.wav') && (!FRESH || String(FRESH).split(',').some((p) => f.startsWith(p)))).map((f) => [f.slice(0, -4), readWav(readFileSync(path.join(dir, f)))]);
    // Everything already banked that this cache doesn't have is carried over as it is: a cache with
    // only the new clips (another machine, a worktree) must never shrink a bank to just those.
    // (2026-10-10: one did, and every pool voice lost all but its 7 new clips.)
    const have = new Set(fresh.map((c) => c[0]));
    const old = readBank(v.key).filter((c) => !have.has(c[0]));
    // --drop voice:clip,...: takes that failed QC, out of the bank (a category's other take, or its alt, plays)
    const clips = [...fresh, ...old].filter((c) => !DROP.has(`${v.key}:${c[0]}`)).sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
    const r = bankOne(v.key, clips);
    if (old.length) console.log(`  ${v.key}: ${fresh.length} from the cache, ${old.length} carried over from the bank`);
    console.log(`${v.key}: ${r.n} clips, ${r.secs.toFixed(0)} s, ${(r.bytes / 1e6).toFixed(2)} MB`);
  }
  // the glue every call shares: a squelch breath at a calm call's comma, open channel at its full stop
  const glue = [];
  for (let k = 1; k <= 3; k++) {
    glue.push([`sq_${k}`, squelchGlue(0.05 + (k - 2) * 0.008, 40 + k, 1.7, 0.025)]);
    glue.push([`bed_${k}`, squelchGlue(0.045 + (k - 2) * 0.008, 50 + k, 1, 0)]);
  }
  bankOne('_glue', glue);
}

function plan() {
  let tot = 0;
  let got = 0;
  for (const v of pickVoices()) {
    const cl = clipsFor(v);
    const n = cl.filter((c) => have(v, c.id)).length;
    const banked = existsSync(path.join(OUT, `${v.key}.json`)) ? Object.keys(JSON.parse(readFileSync(path.join(OUT, `${v.key}.json`), 'utf8')).clips).length : 0;
    console.log(`${v.key.padEnd(10)} ${v.name.padEnd(22)} cached ${String(n).padStart(4)}/${cl.length}  banked ${banked}`);
    tot += cl.length;
    got += n;
  }
  console.log(`total ${got}/${tot} clips cached`);
}

async function audition() {
  const lines = ['onme.a', 'kill.a', 'n_react_dead.a'];
  for (const key of rest) {
    const v = POOL.voices.find((x) => x.key === key);
    for (const lid of lines) {
      const l = POOL.lines[lid];
      const { parts } = await carrier(v.name, [{ kind: 'tag', text: `${l.tags} ` }, { kind: 'body', text: l.ja }], seedOf(key + lid));
      mkdirSync(path.join(CACHE, 'audition'), { recursive: true });
      writeFileSync(path.join(CACHE, 'audition', `${key}_${lid}.wav`), writeWav(voxPart(tighten(parts[0].x, 0.03, 0.1), { wear: WEAR })));
      console.log(`  ${key} ${lid}`);
    }
  }
}

// missing: voice:clip of every clip a voice should have and neither its cache nor its bank holds (the takes
// QC dropped from a bank, and lines never recorded): the list for record --redo @file --salt N.
function missing() {
  const out = [];
  for (const v of pickVoices()) for (const c of clipsFor(v)) if (!have(v, c.id)) out.push(`${v.key}:${c.id}`);
  console.log(out.join(','));
}

if (cmd === 'plan') plan();
else if (cmd === 'missing') missing();
else if (cmd === 'record') await record();
else if (cmd === 'bank') bank();
else if (cmd === 'audition') await audition();
else console.log('usage: plan | record [--voices a,b | --priority N] [--only lines,slots,names] [--conc 6] [--force] | bank [--voices a,b] | audition <key>...');
