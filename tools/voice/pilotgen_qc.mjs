// Listening QC for generated-pilot takes (tools/voice/pilotgen.mjs): strings the cached clips of some
// categories into contact sheets, asks Gemini (gpt-room, room "gemini", it listens) for PASS / REJECT
// per clip against the brief, and prints the rejects as a --redo list for pilotgen.mjs.
//   node tools/voice/pilotgen_qc.mjs --cats breach_plea,bite_scream [--voices a,b] [--per 8] [--only voice:clip,...]
//        [--sample N] [--seed S] [--room sound]
// --cats takes bark categories (line_<cat>.*), "bt" (every banter body), "namec" / "names" (the calm /
// screamed callsign forms) or "name" (the urgent callsign calls). --sample N: N random clips per voice.
// Prints "REDO voice:line_x,voice:line_y" at the end (nothing to redo: "REDO -").
// --per 1: one clip per message with a fresh context each (as clip_qc.mjs: no earlier takes in the
// listener's history), in the room --room names (default then "sound").

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { driftFlag } from './voice_sheet.mjs';
import { ask, CONFIG, post } from '../gpt-room/room.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const POOL = JSON.parse(readFileSync(path.join(ROOT, 'data/pilot_pool.json'), 'utf8'));
const CACHE = path.join(ROOT, 'sound-inbox/pilotgen');
const argv = process.argv.slice(2);
const arg = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 ? argv[i + 1] : d;
};
const CATS = String(arg('--cats', 'breach_plea,bite_scream')).split(',');
const VOICES = arg('--voices') ? String(arg('--voices')).split(',') : POOL.voices.filter((v) => v.active !== false).map((v) => v.key);
const PER = Number(arg('--per', 8));
const ONLY = arg('--only') ? new Set(String(arg('--only')).split(',')) : null;
const ROOM = String(arg('--room', 'gemini'));  // (a room whose history hasn't seen these takes judges fresh)
const SAMPLE = Number(arg('--sample', 0));
let seed = Number(arg('--seed', 1));
const rnd = () => ((seed = (seed * 1103515245 + 12345) >>> 0) / 4294967296);

const BRIEF = {
  breach_plea: 'BREACH PLEA: the open mic while the pilot is dragged out of the cockpit by monsters. Japanese, raw terror, begging and sobbing, about 4-8 s.',
  bite_scream: 'BITE SCREAM: a wordless, blood-curdling scream of agony that chokes and gargles as it cuts off. Must be loud from the very first sound (no lead-in breath or quiet start) and must not contain clear words.',
};
// Combat calls (THE RESCUE, docs/wing_ai.md 6; the Developer 2026-11-08: "try to stop these apathetic meeh salaryman /
// bored meeting deliveries, these are people in stressful war situations piloting complex machines, sound like it"):
// the listener is told to REJECT a calm read outright.
const COMBAT = {
  rescue_go: 'going in under fire to save a downed wingmate: DESPERATE, breathless, shouted over engines and gunfire',
  rescue_cover: 'covering a wingmate who is going in for a rescue: URGENT, shouted over gunfire, fierce',
  rescue_abort: 'calling off a rescue because there are too many monsters: DESPERATE and guilty, shouted, breathless',
  pod_grab: "has just grabbed a wingmate's escape pod in the mech's hand under fire: breathless, urgent, a burst of hope, shouted",
  pod_safe: 'has just set the escape pod down safe: RAW, SHAKY RELIEF, breathless, emotional (still in a battle)',
};
const COMBAT_RULE = ' COMBAT LINE: REJECT any flat, bored, calm, measured, polite, businesslike or monotone delivery (a "salaryman in a meeting" read); it must sound like a frightened person in a lethal fight.';
const callsignOf = (id) => POOL.callsigns.find((c) => c.en.replace(/ /g, '_') === id.replace(/^name[cs]?_/, ''));

function catOf(id) {
  if (id.startsWith('namec_')) return 'namec';
  if (id.startsWith('names_')) return 'names';
  if (id.startsWith('name_')) return 'name';
  const lid = id.replace(/^line_/, '');
  if (lid.startsWith('bt_')) return 'bt';
  return lid.split('.')[0];
}
/** What a clip should be, for the prompt. */
function brief(id) {
  const c = catOf(id);
  if (BRIEF[c]) return BRIEF[c];
  if (c === 'namec') return `CALM CALLSIGN "${callsignOf(id)?.ja}" (${callsignOf(id)?.en}): a pilot's nickname said calmly to a friend at the start of a sentence, like a comma after it; only the name, clearly pronounced, no extra words.`;
  if (c === 'names') return `SCREAMED CALLSIGN "${callsignOf(id)?.ja}" (${callsignOf(id)?.en}): a dead friend's nickname screamed in anguish, raw and stretched; only the name, recognisable, no other words.`;
  if (c === 'name') return `URGENT CALLSIGN "${callsignOf(id)?.ja}" (${callsignOf(id)?.en}): a nickname shouted urgently in combat; only the name.`;
  const l = POOL.lines[id.replace(/^line_/, '')];
  if (COMBAT[c]) return `LINE ${l.ja} = "${l.en}" ${l.tags ?? ''}. A mech pilot ${COMBAT[c]}. Natural native Japanese, the right words.${COMBAT_RULE}`;
  const addr = l.to ? ' (the body after a name: it starts mid-sentence, the name was cut off before it)' : '';
  return `LINE ${l.ja} = "${l.en}" ${l.tags ?? ''}${addr}. Natural native Japanese, the right words, the right emotion for a grim war (tense, human; never sleepy, sing-song or comic unless the line is wry).`;
}

const clips = [];
for (const key of VOICES) {
  const dir = path.join(CACHE, key);
  if (!existsSync(dir)) continue;
  let mine = [];
  for (const f of readdirSync(dir).sort()) {
    const id = f.replace(/\.wav$/, '');
    if (!CATS.includes(catOf(id))) continue;
    if (ONLY && !ONLY.has(`${key}:${id}`)) continue;
    mine.push({ key, id, file: path.join(dir, f) });
  }
  if (SAMPLE) {
    for (let i = mine.length - 1; i > 0; i--) {
      const j = Math.floor(rnd() * (i + 1));
      [mine[i], mine[j]] = [mine[j], mine[i]];
    }
    mine = mine.slice(0, SAMPLE);
  }
  clips.push(...mine);
}
const rejects = [];
const tmp = path.join(CACHE, '_qc');
mkdirSync(tmp, { recursive: true });
for (let i = 0; i < clips.length; i += PER) {
  const batch = clips.slice(i, i + PER);
  const sheet = path.join(tmp, `sheet_${i / PER}.wav`);
  execFileSync('node', [path.join(ROOT, 'tools/voice/clipsheet.mjs'), sheet, ...batch.map((c) => c.file)], { stdio: 'ignore' });
  const list = batch.map((c, k) => `${k + 1}. ${brief(c.id)} (${POOL.voices.find((v) => v.key === c.key)?.gender} voice)`).join('\n');
  const prompt = `Voice QC, please listen to the attached sheet (${batch.length} clips, a soft beep between them). Grim Japanese war game: mech pilots on the radio (a radio filter is applied on purpose).\n\nThe clips:\n${list}\n\n` +
    'For EACH clip give exactly one line starting with its number: "N: PASS" or "N: REJECT", then a few words why. REJECT wrong or missing words, mispronunciation, a non-native accent, laughing or giggling where it does not belong, a yawn or a yawning, sleepy breath, comic, flat, bored, sleepy or sing-song delivery, glitches, a cut-off word, a scream that is weak, or STILTED, CHOPPY phrasing (the sentence read one or two words at a time with a pause or an intonation reset after each little chunk, instead of flowing like real speech).';
  let reply;
  if (PER === 1) {
    // (fresh: the listener sees this message only)
    reply = '';
    const fresh = argv.includes('--room') ? ROOM : 'sound';
    for (let tries = 0; tries < 3 && !/(PASS|REJECT)/i.test(reply); tries++) {
      try {
        CONFIG.maxMessages = 1;
        CONFIG.maxAudio = 1;
        post(fresh, 'claude', prompt, { attachments: [sheet] });
        reply = (await ask(fresh, 'gemini')).map((m) => m.text).join('\n');
      } catch (e) {
        reply = `(error ${e.message})`;
      }
    }
  } else {
    const out = execFileSync('node', [path.join(ROOT, 'tools/gpt-room/cli.mjs'), 'say', prompt, sheet, '--room', ROOM], { encoding: 'utf8', maxBuffer: 1 << 24 });
    reply = out.slice(out.lastIndexOf('--- Gemini'));
  }
  batch.forEach((c, k) => {
    const m = reply.match(new RegExp(`(?:^|\\n)\\W*${k + 1}\\W*[:.)-]\\W*(PASS|REJECT)([^\\n]*)`, 'i'));
    const verdict = m ? m[1].toUpperCase() : 'UNREAD';
    console.log(`${verdict.padEnd(6)} ${c.key}:${c.id}${m ? '  ' + m[2].trim().slice(0, 100) : ''}`);
    if (verdict !== 'PASS') rejects.push(`${c.key}:${c.id}`);
  });
}
// voice drift (tools/voice/voice_sheet.mjs): carriers the fingerprint check flagged when they were recorded
for (const c of clips) {
  const d = driftFlag(c.file);
  if (!d) continue;
  console.log(`DRIFT  ${c.key}:${c.id}  vs ${d.sheet}/${d.tier}: ${d.why.join('; ')}`);
  if (!rejects.includes(`${c.key}:${c.id}`)) rejects.push(`${c.key}:${c.id}`);
}
console.log(`REDO ${rejects.length ? rejects.join(',') : '-'}`);
