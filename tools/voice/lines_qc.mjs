// Listening QC for radio lines (tools/voice/lines.mjs takes): strings the takes into contact sheets,
// asks Gemini (gpt-room, room "gemini", it listens) for PASS / REJECT per clip against each line's
// own brief (who says it, what it means, the tone its tags ask for), and prints the rejects.
//   node tools/voice/lines_qc.mjs [--per 8] [--room gemini] [--fresh] [--tone "..."] id [id ...]
// --fresh (with --room sound): every sheet judged in a fresh context (only that message), posted as Claude.
// A ME line is checked as its persona take (<id>_h4.wav). Prints "REDO a,b" at the end ("REDO -": none).
// Default tone (the prologue): lighthearted banter between young cadets and their instructor, but
// energetic and alive: never sleepy, flat, slow or bored-sounding unless the line is a deadpan joke.

import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { driftFlag } from './voice_sheet.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const DATA = JSON.parse(readFileSync(path.join(ROOT, 'data/radio_lines.json'), 'utf8'));
for (const f of ['data/radio_lines_landing.json', 'data/radio_lines_sim.json', 'data/radio_lines_tutorial.json', 'data/radio_lines_story02.json', 'data/radio_lines_breach.json', 'data/radio_lines_prologue.json', 'data/radio_lines_weapons.json', 'data/radio_lines_sortie.json', 'data/radio_lines_flights.json', 'data/radio_lines_refugee.json', 'data/radio_lines_resupply.json', 'data/radio_lines_captain.json', 'data/radio_lines_snd.json', 'data/radio_lines_conduct.json', 'data/radio_lines_otherwing.json', 'data/radio_lines_variants.json', 'data/radio_lines_wheel.json', 'data/radio_lines_operations.json']) {
  if (existsSync(path.join(ROOT, f))) Object.assign(DATA.lines, JSON.parse(readFileSync(path.join(ROOT, f), 'utf8')).lines);
}
const argv = process.argv.slice(2);
const opt = (f, d) => {
  const i = argv.indexOf(f);
  if (i < 0) return d;
  const v = argv[i + 1];
  argv.splice(i, 2);
  return v;
};
const FRESH = argv.includes('--fresh') && argv.splice(argv.indexOf('--fresh'), 1).length > 0;  // --fresh: each sheet judged with no room history (as Claude; use --room sound)
const PER = Number(opt('--per', 8));
const ROOM = String(opt('--room', 'gemini'));
const TONE = String(opt('--tone', 'A war game\'s lighthearted training-day scenes: young cadets and their sharp, dry-witted instructor bantering over the radio. Light, but ENERGETIC and alive: real young people joking and teasing. Never sleepy, flat, slow, bored-sounding or robotic unless the brief says deadpan / quiet.'));
const ids = argv;

// Briefing lines (data/briefing_lines.json, audio/briefing/<id>.wav, clean: no radio): "brief:<id>".
const BRIEF = Object.fromEntries(JSON.parse(readFileSync(path.join(ROOT, 'data/briefing_lines.json'), 'utf8')).lines.map((l) => [l.id, l]));
const clips = [];
for (const id0 of ids) {
  const id = id0.replace(/^brief:/, '');
  if (id0.startsWith('brief:')) {
    const b = BRIEF[id];
    const file = path.join(ROOT, 'audio/briefing', `${id}.wav`);
    if (!b || !existsSync(file)) { console.log(`NOFILE ${id0}`); continue; }
    const who = (DATA.speakers[b.speaker ?? 'KU']?.about ?? '').split(':')[0].slice(0, 160);
    clips.push({ id: id0, file, brief: `${who}, briefing her flight in person (no radio filter). Says (Japanese): "${b.ja}" (= "${b.en}"). Tone asked for: ${b.tags}` });
    continue;
  }
  const l = DATA.lines[id];
  if (!l) { console.log(`MISSING ${id}`); continue; }
  const file = path.join(ROOT, 'audio/radio', `${id}${l.speaker === 'ME' ? '_' + (l.persona ?? 'h4') : ''}.wav`);
  if (!existsSync(file)) { console.log(`NOFILE ${id}`); continue; }
  const who = l.speaker === 'ME' ? 'Kirishima (the player\'s premade pilot): an earnest 18-19 year-old male cadet' : (DATA.speakers[l.speaker]?.about ?? l.speaker).split(':')[0].slice(0, 160);
  clips.push({ id, file, brief: `${who}. Says (Japanese): "${l.ja}" (= "${l.en}"). Tone asked for: ${l.tags}` });
}
const rejects = [];
const tmp = path.join(ROOT, 'sound-inbox/_lines_qc');
mkdirSync(tmp, { recursive: true });
for (let i = 0; i < clips.length; i += PER) {
  const batch = clips.slice(i, i + PER);
  const sheet = path.join(tmp, `sheet_${i / PER}.wav`);
  execFileSync('node', [path.join(ROOT, 'tools/voice/clipsheet.mjs'), sheet, ...batch.map((c) => c.file)], { stdio: 'ignore' });
  const list = batch.map((c, k) => `${k + 1}. ${c.brief}`).join('\n');
  const prompt = `Voice QC, please listen to the attached sheet (${batch.length} clips, a soft beep between them; radio-filtered on purpose). ${TONE}\n\nThe clips, in order:\n${list}\n\n` +
    'For EACH clip give exactly one line starting with its number: "N: PASS" or "N: REJECT", then a few words why. REJECT a take that is sleepy, flat or bored where energy is asked for, ' +
    'garbled or mispronounced Japanese, the wrong words, a wrong gender or age for the speaker, a long silent pause or lead-in, laughter that drowns the words, or a read clearly at odds with the tone asked for.';
  let out = '';
  for (let tries = 0; tries < 3 && !out.includes('--- Gemini'); tries++) {
    if (FRESH) {
      // A fresh context per sheet: Gemini hears only this message (docs/pilot_gen.md: the room's
      // history biases its verdicts on re-rolls).
      try {
        const room = await import('../gpt-room/room.mjs');
        room.CONFIG.maxMessages = 1;
        room.CONFIG.maxAudio = 1;
        room.post(ROOM, 'claude', prompt, { attachments: [sheet] });
        out = '--- Gemini\n' + (await room.ask(ROOM, 'gemini')).map((m) => m.text).join('\n');
      } catch (e) {
        console.log(`(qc error: ${e.message})`);
      }
      continue;
    }
    try {
      out = execFileSync('node', [path.join(ROOT, 'tools/gpt-room/cli.mjs'), 'say', prompt, sheet, '--room', ROOM], { encoding: 'utf8', maxBuffer: 1 << 24 });
    } catch (e) {
      out = String(e.stdout ?? '');
    }
  }
  const reply = out.slice(out.lastIndexOf('--- Gemini'));
  batch.forEach((c, k) => {
    const m = reply.match(new RegExp(`(?:^|\\n)\\W*${k + 1}\\W*[:.)-]\\W*(PASS|REJECT)([^\\n]*)`, 'i'));
    const verdict = m ? m[1].toUpperCase() : 'UNREAD';
    console.log(`${verdict.padEnd(6)} ${c.id}  ${m ? m[2].trim().slice(0, 140) : ''}`);
    if (verdict !== 'PASS') rejects.push(c.id);
  });
}
// voice drift (tools/voice/voice_sheet.mjs): takes the fingerprint check flagged when they were recorded
for (const c of clips) {
  const d = driftFlag(c.file);
  if (!d) continue;
  console.log(`DRIFT  ${c.id}  vs ${d.sheet}/${d.tier}: ${d.why.join('; ')}`);
  if (!rejects.includes(c.id)) rejects.push(c.id);
}
console.log(`REDO ${rejects.length ? rejects.join(',') : '-'}`);
